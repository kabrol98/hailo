extends Node
## Campaign awareness test: enemy awareness states, perception, noise, squad
## alerts, idle scans (whose phase must come from who the guard is, not from
## what else was allocated), leash / search / return, a holdout and a hive, run
## in a zone with the game's own code. Run headless at a fixed frame rate (game
## time then runs much faster than real time):
##   godot --headless --fixed-fps 60 -- --test=awaretest --zone=jungle --at=landing
## Prints PASS / FAIL per check, then "AWARETEST DONE: N failure(s)", and exits
## with the number of failures.
##
## The director's own squads are switched off; the test places its enemies
## itself, around the player at the landing zone, then moves the player to
## the holdout and the hive.

const EnemyScript = preload("res://scripts/enemy.gd")
const SquadScript = preload("res://scripts/campaign/squad.gd")

var main: Node
var fails := 0
var player: Node3D
var arena: Node
var spawned: Array = []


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


## Wait up to `limit` s for `cond` to hold; returns the game time it took, or -1.
func _until(cond: Callable, limit: float) -> float:
	var n := int(ceil(limit * Engine.physics_ticks_per_second))
	for i in n:
		if cond.call():
			return float(i) / Engine.physics_ticks_per_second
		await get_tree().physics_frame
	return -1.0


func _ground(p: Vector3) -> Vector3:
	return Vector3(p.x, arena.height_at(p.x, p.z), p.z)


func _yaw_to(from: Vector3, to: Vector3) -> float:
	var d := to - from
	return atan2(-d.x, -d.z)


func _spawn(type: String, pos: Vector3, yaw: float) -> Node:
	var e := EnemyScript.new()
	e.setup(type, 1)
	e.player = player
	e.aware = true
	e.post = _ground(pos)
	e.post_yaw = yaw
	e.leash_home = e.post
	e.leash = 40.0
	e.awareness = "guard"
	main.world.add_child(e)
	e.global_position = e.post + Vector3.UP * 0.3
	e.rotation.y = yaw
	spawned.append(e)
	return e


func _clear() -> void:
	for e in spawned:
		if is_instance_valid(e):
			e.queue_free()
	spawned.clear()
	await _secs(0.1)


func _teleport(p: Vector3) -> void:
	player.global_position = _ground(p) + Vector3.UP * 0.5
	player.velocity = Vector3.ZERO
	await _secs(0.3)


## A spot `dist` m from the player with a clear line of sight to them, tried
## around the compass.
## A spot `dist` m from the player on open ground with a clear line to them.
## `beyond` > 0 also wants open ground that far further out (a second enemy).
func _clear_spot(dist: float, beyond := 0.0) -> Vector3:
	var pp: Vector3 = player.global_position
	for i in 24:
		var a := TAU * i / 24.0
		var out := Vector3(cos(a), 0, sin(a))
		var p := _ground(pp + out * dist)
		if absf(p.y - _ground(pp).y) > 0.5:
			continue   # over an edge: it loses sight of the player as it walks in
		if _open(p, pp) and (beyond <= 0.0 or _open(_ground(pp + out * (dist + beyond)), pp)):
			return p
	return Vector3.INF


func _open(p: Vector3, pp: Vector3) -> bool:
	var space: PhysicsDirectSpaceState3D = player.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 1.45, pp + Vector3.UP * 1.3, 1)
	# down from above, so a rock or prop the spot is inside (whose top is
	# above it) counts too
	var q2 := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 6.0, p + Vector3.DOWN * 1.0, 1)
	var floor_hit := space.intersect_ray(q2)
	return space.intersect_ray(q).is_empty() and (floor_hit.is_empty() or floor_hit.position.y < p.y + 0.5)


