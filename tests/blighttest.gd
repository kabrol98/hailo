extends Node
## The look of the blight (scripts/campaign/blight.gd, environment/vessels.gd):
## the veins lie where they always have, on the ground as it is drawn, paving
## included, one draw call and at most three times the flat strips' triangles a
## pocket; they have a body, go under kerbs and don't bury each other; the
## wreck's are the flat strips, bit for bit; veins and spores are as strong as
## the blight; and all of it takes one number from the game's random stream.
##   godot --headless --fixed-fps 60 -- --test=blighttest --zone=<id>
## Prints PASS / FAIL per check, then "BLIGHTTEST DONE: N failure(s)".

const Blight = preload("res://scripts/campaign/blight.gd")
const Vessels = preload("res://scripts/environment/vessels.gd")

var main: Node
var fails := 0
var ship := false
var paved := 0
var crossings := 0


func _ready() -> void:
	_run.call_deferred()


func _check(name: String, ok: bool, detail := "") -> void:
	print("%s  %s%s" % ["PASS" if ok else "FAIL", name, ("  (" + detail + ")") if detail != "" else ""])
	if not ok:
		fails += 1


func _run() -> void:
	main.start_game()
	main.waves.process_mode = Node.PROCESS_MODE_DISABLED
	main.campaign.director.disable()
	await get_tree().physics_frame
	ship = main.arena.biome == "ship"
	var b: Node = main.campaign.blight
	_veins(b)
	_ground()
	_stream(b)
	_edge(b)
	await _strength(b)
	await _spores(b)
	print("BLIGHTTEST DONE: %d failure(s)" % fails)
	main.test_finished(fails)


## The flat strips as they were first drawn: their points and widths, and for
## the wreck the triangles themselves. The way is worked out here once more, so
## that a change of the private stream in blight.gd shows.
func _strips(b: Node) -> Dictionary:
	var arena: Node = main.arena
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var all := {}
	for spec in arena.blight_pockets():
		var poly := PackedVector2Array(spec.poly)
		var owner = main.campaign.by_id.get("%s.%s" % [main.campaign.zone, spec.hive])
		var lo := poly[0]
		var hi := poly[0]
		var area := 0.0
		for i in poly.size():
			lo = lo.min(poly[i])
			hi = hi.max(poly[i])
			area += poly[i].cross(poly[(i + 1) % poly.size()]) * 0.5
		var count := mini(320, int(absf(area) / 180.0))
		var out := {"paths": [], "verts": PackedVector3Array(), "cols": PackedColorArray()}
		var tries := 0
		while out.paths.size() < count and tries < count * 6:
			tries += 1
			var p: Vector2
			if owner != null and rng.randf() < 0.6:
				var turn := rng.randf() * TAU
				var r := sqrt(rng.randf()) * 60.0
				p = Vector2(owner.center.x, owner.center.z) + Vector2(cos(turn), sin(turn)) * r
			else:
				p = Vector2(rng.randf_range(lo.x, hi.x), rng.randf_range(lo.y, hi.y))
			if absf(p.x) > arena.half - 2.0 or absf(p.y) > arena.half - 2.0 or not Geometry2D.is_point_in_polygon(p, poly) or (not arena.bare(p) if arena.has_method("bare") else arena.height_at(p.x, p.y) < b.shallows()):
				continue
			_strip(p, rng, out)
		all[str(spec.id)] = out
	return all


func _strip(p: Vector2, rng: RandomNumberGenerator, out: Dictionary) -> void:
	var dir := rng.randf() * TAU
	var w := rng.randf_range(0.1, 0.22)
	var n := rng.randi_range(3, 5)
	var a := p
	var points := PackedVector2Array([a])
	for i in n:
		dir += rng.randf_range(-0.6, 0.6)
		var b := a + Vector2(cos(dir), sin(dir)) * rng.randf_range(0.7, 1.4)
		var side := Vector2(-sin(dir), cos(dir))
		var wide := [w * (1.0 - float(i) / n), w * (1.0 - float(i + 1) / n)]
		for k in [0, 1, 2, 1, 3, 2]:
			var q: Vector2 = (a if k < 2 else b) + side * wide[k / 2] * (1.0 if k % 2 == 0 else -1.0)
			out.verts.append(Vector3(q.x, main.arena.height_at(q.x, q.y) + 0.06, q.y))
			out.cols.append(Color(float(k % 2), 1, 1, 1.0 - 0.6 * float(i + k / 2) / n))
		a = b
		points.append(a)
	out.paths.append(points)


