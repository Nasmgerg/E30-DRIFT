extends Node
# Keyboard feel test (F4.4): a driver that can only press or release keys (full
# steering, full throttle) and reacts with a delay, like a person on a keyboard.
# Usage: godot --headless --fixed-fps 120 --path godot res://tools/keyboard_test.tscn -- entry|lap|driftlap [laps] [prop=value ...]
#   entry:    flat pad; drift entries at 50/80/110 km/h with several handbrake lengths and with
#             throttle + steering only, then the driver tries to hold the slide for 5 s
#   lap:      grip lap on the race track, steering keys only
#   driftlap: like lap, but taps the handbrake into every tight corner and keeps the throttle down
# prop=value sets a DriftAssist property, car.prop=value a Vehicle property, grip=value the road grip.

const REACTION := 0.2   # seconds

var mode := "entry"
var car: Vehicle
var assist: Node
var ctrl: Node
var rm: RaceManager
var path: Array = []
var trace := false
var _history: Array = []     # delayed observations


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0: mode = args[0]
	trace = args.has("trace")
	var laps := int(args[1]) if args.size() > 1 and args[1].is_valid_int() else 1
	var scene = load("res://scenes/test/drift_pad.tscn" if mode == "entry" else "res://scenes/race/race.tscn").instantiate()
	car = scene.get_node("Controller/E30")
	assist = car.get_node("DriftAssist")
	ctrl = scene.get_node("Controller")
	for a in args:
		if not "=" in a: continue
		var kv := a.split("=")
		if kv[0] == "grip":
			var d: Dictionary = car.coefficient_of_friction.duplicate(); d["Road"] = float(kv[1]); car.coefficient_of_friction = d
		elif kv[0].begins_with("car."): car.set(kv[0].substr(4), float(kv[1]))
		elif kv[0].begins_with("ctrl."): ctrl.set(kv[0].substr(5), float(kv[1]))
		else: assist.set(kv[0], float(kv[1]))
	add_child(scene)
	if mode == "entry":
		await _entry_tests()
	else:
		rm = scene.get_node("RaceManager")
		await _lap_test(laps)
	get_tree().quit()


func _keys(steer: int, throttle: bool, handbrake := false, brake := false) -> void:
	for k in [["Steer Left", steer > 0], ["Steer Right", steer < 0], ["Throttle", throttle], ["Handbrake", handbrake], ["Brakes", brake]]:
		if k[1]: Input.action_press(k[0], 1.0)
		else: Input.action_release(k[0])


func _slip() -> float:   # deg, + = left-hand drift
	var lv := car.global_transform.basis.inverse() * car.linear_velocity
	return rad_to_deg(atan2(lv.x, -lv.z)) if Vector2(lv.x, lv.z).length() > 3.0 else 0.0


func _kmh() -> float:
	return car.linear_velocity.length() * 3.6


func _delayed(value: float) -> float:
	_history.append(value)
	if _history.size() > int(REACTION * 120): return _history.pop_front()
	return _history[0]


func _reset_pad() -> void:
	car.freeze = true
	_keys(0, false)
	car.global_transform = Transform3D(Basis.IDENTITY, Vector3(0, 0.35, 0))
	car.linear_velocity = Vector3.ZERO
	car.angular_velocity = Vector3.ZERO
	await get_tree().physics_frame
	for w in car.wheel_array:
		w.previous_global_position = w.global_position
		w.spin = 0.0
	for i in 30: await get_tree().physics_frame
	car.freeze = false
	for i in 60: await get_tree().physics_frame
	_history.clear()


func _entry_tests() -> void:
	await get_tree().physics_frame
	var held := 0.0; var spins := 0; var runs := 0
	for v0: float in [50.0, 80.0, 110.0]:
		for hb: float in [0.0, 0.15, 0.3, 0.6, 1.0]:
			await _reset_pad()
			var guard := 0
			while _kmh() < v0 and guard < 2400:
				_keys(0, true); guard += 1
				await get_tree().physics_frame
			var peak := 0.0; var in_drift := 0.0; var spun := false; var t_start := -1.0; var v_end := 0.0
			var steer := 0
			var steer_time: float = 0.8 if hb == 0.0 else hb
			for f in int(5.0 * 120):
				var t := f / 120.0
				var s := _slip()
				var seen := _delayed(s)
				if t < steer_time: steer = 1
				elif seen < 22.0: steer = 1
				elif seen > 38.0: steer = -1
				else: steer = 0
				_keys(steer, true, t < hb)
				peak = maxf(peak, absf(s))
				if absf(s) > 12.0 and t_start < 0.0: t_start = t
				if absf(s) > 12.0 and absf(s) < 60.0 and _kmh() > 20.0: in_drift += 1.0 / 120.0
				if absf(s) > 90.0: spun = true
				await get_tree().physics_frame
			v_end = _kmh()
			runs += 1; held += in_drift; spins += int(spun)
			print("v0=%3.0f hb=%.2f  start=%5.2fs peak=%4.0f held=%.1fs v_end=%3.0f %s" % [v0, hb, t_start, peak, in_drift, v_end, "SPUN" if spun else ""])
	print("RESULT entry runs=%d spins=%d mean_held=%.2fs of 5" % [runs, spins, held / runs])


