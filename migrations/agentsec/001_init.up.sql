-- AgentSec platform database bootstrap (agentsec schema)
-- Apend-only audit ledger w/ hash chain  - constitution §II

CREATE SCHEMA IF NOT EXISTS agentsec;

CREATE TABLE IF NOT EXISTS agentsec.audit_ledger (
    id BIGSERIAL PRIMARY KEY,
    tenant_id TEXT NOT NULL,
    agent_id TEXT NOT NULL,
    event_time TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    decision TEXT NOT NULL CHECK (decision IN ('ALLOW', 'DENY')),
    event_type TEXT NOT NULL,
    resource_id TEXT,
    reason TEXT,
    previous_hash TEXT NOT NULL,
    row_hash TEXT NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- INSERT-only enforcement (CSCRF immutability)
REVOKE UPDATE, DELETE ON agentsec.audit_ledger FROM PUBLIC;

CREATE INDEX IF NOT EXISTS idx_audit_ledger_tenant_time 
    ON agentsec.audit_ledger (tenant_id, event_time DESC);

CREATE INDEX IF NOT EXISTS idx_audit_ledger_agent_time 
    ON agentsec.audit_ledger (agent_id, event_time DESC);

-- Agent identity registry (Phase 1)
CREATE TABLE IF NOT EXISTS agentsec.agents (
    agent_id TEXT PRIMARY KEY,
    tenant_id TEXT NOT NULL,
    name TEXT NOT NULL,
    version TEXT NOT NULL,
    risk_tier TEXT NOT NULL DEFAULT 'LOW' CHECK (risk_tier IN ('LOW', 'MEDIUM', 'HIGH', 'CRITICAL')),
    manifest_json JSONB NOT NULL,
    status TEXT NOT NULL DEFAULT 'ACTIVE',
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_agents_tenant ON agentsec.agents (tenant_id);