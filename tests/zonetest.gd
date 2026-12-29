extends Node
## Campaign zone test: on each baked navmesh (one per enemy size, see
## arena._bake_nav()), every point of interest the zone lists (zone.pois())
## and both ammo caches are on the navmesh and reachable from the landing zone,
## and the navmesh has no edge shared by more than two polygons (Godot logs
## those as "edge errors" when the map syncs). Run headless, once per zone:
##   godot --headless -- --test=zonetest --zone=jungle
## Prints PASS / FAIL per check and exits with the number of failures.

const EnemyScript = preload("res://scripts/enemy.gd")
const LongPath = preload("res://scripts/long_path.gd")
## A post can snap inside a new heart on the sidewalk, to a roof above
## solid cover in the desert, or to a disconnected ridge in Frost.
const SEED_SITES := {
	"meridian": Vector3(-90, 0, 41),
	"desert": Vector3(56, 0, 98),
	"frost": Vector3(20, 0, -122),
}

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
	_check("a zone is loaded", main.Zones.current != "" and arena.has_method("pois"))
	if fails > 0:
		main.test_finished(fails)
		return
	print("Zone: %s" % main.Zones.current)
	if SEED_SITES.has(main.Zones.current):
		# A cold load can arrive before either map's first synchronization.
		var events: Node = main.campaign.events
		var at := _ground(arena, SEED_SITES[main.Zones.current])
		# On the ridge, also cover the case where only the guards survived.
		var hp := 0.0 if main.Zones.current == "frost" else 180.0
		events.load_state({"grown": [{"at": at, "heart": hp, "id": "event.hive.1",
			"squad": [{"i": 0}, {"i": 1}, {"i": 2}]}]})
		_check("saving during startup retains the hive", events.save_state().grown.size() == 1)
	for defense in main.campaign.holdouts:
		_check_defense(defense)
	# the boss's signature unlock is a real catalogue item
	if arena.has_method("apex"):
		var Progression = preload("res://scripts/campaign/progression.gd")
		var a: Dictionary = arena.apex()
		var u := str(a.get("unlock", ""))
		_check("the apex unlock '%s' is in the catalogue" % u, u == "" or Progression.ITEMS.has(u))
	var pois: Dictionary = arena.pois()
	var targets := pois.duplicate()
	if arena.has_method("upper_pois"):
		targets.merge(arena.upper_pois())   # storeys over the ground
	for c in get_tree().get_nodes_in_group("ammo_cache"):
		targets["%s cache" % c.family] = c.global_position
	var start: Vector3 = pois.landing
	var all := targets.size()
	for m in arena.nav_maps:
		var map: RID = m.map
		# and what only the smaller enemies climb to
		if targets.size() == all and arena.has_method("small_pois"):
			targets.merge(arena.small_pois())
		elif targets.size() > all:
			for name in arena.small_pois():
				targets.erase(name)
		var nm: NavigationMesh = m.mesh
		var tag := "nav r %.2f x %.2f m: " % [nm.agent_radius, nm.agent_height]
		print(tag + "%d polygons, %d vertices" % [nm.get_polygon_count(), nm.get_vertices().size()])
		if _edge_errors(nm, tag) == 0:
			_check(tag + "no edge shared by 3+ polygons", true)
		# the map takes the navmesh in on a background sync; querying before it
		# logs an engine error
		var waited := 0
		while waited < 600 and (NavigationServer3D.map_get_iteration_id(map) == 0
				or NavigationServer3D.map_get_closest_point(map, start) == Vector3.ZERO):
			OS.delay_msec(5)   # at a fixed frame rate the frames outrun the thread that syncs the map
			await get_tree().physics_frame
			waited += 1
		var from := NavigationServer3D.map_get_closest_point(map, _ground(arena, start))
		for name in targets:
			var p: Vector3 = _ground(arena, targets[name])
			var goal := NavigationServer3D.map_get_closest_point(map, p)
			_check(tag + "%s is on the navmesh" % name, goal.distance_to(p) < 2.5, "%.1f m off" % goal.distance_to(p))
			# map_get_path() gives up after 4096 polygons and returns a partial
			# path; a zone's navmesh is much bigger than that
			var q := NavigationPathQueryParameters3D.new()
			q.map = map
			q.start_position = from
			q.target_position = goal
			q.path_search_max_polygons = 0
			var res := NavigationPathQueryResult3D.new()
			NavigationServer3D.query_path(q, res)
			var path := res.path
			var end: Vector3 = path[path.size() - 1] if path.size() > 0 else from
			_check(tag + "landing zone reaches %s" % name, path.size() > 1 and end.distance_to(goal) < 1.5,
				"%d points, ends %.1f m away at %s, goal %s" % [path.size(), end.distance_to(goal), end.round(), goal.round()])
		# bridges and passages: walked, not gone round
		if arena.has_method("ways"):
			for w: Array in arena.ways():
				if nm.agent_radius > 0.9 and not w[4]:
					continue   # not a bulwark's
				var over := LongPath.between(map, NavigationServer3D.map_get_closest_point(map, w[1]), NavigationServer3D.map_get_closest_point(map, w[2]))
				var length := 0.0
				for i in over.size() - 1:
					length += over[i].distance_to(over[i + 1])
				_check(tag + "the way %s is open" % w[0], not over.is_empty() and over[-1].distance_to(w[2]) < 2.0 and length < float(w[3]), "%.0f m" % length)
		# where uplinks and sabotage sites send their waves in from
		for o in main.campaign.objectives:
			if not o.kind in ["uplink", "sabotage"]:
				continue
			for a: Vector3 in o.approaches:
				var p := Vector3(a.x, arena.floor_at(a), a.z)
				var at := NavigationServer3D.map_get_closest_point(map, p)
				var path := LongPath.between(map, at, o.center)
				_check(tag + "%s: a wave at %s can walk in" % [o.id, a.round()], at.distance_to(p) < 1.6
					and not path.is_empty() and path[-1].distance_to(o.center) < 3.0,
					"%.1f m off the navmesh" % at.distance_to(p))
	# a patrol waits for good at a point it can't get within 2 m of
	for sq: Dictionary in arena.squads():
		for m: Dictionary in sq.members:
			for r: Vector3 in m.get("route", []):
				var p := Vector3(r.x, arena.floor_at(r), r.z)
				var big: bool = m.type == "bulwark"
				var c := NavigationServer3D.map_get_closest_point(EnemyScript.nav_map_for(arena.get_world_3d(), 0.85 if big else 0.5, 2.7 if big else 2.0), p)
				var off := Vector2(c.x - p.x, c.z - p.z).length()
				if off > 1.5:
					_check("%s: the %s can reach %s on its route" % [sq.id, m.type, r.round()], false, "%.1f m off the navmesh" % off)
	if arena.has_method("standable"):
		_no_traps(arena)
	if arena.get("SURVIVORS") != null:
		_survivors(arena)
	await _check_posts(arena)
	_chunk_bakes(arena)
	await _hollows(arena)
	if main.Zones.current == "jungle":
		# off the gorge's rim, on a knob of its wall: the bot jumped at the rim
		# 11 m up until the run ended, with the river below it
		var step: Vector3 = preload("res://scripts/nav.gd").foothold(arena.nav_maps[0].map, Vector3(57, -1, -63))
		_check("from the gorge's wall the way on is down to the river", step.y < -10.0, str(step))
	print("ZONETEST DONE: %d failure(s)" % fails)
	main.test_finished(fails)


