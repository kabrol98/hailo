extends Node
## The Hulk's hazards (campaign/membranes.gd): membrane gates and acid pools,
## with the game's own code, headless at a fixed frame rate:
##   godot --headless --fixed-fps 60 -- --test=gatetest --zone=hulk --at=landing
## Checks: the gates start closed and block movement, shots and the navmesh
## (the only way round is the long one); a shortcut gate's pylons take damage
## but aren't bot targets; one pylon down leaves it shut; the last
## one tears it open (no collider, a short path through it on every enemy-size
## map, saved in the flags); a gate opened in the save loads open with nothing
## let out; acid burns the player standing in it and nobody outside it.
## Prints PASS / FAIL per check, then "GATETEST DONE: N failure(s)".

const MembranesScript = preload("res://scripts/campaign/membranes.gd")

var main: Node
var fails := 0
var player: Node3D
var arena: Node
var camp: Node
var mem: Node


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


func _check(name: String, ok: bool, detail := "") -> void:
	print("%s  %s%s" % ["PASS" if ok else "FAIL", name, ("  (" + detail + ")") if detail != "" else ""])
	if not ok:
		fails += 1


func _secs(t: float) -> void:
	var n := int(ceil(t * Engine.physics_ticks_per_second))
	for i in n:
		await get_tree().physics_frame


func _teleport(p: Vector3) -> void:
	player.global_position = Vector3(p.x, arena.height_at(p.x, p.z), p.z) + Vector3.UP * 0.5
	player.velocity = Vector3.ZERO
	await _secs(0.3)


func _ground(p: Vector3) -> Vector3:
	return Vector3(p.x, arena.height_at(p.x, p.z), p.z)


## [length, end] of the navmesh path from a to b on `map`.
func _path(map: RID, a: Vector3, b: Vector3) -> Array:
	var path := NavigationServer3D.map_get_path(map, _ground(a), _ground(b), true)
	var l := 0.0
	for i in range(1, path.size()):
		l += path[i - 1].distance_to(path[i])
	return [l, path[-1] if not path.is_empty() else a]


func _run() -> void:
	arena = main.arena
	player = main.player
	camp = main.campaign
	_check("the Hulk is loaded", camp != null and main.Zones.current == "hulk")
	if camp == null:
		main.test_finished(fails)
		return
	camp.director.disable()
	main.start_game()
	player.godmode = true
	for m in arena.nav_maps:
		while NavigationServer3D.map_get_iteration_id(m.map) == 0:
			await get_tree().physics_frame
	await _secs(1.0)
	mem = camp.hazards.membranes if camp.hazards != null else null
	_check("the hazards have the Hulk's membranes", mem != null and mem.gates.size() == arena.membrane_gates().size()
		and mem.pools.size() == arena.acid_pools().size(), "%d gates, %d pools" % [mem.gates.size() if mem else 0, mem.pools.size() if mem else 0])
	if mem == null:
		main.test_finished(fails)
		return
	_spine_posts()
	await _gate()
	await _loaded()
	await _acid()
	print("GATETEST DONE: %d failure(s)" % fails)
	main.test_finished(fails)


## The vertebrae curve through the guard line. A valid path from the
## nearest navmesh point can hide a guard spawning inside solid chitin.
func _spine_posts() -> void:
	var space: PhysicsDirectSpaceState3D = arena.get_world_3d().direct_space_state
	var query := PhysicsShapeQueryParameters3D.new()
	query.collision_mask = 1
	var capsule := CapsuleShape3D.new()
	query.shape = capsule
	var guards := 0
	for sq in arena.squads():
		if sq.id != "spine_core":
			continue
		for member in sq.members:
			var guard := preload("res://scripts/enemy.gd").new()
			guard.setup(member.type, 1)
			capsule.radius = guard.radius
			capsule.height = guard.height
			var at := _ground(member.post) + Vector3.UP * (0.3 + guard.height * 0.5)
			query.transform = Transform3D(Basis.IDENTITY, at)
			_check("Spine Hive %s starts clear of the ribs" % member.type,
				space.intersect_shape(query, 1).is_empty(), str(member.post))
			guard.free()
			guards += 1
	_check("checked the Spine Hive guards", guards > 0)


