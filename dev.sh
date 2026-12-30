#!/usr/bin/env bash
# Hot-reload dev runner and control-socket CLI for Vein.
#
# Usage:
#   ./dev.sh [VEIN_ARGS...]         Run Vein under watch-rebuild-swap supervision
#   ./dev.sh cmd <command...>       Send a live command to the running Vein control socket
#   ./dev.sh inspect                Shortcut for `./dev.sh cmd inspect`
#   ./dev.sh view <mode>            Shortcut for `./dev.sh cmd view <terminals|mission|logs>`
#   ./dev.sh trace <op>             Shortcut for `./dev.sh cmd trace <on|off|dump|clear>`
#   ./dev.sh inject <action...>     Shortcut for `./dev.sh cmd inject <action...>`
#   ./dev.sh qa [suite] [args...]   Run automated interactive QA checks against live Vein
#   ./dev.sh build                  Run incremental dev build and hot-swap running Vein
#   ./dev.sh help                   Show usage and examples
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
SRC_DIR="$ROOT/app/src"
OS="$(uname -s)"
if [ -n "${XDG_RUNTIME_DIR:-}" ]; then
    RUNTIME_DIR="${XDG_RUNTIME_DIR%/}/vein"
elif [ "$OS" = "Darwin" ]; then
    RUNTIME_DIR="$HOME/Library/Caches/vein"
else
    RUNTIME_DIR="/run/user/$(id -u)/vein"
fi
SOCK="${VEIN_CONTROL_SOCK:-$RUNTIME_DIR/control.sock}"
LIVE_BIN="$RUNTIME_DIR/vein.live"
REBUILD_STAMP="$RUNTIME_DIR/dev.rebuilt"
RESTART_EXIT_CODE=42

send_ctrl_cmd() {
    local cmd="$1"
    if [ ! -S "$SOCK" ]; then
        echo "dev.sh: control socket not found at $SOCK (is vein running?)" >&2
        return 1
    fi
    if command -v python3 >/dev/null 2>&1; then
        python3 - "$SOCK" "$cmd" <<'PY'
import socket, sys

sock_path = sys.argv[1]
cmd = sys.argv[2]
s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
s.settimeout(5.0)
try:
    s.connect(sock_path)
    s.sendall((cmd + "\n").encode("utf-8"))
    try:
        s.shutdown(socket.SHUT_WR)
    except OSError:
        pass
    chunks = []
    while True:
        data = s.recv(4096)
        if not data:
            break
        chunks.append(data)
    out = b"".join(chunks).decode("utf-8", errors="replace")
    sys.stdout.write(out)
    if out and not out.endswith("\n"):
        sys.stdout.write("\n")
except Exception as e:
    sys.stderr.write(f"dev.sh: control socket error ({sock_path}): {e}\n")
    sys.exit(1)
finally:
    s.close()
PY
    elif command -v socat >/dev/null 2>&1; then
        printf '%s\n' "$cmd" | socat -T 5 - "UNIX-CONNECT:$SOCK"
    else
        echo "dev.sh: need python3 or socat to talk to $SOCK" >&2
        return 1
    fi
}

