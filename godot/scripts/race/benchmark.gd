extends Node
## Measures the frame rate and what the graphics card spends its time on, at fixed places
## of the track on every graphics level, then quits. Started by build/benchmark.bat:
##   E30-Drift.exe --gpu-profile --log-file nul -- --benchmark [file]
## --gpu-profile turns on Godot's time stamps, which give the time of every render pass.
## Writes the result to the given file (or next to the program). The player's settings
## and records are not touched.

const PLACES := [0, 3, 6, 8, 11, 13]
const SETTLE := 40      # frames before measuring
const SECONDS := 1.2

var _race: Node
var _car: Vehicle
var _out := PackedStringArray()


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var path := OS.get_executable_path().get_base_dir().path_join("benchmark.txt")
	for a in args:
		if a.ends_with(".txt"):
			path = a
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	_race = (load("res://scenes/race/race.tscn") as PackedScene).instantiate()
	add_child(_race)
	_race.get_node("PauseMenu").free()   # it would stop the game when the window loses the focus
	_car = _race.get_node("Controller/E30")
	await get_tree().create_timer(1.0).timeout
	_line("E30 Drift %s  |  %s  |  %s  |  %s" % [ProjectSettings.get_setting("application/config/version"),
			RenderingServer.get_video_adapter_name(), OS.get_cmdline_args(), OS.get_processor_name()])
	_line("window %s  screen %s" % [get_window().size, DisplayServer.screen_get_size()])
	for q in Settings.QUALITY_NAMES.size():
		await _level(q)
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f:
		f.store_string("\n".join(_out) + "\n")
		f.close()
	get_tree().quit()


func _level(q: int) -> void:
	_set_level(q)
	var passes := {}
	var sum := {"frames": 0, "time": 0.0, "gpu": 0.0, "cpu": 0.0, "worst": 0.0}
	for place: int in PLACES:
		await _go(place)
		await _measure(sum, passes)
	_report("%s" % Settings.QUALITY_NAMES[q], sum, passes)
	if q < 2:
		return
	# a thick smoke cloud in front of the camera, as in a long drift
	passes = {}
	sum = {"frames": 0, "time": 0.0, "gpu": 0.0, "cpu": 0.0, "worst": 0.0}
	await _go(PLACES[1])
	await _measure(sum, passes, true)
	_report("%s, smoke" % Settings.QUALITY_NAMES[q], sum, passes)


## Uses the level without saving it.
func _set_level(q: int) -> void:
	Settings.quality = q
	Settings.vsync = false
	Settings.fullscreen = true
	Settings.apply()


func _go(place: int) -> void:
	var rm: RaceManager = _race.get_node("RaceManager")
	rm._last_checkpoint = rm.checkpoints[place]
	rm.reset_car()
	Input.action_press("Handbrake")   # the car must not roll away
	(_race.get_node("Camera") as ChaseCamera).snap()
	for i in SETTLE:
		await get_tree().process_frame


func _measure(sum: Dictionary, passes: Dictionary, smoke := false) -> void:
	var rd := RenderingServer.get_rendering_device()
	var vp := get_viewport().get_viewport_rid()
	var puffs: GPUParticles3D = _car.get_node("Smoke")
	var start := Time.get_ticks_usec()
	var last := start
	var until := start + int((3.0 if smoke else SECONDS) * 1e6)
	var debt := 0.0
	while last < until:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		if smoke:
			debt += (now - last) * 1e-6 * 90.0   # two wheels at full slip
			while debt >= 1.0:
				debt -= 1.0
				puffs.emit_particle(Transform3D(Basis.IDENTITY, _car.global_position + _car.global_basis * Vector3(randf_range(-0.8, 0.8), 0.2, 1.4)),
						Vector3(randf_range(-0.6, 0.6), randf_range(0.2, 0.9), randf_range(-0.6, 0.6)), Color.WHITE, Color.WHITE,
						GPUParticles3D.EMIT_FLAG_POSITION | GPUParticles3D.EMIT_FLAG_VELOCITY | GPUParticles3D.EMIT_FLAG_COLOR)
			if now - start < 1_800_000:   # until the cloud is full
				last = now
				continue
		sum["frames"] += 1
		sum["time"] += now - last
		sum["worst"] = maxf(sum["worst"], now - last)
		last = now
		sum["gpu"] += RenderingServer.viewport_get_measured_render_time_gpu(vp)
		sum["cpu"] += RenderingServer.viewport_get_measured_render_time_cpu(vp) + RenderingServer.get_frame_setup_time_cpu()
		var count := rd.get_captured_timestamps_count()
		for i in count - 1:
			var ms := (rd.get_captured_timestamp_gpu_time(i + 1) - rd.get_captured_timestamp_gpu_time(i)) / 1e6
			var pass_name := rd.get_captured_timestamp_name(i)
			passes[pass_name] = passes.get(pass_name, 0.0) + ms


func _report(title: String, sum: Dictionary, passes: Dictionary) -> void:
	var n: float = maxf(sum["frames"], 1.0)
	_line("")
	_line("== %s: %.0f FPS  (frame %.2f ms, longest %.1f ms, graphics card %.2f ms, processor %.2f ms)  %dk triangles, %d draw calls, %.0f MB" % [
			title, n / (sum["time"] * 1e-6), sum["time"] / n / 1000.0, sum["worst"] / 1000.0, sum["gpu"] / n, sum["cpu"] / n,
			Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000.0, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
			Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0])
	var names := passes.keys()
	names.sort_custom(func(a, b): return passes[a] > passes[b])
	for pass_name: String in names:
		if passes[pass_name] / n > 0.02:
			_line("   %-44s %.3f ms" % [pass_name, passes[pass_name] / n])


func _line(text: String) -> void:
	_out.append(text)
	print(text)
