extends Node
## Frost systems test: the escort objective, the cold and blizzards, and
## Rime (Frost's apex), with the game's own code, headless at a fixed frame
## rate:
##   godot --headless --fixed-fps 60 -- --test=frosttest --zone=frost --at=landing
## Checks:
## - every Frost objective is revealed by the start state or by another's
##   completion;
## - escorts: the roads are drivable (gentle, clear of props); interact
##   starts the snowcat; it drives at its speed, waits when the player is
##   over 30 m off, springs its ambushes (campaign enemies, in the
##   director's budget), never shares a collision layer with enemies; a
##   wreck sends it back to the start (never onto the player standing there),
##   so does the player's death; it
##   completes at the road's end and saves;
## - cold: at night, away from heat, shields recharge 30% slower; near a
##   heater or at an outpost they don't; by day it's off; a blizzard
##   thickens the fog, lowers the enemies' sight and brings the cold by day;
## - Rime: hidden until the Glaciologist's Recorder; walking in starts the
##   fight; 80 m out or death resets it; plates gate the damage and break
##   off to bare weak points that take double; the slam's shockwave hits a
##   grounded player and misses a jumping one; double rings at 50%,
##   mortars at 25%; it stays on its floor; the kill pays the key, the
##   shatter_core unlock and the cores, and saves.
## Prints PASS / FAIL per check, then "FROSTTEST DONE: N failure(s)".

const EnemyScript = preload("res://scripts/enemy.gd")
const ApexScript = preload("res://scripts/campaign/apex.gd")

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


func _put(p: Vector3) -> void:
	player.global_position = Vector3(p.x, arena.height_at(p.x, p.z), p.z) + Vector3.UP * 0.5
	player.velocity = Vector3.ZERO


func _teleport(p: Vector3) -> void:
	_put(p)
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


func _run() -> void:
	arena = main.arena
	player = main.player
	camp = main.campaign
	_check("the Frost zone is loaded", camp != null and main.Zones.current == "frost")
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
	_reveal_graph()
	await _escort()
	await _cold()
	await _rime()
	await _depot_guards()
	print("FROSTTEST DONE: %d failure(s)" % fails)
	main.test_finished(fails)


# ---------------------------------------------------------------- reveals

func _reveal_graph() -> void:
	var seen := {}
	for o in camp.objectives:
		if o.revealed:
			seen[o.id] = true
	var grew := true
	while grew:
		grew = false
		for o in camp.objectives:
			if not seen.has(o.id):
				continue
			for r in o.reveals:
				if not seen.has(r):
					seen[r] = true
					grew = true
	var hidden: Array = camp.objectives.filter(func(o): return not seen.has(o.id)).map(func(o): return o.id)
	_check("every objective can be revealed (%d)" % camp.objectives.size(), hidden.is_empty(), str(hidden))
	var kinds := {}
	for o in camp.objectives:
		kinds[o.kind] = int(kinds.get(o.kind, 0)) + 1
	# the bot walks to a hive's centre and shoots the heart from there
	var space: PhysicsDirectSpaceState3D = get_viewport().world_3d.direct_space_state
	for o in camp.objectives.filter(func(o): return o.kind == "hive"):
		var guards := 0
		var sentries := 0
		for sq in o.squads:
			guards += sq.original.size()
			for member in sq.original:
				if member.type == "sentry":
					sentries += 1
		_check("%s: no more than 14 guards and one sentry on the approach" % o.id,
			guards <= 14 and sentries == 1, "%d guards, %d sentries" % [guards, sentries])
		var h: Node3D = o.heart
		var from: Vector3 = o.center + Vector3.UP * 1.6
		var to: Vector3 = h.global_position + Vector3.UP * float(h.size)
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1, [h.get_rid()]))
		_check("%s: the heart is in sight from the hive's centre" % o.id, hit.is_empty(), str(hit.get("position", "")))
	_check("Frost has 3 hives, 2 uplinks, a capstone holdout, escorts and an apex", int(kinds.get("hive", 0)) == 3
		and int(kinds.get("uplink", 0)) == 2 and int(kinds.get("holdout", 0)) == 1 and int(kinds.get("escort", 0)) >= 1
		and int(kinds.get("apex", 0)) == 1, str(kinds))


# ---------------------------------------------------------------- escort

