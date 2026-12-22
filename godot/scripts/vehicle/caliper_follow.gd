extends Node3D
## Keeps a brake caliper on the wheel's suspension travel.
## The caliper is a child of the wheel ray, so it steers with the wheel,
## but it copies only the wheel node's position, so it does not spin.

@export var wheel: Node3D

# In the physics step, like the wheel itself, so the engine smooths both the same way.
func _physics_process(_delta: float) -> void:
	if wheel:
		position = wheel.position
