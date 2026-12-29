extends SceneTree
## Checks the human models: the hands stay on the hilt whatever the sword does, the
## feet stay on the floor, the blade is exactly as long as the hit detection thinks,
## and a killed man's weapon ends up on the ground. Run:
##   godot --headless --path . --fixed-fps 60 --script res://tests/humanoid_test.gd
## Objects are left untyped on purpose: --script compiles before autoloads exist.

@warning_ignore_start("untyped_declaration", "unsafe_method_access", "unsafe_property_access")

const SPOT: Vector3 = Vector3(8, 0, 8)

var main
var player
var bandit
var fails: int = 0


## Collects how far the hands and feet of one character are from where they belong.
class Watch:
	var rig
	var skeleton
	var right: float = 0.0
	var left: float = 0.0
	var lowest_foot: float = 9.0
	var highest_low_foot: float = -9.0

	func _init(character) -> void:
		rig = character.find_children("HumanoidRig", "", true, false)[0]
		skeleton = rig.get_skeleton()
		rig.modification_processed.connect(_measure)

	func clear() -> void:
		right = 0.0
		left = 0.0
		lowest_foot = 9.0
		highest_low_foot = -9.0

	func _spot(bone: String) -> Vector3:
		return skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone("mixamorig_" + bone)).origin

	## Distance from the root of the middle finger to the middle line of the grip.
	func _gap(side: String) -> float:
		var local: Vector3 = rig.weapon.global_transform.affine_inverse() * _spot(side + "HandMiddle1")
		return Vector2(local.x, local.z).length()

	func _measure() -> void:
		right = maxf(right, _gap("Right"))
		left = maxf(left, _gap("Left"))
		var floor_height: float = rig.ground.global_position.y
		var low: float = minf(_spot("LeftToeBase").y, _spot("RightToeBase").y) - floor_height
		lowest_foot = minf(lowest_foot, low)
		highest_low_foot = maxf(highest_low_foot, low)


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


func hold(action: StringName, pressed: bool) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = pressed
	Input.parse_input_event(ev)


func check_hands(name: String, watch: Watch, both: bool) -> void:
	check(name + "_right_hand_on_hilt", watch.right < 0.08, "gap=%.3f" % watch.right)
	if both:
		check(name + "_left_hand_on_hilt", watch.left < 0.08, "gap=%.3f" % watch.left)


func check_feet(name: String, watch: Watch, can_fly: bool = false) -> void:
	check(name + "_feet_not_in_floor", watch.lowest_foot > -0.03, "lowest=%.3f" % watch.lowest_foot)
	check(name + "_feet_reach_floor", watch.highest_low_foot < (0.20 if can_fly else 0.08), "highest=%.3f" % watch.highest_low_foot)


## The mesh and the hitbox have to agree on where the blade starts and ends.
func check_blade(name: String, mesh, hitbox) -> void:
	var box: AABB = mesh.get_aabb()
	check(name + "_blade_matches_hitbox", absf(box.end.y - hitbox.blade_end) < 0.03 and box.position.y < hitbox.blade_start + 0.03,
			"mesh=%.2f..%.2f hitbox=%.2f..%.2f" % [box.position.y, box.end.y, hitbox.blade_start, hitbox.blade_end])


func _run() -> void:
	await frames(30)
	player = main.get_node("Player")
	bandit = main.get_node("Enemies/Bandit")
	bandit.brain.active = false
	player.global_position = SPOT
	check_blade("hero", player.combat.sword_mesh, player.get_node("%Hitbox"))
	check_blade("bandit", bandit.combat.blade_mesh, bandit.get_node("%Hitbox"))

	var hero: Watch = Watch.new(player)
	var thief: Watch = Watch.new(bandit)
	await frames(60)
	hero.clear()
	thief.clear()
	await frames(20)
	check_hands("hero_standing", hero, true)
	check_feet("hero_standing", hero)
	check_hands("bandit_standing", thief, false)
	check_feet("bandit_standing", thief)

	hold(&"move_forward", true)
	await frames(30)
	hero.clear()
	await frames(60)
	check_hands("hero_walking", hero, true)
	check_feet("hero_walking", hero, true)
	hold(&"sprint", true)
	await frames(30)
	hero.clear()
	await frames(40)
	check_hands("hero_running", hero, true)
	check_feet("hero_running", hero, true)
	hold(&"sprint", false)
	hold(&"move_forward", false)
	await frames(60)

	for attack: StringName in [&"light", &"heavy"]:
		hero.clear()
		player.combat.request_attack(attack)
		await frames(70)
		check_hands("hero_" + attack, hero, false)

	bandit.respawn_delay = 0.2
	bandit.corpse_time = 1.5
	var held: Vector3 = bandit.combat.weapon_pivot.position
	bandit.health.take_damage(999.0)
	await frames(60)
	var height: float = bandit.combat.weapon_pivot.global_position.y - bandit.global_position.y
	var tilt: float = absf(bandit.combat.weapon_pivot.global_basis.y.y)
	check("dead_mans_weapon_lies_on_floor", absf(height) < 0.12 and tilt < 0.1, "height=%.2f tilt=%.2f" % [height, tilt])
	await frames(90)
	check("respawned_with_weapon_in_hand", not bandit.health.is_dead() and bandit.combat.weapon_pivot.position.is_equal_approx(held))
	print("RESULT: %s (%d failed)" % ["OK" if fails == 0 else "FAILED", fails])
	quit(1 if fails > 0 else 0)
