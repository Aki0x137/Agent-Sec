-- 003_identity_columns.down.sql

ALTER TABLE agentsec.agent_identities
    DROP COLUMN IF EXISTS current_jti,
    DROP COLUMN IF EXISTS last_rotated_at,
    DROP COLUMN IF EXISTS iam_role_name;