func _escort() -> void:
	var escorts: Array = camp.objectives.filter(func(o): return o.kind == "escort")
	for es in escorts:
		_road_ok(es)
	var es: Node = camp.by_id.get("frost.escort.convoy")
	_check("the Heater Convoy escort exists", es != null and es.vehicle != null)
	if es == null:
		return
	var v: Node3D = es.vehicle
	_check("the snowcat is on its own collision layer", v.collision_layer == es.VEHICLE_LAYER
		and (player.collision_mask & es.VEHICLE_LAYER) != 0, "layer %d, player mask %d" % [v.collision_layer, player.collision_mask])
	_check("it waits at the start of the road", es.state == "dormant" and es.dist == 0.0)
	# start it
	var at: Vector3 = es.bot_goal()
	await _teleport(at)
	await _hold_interact(1.6)
	_check("holding interact by it starts the escort", es.state == "active", es.state)
	var d0: float = es.dist
	await _follow(es, 3.0)
	_check("it drives up to its speed (4 m/s)", es.dist - d0 > 5.0 and es.dist - d0 < 13.0, "%.1f m in 3 s" % (es.dist - d0))
	# walk away: it stops
	var p: Vector3 = es.vehicle.global_position
	await _teleport(p + Vector3(40.0, 0, 0))
	await _secs(2.5)
	var d1: float = es.dist
	await _secs(2.0)
	_check("over 30 m away, it waits", es.waiting and absf(es.dist - d1) < 0.01, "moved %.2f m" % (es.dist - d1))
	# ambush: jump to just short of the first ambush point and follow
	var amb_at := float(es.ambushes[0].get("at", 0.0))
	es._place(amb_at - 2.0, true)
	await _follow(es, 2.5)
	_check("the first ambush springs at its point", es.sprung.has(0) and not es.enemies.is_empty(), "%d enemies" % es.enemies.size())
	if not es.enemies.is_empty():
		var e: Node = es.enemies[0]
		_check("ambushers are campaign enemies in combat", camp.director.extras.has(e) and e.aware and e.awareness == "combat")
		_check("enemies don't collide with the snowcat", (e.collision_mask & es.VEHICLE_LAYER) == 0, "mask %d" % e.collision_mask)
	# fire on it (simulated): close ambushers in the open chip the hull
	var hp0: float = es.hp
	await _follow(es, 3.0)
	_check("Thorn fire chips the hull", es.hp < hp0 or es.enemies.is_empty(), "%.0f -> %.0f" % [hp0, es.hp])
	# wrecked: back to the start
	es.damage(es.hp + 1.0)
	await _secs(0.2)
	_check("wrecked, it's back at the start with full hull", es.wrecks == 1 and es.state == "dormant" and es.dist == 0.0
		and es.hp == es.max_hp, "wrecks %d, %s, %.0f m" % [es.wrecks, es.state, es.dist])
	for e in es.enemies:
		if is_instance_valid(e):
			e.take_damage(1e6, "ballistic", player.global_position, null)
	# wrecked with the player standing at the start: the new one waits for
	# them to step clear (dropped on them, it pushed them through the ground)
	es._start()
	es._place(20.0, true)
	await _teleport(es.road[0])
	es.damage(es.hp + 1.0)
	await _secs(1.0)
	var pp: Vector3 = player.global_position
	_check("a wreck never drops the new one on the player", es.wrecks == 2 and pp.y > arena.height_at(pp.x, pp.z) - 0.5
		and es._flat(es.vehicle.global_position, pp) > 3.0, "player at %s, snowcat at %s" % [pp, es.vehicle.global_position])
	await _teleport(es.road[0] + Vector3(0, 0, 12))
	await _secs(0.3)
	_check("it pulls in once they have", es.dist == 0.0 and es._flat(es.vehicle.global_position, es.road[0]) < 0.5 and es.vehicle.visible)
	# the player's death resets it too
	await _teleport(es.bot_goal())
	await _hold_interact(1.6)
	await _follow(es, 3.0)
	var moved: float = es.dist
	await _die_and_respawn()
	await _secs(0.6)
	_check("death sends it back to the start", moved > 3.0 and es.state == "dormant" and es.dist == 0.0 and es.enemies.is_empty(),
		"%.0f m, %s, %.0f m now" % [moved, es.state, es.dist])
	# to the end
	await _teleport(es.bot_goal())
	await _hold_interact(1.6)
	es._place(es.length - 4.0, true)
	var t := await _until(func():
		_put(es.bot_goal())
		return es.is_complete(), 6.0)
	_check("it completes at the end of the road", t >= 0.0)
	var saved: Dictionary = camp.state_dict()["zone.frost"].objectives.get(es.id, {})
	_check("the save has it delivered", saved.get("state", "") == "complete", str(saved))
	for e in get_tree().get_nodes_in_group("enemy"):
		if e.alive:
			e.take_damage(1e6, "ballistic", player.global_position, null)


