extends Node
# Headless lap test on the rough track (F3.8): a simple bot follows the centreline
# using the real input actions, and the test reports checkpoints, lap time, the
# lowest height above the road and the largest distance from the centreline.
# Usage: godot --headless --fixed-fps 120 --path godot res://tools/lap_test.tscn -- [laps] [max_kmh] [nosteer_from_index] [scene] [clean]
#   nosteer_from_index: wall test, the bot stops steering from this centreline point (2 m apart) for 120 m (-1 = off)
#   scene: default res://scenes/track/track_test.tscn; with res://scenes/race/race.tscn it also tests the
#   RaceManager (reset at 25 s, a forced handbrake slide at the start of lap 2, lap and drift results)
var t := 0.0
var car: RigidBody3D
var path: Array = []
var laps_wanted := 1
var max_kmh := 110.0
var cps_hit: Array = []
var laps := 0
var lap_t0 := 0.0
var max_off := 0.0
var min_h := 99.0
var wall_contacts := 0
var near_idx := 0
var reset_test_done := false
var clean := false   # "clean" argument: no reset and no forced slide in the race scene
var max_drift_pts := 0.0
var drift_frames := 0
var banked: Array = []
var max_squeal := 0.0
var nosteer_at := -1   # wall test: from this centreline index on, steer straight
var wall_hit_y := 0.0
var v_wall_test := false
func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0: laps_wanted = int(args[0])
	if args.size() > 1: max_kmh = float(args[1])
	if args.size() > 2: nosteer_at = int(args[2])
	clean = args.has("clean")
	path = JSON.parse_string(FileAccess.get_file_as_string("res://tools/track_centerline_godot.json"))
	var scene_path := "res://scenes/track/track_test.tscn"
	if args.size() > 3: scene_path = args[3]
	var scene = load(scene_path).instantiate()
	add_child(scene)
	car = scene.get_node("Controller/E30")
	if scene.has_node("RaceManager"):
		scene.get_node("RaceManager").drift_banked.connect(func(p): banked.append(p))
		scene.get_node("RaceManager").drift_lost.connect(func(): banked.append(-1))
	for cp in get_tree().get_nodes_in_group(&"checkpoints"):
		cp.get_node("Gate").body_entered.connect(func(b): if b == car: _cp(cp))
func _cp(cp) -> void:
	var i: int = cp.get_meta(&"checkpoint_index")
	cps_hit.append(i)
	if i == 0 and t > 5.0:
		laps += 1
		print("LAP %d %.1fs" % [laps, t - lap_t0]); lap_t0 = t
func press(a: String, s: float) -> void:
	if s > 0.001: Input.action_press(a, clampf(s, 0.0, 1.0))
	else: Input.action_release(a)
