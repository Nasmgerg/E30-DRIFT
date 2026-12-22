extends Node3D
## Tyre marks on the road (F6.4). Instead of Trail3D, the marks are quads in
## ArrayMesh chunks: only the newest chunk is sent again when a piece is
## added (one call), full chunks stay as they are, and past max_chunks the
## oldest chunk is recycled; older chunks are drawn fainter. A strip starts
## when a wheel on the ground slides and breaks when it grips again.
## Put it in the scene root (not under the car), with vehicle set.

@export var vehicle: Vehicle
## Lateral slip (rad) / longitudinal slip ratio that leaves a mark.
@export var lateral_threshold := 0.3
@export var longitudinal_threshold := 0.5
@export var segment_length := 0.35
@export var segments_per_chunk := 200
@export var max_chunks := 12
@export var height_offset := 0.015
@export var opacity := 0.55

class Strip:
	var last_left := Vector3.ZERO
	var last_right := Vector3.ZERO
	var last_alpha := 0.0
	var active := false

var _strips: Array[Strip] = []
var _chunks: Array[MeshInstance3D] = []   # oldest first
var _points := PackedVector3Array()       # triangles of the newest chunk
var _colors := PackedColorArray()
var _warm_frames := 12
var _dirty := false


func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	_new_chunk()


func _physics_process(_delta: float) -> void:
	if vehicle == null:
		return
	while _strips.size() < vehicle.wheel_array.size():
		_strips.append(Strip.new())
	for i in vehicle.wheel_array.size():
		_update_wheel(vehicle.wheel_array[i], _strips[i])


func _update_wheel(wheel: Wheel, strip: Strip) -> void:
	var lat := absf(wheel.slip_vector.x)
	var lon := absf(wheel.slip_vector.y)
	var sliding := wheel.is_colliding() and vehicle.linear_velocity.length() > 2.0 \
			and (lat > lateral_threshold or lon > longitudinal_threshold)
	if not sliding:
		strip.active = false
		return
	var n := wheel.last_collision_normal
	if n == Vector3.ZERO:
		n = Vector3.UP
	var centre := wheel.last_collision_point + n * height_offset
	var side := wheel.global_transform.basis.x
	side = (side - n * side.dot(n)).normalized()
	var half := clampf(wheel.tire_width / 1000.0, 0.15, 0.35) * 0.5
	var left := centre - side * half
	var right := centre + side * half
	var alpha := clampf(maxf(lat / 0.6, lon / 0.8), 0.3, 1.0)
	if not strip.active:
		strip.active = true
		strip.last_left = left
		strip.last_right = right
		strip.last_alpha = alpha
		return
	if (left + right).distance_to(strip.last_left + strip.last_right) * 0.5 < segment_length:
		return
	_add_quad(strip.last_left, strip.last_right, left, right, strip.last_alpha, alpha)
	strip.last_left = left
	strip.last_right = right
	strip.last_alpha = alpha
	_dirty = true
	if _points.size() >= segments_per_chunk * 6:
		_rebuild_current()
		_new_chunk()


func _add_quad(l0: Vector3, r0: Vector3, l1: Vector3, r1: Vector3, a0: float, a1: float) -> void:
	_points.append_array([l0, r0, r1, l0, r1, l1])
	var c0 := Color(1, 1, 1, a0)
	var c1 := Color(1, 1, 1, a1)
	_colors.append_array([c0, c0, c1, c0, c1, c1])


## Draws one invisible mark under the car while it stands at the start. The graphics
## driver builds the shader for a material when it is first drawn; without this that
## happened at the first wheelspin and froze the game for a moment.
func _warm_up() -> void:
	_warm_frames -= 1
	if _warm_frames == 0 and vehicle:
		var p := vehicle.global_position + Vector3.UP * 0.05
		_add_quad(p, p + Vector3(0.05, 0, 0), p + Vector3(0, 0, 0.05), p + Vector3(0.05, 0, 0.05), 0.0, 0.0)
		_dirty = true


func _process(_delta: float) -> void:
	if _warm_frames > 0:
		_warm_up()
	if _dirty:
		_rebuild_current()


func _new_chunk() -> void:
	var chunk: MeshInstance3D
	if _chunks.size() >= max_chunks:
		chunk = _chunks.pop_front()      # recycle the oldest
	else:
		chunk = MeshInstance3D.new()
		chunk.mesh = ArrayMesh.new()
		chunk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.02, 0.02, 0.02, 1.0)
		mat.vertex_color_use_as_albedo = true
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.roughness = 1.0
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		chunk.material_override = mat
		add_child(chunk)
	(chunk.mesh as ArrayMesh).clear_surfaces()
	_chunks.append(chunk)
	_points = PackedVector3Array()
	_colors = PackedColorArray()
	# older chunks fade: the oldest is the faintest
	for k in _chunks.size():
		var fade := float(k + 1) / float(_chunks.size())
		(_chunks[k].material_override as StandardMaterial3D).albedo_color.a = opacity * fade


func _rebuild_current() -> void:
	_dirty = false
	var mesh := _chunks[-1].mesh as ArrayMesh
	mesh.clear_surfaces()
	if _points.is_empty():
		return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _points
	arrays[Mesh.ARRAY_COLOR] = _colors
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
