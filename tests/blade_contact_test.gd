extends SceneTree
## Checks that damage follows the visible blade:
##   - every attack hits a dummy in reach, at the moment the blade touches it
##   - the blade never sinks into the dummy (stops at its surface)
##   - nothing is hit that the blade did not touch (out of reach, off to the side)
##   - the resting sword lifts instead of poking into a dummy the hero stands next to
## Run:
##   godot --headless --path . --script res://tests/blade_contact_test.gd
## Objects are left untyped on purpose: --script compiles before autoloads exist.

@warning_ignore_start("untyped_declaration", "unsafe_method_access", "unsafe_property_access")

const DUMMY_RADIUS: float = 0.4
## The blade is a 6 cm capsule around its centre line; the visible edge may touch
## the surface but its centre line must stay this far out (2 cm tolerance).
const MIN_CLEARANCE: float = 0.06 - 0.02

var main
var player
var combat
var hitbox
var dummy
var fails: int = 0


func _initialize() -> void:
	main = load("res://scenes/world/main.tscn").instantiate()
	root.add_child(main)
	_run()


func check(name: String, ok: bool, info: String = "") -> void:
	if not ok:
		fails += 1
	print(("PASS " if ok else "FAIL ") + name + "  " + info)


func frames(n: int) -> void:
	for i in n:
		await physics_frame


## Distance from point p to the dummy's capsule core segment (minus nothing):
## the dummy surface is at DUMMY_RADIUS from this segment.
func core_distance(p: Vector3) -> float:
	var base: Vector3 = dummy.global_position
	var a: Vector3 = base + Vector3(0, DUMMY_RADIUS, 0)
	var b: Vector3 = base + Vector3(0, 1.8 - DUMMY_RADIUS, 0)
	var ab: Vector3 = b - a
	var t: float = clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
	return p.distance_to(a + ab * t)


## How far the blade's centre line is from the dummy's surface (negative = inside).
func blade_clearance() -> float:
	var seg: PackedVector3Array = hitbox.get_blade_segment()
	var best: float = INF
	for i in 41:
		var p: Vector3 = seg[0].lerp(seg[1], float(i) / 40.0)
		best = minf(best, core_distance(p) - DUMMY_RADIUS)
	return best


func setup(distance: float, side: float) -> void:
	# Freeze the other dummies far away so only one can be hit.
	for other in main.get_node("Dummies").get_children():
		if other != dummy:
			other.global_position = Vector3(30 + randf() * 5.0, 0, 30)
	combat.cancel_attack()
	player.global_position = Vector3(0, 0, 0)
	player.velocity = Vector3.ZERO
	player.visual.rotation.y = 0.0
	player.knockback.clear()
	player.stamina.current_stamina = player.stamina.max_stamina
	dummy.health.max_health = 1000.0
	dummy.health.revive()
	dummy.global_position = Vector3(side, 0, -distance)
	dummy.velocity = Vector3.ZERO
	dummy.knockback.clear()
	Engine.time_scale = 1.0
	await frames(30)


## Swings `attack` once. Returns {hit, clearance_at_hit, min_clearance, frames_to_hit, active_frames}.
func swing(attack) -> Dictionary:
	var result: Dictionary = {"hit": false, "clearance_at_hit": INF, "min_clearance": INF,
			"frames_to_hit": -1, "contact_height": 0.0}
	var hp: float = dummy.health.current_health
	var got_hit: Array = [false]
	var on_hit = func(_t, hit) -> void:
		if not got_hit[0]:
			got_hit[0] = true
			result["contact_height"] = hit.contact_point.y
	# Connected after PlayerCombat, so the sword is already posed at the contact.
	var on_stop = func(_rot, _point) -> void:
		result["clearance_at_hit"] = blade_clearance()
	combat.attack_hit.connect(on_hit)
	hitbox.blade_stopped.connect(on_stop)
	combat._start_attack(attack)
	var active_frames: int = 0
	var S = combat.State
	for i in 240:
		await physics_frame
		if combat.state == S.ACTIVE:
			active_frames += 1
		if combat.state == S.ACTIVE or combat.state == S.RECOVERY:
			var c: float = blade_clearance()
			if c < result["min_clearance"]:
				result["min_clearance"] = c
				result["worst_at"] = "%s f%d t=%.2f rot=%s" % [S.keys()[combat.state], i, combat._state_time, player.get_node("%SwordPivot").rotation_degrees]
		if got_hit[0] and result["frames_to_hit"] < 0:
			result["frames_to_hit"] = active_frames
		if combat.state == S.IDLE:
			break
	combat.attack_hit.disconnect(on_hit)
	hitbox.blade_stopped.disconnect(on_stop)
	result["hit"] = dummy.health.current_health < hp
	return result


