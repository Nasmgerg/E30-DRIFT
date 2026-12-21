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


func _ready() -> void:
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
	_main.add_child(UiStyle.button("Start", _start))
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
	text.custom_minimum_size = Vector2(760, 420)
	text.scroll_active = true
	var credits := FileAccess.get_file_as_string(CREDITS_FILE)
	text.text = credits + "\n\n----- Godot Engine license -----\n\n" + Engine.get_license_text()
	_credits.add_child(text)
	_credits.add_child(UiStyle.button("Back", func(): _show(_main)))
	stack.add_child(_credits)

	var help := UiStyle.label(CONTROLS, 16, Color(1, 1, 1, 0.85))
	help.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(help)
	var note := UiStyle.label("Unofficial fan project. BMW and M3 are trademarks of BMW AG.", 14, Color(1, 1, 1, 0.6))
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(note)
	_show(_main)


func _show(page: Control) -> void:
	for p in [_main, _settings, _credits]:
		p.visible = p == page
	if page == _main:
		(_main.get_child(0) as Button).grab_focus()


func _start() -> void:
	get_tree().change_scene_to_file(RACE_SCENE)