func _run() -> void:
	arena = main.arena
	player = main.player
	_check("a zone with a director is loaded", main.Zones.current != "" and main.director != null)
	if fails > 0:
		main.test_finished(fails)
		return
	main.director.disable()
	main.start_game()
	player.godmode = true
	player.scripted = true
	# enemies query their navigation maps as soon as they think
	for m in arena.nav_maps:
		while NavigationServer3D.map_get_iteration_id(m.map) == 0:
			await get_tree().physics_frame
	await _secs(0.5)
	EnemyScript.night = false

	await _wave_mode()
	await _sight()
	await _night_and_crouch()
	await _noise()
	await _damage()
	await _squad()
	await _scan_identity()
	await _scan_replay()
	await _scan_loners()
	await _sentry_head()
	await _stalker()
	await _patrol_alerts()
	await _leash()
	await _holdout()
	await _hive()
	print("AWARETEST DONE: %d failure(s)" % fails)
	main.test_finished(fails)


func _wave_mode() -> void:
	var e := EnemyScript.new()
	e.setup("trooper", 3)
	e.player = player
	main.world.add_child(e)
	e.global_position = _ground(player.global_position + Vector3(0, 0, -30)) + Vector3.UP * 0.3
	await _secs(0.2)
	_check("wave-mode enemy starts in combat and stays out of the aware group",
		not e.aware and e.awareness == "combat" and not e.is_in_group("aware") and e.hud_cue() == "" and e.find_children("*", "Label3D", true, false).is_empty())
	e.queue_free()
	await _secs(0.1)


func _sight() -> void:
	var p := _clear_spot(20.0)
	_check("found a clear spot 20 m out", p != Vector3.INF)
	if p == Vector3.INF:
		return
	var pp: Vector3 = player.global_position
	# facing the player: investigate, then combat
	var e := _spawn("trooper", p, _yaw_to(p, pp))
	var states: Array = []
	var t := await _until(func():
		if states.is_empty() or states[-1] != e.awareness:
			states.append(e.awareness)
		return e.awareness == "combat", 6.0)
	_check("a guard facing the player at 20 m detects them", t > 0.3 and t < 3.5, "combat after %.2f s via %s" % [t, states])
	_check("detection passes through investigate first", states.has("investigate"), str(states))
	await _secs(0.1)
	_check("combat requests a HUD chevron", e.hud_cue() == "combat")
	await _clear()
	# facing away: nothing
	e = _spawn("trooper", p, _yaw_to(p, pp) + PI)
	await _secs(3.0)
	_check("a guard facing away at 20 m doesn't notice", e.awareness == "guard" and e.detect == 0.0,
		"%s detect %.2f" % [e.awareness, e.detect])
	await _clear()
	# out of sight range
	var far := _clear_spot(45.0)
	if far != Vector3.INF:
		e = _spawn("trooper", far, _yaw_to(far, pp))
		await _secs(3.0)
		_check("a guard 45 m out (sight 35 m) doesn't notice", e.awareness == "guard" and e.detect == 0.0,
			"%s detect %.2f" % [e.awareness, e.detect])
		await _clear()