func _veins(b: Node) -> void:
	var old := _strips(b)
	var drawn := b.get_children().filter(func(n: Node) -> bool: return n is MeshInstance3D)
	_check("one mesh a pocket, and nothing else but the spores", drawn.size() == b.pockets.size() and b.get_child_count() == drawn.size() + 1)
	_check("no light, no collider", b.find_children("*", "Light3D", true, false).is_empty() and b.find_children("*", "CollisionObject3D", true, false).is_empty())
	for pk in b.pockets:
		var mesh: ArrayMesh = pk.mesh.mesh
		var was: Dictionary = old[pk.id]
		var arr := mesh.surface_get_arrays(0)
		_check("%s: one surface in the blight's colour, no shadow" % pk.id, mesh.get_surface_count() == 1 and pk.mat.get_shader_parameter("tint") == Blight.VEIN_COL
			and pk.mesh.material_override == pk.mat and pk.mesh.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
		if ship:
			_check("%s: the wreck's ichor is what it was, %d corners" % [pk.id, was.verts.size()], arr[Mesh.ARRAY_VERTEX] == was.verts and _same(arr[Mesh.ARRAY_COLOR], was.cols)
				and pk.mat.shader.resource_path == "res://scripts/environment/ichor.gdshader")
			continue
		var tris: int = arr[Mesh.ARRAY_INDEX].size() / 3
		_check("%s: %d veins, %d triangles, at most three times the strips'" % [pk.id, was.paths.size(), tris], tris > 0 and tris <= was.verts.size())
		_lie(pk.id, was.paths, arr)
	if not ship:
		_check("some of them do run over each other", crossings > 0, "%d" % crossings)
		var relief: Texture2D = b.pockets[0].mat.get_shader_parameter("relief")
		_check("the relief of the roots is there, with its smaller sizes", relief != null and relief.get_width() == 512 and relief.get_height() == 2048 and relief.get_image().has_mipmaps())
	if main.arena.get("slabs") != null:
		_check("some of it lies on paving", paved > 100, "%d corners" % paved)


## Colours are stored in a byte a channel.
func _same(a: PackedColorArray, b: PackedColorArray) -> bool:
	for i in a.size():
		if a[i].to_rgba32() != b[i].to_rgba32() and absf(a[i].a - b[i].a) > 0.005:
			return false
	return a.size() == b.size()


## A mesh taken apart again: for every vessel its rows' middles in order, each
## {at, radius, out, kerb, over}, and all its corners.
func _apart(arr: Array) -> Array:
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var out: Array = []
	for i in verts.size():
		var row: float = arr[Mesh.ARRAY_TEX_UV2][i].y
		if arr[Mesh.ARRAY_TEX_UV][i].x != 0.0:
			out[-1].corners.append(i)
			continue
		if row == 0.0:
			out.append({"rows": [], "corners": []})
		var over: Array = []
		for custom: int in [Mesh.ARRAY_CUSTOM2, Mesh.ARRAY_CUSTOM3]:
			over.append(Vector4(arr[custom][i * 4], arr[custom][i * 4 + 1], arr[custom][i * 4 + 2], arr[custom][i * 4 + 3]))
		out[-1].corners.append(i)
		out[-1].rows.append({"at": Vector2(verts[i].x, verts[i].z), "flow": arr[Mesh.ARRAY_CUSTOM0][i * 4], "radius": arr[Mesh.ARRAY_CUSTOM0][i * 4 + 1],
			"out": arr[Mesh.ARRAY_CUSTOM0][i * 4 + 2], "kerb": arr[Mesh.ARRAY_CUSTOM1][i * 4 + 3], "over": over})
	return out


## Every vessel runs through every point of its old path, either way round, its
## corners lie on the ground, and it has a body.
func _lie(id: String, paths: Array, arr: Array) -> void:
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var veins := _apart(arr)
	var off := 0.0
	var up := 0.0
	var whole := 0
	var kerbs := 0
	var missed := 0
	var near := 0.0
	var thin := 0
	for k in mini(veins.size(), paths.size()):
		var points: PackedVector2Array = paths[k]
		var rows: Array = veins[k].rows
		var way := points.duplicate()
		if rows[0].at.distance_to(points[0]) > rows[0].at.distance_to(points[-1]):
			way.reverse()
		var i := 0
		for row in rows:
			if i < way.size() and row.at.distance_to(way[i]) < 0.002:
				i += 1
		off = maxf(off, maxf(rows[0].at.distance_to(way[0]), rows[-1].at.distance_to(way[-1])))
		var thickest := 0.0
		for row in rows:
			thickest = maxf(thickest, row.radius)
		whole += 1 if i == way.size() and rows[0].out == 0.0 and rows[-1].out == 0.0 and rows[0].flow < rows[-1].flow else 0
		thin += 1 if thickest > 0.0 and rows[0].radius < 0.5 * thickest and rows[-1].radius < 0.5 * thickest else 0
		if rows[0].flow < 15.0:
			near = maxf(near, thickest)
		# wherever its middle steps on or off the paving, a row on each side
		for j in rows.size() - 1:
			if _slab(rows[j].at) != _slab(rows[j + 1].at):
				kerbs += 1
				missed += 0 if rows[j].at.distance_to(rows[j + 1].at) < 0.06 and absf(rows[j].kerb) < 0.05 and absf(rows[j + 1].kerb) < 0.05 and rows[j].kerb * rows[j + 1].kerb < 0.0 else 1
	for v in verts:
		up = maxf(up, absf(v.y - _drawn(v.x, v.z)))
		paved += 1 if _slab(Vector2(v.x, v.z)) else 0
	_check("%s: through every point of the old paths, and no others, both ends under the ground, light running from the heart" % id,
		veins.size() == paths.size() and whole == paths.size() and off < 0.002, "%d of %d" % [whole, paths.size()])
	_check("%s: on the drawn ground" % id, up < 0.002, "%.4f m off it" % up)
	_check("%s: they have a body, thinning to both ends" % id, near > 0.07 and thin == paths.size(), "trunk up to %.3f m by the hive" % near)
	if main.arena.get("slabs") != null:
		_check("%s: a row on each side of every kerb" % id, missed == 0, "%d kerbs" % kerbs)
	# a vessel drawn over an earlier one has it on record, where it is
	var crossed := 0
	var known := 0
	for j in veins.size():
		for i in j:
			if veins[i].rows[0].at.distance_to(veins[j].rows[0].at) > 16.0:
				continue
			var x: Variant = _meet(veins[i].rows, veins[j].rows)
			if x == null:
				continue
			var row: Dictionary = veins[j].rows[0]
			var set_: Array = row.over.filter(func(c: Vector4) -> bool: return c.x != 0.0 or c.y != 0.0)
			var here := set_.any(func(c: Vector4) -> bool: return absf(c.z + Vector2(c.x, c.y).dot(x - row.at)) < 1.0)
			crossed += 1
			known += 1 if here or set_.size() == 2 else 0
	_check("%s: a vessel knows the earlier ones it runs over" % id, known == crossed, "%d of %d" % [known, crossed])
	crossings += crossed


## Where two vessels cross with the lower one above the ground, or null.
func _meet(a: Array, b: Array) -> Variant:
	for i in a.size() - 1:
		for k in b.size() - 1:
			var x: Variant = Geometry2D.segment_intersects_segment(a[i].at, a[i + 1].at, b[k].at, b[k + 1].at)
			if x != null and a[i].out > 0.2 and a[i + 1].out > 0.2:
				return x
	return null


func _slab(p: Vector2) -> bool:
	return main.arena.get("slabs") != null and main.arena.slabs.any(func(s: Array) -> bool: return s[0].has_point(p))


## The height of the terrain's own triangles at a point, or of the paving over
## them.
func _drawn(x: float, z: float) -> float:
	var half: int = main.arena.grid_half
	var a := Vector2(floorf(x), floorf(z))
	var ix := int(a.x) + half
	var iz := int(a.y) + half
	var n := half * 2 + 1
	var h: PackedFloat32Array = main.arena.heights
	var corner := [Vector3(a.x, h[iz * n + ix], a.y), Vector3(a.x + 1, h[iz * n + ix + 1], a.y),
		Vector3(a.x, h[(iz + 1) * n + ix], a.y + 1), Vector3(a.x + 1, h[(iz + 1) * n + ix + 1], a.y + 1)]
	var plane := Plane(corner[0], corner[1], corner[2]) if x - a.x + z - a.y < 1.0 else Plane(corner[1], corner[3], corner[2])
	var y: float = plane.intersects_ray(Vector3(x, 1000, z), Vector3.DOWN).y
	return maxf(y, main.arena.PAVE) if _slab(Vector2(x, z)) else y


## _drawn() takes the terrain to be split from the far corner to the near one:
## if arena._terrain_mesh() ever cuts it the other way, both it and
## Vessels.ground() are wrong.
func _ground() -> void:
	# a square that is drawn on every level: the one you start on (the Hulk
	# leaves out what is inside its walls)
	var ix: int = floori(main.arena.player_spawn.x) + int(main.arena.grid_half)
	var iz: int = floori(main.arena.player_spawn.z) + int(main.arena.grid_half)
	var mesh: ArrayMesh = main.arena._terrain_mesh(ix, iz, ix + 1, iz + 1)
	var arr := mesh.surface_get_arrays(0)
	_check("the terrain is cut the way the veins take it to be", Array(arr[Mesh.ARRAY_INDEX]) == [0, 1, 2, 1, 3, 2])


## A second blight beside the first, for what it takes from the global stream:
## the emitter's one randi().
func _stream(b: Node) -> void:
	seed(77)
	randi()
	var want := randi()
	seed(77)
	var other := Blight.new()
	other.campaign = main.campaign
	main.add_child(other)
	other.setup()
	_check("the blight takes one number from the random stream", randi() == want)
	var same: bool = other.pockets.size() == b.pockets.size()
	for i in other.pockets.size():
		same = same and other.pockets[i].mesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] == b.pockets[i].mesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	_check("and is the same every time", same)
	other.free()


