extends Node
## Navigation test: checks that enemies can walk from every spawn point to the
## player spawn and to both ammo caches on the baked navmesh. Run headless,
## once per level:
##   godot --headless -- --navtest --level=desert
## Prints PASS / FAIL per check and exits with the number of failures.

var main: Node
var fails := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


func _check(name: String, ok: bool, detail := "") -> void:
	print("%s  %s%s" % ["PASS" if ok else "FAIL", name, ("  (" + detail + ")") if detail != "" else ""])
	if not ok:
		fails += 1


func _run() -> void:
	var arena: Node = main.arena
	var map: RID = arena.get_world_3d().navigation_map
	# the map takes the baked navmesh in on a background iteration; querying it
	# before the first sync logs an engine error, so wait for the iteration id
	var waited := 0
	while waited < 600 and NavigationServer3D.map_get_iteration_id(map) == 0:
		await get_tree().physics_frame
		waited += 1
	while waited < 600 and NavigationServer3D.map_get_closest_point(map, arena.player_spawn) == Vector3.ZERO:
		await get_tree().physics_frame
		waited += 1
	var targets := {"player spawn": arena.player_spawn}
	for c in get_tree().get_nodes_in_group("ammo_cache"):
		targets["%s cache" % c.family] = c.global_position
	print("Level: %s" % main.Levels.current)
	for name in targets:
		var goal: Vector3 = NavigationServer3D.map_get_closest_point(map, targets[name])
		_check("%s is on the navmesh" % name, goal.distance_to(targets[name]) < 2.5, "%.1f m off" % goal.distance_to(targets[name]))
		for i in arena.spawn_points.size():
			var sp: Vector3 = arena.spawn_points[i]
			var from := NavigationServer3D.map_get_closest_point(map, sp + Vector3.UP * arena.height_at(sp.x, sp.z))
			var path := NavigationServer3D.map_get_path(map, from, goal, true)
			var end: Vector3 = path[path.size() - 1] if path.size() > 0 else from
			_check("spawn %d reaches the %s" % [i, name], path.size() > 1 and end.distance_to(goal) < 1.5,
				"%d points, ends %.1f m away" % [path.size(), end.distance_to(goal)])
	print("NAVTEST DONE: %d failure(s)" % fails)
	get_tree().quit(fails)