func _night_and_crouch() -> void:
	var e := _spawn("trooper", player.global_position + Vector3(0, 0, -25), 0.0)
	await _secs(0.1)
	var day: float = e.sight_range()
	EnemyScript.night = true
	player.set_flashlight(false)
	var dark: float = e.sight_range()
	player.set_flashlight(true)
	var lit: float = e.sight_range()
	EnemyScript.night = false
	player.set_flashlight(false)
	_check("sight is 35 m by day, 60% at night, 140% with the flashlight on",
		is_equal_approx(day, 35.0) and is_equal_approx(dark, 21.0) and is_equal_approx(lit, 49.0),
		"%.1f / %.1f / %.1f" % [day, dark, lit])
	var stand: float = e.detect_rate(20.0)
	player.crouching = true
	var crouch: float = e.detect_rate(20.0)
	player.crouching = false
	_check("crouching halves the detection rate", is_equal_approx(crouch, stand * 0.5), "%.2f vs %.2f" % [crouch, stand])
	# undergrowth: the nearest cover cell to the player
	var home: Vector3 = player.global_position
	var cell := Vector2i.ZERO
	var best := 1e9
	for c: Vector2i in arena.cover_cells:
		var d := Vector2(c.x * arena.COVER_CELL - home.x, c.y * arena.COVER_CELL - home.z).length()
		if d < best:
			best = d
			cell = c
	_check("the zone has undergrowth cover", not arena.cover_cells.is_empty(), "%d cells" % arena.cover_cells.size())
	var inside := Vector3((cell.x + 0.5) * arena.COVER_CELL, home.y, (cell.y + 0.5) * arena.COVER_CELL)
	player.global_position = inside
	var hidden: float = e.detect_rate(20.0)
	player.global_position = home
	_check("standing in undergrowth halves it again", arena.in_foliage(inside) and is_equal_approx(hidden, stand * 0.5),
		"%.2f vs %.2f" % [hidden, stand])
	var lancer := _spawn("lancer", player.global_position + Vector3(0, 0, 25), PI)
	await _secs(0.1)
	_check("lancers see to 60 m", is_equal_approx(lancer.sight_range(), 60.0))
	await _clear()


func _noise() -> void:
	var pp: Vector3 = player.global_position
	var near := _spawn("trooper", pp + Vector3(15, 0, 0), _yaw_to(pp, pp + Vector3(15, 0, 0)))
	var mid := _spawn("stalker", pp + Vector3(-45, 0, 0), _yaw_to(pp, pp + Vector3(-45, 0, 0)))
	var out := _spawn("stalker", pp + Vector3(0, 0, -75), 0.0)
	await _secs(0.2)
	# a carbine shot: heard to 60 m, combat inside 20 m
	get_tree().call_group("aware", "hear", pp, 60.0)
	await _secs(0.1)
	_check("a shot 15 m away means combat", near.awareness == "combat", near.awareness)
	_check("a shot 45 m away means investigate", mid.awareness == "investigate", mid.awareness)
	_check("a shot 75 m away goes unheard", out.awareness == "guard", out.awareness)
	_check("the investigator heads for the noise", mid.known_pos.distance_to(pp) < 0.1)
	await _clear()


func _damage() -> void:
	var pp: Vector3 = player.global_position
	var e := _spawn("trooper", pp + Vector3(0, 0, -25), 0.0)
	await _secs(0.2)
	e.take_damage(5.0, "ballistic", pp, null)
	_check("damage puts it in combat aimed at the shooter", e.awareness == "combat" and e.known_pos.distance_to(pp) < 0.1)
	await _clear()


func _squad() -> void:
	var pp: Vector3 = player.global_position
	var base := pp + Vector3(0, 0, -40)
	var sq = SquadScript.new({"id": "t", "home": base, "leash": 40.0, "members": [
		{"type": "trooper", "post": base, "yaw": 0.0},
		{"type": "stalker", "post": base + Vector3(10, 0, 0), "yaw": 0.0},
		{"type": "stalker", "post": base + Vector3(-45, 0, 0), "yaw": 0.0}]})
	sq.spawn(main.world, player, arena)
	spawned.append_array(sq.members)
	await _secs(0.3)
	var a: Node = sq.members[0]
	var b: Node = sq.members[1]
	var c: Node = sq.members[2]
	c.health = 20.0
	a.alert(pp)
	await _secs(0.2)
	_check("a squad mate doesn't react instantly", b.awareness != "combat")
	await _secs(0.5)
	_check("a squad mate within 30 m follows into combat after 0.5 s", b.awareness == "combat", b.awareness)
	_check("a squad mate 45 m away doesn't", c.awareness == "guard", c.awareness)
	b.take_damage(1e6, "ballistic", pp, null)
	await _secs(0.1)
	_check("a killed member leaves the roster", sq.size() == 2 and sq.members.size() == 2)
	sq.despawn()
	await _secs(0.1)
	_check("despawn removes the enemies, the roster remembers", sq.size() == 2 and get_tree().get_nodes_in_group("aware").is_empty())
	spawned.clear()
	await _secs(0.1)
	sq.spawn(main.world, player, arena)
	spawned.append_array(sq.members)
	await _secs(0.1)
	var hurt: Node = null
	for m in sq.members:
		if m.type == "stalker":
			hurt = m
	_check("a survivor comes back with the health it had", hurt != null and is_equal_approx(hurt.health, 20.0),
		"%.0f" % (hurt.health if hurt != null else -1.0))
	sq.despawn()
	spawned.clear()
	await _secs(0.1)