## A zone with walls and ledges can leave a crevice between the two that you
## fall into and can't walk out of. Flat or hollow ground anywhere in the rooms
## has to have navmesh next to it (at its own height, not up on the ledge).
func _no_traps(arena: Node) -> void:
	var map: RID = arena.nav_maps[0].map
	var half := int(arena.half)
	var seen := 0
	var traps: Array = []
	for z in range(-half, half):
		for x in range(-half, half):
			var h: float = arena.height_at(x, z)
			var p := Vector3(x, h, z)
			if not arena.standable(p) or (arena.has_method("off_nav") and arena.off_nav(p)):
				continue
			var hollow := true
			for o: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				hollow = hollow and arena.height_at(x + o.x, z + o.y) >= h - 0.3
			if not hollow:
				continue
			seen += 1
			if NavigationServer3D.map_get_closest_point(map, p).distance_to(p) > 2.5:
				traps.append(p.round())
	_check("no crevice to fall into and not get out of (%d m² looked at)" % seen, seen > 0 and traps.is_empty(), str(traps.slice(0, 12)))


## The Hulk's side room: flat and clear for the people in it, open to someone on
## foot, and closed to every enemy.
func _survivors(arena: Node) -> void:
	var c: Vector3 = arena.SURVIVORS
	var space: PhysicsDirectSpaceState3D = main.get_viewport().world_3d.direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = CapsuleShape3D.new()
	(q.shape as CapsuleShape3D).radius = 0.4
	(q.shape as CapsuleShape3D).height = 1.8
	q.collision_mask = 1
	var lowest := INF
	var highest := -INF
	var blocked: Array = []
	for x in range(-7, 8):
		for z in range(-6, 7):
			var p := Vector3(c.x + x, arena.height_at(c.x + x, c.z + z), c.z + z)
			lowest = minf(lowest, p.y)
			highest = maxf(highest, p.y)
			q.transform = Transform3D(Basis.IDENTITY, p + Vector3.UP * 1.05)
			if not space.intersect_shape(q, 1).is_empty():
				blocked.append(p.round())
	_check("the survivors' room has 14 x 12 m of flat, clear floor", highest - lowest < 0.3 and absf(lowest - c.y) < 0.3 and blocked.is_empty(),
		"%.2f to %.2f m, blocked %s" % [lowest, highest, blocked.slice(0, 5)])
	# down the middle of the way in from the vent pocket
	var steep := 0.0
	var shut: Array = []
	var from := Vector2(-70, -76)
	var to := Vector2(c.x, c.z)
	var last := INF
	for i in 53:
		var at := from.lerp(to, i / 52.0)
		var y: float = arena.height_at(at.x, at.y)
		if last < INF:
			steep = maxf(steep, absf(y - last) / (from.distance_to(to) / 52.0))
		last = y
		q.transform = Transform3D(Basis.IDENTITY, Vector3(at.x, y + 1.15, at.y))
		if not space.intersect_shape(q, 1).is_empty():
			shut.append(Vector3(at.x, y, at.y).round())
	_check("you can walk into it", steep < 0.6 and shut.is_empty(), "steepest %.2f, blocked %s" % [steep, shut.slice(0, 5)])
	for n in arena.nav_maps:
		var near := NavigationServer3D.map_get_closest_point(n.map, c)
		_check("no enemy can walk to it", near.distance_to(c) > 12.0, "%.1f m" % near.distance_to(c))


