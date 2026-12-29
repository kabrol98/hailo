extends Node
## Desert systems test: sandstorms, sabotage and the Lancer Spire, with the
## game's own code, headless at a fixed frame rate:
##   godot --headless --fixed-fps 60 -- --test=desertsystems --zone=desert --at=landing
## Sandstorm: none at the start; one ramps in, thickens the fog, halves
## everyone's sight and keeps lancers from locking on past 25 m (a real
## lancer, 40 m out then 12 m), ramps out and puts the fog back; the timer
## only starts them by day, with time to blow out before dusk.
## The Spire's reach down the canyon (campaign/spire_watch.gd): its light finds
## a player in the open, warns, locks and hurts one who stays; rock and a
## sidestep both save them; it leaves the crash site alone.
## Sabotage: planting all three charges arms the site and blocks fast
## travel; walking off resets it; holding it 45 s through its waves blows
## it and weakens what it feeds (the Spire, the Dropship Hive).
## Lancer Spire: hidden until the Ruins log; walking in starts it; shielded
## while pylons stand; beams lock (visible warning) then hurt; past 80 m and
## on death it resets; with the pylons down the core opens in 10 s windows
## (only then does it take damage, and it's a bot target); phases at 60% and
## 30% (twin beams), only the first when weakened; the kill pays the key,
## hive_lance and the cores and saves.
## Prints PASS / FAIL per check, then "DESERTSYSTEMS DONE: N failure(s)".

const EnemyScript = preload("res://scripts/enemy.gd")
const ApexScript = preload("res://scripts/campaign/apex.gd")

var main: Node
var fails := 0
var player: Node3D
var arena: Node
var camp: Node
var apex: Node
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


func _teleport(p: Vector3) -> void:
	player.global_position = Vector3(p.x, arena.height_at(p.x, p.z), p.z) + Vector3.UP * 0.5
	player.velocity = Vector3.ZERO
	await _secs(0.3)


func _hold_interact(t: float) -> void:
	Input.action_press("interact")
	await _secs(t)
	Input.action_release("interact")


func _die_and_respawn() -> void:
	player.godmode = false
	player.take_damage(1e6, "ballistic", player.global_position + Vector3.FORWARD)
	await _secs(0.5)
	main.restart()
	await _secs(1.5)
	player.godmode = true


func _boss() -> Node:
	return apex.boss


func _run() -> void:
	arena = main.arena
	player = main.player
	camp = main.campaign
	_check("the desert zone is loaded", camp != null and main.Zones.current == "desert")
	if fails > 0:
		main.test_finished(fails)
		return
	camp.director.disable()
	main.start_game()
	player.godmode = true
	# The first iteration can be an empty map while the mesa is syncing.
	# Use the campaign's check for actual geometry on both maps.
	if await _until(func(): return camp.events._routes_ready(), 10.0) < 0.0:
		_check("both navigation maps have usable geometry", false)
		main.test_finished(fails)
		return
	await _secs(1.0)
	hz = camp.hazards
	apex = camp.by_id.get("desert.apex.spire")
	_check("the desert has the Lancer Spire, desert.apex.spire", apex != null and apex.kind == "apex" and _boss() != null)
	if apex == null:
		main.test_finished(fails)
		return
	_garrison()
	_pylon_routes()
	await _watch()
	await _sandstorm()
	await _reveal()
	await _sabotage_reset()
	await _spire_fight()
	await _sabotage_full()
	await _kill()
	_hatchery()
	_capstone()
	print("DESERTSYSTEMS DONE: %d failure(s)" % fails)
	main.test_finished(fails)


## A trooper knocked onto a pylon base must be able to leave it. Testing
## the approach alone misses the disconnected patch on top of the slab.
func _pylon_routes() -> void:
	var posts: Array = arena.pylons()
	var approach: Vector3 = arena.pois().apex
	for m in arena.nav_maps:
		var goal := NavigationServer3D.map_get_closest_point(m.map, approach)
		for i in posts.size():
			var top: Vector3 = posts[i] + Vector3.UP * (arena.MESA_H + 0.75)
			var path := NavigationServer3D.map_get_path(m.map, top, goal, true)
			_check("r %.2f can leave pylon %d for the mesa" % [m.mesh.agent_radius, i],
				not path.is_empty() and path[-1].distance_to(goal) < 0.5)


