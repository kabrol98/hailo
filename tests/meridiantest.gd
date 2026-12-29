extends Node
## Meridian's systems test (design doc "Biome hazards"): weak floors and
## fires (campaign/city_hazards.gd, zones/meridian.gd), headless at a fixed
## frame rate:
##   godot --headless --fixed-fps 60 -- --test=meridiantest --zone=meridian --at=landing
## Checks: the weak floors are walkable road on both navmeshes until they go;
## a trooper on one doesn't bring it down, a bulwark does (and doesn't get
## up); the navmesh rebakes without the slab on both maps, the street stays
## passable round the pit and an enemy in the pit walks out up its ramp; a
## blast brings a floor down; a player on a collapsing floor is hurt; fire
## burns the player and the Thorn; the burning arcade is a way through.
## Prints PASS / FAIL per check, then "MERIDIANTEST DONE: N failure(s)".

const EnemyScript = preload("res://scripts/enemy.gd")
const Effects = preload("res://scripts/effects.gd")

var main: Node
var fails := 0
var player: Node3D
var arena: Node
var camp: Node
var hz: Node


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


func _until(cond: Callable, limit: float) -> float:
	var n := int(ceil(limit * Engine.physics_ticks_per_second))
	for i in n:
		if cond.call():
			return float(i) / Engine.physics_ticks_per_second
		await get_tree().physics_frame
	return -1.0


## Waits up to 10 s of real time for `cond` to hold on every navigation map: at a
## fixed frame rate the frames outrun the thread that syncs them. The checks
## after it say so if it never does.
func _synced(cond: Callable) -> void:
	for m in arena.nav_maps:
		for i in 2000:
			if cond.call(m.map):
				break
			OS.delay_msec(5)
			await get_tree().physics_frame


func _teleport(p: Vector3) -> void:
	player.global_position = Vector3(p.x, arena.height_at(p.x, p.z), p.z) + Vector3.UP * 0.5
	player.velocity = Vector3.ZERO
	await _secs(0.3)


func _enemy(type: String, at: Vector3) -> Node3D:
	var e := EnemyScript.new()
	e.setup(type, 7)
	e.player = player
	e.post = at
	arena.get_parent().add_child(e)
	e.global_position = at + Vector3.UP * 0.3
	return e


## The end of a navmesh path from `a` to `b` on `map`, and its length.
func _path(map: RID, a: Vector3, b: Vector3) -> Array:
	var q := NavigationPathQueryParameters3D.new()
	q.map = map
	q.start_position = NavigationServer3D.map_get_closest_point(map, a)
	q.target_position = NavigationServer3D.map_get_closest_point(map, b)
	var res := NavigationPathQueryResult3D.new()
	NavigationServer3D.query_path(q, res)
	var p := res.path
	if p.is_empty():
		return [a, 0.0]
	var length := 0.0
	for i in p.size() - 1:
		length += p[i].distance_to(p[i + 1])
	return [p[p.size() - 1], length]


func _floor(id: String) -> Dictionary:
	return arena.weak_floors.get(id, {})


func _centre(w: Dictionary) -> Vector3:
	var c: Vector2 = (w.rect as Rect2).get_center()
	return Vector3(c.x, float(w.top), c.y)


func _run() -> void:
	arena = main.arena
	player = main.player
	camp = main.campaign
	_check("Meridian is loaded", camp != null and main.Zones.current == "meridian")
	if fails > 0:
		main.test_finished(fails)
		return
	var windows := 0
	var grouped := 0
	for child in arena.deco.get_children():
		if child is MultiMeshInstance3D and child.material_override == arena.mats.lit:
			windows += 1
			if child.is_in_group("lamp_bulb") and child.multimesh.use_colors:
				grouped += 1
	_check("every lit window batch follows the clock and retains its room colours", windows > 0 and grouped == windows,
		"%d of %d batches" % [grouped, windows])
	camp.director.disable()
	main.start_game()
	player.godmode = true
	# a map counts its first sync before the navmesh is in it, and answers zero
	await _synced(func(map: RID): return NavigationServer3D.map_get_iteration_id(map) > 0 \
		and NavigationServer3D.map_get_closest_point(map, arena.player_spawn) != Vector3.ZERO)
	await _secs(1.0)
	hz = camp.hazards.city if camp.hazards != null else null
	_check("the city hazards are up: 5 weak floors, 4 fires", hz != null and hz.floors.size() == 5 and hz.fires.size() == 4,
		"%d floors, %d fires" % [hz.floors.size() if hz else -1, hz.fires.size() if hz else -1])
	if hz == null:
		main.test_finished(fails)
		return
	_posts()
	await _bulwark_floor()
	await _blast_floor()
	await _fire()
	_arcade()
	await _recorder()
	await _under_the_bridge()
	print("MERIDIANTEST DONE: %d failure(s)" % fails)
	main.test_finished(fails)


