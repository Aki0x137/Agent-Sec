<!--
SYNC IMPACT REPORT
==================
Version change: [template placeholder] → 1.0.0
Added sections:
  - Core Principles (I–X)
  - Authorization & Credential Architecture
  - Compliance & Audit Requirements
  - Repository & Deployment Governance
  - Development Workflow & Quality Gates
  - Governance

Templates updated:
  ✅ .specify/templates/plan-template.md — Constitution Check gates aligned with principles I–X
  ✅ .specify/templates/tasks-template.md — Security hardening phase aligned with content inspection and audit principles
  ⚠ .specify/templates/spec-template.md — No structural changes required; compliance sections reference this constitution

Deferred items:
  - TODO(RATIFICATION_DATE): Confirm project inception date if earlier than 2026-06-30
-->

# AgentSec Constitution

## Core Principles

### I. Fail-Closed Authorization (NON-NEGOTIABLE)

Every authorization dependency — OPA, OpenFGA, Bedrock Guardrails — MUST fail closed.
If any dependency is unreachable or returns an error, the Gateway MUST return HTTP 503 and
deny the request. Silent passthrough on dependency failure is categorically prohibited.
There is no open-fail mode at any step in the 7-step enforcement pipeline.

**Rationale**: An AI agent operating without authorization enforcement is more dangerous than
an outage. Availability is secondary to correctness. Operators MUST be alerted on 503 spikes;
SLO degradation is preferable to a security boundary collapse.

**Implementation contract**:
- OPA sidecar unreachable → return 503, write `OPA_UNAVAILABLE` audit entry, do not proceed.
- OpenFGA cluster unreachable → return 503, write `FGA_UNAVAILABLE` audit entry, do not proceed.
- Bedrock Guardrails timeout (300 ms circuit breaker) → return 503, write `GUARD_UNAVAILABLE` audit entry.
- No code path MAY skip any step because a downstream is slow or erroring.

### II. Append-Only, Hash-Chained, Async Audit (NON-NEGOTIABLE)

All audit writes MUST be append-only (no UPDATE, no DELETE), hash-chained (each row stores
`SHA-256(prev_row_hash || current_row_content)`), and written asynchronously via a buffered
channel. Audit writes MUST NOT block the critical request path.

**Rationale**: Audit immutability is a SEBI CSCRF requirement. Synchronous audit writes on
the hot path would create back-pressure that degrades latency — violating Principle III —
and creates incentive to skip writes under load, defeating the audit's purpose.

**Implementation contract**:
- `internal/audit` MUST implement a buffered channel writer with batch PostgreSQL INSERT.
- The channel buffer MUST be sized to absorb at least 10 seconds of peak request volume
  before back-pressure propagates.
- If the buffer is full, the oldest entries MUST be dropped with a metric increment on
  `agentsec_audit_dropped_total`; the request MUST NOT be blocked or failed.
- Row-level security MUST grant INSERT only; no role used by the application may UPDATE or
  DELETE audit rows.
- The chain MUST be verifiable offline via `agentsec audit verify`.

### III. Hard Latency Budgets (NON-NEGOTIABLE)

Latency on the non-HITL enforcement path MUST satisfy all of the following hard constraints:

| Step | Limit | Mechanism |
|------|-------|-----------|
| JWT validation | < 1 ms | In-process, RS256 via KMS public key cached |
| OPA evaluation | < 5 ms | Co-located sidecar, localhost gRPC |
| OpenFGA check | < 10 ms | In-cluster gRPC, connection pool |
| HITL pass-through | < 5 ms | In-process DB read on cached decision |
| **Total non-HITL path** | **< 250 ms** | Above + STS AssumeRole (50–200 ms, 15-min cache) |

**Rationale**: AgentSec is in the critical path of every agent tool call. Exceeding these
budgets makes the platform the bottleneck, creating pressure to route around it.

**Implementation contract**:
- OPA MUST run as a co-located sidecar (same pod as the Gateway); no remote OPA calls on
  the hot path.
- STS credentials MUST be cached for their full 15-minute lifetime; no re-fetch before
  expiry unless a rotation is triggered.
