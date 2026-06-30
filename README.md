# Agent-Sec
Authorization and Security Backend for AI Agents, independent of Agent runtime.

**Governance**: [`.specify/memory/constitution.md`](.specify/memory/constitution.md)

**Design Docs**: [`docs/agentsec-hld-v2.md`](docs/agentsec-hld-v2.md), [`docs/agentsec-v2.md`](docs/agentsec-v2.md), [`docs/agentsec-repo-structure.md`](docs/agentsec-repo-structure.md)

## Repository Layout

```
agentsec-platform/
├── services/     # Deployable Go microservices (gateway, identity, credential-broker, content-inspection, code-shield, bundle-server)
├── internal/     # Shared libraries (audit, auth, middleware, types)
├── proto/        # gRPC/Protobuf contracts
├── sdk/go, sdk/python # Client SDKs
├── cli/          # AgentSec CLI (Phase 4)
├── deploy/       # k8s, helm, terraform
├── migrations/   # Postgres schema
├── scripts/      # Dev setup, proto generation, utility scripts
```

## Quick Start

```bash
# Bootstrap the workspace and run tests
make workspace
make test

# Start the local development stack
make dev-up

# Run the tests
make test

# Run the lint
make lint

# Build all services
make build-all

# Run the migrations
make migrate

# Run the server
make run
```

## Services (local default ports)

| Service | Port | Role |
|---------|------|------|
| Gateway | 8443 | Enforment pipeline |
| Identity | 8081 | Agent registration, JWT |
| Credential Broker | 8082 | STS + MCP capability JWT |
| HITL | 8083 | Human Approval Workflow |
| Content Inspection | 8084 | Bedrock Guardrails Wrapper |
| Code Shield | 8085 | Code Shield Wrapper |
| Bundle Server | 8086 | OPA Policy Bundles |

Policies live in separate repository: [`agentsec-policies`](https://github.com/Aki0x137/agentsec-policies).