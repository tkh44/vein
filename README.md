# Vein

Native GPU desktop client and agent mission control for [Rex](https://www.superlogical.com/rex) (Linux Wayland/X11 + Vulkan, macOS Metal/Cocoa, experimental Windows D3D12), written in [Blood](https://github.com/anomalyco/blood/tree/dev).

![Vein product tour](docs/demos/vein-demo.webp)

[Watch full 1080p 30fps demo with sound (`vein-demo.mp4`, 3.4 MB)](docs/demos/vein-demo.mp4)

---

## Why Vein

Rex keeps your shells, PTYs, and split layouts alive in a local daemon. Vein connects straight to Rex (`$XDG_RUNTIME_DIR/rex/server.sock` on Linux, `~/Library/Application Support/rex/server.sock` on macOS, or `$REX_SERVER`) and renders your workspaces natively on the GPU — Wayland/X11 + Vulkan (`wgpu-native`), HarfBuzz, and FreeType on Linux, Metal/Cocoa on macOS, and experimental D3D12 on Windows — no Electron, no Chromium, and zero lost terminals when you restart or hot-swap the UI.

- **~5 MB** native release binary, **0.00% idle CPU** (event-driven `watch_fd` loop)
- **Liquid Activity Waveforms**: whisper-quiet 30fps single-color waveforms breathe behind active sidebar rows and Mission cards whenever panes are streaming output — dropping to zero wakeups when idle
- **Per-workspace `Term | Mission | Logs`** directly beneath each workspace header (`Alt+1` / `Alt+2` / `Alt+3`)
- **Native Rex compatibility**: hosts, projects, tabs, splits, zoom, undo close, `init.lua` commands & prompts, `rex do`, `BROWSER=rex-open`, and `OSC 7501` agent status tracking
- **Live JSON config & `<2s` hot-swap**: edit `~/.config/vein/config.json` for instant theme/layout reloads, or run `./dev.sh` to rebuild and swap the UI in place without dropping a single terminal

---

## Workspaces, Liquid Waveforms & Dual Chrome

Group sessions under your host (`Host → Project → Tab → Pane`) with collapsible projects, live working directories, listening port pills, OSC 7501 approval alerts, and one-click rename (`Ctrl+Shift+R`). Toggle between the vertical sidebar and a compact horizontal top tab bar with `Ctrl+Shift+S`, or jump anywhere with the floating **Session Switcher** (`Ctrl+Shift+K`).

| Workspace & Split Panes | Liquid Activity Waveforms |
|---|---|
| ![Vein workspace with sidebar tree, Liquid Waveforms, and split panes](docs/screenshots/workspace.png) | ![Animated macro view of single-color 30fps Liquid Activity Waveforms](docs/demos/ghost-waveform.gif) |

| Floating Session Switcher (`Ctrl+Shift+K`) |
|---|
| ![Floating session switcher over collapsed horizontal tab bar](docs/screenshots/switcher.png) |

---

## Mission Control & Live Logs

Each workspace owns its own **`Mission`** and **`Logs`** views right beneath its sidebar header:

- **Topology (`Alt+2`)**: Primary coordinator hub connected to worker panes with smooth Bezier curves, live Liquid Activity sparklines, status pills (`Blocked`, `Working`, `Done`, `Idle`), and a slide-out inspector showing live terminal output tail, `Copy Tail`, and quick pane controls.
- **Board**: 4-lane Kanban (`Needs Attention`, `In Flight`, `Done`, `Idle`) combining live panes with `vein coord` tasks, plus built-in 38/62 coordinator split and rebalance actions.
- **Logs (`Alt+3`)**: High-density monospace stream of workspace status transitions, exits, ports, coordination notes, and PTY output with live `/` search, `Follow` pause, scope toggle, and filtered copy.

| Mission Topology | Mission Kanban Board |
|---|---|
| ![Mission Control topology graph with live sparklines](docs/screenshots/mission.png) | ![Four-lane Mission Kanban board](docs/screenshots/board.png) |

| Structured Workspace Logs |
|---|
| ![Structured live logs with search, Follow pause, and scope toggle](docs/screenshots/logs.png) |

---

## CLI, Layouts & Agent Skills

Vein doubles as a fast headless CLI for scripting workspaces and coordinating coding agents:

```sh
# Install Rex + Vein companion skills for Claude Code, Codex, OpenCode, Pi, and Antigravity
vein skill setup

# Control a running Vein window live
vein ctl view mission
vein ctl theme tokyo-night
vein ctl layout rebalance

# Export or apply declarative JSON workspace layouts
vein layout export vein > layout.json
vein layout apply layout.json
vein layout apply --allow-shell --yes layout.json   # required when layout panes specify "command"

# Post coordination notes, board tasks, and structured logs
vein coord post handoff api "Migration 004 ready for review"
vein coord task in_flight docs "Update CLI reference"
vein log emit ok build "Release binary compiled"
```

---

## Themes & Live Configuration

Vein watches `~/.config/vein/config.json` and repaints immediately on save. Built-in presets: `vein-obsidian` *(default)*, `rex-midnight`, `tokyo-night`, `catppuccin-mocha`, `gruvbox-dark`, `solarized-dark`.

```json
{
  "preset": "vein-obsidian",
  "font_pt": 13,
  "pane_radius": 10,
  "pane_gap": 8,
  "copy_on_select": true,
  "smart_ctrl_c": true
}
```

---

## Keybindings

On macOS, native `Cmd+*` shortcuts are supported alongside `Ctrl+Shift+*` (`Cmd+Shift+P` palette, `Cmd+K` switcher, `Cmd+S`/`Cmd+B` sidebar, `Cmd+Shift+A` watch sidebar, `Cmd+Shift+R` rename, `Cmd+T`/`Cmd+W` tab/close, `Cmd+D`/`Cmd+E`/`Cmd+Shift+D` splits, `Cmd+Z` zoom, `Cmd+F` find, `Cmd+1..9` tabs, `Cmd+=`/`Cmd+-`/`Cmd+0` font size).

| Shortcut | Action |
|---|---|
| `Alt+1` / `Alt+2` / `Alt+3` | Switch active workspace view: **Term** / **Mission** / **Logs** |
| `Ctrl+Shift+P` | Command Palette (includes `~/.config/rex/init.lua` actions) |
| `Ctrl+Shift+K` | Session / Project Switcher (`Filter or create...`) |
| `Ctrl+Shift+S` / `Ctrl+Shift+B` | Toggle Vertical Sidebar / Horizontal Top Tab Bar |
| `Ctrl+Shift+A` | Toggle Watch / Activity sidebar |
| `Ctrl+Shift+R` | Rename active workspace |
| `Ctrl+Shift+T` / `Ctrl+Shift+N` | New tab / New workspace |
| `Ctrl+Shift+D` / `Ctrl+Shift+E` | Split right / Split down |
| `Ctrl+Shift+Z` / `Ctrl+Shift+W` / `Ctrl+Shift+U` | Zoom pane / Close pane / Undo close |
| `Alt+Arrow` / `Ctrl+1..9` / `Ctrl+Tab` | Focus pane / Jump to tab / Cycle tabs |
| `Ctrl+=` / `Ctrl+-` / `Ctrl+0` | Font size up / down / reset |
| `Shift+PgUp` / `Shift+PgDn` / `Shift+Home` / `Shift+End` | Scroll terminal scrollback |
| `Ctrl+Click` | Open URL, OSC 8 link, or `file:line:col` path (works inside TUIs) |
| `Ctrl+Shift+C` / `Ctrl+Shift+V` / `Right-Click` | Copy / Paste / Pane context menu (`Ctrl+Shift+F` find) |

---

## Quick Start & Build from Source

### Prerequisites

- **Linux (Wayland/X11 + Vulkan)**: [Rex](https://www.superlogical.com/rex), [Blood](https://github.com/anomalyco/blood/tree/dev), Clang 19+, dev headers for Wayland, xkbcommon, HarfBuzz, FreeType, and Fontconfig (`wl-clipboard` recommended), and `wgpu-native` **v29.0.1.1** unpacked under `~/.local/wgpu-native` (override via `WGPU_PREFIX` or `WGPU_HOME`):

```sh
mkdir -p ~/.local/wgpu-native
curl -fsSL -o /tmp/wgpu-native.zip \
  https://github.com/gfx-rs/wgpu-native/releases/download/v29.0.1.1/wgpu-linux-x86_64-release.zip
unzip -o /tmp/wgpu-native.zip -d ~/.local/wgpu-native
rm /tmp/wgpu-native.zip
```

- **macOS (Metal/Cocoa)**: [Rex](https://www.superlogical.com/rex), [Blood](https://github.com/anomalyco/blood/tree/dev), and Xcode Command Line Tools (`xcode-select --install`) — links natively without `wgpu-native`
- **Windows (D3D12, experimental)**: [Blood](https://github.com/anomalyco/blood/tree/dev) (`blood build --release vein.main -o vein.exe`)

### Install

```sh
./install.sh     # builds ./vein, installs ~/.local/bin/vein + vein.desktop
./dev.sh         # hot-reload dev loop (<2s code swap, zero lost terminals)
./test.sh        # run isolated dev build, CLI, app, and terminal test suites
```

### Omarchy / Hyprland

Tag Vein's Wayland `app_id` (`vein`) in `~/.config/hypr/hyprland.lua` for native `Super+C` / `Super+V`:

```lua
o.window("vein", { tag = "+terminal" })
```

---

## License

[MIT](LICENSE)
