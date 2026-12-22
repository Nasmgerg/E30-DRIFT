extends Node3D
## Car lights (F6.5, F2.6): low beam, and tail / brake lights. The low beam is two
## spot lights: a strong one with a projector texture that only lights the road (it
## is hit at a very flat angle, so it needs a lot of light), and a weak one for
## grass, posts, guardrails and trees, which would burn out in the strong one.
## The rear lamps are the car's own lenses (assets/materials/car_lens.gdshader); this script sets
## their "brake" parameter and adds a soft red glow behind the car when braking.
## Add as a child of the Vehicle.

@export var headlights := true
## Strength of the light pool on the road, and how far it reaches (m).
@export var road_beam_energy := 60.0
@export var road_beam_range := 90.0
## Strength of the light on everything else.
@export var object_beam_energy := 2.5
@export var object_beam_range := 45.0
@export var brake_glow := 0.6
## Faint red light behind the car while the tail lights are on.
@export var tail_glow := 0.07
## Seconds for the brake light to fade in or out.
@export var brake_fade := 0.06

const LENS_SURFACE := 9
const LAYER_ROAD := 2   # render layer of TRK_Road (set in track_import.gd)

var _car: Vehicle
var _lens: ShaderMaterial
var _glow: OmniLight3D
var _brake := 0.0


func _ready() -> void:
	_car = get_parent() as Vehicle
	var body := get_node_or_null("../Body/CAR_Body") as MeshInstance3D
	if body:
		_lens = body.get_surface_override_material(LENS_SURFACE) as ShaderMaterial
	_glow = OmniLight3D.new()
	_glow.light_color = Color(1.0, 0.1, 0.05)
	_glow.omni_range = 3.0
	_glow.light_specular = 0.0   # no bright dot on the bumper
	_glow.light_energy = 0.0
	_glow.position = Vector3(0, 0.6, 2.6)
	add_child(_glow)
	if headlights:
		var road := _add_beam(road_beam_energy, road_beam_range, 38.0)
		road.light_cull_mask = LAYER_ROAD
		road.light_projector = preload("res://assets/fx/headlight_cookie.png")
		road.spot_attenuation = 0.0         # distance and edges are in the texture
		road.spot_angle_attenuation = 0.05
		# Godot only projects the texture when shadows are on. No object is on the
		# caster mask, so the shadow map stays empty and costs next to nothing.
		road.shadow_enabled = true
		road.shadow_caster_mask = 1 << 19

		var objects := _add_beam(object_beam_energy, object_beam_range, 30.0)
		objects.light_cull_mask = 1
		objects.spot_attenuation = 0.8
		objects.spot_angle_attenuation = 1.5


func _add_beam(energy: float, reach: float, angle: float) -> SpotLight3D:
	var beam := SpotLight3D.new()
	beam.position = Vector3(0, 0.62, -2.05)   # spot lights shine along -Z = forward
	beam.light_color = Color(1.0, 0.95, 0.86)
	beam.light_energy = energy
	beam.light_specular = 0.2
	beam.light_volumetric_fog_energy = 0.0   # Ultra: the beams must not light up the haze
	beam.spot_range = reach
	beam.spot_angle = angle
	add_child(beam)
	return beam


func _process(delta: float) -> void:
	if _car == null:
		return
	var braking := _car.brake_input > 0.05 or _car.handbrake_input > 0.05
	_brake = move_toward(_brake, 1.0 if braking else 0.0, delta / brake_fade)
	if _lens:
		_lens.set_shader_parameter(&"brake", _brake)
	_glow.light_energy = lerpf(tail_glow, brake_glow, _brake)
