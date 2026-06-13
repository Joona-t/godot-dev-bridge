# Changelog

All notable changes to godot-dev-bridge. Semantic versioning.

## [0.1.0] — 2026-06-13

Initial public release. Extracted and generalized from a game-specific dev tool.

### Added
- **Core autoload** (`addons/dev_bridge/dev_bridge.gd`): env-guarded
  (`GODOT_DEV_BRIDGE`), JSON request/response file protocol with monotonic `seq`,
  atomic temp-then-rename IO, a 5s watchdog, and a status heartbeat. Boots with the
  render loop decoupled from vsync (`VSYNC_DISABLED` + `Engine.max_fps`), low-processor
  idling off, the master audio bus muted, and the window parked — so it keeps rendering
  while backgrounded. Inert (zero cost) in shipped builds.
- **Built-in commands**: `ping`, `commands`, `shot`, `eval` (compiles a throwaway
  `Node` script so `get_tree()`/`self`/`tree`/`scene` and autoloads all work),
  `scene`, `reload`, `tree`, `node`, `key`, `action`, `click`, `quit`.
- **Command registry**: `register_command(name, Callable, help)` /
  `unregister_command` / `has_command` / `registered_commands` / `is_enabled` so
  projects add their own verbs at runtime. Dispatch is built-ins → registry → a clear
  "unknown command" error (no implicit eval fallback). Built-in names are reserved.
- **EditorPlugin** (`plugin.gd`, `plugin.cfg`): enabling the addon auto-registers the
  `DevBridge` autoload — no hand-editing project.godot.
- **CLI** (`cli/gdbridge`): stdlib-only, cross-platform. Project-root discovery, Godot
  binary detection, per-project temp dir, generic verbs, a `call NAME k=v` passthrough,
  and optional `.gdbridge.json` aliases (typed subcommands + `scene_map`). Targeted
  PID-file kill; macOS App Nap disabled on start; always launches windowed.
- **Demo project** (`demo/`), **docs** (PROTOCOL, EXTENDING), **AGENTS.md**, and a
  **Claude Code skill** (`integrations/claude-code/`).

### Known limitations
- Only macOS is maintainer-tested; Linux/Windows paths are community-tested.
- Some Linux/Windows compositors throttle fully-occluded windows. A `SubViewport`
  capture path (occlusion-independent) is planned for v1.1.
