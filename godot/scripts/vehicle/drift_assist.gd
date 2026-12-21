extends Node
## Arcade helpers on top of GEVP's tyre physics, tuned for keyboard drifting.
## Add as a child of the Vehicle. Every helper works through yaw torque or a
## small push force, so the tyre model itself stays untouched.
##
## Sign conventions: the car faces -Z. Positive yaw rate (around the car's up
## axis) turns the car left. slip_angle > 0 means the car moves towards its own
## right side, which is what a left-hand drift looks like.

@export var enabled := true

@export_group("Straight-line stability")
## Damps unwanted yaw when the player does not steer (1/s).
@export var straight_yaw_damping := 3.0
## Below this speed (m/s) the damping is off.
@export var straight_min_speed := 12.0
## Above this slip angle the car counts as drifting and the damping is off.
@export var straight_max_slip_deg := 8.0

@export_group("Handbrake kick")
## Yaw rate (rad/s) the handbrake aims for at full steering.
@export var kick_yaw_rate := 1.6
## How hard the kick pushes towards that yaw rate.
@export var kick_strength := 5.0

@export_group("Drift hold")
## Past this slip angle the spin guard starts to hold the car back.
@export var max_drift_angle_deg := 50.0
## Strength of the spin guard.
@export var spin_guard_strength := 4.0
## Extra forward push (m/s²) while drifting on throttle, so a drift does not
## scrub off all the speed.
@export var drift_push_accel := 2.0
## Slip angle where the push starts.
@export var drift_min_slip_deg := 12.0

## Read-only, for the debug view and tests.
var slip_angle := 0.0
var is_drifting := false

func _physics_process(_delta: float) -> void:
	var car := get_parent() as Vehicle
	if not enabled or car == null or car.vehicle_inertia == Vector3.ZERO:
		return
	var basis := car.global_transform.basis
	var lv := basis.inverse() * car.linear_velocity
	var speed := Vector2(lv.x, lv.z).length()
	if speed < 3.0:
		slip_angle = 0.0
		is_drifting = false
		return
	slip_angle = atan2(lv.x, -lv.z)
	var up := basis.y
	var yaw_rate := car.angular_velocity.dot(up)
	var inertia := car.vehicle_inertia.y
	var steer := car.steering_input
	var abs_slip := absf(slip_angle)
	var torque := 0.0

	# 1. Straight-line stability: no steering, no handbrake, not sliding.
	if absf(steer) < 0.05 and car.handbrake_input < 0.01 and speed > straight_min_speed \
			and abs_slip < deg_to_rad(straight_max_slip_deg):
		torque -= yaw_rate * straight_yaw_damping * inertia

	# 2. Handbrake kick: rotate the car towards the steering direction.
	if car.handbrake_input > 0.01 and absf(steer) > 0.1 and speed > 5.0:
		var target := steer * kick_yaw_rate
		if signf(target) * (target - yaw_rate) > 0.0:
			torque += (target - yaw_rate) * kick_strength * inertia

	# 3. Spin guard: past the max angle, resist yaw that makes the slide bigger.
	var max_angle := deg_to_rad(max_drift_angle_deg)
	if abs_slip > max_angle and signf(yaw_rate) == signf(slip_angle):
		var excess := clampf((abs_slip - max_angle) / deg_to_rad(20.0), 0.0, 1.0)
		torque -= yaw_rate * spin_guard_strength * (0.5 + excess) * inertia

	if torque != 0.0:
		car.apply_torque(up * torque)

	# 4. Drift push: keep some speed while sliding on throttle.
	is_drifting = abs_slip > deg_to_rad(drift_min_slip_deg) and abs_slip < deg_to_rad(100.0)
	if is_drifting and car.throttle_input > 0.3 and car.current_gear > 0:
		var dir := car.linear_velocity
		dir.y = 0.0
		car.apply_central_force(dir.normalized() * car.vehicle_mass * drift_push_accel * car.throttle_input)
