extends GPUParticles3D
## Soft tyre smoke (F6.3): billboard puffs that grow and fade, replacing GEVP's
## sphere particles. Each sliding wheel emits at a rate set by its slip, independent
## of the frame rate. Needs Forward+ or Mobile (emit_particle).

@export var vehicle: Vehicle
## Lateral slip (rad) and wheelspin where smoke starts and where it is densest.
@export var lateral_start := 0.3
@export var lateral_full := 0.8
@export var spin_start := 0.5
@export var spin_full := 1.5
## Puffs per second for one wheel at full slip.
@export var max_rate := 45.0

var _debt := {}


func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	emitting = false
	amount = 260
	lifetime = 2.2
	local_coords = false
	visibility_aabb = AABB(Vector3(-2000, -200, -2000), Vector3(4000, 400, 4000))
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var pm := ParticleProcessMaterial.new()
	pm.gravity = Vector3(0, 0.35, 0)
	pm.damping_min = 1.2
	pm.damping_max = 2.0
	pm.angle_min = -180.0
	pm.angle_max = 180.0
	pm.angular_velocity_min = -25.0
	pm.angular_velocity_max = 25.0
	pm.scale_min = 0.8
	pm.scale_max = 1.3
	var grow := Curve.new()
	grow.add_point(Vector2(0.0, 0.18))
	grow.add_point(Vector2(0.3, 0.55))
	grow.add_point(Vector2(1.0, 1.0))
	var grow_tex := CurveTexture.new()
	grow_tex.curve = grow
	pm.scale_curve = grow_tex
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.08, 0.4, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.5), Color(1, 1, 1, 0.25), Color(1, 1, 1, 0.0)])
	var fade_tex := GradientTexture1D.new()
	fade_tex.gradient = fade
	pm.color_ramp = fade_tex
	process_material = pm

	var puff := StandardMaterial3D.new()
	puff.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	puff.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	puff.vertex_color_use_as_albedo = true
	puff.albedo_color = Color(0.62, 0.5, 0.45, 1.0)
	puff.albedo_texture = preload("res://assets/fx/smoke_puff.png")
	puff.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	puff.billboard_keep_scale = true
	puff.proximity_fade_enabled = true
	puff.proximity_fade_distance = 0.5
	var quad := QuadMesh.new()
	quad.size = Vector2(2.6, 2.6)
	quad.material = puff
	draw_pass_1 = quad


func _physics_process(delta: float) -> void:
	if vehicle == null or vehicle.freeze:
		return
	for wheel in vehicle.wheel_array:
		if not wheel.is_colliding():
			continue
		var lat := clampf((absf(wheel.slip_vector.x) - lateral_start) / (lateral_full - lateral_start), 0.0, 1.0)
		var spin := clampf((absf(wheel.slip_vector.y) - spin_start) / (spin_full - spin_start), 0.0, 1.0)
		if vehicle.linear_velocity.length() < 4.0:
			lat = 0.0   # slip values mean little at walking pace, only a real burnout smokes
			if vehicle.throttle_input < 0.3:
				spin = 0.0
		var level := maxf(lat, spin)
		if level <= 0.0:
			_debt[wheel] = 0.0
			continue
		var debt: float = _debt.get(wheel, 0.0) + max_rate * (0.3 + 0.7 * level) * delta
		while debt >= 1.0:
			debt -= 1.0
			var at := Transform3D(Basis.IDENTITY, wheel.last_collision_point + Vector3(randf_range(-0.15, 0.15), 0.15, randf_range(-0.15, 0.15)))
			var vel := vehicle.linear_velocity * 0.25 + Vector3(randf_range(-0.6, 0.6), randf_range(0.2, 0.9), randf_range(-0.6, 0.6))
			emit_particle(at, vel, Color(1, 1, 1, 0.35 + 0.65 * level), Color.WHITE, EMIT_FLAG_POSITION | EMIT_FLAG_VELOCITY | EMIT_FLAG_COLOR)
		_debt[wheel] = debt
