#!/usr/bin/env bash
# Bootstrap the Go workspace and download module dependencies

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "${ROOT}"

echo "-> Registering workspace modules..."
make workspace

echo "-> Tidying modules..."
make tidy

echo "-> Running tests..."
go test ./internal/... ./services/... ./sdk/go/... -count=1

echo "Done. Run 'make dev-up' to start the local dependencies."