## Keep the player a few metres behind it, as the bot does.
func _follow(es: Node, secs: float) -> void:
	var n := int(ceil(secs * 4.0))
	for i in n:
		_put(es.bot_goal())
		await _secs(0.25)


## The road: gentle enough to drive, every 2 m, and clear of props.
func _road_ok(es: Node) -> void:
	var space: PhysicsDirectSpaceState3D = get_viewport().world_3d.direct_space_state
	var box := BoxShape3D.new()
	box.size = Vector3(3.0, 1.6, 4.4)
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = box
	q.collision_mask = 1
	q.exclude = [es.vehicle.get_rid()]
	var steep := 0.0
	var blocked: Array = []
	var prev: Vector3 = es.road_at(0.0)[0]
	var d := 2.0
	while d <= es.length:
		var a: Array = es.road_at(d)
		var p: Vector3 = a[0]
		var dir: Vector3 = a[1]
		steep = maxf(steep, absf(p.y - prev.y) / 2.0)
		prev = p
		q.transform = Transform3D(Basis.looking_at(Vector3(dir.x, 0, dir.z).normalized()), p + Vector3.UP * 1.7)
		if not space.intersect_shape(q, 1).is_empty():
			blocked.append(int(d))
		d += 2.0
	_check("%s: the road is drivable (max grade %.0f%%)" % [es.id, steep * 100.0], steep < 0.45)
	_check("%s: the road is clear of props" % es.id, blocked.is_empty(), "blocked at %s m" % str(blocked))


# ---------------------------------------------------------------- cold

func _cold() -> void:
	var hz: Node = camp.hazards
	var cold: Node = hz.cold if hz != null else null
	_check("Frost has cold and blizzards", cold != null and not cold.sources.is_empty(), "%d heat sources" % (cold.sources.size() if cold != null else 0))
	if cold == null:
		return
	camp.clock.set_time(0.2)
	var spot := Vector3.ZERO
	for c in [Vector3(60, 0, 120), Vector3(-40, 0, 60), Vector3(100, 0, -40), Vector3(-30, 0, -100)]:
		if not cold.warm_at(Vector3(c.x, arena.height_at(c.x, c.z), c.z)):
			spot = c
			break
	await _teleport(spot)
	await _secs(0.6)
	_check("by day there's no cold", not cold.cold and is_equal_approx(player.shield_rate_mult, 1.0))
	camp.clock.set_time(0.7)
	await _secs(0.6)
	_check("at night, away from heat, it's cold", cold.cold and is_equal_approx(player.shield_rate_mult, cold.COLD_SHIELD),
		"mult %.2f" % player.shield_rate_mult)
	_check("the HUD says so", not hz.status().is_empty() and str(hz.status()[0]).begins_with("COLD"), str(hz.status()))
	player.shield = 0.0
	player.shield_delay = 0.0
	await _secs(1.0)
	var rate: float = player.shield
	_check("shields recharge 30% slower", absf(rate - player.SHIELD_RATE * 0.7) < 3.0, "%.1f/s" % rate)
	var src: Vector3 = cold.sources[0].at
	await _teleport(src + Vector3(2.5, 0, 0))
	await _secs(0.6)
	_check("by a heater it's warm", cold.warm and not cold.cold and is_equal_approx(player.shield_rate_mult, 1.0))
	var o: Dictionary = camp.outposts[0]
	await _teleport(o.at + Vector3(4.0, 0, 4.0))
	await _secs(0.6)
	_check("at the landing outpost it's warm", o.captured and cold.warm and not cold.cold)
	camp.clock.set_time(0.2)
	await _teleport(spot)
	# blizzard
	var base: float = main.atmosphere.env.fog_density
	cold.start_blizzard(60.0)
	await _secs(cold.RAMP + 1.0)
	_check("a blizzard blows up", cold.blizzard >= 0.99 and absf(hz.weather_sight() - cold.BLIZ_SIGHT) < 0.01, "%.2f" % cold.blizzard)
	_check("it thickens the fog", main.atmosphere.env.fog_density > base * 3.0, "%.4f -> %.4f" % [base, main.atmosphere.env.fog_density])
	_check("and brings the cold by day", cold.cold and is_equal_approx(player.shield_rate_mult, cold.COLD_SHIELD))
	var e := EnemyScript.new()
	e.setup("trooper", 1)
	e.player = player
	main.world.add_child(e)
	e.global_position = Vector3(spot.x + 20.0, arena.height_at(spot.x + 20.0, spot.z) + 0.1, spot.z)
	camp.director._world_effects()
	_check("enemies see less in it", absf(e.sight_mult - cold.BLIZ_SIGHT) < 0.01, "%.2f" % e.sight_mult)
	cold.stop_blizzard()
	await _secs(cold.RAMP + 1.0)
	camp.director._world_effects()
	_check("it blows over", cold.blizzard == 0.0 and absf(main.atmosphere.env.fog_density - base) < base * 0.05 + 1e-5
		and is_equal_approx(e.sight_mult, 1.0), "fog %.4f, sight %.2f" % [main.atmosphere.env.fog_density, e.sight_mult])
	await _secs(0.4)
	_check("the cold goes with it", not cold.cold and is_equal_approx(player.shield_rate_mult, 1.0))
	e.queue_free()