- Any code change that introduces a synchronous external call on the critical path MUST
  carry a latency impact analysis in the PR description.
- p99 latency MUST be tracked per-step via Prometheus histograms and included in every
  service SLO.

### IV. Agents Never Receive Raw SaaS Credentials (NON-NEGOTIABLE)

Agents MUST never receive raw SaaS credentials (API keys, PATs, OAuth refresh tokens, or
platform private keys). The only credentials an agent MUST ever receive are:
- Short-lived AWS STS sessions (15-minute TTL, session-tagged with `AgentId`/`TenantId`/`WorkflowId`).
- Scoped capability JWTs issued by the Credential Broker (≤1-hour TTL, signed RS256 via KMS).

**Rationale**: Long-lived credentials in agent memory are exfiltration targets. A compromised
agent with a PAT can exfiltrate data indefinitely; a compromised agent with a 15-minute STS
session is bounded in time and scope. The MCP Registry exchanges the capability JWT for a
downstream OAuth installation token — the agent never sees that token.

**Implementation contract**:
- AWS Secrets Manager MUST store all platform SaaS credentials. No SaaS secret MAY be
  injected as a pod environment variable or Kubernetes Secret accessible to agent namespaces.
- The Credential Broker MUST be the only component that reads from Secrets Manager.
- Capability JWTs MUST encode only the tools and repository scopes declared in the agent's
  manifest; the Credential Broker MUST reject issuance requests that exceed manifest scope.
- The MCP Registry MUST strip capability JWTs before forwarding to upstream SaaS APIs.

### V. IAM Permission Boundary on Every Dynamically Provisioned Role (NON-NEGOTIABLE)

Every IAM role created dynamically by the Identity Service for an agent MUST reference the
`agentsec-agent-boundary` permission boundary. No agent role MAY be created without this
boundary. No shared IAM role MAY be used for tool calls across multiple agents.

**Rationale**: The permission boundary is the hard ceiling that prevents a misconfigured
manifest from granting an agent AWS permissions wider than the platform policy allows.
Without it, a single OPA or OpenFGA misconfiguration could escalate an agent to full account
access. Shared IAM roles eliminate per-agent attribution in CloudTrail and make blast-radius
analysis impossible after an incident.

**Implementation contract**:
- The Identity Service MUST pass `PermissionsBoundary: arn:aws:iam::{account}:policy/agentsec-agent-boundary`
  on every `CreateRole` call. Any `CreateRole` call without this boundary MUST be rejected
  at the IAM SCP level as a defense-in-depth backstop.
- Role naming MUST follow `agent-{name}-{resource}-{permission}` convention.
- The Credential Broker MUST tag every STS `AssumeRole` call with `AgentId`, `TenantId`,
  `WorkflowId`, and `ResourceType` for CloudTrail attribution.
- Per-tenant UUID `ExternalId` MUST be used on all `AssumeRole` calls to prevent confused-deputy
  attacks (see AWS docs IAM confused-deputy).

### VI. Policy-Code Deployment Decoupling (NON-NEGOTIABLE)

OPA Rego policies MUST live in the `agentsec-policies` repository, separate from the platform
monorepo (`agentsec-platform`). A service code change MUST NOT trigger a policy redeploy.
A policy change MUST NOT trigger a service redeploy.

**Rationale**: Policy changes and service changes have different risk profiles, different
reviewers, and different rollback procedures. `git revert` on a policy repo is a one-liner
that takes effect within 60 seconds via the bundle pull cycle; a service redeploy is a
structured pipeline with canary stages. Conflating them increases coordination overhead and
creates audit noise that SEBI reviewers must parse.

**Implementation contract**:
- All Rego policies (`.rego`) MUST reside in `agentsec-policies/policies/`.
- Every merge to `main` in `agentsec-policies` MUST trigger a GitHub Actions workflow that:
  (a) runs `opa test .` with 100% pass requirement,
  (b) signs the bundle with KMS-backed key (`opa build --signing-key`),
  (c) uploads the signed bundle to S3.
- The `agentsec-bundle-server` MUST poll the S3 artifact every 60 seconds and serve updated
  bundles to the OPA sidecar without any service restart.
