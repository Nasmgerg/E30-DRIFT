extends Node
# Screenshot helper (F7 checks): loads a scene, optionally resets the car to checkpoint N,
# saves /tmp/shot_<N>_25.png and _40.png and prints frame timing.
# Usage (Linux, software rendering): xvfb-run -a godot --path godot --rendering-driver opengl3
#   --resolution 960x540 res://tools/screenshot.tscn -- res://scenes/race/race.tscn 5
# Use the Low graphics setting: software shadows are very slow.
var n := 0
var scene_path := "res://scenes/race/race.tscn"
var t0 := 0
var a_cp := ""
func _ready():
	var a := OS.get_cmdline_user_args()
	if a.size() > 0: scene_path = a[0]
	if a.size() > 1: a_cp = a[1]
	t0 = Time.get_ticks_msec()
	add_child(load(scene_path).instantiate())
	print("loaded in %d ms" % (Time.get_ticks_msec() - t0))
	if a.size() > 1:
		await get_tree().process_frame
		var rm = get_node("Race/RaceManager")
		rm._last_checkpoint = rm.checkpoints[int(a[1])]
		rm.reset_car()
func _process(_d):
	n += 1
	if n <= 3 or n % 10 == 0: print("frame %d at %d ms" % [n, Time.get_ticks_msec() - t0])
	if n == 25 or n == 40:
		var img := get_viewport().get_texture().get_image()
		img.save_png("/tmp/shot_%s_%d.png" % [(a_cp if a_cp != "" else "start"), n])
		print("saved ", n)
	if n > 41: get_tree().quit()