## A calm guard's scan turns its view cone, so where in the sweep it starts
## must come from who it is: the squad's id and the index in its spec.
func _scan_identity() -> void:
	var spec := _scan_spec(player.global_position + Vector3(0, 0, -40), 0.0)
	var sq = SquadScript.new(spec)
	sq.spawn(main.world, player, arena)   # no tick has run yet: it is set before the first scan
	var first := _phases(sq)
	var close := _closest(first.values())
	_check("each squad member starts its scan from the squad's id and its own index",
		first.size() == 5 and first.keys().all(func(i): return first[i] >= 0.0 and first[i] == sq.scan_phase(i)), str(first))
	_check("no two of five guards scan together", close > deg_to_rad(45.0), "closest pair %.0f deg apart" % rad_to_deg(close))
	await _secs(2.0)
	var off := 0.0
	for e in sq.members:
		off = maxf(off, absf(angle_difference(e.rotation.y, e.post_yaw + sin(e.aware_t * 0.45 + first[int(e.get_meta(&"spec").i)]) * 0.8)))
	_check("and faces where that phase says", off < 0.12, "%.3f rad off at most" % off)
	var held := _clutter(3)
	sq.despawn()
	sq.spawn(main.world, player, arena)
	_check("the same phases after a despawn", _phases(sq) == first)
	sq.members[1].take_damage(1e6, "ballistic", sq.members[1].global_position, null)
	sq.despawn()
	held.append_array(_clutter(11))
	sq.spawn(main.world, player, arena)
	var left := first.duplicate()
	left.erase(1)
	_check("a casualty doesn't move the survivors' phases", _phases(sq) == left, str(_phases(sq)))
	var saved: Array = str_to_var(var_to_str(sq.save_state()))
	sq.despawn()
	var loaded = SquadScript.new(_scan_spec(player.global_position + Vector3(0, 0, -40), 0.0))
	loaded.load_state(saved)
	loaded.spawn(main.world, player, arena)
	_check("nor does saving and loading", _phases(loaded) == left, str(_phases(loaded)))
	loaded.despawn()
	loaded.tier = 5
	loaded.restore()
	loaded.spawn(main.world, player, arena)
	_check("nor coming back at a higher threat", _phases(loaded) == first)
	loaded.despawn()
	# the zone's own squads: one id each (a shared id would scan in step),
	# apart within each, and not all starting alike
	var ids := {}
	for z in main.director.squads:
		ids[z.id] = true
	_check("every squad in the zone has an id of its own", ids.size() == main.director.squads.size() and not ids.has(""), "%d squads" % ids.size())
	var worst := TAU
	var starts := {}
	for s in arena.squads():
		var p: Array = range(s.members.size()).map(func(i): return EnemyScript.scan_phase_for(s.id, i))
		worst = minf(worst, _closest(p))
		starts[int(p[0] / TAU * 8.0)] = true
	_check("the zone's squads keep their guards apart and start all round the cycle", worst > deg_to_rad(30.0) and starts.size() >= 5,
		"closest pair %.0f deg, first guards in %d of 8 octants" % [rad_to_deg(worst), starts.size()])
	_release(held)
	await _secs(0.1)


