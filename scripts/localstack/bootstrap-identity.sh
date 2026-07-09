#!/usr/bin/env bash
# Bootstrap LocalStack resources required by the Identity service.
set -euo pipefail

ENDPOINT="${AWS_ENDPOINT_URL:-http://localhost:4566}"
REGION="${AWS_REGION:-ap-south-1}"
export AWS_ACCESS_KEY_ID="${AWS_ACCESS_KEY_ID:-test}"
export AWS_SECRET_ACCESS_KEY="${AWS_SECRET_ACCESS_KEY:-test}"
export AWS_DEFAULT_REGION="$REGION"

aws() { command aws --endpoint-url "$ENDPOINT" "$@"; }

echo "→ bootstrapping LocalStack identity resources at $ENDPOINT"

# KMS signing key (RSA_2048)
if ! aws kms describe-key --key-id alias/agentsec-identity-key >/dev/null 2>&1; then
  KEY_ID=$(aws kms create-key \
    --key-spec RSA_2048 \
    --key-usage SIGN_VERIFY \
    --description "AgentSec identity JWT signing key" \
    --query 'KeyMetadata.KeyId' --output text)
  aws kms create-alias --alias-name alias/agentsec-identity-key --target-key-id "$KEY_ID"
  echo "  ✓ KMS key alias/agentsec-identity-key created ($KEY_ID)"
else
  echo "  ✓ KMS key alias/agentsec-identity-key already exists"
fi

BOUNDARY_ARN="arn:aws:iam::000000000000:policy/agentsec-agent-boundary"
if ! aws iam get-policy --policy-arn "$BOUNDARY_ARN" >/dev/null 2>&1; then
  aws iam create-policy \
    --policy-name agentsec-agent-boundary \
    --policy-document '{"Version":"2012-10-17","Statement":[{"Effect":"Allow","Action":["s3:GetObject","s3:ListBucket"],"Resource":"*"}]}'
  echo "  ✓ IAM boundary policy agentsec-agent-boundary created"
else
  echo "  ✓ IAM boundary policy already exists"
fi

if ! aws iam get-role --role-name agentsec-broker-irsa >/dev/null 2>&1; then
  aws iam create-role \
    --role-name agentsec-broker-irsa \
    --assume-role-policy-document '{"Version":"2012-10-17","Statement":[{"Effect":"Allow","Principal":{"Service":"ecs-tasks.amazonaws.com"},"Action":"sts:AssumeRole"}]}'
  echo "  ✓ IAM broker role agentsec-broker-irsa created"
else
  echo "  ✓ IAM broker role already exists"
fi

echo "✓ LocalStack identity bootstrap complete"
