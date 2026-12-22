extends Control
## Main menu (F5.5): Start, Settings, Credits, Quit, plus the controls.
## The Credits page shows data/credits.md (a copy of the repo's CREDITS.md)
## and the Godot Engine license text, as the licences require.

const RACE_SCENE := "res://scenes/race/race.tscn"
const CREDITS_FILE := "res://data/credits.md"
const CONTROLS := "W / Up: throttle    S / Down: brake    A D / Left Right: steer\nSpace: handbrake    Backspace: reset to checkpoint    V: camera    Esc: pause\nGamepad: triggers, left stick, A handbrake, B reset, RB camera, Start pause"

var _main: VBoxContainer
var _settings: VBoxContainer
var _credits: VBoxContainer
var _credits_text: RichTextLabel
var _start_button: Button
var _help: Label
var _around: Array[Control] = []   # title and help texts, hidden on the tall Credits page


func _ready() -> void:
	if OS.get_cmdline_user_args().has("--benchmark"):
		_benchmark.call_deferred()
		return
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := TextureRect.new()
	var grad := GradientTexture2D.new()
	grad.gradient = Gradient.new()
	grad.gradient.set_color(0, Color(0.28, 0.2, 0.36))
	grad.gradient.set_color(1, Color(0.95, 0.55, 0.36))
	grad.fill_from = Vector2(0, 0)
	grad.fill_to = Vector2(0, 1)
	bg.texture = grad
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.stretch_mode = TextureRect.STRETCH_SCALE
	add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var col := VBoxContainer.new()
	col.add_theme_constant_override(&"separation", 18)
	center.add_child(col)
	var title := UiStyle.label("E30 DRIFT", 84)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(title)
	var sub := UiStyle.label("Touge at sunset", 26, Color(1, 0.9, 0.8))
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(sub)

	var panel := UiStyle.panel()
	col.add_child(panel)
	var stack := VBoxContainer.new()
	panel.add_child(stack)

	_main = VBoxContainer.new()
	_main.add_theme_constant_override(&"separation", 10)
	_start_button = UiStyle.button("Start", _start)
	_main.add_child(_start_button)
	_main.add_child(UiStyle.button("Settings", func(): _show(_settings)))
	_main.add_child(UiStyle.button("Credits", func(): _show(_credits)))
	_main.add_child(UiStyle.button("Quit", func(): get_tree().quit()))
	stack.add_child(_main)

	_settings = preload("res://scripts/ui/settings_panel.gd").new()
	_settings.closed.connect(func(): _show(_main))
	stack.add_child(_settings)

	_credits = VBoxContainer.new()
	_credits.add_child(UiStyle.label("Credits", 32))
	var text := RichTextLabel.new()
	text.custom_minimum_size = Vector2(820, 440)
	text.bbcode_enabled = true
	text.focus_mode = Control.FOCUS_ALL
	text.scroll_active = true
	text.threaded = true   # long text: lay it out without blocking the menu
	_credits_text = text
	_credits.add_child(text)
	_credits.add_child(UiStyle.button("Back", func(): _show(_main)))
	stack.add_child(_credits)

	var help := UiStyle.label(CONTROLS, 16, Color(1, 1, 1, 0.85))
	help.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(help)
	var note := UiStyle.label("Unofficial fan project. BMW and M3 are trademarks of BMW AG.", 14, Color(1, 1, 1, 0.9))
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(note)
	_help = help
	_around = [title, sub, note]
	_show(_main)


## The long licence texts are put together only when the page is opened.
func _fill_credits() -> void:
	if not _credits_text.text.is_empty():
		return
	var credits := FileAccess.get_file_as_string(CREDITS_FILE)
	_credits_text.text = _markdown_to_bbcode(credits) + "\n\n[font_size=22][b]Godot Engine license[/b][/font_size]\n\n" \
			+ Engine.get_license_text().replace("[", "[lb]") + "\n\n" + _third_party_notices()


## Enough Markdown for CREDITS.md: headings, bold, links, code marks.
func _markdown_to_bbcode(md: String) -> String:
	var out := PackedStringArray()
	var bold := RegEx.create_from_string("\\*\\*(.+?)\\*\\*")
	var link := RegEx.create_from_string("\\[([^\\]]+)\\]\\((https?://[^)]+)\\)")
	for line in md.split("\n"):
		if line.begins_with("# "):
			continue   # the page has its own title
		var l := link.sub(line, "$1 ($2)", true).replace("`", "").replace("[", "[lb]")
		if l.begins_with("## "):
			l = "[font_size=22][b]" + l.substr(3) + "[/b][/font_size]"
		out.append(bold.sub(l, "[b]$1[/b]", true))
	return "\n".join(out).strip_edges()


## Notices of the libraries built into Godot (FreeType, Jolt Physics, ...).
func _third_party_notices() -> String:
	var out := PackedStringArray(["[font_size=22][b]Libraries included in Godot Engine[/b][/font_size]", ""])
	for component in Engine.get_copyright_info():
		out.append("[b]" + String(component["name"]).replace("[", "[lb]") + "[/b]")
		for part in component["parts"]:
			for c in part["copyright"]:
				out.append(("(c) " + String(c)).replace("[", "[lb]"))
			out.append("License: " + String(part["license"]))
		out.append("")
	var licenses := Engine.get_license_info()
	for key in licenses:
		out.append("[b]" + String(key) + "[/b]")
		out.append(String(licenses[key]).replace("[", "[lb]"))
		out.append("")
	return "\n".join(out)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel") and not _main.visible:
		_show(_main)
		get_viewport().set_input_as_handled()


func _show(page: Control) -> void:
	for p in [_main, _settings, _credits]:
		p.visible = p == page
	for c in _around:
		c.visible = page != _credits
	_help.visible = page == _main   # the Settings page needs the room
	if page == _credits:
		_fill_credits()
	if page == _main:
		(_main.get_child(0) as Button).grab_focus()


func _start() -> void:
	_start_button.text = "Loading..."
	_start_button.disabled = true
	# let the button redraw before the load blocks the game for a moment
	await get_tree().process_frame
	await get_tree().process_frame
	get_tree().change_scene_to_file(RACE_SCENE)


## E30-Drift.exe --gpu-profile -- --benchmark (see scripts/race/benchmark.gd)
func _benchmark() -> void:
	OS.low_processor_usage_mode = false
	get_tree().root.add_child((load("res://scripts/race/benchmark.gd") as GDScript).new())
	queue_free()


func _enter_tree() -> void:
	OS.low_processor_usage_mode = true   # the menu is a still picture


func _exit_tree() -> void:
	OS.low_processor_usage_mode = false
