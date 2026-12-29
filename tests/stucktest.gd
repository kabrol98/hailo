extends Node
## Stuck-detector test: checks scripts/stuck_watch.gd (the STUCK / STALL lines
## of bot runs) against scripted enemies, so a change to the detector can't
## quietly stop catching stuck enemies or start flagging healthy ones. Run
## headless:
##   godot --headless -- --test=stucktest
## Prints PASS / FAIL per check, then "STUCKTEST DONE: N failure(s)", and
## exits with the number of failures.
##
## The game sits paused on the home screen, so real enemies are placed and
## moved by hand here and the watcher is stepped one sample at a time:
## 100 game-seconds take a few milliseconds.
##
## City, ship and desert also run the AI for real at spots
## where enemies used to turn back and forth (use --fixed-fps 60).

const EnemyScript = preload("res://scripts/enemy.gd")
const EnemyFactory = preload("res://scripts/enemy_factory.gd")
const StuckWatch = preload("res://scripts/stuck_watch.gd")
const Weapons = preload("res://scripts/weapons.gd")

var main: Node
var fails := 0
var watch: Node
var player: Node3D
var _base: Vector3


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


func _check(name: String, ok: bool, detail := "") -> void:
	print("%s  %s%s" % ["PASS" if ok else "FAIL", name, ("  (" + detail + ")") if detail != "" else ""])
	if not ok:
		fails += 1


func _run() -> void:
	var arena: Node3D = main.arena
	player = main.player
	# navigation maps take their navmesh in on a background iteration; the
	# watcher's notes (offnav, path to player) query them. Wait for the mesh
	# round the spawn, not just any closest point: on a loaded CI runner a
	# map that wasn't fully in yet gave offnav=31 m beside the player.
	var spawn: Vector3 = arena.player_spawn
	for m in arena.nav_maps:
		var waited := 0
		while waited < 1200:
			if NavigationServer3D.map_get_iteration_id(m.map) > 0:
				var cp := NavigationServer3D.map_get_closest_point(m.map, spawn)
				if cp != Vector3.ZERO and Vector2(cp.x - spawn.x, cp.z - spawn.z).length() < 4.0:
					break
			OS.delay_msec(5)   # at a fixed frame rate the frames outrun the thread that syncs the map
			await get_tree().physics_frame
			waited += 1
	_base = player.global_position
	if main.campaign != null and main.Zones.current == "meridian":   # off its roof, to open ground
		_base = Vector3(62, arena.height_at(62, 8), 8)
		player.global_position = _base
	_new_watch()
	_enemies()
	_new_watch()
	_stall()
	if main.campaign != null and main.Zones.current == "meridian":
		await _meridian_pits()
	elif main.campaign != null and main.Zones.current == "desert":
		await _desert_ledge()
	elif main.Levels.current == "city":
		await _city_corner()
		await _city_crates()
	elif main.Levels.current in ["ship", "desert"]:
		await _blind_turn(main.Levels.current)
	print("STUCKTEST DONE: %d failure(s)" % fails)
	main.test_finished(fails)


## Hold the street mesh in place as if a previous bake were still running.
## The nightly lancer had a valid path, but its first point was 3.5 m overhead.
func _meridian_pits() -> void:
	main.campaign.director.disable()
	main.start_game()
	player.godmode = true
	player.set_physics_process(false)
	var arena: Node = main.arena
	arena._baking = 1
	for w in arena.weak_floor_list():
		main.campaign.hazards.city.collapse(w.id)
		var r: Rect2 = w.rect
		var up: Vector2 = w.ramp
		var start := r.get_center() - up * 2.5
		var target := start + up * 28.0
		_base = Vector3(target.x, 0, target.y)
		player.global_position = _base
		await get_tree().physics_frame
		var e := _enemy("lancer", Vector3(start.x, 0, start.y) - _base)
		var on := NavigationServer3D.map_get_closest_point(e.agent.get_navigation_map(), e.global_position)
		_check("%s: the old road is still overhead" % w.id, on.y - e.global_position.y > 3.0)
		for f in 10 * Engine.physics_ticks_per_second:
			e.fire_cd = 99.0
			await get_tree().physics_frame
			if e.global_position.y >= -0.1:
				break
		_check("%s: lancer climbs out before the rebake" % w.id, e.global_position.y >= -0.1, str(e.global_position))
		e.queue_free()
		await get_tree().physics_frame


