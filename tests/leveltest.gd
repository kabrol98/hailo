extends Node
## Level test: the registry entry, the level's shape, and whether the biggest
## enemies physically fit along the routes they path. Run headless:
##   godot --headless -- --test=leveltest                  every level in Levels.ORDER
##   godot --headless -- --test=leveltest --level=desert   one level
## Each level is built from scratch in its own World3D (a SubViewport), so one
## process covers them all. Prints PASS / FAIL per check, then
## "LEVELTEST DONE: N failure(s)", and exits with the number of failures.
##
## The clearance check is the one that matters most: for every spawn point it
## takes the navmesh path to the player spawn and to each ammo cache and
## walks it with the tallest (and the widest) enemy, using the size of its
## real collision capsule: nothing static may hang lower than its height over
## the path, and the free width across the path must be at least the
## capsule's width at each height. A door header lower than the enemy, or a
## gap narrower than it, fails with the spot and the box in the way. Enemies
## follow those paths blindly, so a spot like that is where they wedge for
## good (the bulwark did this in the doorways of the jungle, desert, arctic
## and ship levels). Each enemy paths on the navigation map baked for the
## smallest agent that fits it (arena._bake_nav(), enemy.nav_map_for()); the
## navmesh check below makes sure that agent is at least as big as the enemy,
## which keeps such spots off its navmesh, and the sweep walks each map with
## the tallest and the widest enemy that uses it.
##
## The physics checks can't see meshes without a collider (awnings, porch
## roofs, set dressing), so a last check rays up from the reachable navmesh
## against stand-ins for every raised mesh: nothing visual-only may hang lower
## than the tallest enemy on that map, or its head shows through
## (_check_overhangs()).

const Levels = preload("res://scripts/levels.gd")
const AtmosphereScript = preload("res://scripts/atmosphere.gd")
const EnemyScript = preload("res://scripts/enemy.gd")
const EnemyFactory = preload("res://scripts/enemy_factory.gd")
const Weapons = preload("res://scripts/weapons.gd")
const WeaponPickup = preload("res://scripts/weapon_pickup.gd")
const ArenaScript = preload("res://scripts/arena.gd")

## Only there to catch a build that never ends or grows tenfold. Levels take
## under a second here, but a CI runner is slower and shares its cores: a 5 s
## budget failed main at 5.2 s with nothing wrong. Measure real build and restart
## times with tools/bench.sh restart.
const BUILD_BUDGET_MS := 30000
const MIN_SPAWNS := 4
## waves.gd only spawns at points farther than this from the player
const SPAWN_SAFE_RADIUS := 28.0
## the ammo caches every level places (arena._ammo_cache), by family
const CACHE_FAMILIES := ["human", "alien"]
## sweep step along a path, metres
const STEP := 0.25
## Headroom is checked from this far above the floor up to the enemy's full
## height, so terrain bumps and small steps don't count.
const KNEE := 0.35
## metres at the end of each path that aren't checked (see _sweep)
const GOAL_SLACK := 1.5
## a path that ends farther than this from its target doesn't get there
const REACH := 3.0

var main: Node
var fails := 0
## [{type, radius, height, bottom}] from each enemy type's actual collider
var enemies: Array = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


## Known problems that aren't fixed yet: check names (String.match globs)
## that print KNOWN instead of FAIL and don't count as failures, so CI stays
## green while every *new* problem still fails. Remove a line once its fix
## lands.
const KNOWN := []
var known := 0

## registry keys a level may leave out (views.gd falls back to orbit views)
const OPTIONAL_KEYS := ["views"]
## atmosphere.gd keys a level may set that aren't in its TOD table
const OPTIONAL_ATMOS := {"aurora": 0.0, "pollen_color": Color(), "firefly_color": Color()}


func _is_known(name: String) -> bool:
	for pat in KNOWN:
		if name.match(pat):
			return true
	return false


func _check(name: String, ok: bool, detail := "") -> bool:
	var tag := "PASS" if ok else "FAIL"
	if not ok and _is_known(name):
		tag = "KNOWN"
		known += 1
	elif not ok:
		fails += 1
	print("%s  %s%s" % [tag, name, ("  (" + detail + ")") if detail != "" else ""])
	return ok


## _check() that only explains itself when it fails.
func _expect(name: String, ok: bool, why := "") -> bool:
	return _check(name, ok, "" if ok else why)


