@tool
extends BTCondition
## SUCCESS while the enemy knows about a living target.


func _generate_name() -> String:
	return "Has target"


func _tick(_delta: float) -> Status:
	return SUCCESS if (agent as Enemy).get_target() != null else FAILURE