## Probe the actual guards without advancing a frame or touching a save.
func _garrison() -> void:
	var hive: Node = camp.by_id["desert.hive.ruins"]
	var original: String = camp.difficulty
	for mode in ["easy", "normal", "hard", "nightmare"]:
		camp.difficulty = mode
		for sq in hive.squads:
			sq.spawn(main, player, arena)
		var core: Node = hive.squads.back().members.front()
		var standard: bool = mode in ["easy", "normal"]
		core.hear(core.global_position + Vector3.RIGHT * 40.0, 60.0)
		_check(mode + " inner guards respect their watch radius", (core.awareness == "guard") == standard)
		hive.raise_alarm()
		_check(mode + " alarm dispatch", (not hive._reserves.is_empty()) == standard and
			(core.alert_in < 0.0) == standard)
		if standard:
			_check(mode + " pods wait for the reserves", not hive._can_reinforce())
			hive._dispatch(hive.center)
			var called := 0
			for sq in hive.squads:
				if sq.members.any(func(e): return e.alert_in >= 0.0):
					called += 1
			_check(mode + " sends one reserve squad at a time", called == 1)
		hive._reset()
	camp.difficulty = original


# ---------------------------------------------------------------- the canyon

func _watch() -> void:
	var w: Node = hz.spire
	_check("the Spire watches the canyon", w != null and w.awake())
	if w == null:
		return
	await _teleport(camp.outpost("landing").at)
	await _secs(1.0)
	_check("not at the crash site", w.state in ["sweep", "rest"] and w.shots == 0, w.state)
	# out on the cliff path, in full view of the mesa
	var open: Vector3 = arena.FLEET_VIEW
	player.godmode = false
	await _teleport(open)
	var t := await _until(func(): return w.state == "charge", 4.0)
	_check("in the open its light finds the player", t >= 0.0, w.state)
	_check("and lies at their feet", w._pool.light_energy > 1.0 and w._end.distance_to(player.global_position) < 9.0,
		"%.1f m off" % w._end.distance_to(player.global_position))
	t = await _until(func(): return w.shots == 1, w.CHARGE + w.LOCK + 1.0)
	_check("they get %.1f s of warning" % (w.CHARGE + w.LOCK), t > w.CHARGE + w.LOCK - 0.4, "%.1f s" % t)
	await _secs(0.05)
	var lost: float = player.max_health + 100.0 - player.health - player.shield
	_check("standing still hurts, and doesn't kill", w.hits == 1 and lost > 15.0 and lost < 100.0, "lost %.0f" % lost)
	# a sprint out of the light once it locks
	await _until(func(): return w.state == "lock", 20.0)
	var side: Vector3 = (w.eye() - player.global_position).cross(Vector3.UP).normalized() * 7.0
	var from := player.global_position
	player.global_position = Vector3(from.x + side.x, arena.floor_at(from + side) + 0.2, from.z + side.z)
	await _until(func(): return w.shots == 2, 2.0)
	await _secs(0.05)
	_check("out of the light it misses", w.shots == 2 and w.hits == 1, "%d shots, %d hits" % [w.shots, w.hits])
	# behind rock: down in the slot between the forks
	await _teleport(Vector3(-33, 0, 66))
	t = await _until(func(): return w.state == "found" or w.state == "charge", 12.0)
	_check("rock hides them", t < 0.0 and w.shots == 2, w.state)
	player.godmode = true
	player.health = player.max_health
	await _teleport(camp.outpost("landing").at)


# ---------------------------------------------------------------- sandstorm