func _run() -> void:
	# the home screen pauses the tree (and with it the physics server); keep the
	# main world's waves from spawning while this runs
	get_tree().paused = false
	if main.waves:
		main.waves.process_mode = Node.PROCESS_MODE_DISABLED
	var ids: Array = Levels.ORDER
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--level="):
			ids = [a.get_slice("=", 1)]
	_check_registry(ids)
	await _measure_enemies()
	for id in ids:
		if Levels.LEVELS.has(id):
			await _check_level(id)
	print("LEVELTEST DONE: %d failure(s), %d known" % [fails, known])
	main.test_finished(fails)


# ---------------------------------------------------------------- registry

func _check_registry(ids: Array) -> void:
	var order: Array = Levels.ORDER
	var dupes := {}
	for id in order:
		dupes[id] = dupes.get(id, 0) + 1
	for id in dupes:
		_expect("registry: '%s' is listed once in ORDER" % id, dupes[id] == 1, "%d times" % dupes[id])
	for id in Levels.LEVELS:
		_expect("registry: '%s' is in ORDER" % id, order.has(id), "not on the mission screen")
	var ref: Dictionary = Levels.LEVELS.jungle
	for id in ids:
		if not _check("registry: '%s' has a LEVELS entry" % id, Levels.LEVELS.has(id)):
			continue
		var e: Dictionary = Levels.LEVELS[id]
		var missing: Array = []
		for k in ref:
			if not e.has(k):
				if not OPTIONAL_KEYS.has(k):
					missing.append(k)
			elif typeof(e[k]) != typeof(ref[k]):
				missing.append("%s (is %s, want %s)" % [k, type_string(typeof(e[k])), type_string(typeof(ref[k]))])
		_check("registry: '%s' has every key the jungle entry has" % id, missing.is_empty(), ", ".join(missing))
		var path: String = e.get("script", "")
		var ok := ResourceLoader.exists(path)
		if _expect("registry: '%s' script exists" % id, ok, path):
			_expect("registry: '%s' script extends arena.gd" % id, _extends_arena(load(path)), path)
		var card: String = e.get("card", "")
		var cols = e.get("card_colors", [])
		_expect("registry: '%s' has a card image or card_colors" % id,
			ResourceLoader.exists(card) or (cols is Array and cols.size() == 2 and cols[0] is Color and cols[1] is Color),
			"%s missing and no 2-colour card_colors" % card)
		_expect("registry: '%s' card_tod is a time of day" % id, AtmosphereScript.TOD.has(e.get("card_tod", "")), str(e.get("card_tod")))
		var orbit = e.get("menu_orbit", {})
		_expect("registry: '%s' menu_orbit has center/radius/height" % id,
			orbit is Dictionary and orbit.get("center") is Vector3 and orbit.has("radius") and orbit.has("height"), str(orbit))
		var shot = e.get("card_shot", [])
		_expect("registry: '%s' card_shot is [position, target]" % id,
			shot is Array and shot.size() == 2 and shot[0] is Vector3 and shot[1] is Vector3, str(shot))
		var bad: Array = []
		var atm = e.get("atmosphere", {})
		if atm is Dictionary:
			var keys: Dictionary = AtmosphereScript.TOD.day.duplicate()
			keys.merge(OPTIONAL_ATMOS)
			for tod in atm:
				if tod != "*" and not AtmosphereScript.TOD.has(tod):
					bad.append("'%s' is not a time of day" % tod)
					continue
				for k in atm[tod]:
					if not keys.has(k):
						bad.append("%s.%s is not an atmosphere key" % [tod, k])
					elif typeof(atm[tod][k]) != typeof(keys[k]) and not (atm[tod][k] is int and keys[k] is float):
						bad.append("%s.%s is %s, want %s" % [tod, k, type_string(typeof(atm[tod][k])), type_string(typeof(keys[k]))])
		else:
			bad.append("not a Dictionary")
		_check("registry: '%s' atmosphere overrides are valid" % id, bad.is_empty(), "; ".join(bad))


func _extends_arena(s: Script) -> bool:
	while s != null:
		if s == ArenaScript:
			return true
		s = s.get_base_script()
	return false


# ---------------------------------------------------------------- enemies

## Spawns one of each enemy type in a scratch world and reads its collider,
## so the sweep uses the real shapes rather than numbers copied from enemy.gd.
func _measure_enemies() -> void:
	var vp := _world()
	for type in Weapons.ENEMY_WEAPON:
		var e := EnemyFactory.create(type, 1)
		e.position = Vector3(0, 1000, 0)
		vp.add_child(e)
		var cs: CollisionShape3D = e.collider
		var ok: bool = cs != null and cs.shape is CapsuleShape3D
		if _check("enemy %s collider is a capsule" % type, ok, ("r %.2f, %.2f m tall" % [cs.shape.radius, cs.shape.height]) if ok
				else "the sweep only knows capsules; got %s" % (cs.shape.get_class() if cs and cs.shape else "nothing")):
			var cap: CapsuleShape3D = cs.shape
			# the capsule's bottom sits at the body origin (its feet)
			enemies.append({"type": type, "radius": cap.radius, "height": cap.height, "bottom": cs.position.y - cap.height * 0.5})
		vp.remove_child(e)
		e.free()
	vp.queue_free()
	await get_tree().process_frame


