extends Node3D
## Race scene root: applies the settings, snaps the camera after a reset and hides
## the mouse pointer while driving (the pause menu shows it again).

@export var race: RaceManager
@export var camera: Camera3D


func _ready() -> void:
	Settings.apply()
	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	if race and camera:
		race.car_reset.connect(camera.snap)


func _exit_tree() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
