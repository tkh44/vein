#!/usr/bin/env bash
# Cross-platform build script for Vein (Linux Wayland/Vulkan, macOS Metal/Cocoa, Windows D3D12).
set -euo pipefail
export PATH="$HOME/.blood/bin:$PATH"
ROOT="$(cd "$(dirname "$0")" && pwd)"
cd "$ROOT"

MODE="${1:-release}"
OS="$(uname -s)"
OUT="$ROOT/vein"

case "$OS" in
  MINGW*|MSYS*|CYGWIN*)
    OUT="$ROOT/vein.exe"
    ;;
esac

BUILD_FLAG="--release"
if [ "$MODE" = "dev" ]; then
  BUILD_FLAG="--dev"
fi

if [ "$OS" = "Linux" ]; then
  BLOOD_CC="${BLOOD_CC:-$ROOT/wgpu-clang}" blood build "$BUILD_FLAG" vein.main -o "$OUT"
else
  # macOS (Metal/Cocoa via Xcode CLT) and Windows (D3D12/Win32) link natively without wgpu-clang.
  blood build "$BUILD_FLAG" vein.main -o "$OUT"
fi

echo "Built $OUT ($MODE, $OS)"
