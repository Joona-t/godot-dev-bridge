extends Node3D

# A second demo scene so `gdbridge scene other` (or `scene res://scenes/other.tscn`)
# has something distinct to switch to.


func _ready() -> void:
	var cam := Camera3D.new()
	cam.position = Vector3(0.0, 1.0, 3.0)
	cam.look_at(Vector3.ZERO, Vector3.UP)
	add_child(cam)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55.0, 20.0, 0.0)
	add_child(sun)

	var world_env := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.17, 0.12, 0.15)
	env.ambient_light_energy = 0.7
	world_env.environment = env
	add_child(world_env)

	var sphere := MeshInstance3D.new()
	sphere.name = "Sphere"
	sphere.mesh = SphereMesh.new()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.95, 0.55, 0.72)
	sphere.material_override = mat
	add_child(sphere)

	var layer := CanvasLayer.new()
	var label := Label.new()
	label.text = "other scene"
	label.position = Vector2(20.0, 16.0)
	label.add_theme_font_size_override("font_size", 22)
	layer.add_child(label)
	add_child(layer)
