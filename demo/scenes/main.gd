extends Node3D

# Minimal demo scene for godot-dev-bridge: a slowly spinning cube + a label,
# built procedurally so the .tscn stays trivial. The `spin` command (registered
# by demo_bridge_commands.gd) rotates the cube on demand.


func _ready() -> void:
	var cam := Camera3D.new()
	cam.position = Vector3(0.0, 1.3, 3.4)
	cam.look_at(Vector3.ZERO, Vector3.UP)
	add_child(cam)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50.0, -34.0, 0.0)
	add_child(sun)

	var world_env := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.11, 0.12, 0.17)
	env.ambient_light_color = Color(0.55, 0.57, 0.66)
	env.ambient_light_energy = 0.7
	world_env.environment = env
	add_child(world_env)

	var cube := MeshInstance3D.new()
	cube.name = "Cube"
	cube.mesh = BoxMesh.new()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.36, 0.78, 0.95)
	cube.material_override = mat
	add_child(cube)

	var layer := CanvasLayer.new()
	var label := Label.new()
	label.text = "godot-dev-bridge — demo"
	label.position = Vector2(20.0, 16.0)
	label.add_theme_font_size_override("font_size", 22)
	layer.add_child(label)
	add_child(layer)


func _process(delta: float) -> void:
	var c := get_node_or_null("Cube")
	if c:
		c.rotate_y(delta * 0.6)  # idle spin so successive shots differ
