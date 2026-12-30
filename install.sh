#!/usr/bin/env bash
# Build and install Vein (release binary, ~/.local/bin/vein symlink, desktop entry).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
export PATH="$HOME/.blood/bin:$PATH"

BIN_DIR="$HOME/.local/bin"
APPS_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/applications"
WGPU_PREFIX="$HOME/.local/wgpu-native"
REX_SOCK="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/rex/server.sock"

echo "[vein] Checking build prerequisites..."
if ! command -v blood >/dev/null 2>&1; then
    echo "error: 'blood' compiler not found in PATH or ~/.blood/bin" >&2
    echo "       Install Blood from https://github.com/anomalyco/blood/tree/dev" >&2
    exit 1
fi
if ! command -v clang >/dev/null 2>&1; then
    echo "error: 'clang' not found in PATH (Clang 19+ required)" >&2
    exit 1
fi
if [ ! -f "$WGPU_PREFIX/lib/libwgpu_native.so" ] && [ ! -f "$WGPU_PREFIX/lib/libwgpu_native.a" ]; then
    echo "error: wgpu-native v29 not found under $WGPU_PREFIX" >&2
    echo "       Download wgpu-linux-x86_64-release.zip (v29.0.1.1) from:" >&2
    echo "       https://github.com/gfx-rs/wgpu-native/releases" >&2
    echo "       and extract into $WGPU_PREFIX" >&2
    exit 1
fi

echo "[vein] Building release binary..."
"$ROOT/build.sh" release

mkdir -p "$BIN_DIR" "$APPS_DIR"
ln -sfn "$ROOT/vein" "$BIN_DIR/vein"
echo "[vein] Installed symlink: $BIN_DIR/vein -> $ROOT/vein"

cat > "$APPS_DIR/vein.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=Vein
Comment=Native Linux GPU client for the Rex terminal multiplexer (built in Blood)
Exec=$BIN_DIR/vein
Icon=utilities-terminal
Terminal=false
Categories=System;TerminalEmulator;Development;
Keywords=rex;terminal;multiplexer;blood;vein;codex;antigravity;
StartupWMClass=vein
EOF
echo "[vein] Installed desktop entry: $APPS_DIR/vein.desktop"

if command -v update-desktop-database >/dev/null 2>&1; then
    update-desktop-database "$APPS_DIR" 2>/dev/null || true
fi

case ":$PATH:" in
    *":$BIN_DIR:"*) ;;
    *)
        echo "[vein] Note: $BIN_DIR is not in your PATH. Add:"
        echo "       export PATH=\"\$HOME/.local/bin:\$PATH\""
        ;;
esac

echo "[vein] Checking Rex server status..."
if [ -S "$REX_SOCK" ]; then
    echo "[vein] Rex server is running ($REX_SOCK)"
elif command -v rex >/dev/null 2>&1; then
    echo "[vein] Warning: 'rex' is installed, but server socket was not found at $REX_SOCK"
    echo "       Start Rex before launching Vein."
else
    echo "[vein] Warning: 'rex' CLI not found in PATH and no socket at $REX_SOCK"
    echo "       Install Rex from https://www.superlogical.com/rex"
fi

echo "[vein] Done! Run 'vein' or launch Vein from your desktop app launcher."
