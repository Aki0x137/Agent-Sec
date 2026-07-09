-- 002_baseline.up.sql
-- Baseline tables for AgentSec control-plane services
-- Owned by: 001-platform-infra

CREATE TABLE IF NOT EXISTS agentsec.agent_identities (
    agen_id TEXT PRIMARY KEY REFERENCES agentsec.agents(agent_id) ON DELETE CASCADE,
    kms_key_ref TEXT NOT NULL,
    issued_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    dpdp_erasure_requested_at TIMESTAMPTZ
);

CREATE TABLE IF NOT EXISTS agentsec.revoked_tokens (
    jti TEXT PRIMARY KEY,
    revoked_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
    revoked_by TEXT NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_revoked_tokens_revoked_at ON agentsec.revoked_tokens(revoked_at DESC);

-- INSERT-only: revocations must not be deleted (audit immutability)
REVOKE UPDATE, DELETE ON agentsec.revoked_tokens FROM PUBLIC;

CREATE TABLE IF NOT EXISTS agentsec.hitl_requests (
    workflow_id TEXT PRIMARY KEY,
    agent_id TEXT NOT NULL,
    status TEXT NOT NULL DEFAULT 'PENDING',
        CHECK (status IN ('PENDING', 'APPROVED', 'COMPLETED', 'TIMED_OUT', 'FAILED')),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    resolved_at TIMESTAMPTZ
);

CREATE INDEX IF NOT EXISTS idx_hitl_requests_agent ON agentsec.hitl_requests(agent_id, created_at DESC);

-- Convinience alias for audit queries
CREATE OR REPLACE VIEW agentsec.audit_log AS
    SELECT * FROM agentsec.audit_ledger;