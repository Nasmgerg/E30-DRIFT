extends CanvasLayer
## In-race HUD (F5.4): lap times top left, drift score top centre, map and FPS top
## right, rev counter with speed and gear bottom right, short messages in the middle.
## Built in code.

@export var car: Vehicle
@export var race: RaceManager

var _lap: Label
var _times: Label
var _cp: Label
var _drift: Label
var _drift_info: Label
var _message: Label
var _fps: Label
var _message_time := 0.0


func _ready() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	var tl := VBoxContainer.new()
	tl.position = Vector2(24, 18)
	root.add_child(tl)
	_lap = UiStyle.label("0:00.000", 40)
	_times = UiStyle.label("", 20)
	_cp = UiStyle.label("", 18, Color(1, 1, 1, 0.8))
	tl.add_child(_lap)
	tl.add_child(_times)
	tl.add_child(_cp)

	var tc := VBoxContainer.new()
	_place(tc, Control.PRESET_CENTER_TOP, -200, 18, 200, 100)
	tc.alignment = BoxContainer.ALIGNMENT_BEGIN
	root.add_child(tc)
	_drift = UiStyle.label("", 34, Color(1.0, 0.78, 0.25))
	_drift.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_drift_info = UiStyle.label("", 18)
	_drift_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tc.add_child(_drift)
	tc.add_child(_drift_info)

	var dial := Speedometer.new(car)
	_place(dial, Control.PRESET_BOTTOM_RIGHT, -256, -226, -20, -12)
	root.add_child(dial)

	var map := Minimap.new(car, race, 190.0)
	_place(map, Control.PRESET_TOP_RIGHT, -16.0 - map.size.x, 16, -16, 16.0 + map.size.y)
	root.add_child(map)

	_message = UiStyle.label("", 36)
	_place(_message, Control.PRESET_CENTER, -400, -160, 400, -100)
	_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(_message)

	_fps = UiStyle.label("", 16, Color(1, 1, 1, 0.7))
	_fps.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_place(_fps, Control.PRESET_TOP_RIGHT, -128.0 - map.size.x, 18, -28.0 - map.size.x, 44)   # left of the map
	root.add_child(_fps)

	if race:
		race.lap_completed.connect(_on_lap)
		race.drift_banked.connect(func(p): show_message("+%d" % p, 1.2))
		race.drift_lost.connect(func(): show_message("Combo lost!", 1.2))
		race.checkpoint_passed.connect(func(i, _n): if i == 0 and race.lap_count == 0: show_message("GO!", 1.0))


## Anchors a control to a screen corner/edge and sets its offsets from there.
func _place(c: Control, preset: Control.LayoutPreset, left: float, top: float, right: float, bottom: float) -> void:
	c.set_anchors_preset(preset)
	c.offset_left = left
	c.offset_top = top
	c.offset_right = right
	c.offset_bottom = bottom


func show_message(text: String, seconds: float) -> void:
	_message.text = text
	_message_time = seconds


func _on_lap(t: float, _best: float, is_best: bool) -> void:
	show_message(("New best lap!  " if is_best else "Lap  ") + RaceManager.format_time(t), 2.5)


func _process(delta: float) -> void:
	if car == null or race == null:
		return
	_lap.text = RaceManager.format_time(race.lap_time) if race.racing else "Cross the line to start"
	_times.text = "Last  %s\nBest  %s\nLaps  %d" % [RaceManager.format_time(race.last_lap), RaceManager.format_time(race.best_lap), race.lap_count]
	var count := race.checkpoints.size()
	# after the last gate the next one is the finish line (index 0)
	_cp.text = "Checkpoint %d / %d" % [race.next_index if race.next_index > 0 else count, count] if race.racing else ""
	if race.drift_points > 0.0:
		_drift.text = "DRIFT  %d  x%d" % [int(race.drift_points), race.combo]
	else:
		_drift.text = ""
	_drift_info.text = "Lap drift %d   Best %d" % [race.lap_drift, race.best_lap_drift]
	_fps.text = "%d FPS" % Engine.get_frames_per_second() if Settings.show_fps else ""
	if _message_time > 0.0:
		_message_time -= delta
		if _message_time <= 0.0:
			_message.text = ""