func _gate() -> void:
	var id := "hatchery_pass"
	var spec: Dictionary = mem.gates[id].spec
	var at: Vector3 = spec.at
	var north := at + Vector3(0, 0, -9)
	var south := at + Vector3(0, 0, 9)
	_check("every gate starts closed", mem.gates.values().all(func(g): return not g.open))
	# shots and movement
	var gy: float = arena.height_at(at.x, at.z)
	var space: PhysicsDirectSpaceState3D = arena.get_world_3d().direct_space_state
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(_ground(north) + Vector3.UP * 1.5, _ground(south) + Vector3.UP * 1.5, 1))
	_check("a closed gate blocks a shot through it", not hit.is_empty() and str(hit.collider.name) == "Gate_" + id,
		str(hit.collider.name) if not hit.is_empty() else "no hit")
	await _teleport(north)
	player.godmode = true
	for i in 120:
		player.velocity = Vector3(0, player.velocity.y, 6.0)
		player.move_and_slide()
		await get_tree().physics_frame
	_check("the player can't walk through it", player.global_position.z < at.z - 0.5, "z %.1f" % player.global_position.z)
	# the navmesh: the way round is long
	var straight := _ground(north).distance_to(_ground(south))
	var before: Array = []
	for m in arena.nav_maps:
		before.append(_path(m.map, north, south))
	var dest := _ground(south)
	var long_way := before.all(func(r): return float(r[0]) > straight * 4.0 or (r[1] as Vector3).distance_to(dest) > 3.0)
	_check("closed, the only way round is the long one", long_way, str(before.map(func(r): return int(r[0]))))
	# pylons: hive-growth targets
	var pys: Array = mem.live_pylons(id)
	_check("a shortcut's pylons are open to shots, but not bot targets", pys.size() == 2
		and pys.all(func(p): return not p.is_in_group("hive_part") and not p.shielded and p.is_in_group("damageable")))
	var hp: float = pys[0].health
	var res: String = pys[0].take_damage(100.0, "ballistic", player.global_position, null)
	_check("a pylon takes damage", res == "hit" and absf(hp - pys[0].health - 100.0) < 0.01)
	pys[0].take_damage(1e6, "ballistic", player.global_position, null)
	await _secs(0.5)
	_check("one pylon down, the gate holds", not mem.is_open(id) and mem.pylons_left(id) == 1 and not (camp.flags.get("gates.hulk", []) as Array).has(id))
	pys[1].take_damage(1e6, "ballistic", player.global_position, null)
	await _secs(0.3)
	_check("the last pylon tears it open (saved)", mem.is_open(id) and (camp.flags.get("gates.hulk", []) as Array).has(id))
	await _secs(2.0)
	hit = space.intersect_ray(PhysicsRayQueryParameters3D.create(_ground(north) + Vector3.UP * 1.5, _ground(south) + Vector3.UP * 1.5, 1))
	_check("open, shots go through", hit.is_empty() or str(hit.collider.name) != "Gate_" + id)
	_check("a link across it on every map", mem.gates[id].links.size() >= arena.nav_maps.size(), "%d links" % mem.gates[id].links.size())
	for i in arena.nav_maps.size():
		# the links reach the map on its next sync, which runs on a worker
		# thread: under --fixed-fps game time can outrun it (CI), so wait by
		# the wall clock
		var r: Array = _path(arena.nav_maps[i].map, north, south)
		var t0 := Time.get_ticks_msec()
		while float(r[0]) >= straight * 1.6 and Time.get_ticks_msec() - t0 < 10000:
			await get_tree().physics_frame
			r = _path(arena.nav_maps[i].map, north, south)
		_check("nav map %d: the way through is short now" % i, float(r[0]) < straight * 1.6 and (r[1] as Vector3).distance_to(_ground(south)) < 1.5,
			"%.0f m (was %.0f, straight %.0f)" % [r[0], before[i][0], straight])
	await _teleport(north)
	for i in 150:
		player.velocity = Vector3(0, player.velocity.y, 6.0)
		player.move_and_slide()
		await get_tree().physics_frame
	_check("the player walks through it", player.global_position.z > at.z + 2.0, "z %.1f" % player.global_position.z)
	_check("the other gates are still closed", not mem.is_open("spine_pass") and not mem.is_open("heart_1"))


