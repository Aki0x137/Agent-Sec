# Feature Specification: Foundational Kubernetes and AWS Infrastructure

**Feature Branch**: `001-foundational-k8s-aws-infra`

**Created**: 2026-06-30

**Status**: Draft

**Input**: Provision the foundational Kubernetes and AWS infrastructure that every AgentSec service depends on, per docs/agentsec-sprint-plan.md Story-9. Namespaces agentsec, agents, mcp, sandboxes must exist with default-deny egress for the agents namespace except to agentsec on 8080/8443 and kube-system DNS. A PostgreSQL StatefulSet backs both the agentsec and openfga databases. Redis backs rate-limit state. Two KMS RSA_2048 keys exist for identity and broker signing, with an IAM permission boundary that denies iam:* and restricts sts:AssumeRole to agentsec-agent-* roles only.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Isolated Runtime Namespaces (Priority: P1)

As a platform engineer, I need four dedicated Kubernetes namespaces (`agentsec`, `agents`, `mcp`, `sandboxes`) with correct labels and network segmentation so that agent workloads cannot reach the internet or other platform namespaces directly — only the AgentSec control plane on approved ports.

**Why this priority**: Every AgentSec service and agent worker deployment blocks on namespace existence and network policy. Without default-deny egress on `agents`, a compromised agent can bypass the control plane entirely.

**Independent Test**: Deploy a test pod in the `agents` namespace and verify it can reach AgentSec Gateway on ports 8080/8443 and resolve DNS via kube-system, but cannot reach any other namespace or external endpoint.

**Acceptance Scenarios**:

1. **Given** the cluster is provisioned, **When** namespace manifests are applied, **Then** namespaces `agentsec`, `agents`, `mcp`, and `sandboxes` exist with `app.kubernetes.io/part-of: agentsec-platform` labels.
2. **Given** a pod in the `agents` namespace, **When** it attempts egress to the `agentsec` namespace on TCP 8080 or 8443, **Then** the connection succeeds.
3. **Given** a pod in the `agents` namespace, **When** it attempts egress to kube-system on UDP/TCP port 53 for DNS, **Then** the connection succeeds.
4. **Given** a pod in the `agents` namespace, **When** it attempts egress to any destination other than `agentsec` (ports 8080/8443) or kube-system DNS, **Then** the connection is denied by NetworkPolicy.
5. **Given** the `agentsec` namespace, **When** ingress arrives from `agents` or `mcp` namespaces, **Then** it is permitted; egress to AWS APIs is permitted via VPC endpoints.

---

### User Story 2 - Shared Data Layer for Control Plane Services (Priority: P1)

As a platform engineer, I need a PostgreSQL cluster and Redis instance deployed in the `agentsec` namespace so that Identity Service, Gateway, OpenFGA, and OPA rate-limiting can persist state before any application service goes live.

**Why this priority**: Story-2 (Gateway), Story-4 (Identity), Story-7 (OpenFGA), and Story-3 (OPA rate limits) all require database and cache endpoints on day one of Week 1.

**Independent Test**: Connect to PostgreSQL from a test pod in `agentsec` and confirm `agentsec` and `openfga` databases exist with required schema tables; connect to Redis and confirm read/write succeeds.

**Acceptance Scenarios**:

1. **Given** the PostgreSQL StatefulSet is deployed, **When** a connection is made to the primary instance, **Then** databases `agentsec` and `openfga` exist and are reachable from pods in the `agentsec` namespace.
2. **Given** the PostgreSQL deployment, **When** the primary pod fails, **Then** a replica is available for read failover (primary + single replica topology).
3. **Given** the init SQL ConfigMap is applied, **When** the databases are first created, **Then** tables `agentsec.audit_log`, `agentsec.agent_identities`, `agentsec.revoked_tokens`, and `agentsec.hitl_requests` exist.
4. **Given** the Redis Deployment is running, **When** a pod in `agentsec` writes a key with 1-hour TTL, **Then** the key is readable at `redis.agentsec.svc.cluster.local:6379`.
5. **Given** all stateful components, **When** reviewing deployment region, **Then** persistent storage is pinned to `ap-south-1` for DPDP data residency compliance.

