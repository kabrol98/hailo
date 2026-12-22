extends SceneTree
## Run the same file on both sides of an environment edit. The stock scene
## fingerprint includes decorative meshes. This compares the gameplay data
## that must remain identical when the art changes.
const Shaders = preload("res://scripts/shaders.gd")


func _initialize() -> void:
	_capture.call_deferred()


func _checksum(value: Variant) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(var_to_bytes(value))
	return ctx.finish().hex_encode()


func _capture() -> void:
	seed(210)
	var main: Node = load("res://main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	var arena: Node = main.arena
	var shapes: Array = []
	for node: CollisionShape3D in arena.find_children("*", "CollisionShape3D", true, false):
		var parent := node.get_parent() as CollisionObject3D
		var shape := node.shape
		shapes.append([node.global_transform, node.disabled, parent.collision_layer, parent.collision_mask,
			shape.get_class(), PhysicsServer3D.shape_get_data(shape.get_rid())])
	var maps: Array = []
	for entry: Dictionary in arena.nav_maps:
		var mesh: NavigationMesh = entry.mesh
		var faces: Array = []
		for i in mesh.get_polygon_count():
			faces.append(mesh.get_polygon(i))
		maps.append(_checksum([mesh.get_vertices(), faces]))
	var data := {
		"biome": arena.biome, "kit": arena.use_kit, "hd": Shaders.use_hd,
		"shapes": shapes.size(), "collision": _checksum(shapes), "nav": maps,
		"heights": _checksum(arena.heights), "masks": _checksum([arena.path_mask, arena.wet_mask]),
		"spawns": _checksum([arena.player_spawn, arena.spawn_points]),
		"sites": _checksum([arena.occupied, arena.cover_cells, arena.tree_spots]),
		"rng": str(arena.rng.state),
		# The shared stream also drives the wave shuffle and squad choices.
		"next_draws": [randi(), randi(), randi()],
	}
	print("LAYOUT ", JSON.stringify(data))
	main.finish()
