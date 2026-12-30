# Vein

Native Linux Wayland + GPU desktop client and agent mission control for [Rex](https://www.superlogical.com/rex), written in [Blood](https://github.com/anomalyco/blood/tree/dev).

![Vein demo tour](docs/demos/vein-demo.gif)

---

## Why Vein

Rex keeps your shells, PTYs, and split layouts alive in a local daemon. Vein connects straight to `$XDG_RUNTIME_DIR/rex/server.sock` and renders your workspaces natively on Linux with Wayland, Vulkan (`wgpu-native`), HarfBuzz, and FreeType — no Electron, no Chromium, and zero lost terminals when you restart or hot-swap the UI.

- **~4.7 MB** native release binary, **0% idle CPU** on Wayland / Hyprland
- **Per-workspace `Term | Mission | Logs`** built into the same window — switch from live terminals to agent topology, Kanban board, or structured event logs with `Alt+1` / `Alt+2` / `Alt+3`
- **Native Rex compatibility**: hosts, projects, tabs, splits, zoom, undo close, `init.lua` commands & prompts, `rex do`, `BROWSER=rex-open`, and `OSC 7501` agent status tracking
- **Live JSON config & `<2s` hot-swap**: edit `~/.config/vein/config.json` for instant theme/layout reloads, or run `./dev.sh` to rebuild and swap the UI in place without dropping a single terminal

---

## Workspaces & Dual Chrome

Group sessions under your host (`Host → Project → Tab → Pane`) with collapsible projects, live working directories, listening port pills, OSC 7501 status indicators, and one-click rename (`Ctrl+Shift+R`). Toggle between the vertical sidebar and a compact horizontal top tab bar with `Ctrl+Shift+S`, or jump anywhere with the floating **Session Switcher** (`Ctrl+Shift+K`).

| Workspace & Split Panes | Session Switcher (`Ctrl+Shift+K`) |
|---|---|
| ![Vein workspace with sidebar tree and split panes](docs/screenshots/workspace.png) | ![Floating session switcher over collapsed horizontal tab bar](docs/screenshots/switcher.png) |

---

## Mission Control & Live Logs

Each workspace includes its own **`Mission`** and **`Logs`** views right beneath its sidebar header:

- **Topology (`Alt+2`)**: Left coordinator hub connected to worker panes with live PTY throughput sparklines, status pills (`Blocked`, `Working`, `Done`, `Idle`), and a slide-out inspector showing live terminal output tail and quick pane actions.
- **Board**: 4-lane Kanban (`Needs Attention`, `In Flight`, `Done`, `Idle`) combining live panes with `vein coord` tasks, plus built-in 38/62 coordinator split and rebalance actions.
- **Logs (`Alt+3`)**: Live monochrome stream of workspace status transitions, exits, ports, coordination notes, and PTY activity with filtering and click-to-focus.

| Mission Topology | Mission Kanban Board |
|---|---|
| ![Mission Control topology graph with live sparklines](docs/screenshots/mission.png) | ![Four-lane Mission Kanban board](docs/screenshots/board.png) |

| Structured Workspace Logs |
|---|
| ![Structured live logs scoped to the active workspace](docs/screenshots/logs.png) |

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
| `Ctrl+Click` | Open URL, OSC 8 link, or file path (works inside mouse-tracking TUIs) |
| `Ctrl+Shift+C` / `Ctrl+Shift+V` / `Right-Click` | Copy / Paste / Pane context menu |

---

## Quick Start & Build from Source

### Prerequisites

- Linux with Wayland + Vulkan, [Rex](https://www.superlogical.com/rex), [Blood](https://github.com/anomalyco/blood/tree/dev), Clang 19+, and dev headers for Wayland, xkbcommon, HarfBuzz, FreeType, and Fontconfig (`wl-clipboard` recommended)
- `wgpu-native` **v29.0.1.1** unpacked under `~/.local/wgpu-native`:

```sh
mkdir -p ~/.local/wgpu-native
curl -fsSL -o /tmp/wgpu-native.zip \
  https://github.com/gfx-rs/wgpu-native/releases/download/v29.0.1.1/wgpu-linux-x86_64-release.zip
unzip -o /tmp/wgpu-native.zip -d ~/.local/wgpu-native
rm /tmp/wgpu-native.zip
```

### Install

```sh
./install.sh     # builds ./vein, links ~/.local/bin/vein, installs vein.desktop
./dev.sh         # hot-reload dev loop (<2s code swap, zero lost terminals)
./test.sh        # run build, CLI, and protocol checks
```

### Omarchy / Hyprland

Tag Vein's Wayland `app_id` (`vein`) in `~/.config/hypr/hyprland.lua` for native `Super+C` / `Super+V`:

```lua
o.window("vein", { tag = "+terminal" })
```

---

## License

[MIT](LICENSE)
