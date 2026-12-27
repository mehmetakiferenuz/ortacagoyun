class_name AttackData
extends Resource
## One sword attack: timing, cost, damage and feel. Saved as .tres so values
## can be tuned in the Inspector without touching code.
##
## An attack runs in three phases:
##   windup   -> slow lift of the sword, can still turn a little
##   active   -> the hitbox is live, the blade sweeps through its arc
##   recovery -> the sword returns; the next combo hit can be queued here

@export var id: StringName = &"attack"

## The great blow against a reeling enemy: the hero steps to the right distance by
## himself, and the enemy cannot recover before it lands.
@export var is_finisher: bool = false

## The blade goes on after a hit: whoever it meets is thrown out of its way, and it
## waits against him until the path is clear. It never passes through anyone.
@export var cleaves: bool = false
## Attack this one turns into when the button is still held at the top of the windup.
@export var held_version: AttackData

@export_group("Timing (seconds)")
@export var windup_time: float = 0.3
@export var active_time: float = 0.12
@export var recovery_time: float = 0.4
## Seconds into recovery after which a queued attack chains into the next one.
@export var combo_window_start: float = 0.08

@export_group("Cost and damage")
@export var stamina_cost: float = 15.0
@export var damage: float = 20.0
## How hard the blow shakes the target's balance, separate from damage. Enemies
## stagger when their poise runs out; an armored swing shrugs off small values.
@export var poise_damage: float = 15.0
## Horizontal push given to the target (m/s).
@export var knockback_force: float = 3.0

@export_group("Weight")
## Blows with poise_damage up to this do not interrupt the swing once it is
## under way (they still hurt). 0 = any blow stops it.
@export var armor: float = 0.0
## Portion of the windup that is still open to interruption, 0..1.
@export_range(0.0, 1.0) var armor_start_ratio: float = 0.5
## Seconds into recovery before a dodge roll may cut it short.
@export var dodge_cancel_time: float = 0.12

@export_group("Movement")
## Forward step speed (m/s) during the end of windup and the active phase.
@export var lunge_speed: float = 2.0
## Portion of windup (from its end) that already steps forward, 0..1.
@export_range(0.0, 1.0) var lunge_start_ratio: float = 0.4

@export_group("Charging (hold the button)")
## Holding the button at the top of the windup charges the blow.
@export var chargeable: bool = false
## Longest the hero can hold the charge (seconds); it releases by itself after.
@export var max_charge_time: float = 0.8
## Damage and knockback multiplier at full charge.
@export var charge_power_multiplier: float = 1.6

@export_group("Hit area (relative to the character, facing -Z)")
@export var hitbox_size: Vector3 = Vector3(2.4, 1.6, 1.8)
@export var hitbox_offset: Vector3 = Vector3(0.0, 1.1, -1.2)

@export_group("Feel")
## Real-time freeze when the hit connects.
@export var hit_stop_time: float = 0.06
## Camera shake strength (Phantom Camera noise amplitude).
@export var camera_shake: float = 2.0

@export_group("Sword pose (pivot rotation, degrees)")
@export var windup_pose: Vector3 = Vector3(-80.0, -110.0, 0.0)
@export var strike_pose: Vector3 = Vector3(-80.0, 100.0, 0.0)


func get_total_time() -> float:
	return windup_time + active_time + recovery_time
