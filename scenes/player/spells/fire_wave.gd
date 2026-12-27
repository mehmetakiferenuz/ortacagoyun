class_name FireWave
extends Node3D
## A wall of fire that rolls outwards from the hero in a fan.
##
## The front is a row of points that move away from the origin. Each follows the
## ground and goes out when it meets a wall. Flames are drawn between neighbouring
## points, and exactly those stretches burn: whoever the visible fire touches is
## hit, once, and nobody else.

@export_group("Shape")
## Points along the front; more = smoother, and more exact around corners.
@export var point_count: int = 15
## Distance from the hero's centre where the fire appears.
@export var start_distance: float = 0.35
@export var flame_height: float = 1.7
## Height it starts and ends with, as a share of flame_height.
@export_range(0.0, 1.0) var start_height_ratio: float = 0.35
@export_range(0.0, 1.0) var end_height_ratio: float = 0.55
## Metres over which it grows to full height.
@export var grow_distance: float = 1.8
## How far around the drawn front the fire still burns.
@export var burn_thickness: float = 0.15
## Seconds the flames take to die down at the end.
@export var fade_time: float = 0.4

@export_group("World")
## Layers that stop the fire (walls, rocks) and carry it (ground).
@export_flags_3d_physics var world_mask: int = 1
@export_flags_3d_physics var target_mask: int = 16
## Height above the ground at which walls are looked for.
@export var wall_probe_height: float = 0.6
## Steepest step up or down the fire follows per frame (metres).
@export var ground_follow: float = 0.7

@export_group("Look")
## Extra curtains behind the front, for depth, and the gap between them (metres).
@export var curtain_count: int = 3
@export var curtain_gap: float = 0.4
## Seconds the burnt ground glows and stays dark.
@export var scorch_time: float = 2.2
## A new row of burnt ground every so many metres.
@export var scorch_step: float = 0.35
@export var light_energy: float = 3.0

@onready var _flames: MeshInstance3D = %Flames
@onready var _scorch: MeshInstance3D = %Scorch
@onready var _embers: CPUParticles3D = %Embers
@onready var _light: OmniLight3D = %Light

var _caster: Node3D = null
var _spell: SpellData = null
var _travelled: float = 0.0
var _burning: bool = false
## Seconds since the front stopped.
var _fade: float = 0.0
var _directions: PackedVector3Array = PackedVector3Array()
var _points: PackedVector3Array = PackedVector3Array()
var _alive: PackedByteArray = PackedByteArray()
var _judged: Array[HurtboxComponent] = []
## Rows of burnt ground: [points: PackedVector3Array, alive: PackedByteArray, age: float].
var _rows: Array[Array] = []
var _flame_mesh: ArrayMesh = ArrayMesh.new()
var _scorch_mesh: ArrayMesh = ArrayMesh.new()


func _ready() -> void:
	_flames.mesh = _flame_mesh
	_scorch.mesh = _scorch_mesh


## Sends the wave out from `origin` (at ground level) along `direction` (flat).
func launch(caster: Node3D, spell: SpellData, origin: Vector3, direction: Vector3) -> void:
	_caster = caster
	_spell = spell
	global_position = origin
	var half: float = deg_to_rad(spell.angle_degrees) * 0.5
	for i: int in point_count:
		var angle: float = lerpf(half, -half, float(i) / float(point_count - 1))
		_directions.append(direction.rotated(Vector3.UP, angle))
		_points.append(origin)
		_alive.append(1)
	_burning = true
	_move_front(start_distance)
	_add_scorch_row()
	_burn()


func is_burning() -> bool:
	return _burning


## Distance of the front from where it was cast.
func get_travelled() -> float:
	return _travelled


func _physics_process(delta: float) -> void:
	if _burning:
		var step: float = minf(_spell.speed * delta, _spell.reach - _travelled)
		_move_front(step)
		if _travelled >= start_distance + scorch_step * _rows.size():
			_add_scorch_row()
		_burn()
		if _travelled >= _spell.reach - 0.001 or not _alive.has(1):
			_burning = false
			_embers.emitting = false
	else:
		_fade += delta
	for row: Array in _rows:
		row[2] += delta
	_draw_flames()
	_draw_scorch()
	_update_light()
	if not _burning and _fade > maxf(maxf(fade_time, scorch_time), _embers.lifetime):
		queue_free()


