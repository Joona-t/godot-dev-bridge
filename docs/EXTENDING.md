# Extending the bridge with your own commands

The published core is game-agnostic. Your project adds its own verbs at runtime —
no fork, no core edits.

## 1. Write a command provider

A provider is an ordinary `Node` autoload that registers `Callable`s on the bridge.
Each handler takes a `Dictionary` of args and returns a JSON-able `Dictionary`.

```gdscript
# res://my_bridge_commands.gd
extends Node

func _ready() -> void:
    var bridge := get_node_or_null("/root/DevBridge")
    if bridge == null or not bridge.is_enabled():
        return                                   # bridge inert -> provider inert
    bridge.register_command("spawn",  _spawn,  "spawn N enemies at the player")
    bridge.register_command("kill",   _kill,   "kill entity by id")
    bridge.register_command("state",  _state,  "dump game state as JSON")

func _spawn(args: Dictionary) -> Dictionary:
    var n := int(args.get("n", 1))
    for i in n:
        World.spawn_enemy()
    return {"spawned": n, "total": World.enemy_count()}

# Report failure with the reserved keys _ok / _error:
func _kill(args: Dictionary) -> Dictionary:
    var id := int(args.get("id", -1))
    if not World.has_entity(id):
        return {"_ok": false, "_error": "no entity %d" % id}
    World.kill(id)
    return {"killed": id}
```

## 2. Register it AFTER the DevBridge autoload

Autoloads run their `_ready()` in declaration order, so list your provider **below**
`DevBridge` in *Project Settings → Autoload* (or in `project.godot`):

```ini
[autoload]
DevBridge="*res://addons/dev_bridge/dev_bridge.gd"
MyBridgeCommands="*res://my_bridge_commands.gd"
```

The provider guards on `is_enabled()`, so in shipped builds (no `GODOT_DEV_BRIDGE`)
it does nothing.

## 3. Call your commands

```bash
gdbridge call spawn n=5            # generic passthrough, works immediately
gdbridge call state --shot s.png   # any command can also capture a frame
gdbridge commands                  # confirms your verbs are registered
```

## Friendly aliases

`call name k=v` always works with zero config. For nicer ergonomics, add a
`.gdbridge.json` at your project root to declare typed subcommands:

```jsonc
{
  "godot": "auto",                              // or an explicit path
  "scene": "res://scenes/main.tscn",            // default boot scene
  "scene_map": { "menu": "res://scenes/menu.tscn" },  // short names for `scene`/`start --scene`
  "aliases": {
    "spawn": { "cmd": "spawn", "args": ["n:int=1"], "shot": true },
    "kill":  { "cmd": "kill",  "args": ["id:int"] },
    "focus": { "cmd": "focus", "args": ["id:int?"], "flags": {"--zoom": "z:float"}, "shot": true },
    "step":  { "cmd": "step",  "args": ["n:int=1"], "timeout": "n*0.05+10" }
  }
}
```

Now `gdbridge spawn 5`, `gdbridge kill 12`, `gdbridge focus 0 --zoom 12`,
`gdbridge step 200` all work as typed subcommands. The alias DSL:

- **args**: `"name:type[=default][?]"` — `type` ∈ `int|float|bool|str`; `?` or a
  default makes it optional. Become positional CLI args.
- **flags**: `{"--name": "argname:type"}` (or `"x:int,y:int"` for two values).
- **shot**: `true` → also capture a frame to `<dir>/frame.png` (override with `-s`).
- **timeout**: an arithmetic expression over the arg values (e.g. a long `step`).

Aliases are pure CLI sugar — they lower to the exact same `{cmd, args}` request as
`call`. The protocol and core never learn your game's vocabulary.

## Rules

- **Reserved names**: the built-ins (`ping shot eval scene reload quit commands tree
  node key action click`) cannot be overridden — the driver must always be able to
  drive any project. Registering one is ignored with a warning.
- **Don't block**: handlers run on the main thread inside `_process`. Keep them quick;
  for long work, kick it off and return a handle.
- **Keep it JSON-able**: return Dictionaries of strings/numbers/bools/arrays. Godot
  types (`Vector2/3`, `Color`) are auto-converted by the bridge if you return them raw.
