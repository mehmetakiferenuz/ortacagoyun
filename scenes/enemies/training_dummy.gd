class_name TrainingDummy
extends StaticBody3D
## Placeholder target for testing lock-on (and later hits).
## Leaves the lock-on group when its health runs out.

@onready var health: HealthComponent = %HealthComponent


func _ready() -> void:
	add_to_group(LockOnComponent.TARGET_GROUP)
	health.died.connect(_on_died)


func _on_died() -> void:
	remove_from_group(LockOnComponent.TARGET_GROUP)
	Events.enemy_killed.emit(self)
	queue_free()
