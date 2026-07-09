# Contract: ConfigMap and Secret Keys

**Feature**: `001-foundational-k8s-aws-infra`  
**Pattern**: ConfigMaps for non-sensitive config; Kubernetes Secrets for credentials; IRSA for AWS API auth (no static AWS keys).

## Shared ConfigMap (`agentsec-platform-config`)

| Key | Example value | Services |
|-----|---------------|----------|
| `AWS_REGION` | `ap-south-1` | All |
| `POSTGRES_HOST` | `postgres-agentsec.agentsec.svc.cluster.local` | Gateway, Identity, HITL |
| `POSTGRES_PORT` | `5432` | Gateway, Identity, HITL |
| `POSTGRES_DB` | `agentsec` | Gateway, Identity, HITL |
| `OPENFGA_GRPC_ADDR` | `openfga.agentsec.svc.cluster.local:8081` | Gateway |
| `REDIS_ADDR` | `redis.agentsec.svc.cluster.local:6379` | Gateway |
| `IDENTITY_JWKS_URL` | `http://agentsec-identity.agentsec.svc.cluster.local:8080/v1/identity/jwks` | Gateway |
| `BROKER_URL` | `http://agentsec-broker.agentsec.svc.cluster.local:8080` | Gateway |

## Identity Service ConfigMap (`agentsec-identity-config`)

| Key | Source |
|-----|--------|
| `KMS_IDENTITY_KEY_ARN` | Terraform output `kms_identity_key_arn` |
| `KMS_IDENTITY_KEY_ID` | Terraform output `kms_identity_key_id` |
| `IAM_BOUNDARY_POLICY_ARN` | Terraform output `iam_boundary_policy_arn` |
| `AGENT_ROLE_NAME_PREFIX` | `agentsec-agent-` |

## Credential Broker ConfigMap (`agentsec-broker-config`)

| Key | Source |
|-----|--------|
| `KMS_BROKER_KEY_ARN` | Terraform output `kms_broker_key_arn` |
| `KMS_BROKER_KEY_ID` | Terraform output `kms_broker_key_id` |
| `STS_ASSUME_ROLE_PREFIX` | `arn:aws:iam::{account}:role/agentsec-agent-` |

## Gateway ConfigMap (`agentsec-gateway-config`)

| Key | Value |
|-----|-------|
| `OPA_URL` | `http://localhost:8181` (sidecar) |
| `TLS_PORT` | `8443` |
| `RATE_LIMIT_REDIS_KEY_PREFIX` | `agentsec:rate:` |
| `FAIL_CLOSED_ON_REDIS_ERROR` | `true` |

## Kubernetes Secrets (templates — values injected at deploy)

| Secret name | Keys | Namespace |
|-------------|------|-----------|
| `agentsec-postgres-credentials` | `username`, `password` | `agentsec` |
| `agentsec-gateway-tls` | `tls.crt`, `tls.key` | `agentsec` |
| `agentsec-identity-{agent_id}` | `AGENTSEC_IDENTITY_TOKEN` | `agents` (per-agent, Identity Service managed) |

## Prohibited Keys (constitution §IV)

The following MUST NOT appear in ConfigMaps or in `agents` namespace Secrets:
- SaaS API keys, PATs, OAuth refresh tokens
- KMS private key material
- Platform GitHub App private keys
- Long-lived AWS access keys

## Local Development Overrides (`.env` / compose)

| Variable | Default |
|----------|---------|
| `DATABASE_URL` | `postgres://agentsec:agentsec@localhost:5432/agentsec?sslmode=disable` |
| `REDIS_URL` | `redis://localhost:6379/0` |
| `AWS_ENDPOINT_URL` | `http://localhost:4566` (LocalStack) |
| `AWS_REGION` | `ap-south-1` |
