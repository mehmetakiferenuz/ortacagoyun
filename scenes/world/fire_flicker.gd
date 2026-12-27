extends OmniLight3D
## Makes a fire's light waver.

@export var flicker_amount: float = 0.35
@export var flicker_speed: float = 5.0

var _base_energy: float = 1.0
var _time: float = 0.0
var _noise: FastNoiseLite = FastNoiseLite.new()


func _ready() -> void:
	_base_energy = light_energy
	_noise.frequency = 0.35
	_noise.seed = randi()


func _process(delta: float) -> void:
	_time += delta * flicker_speed
	light_energy = _base_energy * (1.0 + _noise.get_noise_1d(_time) * flicker_amount * 2.0)
