# Research: Foundational Kubernetes and AWS Infrastructure

**Feature**: `001-foundational-k8s-aws-infra`  
**Date**: 2026-06-30

## R1 — Monorepo layout and Go workspace

**Decision**: Single `go.work` workspace at repo root; each service under `services/<name>/` with its own `go.mod`; shared code in `internal/` (audit, auth, middleware, types).

**Rationale**: Matches `docs/agentsec-repo-structure.md`. Services are tightly coupled (Gateway → Identity → Broker in one pipeline) but module boundaries prevent circular imports. Infra manifests live under `deploy/` and are not Go modules.

**Alternatives considered**:
- Polyrepo per service — rejected; proto contract versioning and CI duplication outweigh isolation benefits.
- Single `go.mod` at root — rejected; loses per-service build/deploy boundaries.

---

## R2 — Kubernetes packaging: Helm + Kustomize

**Decision**: Helm chart at `deploy/helm/agentsec-platform/` packages the full `agentsec` namespace baseline; Kustomize overlays at `deploy/k8s/{agentsec,agents,mcp,sandboxes}/` provide environment-specific patches (dev/staging/prod) and raw manifest sources consumed by the chart.

**Rationale**: Helm gives a single reproducible install (`helm upgrade --install`); Kustomize overlays avoid templating every namespace-scoped resource and align with existing partial manifests (`deploy/k8s/agents/networkpolicy.yaml`). Sprint Story-9 accepts either; using both follows the repo-structure recommendation.

**Alternatives considered**:
- Kustomize only — viable but weaker packaging for versioned releases and value overrides (replica counts, image tags).
- Helm only — forces all namespace manifests into chart templates; harder to diff per-namespace policies.

---

## R3 — PostgreSQL topology on EKS

**Decision**: PostgreSQL 15 StatefulSet (`postgres-agentsec`) with two replicas (primary + one read replica), `gp3` StorageClass, 50 Gi PVC per pod, deployed in `agentsec` namespace, region `ap-south-1`. Databases: `agentsec` (application + audit) and `openfga` (authorization tuples). Init via ConfigMap-mounted SQL from `migrations/agentsec/` and separate `openfga` DB creation script.

**Rationale**: Story-9 specifies primary + single replica and 50 Gi gp3. Constitution Principle VII requires `ap-south-1` residency. Existing `migrations/agentsec/001_init.up.sql` defines `audit_ledger` and `agents` tables; sprint plan also references `audit_log`, `agent_identities`, `revoked_tokens`, `hitl_requests` — plan aligns migrations in Story-10; infra story creates databases and applies bootstrap schema only.

**Alternatives considered**:
- Amazon RDS — simpler ops but adds managed-service cost and separate networking; deferred to post-MVP if team prefers.
- CloudNativePG operator — stronger HA but adds operator dependency for Week 1; StatefulSet is sufficient for sprint.

**Replication note**: For sprint, replica serves read failover visibility; automatic primary failover via Patroni/CNPG is out of scope — documented in quickstart runbook.

---

## R4 — Redis for OPA rate-limit state

**Decision**: Redis 7 Deployment (single instance, no persistence) in `agentsec` namespace; Service DNS `redis.agentsec.svc.cluster.local:6379`.

**Rationale**: Sprint Story-3 ST-3.5 requires `agentsec:rate:{agent_id}:hourly` keys with 1h TTL. Ephemeral store — no AOF/RDB needed. Constitution Principle I: Gateway MUST fail-closed (503) if Redis is unreachable when rate-limit evaluation is required.

**Alternatives considered**:
- ElastiCache — production-grade but adds VPC/subnet wiring; in-cluster Redis sufficient for Phase 1–2.

---

## R5 — Terraform module structure for KMS and IAM

