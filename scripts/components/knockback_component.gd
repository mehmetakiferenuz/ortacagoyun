class_name KnockbackComponent
extends Node
## Holds a sliding push velocity that fades out. The owning body adds
## `velocity` to its own horizontal velocity each physics frame.

## How fast the push fades (m/s per second).
@export var friction: float = 16.0
## 1 = normal, lower = heavier and harder to push.
@export var resistance: float = 1.0

var velocity: Vector3 = Vector3.ZERO


func apply(impulse: Vector3) -> void:
	velocity += Vector3(impulse.x, 0.0, impulse.z) * resistance


func clear() -> void:
	velocity = Vector3.ZERO


func _physics_process(delta: float) -> void:
	velocity = velocity.move_toward(Vector3.ZERO, friction * delta)
