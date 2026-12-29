extends RefCounted
## Finding a place on the navmesh of ground with cliffs and floors above
## floors, where the nearest point may be on the wrong one. (Paths of any
## length: long_path.gd.)


## Where on the navmesh an enemy sent in at `at`, near `from`, lands: there, or
## at `from` itself when `at` is over the edge of whatever `from` stands on (a
## cliff path, a roof). Both on the ground.
static func landing(map: RID, at: Vector3, from: Vector3) -> Vector3:
	if NavigationServer3D.map_get_iteration_id(map) == 0:
		return at
	var p := NavigationServer3D.map_get_closest_point(map, at)
	if absf(p.y - from.y) > 2.0 and absf(at.y - from.y) > 2.0:
		return NavigationServer3D.map_get_closest_point(map, from)
	return p


## Cut `nm` down to the ground connected with `from`. Sculpted rock leaves
## hundreds of scraps no path leads to (a ledge, the top of a boulder), and
## "the nearest point on the navmesh" is then as likely to be one of those.
static func trim(nm: NavigationMesh, from: Vector3) -> void:
	var verts := nm.get_vertices()
	var ids := {}
	var weld := PackedInt32Array()
	for v in verts:
		var k := Vector3i((v * 100.0).round())
		weld.append(ids.get_or_add(k, ids.size()))
	var n := nm.get_polygon_count()
	var polys: Array[PackedInt32Array] = []
	var edges := {}
	var near := 1e9
	var start := -1
	for i in n:
		var p := nm.get_polygon(i)
		polys.append(p)
		var mid := Vector3.ZERO
		for j in p.size():
			mid += verts[p[j]] / p.size()
			var a := weld[p[j]]
			var b := weld[p[(j + 1) % p.size()]]
			var e := Vector2i(mini(a, b), maxi(a, b))
			if edges.has(e):
				edges[e].append(i)
			else:
				edges[e] = [i]
		var d := mid.distance_squared_to(from)
		if d < near:
			near = d
			start = i
	if start < 0:
		return
	var seen := PackedByteArray()
	seen.resize(n)
	seen[start] = 1
	var open := [start]
	while not open.is_empty():
		var p := polys[open.pop_back()]
		for j in p.size():
			var a := weld[p[j]]
			var b := weld[p[(j + 1) % p.size()]]
			for o: int in edges[Vector2i(mini(a, b), maxi(a, b))]:
				if seen[o] == 0:
					seen[o] = 1
					open.append(o)
	nm.clear_polygons()
	for i in n:
		if seen[i] == 1:
			nm.add_polygon(polys[i])


## Where a walk from `at` begins: the nearest point on the map, unless that is
## overhead (someone fell onto a ledge under a cliff's rim) and there is ground
## below to step down to (9 m aside: the jungle gorge's wall leans that far).
static func foothold(map: RID, at: Vector3) -> Vector3:
	var near := NavigationServer3D.map_get_closest_point(map, at)
	if near.y < at.y + 2.0:
		return near
	for drop in range(2, 22, 2):
		var c := NavigationServer3D.map_get_closest_point(map, at + Vector3.DOWN * drop)
		if c.y < at.y and Vector2(c.x - at.x, c.z - at.z).length() < 9.0:
			return c
	return near