**Decision**: Terraform under `deploy/terraform/` with modules:
- `modules/kms/` — two `RSA_2048` asymmetric keys (`agentsec-identity-key`, `agentsec-broker-key`) with key policies scoped to IRSA role ARNs.
- `modules/iam-boundary/` — `agentsec-agent-boundary` managed policy (deny `iam:*`; deny `sts:AssumeRole` unless resource ARN matches `arn:aws:iam::*:role/agentsec-agent-*`).
- `modules/irsa/` — IAM roles + trust policies for `agentsec-gateway-sa`, `agentsec-identity-sa`, `agentsec-broker-sa` linked to EKS OIDC provider.
- `environments/dev|staging|prod/` — root modules wiring variables (`aws_region = ap-south-1`, `eks_cluster_name`, `oidc_provider_arn`).

**Rationale**: Constitution Principle V mandates permission boundary on every dynamic agent role. KMS private keys never leave HSM. Separating modules enables independent review of security-sensitive IAM vs. service IRSA bindings.

**Alternatives considered**:
- AWS CDK — team standard is Terraform per repo-structure doc.
- Inline policies in K8s annotations only — insufficient for boundary policy and KMS key policies.

---

## R6 — IRSA and least-privilege role matrix

**Decision**:

| ServiceAccount | IAM capabilities |
|----------------|------------------|
| `agentsec-identity-sa` | `kms:Sign`, `kms:GetPublicKey` on identity key; `iam:CreateRole`, `iam:PutRolePolicy`, `iam:AttachRolePolicy` with `PermissionsBoundary` enforced; `secretsmanager:*` read for platform creds (future) |
| `agentsec-broker-sa` | `kms:Sign`, `kms:GetPublicKey` on broker key; `sts:AssumeRole` on `arn:aws:iam::*:role/agentsec-agent-*` only |
| `agentsec-gateway-sa` | `kms:GetPublicKey` on identity + broker keys (JWT verification) |

**Rationale**: Matches HLD §5.2–5.3 and sprint ST-9.5–9.6. Broker never needs identity `kms:Sign`; Gateway never signs.

---

## R7 — Network segmentation

**Decision**: Default-deny egress on `agents` namespace; allow only `agentsec:8080/8443` and `kube-system:53`. `agentsec` namespace allows ingress from `agents` and `mcp`; egress to VPC endpoints for AWS APIs (STS, KMS, IAM, Secrets Manager, Bedrock). `sandboxes` and `mcp` namespaces created with platform labels; detailed sandbox netpol deferred Phase 3.

**Rationale**: Constitution Principle X (defense in depth). Partial manifest exists at `deploy/k8s/agents/networkpolicy.yaml` — extend with UDP 53 and complete namespace set.

---

## R8 — Local development stack

**Decision**: `docker-compose.yml` runs PostgreSQL 15, OpenFGA, Temporal, LocalStack (`sts`, `kms`, `secretsmanager`, `s3`) in `ap-south-1` default region. Align compose Postgres image from 16 → 15 for parity with production. Add Redis service for local rate-limit testing. `make dev-up` / `make dev-down` entry points.

**Rationale**: Repo-structure and user input specify this stack. LocalStack emulates KMS/STS for Identity and Broker development without AWS account access.

**Alternatives considered**:
- kind cluster for local K8s — heavier; compose sufficient for service dev; K8s manifests tested in CI with kind (future).

---

## R9 — Config and secret injection pattern

**Decision**: ConfigMaps for non-sensitive connection strings (Postgres host, Redis URL, OpenFGA gRPC endpoint, JWKS URL). External Secrets Operator or pre-provisioned K8s Secrets for TLS certs and DB passwords — no AWS long-lived keys in manifests. Service pods use IRSA for AWS API calls.

**Rationale**: Constitution Principle IV — no raw SaaS/platform secrets in agent-accessible namespaces. `agents` namespace receives only per-agent identity tokens via Identity Service–managed Secrets.

---

## R10 — OpenFGA database separation

**Decision**: Single PostgreSQL cluster hosts two logical databases (`agentsec`, `openfga`). OpenFGA connects to `openfga` database URI; application services connect to `agentsec`. OpenFGA schema managed by `openfga migrate` Job on deploy.

**Rationale**: HLD deployment topology shows one `postgres-agentsec` StatefulSet with both databases. Reduces operational surface for sprint; can split to dedicated instance later if load requires.
