extends SceneTree
## Checks fighting several bandits: the wide sweep (held light attack) hits everyone
## in reach without passing through anyone, and never more than two attack at once. Run:
##   godot --headless --path . --fixed-fps 60 --script res://tests/crowd_test.gd
## Objects are left untyped on purpose: --script compiles before autoloads exist.

@warning_ignore_start("untyped_declaration", "unsafe_method_access", "unsafe_property_access")

const SPOT: Vector3 = Vector3(8, 0, 10)

var main
var player
var hero
var band: Array = []
var fails: int = 0


func _initialize() -> void:
	seed(7)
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


func wait_until(condition: Callable, max_frames: int = 240) -> bool:
	for i in max_frames:
		if condition.call():
			return true
		await physics_frame
	return false


func tap(action: StringName) -> void:
	for pressed: bool in [true, false]:
		var ev := InputEventAction.new()
		ev.action = action
		ev.pressed = pressed
		Input.parse_input_event(ev)
		await physics_frame


## The hero looks along +Z; each bandit stands at (angle, distance) from him, 0 = straight ahead.
func place(spots: Array, thinking: bool = false) -> void:
	await wait_until(func(): return hero.state == hero.State.IDLE and not player.is_dodging() and not player.is_recovering())
	Engine.time_scale = 1.0
	player.global_position = SPOT
	player.velocity = Vector3.ZERO
	player.knockback.clear()
	player.visual.rotation.y = PI
	player.stamina.current_stamina = player.stamina.max_stamina
	player.health.revive()
	for i in band.size():
		var bandit = band[i]
		var spot: Vector3 = Vector3(-22 + i * 3.0, 0, 21)
		if i < spots.size():
			spot = SPOT + Vector3(0, 0, spots[i][1]).rotated(Vector3.UP, deg_to_rad(spots[i][0]))
		if bandit.health.is_dead():
			bandit.body_motion.stand_up()
			bandit.add_to_group(&"lock_on_target")
		bandit.health.revive()
		bandit._set_alive(true)
		bandit.brain.active = false
		bandit.perception.set_physics_process(false)
		bandit.needs_space = false
		bandit.combat.reset()
		bandit.global_position = spot
		bandit.velocity = Vector3.ZERO
		bandit.knockback.clear()
		var look: Vector3 = SPOT - spot
		bandit.visual.rotation.y = atan2(-look.x, -look.z) - bandit.global_rotation.y
	await frames(4)
	if thinking:
		for i in spots.size():
			band[i].brain.active = true
			band[i].perception.set_physics_process(true)


func clearance(hitbox, body) -> float:
	var seg: PackedVector3Array = hitbox.get_blade_segment()
	var core: PackedVector3Array = body.get_node("%Hurtbox").get_core_segment()
	var radius: float = body.get_node("%Hurtbox").get_surface_radius()
	var best: float = INF
	for i in 41:
		var p: Vector3 = seg[0].lerp(seg[1], float(i) / 40.0)
		best = minf(best, p.distance_to(Geometry3D.get_closest_point_to_segment(p, core[0], core[1])) - radius)
	return best


## Holds the light button until the sweep has `charge` (0..1), lets go and follows the swing.
func sweep(count: int, charge: float) -> Dictionary:
	var r: Dictionary = {"hits": 0, "closest": INF, "worst": "", "active": 0, "stuck": false, "id": &""}
	var hp: Array = band.map(func(b): return b.health.current_health)
	Input.action_press(&"attack_light")
	hero.request_attack(&"light")
	await wait_until(func(): return hero.is_charging() and hero.get_charge_ratio() >= charge, 120)
	r["id"] = hero.current_attack.id if hero.current_attack != null else &"none"
	Input.action_release(&"attack_light")
	for i in 200:
		await physics_frame
		if hero.state == hero.State.ACTIVE:
			r["active"] += 1
		if hero._blade_in_target:
			r["stuck"] = true
		for b in count:
			var c: float = clearance(player.get_node("%Hitbox"), band[b])
			if c < r["closest"]:
				r["closest"] = c
				r["worst"] = "f%d %s bandit %d" % [i, hero.State.keys()[hero.state], b]
		if hero.state == hero.State.IDLE:
			break
	for b in count:
		if band[b].health.current_health < hp[b]:
			r["hits"] += 1
	return r