func _sandstorm() -> void:
	var at: Node = main.atmosphere
	_check("the desert has sandstorms", not hz.storm_spec.is_empty())
	_check("no storm at the start", not hz.storm and hz.storm_k == 0.0)
	var base_fog: float = at.env.fog_density
	var sky := Vector2(at.env.fog_sky_affect, at.env.volumetric_fog_sky_affect)
	hz.start_storm()
	_check("a storm lasts 3-5 minutes", hz.storm_left >= 180.0 and hz.storm_left <= 300.0, "%.0f s" % hz.storm_left)
	_check("the radio calls it", camp.radio.any(func(r): return "Sandstorm" in str(r[1])))
	await _secs(hz.RAMP + 0.5)
	_check("it ramps in over 20 s", hz.storm_k >= 1.0)
	_check("the fog thickens", at.env.fog_density > base_fog * 3.0, "%.4f -> %.4f" % [base_fog, at.env.fog_density])
	_check("the sun dims", at.sun.light_energy < float(at._cur.sun_energy) * 0.7)
	_check("dust covers the sky", at.env.fog_sky_affect > sky.x and at.env.volumetric_fog_sky_affect > sky.y)
	# a lancer 40 m out, in the open by the landing pad
	var pp: Vector3 = player.global_position
	var e := _lancer(pp + Vector3(40.0, 0, 0))
	camp.director._world_effects()
	_check("sight halves for the enemy", absf(e.sight_mult - 0.5) < 0.001, str(e.sight_mult))
	_check("lancers can't lock past 25 m", absf(e.lock_range - 25.0) < 0.001, str(e.lock_range))
	_check("the Spire's beams reach half as far", absf(_boss().beam_reach() - _boss().BEAM_RANGE * 0.5) < 0.01, str(_boss().beam_reach()))
	var far_locks: Array = []
	var near_ok: Array = []
	for i in int(8.0 * Engine.physics_ticks_per_second):
		await get_tree().physics_frame
		if not is_instance_valid(e):
			break
		if e.charge_t > 0.0:
			var d: float = e.global_position.distance_to(player.global_position)
			if d > 26.0:
				far_locks.append(d)
	_check("no lock starts from 40 m", far_locks.is_empty(), str(far_locks.slice(0, 3)))
	if is_instance_valid(e):
		var near := player.global_position + Vector3(12.0, 0, 0)
		e.global_position = Vector3(near.x, arena.height_at(near.x, near.z) + 0.1, near.z)
		e.fire_cd = 0.0
		var t := await _until(func(): return not is_instance_valid(e) or e.charge_t > 0.0, 8.0)
		near_ok.append(t >= 0.0)
	_check("within 25 m it locks on", not near_ok.is_empty() and near_ok[0])
	hz.end_storm()
	await _secs(hz.RAMP + 0.5)
	camp.director._world_effects()
	_check("it ramps out", hz.storm_k == 0.0 and not hz._sand.visible)
	if is_instance_valid(e):
		_check("sight and locks are back to normal", e.sight_mult == 1.0 and e.lock_range == 0.0)
		e.queue_free()
	var want: float = float(at._cur.fog_density) * (0.45 if at.vol_fog_on else 1.0)
	_check("the fog is put back", absf(at.env.fog_density - want) < 1e-5, "%.5f vs %.5f" % [at.env.fog_density, want])
	_check("the dust clears from the sky", sky.is_equal_approx(Vector2(at.env.fog_sky_affect, at.env.volumetric_fog_sky_affect))
		and at.env.volumetric_fog_emission.is_equal_approx(at._cur.vfog_emission))
	# the timer: by day only, and only with time to finish before dusk
	var n0: int = hz.storms
	camp.clock.set_time(0.7)
	hz.storm_next = 0.0
	await _secs(1.0)
	_check("no storm starts at night", not hz.storm and hz.storms == n0)
	camp.clock.set_time(0.46)
	await _secs(1.0)
	_check("nor late in the day", not hz.storm and hz.storms == n0)
	camp.clock.set_time(0.2)
	await _secs(1.0)
	_check("by day the timer starts one", hz.storm and hz.storms == n0 + 1)
	hz.end_storm()
	hz.storm_k = 0.0
	camp.clock.set_time(0.15)
	await _secs(0.5)


func _lancer(at: Vector3) -> Node:
	var e := EnemyScript.new()
	e.setup("lancer", 3)
	e.player = player
	e.aware = true
	e.awareness = "combat"
	e.leash = 1000.0
	var p := Vector3(at.x, arena.height_at(at.x, at.z), at.z)
	e.post = p
	main.world.add_child(e)
	e.global_position = p + Vector3.UP * 0.1
	e.known_pos = player.global_position
	camp.enemy_spawned(e)
	return e


# ---------------------------------------------------------------- reveal

