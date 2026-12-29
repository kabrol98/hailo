extends RefCounted
## Paths across a whole navmesh. NavigationServer3D.map_get_path() gives up
## after 4096 polygons and hands back a path to wherever it had got to. A
## campaign zone has two or three times that, and where the way to a place
## starts by leading away from it (up onto a cliff path, over an arch) the
## search spends them all at the foot of the wall below it.

## More than any zone's navmesh has; enemies' agents use it too (enemy.gd).
const MAX_POLYGONS := 32768


static func path(map: RID, from: Vector3, to: Vector3) -> PackedVector3Array:
	var q := NavigationPathQueryParameters3D.new()
	q.map = map
	q.start_position = from
	q.target_position = to
	q.path_search_max_polygons = MAX_POLYGONS
	var res := NavigationPathQueryResult3D.new()
	NavigationServer3D.query_path(q, res)
	return res.path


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
## below to step down to.
static func foothold(map: RID, at: Vector3) -> Vector3:
	var near := NavigationServer3D.map_get_closest_point(map, at)
	if near.y < at.y + 2.0:
		return near
	for drop in range(2, 22, 2):
		var c := NavigationServer3D.map_get_closest_point(map, at + Vector3.DOWN * drop)
		if c.y < at.y and Vector2(c.x - at.x, c.z - at.z).length() < 5.0:
			return c
	return near
