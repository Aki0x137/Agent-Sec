#!/usr/bin/env bash
# smoke: IAM boundary — SC-002 (happy path) + SC-007 (rollback on PutRolePolicy failure)
set -euo pipefail

IDENTITY_URL=${IDENTITY_URL:-http://localhost:8082}
AWS_ENDPOINT=${AWS_ENDPOINT:-http://localhost:4566}
AGENT_ID="smoke-iam-$(date +%s)"
TENANT_ID="tenant-smoke"
IAM_BOUNDARY_ARN=${IAM_BOUNDARY_ARN:-arn:aws:iam::000000000000:policy/agentsec-agent-boundary}

# --- Happy path ---
echo "→ [happy path] provisioning agent $AGENT_ID"
RESP=$(curl -sf -X POST "$IDENTITY_URL/v1/identity/provision" \
  -H "Content-Type: application/json" \
  -d "{
    \"agent_id\": \"$AGENT_ID\",
    \"tenant_id\": \"$TENANT_ID\",
    \"name\": \"smoke-iam\",
    \"version\": \"1.0.0\",
    \"risk_tier\": \"low\",
    \"manifest\": {
      \"tools\": [],
      \"resources\": [],
      \"iam_scopes\": [{\"actions\": [\"s3:GetObject\"], \"resources\": [\"arn:aws:s3:::smoke-bucket/*\"]}]
    }
  }")

ROLE_ARN=$(echo "$RESP" | jq -r .iam_role_arn)
if [ -z "$ROLE_ARN" ] || [ "$ROLE_ARN" = "null" ]; then
  echo "✗ FAIL: no iam_role_arn in provision response"
  exit 1
fi

ROLE_NAME="agentsec-agent-$AGENT_ID"
BOUNDARY=$(AWS_ACCESS_KEY_ID=test AWS_SECRET_ACCESS_KEY=test \
  aws --endpoint-url "$AWS_ENDPOINT" iam get-role \
  --role-name "$ROLE_NAME" \
  --query "Role.PermissionsBoundary.PermissionsBoundaryArn" \
  --output text 2>/dev/null || true)

if [ "$BOUNDARY" = "$IAM_BOUNDARY_ARN" ]; then
  echo "✓ SC-002: PermissionsBoundary present on role $ROLE_NAME"
else
  echo "✗ FAIL: PermissionsBoundary missing or wrong (got: $BOUNDARY)"
  exit 1
fi

# --- Failure path (SC-007): induce PutRolePolicy failure via policy that triggers IAM validation error ---
FAIL_AGENT="smoke-iam-fail-$(date +%s)"
echo "→ [failure path] provisioning agent $FAIL_AGENT with iam: action (should fail + rollback)"
HTTP_STATUS=$(curl -s -o /dev/null -w "%{http_code}" -X POST "$IDENTITY_URL/v1/identity/provision" \
  -H "Content-Type: application/json" \
  -d "{
    \"agent_id\": \"$FAIL_AGENT\",
    \"tenant_id\": \"$TENANT_ID\",
    \"name\": \"smoke-iam-fail\",
    \"version\": \"1.0.0\",
    \"risk_tier\": \"low\",
    \"manifest\": {
      \"tools\": [],
      \"resources\": [],
      \"iam_scopes\": [{\"actions\": [\"iam:CreateRole\"], \"resources\": [\"arn:aws:iam:::*\"]}]
    }
  }")

if [ "$HTTP_STATUS" != "503" ] && [ "$HTTP_STATUS" != "422" ]; then
  echo "✗ FAIL: expected 4xx/503 for banned action, got $HTTP_STATUS"
  exit 1
fi

# Verify no orphan role
ORPHAN=$(AWS_ACCESS_KEY_ID=test AWS_SECRET_ACCESS_KEY=test \
  aws --endpoint-url "$AWS_ENDPOINT" iam get-role \
  --role-name "agentsec-agent-$FAIL_AGENT" \
  --query "Role.RoleName" \
  --output text 2>/dev/null || echo "NONE")
if [ "$ORPHAN" != "NONE" ] && [ "$ORPHAN" != "None" ]; then
  echo "✗ FAIL: SC-007 orphan role found: $ORPHAN"
  exit 1
fi
echo "✓ SC-007: no orphan role after failure"

echo "✓ Smoke: identity-iam-boundary passed"
