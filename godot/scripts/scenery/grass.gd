extends Node3D
## Grass tufts beside the road, only on the Ultra level (F7.2). The positions were
## measured on the ground once and are stored in assets/scenery/grass.bin, in 30 m
## stretches of road; each stretch is one MultiMesh, drawn only when it is near, and with
## a simpler tuft from 45 m on, where a blade is thinner than a pixel.
## Built the first time Ultra is chosen, so the other levels pay nothing.

const DATA := "res://assets/scenery/grass.bin"
const VIEW_DISTANCE := 100.0
const SIMPLE_DISTANCE := 45.0

@export var material: Material = preload("res://assets/materials/grass_blades.tres")

var _built := false


func _ready() -> void:
	add_to_group(&"quality_listener")
	apply_quality(Settings.quality)


func apply_quality(q: int) -> void:
	visible = q >= 3
	if visible and not _built:
		_build()


func _build() -> void:
	_built = true
	var f := FileAccess.open_compressed(DATA, FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	if f == null:
		return
	var tuft := _tuft_mesh()
	var simple := _simple_mesh()
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for c in f.get_32():
		var floats := f.get_32()
		var p := f.get_buffer(floats * 4).to_float32_array()
		@warning_ignore("integer_division")
		var count := floats / 3
		if count == 0:
			continue
		var origin := Vector3(p[0], p[1], p[2])
		var buf := PackedFloat32Array()
		buf.resize(count * 12)
		for i in count:
			var yaw := rng.randf() * TAU
			var size := rng.randf_range(0.6, 1.25)
			var co := cos(yaw) * size
			var si := sin(yaw) * size
			var o := i * 12
			# rows of the 3 x 4 matrix: rotation about Y, scale, position
			buf[o] = co
			buf[o + 2] = si
			buf[o + 3] = p[i * 3] - origin.x
			buf[o + 5] = size * rng.randf_range(0.75, 1.2)
			buf[o + 7] = p[i * 3 + 1] - origin.y - 0.02
			buf[o + 8] = -si
			buf[o + 10] = co
			buf[o + 11] = p[i * 3 + 2] - origin.z
		_add(tuft, count, buf, origin, 0.0, SIMPLE_DISTANCE)
		_add(simple, count, buf, origin, SIMPLE_DISTANCE, VIEW_DISTANCE)   # the shader has shrunk them to nothing by then


func _add(mesh: Mesh, count: int, buf: PackedFloat32Array, origin: Vector3, from: float, to: float) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = count
	mm.buffer = buf
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.position = origin
	mmi.material_override = material
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.visibility_range_begin = from
	mmi.visibility_range_end = to
	add_child(mmi)


## Seven bent blades around a point, about 25 cm tall.
func _tuft_mesh() -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	for b in 7:
		var dir := Vector3.FORWARD.rotated(Vector3.UP, TAU * (b + rng.randf()) / 7.0)
		var side := dir.cross(Vector3.UP)
		var root := dir * rng.randf_range(0.01, 0.13)
		var tall := rng.randf_range(0.16, 0.32)
		var lean := dir * tall * rng.randf_range(0.15, 0.55)
		var w := rng.randf_range(0.010, 0.017)
		var mid := root + lean * 0.35 + Vector3.UP * tall * 0.55
		var tip := root + lean + Vector3.UP * tall
		v.append_array([root - side * w, root + side * w, mid + side * w * 0.8, root - side * w, mid + side * w * 0.8, mid - side * w * 0.8,
				mid - side * w * 0.8, mid + side * w * 0.8, tip])
		uv.append_array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 0.55), Vector2(0, 0), Vector2(1, 0.55), Vector2(0, 0.55),
				Vector2(0, 0.55), Vector2(1, 0.55), Vector2(0.5, 1)])
	return _mesh(v, uv)


## Four wide single-triangle blades that cover about the same area.
func _simple_mesh() -> ArrayMesh:
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	for b in 4:
		var dir := Vector3.FORWARD.rotated(Vector3.UP, TAU * (b + 0.3) / 4.0)
		var side := dir.cross(Vector3.UP) * 0.034
		var root := dir * 0.06
		v.append_array([root - side, root + side, root + dir * 0.09 + Vector3.UP * (0.21 + 0.03 * b)])
		uv.append_array([Vector2(0, 0), Vector2(1, 0), Vector2(0.5, 1)])
	return _mesh(v, uv)


func _mesh(v: PackedVector3Array, uv: PackedVector2Array) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_TEX_UV] = uv
	var n := PackedVector3Array()
	n.resize(v.size())
	n.fill(Vector3.UP)
	arrays[Mesh.ARRAY_NORMAL] = n
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