## Walking into the blight and out of it switches the spores on and off, and
## takes nothing from the global stream.
func _edge(b: Node) -> void:
	var spot := _middle(b.pockets[0])
	seed(77)
	var want := randi()
	seed(77)
	var on: Array = []
	for at: Vector3 in [_clean(b), spot, _clean(b), spot, _clean(b)]:
		main.player.global_position = at + Vector3.UP * 60.0
		b._process(0.0)
		on.append(b.spores.emitting)
	_check("walking in and out of it takes nothing from the random stream", randi() == want and on == [false, true, false, true, false], str(on))


func _middle(pk: Dictionary) -> Vector3:
	var spot := Vector3.ZERO
	for v in pk.poly:
		spot += Vector3(v.x, 0, v.y) / pk.poly.size()
	return spot


func _clean(b: Node) -> Vector3:
	var at := Vector3.ZERO
	while b.level_at(at) > 0.0:
		at.z += 5.0
	return at


func _strength(b: Node) -> void:
	var pk: Dictionary = b.pockets[0]
	_check("whole, the veins are whole", pk.mat.get_shader_parameter("strength") == 1.0 and pk.mesh.visible)
	b.reduce(pk.id, 0.5)
	var steps := 0
	var true_all := true
	while pk.level > 0.5 and steps < 600:
		await get_tree().process_frame
		steps += 1
		true_all = true_all and pk.mat.get_shader_parameter("strength") == pk.level and pk.mesh.visible
	_check("they fade as it recedes, half of it in %.1f s" % (Blight.RECEDE_TIME * 0.5), true_all and absf(steps / 60.0 - Blight.RECEDE_TIME * 0.5) < 0.1, "%d frames" % steps)
	b.reduce(pk.id, 1.0)
	while pk.level > 0.0 and steps < 1200:
		await get_tree().process_frame
		steps += 1
	_check("and are gone with it, the others' as they were", not pk.mesh.visible and b.pockets.slice(1).all(func(o: Dictionary) -> bool: return o.mesh.visible and o.mat.get_shader_parameter("strength") == 1.0))