- The `agentsec-platform` CI pipeline MUST NOT reference any Rego file; it MUST only test
  that the OPA sidecar accepts a valid signed bundle.
- PRs to `agentsec-policies` MUST require review from the security/policy team; platform
  engineers' approvals alone are insufficient.
- Bundle signature verification MUST be enforced on the OPA sidecar; unsigned or tampered
  bundles MUST be rejected.

### VII. Minimal-Noise Auditable Change History (SEBI CSCRF / DPDP)

Both `agentsec-platform` and `agentsec-policies` MUST maintain a minimal-noise, reviewable
change history that satisfies SEBI CSCRF and DPDP India requirements.

**Rationale**: SEBI's Cyber Security and Cyber Resilience Framework requires an immutable
and reviewable history of changes to systems that access financial data. DPDP India requires
data-handling changes to be auditable. Commit squash merges, force-pushes to main, and
co-mingled policy+code changes all degrade auditability.

**Implementation contract**:
- `main` branches in both repos MUST be protected: no force-push, no direct commit, PR
  required with at least one approval.
- Merge commits MUST be used (no squash on `main`) to preserve granular authorship.
- Commit messages MUST follow Conventional Commits (`feat:`, `fix:`, `security:`, `policy:`)
  for machine-parseable audit exports.
- Audit log retention MUST be configured per `risk_tier`: 90 days for `low`, 1 year for
  `medium`, 3 years for `high`, 6 years for `critical` (SEBI CSCRF 6-year recommendation
  for systems adjacent to financial data).
- All stateful components (PostgreSQL audit ledger, OpenFGA store, Secrets Manager, KMS keys)
  MUST be deployed exclusively in `ap-south-1` for DPDP data residency.

### VIII. Content Inspection Is Always-On at Every Risk Tier

Bedrock Guardrails content inspection (prompt injection, PII detect/block/mask) and CodeShield
static analysis MUST run on every request regardless of agent `risk_tier`. Neither control
MAY be disabled by an agent manifest configuration.

**Rationale**: Prompt injection attacks do not correlate with a manifest's declared risk tier —
a `low`-tier agent processing external data is as susceptible as a `critical`-tier one.
Making inspection conditional on tier creates a bypass surface.

**Implementation contract**:
- Step 0 (input guard) and Step 7 (output guard) of the Gateway pipeline MUST execute on
  every tool call request, before JWT validation and after credential dispatch respectively.
- PII detected on input MUST result in HTTP 403 with `PII_BLOCKED` audit entry; the
  authorization pipeline MUST NOT proceed.
- PII detected on output MUST be masked in-place with entity-type tags (`[AADHAAR]`, `[PAN]`,
  `[EMAIL]`) and a `PII_MASKED` audit entry MUST be written with entity type and count (not
  the original value).
- Any agent runtime generating code MUST call `/v1/guard/inspect-code` before execution;
  failures MUST result in `CODESHIELD_BLOCK` with HTTP 400.
- Bedrock Guardrails endpoint MUST be in `ap-south-1`; the circuit breaker MUST be set to
  300 ms; failure MUST be fail-closed (503).

### IX. Sub-Agent Non-Escalation

A subagent MUST NOT be able to exceed the permission scope of its parent (orchestrator) agent.
Subagent tokens MUST be derived from the parent's identity token and MUST reuse the parent's
exact OpenFGA tuples — no new provisioning, no wider scope by derivation.

**Rationale**: Multi-agent delegation is a primary escalation vector. If a subagent could
acquire new OpenFGA tuples or a wider IAM role than its parent, a single compromised low-tier
agent could spawn a chain of subagents that accumulate privileges.

**Implementation contract**:
- `/v1/identity/derive-subagent` MUST copy scopes exactly from the parent registration;
  no new grants are permitted.
- The derived JWT MUST encode `parent_agent_id` and `delegation_depth`; the Gateway MUST
  enforce `delegation_depth <= max_delegation_depth` from the parent manifest.
- OpenFGA checks for subagent requests MUST use the parent agent's UUID tuples; no separate
  tuple provisioning MUST occur on subagent derivation.
- All audit entries for subagent actions MUST record `parent_agent_id` and `delegation_depth`.

