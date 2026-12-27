extends SceneTree
## Records a fight against the camp of three with their real behaviour. A simple bot
## plays the hero: a sweep when two are near, the finisher when it is offered.
## Usage: godot --path . --write-movie /tmp/frames/f.png --fixed-fps 30 --script res://tools/record_crowd_demo.gd
@warning_ignore_start("untyped_declaration", "unsafe_method_access", "unsafe_property_access")
var main
var player
var band: Array = []

func _initialize() -> void:
	seed(int(OS.get_environment("DEMO_SEED")) if OS.has_environment("DEMO_SEED") else 4)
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

func _run() -> void:
	await f(5)
	player = main.get_node("Player")
	band = [main.get_node("Enemies/CampBandit1"), main.get_node("Enemies/CampBandit2"), main.get_node("Enemies/CampBandit3")]
	main.get_node("UI/HUD/ControlsHelp").visible = false
	player.global_position = Vector3(-11, 0, -9)
	player.visual.rotation.y = deg_to_rad(30.0)
	player.camera._yaw = deg_to_rad(30.0)
	player.camera._pitch = deg_to_rad(-24.0)
	await f(30)
	band[0].perception.alert(player)
	for i in 1500:
		await physics_frame
		var alive: Array = band.filter(func(b): return not b.health.is_dead())
		if alive.is_empty() or player.health.is_dead():
			break
		if player.combat.state != player.combat.State.IDLE:
			continue
		alive.sort_custom(func(a, b): return a.distance_to(player.global_position) < b.distance_to(player.global_position))
		var to: Vector3 = alive[0].global_position - player.global_position
		var yaw: float = atan2(-to.x, -to.z)
		player.visual.rotation.y = lerp_angle(player.visual.rotation.y, yaw, 0.12)
		player.camera._yaw = lerp_angle(player.camera._yaw, yaw + 0.5, 0.04)
		var near: int = alive.filter(func(b): return b.distance_to(player.global_position) < 2.7).size()
		if player.get_node("%FinisherComponent").find_target() != null:
			await tap(&"attack_heavy")
			await f(8)
		elif near >= 2 or (near == 1 and i % 3 == 0 and player.stamina.current_stamina > 60.0):
			hold(&"attack_light")
			await until(func(): return player.combat.is_charging() and player.combat.get_charge_ratio() > 0.45, 60)
			release(&"attack_light")
			await f(4)
	print("hero hp %.0f, bandits %s" % [player.health.current_health, band.map(func(b): return b.health.current_health)])
	await f(80)
	quit()
