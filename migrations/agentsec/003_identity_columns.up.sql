-- 003_identity_columns.up.sql
-- Additional columns for 003-identity-service
-- Resolves analyze finding C3: iam_role_arn, last_rotated_at, current_jti required by Identity store

ALTER TABLE agentsec.agent_identities
    ADD COLUMN IF NOT EXISTS iam_role_arn TEXT,
    ADD COLUMN IF NOT EXISTS last_rotated_at TIMESTAMPTZ,
    ADD COLUMN IF NOT EXISTS current_jti UUID;

COMMENT ON COLUMN agentsec.agent_identities.iam_role_arn 
    IS 'ARN of the per-agent IAM role provisioned by Identity (agentsec-gateway-{agent_id})';

COMMENT ON COLUMN agentsec.agent_identities.last_rotated_at
    IS 'Timestamp of last JWT auto-rotation (exp-now < 3600s threshold)';

COMMENT ON COLUMN agentsec.agent_identities.current_jti
    IS 'UUID of the most recently issued JWT; used by revoke-by-agent_id to resolve jti';