# --- Moving -----------------------------------------------------------------------

func _move_front(step: float) -> void:
	_travelled += step
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	for i: int in point_count:
		if _alive[i] == 0:
			continue
		var from: Vector3 = _points[i] + Vector3.UP * wall_probe_height
		var to: Vector3 = from + _directions[i] * step
		if not _cast_ray(space, from, to).is_empty():
			_alive[i] = 0
			continue
		var ground: Dictionary = _cast_ray(space, to, to + Vector3.DOWN * (wall_probe_height + ground_follow))
		if ground.is_empty():
			_alive[i] = 0  # over an edge: nothing left to burn on
			continue
		_points[i] = ground["position"]


func _cast_ray(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> Dictionary:
	return space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, world_mask))


# --- Burning ----------------------------------------------------------------------

func _burn() -> void:
	var shape: SphereShape3D = SphereShape3D.new()
	shape.radius = _travelled + 1.0
	var query: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform = Transform3D(Basis.IDENTITY, global_position)
	query.collision_mask = target_mask
	query.collide_with_areas = true
	query.collide_with_bodies = false
	for found: Dictionary in get_world_3d().direct_space_state.intersect_shape(query, 32):
		var hurtbox: HurtboxComponent = found["collider"] as HurtboxComponent
		if hurtbox == null or hurtbox.owner == _caster or _judged.has(hurtbox):
			continue
		var contact: Vector3 = _get_contact(hurtbox)
		if contact != Vector3.INF:
			_judged.append(hurtbox)
			_hit(hurtbox, contact)


## Where the drawn fire touches the hurtbox, or Vector3.INF.
func _get_contact(hurtbox: HurtboxComponent) -> Vector3:
	var centre: Vector3 = hurtbox.get_centre()
	var flat_centre: Vector2 = Vector2(centre.x, centre.z)
	var half_height: float = hurtbox.get_half_height()
	var height: float = flame_height * _get_height_ratio()
	for i: int in point_count - 1:
		if _alive[i] == 0 or _alive[i + 1] == 0:
			continue
		var a: Vector3 = _points[i]
		var b: Vector3 = _points[i + 1]
		var nearest: Vector2 = Geometry2D.get_closest_point_to_segment(flat_centre, Vector2(a.x, a.z), Vector2(b.x, b.z))
		if nearest.distance_to(flat_centre) > hurtbox.get_surface_radius() + burn_thickness:
			continue
		var ground: float = (a.y + b.y) * 0.5
		var low: float = maxf(ground, centre.y - half_height)
		var high: float = minf(ground + height, centre.y + half_height)
		if low <= high:
			return Vector3(nearest.x, (low + high) * 0.5, nearest.y)
	return Vector3.INF


func _hit(hurtbox: HurtboxComponent, contact: Vector3) -> void:
	var push: Vector3 = hurtbox.get_centre() - global_position
	push.y = 0.0
	var hit: HitData = HitData.new()
	hit.attacker = _caster
	hit.damage = _spell.damage
	hit.poise_damage = _spell.poise_damage
	hit.knockback = push.normalized() * _spell.knockback_force
	hit.contact_point = contact
	hit.has_contact = true
	hit.impact_effect = _spell.impact_effect
	if hurtbox.receive_hit(hit):
		HitStop.freeze(_spell.hit_stop_time)
		Events.hit_landed.emit(_caster, hurtbox.owner as Node3D, hit.damage)


# --- Look -------------------------------------------------------------------------

## Height of the fire now, as a share of flame_height.
func _get_height_ratio() -> float:
	var ratio: float = lerpf(start_height_ratio, 1.0, smoothstep(0.0, grow_distance, _travelled))
	ratio *= lerpf(1.0, end_height_ratio, smoothstep(_spell.reach * 0.6, _spell.reach, _travelled))
	return ratio * (1.0 - clampf(_fade / maxf(fade_time, 0.01), 0.0, 1.0))


