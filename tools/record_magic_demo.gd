extends SceneTree
## Records the fire wave: once at three bandits standing around, then a wave,
## a light blow and the finisher on a single one.
## Usage: godot --path . --write-movie /tmp/frames/f.png --fixed-fps 30 --script res://tools/record_magic_demo.gd
@warning_ignore_start("untyped_declaration", "unsafe_method_access", "unsafe_property_access")
const SPOT: Vector3 = Vector3(3.5, 0, -8.5)
var main
var player
var bandits

func _initialize() -> void:
	seed(4)
	main = load("res://scenes/world/main.tscn").instantiate()
	root.add_child(main)
	_run()

func f(n: int) -> void:
	for i in n:
		await physics_frame

func tap(a: StringName) -> void:
	for pressed: bool in [true, false]:
		var ev := InputEventAction.new(); ev.action = a; ev.pressed = pressed; Input.parse_input_event(ev)
		await physics_frame

func until(condition: Callable, max_frames: int) -> void:
	for i in max_frames:
		if condition.call():
			return
		await physics_frame

func pose(places: Array) -> void:
	for i in bandits.size():
		var b = bandits[i]
		b.brain.active = false
		b.perception.set_physics_process(false)
		b.global_position = SPOT + places[i] if i < places.size() else Vector3(-20, 0, 20 + i * 2)
		b.combat.set_on_guard(true)
		b.look_at(Vector3(SPOT.x, b.global_position.y, SPOT.z))
		b.visual.rotation = Vector3.ZERO

func _run() -> void:
	await f(5)
	player = main.get_node("Player")
	bandits = main.get_node("Enemies").get_children()
	main.get_node("UI/HUD/ControlsHelp").visible = false
	for dummy in main.get_node("Dummies").get_children():
		dummy.global_position += Vector3(-15, 0, 12)
	player.global_position = SPOT
	player.visual.rotation.y = 0.0
	player.camera._yaw = deg_to_rad(-28.0)
	pose([Vector3(-1.8, 0, -4.2), Vector3(0.3, 0, -3.2), Vector3(2.2, 0, -4.8)])
	player.lock_on._set_target(bandits[1])
	await f(40)
	await tap(&"cast_spell")
	await f(150)
	pose([Vector3(20, 0, 20), Vector3(0, 0, -2.6)])
	bandits[1].health.revive()
	await f(40)
	await tap(&"cast_spell")
	await until(func(): return bandits[1].health.get_ratio() < 1.0, 120)
	Input.action_press(&"move_forward")
	await until(func(): return bandits[1].distance_to(player.global_position) < 1.9 and player.combat.state == 0, 120)
	await tap(&"attack_light")
	Input.action_release(&"move_forward")
	await until(func(): return bandits[1].combat.can_be_finished(), 90)
	await until(func(): return player.combat.state == 0, 90)
	await tap(&"attack_heavy")
	await f(170)
	quit()
