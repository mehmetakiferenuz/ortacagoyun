extends Node
## Global hit-stop (autoload: HitStop).
## Slows the whole game for a few real-time milliseconds when a heavy blow lands,
## which sells the weight of the sword. Overlapping requests extend the freeze.

const FROZEN_TIME_SCALE: float = 0.05

var _until_msec: int = 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func freeze(duration: float) -> void:
	if duration <= 0.0:
		return
	_until_msec = maxi(_until_msec, Time.get_ticks_msec() + int(duration * 1000.0))
	Engine.time_scale = FROZEN_TIME_SCALE


func is_frozen() -> bool:
	return _until_msec > 0


func _process(_delta: float) -> void:
	if _until_msec > 0 and Time.get_ticks_msec() >= _until_msec:
		_until_msec = 0
		Engine.time_scale = 1.0