### X. Defense in Depth — No Single Misconfiguration Bypasses All Layers

The authorization enforcement MUST consist of at minimum four independent layers such that
no single misconfiguration in any one layer can expose a resource: IAM permission boundary,
OPA policy check, OpenFGA relationship check, and Egress firewall (AWS Network Firewall +
K8s NetworkPolicy). Each layer MUST be independently verifiable.

**Rationale**: Security control planes are high-value targets for misconfiguration. A single
OPA policy that defaults `allow = true` would bypass the entire stack if OPA were the only
layer. Independence of layers is the only architectural guarantee against configuration errors.

**Implementation contract**:
- IAM permission boundary MUST be enforced at the AWS SCP level, independent of AgentSec.
- OPA MUST use `default allow = false`; any policy that sets `default allow = true` MUST
  be rejected in CI via an `opa lint` rule.
- OpenFGA MUST return deny for any agent-resource pair with no explicit tuple; no implicit
  wildcard grants are permitted.
- `agents` namespace MUST have a `NetworkPolicy` that allows egress only to `agentsec`
  namespace (ports 8080/8443) and kube-system DNS; AWS Network Firewall MUST enforce a
  domain allowlist at the VPC level with default DENY.

---

## Authorization & Credential Architecture

The Gateway MUST enforce this 7-step pipeline in strict order on every inbound request.
Any step failure MUST return immediately; no step MAY be skipped:

1. **Input Guard** — Bedrock Guardrails (fail-closed, 300 ms timeout).
2. **JWT Authentication** — RS256 via KMS-cached public key; revocation check.
3. **OPA Policy Check** — Co-located sidecar; action class, time, environment, risk level.
4. **OpenFGA Relationship Check** — In-cluster gRPC; per-agent, per-resource grant.
5. **HITL Gate** — Tool risk level lookup; suspend Temporal activity if `always_ask`.
6. **Audit Write** — `AUTHZ_ALLOW` entry to hash-chained ledger (async, non-blocking).
7. **Credential Issuance** — STS session or MCP capability JWT from Credential Broker.
8. **Output Guard** — Bedrock Guardrails on the response before returning to agent.

Internal service-to-service calls MUST use `go-angel-gatekeeper` (`KMSTokenGenerator` +
`defaultAuthenticator`). Private key material MUST never leave KMS HSM. Key rotation MUST
be automated via the Glue job with a 50-hour soak window; no service restart is required.

---

## Compliance & Audit Requirements

### SEBI CSCRF

- Audit trail retention: 6 years for `risk_tier=critical` systems adjacent to financial data.
- Immutability: append-only PostgreSQL with row-level security (INSERT only); SHA-256
  hash chain; offline verifiable via `agentsec audit verify`.
- Separation of duties: OpenFGA prevents a single agent from holding both `reader` and
  `writer` on the same critical resource without explicit manifest declaration.
- CloudTrail attribution: every AWS API call MUST carry `principalTags.AgentId`, `TenantId`,
  and `WorkflowId`.

### DPDP India

- Data residency: audit ledger, OpenFGA store, Secrets Manager, and KMS keys MUST be in
  `ap-south-1`.
- PII minimization: AgentSec audit logs record metadata only (agent_id, tool, resource_id,
  decision, timestamp); full tool call payloads MUST NOT be stored by AgentSec.
- PII in agent inputs MUST be blocked (403 + `PII_BLOCKED`); PII in agent outputs MUST be
  masked in-place before the content reaches the agent's next reasoning step.
- Right to erasure: structural audit fields (tenant_id, event_time, decision, hash chain
  fields) MUST NOT be redacted on erasure; context fields (resource IDs, metadata) MAY be
  nullified on a verified data-principal erasure request.

### NIST AI RMF & EU AI Act

- Every agent MUST carry a `risk_tier` (`low` / `medium` / `high` / `critical`) assigned by
  a platform operator at registration; agent authors MUST NOT self-assign `critical`.
- `risk_tier=critical` agents MUST satisfy EU AI Act Art. 9, 13, 14 requirements via HITL +
  content inspection + append-only audit trail.

---

## Repository & Deployment Governance

