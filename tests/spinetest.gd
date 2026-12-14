extends Node
## The Spine test (design doc "Apex hunts"): Meridian's apex up the Halvorsen
## tower, with the game's own code, headless at a fixed frame rate:
##   godot --headless --fixed-fps 60 -- --test=spinetest --zone=meridian --at=landing
## Checks: the hunt starts hidden and the Crater Survey reveals it; every
## floor of the tower is on the navmesh and walkable from the street; walking
## in starts the fight and blocks fast travel; the roots gate the core's
## damage and the bot is sent up floor by floor; tendril lashes are
## telegraphed, hurt inside the band and miss outside it; lancers climb in
## above the player and go to the director; past 80 m and on death it resets;
## the phase markers; the kill pays the key, "grapple" and the cores and saves
## as dead. Prints PASS / FAIL per check, then "SPINETEST DONE: N failure(s)".

const ApexScript = preload("res://scripts/campaign/apex.gd")

var main: Node
var fails := 0
var player: Node3D
var arena: Node
var camp: Node
var apex: Node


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


## Onto the ground (y < 0) or onto a point as given (a tower floor).
func _teleport(p: Vector3) -> void:
	var y: float = arena.height_at(p.x, p.z) if p.y < 0.0 else p.y
	player.global_position = Vector3(p.x, y, p.z) + Vector3.UP * 0.5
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


## A shot spot on floor `f` (1..4), world space.
func _floor(f: int) -> Vector3:
	var b := _boss()
	return b.base() + b.SHOT_SPOTS[f - 1]


func _run() -> void:
	arena = main.arena
	player = main.player
	camp = main.campaign
	_check("Meridian is loaded", camp != null and main.Zones.current == "meridian")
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
	apex = camp.by_id.get("meridian.apex.spine")
	_check("Meridian has an apex hunt, meridian.apex.spine", apex != null and apex.kind == "apex" and _boss() != null
		and _boss().boss_name == "THE SPINE")
	if apex == null:
		main.test_finished(fails)
		return
	await _reveal()
	_tower()
	await _start_and_armour()
	await _lashes()
	await _lancers()
	await _leash()
	await _death_resets()
	await _phases()
	await _kill()
	print("SPINETEST DONE: %d failure(s)" % fails)
	main.test_finished(fails)


func _reveal() -> void:
	_check("the hunt starts hidden", not apex.revealed and apex.state == "dormant")
	var rec: Node = camp.by_id["meridian.intel.crater"]
	await _teleport(rec.center + Vector3(0, -1, 2.0))
	await _hold_interact(1.3)
	_check("the Crater Survey reveals it", rec.is_complete() and apex.revealed)
	var b := _boss()
	_check("three roots and a whole, armoured core", b.roots_left() == 3 and b.health == b.max_health and b.armoured())
	var placed: bool = b.core.global_position.distance_to(b.base() + b.CORE_SPOT) < 0.05
	for i in b.roots.size():
		placed = placed and (b.roots[i] as Node3D).global_position.distance_to(b.base() + b.ROOT_SPOTS[i]) < 0.05
	_check("the roots and the core are on their floors in the tower", placed, "core at %s" % b.core.global_position)
	_check("the roots are bot targets, the armoured core isn't", b.roots.all(func(r): return r.is_in_group("hive_part"))
		and not b.core.is_in_group("hive_part"))


## Every floor is on both navmeshes and reachable from the street.
func _tower() -> void:
	var b := _boss()
	var street: Vector3 = b.base() + Vector3(-14.0, 0.2, 0.0)
	for m in arena.nav_maps:
		var map: RID = m.map
		var tag := "nav r %.2f: " % (m.mesh as NavigationMesh).agent_radius
		for f in range(1, b.FLOORS + 1):
			var goal := _floor(f)
			var on := NavigationServer3D.map_get_closest_point(map, goal)
			_check(tag + "floor %d is on the navmesh" % f, on.distance_to(goal) < 1.0, "%.1f m off at %s" % [on.distance_to(goal), on])
			var q := NavigationPathQueryParameters3D.new()
			q.map = map
			q.start_position = NavigationServer3D.map_get_closest_point(map, street)
			q.target_position = on
			var res := NavigationPathQueryResult3D.new()
			NavigationServer3D.query_path(q, res)
			var path := res.path
			var end: Vector3 = path[path.size() - 1] if path.size() > 0 else street
			_check(tag + "floor %d is walkable from the street" % f, end.distance_to(on) < 1.0, "path ends %.1f m off" % end.distance_to(on))


