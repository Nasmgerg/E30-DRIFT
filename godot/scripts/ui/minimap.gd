class_name Minimap
extends Control
## The whole loop as a line, north (the direction of the start) up, with a red triangle
## for the car, the start line and the next checkpoint. The line comes from
## data/track_path.json, which tools/bake_grass.gd writes from the track's centreline.

const DATA := "res://data/track_path.json"
const LINE := Color(1.0, 0.93, 0.82, 0.95)
const SHADE := Color(0.07, 0.03, 0.07, 0.55)
const CAR := Color(0.95, 0.13, 0.12)
const NEXT := Color(1.0, 0.72, 0.25)
const MARGIN := 14.0

var car: Vehicle
var race: RaceManager

var _path := PackedVector2Array()   # on the map (px), closed
var _scale := 1.0
var _offset := Vector2.ZERO
var _line: Control


func _init(vehicle: Vehicle, race_manager: RaceManager, height: float) -> void:
	car = vehicle
	race = race_manager
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var world := PackedVector2Array()
	for p: Array in JSON.parse_string(FileAccess.get_file_as_string(DATA)):
		world.append(Vector2(p[0], p[1]))
	var box := Rect2(world[0], Vector2.ZERO)
	for p in world:
		box = box.expand(p)
	_scale = (height - 2.0 * MARGIN) / box.size.y
	_offset = Vector2(MARGIN, MARGIN) - box.position * _scale
	custom_minimum_size = box.size * _scale + Vector2(MARGIN, MARGIN) * 2.0
	size = custom_minimum_size
	for p in world:
		_path.append(p * _scale + _offset)
	_path.append(_path[0])


func _ready() -> void:
	_line = Control.new()   # drawn once, below the moving marks
	_line.show_behind_parent = true
	_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_line.draw.connect(_draw_line)
	add_child(_line)


func _process(_delta: float) -> void:
	queue_redraw()


func to_map(world: Vector3) -> Vector2:
	return Vector2(world.x, world.z) * _scale + _offset


func _draw_line() -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.07, 0.03, 0.07, 0.34)
	sb.set_corner_radius_all(12)
	_line.draw_style_box(sb, Rect2(Vector2.ZERO, size))
	_line.draw_polyline(_path, SHADE, 7.0, true)
	_line.draw_polyline(_path, LINE, 3.0, true)
	var along := (_path[1] - _path[0]).normalized()
	_line.draw_line(_path[0] - along.orthogonal() * 6.0, _path[0] + along.orthogonal() * 6.0, Color.WHITE, 3.0, true)


func _draw() -> void:
	if car == null:
		return
	if race and race.racing and race.next_index < race.checkpoints.size():
		var gate := to_map(race.checkpoints[race.next_index].global_position)
		draw_circle(gate, 5.0, SHADE, true, -1.0, true)
		draw_circle(gate, 3.5, NEXT, true, -1.0, true)
	var xf := car.get_global_transform_interpolated()
	var at := to_map(xf.origin)
	var ahead := Vector2(-xf.basis.z.x, -xf.basis.z.z).normalized()
	var side := ahead.orthogonal()
	var tri := PackedVector2Array([at + ahead * 11.0, at - ahead * 6.0 + side * 5.5, at - ahead * 6.0 - side * 5.5])
	draw_colored_polygon(tri, CAR)
	tri.append(tri[0])
	draw_polyline(tri, Color.WHITE, 1.5, true)
