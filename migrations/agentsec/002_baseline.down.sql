-- 002_baseline.down.sql

DROP VIEW IF EXISTS agentsec.audit_log;
DROP TABLE IF EXISTS agentsec.hitl_requests;
DROP TABLE IF EXISTS agentsec.revoked_tokens;
DROP TABLE IF EXISTS agentsec.agent_identities;