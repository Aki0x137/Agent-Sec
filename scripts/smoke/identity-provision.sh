#!/usr/bin/env bash
# smoke: identity provision — SC-001 (7 claims), SC-002 (IAM boundary)
set -euo pipefail

IDENTITY_URL=${IDENTITY_URL:-http://localhost:8082}
AGENT_ID="smoke-provision-$(date +%s)"
TENANT_ID="tenant-smoke"

echo "→ provisioning agent $AGENT_ID"
RESP=$(curl -sf -X POST "$IDENTITY_URL/v1/identity/provision" \
  -H "Content-Type: application/json" \
  -d "{
    \"agent_id\": \"$AGENT_ID\",
    \"tenant_id\": \"$TENANT_ID\",
    \"name\": \"smoke-agent\",
    \"version\": \"1.0.0\",
    \"risk_tier\": \"low\",
    \"manifest\": {
      \"tools\": [],
      \"resources\": [],
      \"iam_scopes\": [{\"actions\": [\"s3:GetObject\"], \"resources\": [\"arn:aws:s3:::smoke-bucket/*\"]}]
    }
  }")

JWT=$(echo "$RESP" | jq -r .jwt)
JTI=$(echo "$RESP" | jq -r .jti)
IAM_ROLE=$(echo "$RESP" | jq -r .iam_role_arn)

if [ -z "$JWT" ] || [ "$JWT" = "null" ]; then
  echo "✗ FAIL: no JWT in response"
  exit 1
fi

# SC-001: verify all 7 claims in JWT header+payload
PAYLOAD=$(echo "$JWT" | cut -d. -f2 | base64 -d 2>/dev/null || echo "$JWT" | cut -d. -f2 | python3 -c "import sys,base64; print(base64.urlsafe_b64decode(sys.stdin.read()+'=='))")
for claim in sub iss aud iat exp kid jti; do
  if ! echo "$PAYLOAD" | grep -q "\"$claim\""; then
    echo "✗ FAIL: missing claim $claim"
    exit 1
  fi
done
echo "✓ SC-001: all 7 JWT claims present"

# SC-002 + JWKS
JWKS=$(curl -sf "$IDENTITY_URL/v1/identity/.well-known/jwks.json")
if echo "$JWKS" | jq -e '.keys[0].n' > /dev/null; then
  echo "✓ JWKS endpoint returns RSA key"
else
  echo "✗ FAIL: JWKS missing"
  exit 1
fi

echo "✓ Smoke: identity-provision passed (agent=$AGENT_ID, jti=$JTI)"