func _tallest(of: Array) -> Dictionary:
	var best: Dictionary = of[0]
	for e in of:
		if e.height > best.height:
			best = e
	return best


func _widest(of: Array) -> Dictionary:
	var best: Dictionary = of[0]
	for e in of:
		if e.radius > best.radius:
			best = e
	return best


func _world() -> SubViewport:
	var vp := SubViewport.new()
	vp.own_world_3d = true
	vp.size = Vector2i(4, 4)
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(vp)
	return vp


# ---------------------------------------------------------------- level

func _check_level(id: String) -> void:
	print("Level: %s" % id)
	var vp := _world()
	var arena: Node3D = load(Levels.LEVELS[id].script).new()
	arena.name = "Arena"
	arena.biome = id
	arena.vegetation_style = main.settings.get_v("vegetation")
	vp.add_child(arena)
	var t0 := Time.get_ticks_msec()
	arena.build()
	var ms := Time.get_ticks_msec() - t0
	_check("%s: builds in under %d ms" % [id, BUILD_BUDGET_MS], ms < BUILD_BUDGET_MS, "%d ms" % ms)
	var maps: Array = arena.nav_maps
	if not _check("%s: has a baked navmesh" % id, not maps.is_empty()):
		vp.queue_free()
		return
	# each map takes its navmesh in on a background iteration; querying one
	# before its first sync logs an engine error
	for m in maps:
		var waited := 0
		while waited < 600 and (NavigationServer3D.map_get_iteration_id(m.map) == 0
				or NavigationServer3D.map_get_closest_point(m.map, arena.player_spawn) == Vector3.ZERO):
			OS.delay_msec(5)   # at a fixed frame rate the frames outrun the thread that syncs the map
			await get_tree().physics_frame
			waited += 1
	await get_tree().physics_frame
	var space := arena.get_world_3d().direct_space_state
	_check_shape(id, arena, maps)
	if not enemies.is_empty():   # else measuring them already failed
		_check_bake(id, arena)
		await _check_clearance(id, arena, space)
		await _check_overhangs(id, arena, space)
	_check_grass(id, arena)
	vp.queue_free()
	await get_tree().process_frame


func _ground(arena: Node3D, p: Vector3) -> Vector3:
	return p + Vector3.UP * arena.height_at(p.x, p.z)


func _check_grass(id: String, arena: Node3D) -> void:
	var field := arena.deco.get_node_or_null("NearGrass") as MultiMeshInstance3D
	_check("%s: near grass only on grassy levels" % id, (field != null) == (id in ["jungle", "city"]))
	if field == null:
		return
	var mm := field.multimesh
	arena.set_grass_density(0.0)
	_check("%s: zero density hides near grass" % id, mm.visible_instance_count == 0)
	arena.set_grass_density(0.35)
	var low := mm.visible_instance_count
	arena.set_grass_density(1.0)
	var high := mm.visible_instance_count
	arena.set_grass_density(1.6)
	_check("%s: near grass scales with density" % id, low > 0 and low < high and high < mm.visible_instance_count)
	var mat := field.material_override as ShaderMaterial
	var ground: Image = mat.get_shader_parameter("ground").get_image()
	var growing := 0
	var outside := 0
	for y in ground.get_height():
		for x in ground.get_width():
			if ground.get_pixel(x, y).g <= 0.0:
				continue
			growing += 1
			var i := y * ground.get_width() + x
			if id == "city" and arena.wet_mask[i] == 0.0:
				outside += 1
			elif id == "jungle" and (arena.wet_mask[i] >= 1.0 or arena.path_mask[i] >= 1.0):
				outside += 1
	_check("%s: ground cover stays inside the lawn mask" % id, growing > 0 and outside == 0)


