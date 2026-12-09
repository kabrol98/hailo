extends Node
## Campaign objective test (design doc "New test jobs"): every objective type
## goes dormant -> active -> complete and resets when the player dies, and
## outposts, fast travel, tracking and the clock do what campaign.gd says.
## Runs in the jungle zone with the game's own code, headless at a fixed
## frame rate:
##   godot --headless --fixed-fps 60 -- --test=objtest --zone=jungle --at=landing
## Prints PASS / FAIL per check, then "OBJTEST DONE: N failure(s)".
##
## The director's squads are off; the test spawns the squads it needs. Kills
## and interactions are scripted (take_damage, a held interact action).

const EnemyScript = preload("res://scripts/enemy.gd")
const Clock = preload("res://scripts/campaign/clock.gd")

var main: Node
var fails := 0
var player: Node3D
var arena: Node
var camp: Node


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


func _obj(id: String) -> Node:
	return camp.by_id["jungle." + id]


func _kill_all(list: Array) -> void:
	for e in list.duplicate():
		if is_instance_valid(e) and e.alive:
			e.take_damage(1e6, "ballistic", player.global_position, null)


## Every live campaign enemy (squads, pods, uplink waves).
func _campaign_enemies() -> Array:
	return get_tree().get_nodes_in_group("enemy").filter(func(e): return e.aware and e.alive)


func _hold_interact(t: float) -> void:
	Input.action_press("interact")
	await _secs(t)
	Input.action_release("interact")


## Die and respawn the way the death screen's button does.
func _die_and_respawn() -> void:
	player.godmode = false
	player.take_damage(1e6, "ballistic", player.global_position + Vector3.FORWARD)
	await _secs(0.5)
	_check("the player is down", not player.is_alive() and main.state == "dead")
	main.restart()
	await _secs(1.5)
	player.godmode = true


func _run() -> void:
	arena = main.arena
	player = main.player
	camp = main.campaign
	_check("a campaign zone is loaded", camp != null and main.Zones.current == "jungle")
	if fails > 0:
		main.test_finished(fails)
		return
	camp.director.disable()
	main.start_game()
	player.godmode = true
	for m in arena.nav_maps:
		while NavigationServer3D.map_get_iteration_id(m.map) == 0:
			await get_tree().physics_frame
	await _secs(1.0)
	_check("ids are stable zone.kind.name strings", camp.by_id.has("jungle.hive.ruins") and camp.by_id.has("jungle.uplink.west")
		and camp.by_id.has("jungle.cache.west"), str(camp.by_id.keys()))
	_check("only the uplinks and the landing recorder start revealed",
		camp.objectives.filter(func(o): return o.revealed).map(func(o): return o.id) == ["jungle.uplink.west", "jungle.uplink.east", "jungle.intel.landing"],
		str(camp.objectives.filter(func(o): return o.revealed).map(func(o): return o.id)))
	_check("home and the landing zone are held from the start", camp.travel_points().size() == 2)
	await _clock()
	await _intel()
	await _cache()
	await _uplink()
	await _uplink_reset()
	await _nest()
	await _pod()
	await _hive()
	await _holdout_reset()
	await _travel()
	_tracking()
	print("OBJTEST DONE: %d failure(s)" % fails)
	main.test_finished(fails)


func _clock() -> void:
	var c: Node = camp.clock
	_check("phases: day / dusk / night / dawn", Clock.phase_at(0.1) == "day" and Clock.phase_at(0.55) == "dusk"
		and Clock.phase_at(0.75) == "night" and Clock.phase_at(0.95) == "dawn")
	c.set_time(0.75)
	_check("night lowers enemy sight", EnemyScript.night and c.phase == "night")
	_check("the atmosphere follows the clock", main.atmosphere.tod == "night", main.atmosphere.tod)
	c.set_time(0.52)
	_check("dusk blends toward the dusk preset", main.atmosphere.tod == "dusk" or main.atmosphere.tod == "day", main.atmosphere.tod)
	c.set_time(0.2)
	_check("by day enemies see normally", not EnemyScript.night and main.atmosphere.tod == "day")
	var t0: float = c.t
	await _secs(2.0)
	_check("the clock runs (40-minute day)", absf((c.t - t0) * Clock.DAY_LENGTH - 2.0) < 0.2, "%.3f s" % ((c.t - t0) * Clock.DAY_LENGTH))


