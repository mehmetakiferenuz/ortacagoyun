extends SceneTree
## Records the finisher: once after a charged heavy blow, once after a timed
## block and its counter.
## Usage: godot --path . --write-movie /tmp/frames/f.png --fixed-fps 30 --script res://tools/record_finisher_demo.gd
@warning_ignore_start("untyped_declaration", "unsafe_method_access", "unsafe_property_access")
var main
var player
var bandit
var combat

func _initialize() -> void:
	seed(4)
	main = load("res://scenes/world/main.tscn").instantiate()
	root.add_child(main)
	_run()

func hold(a: StringName) -> void:
	var ev := InputEventAction.new(); ev.action = a; ev.pressed = true; Input.parse_input_event(ev)

func release(a: StringName) -> void:
	var ev := InputEventAction.new(); ev.action = a; ev.pressed = false; Input.parse_input_event(ev)

func f(n: int) -> void:
	for i in n:
		await physics_frame

func tap(a: StringName) -> void:
	hold(a); await physics_frame; release(a)

func until(condition: Callable, max_frames: int) -> void:
	for i in max_frames:
		if condition.call():
			return
		await physics_frame

func attack(names: Array) -> void:
	var combo: Array[AttackData] = []
	for n in names:
		combo.append(load("res://scenes/enemies/bandit/attacks/%s.tres" % n))
	combat.start_attack(combo)

func _run() -> void:
	await f(5)
	player = main.get_node("Player")
	bandit = main.get_node("Enemies/Bandit")
	combat = bandit.combat
	var S = combat.State
	main.get_node("UI/HUD/ControlsHelp").visible = false
	bandit.corpse_time = 60.0  # the first body must not vanish in the second round
	bandit.brain.active = false
	bandit.perception.set_physics_process(false)
	player.global_position = Vector3(3.5, 0, -10.5)
	bandit.global_position = player.global_position + Vector3(0, 0, -1.8)
	bandit.combat.set_on_guard(true)
	bandit.visual.rotation.y = PI - bandit.global_rotation.y
	player.camera._yaw = deg_to_rad(-75.0)
	player.visual.rotation.y = 0.0
	await f(35)
	# A fully charged heavy blow breaks his balance: step in and finish him.
	hold(&"attack_heavy")
	await until(func(): return combat.state == S.STAGGER, 200)
	release(&"attack_heavy")
	await until(func(): return player.combat.state == player.combat.State.IDLE, 120)
	await finish()
	await f(110)
	# Up again for the second round.
	bandit._respawn()
	bandit.brain.active = false
	bandit.perception.set_physics_process(false)
	bandit.global_position = player.global_position + Vector3(0, 0, -1.8)
	bandit.combat.set_on_guard(true)
	bandit.visual.rotation.y = PI - bandit.global_rotation.y
	player.visual.rotation.y = 0.0
	await f(40)
	attack([&"slash"])
	await until(func(): return combat.state == S.ACTIVE, 120)
	hold(&"block")
	await until(func(): return combat.state == S.RECOIL, 60)
	await f(14)
	release(&"block")
	await tap(&"attack_light")
	await until(func(): return combat.state == S.STAGGER, 90)
	await f(24)
	await finish()
	await f(100)
	quit()


## Waits a moment so the prompt can be read, then finishes him.
func finish() -> void:
	await f(12)
	await tap(&"attack_heavy")
	await until(func(): return player.combat.is_finishing(), 60)
	await until(func(): return not player.combat.is_finishing(), 200)