func _run() -> void:
	await frames(20)
	player = main.get_node("Player")
	combat = player.combat
	hitbox = player.get_node("%Hitbox")
	dummy = main.get_node("Dummies/TrainingDummy")
	var attacks: Array = [combat.light_combo[0], combat.light_combo[1], combat.light_combo[2],
			combat.heavy_attack, combat.sprint_attack, combat.counter_attack, combat.finisher_attack,
			combat.light_combo[0].held_version]

	# --- In reach: hit, at the surface, never inside ---------------------------
	for attack in attacks:
		for distance in [1.2, 1.7, 2.1]:
			await setup(distance, 0.0)
			var r: Dictionary = await swing(attack)
			var name: String = "%s_at_%.1fm" % [attack.id, distance]
			check(name + "_hits", r["hit"], "")
			check(name + "_hit_when_blade_touches", r["clearance_at_hit"] < 0.12 and r["clearance_at_hit"] > -0.03,
					"centre line %.3f m from surface at the hit" % r["clearance_at_hit"])
			check(name + "_blade_never_inside", r["min_clearance"] >= MIN_CLEARANCE,
					"closest %.3f m (%s)" % [r["min_clearance"], r.get("worst_at", "")])
			check(name + "_hit_on_the_body", r["contact_height"] > 0.2 and r["contact_height"] < 1.85,
					"contact y=%.2f" % r["contact_height"])

	# Light cuts land part-way through the swing, not the moment it starts.
	await setup(1.7, 0.0)
	var light: Dictionary = await swing(combat.light_combo[0])
	check("light_hit_lands_mid_swing", light["frames_to_hit"] >= 3, "active frames before hit=%d" % light["frames_to_hit"])

	# --- Combo: the sword is pulled out before the next windup, not dragged through --
	for distance in [1.3, 1.7, 2.1]:
		await setup(distance, 0.0)
		var hp: float = dummy.health.current_health
		var closest: float = INF
		var worst: String = ""
		for i in 110:
			if i % 6 == 0 and i < 60:
				combat.request_attack(&"light")
			await physics_frame
			var c: float = blade_clearance()
			if c < closest:
				closest = c
				worst = "%s %s" % [combat.State.keys()[combat.state], combat.current_attack.id if combat.current_attack else &""]
		check("combo_at_%.1fm_hits_more_than_once" % distance, hp - dummy.health.current_health > 20.0)
		check("combo_at_%.1fm_never_inside" % distance, closest >= MIN_CLEARANCE, "closest %.3f m (%s)" % [closest, worst])

	# --- Out of reach: no damage ------------------------------------------------
	for attack in attacks:
		# The running attack carries the hero a long way forward.
		await setup(5.0 if attack == combat.sprint_attack else 3.6, 0.0)
		var far: Dictionary = await swing(attack)
		check("%s_misses_out_of_reach" % attack.id, not far["hit"], "")

	# Overhead blows come down on the centre line: a dummy well off to the side is
	# not hit, but one in front of the shoulder still is.
	await setup(1.6, 1.3)
	var side: Dictionary = await swing(combat.heavy_attack)
	check("heavy_misses_dummy_beside", not side["hit"], "")
	await setup(1.6, 0.25)
	var near_side: Dictionary = await swing(combat.heavy_attack)
	check("heavy_hits_slightly_off_centre", near_side["hit"], "")

	# --- Standing right next to a dummy: the resting blade lifts clear ----------
	await setup(0.95, 0.35)
	await frames(30)
	var idle_clear: float = blade_clearance()
	check("rest_sword_lifts_clear", idle_clear >= MIN_CLEARANCE and combat.get_rest_lift() > 0.0,
			"clearance=%.3f lift=%.0f" % [idle_clear, combat.get_rest_lift()])
	await setup(5.0, 0.0)
	await frames(40)
	check("rest_sword_lowers_again", combat.get_rest_lift() < 0.5, "lift=%.1f" % combat.get_rest_lift())

	print("RESULT: %s (%d failed)" % ["OK" if fails == 0 else "FAILED", fails])
	quit(1 if fails > 0 else 0)
