class_name ChaseCamera
extends Camera3D
## Car camera (F4.6) with two modes, switched by the camera_switch action:
## - chase: behind and above the car, follows a blend of the car's heading and
##   its direction of travel (so a drift is seen from the side a little), lags
##   behind smoothly, field of view grows with speed;
## - hood: fixed on the bonnet, looking forward.
## It reads the car's interpolated transform in _process, so it stays smooth
## with physics interpolation at any frame rate.

enum Mode { CHASE, HOOD }

@export var target: RigidBody3D
@export var mode := Mode.CHASE

@export_group("Chase")
@export var distance := 6.5
@export var height := 2.2
@export var look_height := 1.0
## How much the camera turns towards the direction of travel (0 = car heading only).
@export_range(0.0, 1.0) var velocity_follow := 0.35
## Higher = tighter follow.
@export var position_smoothing := 6.0
@export var rotation_smoothing := 8.0
@export var fov_min := 70.0
@export var fov_max := 86.0
## Speed (km/h) where the field of view reaches fov_max.
@export var fov_speed := 180.0

@export_group("Hood")
## Camera position in the car's local space (the car faces -Z).
@export var hood_offset := Vector3(0.0, 1.12, -0.75)
@export var hood_fov := 78.0

var _pos := Vector3.ZERO
var _back_dir := Vector3.BACK
var _initialised := false


func _ready() -> void:
	near = 0.05
	set_as_top_level(true)
	# Moved every frame from the car's interpolated transform, so the engine must not
	# interpolate it a second time.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"camera_switch"):
		mode = Mode.HOOD if mode == Mode.CHASE else Mode.CHASE
		snap()


## Jump to the ideal position at once (after a reset or a mode change).
func snap() -> void:
	_initialised = false


func _process(delta: float) -> void:
	if target == null:
		return
	var xf := target.get_global_transform_interpolated()
	if mode == Mode.HOOD:
		global_transform = xf * Transform3D(Basis.IDENTITY, hood_offset)
		fov = hood_fov
		return

	# Behind the car: blend of its heading and its direction of travel, kept level.
	var heading := xf.basis.z           # the car faces -Z, so +Z points backwards
	heading.y = 0.0
	heading = heading.normalized()
	var vel := target.linear_velocity
	vel.y = 0.0
	var wanted_back := heading
	if vel.length() > 3.0:
		wanted_back = heading.lerp(-vel.normalized(), velocity_follow).normalized()

	if not _initialised:
		_back_dir = wanted_back
		_pos = xf.origin + _back_dir * distance + Vector3.UP * height
		_initialised = true
	_back_dir = _back_dir.slerp(wanted_back, 1.0 - exp(-rotation_smoothing * delta)).normalized()
	var wanted_pos := xf.origin + _back_dir * distance + Vector3.UP * height
	_pos = _pos.lerp(wanted_pos, 1.0 - exp(-position_smoothing * delta))
	var look_at_point := xf.origin + Vector3.UP * look_height
	global_transform = Transform3D(Basis.IDENTITY, _pos).looking_at(look_at_point, Vector3.UP)

	var kmh := target.linear_velocity.length() * 3.6
	var wanted_fov := lerpf(fov_min, fov_max, clampf(kmh / fov_speed, 0.0, 1.0))
	fov = lerpf(fov, wanted_fov, 1.0 - exp(-3.0 * delta))