- **Two-repo model**: `agentsec-platform` (monorepo for all Go services, SDKs, CLI, K8s
  manifests) and `agentsec-policies` (OPA Rego, tests, bundle CI). These repositories MUST
  remain separate; merging them into one repo is a governance violation.
- **Go workspace**: all services in `agentsec-platform` MUST use a single `go.work`
  workspace; `internal/` packages are shared via workspace replace directives.
- **`internal/audit` is a library**: every service imports it and writes async via buffered
  channel + batch PostgreSQL INSERT. No audit sidecar, no extra network hop.
- **Secrets**: no secret MAY appear in any repository file; all secrets MUST be managed via
  AWS Secrets Manager or KMS. CI/CD secrets MUST use GitHub Actions OIDC to AWS, not
  long-lived access keys.
- **Deployments**: the deployment unit is the entire `agentsec` Kubernetes namespace; partial
  deploys of individual services MUST be preceded by contract compatibility verification.

---

## Development Workflow & Quality Gates

Every feature MUST pass the following gates before merge to `main`:

### Constitution Check (gate before Phase 0 / Phase 1 of any plan)

| Principle | Concrete gate |
|-----------|---------------|
| I — Fail-Closed | PR description MUST confirm: does this change add any code path that can succeed when OPA, OpenFGA, or Bedrock Guardrails is unavailable? If yes, reject. |
| II — Async Audit | No synchronous audit write MAY appear on the hot path; `internal/audit` channel writer MUST be used. |
| III — Latency | Any new synchronous external call on the Gateway hot path requires a benchmarked latency proof (p99 < budget per step). |
| IV — No Raw Credentials | No SaaS secret MAY be injected as env var, K8s Secret, or in-code literal; Credential Broker is the only issuer. |
| V — IAM Boundary | All `CreateRole` calls MUST pass `PermissionsBoundary`; CI MUST lint IaC for its presence. |
| VI — Policy Decoupling | No `.rego` file MAY exist in `agentsec-platform`; no service CI MUST trigger on policy changes. |
| VII — Change History | Conventional Commits required; no squash merges to `main`; no force-push. |
| VIII — Content Inspection | Step 0 and Step 7 MUST be present in any Gateway pipeline change; no `risk_tier` gating on inspection. |
| IX — Non-Escalation | `derive-subagent` MUST copy scopes exactly; tests MUST assert subagent cannot exceed parent scope. |
| X — Defense in Depth | New resources MUST be covered by: IAM boundary + OPA rule + OpenFGA tuple + NetworkPolicy egress rule. |

### Quality Standards

- Unit tests MUST cover all authorization decision branches (OPA allow/deny, OpenFGA allow/deny, HITL trigger/skip).
- Integration tests MUST cover the full 7-step Gateway pipeline for at least one allow and one deny scenario per risk tier.
- No PR that modifies `internal/audit` may decrease test coverage below 90%.
- `opa lint` MUST run in `agentsec-policies` CI; any `default allow = true` rule MUST fail CI.
- `golangci-lint` with the project's `.golangci.yml` MUST pass on all Go code.

---

## Governance

This constitution supersedes all other documented practices for the AgentSec platform.
Amendments require:

1. A PR to this file in `agentsec-platform` with a clear description of the change and
   its motivation.
2. Approval from at least one platform lead AND one security team member.
3. Version bump following semantic versioning:
   - **MAJOR**: Removal or incompatible redefinition of an existing principle.
   - **MINOR**: Addition of a new principle or material expansion of an existing one.
   - **PATCH**: Clarification, wording correction, or non-semantic refinement.
4. Update to the Sync Impact Report comment at the top of this file.

All PRs and code reviews across both repositories MUST verify compliance with the applicable
principles before approving. Reviewers are responsible for catching violations; passing CI
alone does not certify constitutional compliance.

Principle violations discovered post-merge MUST be treated as security incidents and tracked
to remediation, not deferred to the next sprint.

For runtime development guidance see [`docs/agentsec-hld-v2.md`](../docs/agentsec-hld-v2.md)
and [`docs/agentsec-v2.md`](../docs/agentsec-v2.md).

**Version**: 1.0.0 | **Ratified**: 2026-06-30 | **Last Amended**: 2026-06-30
