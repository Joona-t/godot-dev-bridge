extends Node

# Demo command provider. Shows the ONE thing a project does to add its own
# commands to the bridge: in _ready (after the DevBridge autoload), guard on the
# bridge being enabled, then register Callables. Inert in shipped builds.
#
# This is the template projects copy — see docs/EXTENDING.md.


func _ready() -> void:
	var bridge := get_node_or_null("/root/DevBridge")
	if bridge == null or not bridge.is_enabled():
		return
	bridge.register_command("spin", _spin, "rotate the demo cube by `deg` degrees")


func _spin(args: Dictionary) -> Dictionary:
	var scene := get_tree().current_scene
	var cube: Node3D = scene.get_node_or_null("Cube") if scene else null
	if cube == null:
		return {"_ok": false, "_error": "no Cube in the current scene"}
	var deg := float(args.get("deg", 45.0))
	cube.rotate_y(deg_to_rad(deg))
	return {"deg": deg, "rotation_y_deg": rad_to_deg(cube.rotation.y)}
