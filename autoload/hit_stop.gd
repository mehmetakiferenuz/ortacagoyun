extends Node
## Global hit-stop (autoload: HitStop).
## Slows the whole game for a few milliseconds when a blow lands, which sells
## the weight of the sword. Overlapping requests extend the freeze.
## Time is counted in unscaled seconds, so it also works when recording with
## Godot's Movie Maker (fixed FPS).

const FROZEN_TIME_SCALE: float = 0.05

var _remaining: float = 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func freeze(duration: float) -> void:
	if duration <= 0.0:
		return
	_remaining = maxf(_remaining, duration)
	Engine.time_scale = FROZEN_TIME_SCALE


func is_frozen() -> bool:
	return _remaining > 0.0


func _process(delta: float) -> void:
	if _remaining <= 0.0:
		return
	# `delta` is scaled by Engine.time_scale; undo that to count real seconds.
	_remaining -= delta / maxf(Engine.time_scale, 0.0001)
	if _remaining <= 0.0:
		_remaining = 0.0
		Engine.time_scale = 1.0
