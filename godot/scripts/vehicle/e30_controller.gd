extends Node3D
## Reads the player's input and sends it to the E30.
## Based on GEVP's VehicleController (MIT, DAShoe1), with one change:
## the handbrake no longer presses the clutch, so the engine keeps driving
## the rear wheels and the handbrake can kick the car into a drift
## instead of acting like a second brake.

@export var vehicle_node: Vehicle
## Share of GEVP's full handbrake force (1.0 = original strength).
@export_range(0.0, 1.0) var handbrake_strength := 0.5

func _physics_process(_delta: float) -> void:
	var v := vehicle_node
	if v == null:
		return
	v.brake_input = Input.get_action_strength("Brakes")
	v.steering_input = Input.get_action_strength("Steer Left") - Input.get_action_strength("Steer Right")
	v.throttle_input = pow(Input.get_action_strength("Throttle"), 2.0)
	v.handbrake_input = Input.get_action_strength("Handbrake") * handbrake_strength
	v.clutch_input = Input.get_action_strength("Clutch")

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
