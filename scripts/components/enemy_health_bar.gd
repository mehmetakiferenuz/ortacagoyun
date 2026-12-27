class_name EnemyHealthBar
extends MeshInstance3D
## Small bar above an enemy's head. Hidden until he is hurt or locked on, and
## hidden again when he dies. The pale part shows how much the last blows took.

@export var health: HealthComponent
## Seconds the bar stays visible after the last hit.
@export var show_time: float = 5.0
## How fast the pale part catches up (share of the bar per second).
@export var trail_speed: float = 0.5

var _material: ShaderMaterial = null
var _visible_left: float = 0.0
var _locked_on: bool = false
var _fill: float = 1.0
var _trail: float = 1.0


func _ready() -> void:
	_material = (get_active_material(0) as ShaderMaterial).duplicate()
	material_override = _material
	visible = false
	health.health_changed.connect(_on_health_changed)
	health.damaged.connect(_on_damaged)
	Events.lock_on_target_changed.connect(_on_lock_on_target_changed)


func _process(delta: float) -> void:
	_visible_left = maxf(_visible_left - delta, 0.0)
	visible = not health.is_dead() and (_locked_on or _visible_left > 0.0)
	_trail = maxf(move_toward(_trail, _fill, trail_speed * delta), _fill)
	_material.set_shader_parameter(&"fill", _fill)
	_material.set_shader_parameter(&"trail", _trail)


func _on_health_changed(_current: float, _maximum: float) -> void:
	_fill = health.get_ratio()


func _on_damaged(_amount: float) -> void:
	_visible_left = show_time


func _on_lock_on_target_changed(target: Node3D) -> void:
	_locked_on = target != null and target == owner
