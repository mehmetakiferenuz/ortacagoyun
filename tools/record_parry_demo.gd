extends SceneTree
## Records the timed block: a slash and a chop are parried and answered with the
## counter attack; in between, a merely held guard shows the difference.
## Usage: godot --path . --write-movie /tmp/frames/f.png --fixed-fps 30 --script res://tools/record_parry_demo.gd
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
	await f(35)
	await parry_and_counter(&"slash")
	await reset_fight()
	# A held guard: safe, but it costs stamina and he recovers at once.
	hold(&"block")
	await f(25)
	attack([&"slash"])
	await until(func(): return combat.state == S.RECOIL, 120)
	await f(35)
	release(&"block")
	await reset_fight()
	await parry_and_counter(&"chop")
	await f(30)
	quit()


func parry_and_counter(id: StringName) -> void:
	attack([id])
	await until(func(): return combat.state == combat.State.ACTIVE, 120)
	hold(&"block")
	await until(func(): return combat.state == combat.State.RECOIL, 60)
	await f(14)
	release(&"block")
	await tap(&"attack_light")
	await until(func(): return combat.state == combat.State.STAGGER, 90)
	await f(60)


func reset_fight() -> void:
	await until(func(): return combat.is_idle(), 200)
	player.stamina.current_stamina = 100.0
	bandit.velocity = Vector3.ZERO
	player.global_position = bandit.global_position + Vector3(0, 0, 2.0)
	player.visual.rotation.y = 0.0
	await f(30)
