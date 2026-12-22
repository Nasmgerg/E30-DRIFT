extends GPUParticles3D
## Soft tyre smoke (F6.3): billboard puffs that grow and fade, replacing GEVP's
## sphere particles. Each sliding wheel emits at a rate set by its slip, independent
## of the frame rate. The look (material, growth, fade) is set in
## scenes/fx/tire_smoke.tscn. Needs Forward+ or Mobile (emit_particle).

@export var vehicle: Vehicle
## Lateral slip (rad) and wheelspin where smoke starts and where it is densest.
@export var lateral_start := 0.3
@export var lateral_full := 0.8
@export var spin_start := 0.5
@export var spin_full := 1.5
## Puffs per second for one wheel at full slip.
@export var max_rate := 45.0

var _debt := {}
var _rate := 1.0          # share of max_rate, by graphics quality
var _warm_frames := 12


func _ready() -> void:
	global_transform = Transform3D.IDENTITY   # top level: puffs stay where they were made
	add_to_group(&"quality_listener")
	draw_pass_1 = _octagon(draw_pass_1 as QuadMesh)
	apply_quality(Settings.quality)


## The puff texture is round and empty beyond 90 % of its half width. Cutting the empty
## corners off the quad saves a third of the pixels blended in a thick cloud, which is
## where a drift costs the most.
func _octagon(quad: QuadMesh) -> ArrayMesh:
	var radius := 0.91 / cos(PI / 8.0)
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	for i in 8:
		var p := Vector2.from_angle(PI / 8.0 + i * PI / 4.0) * radius * 0.5
		points.append(Vector3(p.x * quad.size.x, p.y * quad.size.y, 0.0))
		normals.append(Vector3.BACK)
		uvs.append(Vector2(0.5 + p.x, 0.5 - p.y))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 2, 1, 0, 3, 2, 0, 4, 3, 0, 5, 4, 0, 6, 5, 0, 7, 6])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, quad.material)
	return mesh


func apply_quality(q: int) -> void:
	_rate = [0.5, 0.75, 1.0, 1.0][q]


## One invisible puff while the car stands at the start, so the graphics driver builds
## the smoke shader then and not at the first wheelspin (see skid_marks.gd).
func _process(_delta: float) -> void:
	_warm_frames -= 1
	if _warm_frames > 0 or vehicle == null:
		return
	emit_particle(Transform3D(Basis.IDENTITY, vehicle.global_position + Vector3.UP * 1.5), Vector3.ZERO,
			Color(1, 1, 1, 0), Color.WHITE, EMIT_FLAG_POSITION | EMIT_FLAG_VELOCITY | EMIT_FLAG_COLOR)
	set_process(false)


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
		var debt: float = _debt.get(wheel, 0.0) + max_rate * _rate * (0.3 + 0.7 * level) * delta
		while debt >= 1.0:
			debt -= 1.0
			var at := Transform3D(Basis.IDENTITY, wheel.last_collision_point + Vector3(randf_range(-0.15, 0.15), 0.15, randf_range(-0.15, 0.15)))
			var vel := vehicle.linear_velocity * 0.25 + Vector3(randf_range(-0.6, 0.6), randf_range(0.2, 0.9), randf_range(-0.6, 0.6))
			emit_particle(at, vel, Color(1, 1, 1, 0.35 + 0.65 * level), Color.WHITE, EMIT_FLAG_POSITION | EMIT_FLAG_VELOCITY | EMIT_FLAG_COLOR)
		_debt[wheel] = debt
