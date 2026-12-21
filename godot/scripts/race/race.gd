extends Node3D
## Race scene root: applies the settings and snaps the camera after a reset.

@export var race: RaceManager
@export var camera: Camera3D


func _ready() -> void:
	Settings.apply()
	if race and camera:
		race.car_reset.connect(camera.snap)
