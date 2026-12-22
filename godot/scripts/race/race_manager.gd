class_name RaceManager
extends Node
## Race rules for one track (F5.1-F5.3, F4.5):
## - checkpoints must be passed in order (CP_00 = start/finish line),
## - lap timer, last and best lap; the best lap and best drift lap are saved
##   to user://records.cfg (no database),
## - drift score: points while the car slides fast enough, a combo multiplier
##   that grows during a long slide, banked after a moment of grip, lost on a
##   wall hit,
## - car reset to the last checkpoint (reset_car action, or automatically when
##   the car is upside down or stuck).
## Lap time runs on physics time, so it does not depend on the frame rate.

signal checkpoint_passed(index: int, count: int)
signal lap_completed(lap_time: float, best: float, is_best: bool)
signal drift_banked(points: int)
signal drift_lost
signal car_reset

const RECORDS_PATH := "user://records.cfg"
const MIN_LAP_TIME := 20.0   # nobody drives the loop faster (s)

@export var car: Vehicle
@export var track_id := "touge_v2"

@export_group("Drift scoring")
## Smallest slip angle (deg) that counts as a drift.
@export var min_slip_deg := 12.0
## Slides beyond this angle (deg) are spins and score nothing.
@export var max_slip_deg := 100.0
## Slowest speed (km/h) that counts.
@export var min_speed_kmh := 25.0
## Points per second at 30 deg slip and 60 km/h with a x1 combo.
@export var points_per_second := 100.0
## Seconds of continuous drift for each +1 to the combo.
@export var combo_step_time := 2.0
@export var max_combo := 5
## Seconds of grip after a drift before its points are banked.
@export var bank_delay := 1.0

@export_group("Reset")
## Seconds upside down before an automatic reset.
@export var auto_reset_time := 2.5
## Seconds pinned (throttle on, not moving, e.g. against a wall) before an automatic reset.
@export var stuck_reset_time := 4.0
## How far below the last checkpoint the car may fall before a reset (m).
@export var fall_limit := 25.0

var checkpoints: Array[Node3D] = []
var next_index := 0
var racing := false
var lap_time := 0.0
var last_lap := 0.0
var best_lap := INF
var lap_count := 0

var drift_points := 0.0       # running combo, not banked yet
var combo := 1
var lap_drift := 0            # banked this lap
var last_lap_drift := 0
var best_lap_drift := 0
var slip_deg := 0.0

var _drift_time := 0.0
var _grip_time := 0.0
var _last_checkpoint: Node3D
var _spawn: Node3D
var _bad_time := 0.0
var _stuck_time := 0.0
var _settle_time := 0.0
var _records := ConfigFile.new()


func _ready() -> void:
	for cp in get_tree().get_nodes_in_group(&"checkpoints"):
		checkpoints.append(cp)
	checkpoints.sort_custom(func(a, b): return a.get_meta(&"checkpoint_index") < b.get_meta(&"checkpoint_index"))
	for cp in checkpoints:
		cp.get_node("Gate").body_entered.connect(_on_gate.bind(cp))
	var spawns := get_tree().get_nodes_in_group(&"spawn")
	if spawns.size() > 0:
		_spawn = spawns[0]
	if car:
		car.contact_monitor = true
		car.max_contacts_reported = 8
	_records.load(RECORDS_PATH)
	best_lap = _records.get_value(track_id, "best_lap", INF)
	if best_lap < MIN_LAP_TIME:
		best_lap = INF   # not a real lap
	best_lap_drift = _records.get_value(track_id, "best_lap_drift", 0)
	restart()


## Back to the start: car on SPAWN, timer waits for the start line.
func restart() -> void:
	racing = false
	lap_time = 0.0
	lap_count = 0
	next_index = 0
	lap_drift = 0
	_end_combo(false)
	_last_checkpoint = _spawn
	reset_car()


## Puts the car on the last checkpoint passed (or on SPAWN), standing still.
func reset_car() -> void:
	if car == null or _last_checkpoint == null:
		return
	var xf := _last_checkpoint.global_transform
	if _last_checkpoint.is_in_group(&"checkpoints"):
		xf.origin += Vector3.DOWN * 2.33   # gates sit 2.5 m above the road
	else:
		xf.origin += Vector3.DOWN * 0.43   # SPAWN sits 0.6 m above it
	# either way the car is set down 12 cm above its rest height, so it does not drop
	car.global_transform = Transform3D(xf.basis.orthonormalized(), xf.origin)
	car.linear_velocity = Vector3.ZERO
	car.angular_velocity = Vector3.ZERO
	car.reset_physics_interpolation()
	# first gear and idle, whatever gear the car was in before
	car.is_shifting = false
	car.current_gear = 1
	car.requested_gear = 1
	car.motor_rpm = car.idle_rpm
	# GEVP wheels work out their speed and spring speed from the previous frame;
	# after a teleport that would be a huge jump and throws the car into the air.
	# Forget the old position and hold the car still for a moment while the
	# springs settle on the new spot.
	for wheel in car.wheel_array:
		wheel.previous_global_position = wheel.global_position
		wheel.local_velocity = Vector3.ZERO
		wheel.previous_velocity = Vector3.ZERO
		wheel.spin = 0.0
	car.freeze = true
	_settle_time = 0.3
	_bad_time = 0.0
	_stuck_time = 0.0
	_end_combo(false)
	car_reset.emit()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"reset_car"):
		reset_car()


