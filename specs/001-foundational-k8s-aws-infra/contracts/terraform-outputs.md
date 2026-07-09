# Contract: Terraform Outputs

**Feature**: `001-foundational-k8s-aws-infra`  
**Module root**: `deploy/terraform/environments/<env>/`  
**Consumers**: Helm values, CI deploy pipelines, service ConfigMaps

## Required Outputs

| Output name | Type | Description | Consumed by |
|-------------|------|-------------|-------------|
| `kms_identity_key_arn` | string | ARN of `agentsec-identity-key` | Identity Service ConfigMap |
| `kms_identity_key_id` | string | Key ID (for `kid` header) | Identity Service |
| `kms_broker_key_arn` | string | ARN of `agentsec-broker-key` | Credential Broker ConfigMap |
| `kms_broker_key_id` | string | Key ID | Credential Broker |
| `iam_boundary_policy_arn` | string | `arn:aws:iam::{account}:policy/agentsec-agent-boundary` | Identity provisioner |
| `irsa_gateway_role_arn` | string | IAM role for `agentsec-gateway-sa` | K8s SA annotation |
| `irsa_identity_role_arn` | string | IAM role for `agentsec-identity-sa` | K8s SA annotation |
| `irsa_broker_role_arn` | string | IAM role for `agentsec-broker-sa` | K8s SA annotation |
| `aws_region` | string | Always `ap-south-1` | All services |
| `eks_oidc_provider_arn` | string | Cluster OIDC provider | IRSA trust policies |

## Input Variables (environment root)

| Variable | Required | Default | Description |
|----------|----------|---------|-------------|
| `aws_region` | no | `ap-south-1` | DPDP residency |
| `eks_cluster_name` | yes | — | Target EKS cluster |
| `eks_oidc_provider_url` | yes | — | For IRSA trust policy |
| `account_id` | yes | — | AWS account |
| `environment` | yes | — | `dev`, `staging`, `prod` |
| `tags` | no | `{}` | Common resource tags |

## IAM Boundary Policy Document (contract)

The managed policy `agentsec-agent-boundary` MUST contain at minimum:

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Sid": "DenyIAMMutation",
      "Effect": "Deny",
      "Action": "iam:*",
      "Resource": "*"
    },
    {
      "Sid": "DenyAssumeRoleOutsideAgentPrefix",
      "Effect": "Deny",
      "Action": "sts:AssumeRole",
      "NotResource": "arn:aws:iam::*:role/agentsec-agent-*"
    }
  ]
}
```

## KMS Key Policy Contract

Each signing key policy MUST:
- Allow `kms:Sign` and `kms:GetPublicKey` for the owning service IRSA role principal only.
- Deny `kms:ScheduleKeyDeletion` except break-glass admin role.
- Set `"Sid": "AllowGatewayVerify"` on identity/broker keys granting Gateway role `kms:GetPublicKey` only.

## Apply Order

1. `terraform apply` in `deploy/terraform/environments/<env>/` (KMS, boundary, IRSA roles)
2. `helm upgrade --install` or `kubectl apply -k deploy/k8s/agentsec/overlays/<env>/` (K8s resources with IRSA annotations from Terraform outputs)