func _start_and_armour() -> void:
	var b := _boss()
	await _teleport(apex.center + Vector3(apex.radius + 12.0, -1, 0))
	await _secs(1.0)
	_check("outside the radius the fight hasn't started", apex.state == "dormant" and not b.fighting)
	_check("the bot is sent to the tower itself before the fight", apex.bot_target().distance_to(apex.center) < 0.1)
	await _teleport(apex.center + Vector3(-apex.radius + 4.0, -1, 0))
	var t := await _until(func(): return apex.state == "active", 2.0)
	_check("walking in starts the fight", t >= 0.0 and b.fighting and apex.fighting())
	_check("fast travel is blocked during the fight", camp.travel_blocked() != "", camp.travel_blocked())
	var hud: Node = main.get_tree().root.find_children("*", "Control", true, false).filter(
		func(c): return c.has_method("boss_fight")).front()
	_check("the HUD's boss bar has the fight", hud != null and hud.boss_fight() == apex)
	_check("the bot is sent to the first root's floor", absf(apex.bot_target().y - _floor(1).y) < 0.1, str(apex.bot_target()))
	var rs = apex.bot_resupply()
	_check("out of ammo, the bot can resupply at the tower's cache", rs is Vector3 and Vector2(rs.x - b.home.x, rs.z - b.home.z).length() < 20.0, str(rs))
	var h0: float = b.health
	var res: String = b.core.take_damage(100.0, "ballistic", player.global_position, null)
	_check("armoured: the core takes a tenth while roots live", absf((h0 - b.health) - 100.0 * b.ARMOUR) < 0.01 and res == "armour",
		"%.1f damage, '%s'" % [h0 - b.health, res])
	b.roots[0].take_damage(1e6, "ballistic", player.global_position, null)
	_check("root readout", b.feedback.kind == "root" and b.feedback.broken)
	await _secs(0.2)
	_check("a root cut: the bot goes up to floor 2", b.roots_left() == 2 and absf(apex.bot_target().y - _floor(2).y) < 0.1)
	_check("the step text counts the roots", apex.step_text() == "Cut the roots: 2 left", apex.step_text())


func _lashes() -> void:
	var b := _boss()
	# floor 2's root lives: lashes there
	await _teleport(_floor(2))
	_check("the player is on floor 2", b.floor_of(player.global_position) == 2, "floor %d at %s" % [b.floor_of(player.global_position), player.global_position])
	var t := await _until(func(): return not b.sweep.is_empty(), 10.0)
	_check("a lash winds up on the player's floor", t >= 0.0 and b.sweep.get("floor", -1) == 2 and b._band.visible)
	if t < 0.0:
		return
	player.godmode = false
	player.health = player.max_health
	player.shield = 0.0
	player.shield_delay = 1e9
	var hits0: int = b.hits
	var h0: float = player.health
	t = await _until(func(): return b.sweep.is_empty(), b.SWEEP_WINDUP + 0.5)
	_check("the lash strikes after its wind-up", t >= 0.0 and t > b.SWEEP_WINDUP * 0.5 and b.sweeps >= 1, "after %.2f s" % t)
	_check("standing in the band hurts", b.hits == hits0 + 1 and player.health < h0, "hits %d -> %d, hp %.0f -> %.0f, sh %.0f, at %s" % [hits0, b.hits, h0, player.health, player.shield, player.global_position])
	player.health = player.max_health
	await _teleport(_floor(2))
	t = await _until(func(): return not b.sweep.is_empty(), 10.0)
	if t >= 0.0:
		# step out of the band, across it
		var axis: int = b.sweep.axis
		var off := Vector3(0, 0, b.SWEEP_WIDTH + 1.0) if axis == 0 else Vector3(b.SWEEP_WIDTH + 1.0, 0, 0)
		var p := player.global_position + off
		if b.floor_of(p) != 2 or absf(p.x - b.base().x) > b.HALF - 1.0 or absf(p.z - b.base().z) > b.HALF - 1.0:
			p = player.global_position - off
		player.global_position = p
		player.velocity = Vector3.ZERO
		hits0 = b.hits
		h0 = player.health
		await _until(func(): return b.sweep.is_empty(), b.SWEEP_WINDUP + 0.5)
		_check("stepping out of the band dodges it", b.hits == hits0 and player.health == h0)
	player.godmode = true
	player.health = player.max_health
	# floor 1's root is cut: no lashes there before phase 1
	await _teleport(_floor(1))
	var s0: int = b.sweeps
	await _secs(b.SWEEP_EVERY[0] * 2.0)
	_check("a floor whose root is cut stays quiet (phase 0)", b.sweeps == s0 and b.sweep.is_empty())


