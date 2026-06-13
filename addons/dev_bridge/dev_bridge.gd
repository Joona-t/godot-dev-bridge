extends Node

# ── Godot Dev Bridge — core ───────────────────────────────────────────────
# A dev-only autoload that lets an external process (a CLI, an AI agent, a CI
# job) VIEW and DRIVE a running Godot game with no screenshare and no mouse.
#
# Protocol: a request/response pair of JSON files in a shared dir. The driver
# writes request.json with a monotonically rising `seq`; this node polls it each
# frame, runs the command, optionally renders the current frame to a PNG, and
# writes response.json with the same seq. Single writer per file + atomic
# temp-then-rename = no races across the driver's separate invocations.
#
# INERT unless the GODOT_DEV_BRIDGE env var is set — zero cost in shipped builds.
#
# The core is GAME-AGNOSTIC. Projects add their own commands at runtime via the
# registry: DevBridge.register_command("foo", a_callable). See docs/EXTENDING.md.
#
# MIT licensed — https://github.com/Joona-t/godot-dev-bridge

## A project command handler: func(args: Dictionary) -> Dictionary.
## Return a JSON-able Dictionary (becomes the command `result`). To report
## failure return {"_ok": false, "_error": "why"} (reserved keys).

const ENV_ENABLE := "GODOT_DEV_BRIDGE"
const ENV_DIR := "GODOT_BRIDGE_DIR"
const ENV_WIN := "GODOT_BRIDGE_WIN"
const ENV_NO_PARK := "GODOT_BRIDGE_NO_PARK"

# Built-in command names a project may NOT override (the driver must always be
# able to drive any project).
const _RESERVED := [
	"ping", "shot", "eval", "scene", "reload", "quit",
	"commands", "tree", "node", "key", "action", "click",
]

var _enabled := false
var _dir := ""
var _req_path := ""
var _resp_path := ""
var _status_path := ""
var _last_seq := 0
var _busy := false
var _busy_since := 0
var _registry := {}   # name -> {"callable": Callable, "help": String}


# ── Lifecycle ──────────────────────────────────────────────────────────────

func _ready() -> void:
	if not OS.has_environment(ENV_ENABLE):
		set_process(false)
		return
	_enabled = true
	_dir = OS.get_environment(ENV_DIR) if OS.has_environment(ENV_DIR) else _default_dir()
	_req_path = _dir.path_join("request.json")
	_resp_path = _dir.path_join("response.json")
	_status_path = _dir.path_join("status.json")

	DirAccess.make_dir_recursive_absolute(_dir)

	# Keep the main loop iterating even when the window is occluded / off-screen.
	# Desktop OSes gate the render loop on display vsync, so a hidden window can
	# stall the whole loop (and the bridge with it). Decouple from vsync and run
	# on a frame timer; disable low-processor idling. (macOS App Nap is handled
	# driver-side via `defaults write … NSAppSleepDisabled`.)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 30
	OS.low_processor_usage_mode = false

	# Background dev runs are silent — mute the master audio bus.
	AudioServer.set_bus_mute(0, true)

	# Skip any stale request left over from a previous run.
	var existing := _read_json(_req_path)
	if existing.has("seq"):
		_last_seq = int(existing["seq"])

	_park_window()

	# Heartbeat so the driver's `start` can wait for us to come alive.
	_write_json(_status_path, {
		"alive": true,
		"pid": OS.get_process_id(),
		"version": _project_version(),
		"godot": Engine.get_version_info().get("string", ""),
		"dir": _dir,
	})
	print("[DevBridge] online — dir=%s last_seq=%d" % [_dir, _last_seq])


func _default_dir() -> String:
	# Cross-platform temp dir. The driver normally passes GODOT_BRIDGE_DIR
	# explicitly (a per-project subdir), so this is only a manual-run fallback.
	for key in ["TMPDIR", "TEMP", "TMP"]:
		if OS.has_environment(key):
			return OS.get_environment(key).path_join("godot_dev_bridge")
	return "/tmp/godot_dev_bridge"


func _park_window() -> void:
	# Keep the window rendering (do NOT minimize — the OS can suspend the
	# drawable). Shrink it and shove it into a corner so it's out of the way.
	if OS.has_environment(ENV_NO_PARK):
		return
	if OS.has_environment(ENV_WIN):
		var parts := OS.get_environment(ENV_WIN).split("x")
		if parts.size() == 2:
			DisplayServer.window_set_size(Vector2i(int(parts[0]), int(parts[1])))
	var screen := DisplayServer.screen_get_size()
	DisplayServer.window_set_position(Vector2i(maxi(0, screen.x - 220), 40))


# ── Public registry API (projects call these) ──────────────────────────────

## True if the bridge is active (GODOT_DEV_BRIDGE set). Projects guard on this
## so their command providers stay inert in shipped builds.
func is_enabled() -> bool:
	return _enabled


