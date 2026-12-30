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

case "$MODE" in
  release)
    BUILD_FLAG="--release"
    ;;
  dev)
    BUILD_FLAG="--dev"
    ;;
  *)
    echo "Usage: $0 [release|dev]" >&2
    exit 1
    ;;
esac

if [ "$OS" = "Linux" ]; then
  BLOOD_CC="${BLOOD_CC:-$ROOT/wgpu-clang}" blood build "$BUILD_FLAG" vein.main -o "$OUT"
else
  # macOS (Metal/Cocoa via Xcode CLT) and Windows (D3D12/Win32) link natively without wgpu-clang.
  blood build "$BUILD_FLAG" vein.main -o "$OUT"
fi

echo "Built $OUT ($MODE, $OS)"
