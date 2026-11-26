#!/usr/bin/env bash
# Connectivity + CRUD smoke test. Usage: bash scripts/test-api.sh [http://EC2_IP]
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
URL="${1:-$(grep ^API_URL= "$ROOT/.deploy-state" | cut -d= -f2)}"
J='Content-Type: application/json'

echo "== HEALTH (EC2 -> RDS)";  curl -s "$URL/health"; echo
echo "== CREATE";               R=$(curl -s -X POST "$URL/equipment" -H "$J" -d '{"name":"Canon EOS 200D","category":"camera"}'); echo "$R"
ID=$(echo "$R" | grep -o '"id":[0-9]*' | head -1 | cut -d: -f2)
echo "== LIST";                 curl -s "$URL/equipment"; echo
echo "== READ $ID";             curl -s "$URL/equipment/$ID"; echo
echo "== UPDATE (borrow)";      curl -s -X PUT "$URL/equipment/$ID" -H "$J" -d '{"status":"borrowed","borrower":"Budi","due_date":"2026-12-05"}'; echo
echo "== DELETE";               curl -s -X DELETE "$URL/equipment/$ID"; echo
echo "== READ after delete (expect 404)"; curl -s -o /dev/null -w "%{http_code}\n" "$URL/equipment/$ID"