func _check_shape(id: String, arena: Node3D, maps: Array) -> void:
	var sp: Array = arena.spawn_points
	_check("%s: has at least %d spawn points" % [id, MIN_SPAWNS], sp.size() >= MIN_SPAWNS, "%d" % sp.size())
	var far := 0
	for p in sp:
		if Vector2(p.x - arena.player_spawn.x, p.z - arena.player_spawn.z).length() > SPAWN_SAFE_RADIUS:
			far += 1
	_expect("%s: at least 2 spawn points are over %.0f m from the player spawn" % [id, SPAWN_SAFE_RADIUS], far >= 2,
		"%d are; waves.gd spawns at those first" % far)
	for m in maps:
		var map: RID = m.map
		var which := _nav_name(m.mesh)
		for i in sp.size():
			var p: Vector3 = _ground(arena, sp[i])
			var on := NavigationServer3D.map_get_closest_point(map, p)
			_check("%s: spawn %d %s is inside the map and on the %s" % [id, i, _v(sp[i]), which],
				absf(p.x) <= ArenaScript.HALF and absf(p.z) <= ArenaScript.HALF and on.distance_to(p) < 2.5, "%.1f m off the navmesh" % on.distance_to(p))
		var ps: Vector3 = _ground(arena, arena.player_spawn)
		var on_ps := NavigationServer3D.map_get_closest_point(map, ps)
		_check("%s: player spawn %s is on the %s" % [id, _v(arena.player_spawn), which], on_ps.distance_to(ps) < 1.5,
			"%.1f m off" % on_ps.distance_to(ps))
	var fams := {}
	for c in _under(arena, "ammo_cache"):
		fams[c.family] = fams.get(c.family, 0) + 1
	for f in CACHE_FAMILIES:
		_check("%s: exactly one %s ammo cache" % [id, f], fams.get(f, 0) == 1, "%d" % fams.get(f, 0))
	for f in fams:
		if not CACHE_FAMILIES.has(f):
			_check("%s: ammo cache family '%s' is known" % [id, f], false, "expected %s" % str(CACHE_FAMILIES))
	var rack := []
	var signs := {}
	for n in arena.find_children("*", "", true, false):
		if n.get_script() == WeaponPickup and n.rack:
			rack.append(n)
		elif n is Label3D:
			signs[n.text] = n.global_position
	_expect("%s: exactly one armory (%d rack weapons)" % [id, Weapons.RACK.size()], rack.size() == Weapons.RACK.size(),
		"%d rack weapons" % rack.size())
	# The Jungle isolation passes intentionally keep the original bare rack.
	if id == "jungle" and not arena.outpost_pass:
		return
	for gun: Node3D in rack:
		var title: String = Weapons.DEFS[gun.rack_id].name
		var plate: Vector3 = signs.get(title, Vector3.INF)
		var delta := gun.global_position - plate
		_check("%s: %s is above its own armory plate" % [id, title],
			absf(delta.x) < 0.01 and absf(delta.z) < 0.22 and delta.y > 0.0 and delta.y < 1.0)


func _nav_name(nm: NavigationMesh) -> String:
	return "r %.2f x %.2f m navmesh" % [nm.agent_radius, nm.agent_height]


## The arena.nav_maps entry the enemy paths on (enemy.nav_map_for()).
func _nav_of(arena: Node3D, e: Dictionary) -> Dictionary:
	var rid: RID = EnemyScript.nav_map_for(arena.get_world_3d(), e.radius, e.height)
	for m in arena.nav_maps:
		if m.map == rid:
			return m
	return {}


## Every enemy's map is baked for an agent at least its size, and a spawned
## enemy's NavigationAgent3D really is on that map.
func _check_bake(id: String, arena: Node3D) -> void:
	for e in enemies:
		var m := _nav_of(arena, e)
		if not _check("%s: %s paths on one of the arena's navmeshes" % [id, e.type], not m.is_empty(),
				"enemy.nav_map_for() returned a map arena._bake_nav() didn't make"):
			continue
		var en := EnemyFactory.create(e.type, 1)
		en.position = Vector3(0, 1000, 0)
		arena.add_child(en)
		var on: RID = en.agent.get_navigation_map()
		_expect("%s: a spawned %s's agent is on its navmesh's map" % [id, e.type], on == m.map,
			"enemy._ready() didn't put its NavigationAgent3D on enemy.nav_map_for()")
		arena.remove_child(en)
		en.free()
		var nm: NavigationMesh = m.mesh
		_expect("%s: %s navmesh agent_height %.2f >= its height %.2f m" % [id, e.type, nm.agent_height, e.height],
			nm.agent_height >= e.height - 0.001, "paths go under overhangs it can't fit under; see arena.NAV_AGENTS")
		_expect("%s: %s navmesh agent_radius %.2f >= its radius %.2f m" % [id, e.type, nm.agent_radius, e.radius],
			nm.agent_radius >= e.radius - 0.001, "paths go through gaps it can't fit through; see arena.NAV_AGENTS")