# ---------------------------------------------------------------- Rime

func _rime() -> void:
	var apex: Node = camp.by_id.get("frost.apex.rime")
	_check("Frost has an apex hunt, frost.apex.rime, with Rime in it", apex != null and apex.boss != null
		and str(apex.boss.boss_name).begins_with("RIME"))
	if apex == null:
		return
	var b: Node = apex.boss
	_check("its arena starts hidden", not apex.revealed and apex.state == "dormant")
	var rec: Node = camp.by_id["frost.intel.seed"]
	await _teleport(rec.center + Vector3(0, 0, 1.5))
	await _hold_interact(1.3)
	_check("the Glaciologist's Recorder reveals it", rec.is_complete() and apex.revealed)
	var c: Vector3 = apex.center
	var flat := true
	for a in 8:
		var q: Vector3 = c + Vector3(cos(TAU * a / 8.0), 0, sin(TAU * a / 8.0)) * (float(apex.radius) - 4.0)
		flat = flat and absf(arena.height_at(q.x, q.z) - c.y) < 0.4
	_check("the arena floor is flat and open", flat)
	_check("Rime has four plates and full health", b.plates_left() == 4 and b.health == b.max_health)
	_check("its weak points are covered", b.weak_points.all(func(w): return not w.visible and w.collision_layer == 0))
	_check("asleep, it's no bot target (the bot walks in)", b.plates.all(func(p): return not p.is_in_group("hive_part"))
		and not b.is_in_group("hive_part"))
	# start, chip, leash
	await _teleport(c + Vector3(apex.radius + 12.0, 0, 0))
	await _secs(1.0)
	_check("outside the arena the fight hasn't started", apex.state == "dormant" and not b.fighting)
	await _teleport(c + Vector3(apex.radius - 6.0, 0, 0))
	var t := await _until(func(): return apex.state == "active", 2.0)
	_check("walking in starts the fight", t >= 0.0 and b.fighting and camp.travel_blocked() != "")
	var hud: Node = main.get_tree().root.find_children("*", "Control", true, false).filter(
		func(n): return n.has_method("boss_fight")).front()
	_check("the HUD's boss bar has the fight", hud != null and hud.boss_fight() == apex)
	_check("the tracker reads Rime's step", apex.step_text().begins_with("Shoot Rime's plates"), apex.step_text())
	b.plates[0].take_damage(1e6, "ballistic", player.global_position, null)
	b.take_damage(200.0, "ballistic", player.global_position, null)
	await _teleport(c + Vector3(85.0, 0, 0))
	t = await _until(func(): return apex.state == "dormant", 2.0)
	_check("past 80 m it resets: full health, four plates", t >= 0.0 and b.health == b.max_health and b.plates_left() == 4
		and not b.fighting and b.global_position.distance_to(Vector3(c.x, b.global_position.y, c.z)) < 0.5,
		"health %.0f/%.0f, plates %d" % [b.health, b.max_health, b.plates_left()])
	# armour and weak points
	await _teleport(c + Vector3(apex.radius - 6.0, 0, 4.0))
	await _until(func(): return apex.state == "active", 2.0)
	var h0: float = b.health
	var res: String = b.take_damage(100.0, "ballistic", player.global_position, null)
	_check("armoured: the body takes a tenth", absf((h0 - b.health) - 100.0 * b.ARMOUR) < 0.01 and res == "armour",
		"%.1f, '%s'" % [h0 - b.health, res])
	_check("plates are bot targets", b.plates.all(func(p): return p.is_in_group("hive_part")) and not b.is_in_group("hive_part"))
	var pl: Node = b.plates[2]
	var php: float = pl.health
	pl.take_damage(50.0, "ballistic", player.global_position, null)
	_check("plate readout", b.feedback.kind == "plate" and b.feedback.amount == 50)
	_check("plates take full damage", absf((php - pl.health) - 50.0) < 0.01)
	pl.take_damage(1e6, "ballistic", player.global_position, null)
	await _secs(0.3)
	var wp: Node = b.weak_points[2]
	_check("a broken plate bares its weak point", b.plates_left() == 3 and wp.visible and wp.collision_layer == 4
		and wp.is_in_group("hive_part") and not b.weak_points[0].visible)
	h0 = b.health
	wp.take_damage(100.0, "ballistic", player.global_position, null)
	_check("weak point readout reflects amplified damage", b.feedback.kind == "weak point" and b.feedback.amount == h0 - b.health)
	_check("a weak point passes double to the body", absf((h0 - b.health) - 100.0 * b.WEAK_MULT) < 0.01, "%.1f" % (h0 - b.health))
	for p in b.plates.duplicate():
		if p.alive:
			p.take_damage(1e6, "ballistic", player.global_position, null)
	await _secs(0.3)
	_check("with all plates gone it's bare (and a bot target)", not b.armoured() and b.is_in_group("hive_part"))
	h0 = b.health
	res = b.take_damage(100.0, "ballistic", player.global_position, null)
	_check("bare: the body takes full damage", absf((h0 - b.health) - 100.0) < 0.01 and res == "hit")
	# the slam: grounded players are hit, jumping ones aren't
	await _teleport(c + Vector3(-12.0, 0, 0))
	t = await _until(func(): return b.slams > 0, b.SLAM_EVERY + 4.0)
	_check("it walks in and slams", t >= 0.0 and b.rings >= 1, "%d slams" % b.slams)
	await _secs(2.5)
	b.fighting = false   # hold it still while the rings are tested
	await _ring_test(b, false)
	await _ring_test(b, true)
	b.fighting = true
	await _death_resets(apex, b)
	await _phases(apex, b)
	await _kill(apex, b)


