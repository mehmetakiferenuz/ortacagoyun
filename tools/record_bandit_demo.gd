extends SceneTree
## Records a scripted fight with the bandit: he spots the hero, attacks, is
## blocked, dodged, staggered and killed.
## Usage: godot --path . --write-movie /tmp/frames/f.png --fixed-fps 30 --script res://tools/record_bandit_demo.gd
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
	bandit.health.max_health = 95.0  # so the last blow is the killing one
	bandit.health.revive()
	player.global_position = Vector3(3.5, 0, -10.5)
	player.camera._yaw = deg_to_rad(-75.0)
	player.visual.rotation.y = deg_to_rad(-50.0)
	# He spots the hero and runs in on his own.
	await until(func(): return bandit.get_target() != null, 120)
	await tap(&"lock_on")
	await until(func(): return bandit.distance_to(player.global_position) < 2.6, 240)
	# From here the bandit's moves are scripted so the recording shows each one.
	bandit.brain.active = false
	hold(&"block")
	await until(func(): return combat.is_idle(), 200)
	attack([&"slash", &"backslash"])
	await until(func(): return combat.state == S.RECOIL, 120)
	await f(8)
	release(&"block")
	await tap(&"attack_light"); await f(24)
	await tap(&"attack_light"); await f(30)
	await until(func(): return combat.is_idle(), 200)
	player.stamina.current_stamina = 100.0
	# An overhead chop, rolled aside.
	await f(15)
	attack([&"chop"])
	await f(44)
	hold(&"move_right"); await f(2); await tap(&"dodge"); await f(10); release(&"move_right")
	await f(38)
	# Heavy answer.
	player.stamina.current_stamina = 100.0
	hold(&"move_forward"); await until(func(): return bandit.distance_to(player.global_position) < 2.2, 60); release(&"move_forward")
	hold(&"attack_heavy"); await f(75); release(&"attack_heavy")
	await until(func(): return bandit.is_dead(), 60)
	await f(100)
	quit()
