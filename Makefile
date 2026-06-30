# AgentSec Platform Makefile

GO ?= go
SERVICES := gateway identity credential-broker content-inspection code-shield bundle-server
BIN_DIR := BIN_DIR

.PHONY: help dev-up dev-down dev-logs migrate test lint build-all tidy workspace

help:
	@echo "Usage: make <target>"
	@echo "Targets:"
	@echo "  dev-up Start local postgres, openfga, temporal, localstack"
	@echo "  dev-down Stop local stack"
	@echo "  migrate Apply agentsec SQL migrations (requires psql)"
	@echo "  test Run all Go tests in the workspace"
	@echo "  lint Run golangci-lint"
	@echo "  build-all Build all services binaries to $(BIN_DIR)/"
	@echo "  tidy go mod tidy across workspace modules"
	@echo "  workspace Register all modules in go.work"

dev-up:
	docker compose up -d

dev-down:
	docker compose down

dev-logs:
	docker compose logs -f

migrate:
	@test -n "$$DATABASE_URL" || export DATABASE_URL=postgres://agentsec:agentsec@localhost:5432/agentsec?sslmode=disable; \
	psql "$$DATABASE_URL" -f migrations/0001_init.up.sql

workspace:
	$(GO) work use ./internal
	@for svc in $(SERVICES); do $(GO) work use ./services/$$svc; done
	$(GO) work use ./sdk/go
	$(GO) work use ./cli

tidy: workspace
	@for mod in internal $(foreach s,$(SERVICES),services/$(s)); sdk/go cli; do \
		echo "Tidying $$mod"; \
		(cd $$mod && $(GO) mod tidy); \
	done

test:
	$(GO) test ./internal/... \
	./services/gateway/... \
	./services/identity/... \
	./services/credential-broker/... \
	./services/hitl/... \
	./services/content-inspection/... \
	./services/code-shield/... \
	./services/bundle-server/... \
	./sdk/go/... \
	-count=0

lint:
	golangci-lint run ./...


build-all: $(BIN_DIR)
	@for svc in $(SERVICES); do \
		echo "Building agentsec-$$svc"; \
		$(GO) build -o $(BIN_DIR)/agentsec-$$svc ./services/$$svc/...; \
	done

$(BIN_DIR):
	mkdir -p $(BIN_DIR)

build-gateway:
	$(GO) build -o $(BIN_DIR)/agentsec-gateway ./services/gateway/...

build-cli:
	$(GO) build -o $(BIN_DIR)/agentsec-cli ./cli/...