## A ring from 12 m: on the ice it hits; with the player's feet over
## WAVE_HEIGHT as it passes (a jump) it doesn't.
func _ring_test(b: Node, jumping: bool) -> void:
	var c: Vector3 = b.global_position
	await _teleport(c + Vector3(-12.0, 0, 0))
	player.godmode = false
	player.health = player.max_health
	player.shield = player.max_shield
	var hits0: int = b.ring_hits
	var hp0: float = player.health + player.shield
	b._ring()
	var ground: float = arena.height_at(c.x - 12.0, c.z)
	var n := int(2.0 * Engine.physics_ticks_per_second)
	for i in n:
		if jumping:
			player.global_position = Vector3(c.x - 12.0, ground + 1.2, c.z)
			player.velocity = Vector3.ZERO
		await get_tree().physics_frame
	if jumping:
		_check("jumping the shockwave clears it", b.ring_hits == hits0 and player.health + player.shield == hp0)
	else:
		_check("a shockwave hits a player on the ice", b.ring_hits == hits0 + 1 and player.health + player.shield < hp0,
			"%.0f -> %.0f" % [hp0, player.health + player.shield])
	player.godmode = true
	player.health = player.max_health
	await _secs(1.0)


func _death_resets(apex: Node, b: Node) -> void:
	await _die_and_respawn()
	await _secs(0.6)
	_check("death resets it: full health, four plates, not fighting", apex.state == "dormant" and b.health == b.max_health
		and b.plates_left() == 4 and not b.fighting and b.phase == 0 and b.waves.is_empty())


