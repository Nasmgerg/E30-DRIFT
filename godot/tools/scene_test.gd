extends Node
# Headless test in the real drift test scene: presses the Throttle action like a player would.
# Usage: godot --headless --path godot res://tools/scene_test.tscn -- [throttle_seconds]
var t := 0.0
var car
func _ready() -> void:
	var scene = load("res://addons/gevp/scenes/demo_drift.tscn" if OS.get_cmdline_user_args().has("demo") else "res://scenes/car/e30_drift_test.tscn").instantiate()
	add_child(scene)
	car = scene.get_node("VehicleController/VehicleRigidBody")
func _physics_process(delta: float) -> void:
	t += delta
	if t > 1.0:
		Input.action_press("Throttle", 1.0)
	if int(round(t * 120)) % 60 == 0:
		var lv: Vector3 = car.global_transform.basis.inverse() * car.linear_velocity
		print("t=%.1f pos=(%.1f,%.1f,%.1f) yaw=%.1f v=%.0f gear=%d surf=%s/%s vx=%.2f" % [t, car.global_position.x, car.global_position.y, car.global_position.z, rad_to_deg(car.rotation.y), car.linear_velocity.length()*3.6, car.current_gear, car.rear_left_wheel.surface_type, car.front_left_wheel.surface_type, lv.x])
	if t > 14.0: get_tree().quit()
