extends SceneTree
## Headless smoke test for the player. Run:
##   godot --headless --path . --script res://tests/player_smoke_test.gd

var main: Node
var frames: int = 0
@warning_ignore("untyped_declaration")
var player
var start_pos: Vector3
var log_lines: Array[String] = []

func _initialize() -> void:
	main = load("res://scenes/world/main.tscn").instantiate()
	root.add_child(main)
	player = main.get_node("Player")

func check(name: String, ok: bool, info: String = "") -> void:
	print(("PASS " if ok else "FAIL ") + name + " " + info)

func _physics_process(_delta: float) -> bool:
	frames += 1
	match frames:
		30:
			start_pos = player.global_position
			check("on_floor", player.is_on_floor(), str(player.global_position))
			Input.action_press(&"move_forward")
		90:
			Input.action_release(&"move_forward")
			var moved: float = start_pos.distance_to(player.global_position)
			check("walk_forward", moved > 2.0 and player.global_position.z < start_pos.z, "moved=%.2f pos=%s" % [moved, player.global_position])
			start_pos = player.global_position
			Input.action_press(&"move_back")
			Input.action_press(&"sprint")
		150:
			var moved2: float = start_pos.distance_to(player.global_position)
			check("sprint_speed", player.velocity.length() > player.walk_speed + 1.5, "speed=%.2f moved=%.2f" % [player.velocity.length(), moved2])
			check("sprint_drains_stamina", player.stamina.current_stamina < 90.0, "st=%.1f" % player.stamina.current_stamina)
			Input.action_release(&"sprint")
			Input.action_release(&"move_back")
		200:
			var st: float = player.stamina.current_stamina
			var ev := InputEventAction.new(); ev.action = &"dodge"; ev.pressed = true
			Input.parse_input_event(ev)
			start_pos = player.global_position
			set_meta("st_before", st)
		203:
			check("dodge_started", player.is_dodging(), "")
			check("dodge_iframes", player.health.invulnerable, "")
			check("dodge_cost", player.stamina.current_stamina <= float(get_meta("st_before")) - 24.0, "st=%.1f" % player.stamina.current_stamina)
			var ev2 := InputEventAction.new(); ev2.action = &"dodge"; ev2.pressed = false
			Input.parse_input_event(ev2)
		240:
			check("dodge_ended", not player.is_dodging() and not player.health.invulnerable, "moved=%.2f" % start_pos.distance_to(player.global_position))
			player.health.take_damage(30.0)
			check("damage", is_equal_approx(player.health.current_health, 120.0), str(player.health.current_health))
			var ev3 := InputEventAction.new(); ev3.action = &"lock_on"; ev3.pressed = true
			Input.parse_input_event(ev3)
		245:
			check("lock_on", player.lock_on.is_locked(), str(player.lock_on.current_target))
			var ev4 := InputEventAction.new(); ev4.action = &"lock_on"; ev4.pressed = false
			Input.parse_input_event(ev4)
			Input.action_press(&"move_right")
		330:
			Input.action_release(&"move_right")
			var t: Node3D = player.lock_on.current_target
			var to_t: Vector3 = t.global_position - player.global_position
			var fwd: Vector3 = -player.visual.global_basis.z
			to_t.y = 0
			var ang: float = rad_to_deg(fwd.angle_to(to_t.normalized()))
			check("faces_target_while_strafing", ang < 15.0, "angle=%.1f" % ang)
			var cam: Camera3D = main.get_node("MainCamera")
			var cam_fwd: Vector3 = -cam.global_basis.z; cam_fwd.y = 0
			var cang: float = rad_to_deg(cam_fwd.normalized().angle_to(to_t.normalized()))
			# Locked on, the camera looks past the hero's shoulder on purpose.
			var off: float = absf(cang - absf(player.camera.lock_on_shoulder_degrees))
			check("camera_tracks_target", off < 25.0, "angle=%.1f campos=%s" % [cang, cam.global_position])
			var dist: float = cam.global_position.distance_to(player.global_position + Vector3(0,1.7,0))
			check("camera_distance", dist > 3.0 and dist < 5.5, "dist=%.2f" % dist)
			t.get_node("%HealthComponent").take_damage(999)
		340:
			check("lock_released_on_kill", not player.lock_on.is_locked(), "")
			player.health.take_damage(500)
			check("player_dead", player.health.is_dead(), "")
		350:
			quit()
	return false
