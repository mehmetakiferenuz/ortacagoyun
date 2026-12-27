class_name OneShotEffect
extends Node3D
## Plays every particle emitter under it once, then frees itself.
## Used for impact effects (straw chips, sword sparks).

## Seconds before the node is removed (should exceed the longest particle life).
@export var lifetime: float = 1.0
## Seconds for any OmniLight3D flash under this node to fade out.
@export var flash_time: float = 0.12


func _ready() -> void:
	for child: Node in find_children("*", "CPUParticles3D", true, false):
		var particles: CPUParticles3D = child as CPUParticles3D
		particles.one_shot = true
		particles.restart()
	# Impact flashes die out fast.
	for child: Node in find_children("*", "OmniLight3D", true, false):
		var light: OmniLight3D = child as OmniLight3D
		create_tween().tween_property(light, ^"light_energy", 0.0, flash_time)
	get_tree().create_timer(lifetime, false).timeout.connect(queue_free)
