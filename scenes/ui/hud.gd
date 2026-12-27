extends Control
## Minimal health / stamina / mana HUD. Listens to the Events bus only.

## How long "not enough mana" stays on screen (seconds).
@export var mana_warning_time: float = 1.0

var _mana_warning_tween: Tween = null

@onready var health_bar: ProgressBar = %HealthBar
@onready var stamina_bar: ProgressBar = %StaminaBar
@onready var mana_bar: ProgressBar = %ManaBar
@onready var mana_warning: Label = %ManaWarning
@onready var lock_on_label: Label = %LockOnLabel
@onready var death_screen: Control = %DeathScreen


func _ready() -> void:
	Events.player_health_changed.connect(_on_health_changed)
	Events.player_stamina_changed.connect(_on_stamina_changed)
	Events.player_mana_changed.connect(_on_mana_changed)
	Events.spell_denied.connect(_on_spell_denied)
	Events.lock_on_target_changed.connect(_on_lock_on_target_changed)
	Events.player_died.connect(_on_player_died)
	lock_on_label.visible = false
	death_screen.visible = false
	mana_warning.modulate.a = 0.0


func _on_health_changed(current: float, maximum: float) -> void:
	health_bar.max_value = maximum
	health_bar.value = current


func _on_stamina_changed(current: float, maximum: float) -> void:
	stamina_bar.max_value = maximum
	stamina_bar.value = current


func _on_mana_changed(current: float, maximum: float) -> void:
	mana_bar.max_value = maximum
	mana_bar.value = current


func _on_spell_denied(_spell_id: StringName) -> void:
	if _mana_warning_tween != null and _mana_warning_tween.is_valid():
		_mana_warning_tween.kill()
	mana_warning.modulate.a = 1.0
	_mana_warning_tween = create_tween()
	_mana_warning_tween.tween_interval(mana_warning_time * 0.5)
	_mana_warning_tween.tween_property(mana_warning, ^"modulate:a", 0.0, mana_warning_time * 0.5)


func _on_lock_on_target_changed(target: Node3D) -> void:
	lock_on_label.visible = target != null


func _on_player_died() -> void:
	death_screen.visible = true
	death_screen.modulate.a = 0.0
	create_tween().tween_property(death_screen, ^"modulate:a", 1.0, 1.2)
