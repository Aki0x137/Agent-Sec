# Data Model: Foundational Infrastructure

**Feature**: `001-foundational-k8s-aws-infra`  
**Date**: 2026-06-30

This document models infrastructure entities, their attributes, relationships, and lifecycle — not application domain objects.

---

## Kubernetes Namespaces

| Field | Type | Constraints |
|-------|------|-------------|
| `name` | enum | `agentsec`, `agents`, `mcp`, `sandboxes` |
| `labels.app.kubernetes.io/part-of` | string | `agentsec-platform` |
| `labels.agentsec.io/region` | string | `ap-south-1` (agentsec only) |

**Relationships**: `agents` pods egress → `agentsec` services only (8080/8443). `mcp` pods ingress → `agentsec` Gateway. `sandboxes` isolated; netpol TBD Phase 3.

**Lifecycle**: Created once per cluster; deleted only on cluster teardown.

---

## NetworkPolicy (`agents-egress-agentsec-only`)

| Field | Type | Constraints |
|-------|------|-------------|
| `namespace` | string | `agents` |
| `policyTypes` | list | `[Egress]` |
| `egress[0].to` | namespaceSelector | `kubernetes.io/metadata.name: agentsec` |
| `egress[0].ports` | list | TCP 8080, 8443 |
| `egress[1].to` | namespaceSelector | `kubernetes.io/metadata.name: kube-system` |
| `egress[1].ports` | list | TCP 53, UDP 53 |

**Validation**: Implicit default-deny for all other egress when policy is applied to all pods (`podSelector: {}`).

---

## NetworkPolicy (`agentsec-ingress-control-plane`)

| Field | Type | Constraints |
|-------|------|-------------|
| `ingress.from` | namespaceSelector | `agents`, `mcp` |
| `egress.to` | CIDR / endpoint | VPC endpoints for AWS APIs |

---

## PostgreSQL Cluster (`postgres-agentsec`)

| Field | Type | Constraints |
|-------|------|-------------|
| `engine_version` | string | `15` |
| `topology` | enum | `primary + 1 replica` |
| `storage_class` | string | `gp3` |
| `volume_size_gi` | int | `50` per pod |
| `region` | string | `ap-south-1` |
| `namespace` | string | `agentsec` |
| `service_primary` | DNS | `postgres-agentsec.agentsec.svc.cluster.local:5432` |
| `service_replica` | DNS | `postgres-agentsec-replica.agentsec.svc.cluster.local:5432` (read) |

### Logical Databases

| Database | Owner workloads | Bootstrap |
|----------|-----------------|-----------|
| `agentsec` | Gateway, Identity, Audit, HITL | `migrations/agentsec/001_init.up.sql` |
| `openfga` | OpenFGA | `CREATE DATABASE openfga` + `openfga migrate` Job |

### Bootstrap Tables (agentsec database)

Aligned with existing migration + sprint plan (Story-8/10 will extend):

| Table | Schema | Purpose |
|-------|--------|---------|
| `audit_ledger` | `agentsec` | Append-only hash-chained audit (constitution §II) |
| `agents` | `agentsec` | Agent identity registry |
| `agent_identities` | `agentsec` | Planned Story-4 — stub in init ConfigMap optional |
| `revoked_tokens` | `agentsec` | JWT revocation list |
| `hitl_requests` | `agentsec` | HITL approval queue |

**State transitions**: StatefulSet pods `Pending → Running`; PVC `Bound`; replica lag monitored but auto-failover out of scope.

---

## Redis (`redis`)

| Field | Type | Constraints |
|-------|------|-------------|
| `version` | string | `7` |
| `persistence` | bool | `false` |
| `service_dns` | string | `redis.agentsec.svc.cluster.local:6379` |
| `key_pattern` | string | `agentsec:rate:{agent_id}:hourly` |
| `default_ttl` | duration | `1h` |

---

## KMS Signing Keys

| Key alias | Algorithm | Signer (IRSA role) | Verifier roles |
|-----------|-----------|-------------------|----------------|
| `agentsec-identity-key` | RSA_2048 | `agentsec-identity-sa` | `agentsec-gateway-sa` |
| `agentsec-broker-key` | RSA_2048 | `agentsec-broker-sa` | `agentsec-gateway-sa`, MCP Registry IRSA (future) |

**Attributes**: `multi_region = false`, `region = ap-south-1`, key rotation enabled, private key non-exportable.

---

## IAM Permission Boundary (`agentsec-agent-boundary`)

| Statement | Effect | Action | Resource |
|-----------|--------|--------|----------|
| Deny IAM mutation | DENY | `iam:*` | `*` |
| Deny cross-role AssumeRole | DENY | `sts:AssumeRole` | `*` except `arn:aws:iam::*:role/agentsec-agent-*` |

**Attachment rule**: REQUIRED on every `iam:CreateRole` for agent roles (`agentsec-agent-{agent_id}` naming per constitution §V).

---

## IRSA ServiceAccounts

| ServiceAccount | Namespace | Annotation | IAM role name |
|----------------|-----------|------------|---------------|
| `agentsec-gateway-sa` | `agentsec` | `eks.amazonaws.com/role-arn` | `agentsec-gateway-role` |
| `agentsec-identity-sa` | `agentsec` | `eks.amazonaws.com/role-arn` | `agentsec-identity-role` |
| `agentsec-broker-sa` | `agentsec` | `eks.amazonaws.com/role-arn` | `agentsec-broker-role` |

### Identity Service RBAC (ClusterRole)

| Resource | Namespace | Verbs |
|----------|-----------|-------|
| `secrets` | `agents` | `create`, `update`, `get` |

---

## Gateway Deployment Skeleton

| Field | Value |
|-------|-------|
| `replicas` | 3 (HPA min 3, max 10, CPU 70%) |
| `containers` | `agentsec-gateway`, `opa` (sidecar, localhost) |
| `ports` | 8443 (TLS), 8080 (health/metrics) |
| `probes` | `/healthz`, `/readyz` |

---

## Identity Deployment Skeleton

| Field | Value |
|-------|-------|
| `replicas` | 2 |
| `ports` | 8080 |
| `probes` | `/healthz`, `/readyz` |

---

## ConfigMap / Secret Keys (per service)

See `contracts/config-keys.md` for the full key contract.

---

## Entity Relationship Diagram

```mermaid
erDiagram
    NAMESPACE_AGENTSEC ||--o{ POSTGRES : hosts
    NAMESPACE_AGENTSEC ||--o{ REDIS : hosts
    NAMESPACE_AGENTSEC ||--o{ GATEWAY_DEPLOY : hosts
    NAMESPACE_AGENTSEC ||--o{ IDENTITY_DEPLOY : hosts
    POSTGRES ||--|{ DB_AGENTSEC : contains
    POSTGRES ||--|{ DB_OPENFGA : contains
    KMS_IDENTITY_KEY ||--o{ IDENTITY_DEPLOY : signs_for
    KMS_BROKER_KEY ||--o{ BROKER_SA : signs_for
    IAM_BOUNDARY ||--o{ AGENT_IAM_ROLE : caps
    IRSA_IDENTITY ||--o{ IDENTITY_DEPLOY : authenticates
    IRSA_GATEWAY ||--o{ GATEWAY_DEPLOY : authenticates
    NAMESPACE_AGENTS ||--o{ NETPOL_AGENTS : enforces
    NAMESPACE_AGENTS }o--|| NAMESPACE_AGENTSEC : egress_allowed
```
