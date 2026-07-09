#!/usr/bin/env bash
# smoke: auto-rotation — SC-003 (exp-now < threshold triggers rotation)
set -euo pipefail

IDENTITY_URL=${IDENTITY_URL:-http://localhost:8082}
AGENT_ID="smoke-rotate-$(date +%s)"
TENANT_ID="tenant-smoke"

echo "→ provisioning agent $AGENT_ID (short TTL env: JWT_TTL_SECONDS=${JWT_TTL_SECONDS:-1800})"
curl -sf -X POST "$IDENTITY_URL/v1/identity/provision" \
  -H "Content-Type: application/json" \
  -d "{
    \"agent_id\": \"$AGENT_ID\", \"tenant_id\": \"$TENANT_ID\",
    \"name\": \"smoke-rotate\", \"version\": \"1.0.0\", \"risk_tier\": \"low\",
    \"manifest\": {\"tools\": [], \"resources\": [], \"iam_scopes\": [{\"actions\": [\"s3:GetObject\"], \"resources\": [\"arn:aws:s3:::b/*\"]}]}
  }" > /dev/null

echo "→ calling refresh (expect rotation when JWT_TTL < JWT_ROTATION_THRESHOLD)"
RESP=$(curl -sf -X POST "$IDENTITY_URL/v1/identity/refresh" \
  -H "Content-Type: application/json" \
  -d "{\"agent_id\": \"$AGENT_ID\", \"tenant_id\": \"$TENANT_ID\"}")

ROTATED=$(echo "$RESP" | jq -r .rotated)
NEW_JWT=$(echo "$RESP" | jq -r .jwt)

if [ "$ROTATED" != "true" ]; then
  echo "✗ FAIL: SC-003 expected rotated=true (set JWT_TTL_SECONDS=1800 JWT_ROTATION_THRESHOLD_SECONDS=3600 on identity)"
  exit 1
fi
if [ -z "$NEW_JWT" ] || [ "$NEW_JWT" = "null" ]; then
  echo "✗ FAIL: missing rotated JWT"
  exit 1
fi
echo "✓ SC-003: auto-rotation triggered (rotated=$ROTATED)"

echo "✓ Smoke: identity-rotation passed"
