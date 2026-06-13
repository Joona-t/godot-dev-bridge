# Driving godot-dev-bridge from an AI agent

This tool exists so a coding agent can **change Godot code, render a frame, and look
at it** — closing the see-it loop without screenshare or mouse control. This file is
the contract for any agent (Claude Code, Cursor, Aider, a custom harness, …).

## The loop

1. **Start once** per session: `gdbridge start` (from inside the project, or
   `gdbridge --project <root> start`). It launches the game windowed-but-parked and
   muted, and returns when the bridge is online. It kills any prior Godot first.
2. **Inspect without pixels** when you can — it's faster and cheaper than a screenshot:
   - `gdbridge ping` — is it alive? which scene/version?
   - `gdbridge commands` — what verbs does this project expose?
   - `gdbridge tree --depth N` / `gdbridge node <path>` — scene structure / a node's vars.
   - `gdbridge eval 'return <expr>'` — read any state. `get_tree()`, `self` (a Node),
     `tree`, `scene`, and autoloads-by-name are all available.
3. **See it** when you need to judge visuals: `gdbridge shot out.png`, then **open/read
   the PNG**. Most commands take `-s out.png` to capture in the same call (e.g.
   `gdbridge call focus id=0 -s look.png`).
4. **Drive it**: project commands via `gdbridge call <name> k=v …` (or friendly aliases
   if the project ships a `.gdbridge.json`); input via `key` / `action` / `click x y`;
   navigation via `scene` / `reload`.
5. **Stop** when done: `gdbridge stop`.

## Rules of thumb

- **Look, don't guess.** After a visual change, capture and actually read the frame.
  Don't claim something renders correctly without looking at the PNG.
- **Prefer `eval`/`inspect`/`node` over screenshots** for facts you can read as data
  (positions, counts, state). Reserve `shot` for things only your eyes can judge.
- **One Godot instance.** `start`/`stop` manage it; don't launch Godot another way in
  parallel — the protocol assumes a single instance per project.
- **`eval` is an escape hatch, not the primary driver.** For repeatable actions, ask
  the project to register a command (see [docs/EXTENDING.md](docs/EXTENDING.md)) rather
  than shipping brittle `eval` strings.
- **It's a dev tool.** The bridge is env-guarded (`GODOT_DEV_BRIDGE`) and inert in
  shipped builds; never rely on it at runtime in production.
- **Backgrounded is fine.** It keeps responding while the window is unfocused/parked, so
  the human can work in other apps while you iterate. If a command ever times out, the
  game likely crashed — check the `godot.log` path that `start` printed.

## Minimal session

```bash
gdbridge start
gdbridge ping
gdbridge commands
gdbridge shot /tmp/before.png      # read it
# ... edit code, gdbridge reload ...
gdbridge shot /tmp/after.png       # read it, compare
gdbridge stop
```
