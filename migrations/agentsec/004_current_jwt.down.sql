ALTER TABLE agentsec.agent_identities
    DROP COLUMN IF EXISTS tenant_id,
    DROP COLUMN IF EXISTS current_jwt;