func _reveal() -> void:
	_check("the Spire starts hidden", not apex.revealed and apex.state == "dormant")
	var sab: Node = camp.by_id.get("desert.sabotage.roots")
	_check("the root-conduit sabotage starts hidden", sab != null and not sab.revealed)
	var heron: Node = camp.by_id["desert.intel.wreck"]
	await _teleport(heron.center + Vector3(0, 0, 1.5))
	await _hold_interact(1.3)
	_check("the Heron's recorder reveals the Spire, not its roots", heron.is_complete() and apex.revealed and not sab.revealed)
	var rec: Node = camp.by_id["desert.intel.ruins"]
	await _teleport(rec.center + Vector3(0, 0, 1.5))
	await _hold_interact(1.3)
	_check("the Ruins log reveals the roots", rec.is_complete() and sab.revealed)
	var b := _boss()
	_check("three pylons, full health, shielded", b.pylons_left() == 3 and b.health == b.max_health and b.armoured())
	_check("each pylon has a guard squad", apex.squads.size() == 3)
	var post: RefCounted = apex.squads.front()
	post.spawn(main, player, arena)
	_check("pylon guards cover their own approach", post.members.front().watch_radius == 24.0)
	post.despawn()


# ---------------------------------------------------------------- sabotage

func _sab() -> Node:
	return camp.by_id["desert.sabotage.roots"]


func _plant_all(s: Node) -> void:
	for i in s.targets.size():
		var t = s._next_target(player.global_position)
		if t == null:
			break
		var tat: Vector3 = t.at
		var out := Vector3(s.center.x - tat.x, 0, s.center.z - tat.z).normalized() * 1.7
		await _teleport(tat + out)
		await _hold_interact(s.PLANT_TIME + 0.3)


func _sabotage_reset() -> void:
	var s := _sab()
	_check("it's linked to the Spire", s.linked() == apex)
	_check("three structures to charge", s.targets.size() == 3 and s.markers().size() == 3)
	await _plant_all(s)
	_check("three charges planted arm it", s.planted() == 3 and s.defending and s.state == "active", "%d planted" % s.planted())
	_check("fast travel is blocked while armed", camp.travel_blocked() != "", camp.travel_blocked())
	await _teleport(s.center + Vector3(0, 0, 4))
	await _secs(2.0)
	_check("the countdown runs on site", s.countdown < s.DEFEND_TIME - 1.0)
	_check("the first wave comes", not s.enemies.is_empty())
	var c0: float = s.countdown
	var away: Vector3 = s.center + (Vector3(-60, 0, 0) if s.center.x > 0.0 else Vector3(60, 0, 0))
	await _teleport(away)
	await _secs(1.5)
	_check("it pauses off site", absf(s.countdown - c0) < 2.0 and s.defending)
	var far: Vector3 = s.center + (Vector3(-90, 0, 30) if s.center.x > 0.0 else Vector3(90, 0, 30))
	await _teleport(far)
	var t := await _until(func(): return s.state == "dormant", 2.0)
	_check("past 75 m it resets: charges off", t >= 0.0 and s.planted() == 0 and not s.defending and s.enemies.is_empty())
	_check("fast travel works again", camp.travel_blocked() == "" or camp.travel_blocked().begins_with("Enemies"), camp.travel_blocked())


func _sabotage_full() -> void:
	var s := _sab()
	await _plant_all(s)
	await _teleport(s.center + Vector3(0, 0, 4))
	var t := await _until(func(): return s.is_complete(), s.DEFEND_TIME + 5.0)
	_check("held for 45 s, it blows", t >= 0.0 and s.is_complete(), "after %.1f s" % t)
	_check("its waves came", s._wave_i == s.WAVE_AT.size())
	_check("the Spire is weakened", apex.weakened and _boss().weakened and _boss().phase_marks().size() == 1)
	_check("the structures are gone", s.targets.all(func(x): return x.node == null))
	var d: Dictionary = camp.state_dict()
	_check("the save has it done", d["zone.desert"].objectives.get(s.id, {}).get("state", "") == "complete")
	for e in get_tree().get_nodes_in_group("enemy"):
		if e.alive:
			e.take_damage(1e6, "ballistic", player.global_position, null)


# ---------------------------------------------------------------- spire