## A ledge in the rock face under the canyon's east rim. A trooper that slid
## onto it hopped at the rim, 4 m overhead, for the rest of the zone.
func _desert_ledge() -> void:
	main.campaign.director.disable()
	main.start_game()
	player.godmode = true
	player.set_physics_process(false)
	_base = Vector3(111.4, 5.9, -140.2)
	player.global_position = _base
	await get_tree().physics_frame
	var e := _enemy("trooper", Vector3.ZERO)
	e.global_position = Vector3(181.6, 17.8, -146.2)
	var on := NavigationServer3D.map_get_closest_point(e.agent.get_navigation_map(), e.global_position)
	_check("the walkable ground is over its head", on.y - e.global_position.y > 3.0, str(on))
	for f in 10 * Engine.physics_ticks_per_second:
		await get_tree().physics_frame
		if e.global_position.y < 8.0 and e.is_on_floor():
			break
	on = NavigationServer3D.map_get_closest_point(e.agent.get_navigation_map(), e.global_position)
	_check("a trooper on a ledge gets down", e.global_position.y < 8.0 and on.distance_to(e.global_position) < 1.5, str(e.global_position))
	e.queue_free()
	await get_tree().physics_frame


## A fresh watcher, stepped by hand (see _step).
func _new_watch() -> void:
	if watch:
		watch.free()
	watch = StuckWatch.new()
	watch.player = player
	watch.arena = main.arena
	watch.set_physics_process(false)
	add_child(watch)


## An enemy at `offset` from the player, standing on the terrain, frozen (the
## tree is paused) so only this test moves it.
func _enemy(type: String, offset: Vector3) -> Node3D:
	var e: Node3D = EnemyScript.new()
	e.setup(type, 6)
	e.player = player
	main.world.add_child(e)
	var p := _base + offset
	p.y = main.arena.height_at(p.x, p.z)
	e.global_position = p
	e.goal = _base
	return e


## Steps the watcher `secs` game-seconds, calling move(t) before each sample.
func _step(secs: float, move: Callable) -> void:
	var t := 0.0
	while t < secs:
		move.call(t)
		watch._physics_process(StuckWatch.SAMPLE)
		t += StuckWatch.SAMPLE


func _why(e: Node) -> String:
	var r: String = watch.reported.get(e.get_instance_id(), "")
	return r.get_slice("(", r.get_slice_count("(") - 1).trim_suffix(")") if r != "" else "not reported"


