class_name SwordTrail
extends MeshInstance3D
## A fading ribbon drawn between two points on a blade (base and tip) while a
## swing is active. It lives in world space (top_level) so it stays behind as
## the sword sweeps through its arc.

@export var base_point: Node3D
@export var tip_point: Node3D
## How long a slice of the ribbon stays visible (seconds).
@export var lifetime: float = 0.16
@export var color: Color = Color(0.85, 0.88, 0.95, 0.55)
@export var max_samples: int = 24

var _emitting: bool = false
## Each sample: [base: Vector3, tip: Vector3, age: float]
var _samples: Array[Array] = []
var _mesh: ImmediateMesh = ImmediateMesh.new()


func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	mesh = _mesh
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if material_override == null:
		var material: StandardMaterial3D = StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		material.vertex_color_use_as_albedo = true
		material_override = material


func start() -> void:
	_emitting = true
	_samples.clear()
	_add_sample()


func stop() -> void:
	_emitting = false


func is_emitting() -> bool:
	return _emitting


func get_sample_count() -> int:
	return _samples.size()


func _physics_process(delta: float) -> void:
	for sample: Array in _samples:
		sample[2] += delta
	while not _samples.is_empty() and float(_samples[0][2]) > lifetime:
		_samples.pop_front()
	if _emitting:
		_add_sample()
	_rebuild()


func _add_sample() -> void:
	if base_point == null or tip_point == null:
		return
	_samples.append([base_point.global_position, tip_point.global_position, 0.0])
	while _samples.size() > max_samples:
		_samples.pop_front()


func _rebuild() -> void:
	_mesh.clear_surfaces()
	if _samples.size() < 2:
		return
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for sample: Array in _samples:
		var fade: float = 1.0 - clampf(float(sample[2]) / lifetime, 0.0, 1.0)
		var faded: Color = Color(color.r, color.g, color.b, color.a * fade)
		_mesh.surface_set_color(Color(faded.r, faded.g, faded.b, faded.a * 0.35))
		_mesh.surface_add_vertex(sample[0])
		_mesh.surface_set_color(faded)
		_mesh.surface_add_vertex(sample[1])
	_mesh.surface_end()