func _lancers() -> void:
	var b := _boss()
	await _teleport(_floor(1))
	var c0: int = b.calls
	var t := await _until(func(): return b.calls > c0, b.LANCER_EVERY[0] + 2.0)
	_check("a lancer climbs in", t >= 0.0 and not b.lancers.is_empty())
	if b.lancers.is_empty():
		return
	var e: Node3D = b.lancers[b.lancers.size() - 1]
	_check("at a window above the player's floor", b.floor_of(e.global_position) > 1, "floor %d" % b.floor_of(e.global_position))
	_check("lancers go to the director and are in combat", camp.director.extras.has(e) and e.type == "lancer" and e.aware)
	await _secs(b.LANCER_EVERY[0] * 3.0)
	_check("the lancers are capped", b.lancers.size() <= b.LANCERS_MAX, "%d alive" % b.lancers.size())


func _leash() -> void:
	var b := _boss()
	b.core.take_damage(300.0, "ballistic", player.global_position, null)
	await _teleport(apex.center + Vector3(-60.0, -1, 0))
	await _secs(1.0)
	_check("60 m out the fight still runs", apex.state == "active")
	await _teleport(apex.center + Vector3(-85.0, -1, 0))
	var t := await _until(func(): return apex.state == "dormant", 2.0)
	_check("past 80 m it resets: roots regrown, core whole, lancers gone", t >= 0.0 and b.roots_left() == 3
		and b.health == b.max_health and b.lancers.is_empty() and not b.fighting)
	_check("fast travel works again", camp.travel_blocked() == "", camp.travel_blocked())


func _death_resets() -> void:
	var b := _boss()
	await _teleport(apex.center + Vector3(-apex.radius + 4.0, -1, 0))
	await _until(func(): return apex.state == "active", 2.0)
	b.roots[1].take_damage(1e6, "ballistic", player.global_position, null)
	await _secs(0.2)
	await _die_and_respawn()
	await _secs(0.6)
	_check("death resets it", apex.state == "dormant" and b.roots_left() == 3 and b.health == b.max_health and b.phase == 0)


func _phases() -> void:
	var b := _boss()
	await _teleport(apex.center + Vector3(-apex.radius + 4.0, -1, 0))
	await _until(func(): return apex.state == "active", 2.0)
	for r in b.roots.duplicate():
		r.take_damage(1e6, "ballistic", player.global_position, null)
	await _secs(0.3)
	_check("with the roots cut the core is exposed (and a bot target)", not b.armoured() and b.core.is_in_group("hive_part"))
	_check("the bot is sent to the top floor", absf(apex.bot_target().y - _floor(b.FLOORS).y) < 0.1)
	var h0: float = b.health
	var res: String = b.core.take_damage(100.0, "ballistic", player.global_position, null)
	_check("exposed: the core takes full damage", absf((h0 - b.health) - 100.0) < 0.01 and res == "hit")
	b.core.take_damage(b.max_health * 0.25, "ballistic", player.global_position, null)
	_check("above 66% no phase yet", b.phase == 0)
	b.core.take_damage(b.max_health * 0.1, "ballistic", player.global_position, null)
	_check("at 66% phase 1", b.phase == 1)
	# phase 1: every floor lashes, root or no root
	await _teleport(_floor(1))
	var t := await _until(func(): return not b.sweep.is_empty() and b.sweep.floor == 1, 8.0)
	_check("in phase 1 a cut floor lashes too", t >= 0.0)
	b.core.take_damage(b.max_health * 0.35, "ballistic", player.global_position, null)
	_check("at 33% phase 2", b.phase == 2, "%.0f%%" % (b.health_frac() * 100.0))
	_check("the boss bar has two phase markers", b.PHASES.size() == 2)


func _kill() -> void:
	var b := _boss()
	var cores0: int = camp.cores
	var res: String = b.core.take_damage(1e6, "ballistic", player.global_position, null)
	await _secs(0.6)
	_check("killing the core completes the hunt", res == "kill" and apex.is_complete() and not b.alive)
	_check("the zone key is granted", camp.keys.has("meridian"), str(camp.keys))
	_check("the grapple is unlocked", int(camp.unlocks.get("grapple", 0)) >= 1, str(camp.unlocks))
	_check("it pays 12 cores", camp.cores == cores0 + 12, "%d -> %d" % [cores0, camp.cores])
	_check("its lancers die with it", b.lancers.is_empty())
	_check("fast travel works after the kill", camp.travel_blocked() == "", camp.travel_blocked())
	var d: Dictionary = camp.state_dict()
	var saved: Dictionary = d["zone.meridian"].objectives.get(apex.id, {})
	_check("the save has it dead, the key and the unlock", saved.get("state", "") == "complete" and d.bank["keys"].has("meridian")
		and d.unlocks.has("grapple"))
	var spec: Dictionary = arena.apex().duplicate()
	spec["id"] = apex.id
	var a2: Node = ApexScript.new()
	a2.player = player
	add_child(a2)
	a2.setup(spec, arena)
	a2.load_state(saved)
	await _secs(0.2)
	_check("loaded from the save it stays dead", a2.is_complete() and (a2.boss == null or not is_instance_valid(a2.boss)))
	a2.queue_free()