func _under(arena: Node, group: String) -> Array:
	var out: Array = []
	for n in get_tree().get_nodes_in_group(group):
		if arena.is_ancestor_of(n):
			out.append(n)
	return out


# ---------------------------------------------------------------- clearance

func _check_clearance(id: String, arena: Node3D, space: PhysicsDirectSpaceState3D) -> void:
	# sanity: the probes see the world at all (a ray down at the player spawn hits the ground)
	var ps := _ground(arena, arena.player_spawn)
	var q := PhysicsRayQueryParameters3D.create(ps + Vector3.UP * 3.0, ps + Vector3.DOWN * 3.0, 1)
	var hit_ground := not space.intersect_ray(q).is_empty()
	if not _expect("%s: physics probes hit the level" % id, hit_ground, "a ray down at the player spawn hit nothing"):
		return
	# per map, the tallest and the widest enemy that paths on it
	var who: Array = []
	for m in arena.nav_maps:
		var on: Array = []
		for e in enemies:
			if _nav_of(arena, e).get("map") == m.map:
				on.append(e)
		if on.is_empty():
			continue
		var tall := _tallest(on)
		var wide := _widest(on)
		who.append([tall, m])
		if wide != tall:
			who.append([wide, m])
	var targets := {"player spawn": arena.player_spawn}
	for c in _under(arena, "ammo_cache"):
		targets["%s cache" % c.family] = c.global_position
	# a heightmap can't overhang or pinch; leaving it out keeps slopes and
	# creek banks from counting
	var terrain: Array[RID] = []
	for n in arena.find_children("*", "CollisionShape3D", true, false):
		if n.shape is HeightMapShape3D:
			terrain.append(n.get_parent().get_rid())
	for pair in who:
		var e: Dictionary = pair[0]
		var map: RID = pair[1].map
		var nav: NavigationMesh = pair[1].mesh
		# the vertical probe: the enemy's height, from KNEE up, but thin, since
		# the path passes corners at about the navmesh's agent radius (a wider
		# enemy just slides along the wall there)
		var probe := CylinderShape3D.new()
		probe.radius = clampf(nav.agent_radius - nav.cell_size, 0.1, e.radius)
		probe.height = e.height - KNEE
		var params := PhysicsShapeQueryParameters3D.new()
		params.shape = probe
		params.collision_mask = 1
		params.exclude = terrain
		for name in targets:
			var goal := NavigationServer3D.map_get_closest_point(map, targets[name])
			for i in arena.spawn_points.size():
				var sp: Vector3 = arena.spawn_points[i]
				var from := NavigationServer3D.map_get_closest_point(map, _ground(arena, sp))
				var path := NavigationServer3D.map_get_path(map, from, goal, true)
				var label := "%s: %s (%.2f m tall, %.2f m wide) fits from spawn %d to the %s" % [
					id, e.type, e.height, e.radius * 2.0, i, name]
				if path.size() < 2:
					_check(label, false, "no navmesh path (see navtest)")
					continue
				var short := Vector2(path[path.size() - 1].x - targets[name].x, path[path.size() - 1].z - targets[name].z).length()
				if short > REACH:
					_check(label, false, "the path stops %.1f m short at %s: no way in for a %.2f m x %.2f m agent?" % [
						short, _v(path[path.size() - 1]), nav.agent_height, nav.agent_radius * 2.0])
					continue
				var block := _sweep(path, params, e, terrain, space)
				_check(label, block.is_empty(), block)
		await get_tree().process_frame


## Walks the path in STEP increments; at each point checks the headroom (the
## probe from KNEE to the enemy's height) and the free width across the path.
## Returns "" when the enemy fits all the way, otherwise where and why not.
## The last GOAL_SLACK metres are skipped: nothing has to stand exactly on a
## cache.
func _sweep(path: PackedVector3Array, params: PhysicsShapeQueryParameters3D, e: Dictionary, terrain: Array[RID],
		space: PhysicsDirectSpaceState3D) -> String:
	var goal := path[path.size() - 1]
	for s in path.size() - 1:
		var a := path[s]
		var b := path[s + 1]
		var n := maxi(1, ceili(a.distance_to(b) / STEP))
		var dir := Vector3(b.x - a.x, 0, b.z - a.z).normalized()
		var side := Vector3(-dir.z, 0, dir.x)
		for k in n + 1:
			var p := a.lerp(b, float(k) / n)
			if p.distance_to(goal) < GOAL_SLACK:
				return ""
			var floor_y := _floor_y(p, space)
			var at := _v(Vector3(p.x, floor_y, p.z))
			var low := _headroom(p, floor_y, params, e, space)
			if low != "":
				return "too low at %s for %.2f m: %s" % [at, e.height, low]
			var narrow := _width(p, floor_y, side, e, terrain, space)
			if narrow != "":
				return "too narrow at %s: %s" % [at, narrow]
	return ""


