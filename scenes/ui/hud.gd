extends Control
## Minimal health / stamina HUD. Listens to the Events bus only.

@onready var health_bar: ProgressBar = %HealthBar
@onready var stamina_bar: ProgressBar = %StaminaBar
@onready var lock_on_label: Label = %LockOnLabel


func _ready() -> void:
	Events.player_health_changed.connect(_on_health_changed)
	Events.player_stamina_changed.connect(_on_stamina_changed)
	Events.lock_on_target_changed.connect(_on_lock_on_target_changed)
	lock_on_label.visible = false


func _on_health_changed(current: float, maximum: float) -> void:
	health_bar.max_value = maximum
	health_bar.value = current


func _on_stamina_changed(current: float, maximum: float) -> void:
	stamina_bar.max_value = maximum
	stamina_bar.value = current


func _on_lock_on_target_changed(target: Node3D) -> void:
	lock_on_label.visible = target != null
