extends RefCounted
## A navmesh path of any length. NavigationServer3D.map_get_path() gives up
## after 4096 polygons and returns the way to the nearest place it had reached
## by then: across a folded valley that is the foot of a cliff right under
## the goal, and whoever follows it stands there for good.


static func between(map: RID, from: Vector3, to: Vector3) -> PackedVector3Array:
	var q := NavigationPathQueryParameters3D.new()
	q.map = map
	q.start_position = from
	q.target_position = to
	q.path_search_max_polygons = 0
	var res := NavigationPathQueryResult3D.new()
	NavigationServer3D.query_path(q, res)
	return res.path
