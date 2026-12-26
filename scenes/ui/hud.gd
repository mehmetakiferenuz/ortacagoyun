extends Control
## Minimal health / stamina HUD. Listens to the Events bus only.

@onready var health_bar: ProgressBar = %HealthBar
@onready var stamina_bar: ProgressBar = %StaminaBar
@onready var lock_on_label: Label = %LockOnLabel
@onready var death_screen: Control = %DeathScreen


func _ready() -> void:
	Events.player_health_changed.connect(_on_health_changed)
	Events.player_stamina_changed.connect(_on_stamina_changed)
	Events.lock_on_target_changed.connect(_on_lock_on_target_changed)
	Events.player_died.connect(_on_player_died)
	lock_on_label.visible = false
	death_screen.visible = false


func _on_health_changed(current: float, maximum: float) -> void:
	health_bar.max_value = maximum
	health_bar.value = current


func _on_stamina_changed(current: float, maximum: float) -> void:
	stamina_bar.max_value = maximum
	stamina_bar.value = current


func _on_lock_on_target_changed(target: Node3D) -> void:
	lock_on_label.visible = target != null


func _on_player_died() -> void:
	death_screen.visible = true
	death_screen.modulate.a = 0.0
	create_tween().tween_property(death_screen, ^"modulate:a", 1.0, 1.2)
