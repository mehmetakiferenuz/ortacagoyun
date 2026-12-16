extends SceneTree
## Records a short scripted demo (run up, sprint attack, combo, backstep, charged heavy, roll).
## Usage: godot --path . --write-movie /tmp/frames/f.png --fixed-fps 30 --script res://tools/record_demo.gd
@warning_ignore_start("untyped_declaration", "unsafe_method_access", "unsafe_property_access")
var main
var player
var dummy

func _initialize() -> void:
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

func _run() -> void:
	await f(5)
	player = main.get_node("Player")
	dummy = main.get_node("Dummies/TrainingDummy")
	dummy.health.max_health = 400.0
	dummy.health.revive()
	player.global_position = Vector3(0, 0, 0.5)
	player.camera._yaw = deg_to_rad(-45.0)  # watch from the back-left so the dummy is not hidden
	await f(20)
	# Run up and running attack
	hold(&"move_forward"); hold(&"move_left"); hold(&"sprint")
	await f(40)
	await tap(&"attack_light")
	release(&"sprint"); release(&"move_forward"); release(&"move_left")
	await f(45)
	player.stamina.current_stamina = 100.0
	# Light combo
	await tap(&"attack_light"); await f(22)
	await tap(&"attack_light"); await f(22)
	await tap(&"attack_light"); await f(50)
	player.stamina.current_stamina = 100.0
	# Backstep
	await tap(&"dodge"); await f(35)
	player.stamina.current_stamina = 100.0
	# Charged heavy
	hold(&"move_forward"); hold(&"move_left"); await f(12); release(&"move_forward"); release(&"move_left")
	hold(&"attack_heavy"); await f(70); release(&"attack_heavy")
	await f(60)
	player.stamina.current_stamina = 100.0
	# Side roll
	hold(&"move_right"); await f(3); await tap(&"dodge"); await f(30); release(&"move_right")
	await f(35)
	quit()