func _spire_fight() -> void:
	var b := _boss()
	var spot: Vector3 = b.front_spot()
	await _teleport(spot + (spot - apex.center).normalized() * 20.0)
	await _secs(0.5)
	_check("outside the arena the fight hasn't started", apex.state == "dormant" and not b.fighting)
	await _teleport(spot)
	var t := await _until(func(): return apex.state == "active", 2.0)
	_check("walking in starts the fight", t >= 0.0 and b.fighting and apex.fighting())
	_check("fast travel is blocked during it", camp.travel_blocked() != "", camp.travel_blocked())
	var hud: Node = main.get_tree().root.find_children("*", "Control", true, false).filter(
		func(c): return c.has_method("boss_fight")).front()
	_check("the HUD's boss bar shows it", hud != null and hud.boss_fight() == apex)
	var res: String = b.take_damage(100.0, "ballistic", player.global_position, null)
	var res2: String = b.core.take_damage(100.0, "ballistic", player.global_position, null)
	_check("sealed hits show blocked", b.feedback.label() == "BLOCKED")
	_check("shielded: neither tower nor core takes damage", b.health == b.max_health and res == "armour" and res2 == "armour")
	_check("pylons are bot targets", b.pylons.all(func(p): return p.is_in_group("hive_part")))
	# a beam: the lock warning shows, then it hits
	var warned: Array = []
	t = await _until(func():
		if b._emitters[0].t > 0.0 and b._emitters[0].root.visible:
			warned.append(true)
		return b.beams > 0, 8.0)
	_check("it charges a beam with a visible lock", not warned.is_empty())
	_check("and fires", t >= 0.0, "%d beams" % b.beams)
	player.godmode = false
	player.health = player.max_health
	var n0: int = b.beams
	# health + shield just before it lands (the shield recharges meanwhile)
	await _until(func(): return b._emitters[0].t > 0.0 and b._emitters[0].t < 0.2, 8.0)
	var h0: float = player.health + player.shield
	await _until(func(): return b.beams > n0, 2.0)
	await _secs(0.05)
	var h1: float = player.health + player.shield
	_check("a beam hurts", h1 < h0 - 10.0, "%.0f -> %.0f" % [h0, h1])
	player.health = player.max_health
	player.godmode = true
	# leash
	b.pylons[0].take_damage(1e6, "ballistic", player.global_position, null)
	_check("pylon readout", b.feedback.kind == "pylon" and b.feedback.broken)
	await _secs(0.2)
	_check("a pylon breaks", b.pylons_left() == 2)
	var out: Vector3 = (spot - apex.center).normalized()
	await _teleport(apex.center + out * 60.0)
	await _secs(1.0)
	_check("60 m out the fight still runs", apex.state == "active")
	await _teleport(apex.center + out * 85.0)
	t = await _until(func(): return apex.state == "dormant", 2.0)
	await _secs(0.3)
	_check("past 80 m it resets: three pylons, full health", t >= 0.0 and b.pylons_left() == 3 and b.health == b.max_health
		and not b.fighting, "%d pylons" % b.pylons_left())
	# pylons down, the core cycles
	await _teleport(spot)
	await _until(func(): return apex.state == "active", 2.0)
	for p in b.pylons.duplicate():
		p.take_damage(1e6, "ballistic", player.global_position, null)
	await _secs(0.2)
	_check("with the pylons down the shield falls", b.pylons_left() == 0 and not b._shield.visible)
	t = await _until(func(): return b.core_open, 4.0)
	_check("the core opens", t >= 0.0 and b.core.is_in_group("hive_part") and not b.armoured())
	var hp: float = b.health
	res = b.core.take_damage(100.0, "ballistic", player.global_position, null)
	_check("the open core takes damage", res == "hit" and absf(hp - b.health - 100.0) < 0.01)
	hp = b.health
	b.take_damage(100.0, "ballistic", player.global_position, null)
	_check("the tower itself still doesn't", b.health == hp)
	t = await _until(func(): return not b.core_open, b.OPEN_TIME + 1.0)
	_check("it closes after ~10 s", t >= b.OPEN_TIME - 1.5, "%.1f s" % t)
	res = b.core.take_damage(100.0, "ballistic", player.global_position, null)
	_check("closed, it takes nothing", res == "armour" and b.health == hp and not b.core.is_in_group("hive_part"))
	t = await _until(func(): return b.core_open, b.CLOSED_TIME + 1.0)
	_check("and opens again", t >= 0.0 and b.windows >= 2)
	# phases
	b.core.take_damage(b.health - b.max_health * 0.62, "ballistic", player.global_position, null)
	_check("above 60% no phase yet", b.phase == 0)
	b.core.take_damage(b.max_health * 0.03, "ballistic", player.global_position, null)
	_check("at 60% it fires faster", b.phase == 1)
	b.core.take_damage(b.max_health * 0.3, "ballistic", player.global_position, null)
	_check("at 30% twin beams", b.phase == 2, "%.0f%%" % (b.health_frac() * 100.0))
	t = await _until(func(): return b._emitters[1].t > 0.0, 10.0)
	_check("two beams charge", t >= 0.0)
	# death resets it
	await _die_and_respawn()
	await _secs(0.6)
	_check("death resets it: full health, pylons up, core shut", apex.state == "dormant" and b.health == b.max_health
		and b.pylons_left() == 3 and not b.core_open and b.phase == 0 and not b.fighting)


