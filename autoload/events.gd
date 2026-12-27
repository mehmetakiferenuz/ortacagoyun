extends Node
## Global signal bus (autoload: Events).
## Systems that don't know each other talk through here instead of get_node chains.
## Usage: Events.player_died.emit()  /  Events.player_died.connect(_on_player_died)

@warning_ignore_start("unused_signal")

# --- Player ---
signal player_health_changed(current: float, maximum: float)
signal player_stamina_changed(current: float, maximum: float)
signal player_mana_changed(current: float, maximum: float)
signal player_died

# --- Combat ---
## Fired on every successful hit; used for hit-stop, camera shake, VFX and SFX.
signal hit_landed(attacker: Node3D, target: Node3D, damage: float)
signal enemy_killed(enemy: Node3D)
signal lock_on_target_changed(target: Node3D)  # null when lock-on is released
signal spell_cast(spell_id: StringName)
## The player asked for a spell without enough mana for it.
signal spell_denied(spell_id: StringName)

# --- Story / quests ---
signal story_flag_changed(flag: StringName, value: Variant)
signal quest_updated(quest_id: StringName, state: StringName)

# --- Dialogue / UI ---
signal dialogue_started(timeline: String)
signal dialogue_ended(timeline: String)
signal game_paused_changed(paused: bool)
signal notification_requested(text: String)  # player-facing text, Turkish

@warning_ignore_restore("unused_signal")