func _physics_process(delta: float) -> void:
	t += delta
	var p := car.global_position
	# nearest centreline point (search forward from the last one)
	var best := near_idx; var bd := 1e9
	for k in range(-5, 40):
		var j := (near_idx + k + path.size()) % path.size()
		var q := Vector3(path[j][0], path[j][1], path[j][2])
		var dd := Vector2(q.x - p.x, q.z - p.z).length()
		if dd < bd: bd = dd; best = j
	near_idx = best
	if t > 2.0: max_off = maxf(max_off, bd)
	var c := Vector3(path[best][0], path[best][1], path[best][2])
	min_h = minf(min_h, p.y - c.y)
	var kmh := car.linear_velocity.length() * 3.6
	# steering: look ahead 6-14 m depending on speed (points are 2 m apart)
	var la := (best + 3 + int(kmh / 15.0)) % path.size()
	var tgt := Vector3(path[la][0], path[la][1], path[la][2])
	var to := car.global_transform.basis.inverse() * (tgt - p)
	var ang := atan2(-to.x, -to.z)   # + = target to the left
	var steer := clampf(ang * 2.5, -1.0, 1.0)
	if nosteer_at >= 0 and best >= nosteer_at and best < nosteer_at + 60:
		steer = 0.0
		v_wall_test = true
	# speed: slow down for the tightest bend in the next ~40 m
	var tight := 1e9
	for k in range(2, 20, 2):
		var a0 := Vector3(path[(best + k) % path.size()][0], 0, path[(best + k) % path.size()][2])
		var a1 := Vector3(path[(best + k + 3) % path.size()][0], 0, path[(best + k + 3) % path.size()][2])
		var a2 := Vector3(path[(best + k + 6) % path.size()][0], 0, path[(best + k + 6) % path.size()][2])
		var d1 := (a1 - a0).normalized(); var d2 := (a2 - a1).normalized()
		var turn := acos(clampf(d1.dot(d2), -1.0, 1.0))
		var r := 6.0 / maxf(turn, 0.001)
		tight = minf(tight, r)
	var v_target := minf(max_kmh, sqrt(6.0 * tight) * 3.6)
	if v_wall_test: v_target = max_kmh
	var thr := 0.0; var brk := 0.0
	if t > 1.0:
		if kmh < v_target: thr = clampf((v_target - kmh) / 15.0, 0.2, 1.0)
		elif kmh > v_target + 5.0: brk = clampf((kmh - v_target) / 20.0, 0.0, 1.0)
	if has_node("Race/RaceManager"):
		var rm = get_node("Race/RaceManager")
		max_drift_pts = maxf(max_drift_pts, rm.drift_points)
		if not clean and drift_frames == 0 and rm.lap_count == 1 and best < 12 and kmh > 35.0:
			drift_frames += 1
		if drift_frames > 0 and drift_frames < 240:
			drift_frames += 1
			steer = 1.0 if drift_frames < 60 else clampf(-rm.slip_deg / 30.0, -1.0, 1.0)
			thr = 1.0; brk = 0.0
			press("Handbrake", 1.0 if drift_frames < 30 else 0.0)
	if has_node("Race/Controller/E30/CarAudio"):
		max_squeal = maxf(max_squeal, get_node("Race/Controller/E30/CarAudio")._squeal_level)
	press("Throttle", thr); press("Brakes", brk)
	press("Steer Left", maxf(steer, 0.0)); press("Steer Right", maxf(-steer, 0.0))
	for b in car.get_colliding_bodies():
		if b is StaticBody3D and b.collision_layer == 2: wall_contacts += 1
	if int(round(t * 120)) % 1200 == 0:
		print("t=%.0f v=%.0f idx=%d off=%.1f h=%.2f cps=%s" % [t, kmh, best, bd, p.y - c.y, str(cps_hit.slice(-4))])
	if v_wall_test and t > 1.0 and int(round(t * 120)) % 24 == 0:
		print("WALL t=%.1f v=%.0f off=%.2f h=%.2f" % [t, kmh, bd, p.y - c.y])
	if v_wall_test and best >= nosteer_at + 60:
		v_wall_test = false
	# reset test (race scene only): at 25 s press reset_car once and report the jump
	if not clean and not reset_test_done and t > 25.0 and has_node("Race/RaceManager"):
		reset_test_done = true
		var before := car.global_position
		var ev := InputEventAction.new(); ev.action = &"reset_car"; ev.pressed = true
		Input.parse_input_event(ev)
		for _i in 6:
			await get_tree().process_frame
		print("RESET moved %.1f m, now v=%.1f" % [before.distance_to(car.global_position), car.linear_velocity.length()])
		near_idx = 0
		for k in path.size():
			if Vector2(path[k][0] - car.global_position.x, path[k][2] - car.global_position.z).length() < 4.0: near_idx = k; break
	if laps >= laps_wanted or t > 400.0 or p.y < c.y - 20.0:
		print("RESULT laps=%d time=%.1f cps=%d max_off=%.1f min_h=%.2f wall_frames=%d fell=%s" % [laps, t, cps_hit.size(), max_off, min_h, wall_contacts, str(p.y < c.y - 20.0)])
		if has_node("Race/RaceManager"):
			var rm = get_node("Race/RaceManager")
			if has_node("Race/SkidMarks"):
				var sk = get_node("Race/SkidMarks")
				var total := 0
				total = sk._chunks.size()
				print("FX skid_chunks=%d current_segments=%d max_squeal=%.2f" % [total, sk._current.size(), max_squeal])
			print("DRIFT max_running=%d banked=%s" % [int(max_drift_pts), str(banked)])
			print("RACE laps=%d last=%s best=%s last_drift=%d best_drift=%d" % [rm.lap_count, RaceManager.format_time(rm.last_lap), RaceManager.format_time(rm.best_lap), rm.last_lap_drift, rm.best_lap_drift])
		get_tree().quit()