---

### User Story 3 - Cryptographic Signing Keys and IAM Guardrails (Priority: P1)

As a security engineer, I need dedicated KMS signing keys for agent identity tokens and MCP capability tokens, plus an IAM permission boundary on all dynamically provisioned agent roles, so that no agent can escalate AWS privileges beyond the platform ceiling.

**Why this priority**: Constitution Principle V mandates `agentsec-agent-boundary` on every dynamically created agent role. Identity Service (Story-4) and Credential Broker (Story-5) cannot issue tokens without KMS keys and IRSA roles.

**Independent Test**: Attempt to create an agent IAM role without the permission boundary (must fail at SCP or provisioner level); verify Identity Service IRSA role can `kms:Sign` on identity key and Gateway can `kms:GetPublicKey`; verify boundary denies `iam:*` and blocks `sts:AssumeRole` to non-`agentsec-agent-*` roles.

**Acceptance Scenarios**:

1. **Given** KMS is provisioned, **When** reviewing keys, **Then** two RSA_2048 keys exist: `agentsec-identity-key` (agent JWT signing) and `agentsec-broker-key` (MCP capability token signing).
2. **Given** the identity key policy, **When** the Identity Service IRSA role calls `kms:Sign`, **Then** the operation succeeds; other roles are denied.
3. **Given** the broker key policy, **When** the Credential Broker IRSA role calls `kms:Sign`, **Then** the operation succeeds; the Gateway IRSA role can call `kms:GetPublicKey` for JWT verification.
4. **Given** the `agentsec-agent-boundary` IAM policy, **When** any principal attempts `iam:*` actions, **Then** the action is denied.
5. **Given** the `agentsec-agent-boundary` IAM policy, **When** an agent role attempts `sts:AssumeRole` to a role not matching `agentsec-agent-*`, **Then** the action is denied.
6. **Given** Identity Service provisions a new agent role, **When** `CreateRole` is called, **Then** `PermissionsBoundary` is set to `arn:aws:iam::{account}:policy/agentsec-agent-boundary`.

---

### User Story 4 - Service Identity and Deployment Readiness (Priority: P2)

As a platform engineer, I need IRSA-enabled ServiceAccounts, RBAC, ConfigMap/Secret templates, and baseline Deployment manifests for Gateway and Identity Service so that application teams can deploy services into a ready namespace on day one.

**Why this priority**: Enables parallel development — Dev-A can deploy Gateway and Identity while Dev-B works on OPA policies, without waiting for ad-hoc infra each sprint.

**Independent Test**: Apply deployment manifests for Gateway (3 replicas with OPA sidecar) and Identity (2 replicas); confirm pods reach Ready state with correct ServiceAccount annotations and probes passing.

**Acceptance Scenarios**:

1. **Given** IRSA is configured on the EKS cluster, **When** ServiceAccounts `agentsec-gateway-sa`, `agentsec-identity-sa`, and `agentsec-broker-sa` are created, **Then** each has the correct `eks.amazonaws.com/role-arn` annotation linking to its AWS IAM role.
2. **Given** the Identity Service ServiceAccount, **When** reviewing RBAC, **Then** a ClusterRole grants `secrets: create, update, get` on namespace `agents` for identity token distribution.
3. **Given** Gateway deployment manifest, **When** applied, **Then** 3 replicas run with `agentsec-gateway` and `opa` sidecar containers, liveness/readiness probes, and resource limits defined.
4. **Given** Identity deployment manifest, **When** applied, **Then** 2 replicas run with liveness/readiness probes and resource limits.
5. **Given** the full `agentsec` namespace manifests, **When** packaged as Helm chart or Kustomize overlay, **Then** a single command deploys the entire namespace baseline reproducibly.

---

### Edge Cases