## Scenery changes what is allocated before a guard, not what it can see: the
## same approach gets the same scan, the same meter and the same first alert.
## A wall, unlike clutter, does change it.
func _scan_replay() -> void:
	var pp: Vector3 = player.global_position
	var p := _clear_spot(18.0)
	if p == Vector3.INF:
		_check("found a clear spot for the scan replay", false)
		return
	# facing 75 deg off the player: outside the 55 deg cone until the sweep
	# comes round, so the phase decides when they are seen
	var spec := _scan_spec(p, _yaw_to(p, pp) + deg_to_rad(75.0))
	var plain := await _watch(spec)
	_check("the scan brings the player into view and the squad reacts", plain[-1][1].has("combat"), "tick %d %s" % [plain.size(), plain[-1][1]])
	var same: Array = []
	for n in [1, 6, 40, 333]:
		var held := _clutter(n)
		same.append((await _watch(spec)) == plain)
		_release(held)
	_check("the same scan, detection and first alert whatever else is allocated", same.all(func(ok): return ok), str(same))
	# real cover on the same approach
	var wall := _wall(pp, p)
	var blocked := await _watch(spec)
	_check("a wall in the way still hides the player from every guard", not blocked.any(func(r): return r[1].any(func(a): return a != "guard") or r[2].any(func(d): return d > 0.0)),
		str(blocked[-1].slice(1, 3)))
	_check("and the guards behind it scan just the same", blocked.slice(0, 20).map(func(r): return r[0]) == plain.slice(0, 20).map(func(r): return r[0]))
	wall.queue_free()
	await _secs(0.1)
	var again := await _watch(spec)
	_check("with the wall gone they see the player as before", again == plain)
	# breaking the line half-way
	var sq = SquadScript.new(spec)
	sq.spawn(main.world, player, arena)
	var seen := func(): return sq.members.map(func(e): return e.detect).max()
	var t := await _until(func(): return seen.call() > 0.2, 12.0)
	wall = _wall(pp, p)
	await _secs(3.0)
	_check("stepping behind cover before they are sure loses them", t >= 0.0 and seen.call() == 0.0 and not sq.in_combat(), "detect %.2f after %.1f s" % [seen.call(), t])
	wall.queue_free()
	sq.despawn()
	await _secs(0.1)


## Enemies with no squad (hive pods, uplink waves, boss adds) go on guard too
## once they lose the player.
func _scan_loners() -> void:
	var at: Vector3 = player.global_position + Vector3(0, 0, -30)
	var a := _spawn("trooper", at, 0.0)
	var b := _spawn("trooper", at + Vector3(2.5, 0, 0), 0.0)
	var phase: float = a._scan()
	var other: float = b._scan()
	await _clear()
	var held := _clutter(5)
	var c := _spawn("trooper", at, 0.0)
	_check("an enemy with no squad scans by its type and post", c._scan() == phase and phase >= 0.0 and phase < TAU and other != phase,
		"%.2f, %.2f next to it" % [phase, other])
	c.scan_phase = -1.0
	seed(7)
	var want := randi()
	seed(7)
	c._scan()
	EnemyScript.scan_phase_for("t", 3)
	_check("picking a phase leaves the shared random stream alone", randi() == want)
	randomize()
	_release(held)
	await _clear()


## A sentry's head turns for show: it watches and fires by its post's facing.
func _sentry_head() -> void:
	var pp: Vector3 = player.global_position
	var p := _clear_spot(24.0)
	if p == Vector3.INF:
		_check("found a clear spot for the sentry", false)
		return
	var runs: Array = []
	for phase in [0.0, PI * 0.5]:
		var e := _spawn("sentry", p, _yaw_to(p, pp) + deg_to_rad(60.0))
		e.scan_phase = phase
		var meter: Array = []
		var head := 0.0
		for i in 45:
			await get_tree().physics_frame
			meter.append([e.detect, e.awareness, e.rotation.y, e.in_arc(pp)])
			if e.awareness == "guard":
				head = e.turret.rotation.y
		runs.append([meter, head])
		await _clear()
	_check("a sentry's idle head turn doesn't change what it sees or can hit", runs[0][0] == runs[1][0] and absf(runs[0][1] - runs[1][1]) > 0.3
		and runs[0][0][-1][0] > 0.0 and runs[0][0][-1][3], "head %.2f / %.2f, meter %.2f" % [runs[0][1], runs[1][1], runs[0][0][-1][0]])


