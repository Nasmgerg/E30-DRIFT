extends Node3D
## Keeps a brake caliper on the wheel's suspension travel.
## The caliper is a child of the wheel ray, so it steers with the wheel,
## but it copies only the wheel node's position, so it does not spin.

@export var wheel: Node3D

func _process(_delta: float) -> void:
	if wheel:
		position = wheel.position
