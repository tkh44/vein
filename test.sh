#!/usr/bin/env bash
# Verification suite for Vein:
#   1. Incremental dev build check (`./build.sh dev`, preserving any existing release binary)
#   2. CLI smoke checks (`--version`, `--help`)
#   3. Blood unit & live RexClient tests (`blood test app/src/`)
#   4. Live Rex Unix socket reachability check (skipped if Rex is not running)
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
cd "$ROOT"
export PATH="$HOME/.blood/bin:$PATH"

PASS=0
SKIP=0
FAIL=0

pass() { echo "[PASS] $*"; PASS=$((PASS + 1)); }
skip() { echo "[SKIP] $*"; SKIP=$((SKIP + 1)); }
fail() { echo "[FAIL] $*" >&2; FAIL=$((FAIL + 1)); }

TMPDIR_TEST="$(mktemp -d)"
HAD_PREEXISTING_BIN=0
if [ -x "$ROOT/vein" ]; then
    cp -p "$ROOT/vein" "$TMPDIR_TEST/vein.orig"
    HAD_PREEXISTING_BIN=1
fi

cleanup() {
    if [ "$HAD_PREEXISTING_BIN" -eq 1 ] && [ -f "$TMPDIR_TEST/vein.orig" ]; then
        mv -f "$TMPDIR_TEST/vein.orig" "$ROOT/vein"
    fi
    rm -rf "$TMPDIR_TEST"
}
trap cleanup EXIT

echo "=== 1. Dev build check (./build.sh dev) ==="
if ./build.sh dev; then
    pass "./build.sh dev succeeded"
else
    fail "./build.sh dev failed"
    exit 1
fi

echo "=== 2. CLI smoke checks (--version, --help) ==="
VER_OUT="$("$ROOT/vein" --version)"
echo "  $VER_OUT"
if printf '%s\n' "$VER_OUT" | grep -Eq '^vein [0-9]+\.[0-9]+\.[0-9]+'; then
    pass "vein --version ($VER_OUT)"
else
    fail "unexpected vein --version output: $VER_OUT"
fi

HELP_OUT="$("$ROOT/vein" --help)"
if printf '%s\n' "$HELP_OUT" | grep -q 'Usage: vein \[OPTIONS\]' \
    && printf '%s\n' "$HELP_OUT" | grep -q -- '--socket' \
    && printf '%s\n' "$HELP_OUT" | grep -q -- '--theme' \
    && printf '%s\n' "$HELP_OUT" | grep -q -- '--screenshot'; then
    pass "vein --help prints usage and options"
else
    fail "vein --help missing expected flags"
fi

echo "=== 3. Blood unit & protocol tests (app/src/) ==="
TEST_OUT="$(BLOOD_CC="$ROOT/wgpu-clang" blood test app/src/ 2>&1)"
echo "$TEST_OUT"
if printf '%s\n' "$TEST_OUT" | grep -qE 'ok .*failed=0 .*refused=0'; then
    pass "blood test app/src/ passed"
else
    fail "blood test app/src/ failed"
fi

echo "=== 4. Live Rex server socket check ==="
REX_SOCK="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/rex/server.sock"
if [ -S "$REX_SOCK" ]; then
    if command -v python3 >/dev/null 2>&1; then
        if python3 - "$REX_SOCK" <<'PY'
import socket, sys
s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
s.settimeout(2.0)
s.connect(sys.argv[1])
s.close()
PY
        then
            pass "Rex server socket reachable ($REX_SOCK)"
        else
            fail "Rex server socket exists but refused connection ($REX_SOCK)"
        fi
    else
        pass "Rex server socket present ($REX_SOCK)"
    fi
else
    skip "Rex server socket not running at $REX_SOCK"
fi

echo "=== Summary: $PASS passed, $SKIP skipped, $FAIL failed ==="
if [ "$FAIL" -ne 0 ]; then
    exit 1
fi