func _scan_spec(at: Vector3, yaw: float) -> Dictionary:
	var members: Array = []
	for m in [["trooper", 0.0, 0.0], ["trooper", 2.5, 0.0], ["stalker", -2.5, 0.0], ["stalker", 0.0, 2.5], ["howler", 0.0, -2.5]]:
		members.append({"type": m[0], "post": at + Vector3(m[1], 0, m[2]), "yaw": yaw, "elite": ""})
	return {"id": "scan_test", "home": at, "leash": 40.0, "members": members}


## Member index -> scan phase of the live members.
func _phases(sq) -> Dictionary:
	var out := {}
	for e in sq.members:
		if e.alive:
			out[int(e.get_meta(&"spec").i)] = e.scan_phase
	return out


## The smallest gap (radians, round the cycle) between any two phases.
func _closest(phases: Array) -> float:
	var best := TAU
	for i in phases.size():
		for j in i:
			best = minf(best, absf(angle_difference(phases[i], phases[j])))
	return best


## Spawns the squad and records [yaws, awareness, meters] a tick, up to and
## including the first tick anyone is in combat (6 s at most).
func _watch(spec: Dictionary) -> Array:
	var sq = SquadScript.new(spec)
	sq.spawn(main.world, player, arena)
	var out: Array = []
	for i in 360:
		await get_tree().physics_frame
		out.append([sq.members.map(func(e): return e.rotation.y), sq.members.map(func(e): return e.awareness), sq.members.map(func(e): return e.detect)])
		if sq.in_combat():
			break
	sq.despawn()
	await _secs(0.1)
	return out


## `n` inert objects and nodes, which shift every object id after them.
func _clutter(n: int) -> Array:
	var out: Array = []
	for i in n:
		out.append(RefCounted.new())
		if i % 3 == 0:
			var node := Node3D.new()
			main.world.add_child(node)
			out.append(node)
	return out


func _release(held: Array) -> void:
	for o in held:
		if o is Node:
			o.queue_free()
	held.clear()


## A 12 m wide wall 1.5 m from `at`, facing `from`.
func _wall(at: Vector3, from: Vector3) -> StaticBody3D:
	var dir := (from - at).slide(Vector3.UP).normalized()
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(12.0, 8.0, 0.4)
	shape.shape = box
	body.add_child(shape)
	main.world.add_child(body)
	body.global_position = at + dir * 1.5
	body.rotation.y = atan2(-dir.x, -dir.z)
	return body


func _stalker() -> void:
	var pp: Vector3 = player.global_position
	var p := _clear_spot(15.0)
	if p == Vector3.INF:
		_check("found a clear spot for the Stalker test", false)
		return
	var e := _spawn("stalker", p, _yaw_to(p, pp))
	e.alert(pp)
	var t := await _until(func(): return e.spitter_recovery > 0.0, 1.4)
	_check("Stalker fires before leaping", t >= 0.0 and not e.leaping and e.leap_cd > 0.0 and e.speed < 7.2, "after %.2f s" % t)
	# Keep line of sight while both have crossed the patrol boundary.
	e.leash_home = p + (p - pp).normalized() * 30.0
	e.leash = 18.0
	e.los = true
	e._aware(0.2, 10.0, true)
	_check("Stalker gives up across open terrain", e.awareness == "return" and e.goal == e.post)
	e.alert(pp)
	e.hear(pp, 100.0)
	_check("distant alerts cannot restart the chase", e.awareness != "combat")
	e.alert(e.leash_home)
	_check("it can defend its patrol again", e.awareness == "combat")
	await _clear()


