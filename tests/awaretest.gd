extends Node
## Campaign awareness test: enemy awareness states, perception, noise, squad
## alerts, leash / search / return, a holdout and a hive, run in a zone with
## the game's own code. Run headless at a fixed frame rate (game time then
## runs much faster than real time):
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
