class_name E30Controller
extends Node3D
## Reads the player's input and drives the E30 (F4.3, F4.4).
## Based on GEVP's VehicleController (MIT, DAShoe1). What it does differently:
## - steering: keys are on/off, so the wheel angle is limited to what the tyres can use
##   at the current speed (small at 150 km/h, full lock in a hairpin) and moves at a
##   fixed rate. In a drift the front wheels countersteer by themselves and the keys
##   only trim them. GEVP's own steering filters are switched off in e30.tscn;
## - throttle: eased off while the rear wheels spin during normal cornering, but not
##   in a drift, and not when the player holds the steering in a slow bend (power slide);
## - handbrake: does not press the clutch, so the engine keeps driving the rear wheels.
## DriftAssist (child of the car) decides when the car is drifting and holds the angle.

@export var vehicle_node: Vehicle
## Share of GEVP's full handbrake force (1.0 = original strength).
@export_range(0.0, 1.0) var handbrake_strength := 0.35

@export_group("Steering")
## Cornering (m/s²) the steering limit is worked out for; higher = more steering at speed.
@export var grip_accel := 13.0
## Wheel angle allowed on top of that, so the tyres can reach their best slip angle (deg).
@export var extra_angle_deg := 5.0
## Seconds from straight to the current limit, and back to straight.
@export var steer_in_time := 0.18
@export var steer_out_time := 0.10
## Share of the slip angle corrected by itself outside a drift.
@export var grip_countersteer := 0.5
## In a drift: share of the slip angle the front wheels countersteer, and how far
## the keys move them from there (deg).
@export var drift_countersteer := 0.85
@export var drift_trim_deg := 10.0

@export_group("Throttle")
## Rear wheelspin where the throttle starts to ease off, and where it is lowest.
@export var spin_start := 0.12
@export var spin_full := 0.45
@export_range(0.0, 1.0) var min_throttle := 0.25
## Holding the steering this long (s) below power_slide_kmh lets the rear wheels spin.
@export var power_slide_delay := 0.35
@export var power_slide_kmh := 65.0

const WHEELBASE := 2.591

## How far the player presses the throttle, before the wheelspin limit (for the sound).
var pedal := 0.0

var _steer := 0.0          # smoothed key steering, -1..1
var _hold_time := 0.0      # how long the steering has been held to one side
var _hold_side := 0.0
var _assist: Node


func _ready() -> void:
	if vehicle_node:
		_assist = vehicle_node.get_node_or_null("DriftAssist")


func _physics_process(delta: float) -> void:
	var v := vehicle_node
	if v == null:
		return
	var steer_key := Input.get_action_strength("Steer Left") - Input.get_action_strength("Steer Right")
	var throttle := pow(Input.get_action_strength("Throttle"), 2.0)
	var handbrake := Input.get_action_strength("Handbrake")
	if _assist:
		_assist.driver_steer = steer_key
		_assist.driver_handbrake = handbrake
	v.brake_input = Input.get_action_strength("Brakes")
	v.handbrake_input = handbrake * handbrake_strength
	v.clutch_input = Input.get_action_strength("Clutch")
	v.steering_input = _steering(steer_key, delta)
	v.throttle_input = throttle * _spin_limit(steer_key, delta)

	if Input.is_action_just_pressed("Toggle Transmission"):
		v.automatic_transmission = not v.automatic_transmission
	if Input.is_action_just_pressed("Shift Up"):
		v.manual_shift(1)
	if Input.is_action_just_pressed("Shift Down"):
		v.manual_shift(-1)

	# In reverse, throttle and brake swap roles (same as GEVP).
	if v.current_gear == -1:
		v.brake_input = Input.get_action_strength("Throttle")
		v.throttle_input = Input.get_action_strength("Brakes")
		throttle = v.throttle_input
	pedal = throttle


func _drifting() -> bool:
	return _assist != null and _assist.enabled and _assist.is_drifting


## Returns the wheel angle as a share of the full lock (+ = left).
func _steering(key: float, delta: float) -> float:
	var rate := 1.0 / (steer_in_time if absf(key) > absf(_steer) and key * _steer >= 0.0 else steer_out_time)
	_steer = move_toward(_steer, key, rate * delta)
	var lv := vehicle_node.global_transform.basis.inverse() * vehicle_node.linear_velocity
	var speed := Vector2(lv.x, lv.z).length()
	var slip := atan2(lv.x, -lv.z) if speed > 4.0 and lv.z < 0.0 else 0.0   # + = nose left of the path
	var lock := vehicle_node.max_steering_angle
	var angle: float
	if _drifting():
		angle = -slip * drift_countersteer + _steer * deg_to_rad(drift_trim_deg)
	else:
		var limit := atan(WHEELBASE * grip_accel / maxf(speed * speed, 1.0)) + deg_to_rad(extra_angle_deg)
		angle = _steer * minf(limit, lock) - slip * grip_countersteer
	return clampf(angle / lock, -1.0, 1.0)


func _spin_limit(key: float, delta: float) -> float:
	if absf(key) > 0.8 and signf(key) == _hold_side:
		_hold_time += delta
	else:
		_hold_time = 0.0
	_hold_side = signf(key)
	var v := vehicle_node
	var kmh := v.linear_velocity.length() * 3.6
	if _drifting() or v.handbrake_input > 0.01 or kmh < 15.0:
		return 1.0
	if _hold_time > power_slide_delay and kmh < power_slide_kmh:
		return 1.0
	var spin := maxf(-v.rear_left_wheel.slip_vector.y, -v.rear_right_wheel.slip_vector.y)
	return lerpf(1.0, min_throttle, clampf((spin - spin_start) / (spin_full - spin_start), 0.0, 1.0))