## On the Hulk the middle patrol turned home 40 m from its anchor. Blasts
## 58 m from home kept calling it back even with the player 70 m away.
func _patrol_alerts() -> void:
	var pp: Vector3 = player.global_position
	var e := _spawn("stalker", pp + Vector3.BACK * 30.0, 0.0)
	e.leash_home = pp + Vector3.BACK * 70.0
	e.post = e.leash_home
	var blast := pp + Vector3.BACK * 12.0
	e.alert(e.post)
	e._aware(0.1, 30.0, true)
	_check("the Stalker turns home at the patrol boundary", e.awareness == "return" and e.goal == e.post)
	# Just inside the boundary, another alert would turn it around again.
	e.global_position += Vector3.BACK * 0.5
	get_tree().call_group("aware", "hear", blast, 80.0)
	e.alert_later(blast, 0.05)
	e._aware(0.1, 30.5, true)
	_check("blast and squad alerts beyond the patrol do not restart pursuit",
		e.awareness == "return" and e.goal == e.post, e.awareness)
	e.hear(blast, 45.0)
	_check("more distant noise cannot divert the returning Stalker", e.awareness == "return", e.awareness)
	e.alert(e.post)
	e.los = false
	e.hear(blast, 80.0)
	_check("a blast outside the patrol cannot override a local threat", e.awareness == "combat" and e.known_pos == e.post)
	e._set_awareness("return")
	player.global_position = blast
	e.hear(blast, 80.0)
	_check("the Stalker can pursue again when the player returns", e.awareness == "combat" and e.known_pos == blast)
	player.global_position = pp
	await _clear()


func _leash() -> void:
	var pp: Vector3 = player.global_position
	var p := _clear_spot(22.0, 3.0)
	if p == Vector3.INF:
		_check("found a clear spot for the leash test", false)
		return
	var e := _spawn("trooper", p, _yaw_to(p, pp))
	var tp := _ground(p + Vector3(p.x - pp.x, 0, p.z - pp.z).normalized() * 3.0)
	var tight := _spawn("trooper", tp, _yaw_to(tp, pp))
	tight.leash = 0.0
	await _secs(0.2)
	e.alert(pp)
	tight.alert(pp)
	# vanish: far away, out of sight
	await _teleport(pp + Vector3(0, 0, -160))
	var seq: Array = []
	var seq_t: Array = []
	var t := await _until(func():
		if seq.is_empty() or seq[-1] != e.awareness:
			seq.append(e.awareness)
		if seq_t.is_empty() or seq_t[-1] != tight.awareness:
			seq_t.append(tight.awareness)
		return e.awareness == "guard" and tight.awareness == "guard", 60.0)
	_check("losing the player: combat, search after 8 s, return, back on guard", seq == ["combat", "search", "return", "guard"] and t > 15.0,
		"%s in %.1f s" % [seq, t])
	_check("past its leash it gives up and returns without searching", seq_t == ["combat", "return", "guard"], str(seq_t))
	_check("it walked back to its post", e.global_position.distance_to(e.post) < 2.5, "%.1f m off" % e.global_position.distance_to(e.post))
	await _clear()
	await _teleport(pp)