## A path to the nearest navmesh point can look valid even when the
## actual spawn is inside cover. Match Squad.spawn's height and capsule.
func _check_posts(arena: Node) -> void:
	var world: World3D = arena.get_world_3d()
	var query := PhysicsShapeQueryParameters3D.new()
	query.collision_mask = 1 | EnemyScript.ENEMY_ONLY_LAYER
	var capsule := CapsuleShape3D.new()
	query.shape = capsule
	var blocked := PackedStringArray()
	var off_nav := PackedStringArray()
	var squads: Array = arena.squads()
	if SEED_SITES.has(main.Zones.current):
		var events: Node = main.campaign.events
		events._restore_grown()  # the world is paused in zonetest
		_check("the seed hive and its guards return after sync",
			events.grown.size() == 1 and events.grown[0].squad.roster.size() == 3)
		for hive in events.grown:
			squads.append({"id": hive.id, "members": hive.squad.roster, "hive": hive.at})
		await get_tree().physics_frame
	for sq in squads:
		for member in sq.members:
			var guard := EnemyScript.new()
			guard.setup(member.type, 1)
			capsule.radius = guard.radius
			capsule.height = guard.height
			var p: Vector3 = member.post
			p.y = arena.floor_at(p)
			var label := "%s %s at %s" % [sq.id, member.type, p]
			query.transform = Transform3D(Basis.IDENTITY, p + Vector3.UP * (0.3 + guard.height * 0.5))
			var hits := world.direct_space_state.intersect_shape(query, 1)
			if not hits.is_empty():
				blocked.append("%s overlaps cover at %s" % [label, hits[0].collider.global_position])
			if guard.speed > 0.0:
				var map := EnemyScript.nav_map_for(world, guard.radius, guard.height)
				var c := NavigationServer3D.map_get_closest_point(map, p)
				if Vector2(c.x - p.x, c.z - p.z).length() > 0.75 or absf(c.y - p.y) > 1.5:
					off_nav.append(label)
				if sq.has("hive"):
					var home := NavigationServer3D.map_get_closest_point(map, sq.hive)
					var path := NavigationServer3D.map_get_path(map, c, home, true)
					_check(label + " can return to the seed hive", not path.is_empty() and path[-1].distance_to(home) < 0.5)
			guard.free()
	_check("squad spawns clear solid cover", blocked.is_empty(), ", ".join(blocked))
	_check("mobile guards start on their navmesh", off_nav.is_empty(), ", ".join(off_nav))


