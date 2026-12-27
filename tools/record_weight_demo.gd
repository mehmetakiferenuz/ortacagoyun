extends SceneTree
## Records the weight of the sword: the bandit cuts the hero in the middle of a
## charged blow, the hero holds and staggers him; then the bandit's own heavy
## chop shows what still stops the hero.
## Usage: godot --path . --write-movie /tmp/frames/f.png --fixed-fps 30 --script res://tools/record_weight_demo.gd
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
	bandit.brain.active = false
	bandit.perception.set_physics_process(false)
	player.global_position = Vector3(3.5, 0, -10.5)
	bandit.global_position = player.global_position + Vector3(0, 0, -2.0)
	bandit.combat.set_on_guard(true)
	bandit.visual.rotation.y = PI - bandit.global_rotation.y
	player.camera._yaw = deg_to_rad(-75.0)
	player.visual.rotation.y = 0.0
	await f(40)
	# A slash lands while the blow is charging: he holds, then answers.
	hold(&"attack_heavy")
	await f(14)
	attack([&"slash"])
	await until(func(): return combat.state == S.STAGGER, 200)
	release(&"attack_heavy")
	await until(func(): return combat.is_idle(), 200)
	await f(50)
	# The bandit's heavy chop does stop him.
	player.stamina.current_stamina = 100.0
	player.global_position = bandit.global_position + Vector3(0, 0, 2.0)
	player.visual.rotation.y = 0.0
	await f(30)
	attack([&"chop"])
	await f(22)
	hold(&"attack_heavy")
	await until(func(): return player.combat.is_stunned(), 120)
	release(&"attack_heavy")
	await f(60)
	quit()
