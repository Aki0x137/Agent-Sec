# Implementation Plan: Foundational Kubernetes and AWS Infrastructure

**Branch**: `001-foundational-k8s-aws-infra` | **Date**: 2026-06-30 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `/specs/001-foundational-k8s-aws-infra/spec.md`

## Summary

Provision the shared platform layer every AgentSec microservice depends on: four isolated Kubernetes namespaces with default-deny egress on `agents`, PostgreSQL 15 (primary + replica on gp3, `ap-south-1`), Redis for OPA rate limits, two KMS RSA_2048 signing keys, IAM permission boundary `agentsec-agent-boundary`, IRSA ServiceAccounts, and skeleton Deployments for Gateway and Identity. Delivered as a Go monorepo (`go.work`, `services/`, `internal/`) with Helm charts + Kustomize overlays under `deploy/k8s/` and Terraform under `deploy/terraform/`. Local dev via `docker-compose.yml` (postgres, openfga, temporal, localstack, redis).

## Technical Context

**Language/Version**: Go 1.24 (monorepo services); HCL Terraform 1.5+; Kubernetes 1.28+ (EKS)

**Primary Dependencies**: Helm 3, Kustomize, AWS EKS IRSA, PostgreSQL 15, Redis 7, OpenFGA, Temporal, LocalStack (local AWS emulation)

**Storage**: PostgreSQL 15 StatefulSet (gp3 EBS 50 Gi × 2 pods); Redis 7 ephemeral; KMS keys in `ap-south-1`

**Testing**: `kubectl` netpol verification jobs, Terraform `validate`/`plan`, Helm template lint, integration smoke tests in `tests/infra/` (kind optional)

**Target Platform**: AWS EKS `ap-south-1`; local Linux/macOS via Docker Compose

**Project Type**: Platform infrastructure (K8s manifests + Terraform + monorepo scaffold)

**Performance Goals**: Redis in-cluster for <5ms rate-limit reads; OPA sidecar localhost for <5ms policy eval; Postgres connection pooling via service DNS

**Constraints**: DPDP data residency (`ap-south-1`); agents namespace default-deny egress; IAM boundary on all agent roles; no `.rego` in platform repo; fail-closed on Redis unavailability for rate limits

**Scale/Scope**: Sprint Story-9 — 4 namespaces, 1 Postgres cluster (2 DBs), 1 Redis, 3 IRSA roles, 2 KMS keys, 2 service deployment skeletons (Gateway 3 replicas + HPA, Identity 2 replicas)

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

| Principle | Gate question | Status |
|-----------|--------------|--------|
| I — Fail-Closed | Does this change add any code path that succeeds when OPA, OpenFGA, or Bedrock Guardrails is unreachable? | ✅ No violation — infra only; Gateway config sets `FAIL_CLOSED_ON_REDIS_ERROR=true` |
| II — Async Audit | Are any audit writes synchronous on the Gateway hot path? | ✅ No violation — Postgres RLS/bootstrap supports async audit library; no sync path added |
| III — Latency | Does any new synchronous external call appear on the critical path without a benchmarked p99 proof? | ✅ No violation — Redis and OPA co-located; no new hot-path hops |
| IV — No Raw Credentials | Are any SaaS secrets injected as env vars, K8s Secrets, or in-code literals? | ✅ No violation — IRSA for AWS; DB passwords in K8s Secrets only in `agentsec` namespace |
| V — IAM Boundary | Do all new `CreateRole` calls include `PermissionsBoundary: agentsec-agent-boundary`? | ✅ Confirmed — Terraform boundary policy + Identity ConfigMap contract |
| VI — Policy Decoupling | Does this service PR include any `.rego` file? Does it trigger on policy repo changes? | ✅ No violation — no Rego in `deploy/` or `services/` |
| VII — Change History | Are Conventional Commits used? Is squash merge to `main` avoided? | ✅ Confirmed — infra changes use `infra:` prefix commits |
| VIII — Content Inspection | Are Steps 0 and 7 present in any Gateway pipeline modification? Is inspection `risk_tier`-gated? | ✅ No violation — Gateway skeleton only; no pipeline logic change |
| IX — Non-Escalation | Does any subagent derivation grant scopes beyond the parent manifest? | ✅ N/A — no identity logic in this story |
| X — Defense in Depth | Are new resources covered by IAM boundary + OPA rule + OpenFGA tuple + NetworkPolicy? | ✅ Confirmed — NetworkPolicy + IAM boundary in scope; OPA/FGA wired in Stories 3/7 |

**Post-design re-check (Phase 1)**: All gates pass. Infrastructure enables downstream constitutional compliance without introducing violations.

## Project Structure

### Documentation (this feature)

```text
specs/001-foundational-k8s-aws-infra/
├── plan.md              # This file
├── research.md          # Phase 0 — technology decisions
├── data-model.md        # Phase 1 — infra entity model
├── quickstart.md        # Phase 1 — deploy and verify guide
├── contracts/           # Phase 1 — service discovery, TF outputs, config keys
│   ├── service-discovery.md
│   ├── terraform-outputs.md
│   └── config-keys.md
└── tasks.md             # Phase 2 (/speckit-tasks — not yet generated)
```

### Source Code (repository root)