- What happens when the PostgreSQL primary pod is unavailable? Replica must be reachable for read queries; write availability depends on failover configuration documented in runbook.
- What happens when Redis is unavailable? OPA rate-limit evaluation degrades; Gateway MUST fail-closed (503) per Constitution Principle I — rate-limit state unavailability is treated as a policy dependency failure.
- What happens when a pod in `agents` namespace tries to reach `mcp` or `sandboxes` directly? NetworkPolicy MUST deny; all tool traffic routes through AgentSec Gateway only.
- What happens when KMS key rotation occurs? Services MUST continue validating tokens using cached public keys (24h cache) without restart, per platform key rotation design.
- What happens when an engineer attempts to provision an agent IAM role without the permission boundary? Provisioning MUST fail; no agent role may exist without the boundary attached.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: System MUST provision Kubernetes namespaces `agentsec`, `agents`, `mcp`, and `sandboxes` with consistent platform labels.
- **FR-002**: System MUST enforce default-deny egress NetworkPolicy on namespace `agents`, permitting egress only to namespace `agentsec` on TCP ports 8080 and 8443, and to namespace `kube-system` on port 53 (DNS).
- **FR-003**: System MUST enforce NetworkPolicy on namespace `agentsec` allowing ingress from `agents` and `mcp` namespaces and egress to AWS APIs via VPC endpoints.
- **FR-004**: System MUST deploy a PostgreSQL StatefulSet in namespace `agentsec` with primary and single-replica topology, 50 Gi persistent volume, and region pinned to `ap-south-1`.
- **FR-005**: System MUST create databases `agentsec` and `openfga` on the PostgreSQL cluster, with init schema for `agentsec.audit_log`, `agentsec.agent_identities`, `agentsec.revoked_tokens`, and `agentsec.hitl_requests`.
- **FR-006**: System MUST deploy a Redis instance in namespace `agentsec` accessible at a stable cluster DNS name on port 6379 for OPA rate-limit state (no persistence required).
- **FR-007**: System MUST provision two KMS RSA_2048 asymmetric keys: one for Identity Service agent JWT signing, one for Credential Broker MCP capability token signing.
- **FR-008**: KMS key policies MUST grant `kms:Sign` to the respective service IRSA roles and `kms:GetPublicKey` to Gateway and MCP Registry IRSA roles as appropriate.
- **FR-009**: System MUST create IAM policy `agentsec-agent-boundary` that denies all `iam:*` actions and denies `sts:AssumeRole` to any role not matching the `agentsec-agent-*` naming pattern.
- **FR-010**: All dynamically provisioned agent IAM roles MUST attach `agentsec-agent-boundary` as their permissions boundary; roles without the boundary MUST NOT be creatable.
- **FR-011**: System MUST provision IRSA ServiceAccounts for Gateway, Identity Service, and Credential Broker with least-privilege IAM role bindings.
- **FR-012**: Identity Service MUST have ClusterRole RBAC permitting Secret create/update/get in namespace `agents` for identity token distribution.
- **FR-013**: System MUST provide ConfigMap and Secret templates for each AgentSec service (connection strings, KMS key ARNs, TLS cert references).
- **FR-014**: System MUST provide baseline Deployment manifests for Gateway (3 replicas, OPA sidecar co-located) and Identity Service (2 replicas) with probes and resource limits.
- **FR-015**: System MUST package the full `agentsec` namespace baseline as a Helm chart or Kustomize overlay for reproducible single-command deployment.
- **FR-016**: Gateway Deployment MUST include a HorizontalPodAutoscaler (min 3, max 10, CPU target 70%).

### Key Entities

