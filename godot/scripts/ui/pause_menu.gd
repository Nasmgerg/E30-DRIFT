extends CanvasLayer
## Pause menu (F4.3, F5.5): the pause action (Esc / Start) opens and closes it.
## It also opens when the player switches to another window.
## Resume, Restart, Settings, Main menu, Quit. Runs while the tree is paused.

const MAIN_MENU := "res://scenes/ui/main_menu.tscn"

@export var race: RaceManager

var _box: CenterContainer
var _buttons: VBoxContainer
var _settings: VBoxContainer


func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	_box = CenterContainer.new()
	_box.set_anchors_preset(Control.PRESET_FULL_RECT)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.45)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	add_child(_box)
	var panel := UiStyle.panel()
	_box.add_child(panel)
	var stack := VBoxContainer.new()
	panel.add_child(stack)

	_buttons = VBoxContainer.new()
	_buttons.add_theme_constant_override(&"separation", 10)
	_buttons.add_child(UiStyle.label("Paused", 36))
	_buttons.add_child(UiStyle.button("Resume", close))
	_buttons.add_child(UiStyle.button("Restart", _restart))
	_buttons.add_child(UiStyle.button("Settings", _open_settings))
	_buttons.add_child(UiStyle.button("Main menu", _main_menu))
	_buttons.add_child(UiStyle.button("Quit", func(): get_tree().quit()))
	stack.add_child(_buttons)

	_settings = preload("res://scripts/ui/settings_panel.gd").new()
	_settings.closed.connect(_close_settings)
	_settings.visible = false
	stack.add_child(_settings)
	visible = false


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"pause"):
		if visible:
			close()
		else:
			open()
		get_viewport().set_input_as_handled()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and is_node_ready() and not visible \
			and not Engine.is_embedded_in_editor():
		open()


func open() -> void:
	visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_close_settings()
	get_tree().paused = true
	(_buttons.get_child(1) as Button).grab_focus()


func close() -> void:
	visible = false
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN


func _restart() -> void:
	close()
	if race:
		race.restart()


func _open_settings() -> void:
	_buttons.visible = false
	_settings.visible = true


func _close_settings() -> void:
	_settings.visible = false
	_buttons.visible = true


func _main_menu() -> void:
	get_tree().paused = false
	get_tree().change_scene_to_file(MAIN_MENU)
