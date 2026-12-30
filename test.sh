#!/usr/bin/env bash
# Verification suite for Vein:
#   1. Isolated dev build check (never clobbers ./vein or ~/.local/bin/vein)
#   2. CLI smoke checks (--version, --help)
#   3. Blood unit & live RexClient tests (blood test app/src/)
#   4. Vendored terminal widget tests (blood test pkg/ui/terminal/)
#   5. Read-only live Rex Unix socket reachability check (skipped if Rex is not running)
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
cleanup() {
    rm -rf "$TMPDIR_TEST"
}
trap cleanup EXIT

OS="$(uname -s)"
DEV_BIN="$TMPDIR_TEST/vein.dev"
case "$OS" in
    MINGW*|MSYS*|CYGWIN*)
        DEV_BIN="$TMPDIR_TEST/vein.dev.exe"
        ;;
esac

SLOT_ARGS=()
if [ -n "${BLOOD_TEST_SLOT:-}" ]; then
    SLOT_ARGS=(--slot "$BLOOD_TEST_SLOT")
fi

run_blood() {
    if [ "$OS" = "Linux" ]; then
        BLOOD_CC="${BLOOD_CC:-$ROOT/wgpu-clang}" blood "$@"
    else
        blood "$@"
    fi
}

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

echo "=== 1. Isolated dev build check ==="
if run_blood build "${SLOT_ARGS[@]}" --dev vein.main -o "$DEV_BIN"; then
    pass "isolated dev build succeeded ($DEV_BIN)"
else
    fail "isolated dev build failed"
    exit 1
fi

echo "=== 2. CLI smoke checks (--version, --help) ==="
if VER_OUT="$("$DEV_BIN" --version 2>&1)"; then
    echo "  $VER_OUT"
    if printf '%s\n' "$VER_OUT" | grep -Eq '^vein [0-9]+\.[0-9]+\.[0-9]+'; then
        pass "vein --version ($VER_OUT)"
    else
        fail "unexpected vein --version output: $VER_OUT"
    fi
else
    echo "$VER_OUT"
    fail "vein --version exited non-zero"
fi

if HELP_OUT="$("$DEV_BIN" --help 2>&1)"; then
    if printf '%s\n' "$HELP_OUT" | grep -q 'Usage: vein \[OPTIONS\]' \
        && printf '%s\n' "$HELP_OUT" | grep -q -- '--socket' \
        && printf '%s\n' "$HELP_OUT" | grep -q -- '--theme' \
        && printf '%s\n' "$HELP_OUT" | grep -q -- '--screenshot'; then
        pass "vein --help prints usage and options"
    else
        fail "vein --help missing expected flags"
    fi
else
    echo "$HELP_OUT"
    fail "vein --help exited non-zero"
fi

echo "=== 3. Blood unit & protocol tests (app/src/) ==="
if TEST_OUT="$(run_blood test "${SLOT_ARGS[@]}" app/src/ 2>&1)"; then
    echo "$TEST_OUT"
    if printf '%s\n' "$TEST_OUT" | grep -qE 'ok .*failed=0 .*refused=0'; then
        pass "blood test app/src/ passed"
    else
        fail "blood test app/src/ failed"
    fi
else
    echo "$TEST_OUT"
    fail "blood test app/src/ failed"
fi

echo "=== 4. Terminal package tests (pkg/ui/terminal/) ==="
if TERM_OUT="$(run_blood test "${SLOT_ARGS[@]}" pkg/ui/terminal/ 2>&1)"; then
    echo "$TERM_OUT"
    if printf '%s\n' "$TERM_OUT" | grep -qE 'ok .*failed=0 .*refused=0'; then
        pass "blood test pkg/ui/terminal/ passed"
    else
        fail "blood test pkg/ui/terminal/ failed"
    fi
else
    echo "$TERM_OUT"
    fail "blood test pkg/ui/terminal/ failed"
fi

echo "=== 5. Live Rex server socket check ==="
REX_SOCK="$(resolve_rex_sock)"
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