## Campaign defenses have a bounded opener regardless of the zone tier.
## Check the actual queue used by the director, including difficulty scaling.
func _check_defense(h: Node) -> void:
	_check(h.id + " has its own wave plan", h.paced and h.wave_count == h.groups.size())
	if not h.paced:
		return
	var first: Array = h.composition(0, 1.0)
	_check(h.id + " opens with at most six light attackers", first.size() <= 6 and first.all(
		func(t): return t in ["stalker", "trooper"]))
	for i in h.wave_count:
		var group: Array = h.groups[i]
		for scale in [0.75, 1.0, 1.3, 1.5]:
			var queue: Array = h.composition(i, scale)
			var last_ok := true
			if group[1] != "":
				last_ok = group[1] in ["bulwark", "lancer"] and queue.pop_back() == group[1]
			_check("%s wave %d at %.2fx has only lights before its closer" % [h.id, i + 1, scale],
				last_ok and queue.size() == roundi(group[0] * scale) and queue.all(
					func(t): return t in ["stalker", "trooper"]))


func _ground(arena: Node, p: Vector3) -> Vector3:
	return Vector3(p.x, maxf(p.y, arena.height_at(p.x, p.z)), p.z)


## Edges (vertex pairs, keyed at the navigation map's 2.5 mm merge cell) that
## three or more polygons share: the cause of Godot's "edge error" warning.
## Prints each with its position, fails once, returns the count.
func _edge_errors(nm: NavigationMesh, tag: String) -> int:
	var verts := nm.get_vertices()
	var cell := 0.25 * float(ProjectSettings.get_setting("navigation/3d/merge_rasterizer_cell_scale"))
	var keys := PackedInt64Array()
	keys.resize(verts.size())
	for i in verts.size():
		var v := verts[i]
		keys[i] = (int(floor(v.x / cell)) & 0xFFFFF) | ((int(floor(v.y / cell)) & 0xFFFFF) << 21) | ((int(floor(v.z / cell)) & 0xFFFFF) << 42)
	var count := {}
	for pi in nm.get_polygon_count():
		var poly := nm.get_polygon(pi)
		for j in poly.size():
			var a := keys[poly[j]]
			var b := keys[poly[(j + 1) % poly.size()]]
			var e := str(mini(a, b)) + ":" + str(maxi(a, b))
			if not count.has(e):
				count[e] = [0, verts[poly[j]], []]
			count[e][0] += 1
			count[e][2].append(pi)
	var bad := 0
	for e in count:
		if count[e][0] > 2:
			bad += 1
			if bad <= 10:
				print("  edge shared by %d polygons at %s" % [count[e][0], count[e][1]])
				for pi in count[e][2]:
					var pts: Array = []
					for vi in nm.get_polygon(pi):
						pts.append(verts[vi])
					print("    polygon %d: %s" % [pi, pts])
	if bad > 0:
		_check(tag + "no edge shared by 3+ polygons", false, "%d edges" % bad)
	return bad