func _lap_test(laps: int) -> void:
	path = JSON.parse_string(FileAccess.get_file_as_string("res://tools/track_centerline_godot.json"))
	var n := path.size()
	var near := 0; var t := 0.0; var wall := 0; var hits := 0; var touching := false; var max_off := 0.0
	var flips := 0; var last := 0; var drift_t := 0.0; var resets := [0]; var hb_left := 0.0; var hb_cool := 0.0; var spun := 0; var was := false
	var lap_times := []
	var key_time := 0.0
	var last_dir := Vector3.ZERO
	var turn_rate := 0.0
	var near_box := [-1]   # -1 = look at the whole track (after a reset)
	rm.car_reset.connect(func(): resets[0] += 1; near_box[0] = -1)
	rm.lap_completed.connect(func(lt, _b, _i): lap_times.append(lt))
	resets[0] = 0
	while rm.lap_count < laps and t < 220.0 * laps:
		t += 1.0 / 120.0
		var p := car.global_position
		var bd := 1e9; var best := near
		if near_box[0] < 0:
			near_box[0] = 0
			for j in n:
				var d0 := Vector2(path[j][0] - p.x, path[j][2] - p.z).length()
				if d0 < bd: bd = d0; near = j
			best = near
		for k in range(-8, 30):
			var j := (near + k + n) % n
			var dd := Vector2(path[j][0] - p.x, path[j][2] - p.z).length()
			if dd < bd: bd = dd; best = j
		near = best
		max_off = maxf(max_off, bd)
		var kmh := _kmh()
		# where the car will go: velocity direction, not the nose (works in a slide too)
		var look := (best + 3 + int(kmh / 3.6 * 0.55 / 2.0)) % n   # looks ahead for the reaction time too
		var to := Vector3(path[look][0] - p.x, 0, path[look][2] - p.z).normalized()
		var vel := car.linear_velocity; vel.y = 0
		var dir := vel.normalized() if vel.length() > 3.0 else -car.global_transform.basis.z
		var err := rad_to_deg(dir.signed_angle_to(to, Vector3.UP))   # + = path is to the left
		var s := _slip()
		# tightest radius ahead
		var tight := 1e9
		for k in range(1, 22, 2):
			var a := Vector2(path[(best + k) % n][0], path[(best + k) % n][2])
			var b := Vector2(path[(best + k + 3) % n][0], path[(best + k + 3) % n][2])
			var c := Vector2(path[(best + k + 6) % n][0], path[(best + k + 6) % n][2])
			var turn := absf((b - a).angle_to(c - b))
			tight = minf(tight, b.distance_to(a) / maxf(turn, 0.001))
		var v_t := sqrt((7.0 if mode == "lap" else 8.5) * tight) * 3.6
		# a person sees the car turning and lets go of the key in time
		if last_dir != Vector3.ZERO: turn_rate = lerpf(turn_rate, rad_to_deg(last_dir.signed_angle_to(dir, Vector3.UP)) * 120.0, 0.08)
		last_dir = dir
		var seen := _delayed(err - turn_rate * 0.25)
		# holds a key until the error is nearly gone, and does not tap faster than a person
		key_time += 1.0 / 120.0
		var steer := last
		if key_time > 0.12:
			if seen > 5.0: steer = 1
			elif seen < -5.0: steer = -1
			elif absf(seen) < 2.0 or signf(seen) != signf(last): steer = 0
		var throttle := kmh < v_t
		var brake := kmh > v_t + 12.0
		if mode == "driftlap":
			hb_cool -= 1.0 / 120.0
			if hb_cool <= 0.0 and tight < 40.0 and absf(seen) > 7.0 and absf(s) < 12.0 and kmh > 35.0:
				hb_left = 0.3; hb_cool = 2.5
			hb_left -= 1.0 / 120.0
			throttle = kmh < v_t + 10.0
			brake = kmh > v_t + 20.0 and hb_left <= 0.0
		_keys(steer, throttle, hb_left > 0.0, brake)
		if steer != last: flips += 1; last = steer; key_time = 0.0
		if absf(s) > 12.0 and kmh > 25.0: drift_t += 1.0 / 120.0
		if absf(s) > 90.0 and kmh > 10.0:
			if not was:
				spun += 1
				if trace: print("v0 SPIN t=%.2f i=%d slip=%.0f v=%s" % [t, best, s, str(car.linear_velocity)])
			was = true
		else: was = false
		var w := false
		for b2 in car.get_colliding_bodies():
			if b2 is CollisionObject3D and b2.collision_layer & 2: w = true
		if w:
			wall += 1
			if not touching: hits += 1
		touching = w
		if trace and int(t * 120) % 24 == 0: print("v0 T%.1f i=%d off=%.1f v=%.0f vt=%.0f slip=%.0f err=%.0f key=%d %s%s" % [t, best, bd, kmh, v_t, s, err, steer, "W" if w else "", "D" if assist.get("is_drifting") else ""])
		await get_tree().physics_frame
	print("RESULT %s laps=%d times=%s wall_hits=%d wall_time=%.1fs resets=%d spins=%d drift_time=%.1fs key_changes=%d max_off=%.1f drift_score=%d" % [
		mode, rm.lap_count, str(lap_times.map(func(x): return snappedf(x, 0.1))), hits, wall / 120.0, resets[0], spun, drift_t, flips, max_off, rm.last_lap_drift])
