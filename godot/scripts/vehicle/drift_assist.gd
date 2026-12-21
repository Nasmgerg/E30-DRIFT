extends Node
## Arcade drift control on top of GEVP's tyre physics, tuned for keyboards (F4.4).
## Add as a child of the Vehicle; e30_controller.gd hands it the raw input.
##
## A drift starts with the handbrake and steering, or when the rear steps out by
## itself. From then on the assist holds the slip angle and the keys choose it:
##   steer into the bend = big angle, no steering = medium angle,
##   countersteer = the car straightens and the drift ends.
## It works through yaw torque and small push forces; the tyre model is untouched.
##
## Signs: the car faces -Z. Positive yaw turns left. slip_angle > 0 means the nose
## points left of the direction of travel, i.e. a left-hand drift.

@export var enabled := true

@export_group("Drift angle")
## Angle with no steering, and how much steering in or out changes it (deg).
@export var neutral_angle_deg := 30.0
@export var steer_angle_deg := 14.0
## Angle a handbrake entry aims for (deg).
@export var handbrake_angle_deg := 36.0
## How fast the angle moves to its target (1/s) and how hard the yaw follows (1/s).
@export var angle_rate := 2.6
@export var yaw_gain := 7.0
## Limits for the turning rate change and the turn-in rate.
@export var max_yaw_accel := 9.0
@export var max_turn_in_rate := 1.5

@export_group("Start and end")
@export var start_slip_deg := 13.0
@export var end_slip_deg := 7.0
@export var min_speed_kmh := 22.0
## Seconds a handbrake pull keeps the drift alive while the car rotates.
@export var entry_time := 0.7

@export_group("Path")
## Sideways push (m/s²) towards the steering in a drift: tightens or opens the line.
@export var turn_accel := 4.5
## Forward push (m/s²) on throttle, so a drift does not lose all its speed.
@export var drift_push_accel := 1.4

@export_group("Straight-line stability")
## Damps unwanted yaw when the player does not steer (1/s).
@export var straight_yaw_damping := 3.0
@export var straight_min_speed := 12.0

## Set by the controller every physics frame.
var driver_steer := 0.0
var driver_handbrake := 0.0
## Read-only, for the controller, the HUD and tests.
var slip_angle := 0.0
var is_drifting := false
var drift_side := 0.0

var _entry_left := 0.0
var _last_dir := Vector3.ZERO
var _path_rate := 0.0


func _physics_process(delta: float) -> void:
	var car := get_parent() as Vehicle
	if not enabled or car == null or car.freeze or car.vehicle_inertia == Vector3.ZERO:
		_stop()
		return
	var basis := car.global_transform.basis
	var lv := basis.inverse() * car.linear_velocity
	var speed := Vector2(lv.x, lv.z).length()
	var flat := Vector3(car.linear_velocity.x, 0.0, car.linear_velocity.z)
	if speed < 3.0 or lv.z > 0.0 or car.get_wheel_contact_count() < 2:
		_stop()
		slip_angle = 0.0 if speed < 3.0 else atan2(lv.x, -lv.z)
		return
	slip_angle = atan2(lv.x, -lv.z)
	var dir := flat.normalized()
	# how fast the direction of travel itself turns (rad/s, smoothed)
	if _last_dir != Vector3.ZERO:
		_path_rate = lerpf(_path_rate, _last_dir.signed_angle_to(dir, Vector3.UP) / delta, 1.0 - exp(-12.0 * delta))
	_last_dir = dir
	var up := basis.y
	var yaw_rate := car.angular_velocity.dot(up)
	var inertia := car.vehicle_inertia.y

	_update_state(speed * 3.6, delta)

	if is_drifting:
		var target_deg := neutral_angle_deg + steer_angle_deg * driver_steer * drift_side
		if _entry_left > 0.0:
			target_deg = maxf(target_deg, handbrake_angle_deg)
		elif driver_steer * drift_side < -0.3:
			target_deg = 0.0   # countersteering ends the drift
		var error := deg_to_rad(target_deg) * drift_side - slip_angle
		var turn := clampf(error * angle_rate, -max_turn_in_rate, max_turn_in_rate)
		var accel := clampf((_path_rate + turn - yaw_rate) * yaw_gain, -max_yaw_accel, max_yaw_accel)
		car.apply_torque(up * accel * inertia)
		var left := Vector3.UP.cross(dir)
		var push := left * driver_steer * turn_accel
		if car.throttle_input > 0.3 and car.current_gear > 0:
			push += dir * drift_push_accel * car.throttle_input
		car.apply_central_force(push * car.vehicle_mass)
	elif absf(driver_steer) < 0.05 and speed > straight_min_speed:
		car.apply_torque(up * (_path_rate - yaw_rate) * straight_yaw_damping * inertia)


func _update_state(kmh: float, delta: float) -> void:
	_entry_left = maxf(0.0, _entry_left - delta)
	var slip := rad_to_deg(slip_angle)
	if kmh < min_speed_kmh:
		_stop()
		return
	if driver_handbrake > 0.3 and absf(driver_steer) > 0.3 and (not is_drifting or signf(driver_steer) != drift_side):
		# handbrake entry; also switches the drift to the other side (transition)
		is_drifting = true
		drift_side = signf(driver_steer)
		_entry_left = entry_time
	elif not is_drifting and absf(slip) > start_slip_deg:
		is_drifting = true
		drift_side = signf(slip)
	elif is_drifting and _entry_left <= 0.0 and slip * drift_side < end_slip_deg:
		is_drifting = false


func _stop() -> void:
	is_drifting = false
	_entry_left = 0.0
	_last_dir = Vector3.ZERO
	_path_rate = 0.0
