extends Node3D
## Writes assets/scenery/grass.bin, the grass tufts of the Ultra level (read by
## scripts/scenery/grass.gd). Run it again after the track or the terrain changes:
##   Godot --headless --path godot res://tools/bake_grass.tscn
## Every tuft is placed on the real ground with a ray; the ones that would land on
## the asphalt or on another part of the road are dropped.
## File (zstd): number of stretches, then for each a float count and x, y, z per tuft.
## Also writes data/track_path.json, the line of the minimap (x, z every 4 m).

const OUT := "res://assets/scenery/grass.bin"
const MAP_OUT := "res://data/track_path.json"
const STRETCH := 15   # path points per MultiMesh, about 30 m of road
## from, to (m from the centreline), tufts per m2
const BANDS := [[5.35, 7.5, 11.0], [7.5, 11.0, 6.0], [11.0, 17.0, 2.5]]


func _ready() -> void:
	add_child(load("res://scenes/track/touge.tscn").instantiate())
	for i in 5:
		await get_tree().physics_frame
	var path: Array[Vector3] = []
	for p in JSON.parse_string(FileAccess.get_file_as_string("res://tools/track_centerline_godot.json")):
		path.append(Vector3(p[0], p[1], p[2]))
	var map := []
	for i in range(0, path.size(), 2):
		map.append([snappedf(path[i].x, 0.1), snappedf(path[i].z, 0.1)])
	var m := FileAccess.open(MAP_OUT, FileAccess.WRITE)
	m.store_string(JSON.stringify(map))
	m.close()
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var stretches: Array[PackedFloat32Array] = []
	var floats := 0
	for side: float in [-1.0, 1.0]:
		for start in range(0, path.size(), STRETCH):
			var out := PackedFloat32Array()
			for i in range(start, mini(start + STRETCH, path.size())):
				_segment(path, i, side, rng, out)
			stretches.append(out)
			floats += out.size()
	var f := FileAccess.open_compressed(OUT, FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
	f.store_32(stretches.size())
	for s in stretches:
		f.store_32(s.size())
		f.store_buffer(s.to_byte_array())
	f.close()
	print("grass.bin: %d stretches, %d tufts" % [stretches.size(), int(floats / 3.0)])
	get_tree().quit()


func _segment(path: Array[Vector3], i: int, side: float, rng: RandomNumberGenerator, out: PackedFloat32Array) -> void:
	var a := path[i]
	var d := path[(i + 1) % path.size()] - a
	var flat := Vector3(d.x, 0.0, d.z)
	var right := flat.normalized().cross(Vector3.UP)
	for band: Array in BANDS:
		for k in roundi(flat.length() * (band[1] - band[0]) * band[2]):
			var off := rng.randf_range(band[0], band[1])
			var pos := a + d * rng.randf() + right * side * off
			if _on_road(path, pos):
				continue
			var ray := PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 12.0, pos + Vector3.DOWN * 20.0, 1)
			var hit := get_world_3d().direct_space_state.intersect_ray(ray)
			if hit and (hit.collider as Node).is_in_group(&"Grass"):
				out.append_array([hit.position.x, hit.position.y, hit.position.z])


func _on_road(path: Array[Vector3], pos: Vector3) -> bool:
	for j in range(0, path.size(), 3):
		if Vector2(path[j].x - pos.x, path[j].z - pos.z).length_squared() < 28.0:
			return true
	return false
