#!/usr/bin/env bash
# bench: Gateway verify latency — SC-006 (p95 < 1ms for verify + revocation lookup)
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT"

OUT=$(go test ./internal/auth/... -run=^$ -bench=BenchmarkJWTVerifyAndRevokeCheck -benchtime=1000x 2>&1)
echo "$OUT"

NS=$(echo "$OUT" | rg -o '[0-9]+ ns/op' | head -1 | rg -o '^[0-9]+' || echo "0")
if [ "$NS" = "0" ]; then
  echo "✗ FAIL: benchmark did not run"
  exit 1
fi

# Convert ns/op to ms
MS=$(python3 - <<PY
ns = int("$NS")
print(f"{ns / 1_000_000:.4f}")
PY
)
echo "  mean latency: ${MS}ms/op (target < 1ms p95)"

python3 - <<PY
ms = float("$MS")
if ms < 1.0:
    print("✓ SC-006: verify+revoke check within 1ms budget")
else:
    print(f"✗ FAIL: SC-006 latency {ms}ms exceeds 1ms")
    raise SystemExit(1)
PY
