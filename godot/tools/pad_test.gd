extends Node
# Headless player-style test on the flat drift pad, pressing the real input actions.
# Usage: godot --headless --path godot res://tools/pad_test.tscn -- straight|hb|power [noassist] [oldhb]
#   straight: full throttle, no steering
#   hb:       60 km/h, then steer left + handbrake for 0.4 s, then a simple bot holds a 30 deg drift
#   power:    60 km/h, then full left steering + full throttle, then the same bot
var t := 0.0
var car
var assist
var mode := "straight"
var t_entry := -1.0
var in_band := 0.0
var spun := false
var max_slip := 0.0
var rm: RaceManager
var banked: Array = []
var max_pts := 0.0
var max_combo := 1
func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0: mode = args[0]
	var scene = load("res://scenes/test/drift_pad.tscn").instantiate()
	car = scene.get_node("Controller/E30")
	assist = car.get_node("DriftAssist")
	if args.has("noassist"): assist.enabled = false
	for a in args:
		if a.begins_with("grip="):
			var d: Dictionary = car.coefficient_of_friction.duplicate(); d["Road"] = float(a.substr(5)); car.coefficient_of_friction = d
	if args.has("oldhb"): scene.get_node("Controller").handbrake_strength = 1.0
	add_child(scene)
	# drift scoring check: a RaceManager on the pad (no checkpoints there)
	rm = RaceManager.new()
	rm.car = car
	rm.drift_banked.connect(func(p): banked.append(p))
	rm.drift_lost.connect(func(): banked.append(-1))
	scene.add_child(rm)
func press(action: String, s: float) -> void:
	if s > 0.001: Input.action_press(action, clampf(s, 0.0, 1.0))
	else: Input.action_release(action)
func _physics_process(delta: float) -> void:
	t += delta
	var lv: Vector3 = car.global_transform.basis.inverse() * car.linear_velocity
	var kmh: float = car.linear_velocity.length() * 3.6
	var slip := rad_to_deg(atan2(lv.x, -lv.z)) if lv.length() > 3.0 else 0.0
	var thr := 0.0; var steer := 0.0; var hb := 0.0
	if t > 1.0:
		thr = 1.0
	if mode != "straight":
		if t_entry < 0.0 and kmh > 60.0: t_entry = t
		if t_entry > 0.0:
			var dt := t - t_entry
			if dt < 0.4:
				steer = 1.0
				hb = 1.0 if mode == "hb" else 0.0
			elif mode == "power" and dt < 1.0:
				steer = 1.0
			else:
				# Bot: steer to keep about 30 deg of slip (positive slip = left drift).
				steer = clampf((30.0 - slip) * 0.05, -1.0, 1.0)
				thr = 1.0 if slip < 35.0 else 0.5
			if dt > 1.0 and dt < 7.0:
				max_slip = maxf(max_slip, absf(slip))
				if absf(slip) > 15.0 and absf(slip) < 55.0: in_band += delta
				if absf(slip) > 90.0: spun = true
	if rm:
		max_pts = maxf(max_pts, rm.drift_points); max_combo = maxi(max_combo, rm.combo)
	press("Throttle", thr); press("Brakes", 0.0); press("Handbrake", hb)
	press("Steer Left", maxf(steer, 0.0)); press("Steer Right", maxf(-steer, 0.0))
	if int(round(t * 120)) % 60 == 0:
		print("t=%.1f v=%.0f slip=%.1f yaw=%.1f gear=%d steer=%.2f x=%.1f" % [t, kmh, slip, rad_to_deg(car.rotation.y), car.current_gear, steer, car.global_position.x])
	if t > (14.0 if mode == "straight" else (t_entry + 8.0 if t_entry > 0.0 else 14.0)):
		print("SCORE max_running=%d max_combo=%d banked=%s" % [int(max_pts), max_combo, str(banked)])
		print("RESULT mode=%s drift_time_15_55=%.1fs max_slip=%.0f spun=%s" % [mode, in_band, max_slip, str(spun)])
		get_tree().quit()
