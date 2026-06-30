#!/usr/bin/env bash
# Generate Go stubs from proto/agentsec/v1/*.proto
# Requires: prptoc, protoc-gen-go, protoc-gen-go-grpc

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "${ROOT}"

OUT="${ROOT}/proto/gen"
mkdir -p "${OUT}"

protoc \
    --proto_path=proto \
    --go_out="${OUT}" --go_opt=paths=source_relative \
    --go-grpc_out="${OUT}" --go-grpc_opt=paths=source_relative \
    proto/agentsec/v1/*.proto

echo "Generated proto stubs in ${OUT}"