## The floor under a path point: a short ray down from just above it (the
## navmesh sits a little above the real floor).
func _floor_y(p: Vector3, space: PhysicsDirectSpaceState3D) -> float:
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 0.8, p + Vector3.DOWN * 1.5, 1)
	var r := space.intersect_ray(q)
	return r.position.y if not r.is_empty() else p.y


## "" if nothing hangs lower than the enemy's height over the path point,
## else how much headroom there is and what is in the way. The thin probe
## finds candidates; rays straight up confirm it is overhead rather than a
## low obstacle beside the path (the width check covers those).
func _headroom(p: Vector3, floor_y: float, params: PhysicsShapeQueryParameters3D, e: Dictionary,
		space: PhysicsDirectSpaceState3D) -> String:
	var probe: CylinderShape3D = params.shape
	var top: float = floor_y + e.bottom + e.height
	params.transform = Transform3D(Basis.IDENTITY, Vector3(p.x, top - probe.height * 0.5, p.z))
	if space.intersect_shape(params, 1).is_empty():
		return ""
	var best := {}
	for off in [Vector2.ZERO, Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1),
			Vector2(0.7071, 0.7071), Vector2(-0.7071, 0.7071), Vector2(0.7071, -0.7071), Vector2(-0.7071, -0.7071)]:
		var o := Vector3(p.x + off.x * probe.radius, floor_y + KNEE, p.z + off.y * probe.radius)
		var q := PhysicsRayQueryParameters3D.create(o, Vector3(o.x, top, o.z), 1, params.exclude)
		var r := space.intersect_ray(q)
		if not r.is_empty() and (best.is_empty() or r.position.y < best.position.y):
			best = r
	if best.is_empty():
		return ""
	return "%.2f m of headroom under %s" % [best.position.y - floor_y, _describe(best.collider, floor_y)]


## Width of the enemy's capsule at `y` metres above its feet.
func _capsule_width(e: Dictionary, y: float) -> float:
	var r: float = e.radius
	var d := 0.0
	if y < r:
		d = r - y
	elif y > e.height - r:
		d = y - (e.height - r)
	return 2.0 * sqrt(maxf(r * r - d * d, 0.0))


## "" if the free width across the path (rays left and right at several
## heights) is at least the capsule's width at that height, else the first
## place it isn't.
func _width(p: Vector3, floor_y: float, side: Vector3, e: Dictionary, terrain: Array[RID],
		space: PhysicsDirectSpaceState3D) -> String:
	var r: float = e.radius
	for y in [KNEE + 0.15, r, e.height * 0.5, e.height - r, e.height - 0.15]:
		var need := _capsule_width(e, y)
		var reach := need + 0.5
		var o := Vector3(p.x, floor_y + e.bottom + y, p.z)
		var hits: Array = []
		var w := 0.0
		for sgn in [1.0, -1.0]:
			var q := PhysicsRayQueryParameters3D.create(o, o + side * sgn * reach, 1, terrain)
			var hit := space.intersect_ray(q)
			w += reach if hit.is_empty() else o.distance_to(hit.position)
			hits.append("open ground" if hit.is_empty() else _describe(hit.collider, floor_y))
		if w < need:
			return "%.2f m free at %.2f m up (needs %.2f), between %s" % [w, y, need, " and ".join(hits)]
	return ""


# ---------------------------------------------------------------- overhangs

## Collision layer the overhang check puts its stand-ins for visual meshes on;
## nothing in the game uses it.
const VISUAL_LAYER := 1 << 19
## navmesh sample spacing, metres
const OVERHANG_STEP := 0.5
## Meshes whose lowest point is less than this above the ground under them
## stand on it (grass, bushes, crates, walls): enemies walking into those is
## the width check's business, not this one's.
const OVERHANG_MIN := 1.0
## An overhang counts once it covers this many sample points (about 1 m² of
## navmesh): lamp bulbs and the tips of cactus arms that reach a few
## centimetres over the navmesh's edge don't.
const OVERHANG_MIN_SAMPLES := 4