- **Namespace**: Logical isolation boundary for AgentSec control plane (`agentsec`), agent runtimes (`agents`), MCP integrations (`mcp`), and code sandboxes (`sandboxes`).
- **NetworkPolicy**: Egress/ingress rules enforcing that agent workloads communicate only with the AgentSec control plane on approved ports.
- **PostgreSQL Cluster**: Shared persistent store hosting `agentsec` application data and `openfga` authorization relationship data.
- **Redis Instance**: Ephemeral rate-limit counter store keyed per agent per hour.
- **KMS Signing Key**: Asymmetric key used exclusively for signing agent identity tokens or MCP capability tokens; private key never leaves KMS HSM.
- **IAM Permission Boundary**: Hard ceiling policy (`agentsec-agent-boundary`) attached to every dynamically created agent IAM role, preventing privilege escalation beyond platform-defined limits.
- **IRSA ServiceAccount**: Kubernetes ServiceAccount linked to an AWS IAM role via EKS OIDC, enabling pods to call AWS APIs without long-lived credentials in-cluster.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Platform engineers can deploy the full namespace baseline (namespaces, NetworkPolicies, PostgreSQL, Redis, ServiceAccounts) in a single reproducible apply operation.
- **SC-002**: 100% of test pods in the `agents` namespace are blocked from egress to destinations outside `agentsec` (ports 8080/8443) and kube-system DNS within 5 minutes of NetworkPolicy application.
- **SC-003**: PostgreSQL primary and replica are both reachable from `agentsec` namespace pods; both `agentsec` and `openfga` databases accept connections with required init tables present.
- **SC-004**: Redis accepts read/write operations from `agentsec` namespace pods at the documented cluster DNS endpoint.
- **SC-005**: Identity Service and Credential Broker IRSA roles can sign with their respective KMS keys; Gateway can retrieve public keys for verification — verified by a smoke test within 10 minutes of provisioning.
- **SC-006**: Attempting to create an agent IAM role without `agentsec-agent-boundary` fails; attempting `iam:CreateUser` or `sts:AssumeRole` to a non-`agentsec-agent-*` role from within the boundary is denied.
- **SC-007**: Gateway and Identity Service pods reach Ready state with all probes passing when deployed against this infrastructure baseline.
- **SC-008**: All persistent stateful storage for this feature is deployed in `ap-south-1`, satisfying DPDP data residency requirements.

## Assumptions

- An EKS cluster in `ap-south-1` with IRSA (OIDC provider) is already provisioned or will be provisioned as a prerequisite outside this story.
- VPC endpoints for AWS APIs (STS, KMS, IAM, Secrets Manager) are available or will be configured to support `agentsec` namespace egress without public internet routing.
- TLS certificates for Gateway `:8443` termination will be provisioned via cert-manager or a pre-created Kubernetes Secret referenced by deployment manifests.
- PostgreSQL version 15 and Redis version 7 are acceptable defaults per sprint plan.
- The `sandboxes` namespace is created with labels but detailed sandbox NetworkPolicy rules are deferred to Phase 3 (gVisor hardening).
- AWS Network Firewall domain allowlist (VPC-level egress) is explicitly out of scope for this story and deferred per sprint plan.
- Application service container images (Gateway, Identity, OPA sidecar) are built in separate stories; this story provides only infrastructure and deployment skeleton manifests.

## Dependencies

- **Story-2 (Gateway)**: Requires TLS secret, OPA sidecar slot, and PostgreSQL/Redis endpoints from this story.
- **Story-3 (OPA)**: Requires Redis for rate-limit state and bundle-server deployment slot in `agentsec` namespace.
- **Story-4 (Identity Service)**: Requires KMS identity key, IAM provisioner permissions, PostgreSQL, and agents-namespace Secret RBAC.
- **Story-5 (Credential Broker)**: Requires KMS broker key and broker IRSA ServiceAccount with `sts:AssumeRole` on `agentsec-agent-*` roles.
- **Story-7 (OpenFGA)**: Requires `openfga` database on the PostgreSQL cluster.
- **Constitution Principles V, VII, X**: IAM boundary enforcement, `ap-south-1` residency, and defense-in-depth network segmentation are constitutional requirements satisfied by this story.

## Out of Scope

- Application business logic for Gateway, Identity, Credential Broker, or OpenFGA services.
- OPA Rego policy content (lives in separate `agentsec-policies` repository per Constitution Principle VI).
- IRSA Tier-2 per-agent ServiceAccounts and dedicated agent Deployments (Phase 3).
- gVisor RuntimeClass, Wasm sandboxing, and AWS Network Firewall domain allowlist (Phase 3).
- MutatingWebhookConfiguration sidecar injection.
- Production monitoring, alerting, and backup automation (documented as follow-up operational tasks).
