#!/usr/bin/env bash
# Persistence, security, and failure/recovery tests for the Equipment Loans API.
# Run from CloudShell / Lab IDE after provision.sh. Save output as evidence:
#   bash scripts/test-resilience.sh all | tee evidence/Assignment_14/07-resilience-output.txt
# Usage: bash scripts/test-resilience.sh [persistence|security|recovery|all]
set -uo pipefail
export AWS_DEFAULT_REGION=us-east-1
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
source "$ROOT/.deploy-state"          # EC2_SG RDS_SG INSTANCE DB_ID API_URL
J='Content-Type: application/json'
pass() { echo "PASS: $*"; }
fail() { echo "FAIL: $*"; }
wait_health() {                         # wait up to $1 seconds for /health = 200
  for _ in $(seq 1 $(( $1 / 5 ))); do
    [ "$(curl -s -o /dev/null -m 5 -w '%{http_code}' "$API_URL/health")" = 200 ] && return 0
    sleep 5
  done; return 1
}
ssm_run() {                             # run a shell command on the instance via SSM, wait, print its output
  local id
  id=$(aws ssm send-command --instance-ids "$INSTANCE" --document-name AWS-RunShellScript \
        --parameters "commands=[\"$1\"]" --query Command.CommandId --output text) || return 1
  aws ssm wait command-executed --command-id "$id" --instance-id "$INSTANCE" 2>/dev/null
  aws ssm get-command-invocation --command-id "$id" --instance-id "$INSTANCE" \
        --query StandardOutputContent --output text
}

persistence() {
  echo "=== PERSISTENCE: data survives an EC2 reboot (it lives in RDS) ==="
  R=$(curl -s -X POST "$API_URL/equipment" -H "$J" -d '{"name":"Persistence Test Projector","category":"projector"}')
  ID=$(echo "$R" | grep -o '"id":[0-9]*' | head -1 | cut -d: -f2)
  echo "created id=$ID"
  aws ec2 reboot-instances --instance-ids "$INSTANCE"; echo "rebooting EC2..."; sleep 20
  wait_health 300 || { fail "app did not come back after reboot"; return; }
  OUT=$(curl -s "$API_URL/equipment/$ID"); echo "$OUT"
  echo "$OUT" | grep -q "Persistence Test Projector" && pass "record still present after reboot" || fail "record lost"
  curl -s -o /dev/null -X DELETE "$API_URL/equipment/$ID"
}

security() {
  echo "=== SECURITY ==="
  PUB=$(aws rds describe-db-instances --db-instance-identifier "$DB_ID" --query 'DBInstances[0].PubliclyAccessible' --output text)
  [ "$PUB" = "False" ] && pass "RDS PubliclyAccessible=False" || fail "RDS is public ($PUB)"

  RULES=$(aws ec2 describe-security-groups --group-ids "$RDS_SG" --query 'SecurityGroups[0].IpPermissions[].[FromPort,UserIdGroupPairs[0].GroupId,length(IpRanges)]' --output text)
  [ "$RULES" = "3306"$'\t'"$EC2_SG"$'\t'"0" ] && pass "RDS SG has exactly one rule: 3306 from EC2 SG, no CIDR ranges" || fail "unexpected RDS SG rules: $RULES"

  SSH=$(aws ec2 describe-security-groups --group-ids "$EC2_SG" --query "length(SecurityGroups[0].IpPermissions[?FromPort==\`22\`])" --output text)
  [ "$SSH" = 0 ] && pass "EC2 SG has no SSH (22) rule; admin access is via SSM" || fail "EC2 SG still allows port 22"

  HOST=$(aws rds describe-db-instances --db-instance-identifier "$DB_ID" --query 'DBInstances[0].Endpoint.Address' --output text)
  echo "RDS endpoint resolves to: $(getent hosts "$HOST" | awk '{print $1}') (private VPC address)"
  timeout 5 bash -c "echo > /dev/tcp/$HOST/3306" 2>/dev/null && fail "3306 reachable from outside the VPC" || pass "direct MySQL connection from outside the VPC is blocked/times out"

  R=$(curl -s -X POST "$API_URL/equipment" -H "$J" -d "{\"name\":\"x'); DROP TABLE equipment;--\"}")
  IID=$(echo "$R" | grep -o '"id":[0-9]*' | head -1 | cut -d: -f2)
  echo "$R" | grep -q "DROP TABLE" && pass "SQL-injection payload stored as plain text (id=$IID)" || fail "unexpected response: $R"
  CODE=$(curl -s -o /dev/null -w '%{http_code}' "$API_URL/equipment")
  [ "$CODE" = 200 ] && pass "equipment table intact after injection attempt (list=200)" || fail "list returned $CODE after injection attempt"
  [ -n "$IID" ] && curl -s -o /dev/null -X DELETE "$API_URL/equipment/$IID"
  CODE=$(curl -s -o /dev/null -w '%{http_code}' "$API_URL/equipment/1%20OR%201=1")
  [ "$CODE" = 404 ] && pass "non-numeric id rejected (404)" || fail "got $CODE for malformed id"
  CODE=$(curl -s -o /dev/null -w '%{http_code}' -X POST "$API_URL/equipment" -H "$J" -d '{"status":"borrowed"}')
  [ "$CODE" = 400 ] && pass "missing name rejected (400)" || fail "got $CODE for invalid body"
}

recovery() {
  echo "=== FAILURE / RECOVERY 1: app process crash -> systemd restarts it ==="
  BEFORE=$(ssm_run 'systemctl show loans -p NRestarts') || { fail "SSM command failed (is the instance an SSM managed node?)"; return; }
  echo "before kill: $BEFORE"
  START=$(date +%s)
  echo "service state right after kill -9: $(ssm_run 'pkill -9 gunicorn; sleep 1; systemctl is-active loans || true')"
  wait_health 120 && pass "app back automatically $(( $(date +%s) - START ))s after the kill" || fail "app did not recover"
  echo "after recovery: $(ssm_run 'systemctl show loans -p NRestarts') (counter went up = systemd restarted it)"

  echo "=== FAILURE / RECOVERY 2: database reboot -> API errors, then recovers ==="
  aws rds reboot-db-instance --db-instance-identifier "$DB_ID" >/dev/null
  sleep 15
  echo "/health during DB outage: HTTP $(curl -s -o /dev/null -m 8 -w '%{http_code}' "$API_URL/health") (500 expected)"
  START=$(date +%s)
  aws rds wait db-instance-available --db-instance-identifier "$DB_ID"
  wait_health 300 && pass "API healthy again $(( $(date +%s) - START ))s after DB available (no app restart needed)" || fail "API did not recover"
}

case "${1:-all}" in
  persistence) persistence ;;
  security)    security ;;
  recovery)    recovery ;;
  all)         persistence; security; recovery ;;
  *) echo "usage: $0 [persistence|security|recovery|all]"; exit 1 ;;
esac