func _draw_flames() -> void:
	var ratio: float = _get_height_ratio()
	var vertices: PackedVector3Array = PackedVector3Array()
	var colors: PackedColorArray = PackedColorArray()
	var uvs: PackedVector2Array = PackedVector2Array()
	var indices: PackedInt32Array = PackedInt32Array()
	var arc: float = deg_to_rad(_spell.angle_degrees) * _travelled
	# Dying down, they also grow thin instead of ending as a bright line.
	var thinning: float = 1.0 - 0.75 * clampf(_fade / maxf(fade_time, 0.01), 0.0, 1.0)
	for curtain: int in curtain_count:
		var back: float = minf(curtain_gap * curtain, _travelled * 0.8)
		var height: float = flame_height * ratio * (1.0 - 0.28 * curtain)
		var strength: float = 1.0 - float(curtain) / float(curtain_count + 1)
		for i: int in point_count:
			var foot: Vector3 = _points[i] - _directions[i] * back - global_position
			# UV.x in metres along the front, so flames keep their width as it widens.
			var u: float = (float(i) / float(point_count - 1) - 0.5) * arc + curtain * 7.3
			var color: Color = Color(1.0, 1.0, 1.0, strength * thinning * _get_edge(i))
			colors.append_array([color, color])
			uvs.append_array([Vector2(u, 0.0), Vector2(u, 1.0)])
			# The tips lag behind the foot of the moving fire.
			vertices.append_array([foot, foot + Vector3.UP * height - _directions[i] * height * 0.25])
			if i > 0 and _alive[i] == 1 and _alive[i - 1] == 1:
				_add_quad(indices, vertices.size() - 4, vertices.size() - 2)
	_fill(_flame_mesh, vertices, colors, uvs, indices if ratio > 0.0 else PackedInt32Array())


## Flames thin out towards both ends of the front and next to a gap.
func _get_edge(index: int) -> float:
	if index == 0 or index == point_count - 1 or _alive[index - 1] == 0 or _alive[index + 1] == 0:
		return 0.35
	return 1.0


func _add_scorch_row() -> void:
	_rows.append([_points.duplicate(), _alive.duplicate(), 0.0])


func _draw_scorch() -> void:
	var vertices: PackedVector3Array = PackedVector3Array()
	var colors: PackedColorArray = PackedColorArray()
	var uvs: PackedVector2Array = PackedVector2Array()
	var indices: PackedInt32Array = PackedInt32Array()
	for r: int in _rows.size():
		var points: PackedVector3Array = _rows[r][0]
		var alive: PackedByteArray = _rows[r][1]
		var left: float = 1.0 - clampf(float(_rows[r][2]) / maxf(scorch_time, 0.01), 0.0, 1.0)
		var distance: float = start_distance + scorch_step * r
		var ends: float = smoothstep(0.0, 1.2, distance) * (1.0 - smoothstep(_spell.reach - 1.2, _spell.reach, distance))
		for i: int in point_count:
			var side: float = smoothstep(0.0, 3.0, minf(i, point_count - 1 - i))
			# Red = how hot it still is, alpha = how dark.
			colors.append(Color(pow(left, 3.0), 0.0, 0.0, left * side * ends))
			uvs.append(Vector2(points[i].x, points[i].z))
			vertices.append(points[i] - global_position + Vector3.UP * 0.03)
			if r > 0 and i > 0 and alive[i] == 1 and alive[i - 1] == 1:
				var here: int = vertices.size() - 1
				_add_quad(indices, here - point_count - 1, here - 1)
	_fill(_scorch_mesh, vertices, colors, uvs, indices)


## Two triangles between vertices a, a+1 and b, b+1.
func _add_quad(indices: PackedInt32Array, a: int, b: int) -> void:
	indices.append_array([a, a + 1, b, b, a + 1, b + 1])


func _fill(mesh: ArrayMesh, vertices: PackedVector3Array, colors: PackedColorArray,
		uvs: PackedVector2Array, indices: PackedInt32Array) -> void:
	mesh.clear_surfaces()
	if indices.is_empty():
		return
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)


func _update_light() -> void:
	var sum: Vector3 = Vector3.ZERO
	var burning_points: PackedVector3Array = PackedVector3Array()
	for i: int in point_count:
		if _alive[i] == 1:
			burning_points.append(_points[i] - global_position + Vector3.UP * 0.25)
			sum += burning_points[-1]
	if burning_points.is_empty():
		_embers.emitting = false
	else:
		_embers.emission_points = burning_points
		_light.position = sum / burning_points.size() + Vector3.UP * 0.8
	_light.light_energy = light_energy * _get_height_ratio() * randf_range(0.85, 1.1)