func _intel() -> void:
	var o := _obj("intel.landing")
	await _teleport(o.center + Vector3(0, 0, 1.5))
	await _hold_interact(1.3)
	_check("the landing recorder plays when held", o.is_complete() and not camp.radio.is_empty())
	_check("it reveals what it names", _obj("pod.creek").revealed)


func _cache() -> void:
	var o := _obj("cache.west")
	for st in player.weapons:
		if st.has("mag"):
			st.reserve = 0
	player.grenades = 0
	await _teleport(o.center + Vector3(0, 0, 1.5))
	await _secs(0.5)
	_check("a cache stays shut until held", o.state == "dormant")
	await _hold_interact(1.3)
	var full := true
	for st in player.weapons:
		if st.has("mag"):
			full = full and st.reserve == st.max_reserve
	_check("opening a cache refills ammo and grenades", o.is_complete() and full and player.grenades >= 2)


func _uplink() -> void:
	var u := _obj("uplink.west")
	await _teleport(u.center + Vector3(2, 0, 2))
	await _secs(1.0)
	_check("standing in the ring starts the uplink", u.state == "active" and u.progress > 0.0)
	var t := await _until(func(): return not u.enemies.is_empty(), 10.0)
	_check("a light wave attacks while it charges", t >= 0.0)
	await _teleport(u.center + Vector3(30, 0, 0))
	var p0: float = u.progress
	await _secs(5.0)
	_check("progress decays outside the ring (2%/s)", absf((p0 - u.progress) - 0.1) < 0.02, "%.3f -> %.3f" % [p0, u.progress])
	await _teleport(u.center)
	t = await _until(func():
		_kill_all(u.enemies)
		return u.is_complete(), 75.0)
	_check("60 s in the ring completes it", t > 50.0 and t < 70.0, "%.1f s" % t)
	_check("it reveals its part of the zone", _obj("hive.ruins").revealed and _obj("nest.north").revealed)
	_check("a completed uplink is a fast-travel point", camp.travel_points().any(func(p): return p.id == u.id))
	_kill_all(_campaign_enemies())
	await _secs(0.5)


func _uplink_reset() -> void:
	var u := _obj("uplink.east")
	await _teleport(u.center)
	await _until(func(): return not u.enemies.is_empty(), 15.0)
	var t_before: float = camp.clock.t
	await _die_and_respawn()
	_check("death resets an uplink in progress", u.state == "dormant" and u.progress == 0.0 and u.enemies.is_empty())
	_check("respawned at the nearest outpost, on its feet", player.is_alive() and player.health == player.max_health
		and main.state == "playing")
	_check("the clock kept running", camp.clock.t > t_before)


func _nest() -> void:
	var o := _obj("nest.north")
	await _teleport(o.center + Vector3(0, 0, 20))
	for sq in o.squads:
		sq.spawn(main.world, player, arena)
	await _secs(0.5)
	o.squads[0].members[0].alert(player.global_position)
	await _until(func(): return o.state == "active", 5.0)
	_check("a nest goes active when its lancers fight", o.state == "active")
	for sq in o.squads:
		_kill_all(sq.members)
	await _secs(1.0)
	_check("killing the nest completes it", o.is_complete())


