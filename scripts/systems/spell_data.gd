class_name SpellData
extends Resource
## One spell: cost, timing, power and what it looks like. Saved as .tres so values
## can be tuned in the Inspector without touching code.
##
## A cast runs in two phases:
##   cast     -> power gathers in the hand; a blow taken now spoils it (no mana lost)
##   recovery -> the spell is out and paid for; the hero gets his balance back

@export var id: StringName = &"spell"
## Shown to the player (Turkish).
@export var display_name: String = ""
## Scene that does the work. Its root needs launch(caster, spell, origin, direction).
@export var effect: PackedScene

@export_group("Cost and timing (seconds)")
@export var mana_cost: float = 40.0
@export var cast_time: float = 0.55
@export var recovery_time: float = 0.45
## Seconds into recovery before a dodge roll may cut it short.
@export var dodge_cancel_time: float = 0.2

@export_group("Damage")
@export var damage: float = 30.0
## How hard it shakes the target's balance (a bandit has 40).
@export var poise_damage: float = 30.0
## Horizontal push given to the target (m/s).
@export var knockback_force: float = 5.0

@export_group("Reach")
## How far from the hero it goes (metres).
@export var reach: float = 7.0
## Full opening angle of the fan.
@export_range(1.0, 180.0) var angle_degrees: float = 70.0
## How fast it travels outwards (m/s).
@export var speed: float = 11.0

@export_group("Feel")
## Shown on whoever is hit instead of his own effect (no blood from fire).
@export var impact_effect: PackedScene
@export var hit_stop_time: float = 0.05
## Camera shake strength on release.
@export var camera_shake: float = 2.5
## How far the body is thrown forward by the release (degrees).
@export var body_thrust_degrees: float = 13.0
## Sword held out of the way in the other hand (pivot rotation, degrees).
@export var sword_pose: Vector3 = Vector3(18.0, 0.0, -38.0)
