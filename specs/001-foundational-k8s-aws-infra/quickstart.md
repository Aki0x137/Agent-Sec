# Quickstart: Foundational Infrastructure

**Feature**: `001-foundational-k8s-aws-infra`  
**Branch**: `001-foundational-k8s-aws-infra`

## Prerequisites

- Go 1.24+, Docker, `kubectl`, `helm` 3.x, Terraform 1.5+
- EKS cluster in `ap-south-1` with IRSA OIDC provider configured
- `gp3` StorageClass available in cluster
- VPC endpoints for STS, KMS, IAM, Secrets Manager (recommended)

---

## 1. Local development (docker-compose)

```bash
# From repo root
make dev-up

# Verify services
docker compose ps
psql postgres://agentsec:agentsec@localhost:5432/agentsec -c '\dt agentsec.*'

# Register Go workspace modules
make workspace

# Tear down
make dev-down
```

**Local stack services**: PostgreSQL 15, OpenFGA, Temporal, Redis, LocalStack (STS/KMS/Secrets Manager/S3).

**LocalStack KMS smoke test** (after `make dev-up`):

```bash
aws --endpoint-url=http://localhost:4566 kms create-key \
  --key-spec RSA_2048 --key-usage SIGN_VERIFY --region ap-south-1
```

---

## 2. Provision AWS foundation (Terraform)

```bash
cd deploy/terraform/environments/dev
cp terraform.tfvars.example terraform.tfvars
# Edit: eks_cluster_name, eks_oidc_provider_url, account_id

terraform init
terraform plan -out=tfplan
terraform apply tfplan

# Capture outputs for Helm/Kustomize
terraform output -json > ../../../specs/001-foundational-k8s-aws-infra/terraform-outputs.dev.json
```

**Verify boundary policy**:

```bash
aws iam get-policy --policy-arn "$(terraform output -raw iam_boundary_policy_arn)"
```

---

## 3. Deploy Kubernetes baseline

### Option A — Helm (recommended for full namespace)

```bash
helm upgrade --install agentsec-platform deploy/helm/agentsec-platform \
  --namespace agentsec --create-namespace \
  --set aws.region=ap-south-1 \
  --set irsa.gatewayRoleArn="$(terraform output -raw irsa_gateway_role_arn)" \
  --set irsa.identityRoleArn="$(terraform output -raw irsa_identity_role_arn)" \
  --set irsa.brokerRoleArn="$(terraform output -raw irsa_broker_role_arn)" \
  --set kms.identityKeyArn="$(terraform output -raw kms_identity_key_arn)" \
  --set kms.brokerKeyArn="$(terraform output -raw kms_broker_key_arn)"
```

### Option B — Kustomize overlays

```bash
# Namespaces + network policies (all runtime namespaces)
kubectl apply -k deploy/k8s/agents/overlays/dev
kubectl apply -k deploy/k8s/mcp/overlays/dev
kubectl apply -k deploy/k8s/sandboxes/overlays/dev

# Control plane stack
kubectl apply -k deploy/k8s/agentsec/overlays/dev
```

---

## 4. Verify deployment

### Namespaces

```bash
kubectl get ns -l app.kubernetes.io/part-of=agentsec-platform
```

### NetworkPolicy (agents isolation)

```bash
kubectl run nettest -n agents --image=busybox:1.36 --restart=Never -- sleep 3600
kubectl exec -n agents nettest -- wget -qO- --timeout=3 http://agentsec-gateway.agentsec.svc.cluster.local:8080/healthz
# Expect success

kubectl exec -n agents nettest -- wget -qO- --timeout=3 http://kubernetes.default.svc.cluster.local
# Expect timeout / connection refused (policy deny)
```

### PostgreSQL

```bash
kubectl exec -n agentsec postgres-agentsec-0 -- \
  psql -U agentsec -d agentsec -c "SELECT schemaname, tablename FROM pg_tables WHERE schemaname='agentsec';"
```

### Redis

```bash
kubectl run redis-test -n agentsec --image=redis:7-alpine --restart=Never -- \
  redis-cli -h redis.agentsec.svc.cluster.local SET agentsec:rate:test:hourly 1 EX 3600
```

### Gateway + Identity readiness

```bash
kubectl get pods -n agentsec -l app.kubernetes.io/name=agentsec-gateway
kubectl get pods -n agentsec -l app.kubernetes.io/name=agentsec-identity
kubectl wait -n agentsec --for=condition=Ready pod -l app.kubernetes.io/part-of=agentsec-platform --timeout=300s
```

### KMS signing smoke test (cluster)

```bash
# From Identity pod (IRSA)
kubectl exec -n agentsec deploy/agentsec-identity -- \
  agentsec-identity kms-smoke-test  # placeholder CLI; replace with service health endpoint when live
```

---

## 5. Apply database migrations

```bash
export DATABASE_URL="postgres://agentsec:${DB_PASSWORD}@postgres-agentsec.agentsec.svc.cluster.local:5432/agentsec?sslmode=require"
psql "$DATABASE_URL" -f migrations/agentsec/001_init.up.sql
```

OpenFGA schema:

```bash
kubectl apply -f deploy/k8s/agentsec/jobs/openfga-migrate.yaml
kubectl wait -n agentsec --for=condition=complete job/openfga-migrate --timeout=120s
```

---

## 6. Troubleshooting

| Symptom | Check |
|---------|-------|
| Agent pod cannot reach Gateway | `kubectl describe netpol -n agents`; verify `agentsec` namespace label |
| Gateway `/readyz` fails | OPA sidecar logs, Postgres connectivity, Redis ping |
| Identity `kms:Sign` denied | IRSA annotation on SA, KMS key policy principal |
| Agent role created without boundary | Identity provisioner logs; verify `IAM_BOUNDARY_POLICY_ARN` ConfigMap |
| Postgres replica not syncing | `kubectl logs postgres-agentsec-1`; streaming replication config |

---

## 7. Next steps

- `/speckit-tasks` — generate implementation tasks from this plan
- Story-2: wire Gateway pipeline against this infrastructure
- Story-4: Identity Service provisioner using KMS + boundary outputs