func _pod() -> void:
	var o := _obj("pod.creek")
	await _teleport(o.center + Vector3(0, 0, 15))
	for sq in o.squads:
		sq.spawn(main.world, player, arena)
	await _secs(0.5)
	o.squads[0].members[0].alert(player.global_position)
	await _until(func(): return o.state == "active", 5.0)
	_kill_all([o.squads[0].members[0]])
	await _secs(0.3)
	var n0: int = o.squads[0].size()
	await _die_and_respawn()
	_check("death resets the pod site: its guard is back", o.state == "dormant" and o.squads[0].size() == n0 + 1,
		"%d -> %d" % [n0, o.squads[0].size()])
	await _teleport(o.center + Vector3(0, 0, 6))
	o.pod.take_damage(1e6, "explosive", player.global_position, null)
	await _secs(0.5)
	_check("destroying the seed pod completes it", o.is_complete())
	for sq in o.squads:
		sq.despawn()


func _hive() -> void:
	var h := _obj("hive.crash")
	await _teleport(h.center + Vector3(0, 0, 45))
	for sq in h.squads:
		sq.spawn(main.world, player, arena)
	await _secs(0.5)
	var full: int = h.garrison_left()
	h.squads[0].members[0].alert(player.global_position)
	await _until(func(): return h.state == "active", 5.0)
	_check("a hive goes active when its garrison fights", h.state == "active")
	_kill_all([h.squads[0].members[0], h.squads[0].members[1]])
	h.heart.take_damage(1e6, "explosive", player.global_position, null)
	await _secs(0.6)
	_check("heart down, garrison left", h.heart_down and not h.is_complete())
	await _die_and_respawn()
	await _secs(0.6)
	_check("death resets the hive: heart, pods and garrison back", h.state == "dormant" and not h.heart_down
		and is_instance_valid(h.heart) and h.pods.size() == 3 and h.garrison_left() == full, "garrison %d/%d" % [h.garrison_left(), full])
	await _teleport(h.center + Vector3(0, 0, 45))
	for sq in h.squads:
		sq.spawn(main.world, player, arena)
	await _secs(0.5)
	h.heart.take_damage(1e6, "explosive", player.global_position, null)
	var t := await _until(func():
		for sq in h.squads:
			_kill_all(sq.members)
		_kill_all(h.pod_enemies)
		return h.is_complete(), 20.0)
	_check("clearing the hive completes it", t >= 0.0)
	var op: Dictionary = camp.outpost(h.id)
	_check("a cleared hive becomes an outpost", op.get("captured", false) and camp.travel_points().any(func(p): return p.id == h.id))
	_check("the outpost gets an ammo cache", get_tree().get_nodes_in_group("ammo_cache").any(
		func(c): return Vector2(c.global_position.x - op.at.x, c.global_position.z - op.at.z).length() < 6.0))