func _spores(b: Node) -> void:
	var p: CPUParticles3D = b.spores
	var ramp: Gradient = p.color_ramp
	_check("90 spores, 7 s each, in the box they had", p.amount == 90 and p.lifetime == 7.0 and p.preprocess == 7.0 and p.emission_box_extents == Vector3(18, 4, 18) and not p.local_coords)
	_check("in their colour", ramp.sample(0.5).is_equal_approx(Blight.SPORE_COL) and ramp.sample(0.0).a == 0.0 and ramp.sample(1.0).a == 0.0)
	var mat: Material = p.mesh.surface_get_material(0)
	if ship:
		_check("the wreck's are the ones it had", p.mesh is SphereMesh and is_equal_approx(p.mesh.radius, 0.04) and is_equal_approx(p.mesh.height, 0.08) and p.mesh.radial_segments == 6 and p.mesh.rings == 3 and mat is StandardMaterial3D)
	else:
		_check("a spore is two triangles", p.mesh is QuadMesh and p.mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX].size() == 6)
	var pk: Dictionary = b.pockets[1]
	var spot := _middle(pk)
	var clean := _clean(b)
	for row in [[clean, 1.0, false], [spot, 1.0, true], [spot, 0.5, true], [clean, 1.0, false]]:
		pk.level = row[1]
		pk.target = row[1]
		main.player.global_position = row[0] + Vector3.UP * 60.0
		for i in 3:
			await get_tree().process_frame
		_check("at %d %% where the player stands %s" % [100.0 * row[1] if row[2] else 0.0, "they drift, as strong" if row[2] else "there are none"],
			p.visible == row[2] and p.emitting == row[2] and (not row[2] or absf(_shown(mat) - row[1]) < 0.001))


func _shown(mat: Material) -> float:
	return mat.albedo_color.a if mat is StandardMaterial3D else mat.get_shader_parameter("strength")
