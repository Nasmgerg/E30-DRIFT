extends Node3D
## Test scene logic for the rough track (F3.8): puts the car on SPAWN, reports
## checkpoint hits and lap times on screen, and resets the car with R
## (back to the last checkpoint passed). The real race logic comes in F5.

@export var car: RigidBody3D
@export var info_label: Label

var _checkpoints: Array[Node3D] = []
var _next := 0
var _last_passed: Node3D
var _lap_start := 0.0
var _best := INF


func _ready() -> void:
	for cp in get_tree().get_nodes_in_group(&"checkpoints"):
		_checkpoints.append(cp)
		var gate: Area3D = cp.get_node("Gate")
		gate.body_entered.connect(_on_gate.bind(cp))
	_checkpoints.sort_custom(func(a, b): return a.get_meta(&"checkpoint_index") < b.get_meta(&"checkpoint_index"))
	var spawns := get_tree().get_nodes_in_group(&"spawn")
	if spawns.size() > 0:
		_last_passed = spawns[0]
	_reset_car()
	_lap_start = Time.get_ticks_msec() / 1000.0
	_next = 1   # the car starts just behind CP_00, the start line counts at the end of the lap
	_update_label("")


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_R:
		_reset_car()


func _reset_car() -> void:
	if car == null or _last_passed == null:
		return
	var xf := _last_passed.global_transform
	if _last_passed.is_in_group(&"checkpoints"):
		xf.origin += Vector3.DOWN * 1.9   # gates sit 2.5 m above the road, the car goes 0.6 m above it
	car.global_transform = Transform3D(xf.basis.orthonormalized(), xf.origin)
	car.linear_velocity = Vector3.ZERO
	car.angular_velocity = Vector3.ZERO
	car.reset_physics_interpolation()


func _on_gate(body: Node3D, cp: Node3D) -> void:
	if body != car or _checkpoints.is_empty():
		return
	var idx: int = cp.get_meta(&"checkpoint_index")
	if idx != _next % _checkpoints.size():
		return
	_last_passed = cp
	var now := Time.get_ticks_msec() / 1000.0
	if idx == 0:
		var lap := now - _lap_start
		_best = minf(_best, lap)
		_lap_start = now
		_update_label("Lap: %.2f s" % lap)
	else:
		_update_label("CP %02d" % idx)
	_next = idx + 1


func _update_label(last_event: String) -> void:
	if info_label:
		var best := "-" if _best == INF else "%.2f s" % _best
		info_label.text = "Next checkpoint: %02d / %d   Best lap: %s\n%s\nR = reset to last checkpoint" % [
			_next % maxi(_checkpoints.size(), 1), _checkpoints.size(), best, last_event]