func _phases(apex: Node, b: Node) -> void:
	var c: Vector3 = apex.center
	await _teleport(c + Vector3(apex.radius - 6.0, 0, 0))
	await _until(func(): return apex.state == "active", 2.0)
	for p in b.plates.duplicate():
		p.take_damage(1e6, "ballistic", player.global_position, null)
	await _secs(0.3)
	await _teleport(c + Vector3(-16.0, 0, 0))
	b.take_damage(b.max_health * 0.48, "ballistic", player.global_position, null)
	_check("above 50% no phase yet", b.phase == 0)
	b.take_damage(b.max_health * 0.03, "ballistic", player.global_position, null)
	_check("at 50% the double-shockwave phase starts", b.phase == 1)
	var r0: int = b.rings
	var s0: int = b.slams
	var t := await _until(func(): return b.slams > s0, 10.0)
	await _secs(1.5)
	_check("in phase 1 each slam sends two rings", t >= 0.0 and b.rings - r0 >= 2, "%d rings" % (b.rings - r0))
	_check("no mortars before 25%", b.volleys == 0)
	b.take_damage(b.max_health * 0.25, "ballistic", player.global_position, null)
	_check("at 25% the mortar phase starts", b.phase == 2, "%.0f%%" % (b.health_frac() * 100.0))
	var far: Array = [0.0]   # (lambdas capture locals by value)
	await _teleport(c + Vector3(-18.0, 0, 10.0))
	t = await _until(func():
		far[0] = maxf(far[0], Vector2(b.global_position.x - c.x, b.global_position.z - c.z).length())
		return b.volleys > 0, 14.0)
	_check("in phase 2 it fires mortar volleys", t >= 0.0 and not b.shells.is_empty(), "%d volleys" % b.volleys)
	await _until(func():
		far[0] = maxf(far[0], Vector2(b.global_position.x - c.x, b.global_position.z - c.z).length())
		return false, 4.0)
	_check("it walks out and stays on its floor", far[0] > 3.0 and far[0] <= b.arena_r + 0.1, "%.1f m from home (r %.0f)" % [far[0], b.arena_r])
	_check("it stands on the ice", absf(b.global_position.y - arena.height_at(b.global_position.x, b.global_position.z)) < 0.1)
	# a shell on the player hurts
	player.godmode = false
	player.health = player.max_health
	player.shield = player.max_shield
	var hp0: float = player.health + player.shield
	b._volley(player.global_position)
	await _secs(b.MORTAR_FLIGHT + 1.0)
	_check("a mortar landing on the player hurts", player.health + player.shield < hp0, "%.0f -> %.0f" % [hp0, player.health + player.shield])
	player.godmode = true
	player.health = player.max_health


func _kill(apex: Node, b: Node) -> void:
	var cores0: int = camp.cores
	b.take_damage(1e6, "ballistic", player.global_position, null)
	await _secs(0.6)
	_check("killing Rime completes the apex", apex.is_complete() and not b.alive)
	_check("the frost key is granted", camp.keys.has("frost"), str(camp.keys))
	_check("shatter_core is unlocked", int(camp.unlocks.get("shatter_core", 0)) >= 1, str(camp.unlocks))
	_check("it pays 12 cores", camp.cores == cores0 + 12, "%d -> %d" % [cores0, camp.cores])
	_check("its rings and shells go with it", b.waves.is_empty() and b.shells.is_empty())
	_check("fast travel works after the kill", camp.travel_blocked() == "", camp.travel_blocked())
	var d: Dictionary = camp.state_dict()
	var saved: Dictionary = d["zone.frost"].objectives.get(apex.id, {})
	_check("the save has it dead, the key and the unlock", saved.get("state", "") == "complete" and d.bank["keys"].has("frost")
		and d.unlocks.has("shatter_core"))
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


## Four guards left behind the tanks: too many to trigger the last-three
## rush, all hidden from a bot standing on the destroyed heart's marker.
func _depot_guards() -> void:
	var hive: Node = camp.by_id["frost.hive.ruins"]
	var gate: RefCounted = camp.director.by_id["depot_gate"]
	for sq in hive.squads:
		if sq != gate:
			sq.roster.clear()
	gate.roster.resize(4)
	await _teleport(hive.center)
	gate.spawn(main.world, player, arena)
	for part in hive.pods + hive.alarms + [hive.heart]:
		part.take_damage(1e6, "explosive", player.global_position)
	hive.reveal()
	camp.track(hive)
	await _secs(0.6)
	_check("depot heart down with four gate guards", hive.heart_down and hive.garrison_left() == 4)
	player.autobot = true
	var elapsed := await _until(func(): return hive.garrison_left() < 4, 30.0)
	player.autobot = false
	_check("bot finds the gate guards beyond the tanks", elapsed >= 0.0, "at %s" % player.global_position)
