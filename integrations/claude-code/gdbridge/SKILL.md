---
name: gdbridge
description: View and drive a running Godot game from the shell with no screenshare or mouse — render frames to PNG you can read, inspect/eval live state, switch scenes, inject input, and call project-registered commands. Use whenever you're working on a Godot 4 project that has the godot-dev-bridge addon (look for `addons/dev_bridge/`, a `.gdbridge.json`, or a `DevBridge` autoload) and you need to SEE or DRIVE the running game to verify a change — instead of asking the human to look, or using desktop screenshot/mouse automation.
---

# Driving a Godot game with gdbridge

`gdbridge` lets you close the see-it loop on Godot work: change code, render a frame,
and actually look at it — no screenshare, no mouse, runs muted in a parked background
window so the human keeps working.

## When to use
The project has `addons/dev_bridge/`, a `.gdbridge.json`, or a `DevBridge` autoload.
Reach for this instead of `claude-in-chrome`/computer-use (those are for browsers/desktop,
not a Godot game) and instead of asking the human to eyeball the window.

## The loop
1. **Start once**: `gdbridge start` (run from inside the project; it walks up to
   `project.godot`). It kills any prior Godot, launches windowed-but-parked + muted, and
   returns when online. Prints a `godot.log` path — check it if anything times out
   (a timeout usually means the game crashed).
2. **Inspect as data first** (faster/cheaper than a screenshot):
   - `gdbridge ping` — alive? scene/version/fps.
   - `gdbridge commands` — what verbs this project registered.
   - `gdbridge tree --depth N` / `gdbridge node <path>` — structure / a node's script vars.
   - `gdbridge eval 'return <expr>'` — read any state. `get_tree()`, `self` (a Node),
     `tree`, `scene`, and autoloads-by-name all resolve.
3. **See it**: `gdbridge shot out.png`, then **Read the PNG**. Most commands accept
   `-s out.png` to capture in the same call (e.g. `gdbridge call focus id=0 -s look.png`).
4. **Drive it**: `gdbridge call <name> k=v …` for any registered command (or a friendly
   alias from `.gdbridge.json`, e.g. `gdbridge spin 90`); `gdbridge key/action/click x y`
   for input; `gdbridge scene <res://…|short>` / `gdbridge reload` to navigate.
5. **Stop** when done: `gdbridge stop`.

## Rules
- **Look, don't guess.** After a visual change, capture and read the frame — never claim
  it renders correctly without looking.
- **Prefer eval/node/inspect over screenshots** for facts you can read as data; reserve
  `shot` for what only eyes can judge.
- **One instance.** Let `start`/`stop` own Godot; don't launch it another way in parallel.
- **`eval` is an escape hatch.** For repeatable actions, add a registered command
  (`DevBridge.register_command`) rather than brittle eval strings.
- Frames come from the game's offscreen framebuffer, so capture works while the window is
  backgrounded — you can iterate while the human uses other apps.

## If the project has no provider yet
You can still use every built-in (`ping/shot/eval/scene/reload/tree/node/key/action/click`).
To add game-specific verbs, register `Callable`s on `DevBridge` in an autoload — see the
addon's `docs/EXTENDING.md`.
