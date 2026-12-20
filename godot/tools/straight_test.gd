extends Node3D
# Usage (headless): godot --headless --path godot res://tools/straight_test.tscn -- e30|demo <throttle> [property=value ...]
# Headless straight-line test: full throttle, no steering, flat road; logs sideways drift and yaw.
var car: RigidBody3D
var t := 0.0
var throttle := 1.0
var start_x := 0.0
func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var path := "res://scenes/car/e30.tscn" if (args.size() == 0 or args[0] == "e30") else "res://addons/gevp/scenes/drift_car.tscn"
	if args.size() > 1: throttle = float(args[1])
	var ground := StaticBody3D.new()
	ground.add_to_group("Road")
	var cs := CollisionShape3D.new(); var box := BoxShape3D.new(); box.size = Vector3(4000, 1, 4000)
	cs.shape = box; ground.add_child(cs); ground.position = Vector3(0, -0.5, 0); add_child(ground)
	car = load(path).instantiate(); car.position = Vector3(0, 0.6, 0)
	for a in args.slice(2):
		var kv := a.split("=")
		car.set(kv[0], float(kv[1]))
	add_child(car)
	print("car=", path, " throttle=", throttle)
func _physics_process(delta: float) -> void:
	t += delta
	if t < 1.0:
		car.throttle_input = 0.0
	else:
		car.throttle_input = throttle
	car.steering_input = 0.0
	if int(t * 120) % 240 == 0 or t > 15.99:
		var v := car.linear_velocity
		print("t=%.1f x=%.3f z=%.1f yaw_deg=%.2f speed_kmh=%.1f gear=%s steer=%.3f" % [t, car.position.x, car.position.z, rad_to_deg(car.rotation.y), v.length()*3.6, str(car.get("current_gear")), car.get("true_steering_amount") if car.get("true_steering_amount") != null else 0.0])
	if t > 16.0: get_tree().quit()