print_help() {
    cat <<EOF
Vein hot-reload dev runner & control CLI

Usage:
  ./dev.sh [VEIN_ARGS...]         Launch Vein with automatic rebuild + state-preserving hot-swap
  ./dev.sh cmd <command...>       Send a command to \$XDG_RUNTIME_DIR/vein/control.sock
  ./dev.sh inspect                Shorthand for \`./dev.sh cmd inspect\`
  ./dev.sh view <mode>            Shorthand for \`./dev.sh cmd view <terminals|mission|logs>\`
  ./dev.sh trace <op>             Shorthand for \`./dev.sh cmd trace <on|off|dump|clear>\`
  ./dev.sh inject <action...>     Shorthand for \`./dev.sh cmd inject <action...>\`
  ./dev.sh qa [all|wave2|security|inspect|trace|scroll|palette|theme|mission|logs|coord|skill|link X Y]
                                  Run automated interactive QA checks via control socket & CLI
  ./dev.sh build                  Incremental dev build + hot-swap if Vein is running
  ./dev.sh help                   Print this help

Live control commands (via ./dev.sh cmd ...):
  ./dev.sh cmd ping
  ./dev.sh cmd state
  ./dev.sh cmd inspect
  ./dev.sh cmd view terminals | mission | logs
  ./dev.sh cmd mission topology | board
  ./dev.sh cmd coord status
  ./dev.sh cmd 'coord post [--block <id>] handoff codex finished proto'
  ./dev.sh cmd 'coord task [--block <id>] in_flight ui build board'
  ./dev.sh cmd 'log emit info cli hello world'
  ./dev.sh cmd logs [N]
  ./dev.sh cmd layout smart-split | rebalance
  ./dev.sh cmd trace on | off | dump | clear
  ./dev.sh cmd inject key <code_i32> [mods_u32]
  ./dev.sh cmd inject text <utf8>
  ./dev.sh cmd inject click <x> <y> [mods_u32]
  ./dev.sh cmd inject down|move|up <x> <y> [mods_u32]
  ./dev.sh cmd inject scroll <x> <y> <dx> <dy> [mods_u32]
  ./dev.sh cmd inject resize <w> <h>
  ./dev.sh cmd reload
  ./dev.sh cmd 'theme tokyo-night'
  ./dev.sh cmd 'set {"pane_radius":12,"pane_gap":10,"font_pt":14}'
  ./dev.sh cmd 'screenshot /tmp/vein-live.png'
  ./dev.sh cmd restart

Control socket: $SOCK
EOF
}

case "${1:-}" in
    help|-h|--help)
        print_help
        exit 0
        ;;
    cmd)
        shift
        if [ $# -eq 0 ]; then
            echo "Usage: ./dev.sh cmd <command...>" >&2
            exit 2
        fi
        send_ctrl_cmd "$*"
        exit $?
        ;;
    inspect)
        send_ctrl_cmd "inspect"
        exit $?
        ;;
    view)
        shift
        if [ $# -eq 0 ]; then
            echo "Usage: ./dev.sh view <terminals|mission|logs>" >&2
            exit 2
        fi
        send_ctrl_cmd "view $1"
        exit $?
        ;;
    trace)
        shift
        send_ctrl_cmd "trace ${*:-dump}"
        exit $?
        ;;
    inject)
        shift
        if [ $# -eq 0 ]; then
            echo "Usage: ./dev.sh inject <key|text|click|down|move|up|scroll|resize> ..." >&2
            exit 2
        fi
        send_ctrl_cmd "inject $*"
        exit $?
        ;;
    qa)
        shift
        if ! command -v python3 >/dev/null 2>&1; then
            echo "dev.sh qa: python3 is required" >&2
            exit 1
        fi
        QA_SUITE="${1:-all}"
        if [ "$QA_SUITE" != "skill" ] && [ ! -S "$SOCK" ]; then
            echo "dev.sh qa: control socket not found at $SOCK (is vein running?)" >&2
            exit 1
        fi
        python3 - "$SOCK" "$ROOT/vein" "$@" <<'PY'
import json, os, socket, subprocess, sys, time

sock_path = sys.argv[1]
vein_bin = sys.argv[2]
suite = sys.argv[3] if len(sys.argv) > 3 else "all"
extra = sys.argv[4:]

def send(cmd: str) -> str:
    s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    s.settimeout(5.0)
    try:
        s.connect(sock_path)
        s.sendall((cmd + "\n").encode("utf-8"))
        try:
            s.shutdown(socket.SHUT_WR)
        except OSError:
            pass
        chunks = []
        while True:
            d = s.recv(8192)
            if not d:
                break
            chunks.append(d)
        return b"".join(chunks).decode("utf-8", errors="replace").strip()
    finally:
        s.close()

def inspect() -> dict:
    raw = send("inspect")
    return json.loads(raw)

def trace_dump() -> dict:
    return json.loads(send("trace dump"))

passed = 0
failed = 0
skipped = 0

def ok(name: str, msg: str = ""):
    global passed
    passed += 1
    suffix = f" ({msg})" if msg else ""
    print(f"[PASS] {name}{suffix}")

def fail(name: str, msg: str):
    global failed
    failed += 1
    print(f"[FAIL] {name}: {msg}", file=sys.stderr)

def skip(name: str, msg: str):
    global skipped
    skipped += 1
    print(f"[SKIP] {name} ({msg})")

def run_inspect():
    pong = send("ping")
    if pong != "ok":
        fail("ping", f"expected 'ok', got {pong!r}")
        return None
    ok("ping")
    snap = inspect()
    for k in ("connected", "window", "overlays", "drag", "trace", "panes"):
        if k not in snap:
            fail("inspect.schema", f"missing key {k!r}")
            return snap
    panes = snap["panes"]
    mismatches = [
        f"{p['block_id']}: term={p['term_cols']}x{p['term_rows']} vs rex={p['rex_cols']}x{p['rex_rows']}"
        for p in panes
        if p["rex_cols"] > 0 and (p["term_cols"] != p["rex_cols"] or p["term_rows"] != p["rex_rows"])
    ]
    if mismatches:
        fail("inspect.grid_parity", "; ".join(mismatches))
    else:
        ok("inspect.grid_parity", f"{len(panes)} pane(s), connected={snap['connected']}")
    return snap

def run_trace(snap):
    panes = snap.get("panes", []) if snap else []
    if not panes:
        skip("trace", "no visible panes")
        return
    tr = panes[0]["term_rect"]
    cx = int(tr["x"] + tr["w"] * 0.5)
    cy = int(tr["y"] + tr["h"] * 0.5)
    try:
        send("trace on")
        send("trace clear")
        send(f"inject move {cx} {cy} 0")
        time.sleep(0.05)
        td = trace_dump()
        if not td.get("enabled"):
            fail("trace.enabled", "trace ring not enabled after `trace on`")
            return
        entries = td.get("entries", [])
        if any(e.get("kind_name") == "EV_MOVE" for e in entries):
            ok("trace.capture", f"{len(entries)} entry/entries captured")
        else:
            fail("trace.capture", f"no EV_MOVE recorded in {entries!r}")
    finally:
        send("trace off")

def run_scroll(snap):
    panes = snap.get("panes", []) if snap else []
    target = next((p for p in panes if not p.get("alt_screen") and p.get("scrollback_lines", 0) > 0), None)
    if target is None:
        skip("scroll", "no primary-screen pane with scrollback_lines > 0")
        return
    tr = target["term_rect"]
    cx = int(tr["x"] + tr["w"] * 0.5)
    cy = int(tr["y"] + tr["h"] * 0.5)
    bid = target["block_id"]
    before_off = target["scroll_offset"]
    try:
        send("trace on")
        send("trace clear")
        # Scroll up (positive dy in pt -> *16 in EV_SCROLL.b)
        send(f"inject scroll {cx} {cy} 0 60 0")
        time.sleep(0.06)
        after = inspect()
        p_after = next((p for p in after["panes"] if p["block_id"] == bid), None)
        td = trace_dump()
        scroll_ev = next((e for e in td.get("entries", []) if e.get("kind_name") == "EV_SCROLL"), None)
        if scroll_ev is None or scroll_ev.get("b") != 960:
            fail("scroll.trace_delta", f"expected EV_SCROLL b=960, got {scroll_ev!r}")
        elif p_after is None or p_after["scroll_offset"] <= before_off:
            fail("scroll.up", f"scroll_offset did not increase (before={before_off}, after={p_after and p_after['scroll_offset']})")
        else:
            ok("scroll.up", f"offset {before_off} -> {p_after['scroll_offset']} (lines={target['scrollback_lines']})")
        # Scroll back to bottom
        send(f"inject scroll {cx} {cy} 0 -180 0")
        time.sleep(0.06)
        p_down = next((p for p in inspect()["panes"] if p["block_id"] == bid), None)
        if p_down is not None and p_down["scroll_offset"] <= before_off:
            ok("scroll.down", f"restored offset={p_down['scroll_offset']}")
        else:
            fail("scroll.down", f"failed to restore scroll_offset (got {p_down and p_down['scroll_offset']})")
    finally:
        send("trace off")

def run_palette():
    try:
        # Ctrl+Shift+P (code 80 'P', mods 3 = Ctrl|Shift on Linux)
        send("inject key 80 3")
        time.sleep(0.05)
        s1 = inspect()
        if not s1["overlays"]["palette_open"]:
            fail("palette.open", "palette_open remained false after Ctrl+Shift+P")
            return
        send("inject text tokyo")
        time.sleep(0.05)
        s2 = inspect()
        if s2["overlays"]["palette_query"] != "tokyo":
            fail("palette.type", f"expected query 'tokyo', got {s2['overlays']['palette_query']!r}")
        else:
            ok("palette.type", "query='tokyo'")
    finally:
        send("inject key 27 0")
        time.sleep(0.05)
    s3 = inspect()
    if not s3["overlays"]["palette_open"]:
        ok("palette.close", "closed cleanly via Escape")
    else:
        fail("palette.close", "palette_open still true after Escape")

def run_theme(snap):
    orig = snap["window"]["theme_preset"] if snap else "vein-obsidian"
    alt = "tokyo-night" if orig != "tokyo-night" else "catppuccin-mocha"
    try:
        r1 = send(f"theme {alt}")
        time.sleep(0.04)
        cur = inspect()["window"]["theme_preset"]
        if cur != alt:
            fail("theme.switch", f"expected {alt!r}, got {cur!r} (reply={r1!r})")
        else:
            ok("theme.switch", f"{orig} -> {cur}")
        r2 = send('set {"pane_radius":12,"pane_gap":10}')
        if not r2.startswith("ok"):
            fail("theme.set", f"unexpected reply: {r2!r}")
        else:
            ok("theme.set", r2)
        r_bad = send('set {"bg_rgb":"#zzzzzz"}')
        if r_bad.startswith("err"):
            ok("theme.set_validation", r_bad)
        else:
            fail("theme.set_validation", f"expected err on invalid color, got {r_bad!r}")
    finally:
        send("reload")
        if orig:
            send(f"theme {orig}")

def run_link():
    if len(extra) < 2:
        fail("link", "usage: ./dev.sh qa link <x> <y>")
        return
    x, y = extra[0], extra[1]
    # Ctrl+move (mods=1 on Linux) to activate hover detection
    send(f"inject move {x} {y} 1")
    time.sleep(0.06)
    snap = inspect()
    hits = [(p["block_id"], p.get("hovered_link", "")) for p in snap["panes"] if p.get("hovered_link")]
    if hits:
        ok("link.hover", f"hovered={hits}")
    else:
        fail("link.hover", f"no pane reported hovered_link at ({x}, {y})")

def run_mission(snap):
    orig_mode = snap.get("workspace_mode", "terminals") if snap else "terminals"
    orig_tab = snap.get("mission_tab", "topology") if snap else "topology"
    try:
        r_m = send("view mission")
        time.sleep(0.05)
        s1 = inspect()
        if s1.get("workspace_mode") != "mission":
            fail("mission.view", f"expected workspace_mode='mission', got {s1.get('workspace_mode')!r} (reply={r_m!r})")
        else:
            ok("mission.view", f"mode={s1.get('workspace_mode')}, tab={s1.get('mission_tab')}")
        r_b = send("mission board")
        time.sleep(0.05)
        s2 = inspect()
        if s2.get("mission_tab") != "board":
            fail("mission.board", f"expected mission_tab='board', got {s2.get('mission_tab')!r} (reply={r_b!r})")
        else:
            ok("mission.board", "tab=board")
        r_t = send("mission topology")
        time.sleep(0.05)
        s3 = inspect()
        if s3.get("mission_tab") != "topology":
            fail("mission.topology", f"expected mission_tab='topology', got {s3.get('mission_tab')!r} (reply={r_t!r})")
        else:
            ok("mission.topology", "tab=topology")
    finally:
        send(f"mission {orig_tab}")
        send(f"view {orig_mode}")

def run_logs(snap):
    orig_mode = snap.get("workspace_mode", "terminals") if snap else "terminals"
    before_count = snap.get("log_count", 0) if snap else 0
    marker = f"qa-log-check-{int(time.time())}"
    try:
        r_e = send(f"log emit info qa {marker}")
        time.sleep(0.05)
        r_v = send("view logs")
        time.sleep(0.05)
        s1 = inspect()
        if s1.get("workspace_mode") != "logs":
            fail("logs.view", f"expected workspace_mode='logs', got {s1.get('workspace_mode')!r} (reply={r_v!r})")
        else:
            ok("logs.view", f"log_count={s1.get('log_count')}")
        if s1.get("log_count", 0) <= before_count:
            fail("logs.emit", f"log_count did not increase (before={before_count}, after={s1.get('log_count')}, reply={r_e!r})")
        else:
            ok("logs.emit", f"{before_count} -> {s1.get('log_count')}")
        tail_raw = send("logs 10")
        if marker in tail_raw:
            ok("logs.tail", "emitted marker present in logs 10")
        else:
            fail("logs.tail", f"marker {marker!r} not found in reply: {tail_raw[:200]!r}")
    finally:
        send(f"view {orig_mode}")

def run_coord(snap):
    before_count = snap.get("coord_count", 0) if snap else 0
    marker = f"qa-coord-{int(time.time())}"
    r_p = send(f"coord post note qa-agent {marker}")
    r_t = send(f"coord task in_flight qa-agent task-{marker}")
    time.sleep(0.05)
    s1 = inspect()
    if s1.get("coord_count", 0) < before_count + 2:
        fail("coord.post_task", f"expected coord_count >= {before_count + 2}, got {s1.get('coord_count')} (replies={r_p!r}, {r_t!r})")
    else:
        ok("coord.post_task", f"coord_count {before_count} -> {s1.get('coord_count')}")
    st_raw = send("coord status")
    if marker in st_raw:
        ok("coord.status", "posted marker present in coord status")
    else:
        fail("coord.status", f"marker {marker!r} missing from coord status: {st_raw[:200]!r}")

def run_skill():
    if not os.path.isfile(vein_bin) or not os.access(vein_bin, os.X_OK):
        fail("skill.binary", f"vein binary not executable at {vein_bin}")
        return
    p1 = subprocess.run([vein_bin, "skill", "print"], capture_output=True, text=True, timeout=10)
    if p1.returncode == 0 and ("vein ctl" in p1.stdout or "vein layout" in p1.stdout):
        ok("skill.print", f"{len(p1.stdout)} bytes")
    else:
        fail("skill.print", f"rc={p1.returncode} stdout={p1.stdout[:160]!r} stderr={p1.stderr[:160]!r}")
    if os.path.exists(sock_path):
        p2 = subprocess.run([vein_bin, "ctl", "ping"], capture_output=True, text=True, timeout=10)
        if p2.returncode == 0 and p2.stdout.strip() == "ok":
            ok("cli.ctl_ping", "vein ctl ping -> ok")
        else:
            fail("cli.ctl_ping", f"rc={p2.returncode} out={p2.stdout!r} err={p2.stderr!r}")
        p3 = subprocess.run([vein_bin, "coord", "status"], capture_output=True, text=True, timeout=10)
        if p3.returncode == 0 and p3.stdout.strip():
            ok("cli.coord_status", f"{len(p3.stdout.strip())} bytes")
        else:
            fail("cli.coord_status", f"rc={p3.returncode} err={p3.stderr!r}")
        p4 = subprocess.run([vein_bin, "log", "tail", "5"], capture_output=True, text=True, timeout=10)
        if p4.returncode == 0:
            ok("cli.log_tail", f"{len(p4.stdout.strip())} bytes")
        else:
            fail("cli.log_tail", f"rc={p4.returncode} err={p4.stderr!r}")
    else:
        skip("cli.live_ctl", f"socket {sock_path} not running")

def run_security():
    import stat as pystat
    d_mode = pystat.S_IMODE(os.stat(os.path.dirname(sock_path)).st_mode)
    s_mode = pystat.S_IMODE(os.stat(sock_path).st_mode)
    if d_mode == 0o700:
        ok("sec.dir_mode", "0700")
    else:
        fail("sec.dir_mode", f"expected 0700, got {oct(d_mode)}")
    if s_mode == 0o600:
        ok("sec.sock_mode", "0600")
    else:
        fail("sec.sock_mode", f"expected 0600, got {oct(s_mode)}")
    for label, cmd in (
        ("sec.screenshot_traversal", "screenshot /tmp/../escape.png"),
        ("sec.screenshot_non_png", "screenshot /tmp/out.txt"),
        ("sec.invalid_color", 'set {"bg":"#zzzzzz"}'),
        ("sec.invalid_font_range", 'set {"font_pt":99}'),
    ):
        resp = send(cmd)
        if resp.startswith("err"):
            ok(label, resp)
        else:
            fail(label, f"expected err reply, got {resp!r}")

snap = None if suite == "skill" else run_inspect()
if suite == "all":
    run_trace(snap)
    run_scroll(snap)
    run_palette()
    run_theme(snap)
    run_security()
elif suite == "wave2":
    run_mission(snap)
    run_logs(snap)
    run_coord(snap)
    run_skill()
elif suite == "security":
    run_security()
elif suite == "inspect":
    pass
elif suite == "trace":
    run_trace(snap)
elif suite == "scroll":
    run_scroll(snap)
elif suite == "palette":
    run_palette()
elif suite == "theme":
    run_theme(snap)
elif suite == "mission":
    run_mission(snap)
elif suite == "logs":
    run_logs(snap)
elif suite == "coord":
    run_coord(snap)
elif suite == "skill":
    run_skill()
elif suite == "link":
    run_link()
else:
    print(f"Unknown qa suite: {suite}", file=sys.stderr)
    sys.exit(2)

print(f"\nQA summary: {passed} passed, {skipped} skipped, {failed} failed")
sys.exit(0 if failed == 0 else 1)
PY
        exit $?
        ;;
    build)
        "$ROOT/build.sh" dev
        if [ -S "$SOCK" ]; then
            echo "[dev] Swapping live Vein binary..."
            send_ctrl_cmd "restart" || true
        fi
        exit 0
        ;;
esac

mkdir -m 0700 -p "$RUNTIME_DIR"
chmod 0700 "$RUNTIME_DIR"

if [ ! -x "$ROOT/vein" ]; then
    echo "[dev] No $ROOT/vein binary yet — building dev binary..."
    "$ROOT/build.sh" dev
fi

snapshot_source_mtimes() {
    if [ "$OS" = "Darwin" ]; then
        stat -f '%N:%m:%z' "$SRC_DIR"/*.blood 2>/dev/null | sort || true
    else
        stat -c '%n:%Y:%s' "$SRC_DIR"/*.blood 2>/dev/null | sort || true
    fi
}

now_ms() {
    if [ "$OS" != "Darwin" ]; then
        local ms
        ms="$(date +%s%3N 2>/dev/null || true)"
        case "$ms" in
            ''|*[!0-9]*) ;;
            *)
                printf '%s\n' "$ms"
                return
                ;;
        esac
    fi
    if command -v python3 >/dev/null 2>&1; then
        python3 -c 'import time; print(int(time.time() * 1000))'
    else
        printf '%s000\n' "$(date +%s)"
    fi
}

now_ns() {
    if [ "$OS" != "Darwin" ]; then
        local ns
        ns="$(date +%s%N 2>/dev/null || true)"
        case "$ns" in
            ''|*[!0-9]*) ;;
            *)
                printf '%s\n' "$ns"
                return
                ;;
        esac
    fi
    if command -v python3 >/dev/null 2>&1; then
        python3 -c 'import time; print(time.time_ns())'
    else
        printf '%s000000000\n' "$(date +%s)"
    fi
}

run_incremental_build_and_swap() {
    local t0 t1 dt
    t0="$(now_ms)"
    echo "[dev] Change detected — running ./build.sh dev..."
    if "$ROOT/build.sh" dev; then
        t1="$(now_ms)"
        dt=$((t1 - t0))
        echo "[dev] Build succeeded in ${dt}ms — requesting state-preserving hot-swap..."
        now_ns > "$REBUILD_STAMP"
        if [ -S "$SOCK" ]; then
            if ! send_ctrl_cmd "restart" >/dev/null 2>&1; then
                echo "[dev] (control socket unavailable; supervisor will pick up new binary on next launch)"
            fi
        fi
    else
        echo "[dev] Build failed — keeping current live Vein window running." >&2
    fi
}

watch_loop() {
    if command -v inotifywait >/dev/null 2>&1; then
        echo "[dev] Watching $SRC_DIR/*.blood via inotifywait"
        while true; do
            changed="$(inotifywait -q -e close_write,moved_to,create --format '%f' "$SRC_DIR" 2>/dev/null || true)"
            case "$changed" in
                *.blood)
                    # Brief debounce for atomic editor save bursts.
                    sleep 0.15
                    run_incremental_build_and_swap
                    ;;
            esac
        done
    else
        echo "[dev] Watching $SRC_DIR/*.blood via 0.4s stat poll"
        local prev cur
        prev="$(snapshot_source_mtimes)"
        while true; do
            sleep 0.4
            cur="$(snapshot_source_mtimes)"
            if [ "$cur" != "$prev" ]; then
                prev="$cur"
                sleep 0.1
                cur="$(snapshot_source_mtimes)"
                prev="$cur"
                run_incremental_build_and_swap
            fi
        done
    fi
}

WATCHER_PID=""
VEIN_PID=""

cleanup() {
    trap - INT TERM EXIT
    if [ -n "$WATCHER_PID" ] && kill -0 "$WATCHER_PID" 2>/dev/null; then
        kill "$WATCHER_PID" 2>/dev/null || true
        wait "$WATCHER_PID" 2>/dev/null || true
    fi
    if [ -n "$VEIN_PID" ] && kill -0 "$VEIN_PID" 2>/dev/null; then
        kill "$VEIN_PID" 2>/dev/null || true
        wait "$VEIN_PID" 2>/dev/null || true
    fi
    rm -f "$LIVE_BIN" "$LIVE_BIN.new" "$REBUILD_STAMP"
}
trap cleanup INT TERM EXIT

watch_loop &
WATCHER_PID=$!

echo "[dev] Launching Vein (control socket: $SOCK)"
echo "[dev] Tip: edit ~/.config/vein/config.json for instant theme reload, or app/src/*.blood for hot-swap!"

while true; do
    # Copy to a staging binary so `./build.sh dev` can overwrite `$ROOT/vein` with zero ETXTBSY risk.
    cp -f "$ROOT/vein" "$LIVE_BIN.new"
    chmod +x "$LIVE_BIN.new"
    mv -f "$LIVE_BIN.new" "$LIVE_BIN"

    set +e
    "$LIVE_BIN" "$@" &
    VEIN_PID=$!
    wait "$VEIN_PID"
    rc=$?
    VEIN_PID=""
    set -e

    if [ "$rc" -eq "$RESTART_EXIT_CODE" ]; then
        echo "[dev] Hot-swapping Vein in place (exit $rc)..."
        continue
    fi
    if [ "$rc" -eq 0 ]; then
        echo "[dev] Vein exited cleanly."
        break
    fi

    echo "[dev] Vein exited with code $rc — waiting for next successful rebuild to relaunch (Ctrl+C to stop)..." >&2
    last_stamp="$(cat "$REBUILD_STAMP" 2>/dev/null || echo "")"
    while true; do
        sleep 0.3
        cur_stamp="$(cat "$REBUILD_STAMP" 2>/dev/null || echo "")"
        if [ -n "$cur_stamp" ] && [ "$cur_stamp" != "$last_stamp" ]; then
            echo "[dev] Fresh build ready — relaunching Vein..."
            break
        fi
    done
done