func _enemies() -> void:
	# should be caught
	var still := _enemy("trooper", Vector3(30, 0, 0))   # out of sight, going nowhere
	var jitter := _enemy("trooper", Vector3(-30, 0, 0))  # wobbling 1.6 m back and forth
	var wedged := _enemy("bulwark", Vector3(0, 0, 20))   # wedged, but sees the player and is in range
	wedged.los = true
	var fell := _enemy("stalker", Vector3(0, 0, -30))
	fell.global_position.y -= 10.0                       # under the terrain
	# should not be caught
	var sniper := _enemy("lancer", Vector3(25, 0, 25))  # holding a perch, in range, goal underfoot
	sniper.los = true
	sniper.goal = sniper.global_position
	var melee := _enemy("trooper", Vector3(2.5, 0, 0))  # up against the player
	# Meridian's garage roof rises through the usual flat test circle.
	var loop_x := 25 if main.campaign != null and main.Zones.current == "meridian" else -25
	var walker := _enemy("stalker", Vector3(loop_x, 0, -25))
	var walker0 := walker.global_position
	var jitter0 := jitter.global_position
	_step(35.0, func(t: float) -> void:
		jitter.global_position = jitter0 + Vector3(0.8 if int(t) % 2 == 0 else -0.8, 0, 0)
		walker.global_position = walker0 + Vector3(cos(t * 0.4), 0, sin(t * 0.4)) * 8.0
	)
	_check("enemy standing still out of sight is STUCK (still)", _why(still) == "still", _why(still))
	var note: String = watch._nav_note(still)
	_check("STUCK lines say whether the enemy can still path to the player", note.ends_with("path to player ok"), note)
	_check("enemy wobbling 1.6 m in place is STUCK (jitter)", _why(jitter) == "jitter", _why(jitter))
	_check("enemy wedged while it can see and shoot the player is STUCK (wedged)", _why(wedged) == "wedged", _why(wedged))
	_check("enemy under the terrain is STUCK (fell)", _why(fell) == "fell", _why(fell))
	_check("lancer holding a perch in range is not STUCK", _why(sniper) == "not reported", _why(sniper))
	_check("enemy in melee range is not STUCK", _why(melee) == "not reported", _why(melee))
	_check("enemy walking a long loop is not STUCK", _why(walker) == "not reported", _why(walker))
	for e in [still, jitter, wedged, fell, sniper, melee, walker]:
		main.world.remove_child(e)
		e.free()


## The east end of the city precinct yard's barrier row: Godot's navmesh A*
## sends a bulwark standing there with the player to the south-west round a
## 63 m detour, and one step west sends it the 57 m way, so it used to turn
## back and forth on the spot until it died (enemy._commit_ahead).
func _city_corner() -> void:
	main.start_game()
	main.waves.set_physics_process(false)   # no wave spawns
	player.godmode = true
	player.set_physics_process(false)       # stays where it's put
	var spot := Vector3(15.4, 0.0, 14.5)
	var target := Vector3(-15.8, 0.0, -3.5)
	target.y = main.arena.height_at(target.x, target.z) + 0.5
	player.global_position = target
	var e: Node3D = EnemyScript.new()
	e.setup("bulwark", 10)
	e.player = player
	main.world.add_child(e)
	e.global_position = spot + Vector3.UP * (main.arena.height_at(spot.x, spot.z) + 0.3)
	var d0 := _flat(e.global_position - target)
	for f in 20 * 60:
		e.fire_cd = 99.0   # no mortars: this is about walking
		await get_tree().physics_frame
	var gained := d0 - _flat(e.global_position - target)
	_check("bulwark at the city yard's barrier corner walks clear toward the player", gained > 15.0,
		"%.1f m closer in 20 s, at %s" % [gained, e.global_position.snapped(Vector3.ONE * 0.1)])
	e.queue_free()
	await get_tree().physics_frame


## A blast can put a fighter on the two crates west of the precinct.
## With the player behind the building it must leave the crates to engage.
func _city_crates() -> void:
	player.global_position = Vector3(0.0, 0.5, -11.0)
	var landing := Vector3(-14.2, 1.36, 6.5)
	for kind in ["trooper", "stalker"]:
		var e := EnemyFactory.create(kind, 2)
		e.player = player
		e.position = landing
		main.world.add_child(e)
		var clear := false
		for frame in 5 * 60:
			await get_tree().physics_frame
			if e.is_on_floor() and e.global_position.y < 0.5 and _flat(e.global_position - landing) > 1.0:
				clear = true
				break
		_check("%s finds a way down from the precinct yard crates" % kind, clear,
			"at %s" % e.global_position.snapped(Vector3.ONE * 0.1))
		e.free()


func _flat(v: Vector3) -> float:
	return Vector2(v.x, v.z).length()