func _holdout() -> void:
	var h: Node = main.campaign.holdouts[0]
	await _teleport(arena.pois()["holdout"])
	h.request_start()
	await _secs(0.5)
	_check("the holdout asks before raising the barriers", h.state == "dormant" and h.walls.is_empty())
	h.activate()
	await _secs(2.5)
	var space: PhysicsDirectSpaceState3D = player.get_world_3d().direct_space_state
	var c: Vector3 = h.center
	var blocked := 0
	for i in 8:
		var a := TAU * i / 8.0 + 0.2
		var dir := Vector3(cos(a), 0, sin(a))
		var from := _ground(c + dir * (h.radius - 3.0)) + Vector3.UP * 1.5
		var to := _ground(c + dir * (h.radius + 3.0)) + Vector3.UP * 1.5
		if not space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1)).is_empty():
			blocked += 1
	_check("holdout barriers are up all round", blocked == 8, "%d/8 rays blocked" % blocked)
	var waves: Node = main.waves
	var t := await _until(func(): return waves.in_wave, 9.0)
	_check("the first holdout wave starts", t >= 5.0 and waves.wave == 1 and waves.max_alive == 2 and waves.remaining() == 5, "wave %d" % waves.wave)
	var escaped := 0
	var done := await _until(func():
		for e in get_tree().get_nodes_in_group("enemy"):
			if e.aware or not e.alive:
				continue
			if not h.inside(e.global_position, 1.5):
				escaped += 1
			# let them walk in a little before they go down
			if e.global_position.distance_to(player.global_position) < 18.0 or randf() < 0.01:
				e.take_damage(1e6, "ballistic", player.global_position, null)
		return h.state == "complete", 300.0)
	_check("the holdout runs its waves and completes", done >= 0.0 and h.waves_done == h.wave_count,
		"%d/%d waves, %.0f s" % [h.waves_done, h.wave_count, done])
	_check("no wave enemy got outside the barriers", escaped == 0, "%d samples outside" % escaped)
	_check("waves stop after the holdout", not waves.auto_start and waves.defense == null and EnemyScript.exclusions.is_empty())
	await _secs(2.5)
	_check("barriers drop", h.walls.is_empty() and get_tree().get_nodes_in_group("enemy").is_empty())


func _hive() -> void:
	var hive: Node = main.campaign.hives[0]
	await _teleport(arena.pois()["hive approach"])
	for sq in hive.squads:
		sq.spawn(main.world, player, arena)
	await _secs(1.0)
	var n: int = hive.garrison_left()
	_check("the hive garrison is in place", n >= 10, "%d" % n)
	var calm := true
	for sq in hive.squads:
		for e in sq.members:
			calm = calm and e.awareness in ["guard", "patrol"]
	_check("the garrison starts calm (the approach is out of sight)", calm)
	var first: Node = hive.squads[0].members[0]
	# the zone's hives have alarm spores (only a howler reaching one rouses
	# them; elitetest covers that): check the rule for hives without them
	hive.alarm_only = false
	for sq in hive.squads:
		for e in sq.members:
			if e.type == "howler":
				e.howled = true   # (so it doesn't raise the alarm first)
	first.alert(player.global_position)
	var t := await _until(func(): return hive.full_alert, 8.0)
	_check("5 s of fighting puts the hive on full alert", t > 4.0 and t < 7.0, "%.1f s" % t)
	var all_combat := true
	await _secs(1.0)
	for sq in hive.squads:
		for e in sq.members:
			all_combat = all_combat and e.awareness == "combat"
	_check("full alert brings the whole garrison", all_combat)
	t = await _until(func(): return not hive.pod_enemies.is_empty(), 12.0)
	_check("spawner pods give the opening fight breathing room", t >= 8.0)
	hive.heart.take_damage(1e6, "explosive", player.global_position, null)
	await _secs(0.6)
	_check("heart destroyed (not unseen: the hive was on alert)", hive.heart_down and not hive.unseen and not hive.done)
	var cleared := await _until(func():
		for sq in hive.squads:
			for e in sq.members.duplicate():
				if is_instance_valid(e) and e.alive and randf() < 0.05:
					e.take_damage(1e6, "ballistic", player.global_position, null)
		for e in hive.pod_enemies:
			if is_instance_valid(e) and e.alive:
				e.take_damage(1e6, "ballistic", player.global_position, null)
		return hive.done, 30.0)
	_check("killing the garrison clears the hive", cleared >= 0.0 and hive.garrison_left() == 0)
	await _secs(0.6)
	_check("its pods break with it", hive.get_children().filter(func(c): return c.is_in_group("hive_part") and not c.is_queued_for_deletion()).is_empty())