func _run() -> void:
	await frames(20)
	player = main.get_node("Player")
	hero = player.combat
	band = [main.get_node("Enemies/CampBandit1"), main.get_node("Enemies/CampBandit2"), main.get_node("Enemies/CampBandit3")]
	for b in band:
		b.corpse_time = 1000.0  # they get up when the test says so
	main.get_node("Enemies/Bandit").brain.active = false
	main.get_node("Enemies/Bandit").perception.set_physics_process(false)
	for dummy in main.get_node("Dummies").get_children():
		dummy.global_position = Vector3(-20, 0, 5)
	var S = hero.State

	# --- The button ----------------------------------------------------------------------
	await place([])
	await tap(&"attack_light")
	await wait_until(func(): return hero.state == S.ACTIVE, 60)
	check("click_is_a_plain_cut", hero.current_attack.id == &"light_1")
	await place([])
	Input.action_press(&"attack_light")
	hero.request_attack(&"light")
	await frames(20)  # a slow click, a little longer than the windup
	Input.action_release(&"attack_light")
	await wait_until(func(): return hero.state == S.ACTIVE, 60)
	check("slow_click_is_a_plain_cut", hero.current_attack.id == &"light_1")
	await place([])
	var held: Dictionary = await sweep(0, 0.3)
	check("holding_becomes_the_sweep", held["id"] == &"sweep")
	await place([])
	player.stamina.current_stamina = 20.0
	Input.action_press(&"attack_light")
	hero.request_attack(&"light")
	await wait_until(func(): return hero.state == S.ACTIVE, 90)
	check("too_tired_for_the_sweep", hero.current_attack.id == &"light_1")
	Input.action_release(&"attack_light")

	# --- One sweep, many bandits ---------------------------------------------------------------
	var line_ups: Dictionary = {
		"one": [[0, 1.6]],
		"two": [[-35, 1.6], [35, 1.7]],
		"three": [[-65, 1.6], [0, 1.6], [65, 1.6]],
		"three_close": [[-60, 1.1], [0, 1.1], [60, 1.1]],
		"three_far": [[-50, 1.8], [0, 1.9], [50, 1.8]],
	}
	for name: String in line_ups:
		for charge: float in [0.0, 0.95]:
			for frail: bool in [false, true]:
				await place(line_ups[name])
				if frail:
					for b in band:
						b.health.take_damage(119.0)
				var count: int = line_ups[name].size()
				var r: Dictionary = await sweep(count, charge)
				var label: String = "%s_%s%s" % [name, "full" if charge > 0.5 else "quick", "_killing" if frail else ""]
				check(label + "_hits_all", r["hits"] == count and not r["stuck"], str(r))
				check(label + "_never_cuts_through", r["closest"] > 0.015, "closest %.3f (%s)" % [r["closest"], r["worst"]])

	# Someone stands right behind him: the blade may get stuck, but never cuts through.
	await place([[0, 1.5], [0, 2.4], [8, 3.3]])
	var packed: Dictionary = await sweep(3, 0.5)
	check("packed_never_cuts_through", packed["hits"] >= 1 and packed["closest"] > 0.015, str(packed))

	# --- The camp warns each other -------------------------------------------------------------
	await place([[0, 9.0], [25, 10.0], [-25, 10.0]], true)
	for b in band:
		b.visual.rotation.y += PI  # none of them sees him
	await frames(5)
	check("nobody_has_noticed", band.all(func(b): return b.get_target() == null))
	band[0].perception.alert(player)
	await frames(2)
	check("one_warns_all", band.all(func(b): return b.get_target() == player))

	# --- Turns, over a long fight against a hero who only stands there -----------------------------
	await place([[0, 6.0], [20, 6.5], [-20, 6.5]], true)
	player.health.max_health = 100000.0
	player.health.revive()
	for b in band:
		b.perception.alert(player)
	var most: int = 0
	var together: int = 0
	var rounds: Array = [0, 0, 0]
	var was_attacking: Array = [false, false, false]
	var last_start: int = -1000
	var shortest_gap: int = 100000
	var ally: float = INF
	var ally_frames: int = 0
	var hero_cut: float = INF
	var waiting_distance: Array = []
	for i in 3600:
		await physics_frame
		var now: int = 0
		for b in 3:
			var attacking: bool = band[b].combat.is_attacking()
			if attacking:
				now += 1
				if not was_attacking[b]:
					rounds[b] += 1
					shortest_gap = mini(shortest_gap, i - last_start)
					last_start = i
			elif band[b].combat.is_idle() and i > 300 and not player.attack_turns.has_turn(band[b]):
				waiting_distance.append(band[b].distance_to(player.global_position))
			was_attacking[b] = attacking
			var blade = band[b].get_node("%Hitbox")
			hero_cut = minf(hero_cut, clearance(blade, player))
			if blade.is_active():
				for other in 3:
					if other != b:
						var c: float = clearance(blade, band[other])
						ally = minf(ally, c)
						ally_frames += int(c < 0.0)
		most = maxi(most, now)
		together += int(now == 2)
	waiting_distance.sort()
	check("never_more_than_two_attack", most == 2, "most %d, two at once for %d frames" % [most, together])
	check("everybody_gets_a_turn", rounds.min() >= 3, str(rounds))
	check("they_do_not_start_together", shortest_gap >= 20, "%d frames" % shortest_gap)
	check("the_others_keep_out", waiting_distance[waiting_distance.size() / 2] > 2.5,
			"median %.2f m" % waiting_distance[waiting_distance.size() / 2])
	check("their_blades_stay_out_of_the_hero", hero_cut > 0.0, "closest %.3f" % hero_cut)
	check("their_blades_stay_out_of_each_other", ally_frames == 0, "closest %.3f, %d frames" % [ally, ally_frames])

	# --- One of them falls: the others go on ----------------------------------------------------------
	band[0].health.take_damage(1000.0)
	var before: Array = rounds.duplicate()
	for i in 900:
		await physics_frame
		for b in [1, 2]:
			var attacking: bool = band[b].combat.is_attacking()
			if attacking and not was_attacking[b]:
				rounds[b] += 1
			was_attacking[b] = attacking
	check("the_others_go_on", rounds[1] > before[1] and rounds[2] > before[2], str([before, rounds]))

	print("RESULT: %s (%d failed)" % ["OK" if fails == 0 else "FAILED", fails])
	quit(1 if fails > 0 else 0)
