#!/usr/bin/env bash
set -euo pipefail
export PATH="$HOME/.blood/bin:$PATH"
ROOT="$(cd "$(dirname "$0")" && pwd)"
cd "$ROOT"

MODE="${1:-release}"
if [ "$MODE" = "dev" ]; then
  BLOOD_CC="$ROOT/wgpu-clang" blood build --dev vein.main -o "$ROOT/vein"
else
  BLOOD_CC="$ROOT/wgpu-clang" blood build --release vein.main -o "$ROOT/vein"
fi
echo "Built $ROOT/vein ($MODE)"