func _loaded() -> void:
	# a gate opened in the save: it loads open and lets nothing out
	var flags: Array = camp.flags.get("gates.hulk", [])
	flags.append("heart_1")
	camp.flags["gates.hulk"] = flags
	var extras0: int = camp.director.extras.size()
	var m2: Node = MembranesScript.new()
	m2.campaign = camp
	add_child(m2)
	m2.setup()
	await _secs(0.5)
	_check("a gate open in the save loads open", m2.is_open("heart_1") and m2.is_open("hatchery_pass") and not m2.is_open("heart_2"))
	_check("with nobody let out", camp.director.extras.size() == extras0)
	# the links reach the map on a later sync: on a loaded CI runner a fixed
	# second wasn't always enough, so give it up to five
	var goal := _ground(Vector3(0, 0, -72))
	var r: Array = []
	for i in 10:
		await _secs(0.5)
		r = _path(arena.nav_maps[0].map, Vector3(0, 0, -52), Vector3(0, 0, -72))
		if (r[1] as Vector3).distance_to(goal) < 1.5:
			break
	_check("and a path through it", (r[1] as Vector3).distance_to(goal) < 1.5, str(r[1]))
	m2.queue_free()
	await _secs(0.2)


func _acid_surface(pt: Dictionary) -> bool:
	var film: MeshInstance3D = pt.surface
	var mat: ShaderMaterial = film.material_override
	if film.global_position != pt.at or float(mat.get_shader_parameter("radius")) != pt.r:
		return false
	var arrays := film.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var footprint := Rect2(Vector2.ZERO, Vector2.ZERO)
	for i in vertices.size():
		var p: Vector3 = vertices[i] + film.global_position
		var h: float = arena.height_at(p.x, p.z)
		if p.y <= h or absf(h - float(pt.top) - uv[i].y) > 0.002:
			return false
		footprint = footprint.expand(Vector2(vertices[i].x, vertices[i].z))
	var r: float = pt.r
	return footprint.encloses(Rect2(-r, -r, 2.0*r, 2.0*r))


func _acid() -> void:
	_check("acid reaches the burn radius on slopes and clips at the ceiling", mem.pools.all(_acid_surface))
	var pool: Dictionary = mem.pools[2]
	var at: Vector3 = pool.at
	player.godmode = false
	player.health = player.max_health
	player.shield = 0.0
	await _teleport(at)
	_check("standing in it counts as in the acid", mem.in_acid(player.global_position))
	var h0: float = player.health
	await _secs(2.0)
	var burnt: float = h0 - player.health
	_check("acid burns (about %d a second)" % int(mem.ACID_DPS), burnt > mem.ACID_DPS * 1.2 and burnt < mem.ACID_DPS * 3.0, "%.0f in 2 s" % burnt)
	await _teleport(at + Vector3(pool.r + 3.0, 0, 0))
	player.shield = 0.0
	h0 = player.health
	await _secs(2.0)
	_check("out of it nothing burns", not mem.in_acid(player.global_position) and player.health >= h0, "%.0f -> %.0f" % [h0, player.health])
	player.godmode = true
	player.health = player.max_health