func _physics_process(delta: float) -> void:
	if car == null:
		return
	if racing:
		lap_time += delta   # also while the car settles after a reset
	if _settle_time > 0.0:
		_settle_time -= delta
		if _settle_time <= 0.0:
			car.freeze = false
		return
	_update_drift(delta)
	_check_auto_reset(delta)


func _update_drift(delta: float) -> void:
	var lv := car.global_transform.basis.inverse() * car.linear_velocity
	var kmh := car.linear_velocity.length() * 3.6
	slip_deg = rad_to_deg(absf(atan2(lv.x, -lv.z))) if kmh > 5.0 else 0.0
	var drifting := slip_deg >= min_slip_deg and slip_deg <= max_slip_deg and kmh >= min_speed_kmh
	if _hit_wall():
		if drift_points > 0.0:
			_end_combo(false)
		return
	if drifting:
		_drift_time += delta
		_grip_time = 0.0
		combo = mini(1 + int(_drift_time / combo_step_time), max_combo)
		drift_points += points_per_second * delta * (slip_deg / 30.0) * (kmh / 60.0) * combo
	elif drift_points > 0.0:
		_grip_time += delta
		if _grip_time >= bank_delay:
			_end_combo(true)


func _end_combo(bank: bool) -> void:
	if bank and drift_points > 0.0:
		var pts := int(drift_points)
		lap_drift += pts
		drift_banked.emit(pts)
	elif drift_points > 0.0:
		drift_lost.emit()
	drift_points = 0.0
	combo = 1
	_drift_time = 0.0
	_grip_time = 0.0


func _hit_wall() -> bool:
	for body in car.get_colliding_bodies():
		if body is CollisionObject3D and (body as CollisionObject3D).collision_layer & 2:
			return true
	return false


func _check_auto_reset(delta: float) -> void:
	var upside_down := car.global_transform.basis.y.dot(Vector3.UP) < 0.3
	_bad_time = _bad_time + delta if upside_down else 0.0
	# holding a brake with the throttle is a burnout, not a stuck car
	var pinned := car.linear_velocity.length() < 1.0 and car.throttle_input > 0.5 and car.current_gear > 0 \
			and car.brake_input < 0.1 and car.handbrake_input < 0.1
	_stuck_time = _stuck_time + delta if pinned else 0.0
	var fell := _last_checkpoint != null and car.global_position.y < _last_checkpoint.global_position.y - fall_limit
	if _bad_time > auto_reset_time or _stuck_time > stuck_reset_time or fell:
		reset_car()


func _on_gate(body: Node3D, cp: Node3D) -> void:
	if body != car or checkpoints.is_empty():
		return
	var idx: int = cp.get_meta(&"checkpoint_index")
	if idx != next_index:
		return   # wrong order (or driving backwards): ignored
	_last_checkpoint = cp
	next_index = (idx + 1) % checkpoints.size()
	if idx == 0:
		if racing:
			_finish_lap()
		racing = true
		lap_time = 0.0
		lap_drift = 0
	checkpoint_passed.emit(idx, checkpoints.size())


func _finish_lap() -> void:
	_end_combo(true)
	last_lap = lap_time
	last_lap_drift = lap_drift
	lap_count += 1
	var is_best := last_lap < best_lap and last_lap >= MIN_LAP_TIME
	if is_best:
		best_lap = last_lap
		_records.set_value(track_id, "best_lap", best_lap)
	if last_lap_drift > best_lap_drift:
		best_lap_drift = last_lap_drift
		_records.set_value(track_id, "best_lap_drift", best_lap_drift)
	_records.save(RECORDS_PATH)
	lap_completed.emit(last_lap, best_lap, is_best)


static func format_time(t: float) -> String:
	if t == INF or t <= 0.0:
		return "--:--.---"
	var m := int(t / 60.0)
	return "%d:%06.3f" % [m, t - m * 60.0]
