@tool
extends EnemyAction
## RUNNING while the enemy cannot act (flinch, stagger, weapon thrown back).
## First in the tree, so being hurt interrupts whatever he was doing.


func _generate_name() -> String:
	return "Wait while stunned"


func _tick(_delta: float) -> Status:
	return RUNNING if enemy.combat.is_stunned() else FAILURE
