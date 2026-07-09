# Contract: Service Discovery Endpoints

**Feature**: `001-foundational-k8s-aws-infra`  
**Consumers**: All `services/*` Go microservices, integration tests, `docker-compose` local stack

## In-Cluster DNS (EKS, namespace `agentsec`)

| Service | DNS | Port | Protocol | Purpose |
|---------|-----|------|----------|---------|
| PostgreSQL (write) | `postgres-agentsec.agentsec.svc.cluster.local` | 5432 | TCP | Primary DB connections |
| PostgreSQL (read) | `postgres-agentsec-replica.agentsec.svc.cluster.local` | 5432 | TCP | Read replica (when configured) |
| Redis | `redis.agentsec.svc.cluster.local` | 6379 | TCP | OPA rate-limit counters |
| OpenFGA HTTP | `openfga.agentsec.svc.cluster.local` | 8080 | HTTP | Admin / health |
| OpenFGA gRPC | `openfga.agentsec.svc.cluster.local` | 8081 | gRPC | Gateway Step 3 checks |
| AgentSec Gateway | `agentsec-gateway.agentsec.svc.cluster.local` | 8443 | HTTPS | Agent tool enforcement |
| AgentSec Gateway (health) | `agentsec-gateway.agentsec.svc.cluster.local` | 8080 | HTTP | `/healthz`, `/readyz` |
| Identity Service | `agentsec-identity.agentsec.svc.cluster.local` | 8080 | HTTP | Provision, JWKS |
| Credential Broker | `agentsec-broker.agentsec.svc.cluster.local` | 8080 | HTTP | STS / MCP tokens |
| OPA sidecar | `localhost` (pod-local) | 8181 | HTTP | Gateway Step 2 (co-located) |

## Local Development (`docker-compose`)

| Service | Host | Port | Notes |
|---------|------|------|-------|
| PostgreSQL | `localhost` | 5432 | User/pass/db: `agentsec`/`agentsec`/`agentsec` |
| OpenFGA HTTP | `localhost` | 8080 | |
| OpenFGA gRPC | `localhost` | 8081 | |
| Temporal frontend | `localhost` | 7233 | |
| Temporal UI | `localhost` | 8233 | |
| LocalStack | `localhost` | 4566 | Region `ap-south-1`; STS, KMS, Secrets Manager, S3 |

## Connection String Templates

```
DATABASE_URL=postgres://agentsec:${DB_PASSWORD}@postgres-agentsec.agentsec.svc.cluster.local:5432/agentsec?sslmode=require
OPENFGA_URI=postgres://agentsec:${DB_PASSWORD}@postgres-agentsec.agentsec.svc.cluster.local:5432/openfga?sslmode=require
REDIS_URL=redis://redis.agentsec.svc.cluster.local:6379/0
OPENFGA_GRPC_ADDR=openfga.agentsec.svc.cluster.local:8081
```

## Agent Namespace Egress Contract

Pods in namespace `agents` MAY resolve and connect only to:
- `agentsec-gateway.agentsec.svc.cluster.local:8443` (HTTPS)
- `agentsec-gateway.agentsec.svc.cluster.local:8080` (health, if needed)
- `kube-system` DNS (UDP/TCP 53)

All other destinations MUST be blocked by NetworkPolicy.
