extends RefCounted
## The roof of a passage. A zone's ground is a heightfield, so a tunnel is a cut
## open to the sky until this puts the lost ground back over it: the land as it
## was on top (arena.land_at()), an arched rock ceiling underneath, broken off
## ragged where the passage comes out. In the terrain's own material, so the
## seams don't show.

var arena: Node
var area: Rect2
var _top := {}      # Vector2i -> height, every corner of the lid


func covers(p: Vector2, margin := 0.0) -> bool:
	if not area.grow(margin).has_point(p):
		return false
	var c := Vector2i(roundi(p.x), roundi(p.y))
	var m := ceili(margin)
	for dz in range(-m, m + 1):
		for dx in range(-m, m + 1):
			if _top.has(c + Vector2i(dx, dz)):
				return true
	return false


## The lid's height over `p`, or -INF where there is none.
func top_at(p: Vector2) -> float:
	return _top.get(Vector2i(roundi(p.x), roundi(p.y)), -INF)


## Put a roof over the cuts inside `rect`, `tall` metres over their floor.
func build(a: Node, rect: Rect2, tall: float, seed_v: int) -> void:
	arena = a
	area = rect
	var noise := FastNoiseLite.new()
	noise.seed = seed_v
	noise.frequency = 0.16
	noise.fractal_octaves = 3
	var under := {}
	var x0 := int(rect.position.x)
	var z0 := int(rect.position.y)
	var x1 := int(rect.end.x)
	var z1 := int(rect.end.y)
	var tops := {}
	var gap := {}
	for z in range(z0, z1 + 1):
		for x in range(x0, x1 + 1):
			var c := Vector2i(x, z)
			var land: float = a.land_at(x, z)
			var here: float = a.height_at(x, z)
			var cd: float = a._at(a._cut_d, x, z)
			var floor_y: float = a._at(a._cut_y, x, z)
			var wide := clampf(-cd / 3.0, 0.0, 1.0)
			var arch := floor_y + tall * (0.62 + 0.38 * sqrt(wide)) - maxf(cd, 0.0) * 1.1 + noise.get_noise_2d(x, z) * 1.1
			gap[c] = land - here
			# thick enough to stand on, and to look it
			if land - arch < 1.3 and cd < 1.2:
				gap[c] = -1.0
				tops[c] = land
				under[c] = arch
				continue
			tops[c] = land if land - here > 0.25 else here - 0.12
			under[c] = minf(arch, land - 1.2)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var faces := PackedVector3Array()
	var cells := {}
	for z in range(z0, z1):
		for x in range(x0, x1):
			var most := -1.0
			var ok := true
			for o: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
				var g: float = gap[Vector2i(x, z) + o]
				most = maxf(most, g)
				ok = ok and g >= 0.0 - 0.5
			if ok and most > 0.25:
				cells[Vector2i(x, z)] = true
	var n_top := func(c: Vector2i) -> Vector3:
		return Vector3(a.land_at(c.x - 1, c.y) - a.land_at(c.x + 1, c.y), 2.0, a.land_at(c.x, c.y - 1) - a.land_at(c.x, c.y + 1)).normalized()
	var ragged := func(c: Vector2i) -> Vector3:
		return Vector3(noise.get_noise_2d(c.x * 3.1, c.y * 3.1), 0, noise.get_noise_2d(c.x * 3.1 + 80.0, c.y * 3.1)) * 0.55
	var normals := {}
	for c: Vector2i in cells:
		for o: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
			var v := c + o
			if normals.has(v):
				continue
			normals[v] = n_top.call(v)
			_top[v] = tops[v]
	var up := func(c: Vector2i) -> Vector3: return Vector3(c.x, tops[c], c.y)
	var dn := func(c: Vector2i) -> Vector3: return Vector3(c.x, under[c], c.y) + ragged.call(c)
	var put := func(p: Vector3, n: Vector3, soil: Color) -> void:
		st.set_normal(n)
		st.set_color(soil)
		st.add_vertex(p)
		faces.append(p)
	for c: Vector2i in cells:
		var q := [c, c + Vector2i(1, 0), c + Vector2i(0, 1), c + Vector2i(1, 1)]
		for t: Array in [[0, 1, 2], [1, 3, 2]]:
			for k: int in t:
				put.call(up.call(q[k]), normals[q[k]], Color(0, 0, 0))
		for t: Array in [[0, 2, 1], [1, 2, 3]]:
			var p0: Vector3 = dn.call(q[t[0]])
			var p1: Vector3 = dn.call(q[t[1]])
			var p2: Vector3 = dn.call(q[t[2]])
			var n := (p2 - p0).cross(p1 - p0).normalized()
			for p: Vector3 in [p0, p1, p2]:
				put.call(p, n, Color(0, 0.35, 0))
		# broken edges, where the roof stops over open air
		for e: Array in [[Vector2i(0, -1), 0, 1], [Vector2i(0, 1), 3, 2], [Vector2i(-1, 0), 2, 0], [Vector2i(1, 0), 1, 3]]:
			if cells.has(c + e[0]):
				continue
			var a0: Vector3 = up.call(q[e[1]])
			var b0: Vector3 = up.call(q[e[2]])
			var a1: Vector3 = dn.call(q[e[1]])
			var b1: Vector3 = dn.call(q[e[2]])
			var steps := maxi(int((a0.y - a1.y) / 2.0), 1)
			var out := Vector3(e[0].x, 0, e[0].y)
			for s in steps:
				var u0 := float(s) / steps
				var u1 := float(s + 1) / steps
				var row := []
				for pair: Array in [[a0, a1, u0], [b0, b1, u0], [a0, a1, u1], [b0, b1, u1]]:
					var p: Vector3 = (pair[0] as Vector3).lerp(pair[1], pair[2])
					var bulge := noise.get_noise_3d(p.x * 2.0, p.y * 2.0, p.z * 2.0) * 1.3 * sin(PI * float(pair[2]))
					row.append(p + out * bulge)
				for t: Array in [[0, 2, 1], [1, 2, 3]]:
					var n: Vector3 = (row[t[2]] - row[t[0]]).cross(row[t[1]] - row[t[0]]).normalized()
					for k: int in t:
						put.call(row[k], n, Color(0, 0.1, 0))
	if cells.is_empty():
		return
	st.index()
	var mi := MeshInstance3D.new()
	mi.name = "Overhang"
	mi.mesh = st.commit()
	mi.material_override = a.site.soil if a.site != null and a.site.soil != null else a.mats.rock
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
	a.deco.add_child(mi)
	var body := StaticBody3D.new()
	body.set_meta(&"surface", &"stone")
	var cs := CollisionShape3D.new()
	var sh := ConcavePolygonShape3D.new()
	sh.backface_collision = true
	sh.set_faces(faces)
	cs.shape = sh
	body.add_child(cs)
	a.nav_region.add_child(body)