## Nothing that has no collider (awnings, porch roofs, signs, cables, canopies)
## may hang over a navmesh lower than the tallest enemy that paths on it: the
## enemy walks straight through it and its head shows through the top. The
## physics-based checks above can't see these. Every mesh in the level whose
## bottom is more than OVERHANG_MIN above the ground gets a stand-in collider on
## VISUAL_LAYER; then, at points OVERHANG_STEP apart over each navmesh, a ray
## goes up from the floor to the enemy's height. A hit on a stand-in that a
## ray on the real collision layer doesn't match is a visual-only overhang.
func _check_overhangs(id: String, arena: Node3D, space: PhysicsDirectSpaceState3D) -> void:
	var holder := Node3D.new()
	arena.add_child(holder)
	var meshes := 0
	for n in arena.find_children("*", "GeometryInstance3D", true, false):
		if not (n as GeometryInstance3D).is_visible_in_tree():
			continue
		if n is MeshInstance3D and n.mesh != null:
			if _stand_in(arena, holder, n.mesh, n.global_transform, n):
				meshes += 1
		elif n is MultiMeshInstance3D and n.multimesh != null and n.multimesh.mesh != null:
			var mm: MultiMesh = n.multimesh
			var count := mm.instance_count if mm.visible_instance_count < 0 else mm.visible_instance_count
			for i in count:
				if _stand_in(arena, holder, mm.mesh, n.global_transform * mm.get_instance_transform(i), n, i):
					meshes += 1
	await get_tree().physics_frame
	await get_tree().physics_frame
	for m in arena.nav_maps:
		var on: Array = []
		for e in enemies:
			if _nav_of(arena, e).get("map") == m.map:
				on.append(e)
		if on.is_empty():
			continue
		var tall := _tallest(on)
		var h: float = tall.bottom + tall.height
		var nm: NavigationMesh = m.mesh
		var found := {}
		var samples := 0
		var seeds: Array = [_ground(arena, arena.player_spawn)]
		for sp in arena.spawn_points:
			seeds.append(_ground(arena, sp))
		for p in _nav_samples(nm, seeds):
			samples += 1
			var floor_y := _floor_y(p, space)
			var o := Vector3(p.x, floor_y + KNEE, p.z)
			var q := PhysicsRayQueryParameters3D.create(o, Vector3(p.x, floor_y + h, p.z), VISUAL_LAYER)
			q.hit_back_faces = true
			var r := space.intersect_ray(q)
			if r.is_empty():
				continue
			var vy: float = r.position.y
			var q1 := PhysicsRayQueryParameters3D.create(o, Vector3(p.x, vy + 0.15, p.z), 1)
			if not space.intersect_ray(q1).is_empty():
				continue   # a real collider is there too
			if r.collider.get_meta("bottom") - floor_y < OVERHANG_MIN:
				continue   # stands on this floor (a lamp on a crate, a rail on a deck)
			var key: String = r.collider.get_meta("what")
			var clear := vy - floor_y
			if not found.has(key) or clear < found[key].clear:
				found[key] = {"clear": clear, "at": Vector3(p.x, floor_y, p.z), "n": found.get(key, {}).get("n", 0) + 1}
			else:
				found[key].n += 1
		var lines: Array = []
		for k in found:
			if found[k].n < OVERHANG_MIN_SAMPLES:
				continue
			lines.append("%s: %.2f m up over %s (%d samples)" % [k, found[k].clear, _v(found[k].at), found[k].n])
		lines.sort()
		for l in lines:
			print("    OVERHANG %s" % l)
		_check("%s: no visual-only mesh hangs below the %s's %.2f m over the %s" % [id, tall.type, h, _nav_name(nm)],
			lines.is_empty(), "%d sampled points, %d candidate meshes; %s" % [samples, meshes, "; ".join(lines)])
	holder.queue_free()
	await get_tree().physics_frame


## Gives one mesh (instance) a static collider on VISUAL_LAYER if it hangs
## above the ground; returns whether it did.
func _stand_in(arena: Node3D, holder: Node3D, mesh: Mesh, xf: Transform3D, n: Node, idx := -1) -> bool:
	var box: AABB = xf * mesh.get_aabb()
	var c := box.get_center()
	var ground: float = arena.height_at(c.x, c.z)
	if box.position.y - ground < OVERHANG_MIN or box.position.y - ground > 3.5:
		return false
	var faces := mesh.get_faces()
	if faces.is_empty():
		return false
	for i in faces.size():
		faces[i] = xf * faces[i]
	var sh := ConcavePolygonShape3D.new()
	sh.set_faces(faces)
	sh.backface_collision = true
	var body := StaticBody3D.new()
	body.collision_layer = VISUAL_LAYER
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	cs.shape = sh
	body.add_child(cs)
	var what := "%s %s" % [arena.get_path_to(n), mesh.get_class()]
	if idx >= 0:
		what += "[%d]" % idx
	body.set_meta("what", "%s %.1f x %.1f x %.1f at %s" % [what, box.size.x, box.size.y, box.size.z, _v(box.get_center())])
	body.set_meta("bottom", box.position.y)
	holder.add_child(body)
	return true