```text
agentsec-platform/                    # This repo (Agent-Sec)
├── go.work                           # Go workspace — services + internal + cli + sdk/go
├── services/
│   ├── gateway/                      # Skeleton Deployment target (Story-2)
│   ├── identity/                     # Skeleton Deployment target (Story-4)
│   ├── credential-broker/            # IRSA SA only this story (Story-5)
│   ├── bundle-server/
│   ├── content-inspection/
│   ├── code-shield/
│   └── hitl/
├── internal/
│   ├── audit/
│   ├── auth/
│   ├── middleware/
│   └── types/
├── deploy/
│   ├── k8s/
│   │   ├── agentsec/                 # Namespace, Postgres, Redis, Gateway, Identity, RBAC
│   │   │   ├── base/
│   │   │   └── overlays/{dev,staging,prod}/
│   │   ├── agents/                   # Namespace + default-deny NetworkPolicy
│   │   ├── mcp/                      # Namespace
│   │   └── sandboxes/                # Namespace (netpol deferred)
│   ├── helm/
│   │   └── agentsec-platform/        # Umbrella chart wrapping agentsec namespace
│   └── terraform/
│       ├── modules/
│       │   ├── kms/
│       │   ├── iam-boundary/
│       │   └── irsa/
│       └── environments/{dev,staging,prod}/
├── migrations/
│   ├── agentsec/001_init.up.sql
│   └── openfga/001_init.up.sql
├── docker-compose.yml                # postgres, openfga, temporal, localstack, redis
├── Makefile
└── scripts/
    └── dev-setup.sh
```

**Structure Decision**: Matches `docs/agentsec-repo-structure.md`. This story primarily delivers `deploy/` artifacts and validates `docker-compose.yml`; Go services remain skeletons consumed by Stories 2–7. Existing partial manifests (`deploy/k8s/agents/networkpolicy.yaml`, `deploy/k8s/agentsec/namespace.yaml`) are extended, not replaced.

## Phase 0: Research — Complete

See [research.md](./research.md). All technical choices resolved; no `NEEDS CLARIFICATION` items remain.

Key decisions:
- Helm + Kustomize dual packaging
- PostgreSQL 15 StatefulSet primary + 1 replica on gp3
- Terraform modules for KMS, IAM boundary, IRSA
- LocalStack for local KMS/STS; align compose Postgres to v15

## Phase 1: Design — Complete

| Artifact | Path | Status |
|----------|------|--------|
| Infrastructure data model | [data-model.md](./data-model.md) | ✅ |
| Service discovery contract | [contracts/service-discovery.md](./contracts/service-discovery.md) | ✅ |
| Terraform outputs contract | [contracts/terraform-outputs.md](./contracts/terraform-outputs.md) | ✅ |
| Config/Secret key contract | [contracts/config-keys.md](./contracts/config-keys.md) | ✅ |
| Quickstart guide | [quickstart.md](./quickstart.md) | ✅ |

## Implementation Phases (for `/speckit-tasks`)

### Phase A — Terraform foundation (`deploy/terraform/`)

1. `modules/iam-boundary` — `agentsec-agent-boundary` policy document
2. `modules/kms` — identity + broker RSA_2048 keys with scoped key policies
3. `modules/irsa` — gateway, identity, broker roles + OIDC trust
4. `environments/dev` root module with outputs per contract

### Phase B — Kubernetes namespaces and network (`deploy/k8s/`)

1. Complete `sandboxes/namespace.yaml`; unify labels across all four namespaces
2. Extend `agents/networkpolicy.yaml` — add UDP 53 for DNS
3. Add `agentsec/netpol-agentsec.yaml` — ingress from agents/mcp, egress to VPC endpoints
4. Kustomize `base/` + `overlays/dev/` per namespace

### Phase C — Data layer (`deploy/k8s/agentsec/`)

1. PostgreSQL 15 StatefulSet + gp3 PVC + primary/replica Services
2. Init ConfigMap: create `openfga` DB; mount `migrations/agentsec/001_init.up.sql`
3. Redis 7 Deployment + Service
4. OpenFGA migrate Job (uses `openfga` database)

### Phase D — Service identity and deployments

1. ServiceAccounts with IRSA annotations (values from Terraform outputs)
2. ClusterRole for Identity → `agents` namespace Secrets
3. ConfigMap templates per [contracts/config-keys.md](./contracts/config-keys.md)
4. Gateway Deployment (3 replicas, OPA sidecar container, probes, HPA)
5. Identity Deployment (2 replicas, probes)
6. Helm chart `deploy/helm/agentsec-platform/` wiring above

### Phase E — Local dev parity

1. Update `docker-compose.yml`: Postgres 15, add Redis, fix migration mount path
2. `scripts/dev-setup.sh` — LocalStack KMS key bootstrap for local signing
3. `make dev-up` verification targets in Makefile

### Phase F — Verification

1. Netpol test script (agents pod → gateway OK, → external DENY)
2. Terraform + Helm CI lint in `.github/workflows/pr-checks.yml`
3. Document outputs in quickstart

## Complexity Tracking

> No constitution violations requiring justification.

| Violation | Why Needed | Simpler Alternative Rejected Because |
|-----------|------------|-------------------------------------|
| — | — | — |

## Dependencies and Risks

| Risk | Mitigation |
|------|------------|
| EKS OIDC not configured | Document prerequisite in quickstart; Terraform fails fast without `eks_oidc_provider_url` |
| gp3 StorageClass missing | Helm values allow `storageClass` override; CI checks cluster capabilities |
| Postgres failover manual | Document in quickstart; Patroni/CNPG deferred post-sprint |
| Schema drift (audit_ledger vs audit_log) | Align migrations in Story-10; infra applies existing `001_init.up.sql` |
| LocalStack KMS parity gaps | Identity dev uses LocalStack bootstrap script; prod uses real KMS |

## Next Step

Run `/speckit-tasks` to generate dependency-ordered implementation tasks from the phases above.
