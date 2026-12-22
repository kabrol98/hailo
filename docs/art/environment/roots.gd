extends SceneTree
## Check the open bottom edge of every swept trunk against the triangles
## underneath it, including the low-detail mesh used beyond the tree line.
## Requires a real rendering device for MultiMesh transform readback.
const Drift = preload("res://scripts/environment/drift.gd")


func _initialize() -> void:
	_check.call_deferred()


func _check() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("Root checks require a rendering device.")
		quit(1)
		return
	seed(210)
	var game: Node = load("res://main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	var arena: Node = game.arena
	if arena.biome not in ["jungle", "arctic", "desert"]:
		push_error("Use a forest or desert map. City trees can grow in raised planters.")
		game.finish(1)
		return
	var checked := 0
	var exposed := 0
	var high := -INF
	for batch: MultiMeshInstance3D in arena.deco.find_children("*", "MultiMeshInstance3D", true, false):
		var mm := batch.multimesh
		if not mm or not mm.mesh or mm.mesh.get_surface_count() == 0:
			continue
		var mat := batch.material_override if batch.material_override else mm.mesh.surface_get_material(0)
		if not (mat is ShaderMaterial) or not mat.shader:
			continue
		if mat.shader.resource_path.get_file() not in ["bark.gdshader", "driftwood.gdshader"]:
			continue
		# Perimeter shrubs share the bark but have several short stems.
		if mm.mesh.get_aabb().size.y < 2.0:
			continue
		var rim := _rim(mm.mesh)
		for i in mm.instance_count:
			var xf := batch.global_transform * mm.get_instance_transform(i)
			if xf.is_equal_approx(Transform3D.IDENTITY):
				push_error("Missing tree transform. Check the rendering device.")
				game.finish(1)
				return
			var gap := _highest(arena, xf, rim)
			high = maxf(high, gap)
			checked += 1
			if gap > 0.0:
				exposed += 1
				print("Above ground at ", xf.origin, " by ", gap, " m, far mesh ", batch.visibility_range_begin > 0.0)
	print("ROOTS checked=", checked, " exposed=", exposed, " highest_m=", snappedf(high, 0.001))
	if checked == 0 or exposed > 0:
		push_error("Check the trunk bases against the terrain")
		game.finish(1)
		return
	game.finish()


# Branchwork emits each quad as two triangles. Its first two indices
# trace the starting ring until it closes at the UV seam.
func _rim(mesh: Mesh) -> PackedVector3Array:
	var data := mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = data[Mesh.ARRAY_INDEX]
	var rim := PackedVector3Array([vertices[indices[0]]])
	for i in range(0, indices.size(), 6):
		rim.append(vertices[indices[i + 1]])
		if rim[-1].distance_to(rim[0]) < 0.0001:
			return rim
	push_error("Could not find the base of the trunk")
	return rim


# Both the edge and the ground are linear inside a triangle. Maxima occur
# at the rim vertices or at a grid crossing (X, Z or the X+Z diagonal).
func _highest(arena: Node, xf: Transform3D, rim: PackedVector3Array) -> float:
	var peak := -INF
	for i in rim.size() - 1:
		var a := xf * rim[i]
		var b := xf * rim[i + 1]
		var cuts: Array[float] = [0.0, 1.0]
		_crossings(cuts, a.x, b.x)
		_crossings(cuts, a.z, b.z)
		_crossings(cuts, a.x + a.z, b.x + b.z)
		for t in cuts:
			var p := a.lerp(b, t)
			var surface := Drift.seat(arena, Vector2(p.x, p.z), 0, 1)
			peak = maxf(peak, p.y - surface.origin.y)
	return peak


func _crossings(cuts: Array[float], a: float, b: float) -> void:
	for line in range(floori(minf(a, b)) + 1, ceili(maxf(a, b))):
		cuts.append((line - a) / (b - a))