func _kill() -> void:
	var b := _boss()
	var spot: Vector3 = b.bot_spot()
	await _teleport(spot)
	await _until(func(): return apex.state == "active", 2.0)
	for p in b.pylons.duplicate():
		p.take_damage(1e6, "ballistic", player.global_position, null)
	await _until(func(): return b.core_open, 4.0)
	b.core.take_damage(b.max_health * 0.8, "ballistic", player.global_position, null)
	_check("weakened, the 30% phase never comes", b.phase == 1, "phase %d at %.0f%%" % [b.phase, b.health_frac() * 100.0])
	var cores0: int = camp.cores
	b.core.take_damage(1e6, "ballistic", player.global_position, null)
	await _secs(0.6)
	_check("killing it completes the apex", apex.is_complete() and not b.alive)
	_check("the desert key is granted", camp.keys.has("desert"), str(camp.keys))
	_check("hive_lance is unlocked", int(camp.unlocks.get("hive_lance", 0)) >= 1, str(camp.unlocks))
	_check("it pays its cores", camp.cores > cores0, "%d -> %d" % [cores0, camp.cores])
	_check("fast travel works after the kill", camp.travel_blocked() == "" or camp.travel_blocked().begins_with("Enemies"), camp.travel_blocked())
	var d: Dictionary = camp.state_dict()
	var saved: Dictionary = d["zone.desert"].objectives.get(apex.id, {})
	_check("the save has it dead", saved.get("state", "") == "complete" and d.unlocks.has("hive_lance"))
	var spec: Dictionary = arena.apex().duplicate()
	spec["id"] = apex.id
	var a2: Node = ApexScript.new()
	a2.player = player
	add_child(a2)
	a2.setup(spec, arena)
	await _secs(0.2)
	_check("a fresh apex grows its pylons", a2.boss != null and a2.boss.pylons_left() == 3)
	var pyl: Array = a2.boss.pylons.duplicate()
	a2.load_state(saved)
	await _secs(0.2)
	_check("loaded from the save it stays dead, pylons too", a2.is_complete() and (a2.boss == null or not is_instance_valid(a2.boss))
		and pyl.all(func(p): return not is_instance_valid(p)))
	a2.queue_free()
	await _secs(0.2)


func _hatchery() -> void:
	var s: Node = camp.by_id.get("desert.sabotage.hatchery")
	var hive: Node = camp.by_id.get("desert.hive.wreck")
	_check("the hatchery sabotage feeds the Dropship Hive", s != null and hive != null and s.linked() == hive)
	if s == null or hive == null:
		return
	s.complete()
	_check("blowing it weakens the hive", hive.weakened and "cut off" in hive.step_text(), hive.step_text())


## The relay holdout is the desert's capstone: capturing it pays the capstone
## reward and opens the routes that need it.
func _capstone() -> void:
	var h: Node = camp.by_id.get("desert.holdout.relay")
	_check("the relay holdout is the desert's capstone", h != null and h.capstone)
	if h == null:
		return
	var cores_before: int = camp.cores
	h.complete()
	_check("capturing it records the desert capstone", camp.capstones.has("desert")
		and camp.flags.get("capstones", {}).has("desert"), str(camp.capstones))
	_check("and pays the capstone reward", camp.cores - cores_before == int(camp.CAPSTONE_REWARD[1]) * maxi(h.tier, 1),
		"%d cores" % (camp.cores - cores_before))
	_check("Meridian now needs only the Frost capstone",
		main.Zones.route_block("meridian", ["jungle", "desert"], camp.capstones).contains("Frost"))