## Register a project command. `handler` takes a Dictionary of args and returns
## a JSON-able Dictionary. Built-in names are reserved and cannot be overridden.
func register_command(name: String, handler: Callable, help: String = "") -> void:
	if name in _RESERVED:
		push_warning("[DevBridge] '%s' is a reserved built-in; registration ignored." % name)
		return
	_registry[name] = {"callable": handler, "help": help}


func unregister_command(name: String) -> void:
	_registry.erase(name)


func has_command(name: String) -> bool:
	return name in _RESERVED or _registry.has(name)


## [{ "name": ..., "help": ... }, ...] for every project-registered command.
func registered_commands() -> Array:
	var out := []
	for name in _registry:
		out.append({"name": name, "help": _registry[name].get("help", "")})
	return out


# ── Poll loop ──────────────────────────────────────────────────────────────

func _process(_delta: float) -> void:
	if _busy:
		# Watchdog: a capture await that never fires (rendering stall) would
		# otherwise wedge the bridge forever. Abandon a stuck command after 5s.
		if Time.get_ticks_msec() - _busy_since > 5000:
			push_warning("[DevBridge] watchdog: abandoning stuck command")
			_busy = false
		else:
			return
	if not FileAccess.file_exists(_req_path):
		return
	var req := _read_json(_req_path)
	if not req.has("seq"):
		return
	var seq := int(req["seq"])
	if seq <= _last_seq:
		return
	_last_seq = seq
	_busy = true
	_busy_since = Time.get_ticks_msec()
	_dispatch(seq, req)


# ── Dispatch: built-ins → registry → unknown ───────────────────────────────

func _dispatch(seq: int, req: Dictionary) -> void:
	var cmd := str(req.get("cmd", ""))
	var args: Dictionary = req.get("args", {})
	var result := {}
	var ok := true
	var err := ""

	match cmd:
		"ping":
			result = {
				"version": _project_version(),
				"godot": Engine.get_version_info().get("string", ""),
				"scene": _scene_name(),
				"fps": Engine.get_frames_per_second(),
				"registered": _registry.size(),
			}
		"commands":
			result = {"builtins": _RESERVED, "registered": registered_commands()}
		"shot":
			pass  # capture handled by the shared `shot` field below
		"eval":
			var ev := _eval(str(args.get("code", "")))
			ok = ev.get("ok", false)
			err = str(ev.get("error", ""))
			result = {"value": ev.get("value", null)}
		"scene":
			result = _change_scene(str(args.get("path", "")))
			ok = not result.has("_error")
		"reload":
			get_tree().reload_current_scene()
			result = {"reloaded": _scene_name()}
		"tree":
			result = {"tree": _dump_tree(get_tree().current_scene, int(args.get("depth", 3)))}
		"node":
			result = _dump_node(str(args.get("path", "")))
			ok = not result.has("_error")
		"key":
			result = _inject_key(int(args.get("code", 0)), not bool(args.get("up", false)))
		"action":
			result = _inject_action(str(args.get("name", "")), not bool(args.get("up", false)))
		"click":
			result = _inject_click(float(args.get("x", 0.0)), float(args.get("y", 0.0)))
		"quit":
			_respond(seq, true, {"bye": true}, "")
			get_tree().quit()
			return
		_:
			# Project-registered command, or unknown.
			if _registry.has(cmd):
				var r: Dictionary = _call_registered(cmd, args)
				ok = r.get("_ok", true)
				err = str(r.get("_error", ""))
				r.erase("_ok")
				r.erase("_error")
				result = r
			else:
				ok = false
				err = "unknown command: %s (try `commands`)" % cmd

	# Optional frame capture for any command that asks for it.
	var shot_path := str(req.get("shot", ""))
	if shot_path != "" and ok:
		var settle := int(req.get("settle", 2))
		await _capture(shot_path, settle)
		result["shot"] = shot_path

	_respond(seq, ok, result, err)
	_busy = false


func _call_registered(cmd: String, args: Dictionary) -> Dictionary:
	var entry: Dictionary = _registry[cmd]
	var cb: Callable = entry["callable"]
	if not cb.is_valid():
		return {"_ok": false, "_error": "handler for '%s' is no longer valid" % cmd}
	var out: Variant = cb.call(args)
	if out is Dictionary:
		return out
	return {"value": _jsonable(out)}


# ── Built-in implementations ───────────────────────────────────────────────

func _change_scene(path: String) -> Dictionary:
	if path == "":
		return {"_error": "scene requires a res:// path"}
	if not ResourceLoader.exists(path):
		return {"_error": "no scene at %s" % path}
	get_tree().change_scene_to_file(path)
	return {"scene": path}


