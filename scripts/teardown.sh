#!/usr/bin/env bash
# Deletes what provision.sh created (the sandbox also wipes everything when the session ends).
set -uo pipefail
export AWS_DEFAULT_REGION=us-east-1
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
source "$ROOT/.deploy-state"
aws ec2 terminate-instances --instance-ids "$INSTANCE" >/dev/null
aws rds delete-db-instance --db-instance-identifier "$DB_ID" --skip-final-snapshot >/dev/null
aws ec2 wait instance-terminated --instance-ids "$INSTANCE"
aws rds wait db-instance-deleted --db-instance-identifier "$DB_ID"
aws ec2 delete-security-group --group-id "$RDS_SG"
aws ec2 delete-security-group --group-id "$EC2_SG"
rm -f "$ROOT/.deploy-state"
echo "Torn down."
