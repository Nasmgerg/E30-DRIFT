extends GPUParticles3D
## Cherry petals drifting in the wind around the camera, like in the render (F7.2).
## The emission box follows the active camera; petals stay in world space, so they
## stream past the car at speed. Off on the Low graphics setting.

@export var petal_count := 700
@export var box := Vector3(26, 7, 26)


func _ready() -> void:
	add_to_group(&"quality_listener")
	amount = petal_count
	lifetime = 7.0
	preprocess = 7.0
	local_coords = false
	visibility_aabb = AABB(Vector3(-60, -30, -60), Vector3(120, 60, 120))
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = box
	pm.direction = Vector3(1, -0.25, 0.4)
	pm.spread = 25.0
	pm.initial_velocity_min = 0.6
	pm.initial_velocity_max = 2.0
	pm.gravity = Vector3(0.1, -0.35, 0.05)
	pm.angle_min = -180.0
	pm.angle_max = 180.0
	pm.angular_velocity_min = -160.0
	pm.angular_velocity_max = 160.0
	pm.particle_flag_rotate_y = true
	pm.scale_min = 0.6
	pm.scale_max = 1.2
	process_material = pm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.95, 0.66, 0.75)
	mat.roughness = 1.0
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.backlight_enabled = true
	mat.backlight = Color(0.4, 0.25, 0.3)
	var petal := PlaneMesh.new()
	petal.size = Vector2(0.09, 0.06)
	petal.material = mat
	draw_pass_1 = petal
	apply_quality(Settings.quality)


func apply_quality(q: int) -> void:
	emitting = q >= 1
	visible = q >= 1


func _process(_delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam:
		global_position = cam.global_position - cam.global_transform.basis.z * 14.0 + Vector3.UP * 2.0