func _dump_tree(node: Node, depth: int) -> Variant:
	if node == null:
		return null
	var d := {"name": node.name, "class": node.get_class()}
	if depth > 0 and node.get_child_count() > 0:
		var kids := []
		for c in node.get_children():
			kids.append(_dump_tree(c, depth - 1))
		d["children"] = kids
	return d


func _dump_node(path: String) -> Dictionary:
	var node := get_tree().current_scene.get_node_or_null(path) if get_tree().current_scene else null
	if node == null:
		# Allow absolute paths from the root too.
		node = get_node_or_null(path)
	if node == null:
		return {"_error": "no node at %s" % path}
	var props := {}
	for p in node.get_property_list():
		if int(p.get("usage", 0)) & PROPERTY_USAGE_SCRIPT_VARIABLE:
			var n: String = p["name"]
			props[n] = _jsonable(node.get(n))
	return {"name": node.name, "class": node.get_class(), "props": props}


func _inject_key(code: int, pressed: bool) -> Dictionary:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.physical_keycode = code
	ev.pressed = pressed
	Input.parse_input_event(ev)
	return {"key": code, "pressed": pressed}


func _inject_action(name: String, pressed: bool) -> Dictionary:
	if name == "":
		return {"_error": "action requires a name"}
	if pressed:
		Input.action_press(name)
	else:
		Input.action_release(name)
	return {"action": name, "pressed": pressed}


func _inject_click(x: float, y: float) -> Dictionary:
	var pos := Vector2(x, y)
	for pressed in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = pressed
		ev.position = pos
		ev.global_position = pos
		Input.parse_input_event(ev)
	return {"click": [x, y]}


# ── eval (GDScript REPL) ───────────────────────────────────────────────────

func _eval(code: String) -> Dictionary:
	# Compile a throwaway GDScript so eval supports full statements (assignment,
	# multi-line, loops) — not just expressions. Autoloads resolve by name
	# natively; the SceneTree / current scene arrive as `tree` / `scene`.
	if code.strip_edges() == "":
		return {"ok": false, "error": "empty code"}
	var oneline := code.replace("\n", " ").strip_edges()
	var r := _run_src("\treturn " + oneline)
	if r.get("compile_ok", false):
		return {"ok": true, "value": r.get("value")}
	var body := ""
	for line in code.split("\n"):
		body += "\t" + line + "\n"
	var r2 := _run_src(body)
	if not r2.get("compile_ok", false):
		return {"ok": false, "error": "compile error (see the Godot log)"}
	return {"ok": true, "value": r2.get("value")}


func _run_src(indented_body: String) -> Dictionary:
	# The throwaway script extends Node and is briefly added to the tree, so
	# inside `run()` the usual Godot idioms work: `get_tree()`, `self` (a Node),
	# plus the injected `tree` / `scene`. Autoloads resolve by name.
	var src := "extends Node\nfunc run(tree, scene):\n" + indented_body + "\n"
	var script := GDScript.new()
	script.source_code = src
	var e := script.reload()
	if e != OK:
		return {"compile_ok": false, "value": null}
	var inst := Node.new()
	inst.set_script(script)
	add_child(inst)
	var out: Variant = inst.call("run", get_tree(), get_tree().current_scene)
	inst.queue_free()
	return {"compile_ok": true, "value": _jsonable(out)}


# ── Frame capture ──────────────────────────────────────────────────────────

func _capture(path: String, settle_frames: int) -> void:
	for i in maxi(1, settle_frames):
		await RenderingServer.frame_post_draw
	var tex := get_viewport().get_texture()
	if tex == null:
		return
	var img := tex.get_image()
	if img == null:
		return
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	img.save_png(path)


# ── IO + helpers ───────────────────────────────────────────────────────────

func _respond(seq: int, ok: bool, result: Dictionary, err: String) -> void:
	_write_json(_resp_path, {"seq": seq, "ok": ok, "error": err, "result": result})


func _read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var txt := f.get_as_text()
	f.close()
	var parsed: Variant = JSON.parse_string(txt)
	return parsed if parsed is Dictionary else {}


func _write_json(path: String, data: Dictionary) -> void:
	# Atomic: write tmp then rename so the reader never sees a half-written file.
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify(data))
	f.close()
	DirAccess.rename_absolute(tmp, path)


func _jsonable(v: Variant) -> Variant:
	match typeof(v):
		TYPE_VECTOR2, TYPE_VECTOR2I:
			return [v.x, v.y]
		TYPE_VECTOR3, TYPE_VECTOR3I:
			return [v.x, v.y, v.z]
		TYPE_COLOR:
			return "#" + (v as Color).to_html()
		TYPE_OBJECT:
			return str(v)
		_:
			return v


func _scene_name() -> String:
	var s := get_tree().current_scene
	return s.name if s else "<none>"


func _project_version() -> String:
	return str(ProjectSettings.get_setting("application/config/version", "dev"))