## For the option A (streaming) decision: what one chunk's navmesh costs to
## bake on its own, from the zone's parsed geometry, for a few kinds of ground
## (flat home, ridge, creek, ruins, dense jungle), on each agent size.
func _chunk_bakes(arena: Node) -> void:
	if arena.nav_source == null or arena.chunk_size <= 0.0:
		return
	var cs: float = arena.chunk_size
	var border := 8.0
	var spots := {"home": Vector2(0, 0), "ridge": Vector2(-70, 40), "creek": Vector2(0, 70), "ruins": Vector2(-120, -112),
		"jungle": Vector2(150, 40)}
	for m in arena.nav_maps:
		var base: NavigationMesh = m.mesh
		var total := 0.0
		var worst := 0.0
		for name in spots:
			var c: Vector2 = spots[name]
			var x0 := floorf(c.x / cs) * cs
			var z0 := floorf(c.y / cs) * cs
			var nm: NavigationMesh = base.duplicate()
			nm.filter_baking_aabb = AABB(Vector3(x0 - border, arena.nav_y.x, z0 - border),
				Vector3(cs + border * 2.0, arena.nav_y.y - arena.nav_y.x, cs + border * 2.0))
			var t := Time.get_ticks_usec()
			NavigationServer3D.bake_from_source_geometry_data(nm, arena.nav_source)
			var ms := (Time.get_ticks_usec() - t) / 1000.0
			total += ms
			worst = maxf(worst, ms)
			print("CHUNK nav r %.2f %s chunk (%d, %d): %.0f ms, %d polygons" % [base.agent_radius, name, x0, z0, ms, nm.get_polygon_count()])
		print("CHUNK nav r %.2f: avg %.0f ms, max %.0f ms per %d m chunk (+%d m border)" % [base.agent_radius, total / spots.size(), worst, int(cs), int(border)])


## The zone's navmesh is baked coarse (detail_sample_max_error 2 m) and floats
## up to ~1 m over hollows. NavigationAgent3D counted a waypoint reached by 3D
## distance (0.9 m), so an enemy standing under one never reached it and
## circled there (STUCK in the creek bed and below the crash site).
## zone.hollows(): [[start, post], ...], places like that; a trooper put at
## each start has to walk to its post.
func _hollows(arena: Node) -> void:
	if not arena.has_method("hollows"):
		return
	var was_paused := get_tree().paused
	get_tree().paused = false
	var walkers: Array = []
	for h in arena.hollows():
		var start: Vector3 = _ground(arena, h[0])
		var e: Node = EnemyScript.new()
		e.setup("trooper", 1)
		e.player = main.player
		e.aware = true
		e.awareness = "guard"
		var map: RID = EnemyScript.nav_map_for(arena.get_world_3d(), 0.5, 2.0)
		e.post = NavigationServer3D.map_get_closest_point(map, _ground(arena, h[1]))
		e.leash_home = e.post
		main.world.add_child(e)
		e.global_position = start + Vector3.UP * 0.1
		walkers.append([e, start])
	for i in 60 * 12:
		await get_tree().physics_frame
	for w in walkers:
		var e: Node = w[0]
		var d: float = Vector2(e.global_position.x - e.post.x, e.global_position.z - e.post.z).length()
		_check("a trooper at %s walks out to its post" % (w[1] as Vector3).round(), d < 2.5,
			"%.1f m short, at %s" % [d, e.global_position.snapped(Vector3.ONE * 0.1)])
		e.queue_free()
	get_tree().paused = was_paused
