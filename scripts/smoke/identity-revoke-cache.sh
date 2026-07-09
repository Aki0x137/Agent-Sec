#!/usr/bin/env bash
# smoke: revocation — SC-004 (Gateway rejects revoked JWT within 30s cache window)
set -euo pipefail

IDENTITY_URL=${IDENTITY_URL:-http://localhost:8082}
GATEWAY_URL=${GATEWAY_URL:-http://localhost:8443}
AGENT_ID="smoke-revoke-$(date +%s)"
TENANT_ID="tenant-smoke"

echo "→ provisioning agent $AGENT_ID"
RESP=$(curl -sf -X POST "$IDENTITY_URL/v1/identity/provision" \
  -H "Content-Type: application/json" \
  -d "{
    \"agent_id\": \"$AGENT_ID\", \"tenant_id\": \"$TENANT_ID\",
    \"name\": \"smoke-revoke\", \"version\": \"1.0.0\", \"risk_tier\": \"low\",
    \"manifest\": {\"tools\": [], \"resources\": [], \"iam_scopes\": [{\"actions\": [\"s3:GetObject\"], \"resources\": [\"arn:aws:s3:::b/*\"]}]}
  }")
JWT=$(echo "$RESP" | jq -r .jwt)
JTI=$(echo "$RESP" | jq -r .jti)

echo "→ gateway accepts token before revoke"
STATUS=$(curl -s -o /dev/null -w "%{http_code}" -X POST "$GATEWAY_URL/v1/authz/check" \
  -H "Authorization: Bearer $JWT")
if [ "$STATUS" != "200" ]; then
  echo "✗ FAIL: gateway should accept valid token (got $STATUS)"
  exit 1
fi

echo "→ revoking jti=$JTI"
curl -sf -X POST "$IDENTITY_URL/v1/identity/revoke" \
  -H "Content-Type: application/json" \
  -d "{\"jti\": \"$JTI\", \"revoked_by\": \"smoke-test\"}" > /dev/null

echo "→ polling gateway for rejection (max 35s)"
for i in $(seq 1 7); do
  sleep 5
  STATUS=$(curl -s -o /dev/null -w "%{http_code}" -X POST "$GATEWAY_URL/v1/authz/check" \
    -H "Authorization: Bearer $JWT")
  if [ "$STATUS" = "401" ]; then
    echo "✓ SC-004: gateway rejected revoked token after ${i}x5s"
    break
  fi
  if [ "$i" -eq 7 ]; then
    echo "✗ FAIL: SC-004 gateway still accepts revoked token after 35s (status=$STATUS)"
    exit 1
  fi
done

echo "→ testing revoked_by validation (expect 400)"
BAD_STATUS=$(curl -s -o /dev/null -w "%{http_code}" -X POST "$IDENTITY_URL/v1/identity/revoke" \
  -H "Content-Type: application/json" \
  -d "{\"jti\": \"$JTI\"}")
if [ "$BAD_STATUS" != "400" ]; then
  echo "✗ FAIL: missing revoked_by should return 400, got $BAD_STATUS"
  exit 1
fi
echo "✓ M3: empty revoked_by returns 400"

echo "✓ Smoke: identity-revoke-cache passed"
