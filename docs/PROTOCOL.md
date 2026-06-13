# Protocol

The driver (CLI) and the `DevBridge` autoload communicate through three JSON files
in a shared directory. No sockets, no ports — just files, which makes it trivial to
drive from any language and robust across separate CLI invocations.

## The directory

Default: `<os-temp>/godot_dev_bridge/<sha1(project_root)[:8]>/`, computed identically
by the CLI and passed to the game via the `GODOT_BRIDGE_DIR` env var (so two projects
never collide). Override with `GODOT_BRIDGE_DIR`.

| File | Writer | Purpose |
|---|---|---|
| `status.json` | bridge | heartbeat written once on boot: `{alive, pid, version, godot, dir}` |
| `request.json` | driver | the current command: `{seq, cmd, args, shot?, settle?}` |
| `response.json` | bridge | the result for a `seq`: `{seq, ok, error, result}` |
| `godot.pid` / `godot.log` | driver | launched PID + stdout/stderr (for `stop` + debugging) |

## The cycle

1. Driver reads `request.json` to get the current `seq`, writes a new request with
   `seq+1` (atomic: write `request.json.tmp`, then `os.replace`).
2. Bridge polls `request.json` every frame; when it sees a `seq` greater than the last
   it handled, it runs the command.
3. If the request has a `shot` field, the bridge `await`s `settle` frames, then saves
   `get_viewport().get_texture().get_image()` to that PNG path.
4. Bridge writes `response.json` (atomic) with the same `seq`.
5. Driver polls `response.json` until `seq` matches, then returns the result.

Single writer per file + atomic temp-then-rename means neither side ever reads a
half-written file, and the `seq` guard means stale requests are ignored (including any
left over from a previous run).

## Request

```json
{ "seq": 7, "cmd": "shot", "args": {}, "shot": "/abs/out.png", "settle": 2 }
```

- `cmd` — a built-in or a project-registered command name.
- `args` — a JSON object passed to the handler.
- `shot` (optional) — absolute PNG path; any command can also capture a frame.
- `settle` (optional) — frames to wait before capture (default 2).

## Response

```json
{ "seq": 7, "ok": true, "error": "", "result": { "shot": "/abs/out.png" } }
```

- `ok` — false on failure; `error` carries the message.
- `result` — the command's return Dictionary; includes `"shot"` when a frame was saved.

## Built-in commands

`ping`, `commands`, `shot`, `eval`, `scene`, `reload`, `tree`, `node`, `key`,
`action`, `click`, `quit`. These names are reserved (a project cannot override them).

## Dispatch order

1. Built-ins (above).
2. Project-registered commands (the registry).
3. Otherwise → `ok:false, error:"unknown command: <cmd> (try \`commands\`)"`.

There is deliberately **no** implicit `eval` fallback — a typo must never silently run
GDScript against a live game.

## Driving it without the CLI

Any process can drive the bridge: write `request.json` and read `response.json`. The
CLI is just a convenience wrapper. Example (bash + jq) once the game is running:

```bash
DIR=$(python3 -c 'import hashlib,tempfile,os;r=os.path.abspath("PROJECT");print(os.path.join(tempfile.gettempdir(),"godot_dev_bridge",hashlib.sha1(r.encode()).hexdigest()[:8]))')
SEQ=$(( $(jq .seq "$DIR/request.json" 2>/dev/null || echo 0) + 1 ))
echo "{\"seq\":$SEQ,\"cmd\":\"ping\",\"args\":{}}" > "$DIR/request.json.tmp" && mv "$DIR/request.json.tmp" "$DIR/request.json"
# then poll "$DIR/response.json" for .seq == $SEQ
```

## Background rendering

On boot the bridge sets `window_set_vsync_mode(VSYNC_DISABLED)`, `Engine.max_fps = 30`,
`low_processor_usage_mode = false`, mutes the master audio bus, and parks the window in
a corner (not minimized — minimizing can suspend the drawable). The CLI additionally
disables macOS App Nap. Together these keep frames flowing while the window is in the
background. A 5-second watchdog releases the busy flag if a capture ever stalls.
