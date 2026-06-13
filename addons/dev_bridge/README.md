# Dev Bridge (addon)

The `DevBridge` autoload — view and drive a running Godot game over a JSON file
protocol, with no screenshare or mouse. This folder is the entire addon; the
companion CLI, demo, and docs live in the
[godot-dev-bridge repo](https://github.com/Joona-t/godot-dev-bridge).

## Install
1. Copy this `dev_bridge/` folder into your project's `addons/` (or install via the
   Asset Library).
2. **Project Settings → Plugins → Dev Bridge → Enable.** This registers the
   `DevBridge` autoload for you.

The autoload is **inert unless the `GODOT_DEV_BRIDGE` env var is set** (the `gdbridge`
CLI sets it on launch), so it costs nothing in shipped builds.

## Use
Grab the CLI from the repo and run `gdbridge start` inside your project. See the repo
README, `docs/PROTOCOL.md`, and `docs/EXTENDING.md`.

## Add your own commands
```gdscript
# autoloaded AFTER DevBridge:
func _ready():
    var b := get_node_or_null("/root/DevBridge")
    if b and b.is_enabled():
        b.register_command("spawn", _spawn, "spawn N enemies")
```

MIT © Joona Tyrninoksa.
