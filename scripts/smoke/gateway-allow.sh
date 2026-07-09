#!/usr/bin/env bash
# smoke: gateway allow-path — SC-006, SC-007 (Step 0–7 stub pipeline)
set -euo pipefail

IDENTITY_URL=${IDENTITY_URL:-http://localhost:8082}
GATEWAY_URL=${GATEWAY_URL:-http://localhost:8443}
AGENT_ID="gw-smoke-$(date +%s)"

echo "→ provisioning agent $AGENT_ID via identity"
JWT=$(curl -sf -X POST "$IDENTITY_URL/v1/identity/provision" \
  -H "Content-Type: application/json" \
  -d "{
    \"agent_id\": \"$AGENT_ID\",
    \"tenant_id\": \"tenant-smoke\",
    \"name\": \"Gateway Smoke\",
    \"version\": \"1.0.0\",
    \"risk_tier\": \"low\",
    \"manifest\": {\"tools\": [\"github.read\"], \"resources\": [], \"iam_scopes\": []}
  }" | jq -r .jwt)

if [ -z "$JWT" ] || [ "$JWT" = "null" ]; then
  echo "✗ FAIL: no JWT from identity provision"
  exit 1
fi

echo "→ POST /v1/authz/check (allow path)"
RESP=$(curl -sf -X POST "$GATEWAY_URL/v1/authz/check" \
  -H "Authorization: Bearer $JWT" \
  -H "Content-Type: application/json" \
  -H "X-Request-Id: gw-smoke-$(uuidgen 2>/dev/null || echo $$)" \
  -d '{"tool":"github.read","resource_id":"repo:smoke/x","tenant_id":"tenant-smoke"}')

ALLOWED=$(echo "$RESP" | jq -r .allowed)
CRED_TYPE=$(echo "$RESP" | jq -r '.credential.type // empty')

if [ "$ALLOWED" != "true" ]; then
  echo "✗ FAIL: expected allowed=true, got: $RESP"
  exit 1
fi
if [ -z "$CRED_TYPE" ]; then
  echo "✗ FAIL: credential.type missing in response"
  exit 1
fi
if echo "$RESP" | grep -qi 'BEGIN.*PRIVATE KEY\|aws_secret\|password'; then
  echo "✗ FAIL: response may contain raw secrets"
  exit 1
fi

echo "✓ Smoke: gateway-allow passed (agent=$AGENT_ID, credential.type=$CRED_TYPE)"
