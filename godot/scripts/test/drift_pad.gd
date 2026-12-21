extends Node3D
## Builds the visual markings of the flat test pad at start-up:
## a line grid for speed reference, a cone circle for donuts and a slalom.
## The markings have no collision.

@export var grid_size := 2000.0
@export var grid_step := 25.0

func _ready() -> void:
	var line_mat := StandardMaterial3D.new()
	line_mat.albedo_color = Color(0.85, 0.85, 0.8)
	var cone_mat := StandardMaterial3D.new()
	cone_mat.albedo_color = Color(1.0, 0.35, 0.05)
	var half := grid_size * 0.5
	var x := -half
	while x <= half:
		_add_box(Vector3(x, 0.005, 0), Vector3(0.15, 0.01, grid_size), line_mat)
		_add_box(Vector3(0, 0.005, x), Vector3(grid_size, 0.01, 0.15), line_mat)
		x += grid_step
	# Donut circle, radius 15 m, to the left of the start.
	for i in 16:
		var a := TAU * i / 16.0
		_add_cone(Vector3(-40 + cos(a) * 15.0, 0, -60 + sin(a) * 15.0), cone_mat)
	# Slalom straight ahead, one cone every 30 m.
	for i in 8:
		_add_cone(Vector3(0, 0, -120 - i * 30.0), cone_mat)

func _add_box(pos: Vector3, size: Vector3, mat: Material) -> void:
	var m := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	m.mesh = b
	m.material_override = mat
	m.position = pos
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(m)

func _add_cone(pos: Vector3, mat: Material) -> void:
	var m := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = 0.02
	c.bottom_radius = 0.18
	c.height = 0.5
	m.mesh = c
	m.material_override = mat
	m.position = pos + Vector3(0, 0.25, 0)
	add_child(m)