func _holdout_reset() -> void:
	var h := _obj("holdout.relay")
	await _teleport(h.center + Vector3(0, 0, 4))
	h.activate()
	await _until(func(): return main.waves.in_wave and main.waves.remaining() > 0, 10.0)
	await _secs(2.0)
	_check("fast travel is blocked during a holdout", camp.travel_blocked() != "")
	# a wave enemy knocked out past the walls can't get back in: it comes back
	# through a breach (it used to wait at the barrier and stall the wave)
	var we: Array = get_tree().get_nodes_in_group("enemy").filter(func(e): return not e.aware and e.alive)
	if not we.is_empty():
		var e: Node3D = we[0]
		var out: Vector3 = h.center + Vector3(h.radius + 5.0, 0, 0)
		e.global_position = Vector3(out.x, arena.height_at(out.x, out.z) + 0.5, out.z)
		await _secs(2.5)
		_check("a wave enemy outside the walls comes back through a breach", h.inside(e.global_position, -2.0),
			"%.1f m from the centre" % Vector2(e.global_position.x - h.center.x, e.global_position.z - h.center.z).length())
	# the player, off a roof past the walls, is put back inside (the ring has
	# no gaps: they'd be locked out of their own holdout)
	await _teleport(h.center + Vector3(0, 0, h.radius + 8.0))
	await _secs(2.5)
	_check("a player outside the walls is put back inside", h.inside(player.global_position, -1.0),
		"%.1f m from the centre" % Vector2(player.global_position.x - h.center.x, player.global_position.z - h.center.z).length())
	# the wave's last enemy, lost where it can't come back from: after a
	# minute with no kill it's brought to a breach
	main.waves.to_spawn.clear()
	var left: Array = get_tree().get_nodes_in_group("enemy").filter(func(e): return not e.aware and e.alive)
	for i in range(1, left.size()):
		left[i].take_damage(1e6, "ballistic", left[i].global_position)
	await _secs(0.5)
	if not left.is_empty() and is_instance_valid(left[0]) and left[0].alive:
		var lost: Node3D = left[0]
		lost.process_mode = Node.PROCESS_MODE_DISABLED   # it can't move: lost
		var far: Vector3 = h.center + Vector3(-h.radius + 3.0, 0, 0)
		lost.global_position = Vector3(far.x, arena.height_at(far.x, far.z) + 0.5, far.z)
		await _secs(h.STRAGGLE_RESCUE + 3.0)
		var near_breach: bool = h.breaches.any(func(b): return Vector2(b.x - lost.global_position.x, b.z - lost.global_position.z).length() < 1.5)
		_check("a wave's lost last enemy is brought to a breach after a minute", near_breach,
			"at %s" % lost.global_position.snapped(Vector3.ONE * 0.1))
		lost.process_mode = Node.PROCESS_MODE_INHERIT
	await _die_and_respawn()
	await _secs(2.5)
	var wave_enemies := get_tree().get_nodes_in_group("enemy").filter(func(e): return not e.aware)
	_check("death resets the holdout: barriers down, waves stopped", h.state == "dormant" and h.walls.is_empty()
		and not main.waves.in_wave and not main.waves.auto_start and wave_enemies.is_empty() and EnemyScript.exclusions.is_empty())


func _travel() -> void:
	await _teleport(Vector3(-20, 0, 40))
	var e := EnemyScript.new()
	e.setup("trooper", 1)
	e.player = player
	e.aware = true
	e.awareness = "combat"
	e.post = player.global_position + Vector3(15, 0, 0)
	main.world.add_child(e)
	e.global_position = e.post + Vector3.UP * 0.3
	await _secs(0.3)
	_check("fast travel is blocked with an enemy fighting nearby", camp.travel_blocked() != "", camp.travel_blocked())
	e.queue_free()
	await _secs(0.3)
	player.health = 40.0
	_check("out of combat, fast travel is allowed", camp.travel_blocked() == "", camp.travel_blocked())
	camp.travel("jungle.hive.crash")
	await _secs(2.5)
	var op: Dictionary = camp.outpost("jungle.hive.crash")
	_check("fast travel moves and heals the player", Vector2(player.global_position.x - op.at.x, player.global_position.z - op.at.z).length() < 3.0
		and player.health == player.max_health and camp.fade < 0.01)


func _tracking() -> void:
	var open: Array = camp.open_objectives()
	_check("open objectives are the revealed, unfinished ones", not open.is_empty()
		and open.all(func(o): return o.revealed and not o.is_complete()))
	# the zone's big fights (capstone holdout, apex) come after the rest
	var big := func(o): return o.kind == "apex" or (o.kind == "holdout" and o.get("capstone") == true)
	var first_big := open.size()
	var last_small := -1
	for i in open.size():
		if big.call(open[i]):
			first_big = mini(first_big, i)
		elif not open[i].has_method("locked"):
			last_small = i
	_check("the tracker puts the capstone and the apex after the rest", last_small < first_big,
		", ".join(open.map(func(o): return o.id)))
	camp.track(open[0])
	camp.track_next()
	_check("track_next cycles", open.size() < 2 or camp.tracked == open[1])
	_check("completion counts finished objectives", camp.completion() > 0 and camp.completion() < 100, "%d%%" % camp.completion())