## Every squad member's post and patrol stop on its navmesh: one 1.2 m off
## (inside a gate pillar's footprint) stood there all game, its head over the
## pillar, and the bot couldn't kill it or walk past.
func _posts() -> void:
	var off: Array = []
	for sq in arena.squads():
		for mem in sq.members:
			var big: bool = mem.type == "bulwark"
			var map: RID = arena.nav_maps[arena.nav_maps.size() - 1 if big else 0].map
			for pp in [mem.post] + (mem.get("route", []) as Array):
				var p: Vector3 = pp
				p.y = arena.floor_at(p)
				var c := NavigationServer3D.map_get_closest_point(map, p)
				if Vector2(c.x - p.x, c.z - p.z).length() > 0.75 or absf(c.y - p.y) > 1.5:
					off.append("%s %s at (%.1f, %.1f)" % [sq.id, mem.type, p.x, p.z])
	_check("every squad post and patrol stop is on its navmesh", off.is_empty(), ", ".join(PackedStringArray(off)))


## The east street's floor: a trooper can't break it, a bulwark can.
func _bulwark_floor() -> void:
	var w := _floor("east_street")
	var c := _centre(w)
	var r: Rect2 = w.rect
	# a point either side of the floor along the street, and the pit's bottom
	var up: Vector2 = w.ramp
	var along := Vector3(up.x, 0, up.y) if up != Vector2.ZERO else Vector3(0, 0, 1)
	var span: float = (r.size.x if absf(along.x) > 0.5 else r.size.y) * 0.5 + 4.0
	var a := c - along * span
	var b := c + along * span
	for m in arena.nav_maps:
		var on := NavigationServer3D.map_get_closest_point(m.map, c)
		_check("r %.2f: the weak floor is road on the navmesh" % (m.mesh as NavigationMesh).agent_radius, absf(on.y - c.y) < 0.6
			and Vector2(on.x, on.z).distance_to(Vector2(c.x, c.z)) < 1.5, str(on))
	var straight: float = _path(arena.nav_maps[0].map, a, b)[1]
	_check("the path along the street crosses it", straight < span * 2.0 + 3.0, "%.1f m" % straight)
	var tr := _enemy("trooper", c)
	await _secs(3.0)
	_check("a trooper on it doesn't bring it down", not w.collapsed and hz.collapses == 0)
	tr.queue_free()
	var rebakes0: int = arena.rebakes
	var bw := _enemy("bulwark", c)
	var t := await _until(func(): return w.collapsed, 4.0)
	_check("a bulwark on it brings it down", t >= 0.0 and hz.collapses == 1, "after %.1f s" % t)
	await _secs(0.3)
	_check("the bulwark doesn't get up", not is_instance_valid(bw) or not bw.alive)
	# the bake runs on worker threads in real time, while game time here runs
	# as fast as the frames go: wait on the wall clock (a CI runner missed 20
	# game-seconds)
	var t0 := Time.get_ticks_msec()
	while arena.rebakes <= rebakes0 and Time.get_ticks_msec() - t0 < 30000:
		await get_tree().physics_frame
	t = (Time.get_ticks_msec() - t0) / 1000.0 if arena.rebakes > rebakes0 else -1.0
	_check("the navmesh rebakes without the slab", t >= 0.0, "after %.1f s (wall clock)" % t)
	await _secs(0.5)
	var bottom := Vector3(c.x, -arena.WEAK_DEPTH, c.z) - along * 1.0
	await _synced(func(map: RID): return NavigationServer3D.map_get_closest_point(map, bottom).y < -1.5)
	for m in arena.nav_maps:
		var tag := "r %.2f: " % (m.mesh as NavigationMesh).agent_radius
		var on := NavigationServer3D.map_get_closest_point(m.map, bottom)
		_check(tag + "the navmesh is down in the pit now", on.y < -1.5, str(on))
		var res: Array = _path(m.map, a, b)
		var end: Vector3 = res[0]
		_check(tag + "the street is still passable round or through the pit", end.distance_to(NavigationServer3D.map_get_closest_point(m.map, b)) < 1.0,
			"ends %.1f m off" % end.distance_to(b))
	# an enemy in the pit walks out up the ramp
	var st := _enemy("stalker", bottom)
	st.aware = true
	st.awareness = "combat"
	st.known_pos = a
	await _teleport(a - along * 6.0)
	t = await _until(func(): return st.global_position.y > -0.5 or not st.alive, 25.0)
	_check("an enemy in the pit climbs out", t >= 0.0 and st.alive, "at %s" % st.global_position)
	st.queue_free()
	await _secs(0.5)


