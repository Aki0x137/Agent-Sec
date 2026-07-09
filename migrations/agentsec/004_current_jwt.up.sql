-- 004_current_jwt.up.sql
-- store issued JWT for idempotent re-provision

ALTER TABLE agentsec.agent_identities
    ADD COLUMN IF NOT EXISTS tenant_id TEXT NOT NULL,
    ADD COLUMN IF NOT EXISTS current_jwt TEXT NOT NULL;

COMMENT ON COLUMN agentsec.agent_identities.tenant_id
    IS 'Tenant ID for Credential Broker session tags';

COMMENT ON COLUMN agentsec.agent_identities.current_jwt
    IS 'Most recently issued JWT; returned on idempotent re-provision with unchanged manifest';
