extends Node
## Global game state (autoload: GameState).
## Holds data that must survive scene changes: story flags, quests, current region.
## Per-character stats (health, stamina, mana) live in components, not here.

## Story flags, e.g. &"met_blacksmith": true, &"bandit_camp_cleared": true
var story_flags: Dictionary[StringName, Variant] = {}
## Quest states, e.g. &"find_family": &"active"
var quests: Dictionary[StringName, StringName] = {}
var current_region: StringName = &"village"
var is_paused: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS  # keep working while the tree is paused


func set_flag(flag: StringName, value: Variant = true) -> void:
	if story_flags.get(flag) == value:
		return
	story_flags[flag] = value
	Events.story_flag_changed.emit(flag, value)


func get_flag(flag: StringName, default: Variant = false) -> Variant:
	return story_flags.get(flag, default)


func has_flag(flag: StringName) -> bool:
	return bool(story_flags.get(flag, false))


func set_quest_state(quest_id: StringName, state: StringName) -> void:
	if quests.get(quest_id) == state:
		return
	quests[quest_id] = state
	Events.quest_updated.emit(quest_id, state)


func get_quest_state(quest_id: StringName) -> StringName:
	return quests.get(quest_id, &"inactive")


func set_paused(paused: bool) -> void:
	if is_paused == paused:
		return
	is_paused = paused
	get_tree().paused = paused
	Events.game_paused_changed.emit(paused)


func reset() -> void:
	story_flags.clear()
	quests.clear()
	current_region = &"village"
	set_paused(false)


## Snapshot for the save system (scripts/systems/).
func to_dict() -> Dictionary:
	return {
		"story_flags": story_flags.duplicate(true),
		"quests": quests.duplicate(true),
		"current_region": current_region,
	}


func from_dict(data: Dictionary) -> void:
	story_flags.assign(data.get("story_flags", {}))
	quests.assign(data.get("quests", {}))
	current_region = data.get("current_region", &"village")