## Real last-enemy stalls. On the ship the trooper cut back up the ramp.
## At the relay it stopped within a metre of the player, behind a post.
func _blind_turn(level: String) -> void:
	main.start_game()
	main.waves.set_physics_process(false)
	player.godmode = true
	player.set_physics_process(false)
	var ship := level == "ship"
	var obstacle := "tower ramp" if ship else "awning post"
	for kind in ["trooper", "stalker"]:
		for side in [-1.0, 1.0]:
			player.global_position = Vector3(5.3, 0, 8) if ship else Vector3(2.1 * side, 0, 5.3)
			var e := EnemyFactory.create(kind, 1)
			e.player = player
			main.world.add_child(e)
			e.global_position = Vector3(2.9, 1.19, 8.0 + side * 1.28) if ship else Vector3(2.8 * side, 0, 4.5)
			e.fire_cd = 99.0
			e.melee_cd = 99.0
			var hidden := not e._check_los()
			for tick in 6 * 60:
				await get_tree().physics_frame
				if e.los:
					break
			_check("%s rounds the %s and sees the player" % [kind, obstacle], hidden and e.los,
				"side %d, started hidden=%s, at %s" % [side, hidden, e.global_position.snappedf(0.1)])
			e.queue_free()
			await get_tree().physics_frame


func _stall() -> void:
	var e := _enemy("trooper", Vector3(30, 0, 0))
	var kills0: int = player.kills
	_step(60.0, func(_t: float) -> void: pass)
	_check("60 s without a kill is not a STALL", watch.stalls == 0, "stalls=%d" % watch.stalls)
	player.kills += 1
	_step(60.0, func(_t: float) -> void: pass)
	_check("a kill restarts the STALL clock", watch.stalls == 0, "stalls=%d" % watch.stalls)
	_step(40.0, func(_t: float) -> void: pass)
	_check("90 s without a kill or an enemy in range of the player is a STALL", watch.stalls == 1, "stalls=%d" % watch.stalls)
	_step(60.0, func(_t: float) -> void: pass)
	_check("one STALL is counted once", watch.stalls == 1, "stalls=%d" % watch.stalls)
	# losing the fight isn't a stall: an enemy in sight and in range engages
	_new_watch()
	e.los = true
	e.global_position = _base + Vector3(12, 0, 0)
	_step(150.0, func(_t: float) -> void: pass)
	_check("no kill for 150 s while an enemy fights the player is not a STALL", watch.stalls == 0, "stalls=%d" % watch.stalls)
	# ... unless it's the wave's last enemy and the player has ammo
	_new_watch()
	watch.waves = main.waves   # nothing left to spawn: the game hasn't started
	var more: Array = [_enemy("trooper", Vector3(-12, 0, 0)), _enemy("trooper", Vector3(0, 0, -12))]
	for o in more:
		o.los = true
	_step(150.0, func(_t: float) -> void: pass)
	_check("three enemies fighting the player for 150 s is not a STALL", watch.stalls == 0, "stalls=%d" % watch.stalls)
	for o in more:
		main.world.remove_child(o)
		o.free()
	_new_watch()
	watch.waves = main.waves
	_step(115.0, func(_t: float) -> void: pass)
	_check("the last enemy fighting an armed player for 115 s is not a STALL yet", watch.stalls == 0, "stalls=%d" % watch.stalls)
	_step(10.0, func(_t: float) -> void: pass)
	_check("the last enemy outliving 120 s against an armed player is a STALL", watch.stalls == 1, "stalls=%d" % watch.stalls)
	_new_watch()
	watch.waves = main.waves
	var guns: Array = player.weapons
	player.weapons = [Weapons.new_state(Weapons.START[0], 0.0)]
	player.weapons[0].ammo = 0
	_step(150.0, func(_t: float) -> void: pass)
	_check("the last enemy outliving a player with empty guns is not a STALL", watch.stalls == 0, "stalls=%d" % watch.stalls)
	player.weapons = guns
	player.kills = kills0
	main.world.remove_child(e)
	e.free()