## A grenade on the north gate's floor brings it down, with the player on it.
func _blast_floor() -> void:
	var w := _floor("north_gate")
	var c := _centre(w)
	await _teleport(c + Vector3(2.0, 0, 0))
	player.godmode = false
	player.health = player.max_health
	player.shield = 0.0
	player.shield_delay = 1e9
	var h0: float = player.health
	Effects.explode(player, c + Vector3(-2.0, 0.3, 0), 5.0, 30.0, "explosive", null)
	var t := await _until(func(): return w.collapsed, 1.0)
	_check("a blast brings a weak floor down", t >= 0.0)
	await _secs(1.0)
	_check("the player on it falls and is hurt", player.global_position.y < -1.0 and player.health < h0,
		"y %.1f, hp %.0f -> %.0f" % [player.global_position.y, h0, player.health])
	player.godmode = true
	player.health = player.max_health
	# a blast well away from the others leaves them be
	var left: int = hz.floors.filter(func(f): return not f.collapsed).size()
	_check("the other floors stand", left == 3, "%d standing" % left)


func _fire() -> void:
	var f: Dictionary = hz.fires[0]
	var at: Vector3 = f.at
	await _teleport(at + Vector3(0, 0, 0.5))
	player.godmode = false
	player.health = player.max_health
	player.shield = 0.0
	player.shield_delay = 1e9
	var h0: float = player.health
	await _secs(1.5)
	_check("fire burns the player", player.health < h0 and hz.in_fire(player.global_position), "%.0f -> %.0f" % [h0, player.health])
	player.godmode = true
	player.health = player.max_health
	await _teleport(at + Vector3(0, 0, f.r + 4.0))
	var e := _enemy("trooper", at)
	var hp0: float = e.health + e.shield
	var b0: int = hz.enemy_burns
	await _secs(1.5)
	_check("fire burns the Thorn", hz.enemy_burns > b0 and (not e.alive or e.health + e.shield < hp0))
	e.queue_free()


## The arcade: a way from the precinct's street to the underpass.
func _arcade() -> void:
	var a := Vector3(-72, 0.2, 5)
	var b := Vector3(-72, 0.2, -37)
	for m in arena.nav_maps:
		var res: Array = _path(m.map, a, b)
		var end: Vector3 = res[0]
		_check("r %.2f: the arcade is a way through" % (m.mesh as NavigationMesh).agent_radius,
			end.distance_to(NavigationServer3D.map_get_closest_point(m.map, b)) < 1.0 and float(res[1]) < 60.0,
			"%.0f m, ends %.1f m off" % [res[1], end.distance_to(b)])


## Start tucked behind the metro shutter after clearing Square Hive.
## Skipping the first two path corners used to strand the bot here until dawn.
func _recorder() -> void:
	camp.by_id["meridian.hive.square"].load_state({"state": "complete"})
	var recorder: Node = camp.by_id["meridian.intel.square"]
	recorder.reveal()
	camp.track(recorder)
	await _teleport(Vector3(-9.75, 0, -125.2))
	player.rotation.y = PI
	player.autobot = true
	var elapsed := await _until(recorder.is_complete, 15.0)
	player.autobot = false
	_check("the bot reaches the Square Recorder from the metro", elapsed >= 0.0, "at %s" % player.global_position)


## Off the side of the garage's bridge you land on a roof beside its fourth
## deck, 1.7 m under the parapet: the bot stood there for the rest of a run.
func _under_the_bridge() -> void:
	var cache: Node = camp.by_id["meridian.cache.garage"]
	cache.reveal()
	camp.track(cache)
	player.global_position = Vector3(36.0, 21.6, 155.5)
	player.velocity = Vector3.ZERO
	player.autobot = true
	var elapsed := await _until(func() -> bool: return player.global_position.x > 41.0 and player.is_on_floor(), 25.0)
	player.autobot = false
	_check("the roof under the garage's bridge has a way back up", elapsed >= 0.0, "at %s" % player.global_position)
