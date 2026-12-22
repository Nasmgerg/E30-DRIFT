extends GPUParticles3D
## Cherry petals drifting in the wind around the camera, like in the render (F7.2).
## The emission box follows the active camera; petals stay in world space, so they
## stream past the car at speed. Off on the Low graphics setting.
## Amount, size and wind are set in scenes/fx/petals.tscn.


func _ready() -> void:
	add_to_group(&"quality_listener")
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF   # follows the camera every frame
	apply_quality(Settings.quality)


func apply_quality(q: int) -> void:
	emitting = q >= 1
	visible = q >= 1
	amount = 1600 if q >= 3 else 700


func _process(_delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam:
		global_position = cam.global_position - cam.global_transform.basis.z * 14.0 + Vector3.UP * 2.0
