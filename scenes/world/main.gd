extends Node3D
## Test arena. Builds the walkable area for the enemies when it starts (so moving
## a rock in the editor needs no extra step) and restarts after the hero dies.

## CSG shapes in this group are the floor and the obstacles enemies walk around.
const NAVIGATION_GROUP: StringName = &"navigation_geometry"

## Seconds between the hero's death and the restart.
@export var restart_delay: float = 4.0

@onready var navigation_region: NavigationRegion3D = %NavigationRegion3D


func _ready() -> void:
	Events.player_died.connect(_on_player_died)
	_bake_navigation()


func _bake_navigation() -> void:
	# CSG shapes build their geometry a moment after _ready.
	await get_tree().process_frame
	var source: NavigationMeshSourceGeometryData3D = NavigationMeshSourceGeometryData3D.new()
	for node: Node in get_tree().get_nodes_in_group(NAVIGATION_GROUP):
		var shape: CSGShape3D = node as CSGShape3D
		if shape != null and is_ancestor_of(shape):
			source.add_faces(shape.bake_collision_shape().get_faces(), global_transform.affine_inverse() * shape.global_transform)
	var baked: NavigationMesh = navigation_region.navigation_mesh.duplicate()
	NavigationServer3D.bake_from_source_geometry_data(baked, source)
	# The navigation server updates on a background thread and can drop a mesh that
	# arrives while its first update is still running, so hand it over until it shows
	# up. (A copy each time: only a new mesh makes the region update.)
	var map: RID = navigation_region.get_navigation_map()
	while NavigationServer3D.map_get_iteration_id(map) == 0:
		await get_tree().physics_frame
	while NavigationServer3D.map_get_closest_point_owner(map, Vector3.ZERO) != navigation_region.get_rid():
		navigation_region.navigation_mesh = baked.duplicate()
		for i: int in 10:
			await get_tree().physics_frame


func _on_player_died() -> void:
	get_tree().create_timer(restart_delay, false).timeout.connect(_restart)


func _restart() -> void:
	if get_tree().current_scene == self:
		get_tree().reload_current_scene()
