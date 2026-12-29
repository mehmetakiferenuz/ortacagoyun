extends Node
## Measures how smoothly the real level runs on this computer and prints the result.
## Run the scene tools/fps_probe.tscn (F6), it closes by itself after about 20 seconds.
## Saves the numbers and one picture per spot into art_source/olcum (Godot does not
## import that folder).
@warning_ignore_start("untyped_declaration", "unsafe_method_access", "unsafe_property_access")

const SECONDS: float = 4.0
const FOLDER: String = "res://art_source/olcum"

var main
var lines: PackedStringArray = []


func _ready() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	main = load("res://scenes/world/main.tscn").instantiate()
	add_child(main)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(FOLDER))
	_note("GPU: %s, window %s" % [RenderingServer.get_video_adapter_name(), get_window().size])
	for enemy in main.get_node("Enemies").get_children():
		if enemy.has_node("%BTPlayer"):
			enemy.brain.active = false
	await _measure("start", null)
	await _measure("one_bandit", main.get_node("Enemies/Bandit"))
	await _measure("camp_of_three", main.get_node("Enemies/CampBandit1"))
	get_tree().quit()


func _note(text: String) -> void:
	print(text)
	lines.append(text)
	var file := FileAccess.open(FOLDER.path_join("sonuc.txt"), FileAccess.WRITE)
	file.store_string("\n".join(lines))


func _measure(label: String, enemy) -> void:
	var player = main.get_node("Player")
	if enemy != null:
		player.global_position = enemy.global_position + Vector3(2.0, 0.3, 4.5)
		player.camera._yaw = 0.3
	await get_tree().create_timer(1.5).timeout
	var slowest: float = 0.0
	var frames: int = 0
	var passed: float = 0.0
	while passed < SECONDS:
		await get_tree().process_frame
		var delta: float = get_process_delta_time()
		passed += delta
		frames += 1
		slowest = maxf(slowest, delta)
	_note("%s: %.0f fps on average, slowest frame %.0f ms, %d triangles" % [label, frames / passed, slowest * 1000.0,
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(ProjectSettings.globalize_path(FOLDER.path_join(label + ".jpg")), 0.9)
