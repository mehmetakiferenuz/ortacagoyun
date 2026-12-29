extends SceneTree
## Records the human models: a slow look at each, walking, running, a fight, a fall.
## Usage: godot --path . --write-movie /tmp/frames/f.png --fixed-fps 30 --script res://tools/record_characters_demo.gd
## With "-- stills <folder>" it saves a few pictures instead.
@warning_ignore_start("untyped_declaration", "unsafe_method_access", "unsafe_property_access")

const SPOT: Vector3 = Vector3(9, 0, 9)

var main
var player
var bandit
var camera: Camera3D
var watched
var yaw: float = 0.0
var turn: float = 0.0
var distance: float = 3.4
var height: float = 1.1
var _middle: Vector3


func _initialize() -> void:
	main = load("res://scenes/world/main.tscn").instantiate()
	root.add_child(main)
	_run()


func hold(action: StringName, pressed: bool) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = pressed
	Input.parse_input_event(ev)


## Lets the game run while the camera circles the watched character(s).
func f(n: int) -> void:
	for i in n:
		await physics_frame
		yaw += turn
		var wanted: Vector3 = watched.global_position
		if watched == player and distance > 4.0:
			wanted = wanted.lerp(bandit.global_position, 0.5)
		_middle = wanted if _middle == Vector3.ZERO else _middle.lerp(wanted, 0.25)
		var target: Vector3 = _middle + Vector3.UP * height
		camera.global_position = target + Vector3(sin(yaw), 0.16, cos(yaw)) * distance
		camera.look_at(target)


func look(at, angle: float, away: float, up: float, circle: float = 0.0) -> void:
	watched = at
	yaw = deg_to_rad(angle)
	distance = away
	height = up
	turn = deg_to_rad(circle)
	_middle = Vector3.ZERO


func face(who, direction: Vector3) -> void:
	who.get_node("%Visual").global_rotation.y = atan2(-direction.x, -direction.z)


func picture(folder: String, name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(folder.path_join(name + ".png"))


func _run() -> void:
	await physics_frame
	player = main.get_node("Player")
	bandit = main.get_node("Enemies/Bandit")
	bandit.brain.active = false
	main.get_node("UI").visible = false
	for other in ["CampBandit1", "CampBandit2", "CampBandit3"]:
		main.get_node("Enemies/" + other).brain.active = false
	camera = Camera3D.new()
	camera.fov = 42.0
	main.add_child(camera)
	camera.make_current()
	player.global_position = SPOT
	bandit.global_position = SPOT + Vector3(0, 0, -9)
	bandit.home = bandit.global_transform
	var arguments: PackedStringArray = OS.get_cmdline_user_args()
	if arguments.size() == 2 and arguments[0] == "stills":
		await _stills(arguments[1])
		quit()
		return
	face(player, Vector3.BACK)
	face(bandit, Vector3.BACK)
	look(player, 25.0, 3.3, 1.1, 0.95)
	await f(10)
	camera.make_current()
	await f(200)
	look(bandit, -35.0, 3.1, 1.0, 0.6)
	await f(130)
	# walks, then runs up to him
	player.global_position = SPOT + Vector3(0, 0, 5)
	player.camera._yaw = 0.0
	face(player, Vector3.FORWARD)
	look(player, 75.0, 3.9, 1.0, -0.15)
	hold(&"move_forward", true)
	await f(75)
	hold(&"sprint", true)
	await f(55)
	hold(&"sprint", false)
	hold(&"move_forward", false)
	player.global_position = bandit.global_position + Vector3(0, 0, 2.6)
	player.stamina.current_stamina = 100.0
	look(player, 80.0, 4.8, 1.0, 0.1)
	face(player, Vector3.FORWARD)
	await f(30)
	for i in 3:
		player.combat.request_attack(&"light")
		await f(26)
	await f(50)
	player.stamina.current_stamina = 100.0
	player.global_position = bandit.global_position + (player.global_position - bandit.global_position).normalized() * 2.4
	face(player, bandit.global_position - player.global_position)
	bandit.health.current_health = 20.0
	await f(5)
	player.combat.request_attack(&"heavy")
	await f(140)
	quit()


func _stills(folder: String) -> void:
	face(player, Vector3.BACK)
	player.camera._yaw = 0.0
	face(bandit, Vector3.BACK)
	var fire: Vector3 = SPOT
	bandit.global_position = fire + Vector3(1.5, 0, 0.2)
	face(bandit, Vector3(-0.1, 0, 1))
	await f0(50)
	look(player, 10.0, 4.4, 1.05)
	distance = 3.99
	_middle = SPOT + Vector3(0.75, 0, 0)
	camera.global_position = _middle + Vector3(0.5, 1.45, 4.3)
	camera.look_at(_middle + Vector3.UP * 1.05)
	await picture(folder, "ikisi")
	for shot in [["kahraman_yuz", player, 20.0, 1.25, 1.72], ["haydut_yuz", bandit, 20.0, 1.2, 1.55], ["kahraman_arka", player, 205.0, 3.6, 1.1]]:
		look(shot[1], shot[2], shot[3], shot[4])
		await f(1)
		await physics_frame
		await picture(folder, shot[0])


func f0(n: int) -> void:
	RenderingServer.render_loop_enabled = false
	for i in n:
		await physics_frame
	RenderingServer.render_loop_enabled = true
	camera.make_current()
