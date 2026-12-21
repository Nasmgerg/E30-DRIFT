extends Node
# Wall strength test: throws the car at the track walls at high speed and angle, at
# many places, and checks that it never ends up outside or under the road.
# Usage: godot --headless --fixed-fps 120 --path godot res://tools/wall_test.tscn -- [kmh] [angle_deg]
var car: Vehicle
var rm: RaceManager
var path: Array

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var kmh := float(args[0]) if args.size() > 0 else 160.0
	var angle := deg_to_rad(float(args[1])) if args.size() > 1 else deg_to_rad(45.0)
	path = JSON.parse_string(FileAccess.get_file_as_string("res://tools/track_centerline_godot.json"))
	var scene = load("res://scenes/race/race.tscn").instantiate()
	add_child(scene)
	car = scene.get_node("Controller/E30")
	rm = scene.get_node("RaceManager")
	rm.set_physics_process(false)   # no automatic resets during the test
	car.freeze = false              # the start-up reset froze it
	var bad := 0
	var worst := 0.0
	var runs := 0
	for i in range(0, path.size(), 24):
		for side in [-1.0, 1.0]:
			var p := Vector3(path[i][0], path[i][1], path[i][2])
			var q: Array = path[(i + 2) % path.size()]
			var dir := (Vector3(q[0], q[1], q[2]) - p).normalized()
			var b := Basis.looking_at(dir, Vector3.UP)
			car.global_transform = Transform3D(b, p + Vector3.UP * 0.35)
			for w in car.wheel_array:
				w.previous_global_position = w.global_position
			car.angular_velocity = Vector3.ZERO
			car.linear_velocity = dir.rotated(Vector3.UP, angle * side) * kmh / 3.6
			for f in 240:
				await get_tree().physics_frame
			var best := 1e9
			var h := 0.0
			for c in path:
				var d := Vector2(c[0] - car.global_position.x, c[2] - car.global_position.z).length()
				if d < best:
					best = d
					h = car.global_position.y - c[1]
			runs += 1
			worst = maxf(worst, best)
			if best > 6.5 or h < -2.0 or h > 4.0:
				bad += 1
				print("OUT at index %d side %d: %.1f m from the centreline, height %.1f" % [i, side, best, h])
	print("RESULT kmh=%.0f angle=%.0f runs=%d escaped=%d max_distance=%.1f" % [kmh, rad_to_deg(angle), runs, bad, worst])
	get_tree().quit()