## Points about OVERHANG_STEP apart over the polygons of a baked navmesh that
## are connected to one of `seeds` (the spawns): islands on roofs and props no
## enemy can reach don't count.
func _nav_samples(nm: NavigationMesh, seeds: Array) -> Array:
	var out: Array = []
	var verts := nm.get_vertices()
	var n := nm.get_polygon_count()
	# polygons that share an edge are connected
	var parent: Array = range(n)
	var edges := {}
	for i in n:
		var poly := nm.get_polygon(i)
		for k in poly.size():
			var a: int = poly[k]
			var b: int = poly[(k + 1) % poly.size()]
			var key := Vector2i(mini(a, b), maxi(a, b))
			if edges.has(key):
				parent[_root(parent, i)] = _root(parent, edges[key])
			else:
				edges[key] = i
	var keep := {}
	for s in seeds:
		var best := -1
		var best_d := INF
		for i in n:
			var poly := nm.get_polygon(i)
			for k in poly.size():
				var d: float = verts[poly[k]].distance_squared_to(s)
				if d < best_d:
					best_d = d
					best = i
		if best >= 0:
			keep[_root(parent, best)] = true
	for i in n:
		if not keep.has(_root(parent, i)):
			continue
		var poly := nm.get_polygon(i)
		for k in range(1, poly.size() - 1):
			var a := verts[poly[0]]
			var b := verts[poly[k]]
			var c := verts[poly[k + 1]]
			var x0 := floorf(minf(a.x, minf(b.x, c.x)) / OVERHANG_STEP) * OVERHANG_STEP
			var x1 := maxf(a.x, maxf(b.x, c.x))
			var z0 := floorf(minf(a.z, minf(b.z, c.z)) / OVERHANG_STEP) * OVERHANG_STEP
			var z1 := maxf(a.z, maxf(b.z, c.z))
			var x := x0
			while x <= x1:
				var z := z0
				while z <= z1:
					var w := _bary(Vector2(x, z), Vector2(a.x, a.z), Vector2(b.x, b.z), Vector2(c.x, c.z))
					if w.x >= 0.0 and w.y >= 0.0 and w.z >= 0.0:
						out.append(Vector3(x, a.y * w.x + b.y * w.y + c.y * w.z, z))
					z += OVERHANG_STEP
				x += OVERHANG_STEP
	return out


func _root(parent: Array, i: int) -> int:
	while parent[i] != i:
		parent[i] = parent[parent[i]]
		i = parent[i]
	return i


func _bary(p: Vector2, a: Vector2, b: Vector2, c: Vector2) -> Vector3:
	var d := (b.y - c.y) * (a.x - c.x) + (c.x - b.x) * (a.y - c.y)
	if absf(d) < 1e-9:
		return Vector3(-1, -1, -1)
	var u := ((b.y - c.y) * (p.x - c.x) + (c.x - b.x) * (p.y - c.y)) / d
	var v := ((c.y - a.y) * (p.x - c.x) + (a.x - c.x) * (p.y - c.y)) / d
	return Vector3(u, v, 1.0 - u - v)


## "box 3.0 x 0.6 x 0.6 rotated (0, 90, 0) at (x, y, z)"
func _describe(o: Object, floor_y: float) -> String:
	if not (o is Node3D):
		return str(o)
	var n: Node3D = o
	for c in n.get_children():
		if not (c is CollisionShape3D):
			continue
		var cs: CollisionShape3D = c
		var xf := cs.global_transform
		var what := "%s %s" % [cs.shape.get_class().trim_suffix("Shape3D").to_lower(), _shape_size(cs.shape)]
		var rot := xf.basis.get_euler() * (180.0 / PI)
		if rot.length() > 1.0:
			what += " rotated %s" % _v(rot)
		return "%s at %s" % [what, _v(xf.origin)]
	return "%s at %s" % [n.name, _v(n.global_position)]


func _shape_size(sh: Shape3D) -> String:
	if sh is BoxShape3D:
		return "%.1f x %.1f x %.1f" % [sh.size.x, sh.size.y, sh.size.z]
	if sh is CylinderShape3D or sh is CapsuleShape3D:
		return "r %.2f h %.1f" % [sh.radius, sh.height]
	if sh is SphereShape3D:
		return "r %.2f" % sh.radius
	return ""


func _v(p: Vector3) -> String:
	return "(%.1f, %.1f, %.1f)" % [p.x, p.y, p.z]
