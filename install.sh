#!/usr/bin/env bash
# Build and install Vein (standalone release binary in ~/.local/bin/vein + desktop entry on Linux).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
export PATH="$HOME/.blood/bin:$PATH"

OS="$(uname -s)"
BIN_DIR="$HOME/.local/bin"
APPS_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/applications"
WGPU_DIR="${WGPU_PREFIX:-${WGPU_HOME:-$HOME/.local/wgpu-native}}"

resolve_rex_sock() {
    if [ -n "${REX_SERVER:-}" ]; then
        local p="$REX_SERVER"
        p="${p#unix://}"
        p="${p#unix:}"
        printf '%s\n' "$p"
        return
    fi
    if [ "$OS" = "Darwin" ]; then
        local mac_sock="$HOME/Library/Application Support/rex/server.sock"
        if [ -S "$mac_sock" ]; then
            printf '%s\n' "$mac_sock"
            return
        fi
        if [ -n "${XDG_RUNTIME_DIR:-}" ] && [ -S "$XDG_RUNTIME_DIR/rex/server.sock" ]; then
            printf '%s\n' "$XDG_RUNTIME_DIR/rex/server.sock"
            return
        fi
        printf '%s\n' "$mac_sock"
        return
    fi
    printf '%s\n' "${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/rex/server.sock"
}
REX_SOCK="$(resolve_rex_sock)"

echo "[vein] Checking build prerequisites ($OS)..."
if ! command -v blood >/dev/null 2>&1; then
    echo "error: 'blood' compiler not found in PATH or ~/.blood/bin" >&2
    echo "       Install Blood from https://github.com/anomalyco/blood/tree/dev" >&2
    exit 1
fi
echo "[vein]   blood: $(blood --version 2>/dev/null | head -n1 || echo 'found')"

if ! command -v clang >/dev/null 2>&1; then
    if [ "$OS" = "Darwin" ]; then
        echo "error: 'clang' not found in PATH (install Xcode Command Line Tools: xcode-select --install)" >&2
    else
        echo "error: 'clang' not found in PATH (Clang 19+ required)" >&2
    fi
    exit 1
fi
CLANG_VER_LINE="$(clang --version 2>/dev/null | head -n1 || true)"
echo "[vein]   clang: ${CLANG_VER_LINE:-found}"
if [ "$OS" = "Linux" ]; then
    CLANG_MAJOR="$(printf '%s\n' "$CLANG_VER_LINE" | sed -nE 's/.*clang version ([0-9]+).*/\1/p')"
    if [ -n "$CLANG_MAJOR" ] && [ "$CLANG_MAJOR" -lt 19 ]; then
        echo "[vein] Warning: Clang $CLANG_MAJOR detected; Clang 19+ is recommended." >&2
    fi

    if { [ ! -f "$WGPU_DIR/lib/libwgpu_native.so" ] && [ ! -f "$WGPU_DIR/lib/libwgpu_native.a" ]; } \
        || [ ! -f "$WGPU_DIR/include/webgpu/webgpu.h" ]; then
        echo "error: wgpu-native v29 not found under $WGPU_DIR" >&2
        echo "       Download wgpu-linux-x86_64-release.zip (v29.0.1.1) from:" >&2
        echo "       https://github.com/gfx-rs/wgpu-native/releases" >&2
        echo "       and extract into $WGPU_DIR (or set WGPU_PREFIX / WGPU_HOME)" >&2
        exit 1
    fi
    echo "[vein]   wgpu-native: $WGPU_DIR"

    if command -v pkg-config >/dev/null 2>&1; then
        MISSING_PKGS=""
        for pkg in wayland-client xkbcommon harfbuzz freetype2 fontconfig; do
            if ! pkg-config --exists "$pkg" 2>/dev/null; then
                MISSING_PKGS="${MISSING_PKGS:+$MISSING_PKGS }$pkg"
            fi
        done
        if [ -n "$MISSING_PKGS" ]; then
            echo "[vein] Warning: missing pkg-config dev libraries: $MISSING_PKGS" >&2
            echo "       Build may fail without Wayland/xkbcommon/HarfBuzz/FreeType/Fontconfig headers." >&2
        fi
    fi

    echo "[vein] Checking runtime helpers..."
    for helper in setsid xdg-open wl-copy wl-paste; do
        if ! command -v "$helper" >/dev/null 2>&1; then
            case "$helper" in
                wl-copy|wl-paste)
                    echo "[vein] Note: '$helper' not found (install 'wl-clipboard' for unfocused clipboard fallback)."
                    ;;
                xdg-open)
                    echo "[vein] Note: 'xdg-open' not found (install 'xdg-utils' for Ctrl+Click link/file opening)."
                    ;;
                setsid)
                    echo "[vein] Note: 'setsid' not found (install 'util-linux' for detached link launching)."
                    ;;
            esac
        fi
    done
elif [ "$OS" = "Darwin" ]; then
    echo "[vein]   backend: macOS native Metal/Cocoa"
fi

echo "[vein] Building release binary..."
if [ "$OS" = "Linux" ]; then
    WGPU_PREFIX="$WGPU_DIR" "$ROOT/build.sh" release
else
    "$ROOT/build.sh" release
fi

mkdir -p "$BIN_DIR"
# Atomic install of a standalone binary copy (replaces any legacy symlink or running binary cleanly,
# and prevents ./build.sh dev or ./test.sh from ever overwriting ~/.local/bin/vein).
STAGE_BIN="$BIN_DIR/.vein.install.$$"
trap 'rm -f "$STAGE_BIN"' EXIT
cp "$ROOT/vein" "$STAGE_BIN"
chmod 755 "$STAGE_BIN"
mv -f "$STAGE_BIN" "$BIN_DIR/vein"
trap - EXIT
echo "[vein] Installed binary: $BIN_DIR/vein"

if [ "$OS" = "Linux" ]; then
    mkdir -p "$APPS_DIR"
    cat > "$APPS_DIR/vein.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=Vein
Comment=Native GPU client for the Rex terminal multiplexer (built in Blood)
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

if [ "$OS" = "Linux" ]; then
    echo "[vein] Done! Run 'vein' or launch Vein from your desktop app launcher."
else
    echo "[vein] Done! Run 'vein' from your terminal."
fi
