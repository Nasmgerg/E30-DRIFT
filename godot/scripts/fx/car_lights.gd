extends Node3D
## Car lights (F6.5): headlights (two spot lights), tail lights that glow
## brighter when braking or on the handbrake, and a soft red glow on the road.
## Add as a child of the Vehicle. Positions measured on e30_body.gltf
## (the car faces -Z; rear lamp clusters at x +-0.29..0.77, y 0.58..0.73, z 2.05..2.15).

@export var headlights := true
@export var headlight_energy := 6.0
@export var headlight_range := 45.0
@export var tail_energy := 0.6
@export var brake_energy := 4.0

var _car: Vehicle
var _tail_mat: StandardMaterial3D
var _glow: OmniLight3D


func _ready() -> void:
	_car = get_parent() as Vehicle
	_tail_mat = StandardMaterial3D.new()
	_tail_mat.albedo_color = Color(0.5, 0.02, 0.02)
	_tail_mat.emission_enabled = true
	_tail_mat.emission = Color(1.0, 0.05, 0.03)
	_tail_mat.emission_energy_multiplier = tail_energy
	for x in [-0.53, 0.53]:
		var lamp := MeshInstance3D.new()
		var quad := QuadMesh.new()
		quad.size = Vector2(0.42, 0.12)
		lamp.mesh = quad
		lamp.material_override = _tail_mat
		lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lamp.position = Vector3(x, 0.63, 2.165)   # QuadMesh faces +Z = backwards
		add_child(lamp)
	_glow = OmniLight3D.new()
	_glow.light_color = Color(1.0, 0.1, 0.05)
	_glow.omni_range = 3.0
	_glow.light_energy = 0.0
	_glow.position = Vector3(0, 0.6, 2.4)
	add_child(_glow)
	if headlights:
		for x in [-0.5, 0.5]:
			var spot := SpotLight3D.new()
			spot.position = Vector3(x, 0.6, -2.0)   # spot lights shine along -Z = forward
			spot.rotation_degrees = Vector3(-4, 0, 0)
			spot.light_color = Color(1.0, 0.93, 0.8)
			spot.light_energy = headlight_energy
			spot.spot_range = headlight_range
			spot.spot_angle = 28.0
			spot.shadow_enabled = false
			add_child(spot)


func _process(_delta: float) -> void:
	if _car == null:
		return
	var braking := _car.brake_input > 0.05 or _car.handbrake_input > 0.05
	_tail_mat.emission_energy_multiplier = brake_energy if braking else tail_energy
	_glow.light_energy = 1.2 if braking else 0.0
