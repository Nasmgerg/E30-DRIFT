extends Node3D
# Usage (headless): godot --headless --path godot res://tools/straight_test.tscn -- e30|demo <throttle> [property=value ...]
# Special keys: grip=<road friction> lgr=<road longitudinal ratio> ticks=<physics ticks> steer_at=<km/h, then full right steering>
var car: RigidBody3D
var t := 0.0
var throttle := 1.0
var start_x := 0.0
var steer_at := -1.0 # km/h; when reached, hold full right steering (drift test)
var steering := false
var max_slip := 0.0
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
		if kv[0] == "grip":
			var d: Dictionary = car.coefficient_of_friction.duplicate(); d["Road"] = float(kv[1]); car.coefficient_of_friction = d
		elif kv[0] == "lgr":
			var d2: Dictionary = car.longitudinal_grip_ratio.duplicate(); d2["Road"] = float(kv[1]); car.longitudinal_grip_ratio = d2
		elif kv[0] == "steer_at":
			steer_at = float(kv[1])
		elif kv[0] == "ticks":
			Engine.physics_ticks_per_second = int(kv[1])
		else:
			car.set(kv[0], float(kv[1]))
	add_child(car)
	print("car=", path, " throttle=", throttle)
func _physics_process(delta: float) -> void:
	t += delta
	if t < 1.0:
		car.throttle_input = 0.0
	else:
		car.throttle_input = throttle
	if steer_at > 0.0 and car.linear_velocity.length() * 3.6 >= steer_at:
		steering = true
	car.steering_input = 1.0 if steering else 0.0
	if steering:
		var lv := car.global_transform.basis.inverse() * car.linear_velocity
		if lv.length() > 3.0:
			max_slip = maxf(max_slip, rad_to_deg(absf(atan2(lv.x, -lv.z))))
	if int(round(t * Engine.physics_ticks_per_second)) % (2 * Engine.physics_ticks_per_second) == 0 or t > 15.99:
		var v := car.linear_velocity
		print("t=%.1f x=%.3f z=%.1f yaw_deg=%.2f speed_kmh=%.1f gear=%s steer=%.3f" % [t, car.position.x, car.position.z, rad_to_deg(car.rotation.y), v.length()*3.6, str(car.get("current_gear")), car.get("true_steering_amount") if car.get("true_steering_amount") != null else 0.0])
	# TRACE: fine-grained log between 7.5 s and 10.5 s
	if t > 7.5 and t < 10.5 and int(round(t * Engine.physics_ticks_per_second)) % roundi(Engine.physics_ticks_per_second / 10.0) == 0:
		var rl = car.rear_left_wheel; var rr = car.rear_right_wheel
		print("TR t=%.2f gear=%s rpm=%.0f wz=%.3f vx=%.2f RLs=(%.3f,%.3f) RRs=(%.3f,%.3f) RLf=(%.0f,%.0f) RRf=(%.0f,%.0f) clutch=%.2f" % [t, str(car.current_gear), car.motor_rpm, car.angular_velocity.y, (car.global_transform.basis.inverse() * car.linear_velocity).x, rl.slip_vector.x, rl.slip_vector.y, rr.slip_vector.x, rr.slip_vector.y, rl.force_vector.x, rl.force_vector.y, rr.force_vector.x, rr.force_vector.y, car.clutch_amount if car.get("clutch_amount") != null else -1.0])
	if t > 16.0:
		print("MAXSLIP=%.1f" % max_slip)
		get_tree().quit()
