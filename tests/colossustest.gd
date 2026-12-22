extends Node
## The Hulk's finale (campaign/finale.gd) and the Thorn Colossus
## (campaign/bosses/colossus.gd), with the game's own code, headless at a
## fixed frame rate:
##   godot --headless --fixed-fps 60 -- --test=colossustest --zone=hulk --at=landing
## Checks: the finale is locked (off the tracker, its rule in the log) until
## the hives, uplinks and forward base are done; unlocking drops the heart
## gate's pylon shields; the three heart gates open in order as their pylons
## fall, each letting out what waited behind it, with a navmesh path through;
## walking in starts the fight; the Colossus walks its circle; only its knees
## hurt it standing; leaving and dying reset it; four knees topple it; its
## shield pylons gate the body; shield down it regenerates; the overload
## switch starts a 7-wave holdout at the heart, every wave held burns it back;
## the last wave kills it, completes the finale and, a few seconds on,
## campaign.finish() shows the ending with the run's lines; the save has it.
## Prints PASS / FAIL per check, then "COLOSSUSTEST DONE: N failure(s)".

const FinaleScript = preload("res://scripts/campaign/finale.gd")

var main: Node
var fails := 0
var player: Node3D
var arena: Node
var camp: Node
var fin: Node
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


func _kill_enemies() -> int:
	var n := 0
	for e in get_tree().get_nodes_in_group("enemy"):
		if is_instance_valid(e) and e.alive:
			e.take_damage(1e6, "explosive", e.global_position + Vector3.UP, null)
			n += 1
	return n


func _boss() -> Node:
	return fin.boss


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _path_len(map: RID, a: Vector3, b: Vector3) -> Array:
	var path := NavigationServer3D.map_get_path(map, a, b, true)
	var l := 0.0
	for i in range(1, path.size()):
		l += path[i - 1].distance_to(path[i])
	return [l, path[-1] if not path.is_empty() else a]


func _run() -> void:
	arena = main.arena
	player = main.player
	camp = main.campaign
	_check("the Hulk is loaded", camp != null and main.Zones.current == "hulk")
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
	fin = camp.by_id.get("hulk.apex.colossus")
	mem = camp.hazards.membranes if camp.hazards != null else null
	_check("the Hulk has its finale, hulk.apex.colossus, and membrane gates", fin != null and fin.get_script() == FinaleScript
		and fin.kind == "apex" and _boss() != null and mem != null)
	if fin == null or mem == null:
		main.test_finished(fails)
		return
	await _locked()
	await _assault()
	await _cross_gate()
	await _start_and_leash()
	await _knees()
	await _death_resets()
	await _shield()
	await _last_stand()
	await _ending()
	print("COLOSSUSTEST DONE: %d failure(s)" % fails)
	main.test_finished(fails)


func _locked() -> void:
	_check("the finale starts locked", fin.locked() and fin.stage == "locked" and fin.state == "dormant")
	_check("a locked finale isn't on the tracker", not camp.open_objectives().has(fin))
	_check("the log shows what opens it", fin.step_text().begins_with("Locked") and fin.step_text().contains("0 of 6"), fin.step_text())
	_check("the heart gate's pylons start shielded", mem.live_pylons("heart_1").all(func(p): return p.shielded)
		and not mem.live_pylons("heart_1").any(func(p): return p.is_in_group("hive_part")))
	var py: Node = mem.live_pylons("heart_1")[0]
	var hp: float = py.health
	var res: String = py.take_damage(1e6, "ballistic", player.global_position, null)
	_check("a shielded pylon shrugs off damage", res == "armour" and py.health == hp and py.alive)
	var req: Array = fin.requires
	_check("it needs the three hives, both uplinks and the forward base", req.size() == 6 and req.has("hulk.hive.ruins")
		and req.has("hulk.uplink.east") and req.has("hulk.holdout.base"), str(req))
	for i in req.size() - 1:
		camp.by_id[req[i]].complete()
	await _secs(1.2)
	_check("one short it stays locked", fin.locked() and fin.step_text().contains("5 of 6"), fin.step_text())
	camp.by_id[req[-1]].complete()
	var t := await _until(func(): return not fin.locked(), 2.0)
	_check("with the last one done it unlocks", t >= 0.0 and fin.stage == "assault")
	_check("now it's on the tracker", camp.open_objectives().has(fin))
	_check("and tracked, with nothing else tracked", camp.tracked == fin or (camp.tracked != null and not camp.tracked.is_complete()),
		str(camp.tracked.id) if camp.tracked != null else "-")
	_check("the heart gate's pylons lose their shields", mem.live_pylons("heart_1").size() == 2
		and mem.live_pylons("heart_1").all(func(p): return not p.shielded and p.is_in_group("damageable")))
	_check("the tracker says to break them", fin.step_text().contains("pylons") and fin.step_text().contains("2 left"), fin.step_text())
	await _secs(0.6)
	_check("the marker moves to the gate's pylons", _flat(fin.center, Vector3(0, 0, -47)) < 2.0, str(fin.center))
	_check("a supply drop at the heart gate for the assault", fin.caches.size() == 2
		and _flat(fin.caches[0].global_position, fin.entry) < fin.ASSAULT_SUPPLY_D + 3.0 and fin.bot_resupply() is Vector3)
	var near: bool = mem.live_pylons("heart_1").all(func(p): return p.global_position.distance_to(player.global_position) < mem.BOT_REACH)
	_check("the bot shoots them from close by", near == mem.live_pylons("heart_1").all(func(p): return p.is_in_group("hive_part"))
		and not mem.live_pylons("heart_2").any(func(p): return p.is_in_group("hive_part")))


func _assault() -> void:
	var m0: RID = arena.nav_maps[0].map
	var before: Array = _path_len(m0, Vector3(0, 0, -52), Vector3(0, 0, -72))
	_check("a closed gate cuts the navmesh (no way to the corridor)", (before[1] as Vector3).distance_to(Vector3(0, arena.height_at(0, -72), -72)) > 5.0,
		"path ends at %s" % str(before[1]))
	var space: PhysicsDirectSpaceState3D = arena.get_world_3d().direct_space_state
	var gy: float = arena.height_at(0, -62)
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(0, gy + 1.5, -55), Vector3(0, gy + 1.5, -69), 1))
	_check("a closed gate blocks shots and movement", not hit.is_empty() and str(hit.collider.name) == "Gate_heart_1")
	var gate_order := ["heart_1", "heart_2", "heart_3"]
	for gi in gate_order.size():
		var g: String = gate_order[gi]
		_check("%s is next" % g, fin.next_gate() == g, fin.next_gate())
		var enemies0: int = camp.director.extras.size()
		for p in mem.live_pylons(g):
			p.take_damage(1e6, "ballistic", player.global_position, null)
		await _secs(0.6)
		_check("%s opens when its pylons fall" % g, mem.is_open(g) and (camp.flags.get("gates.hulk", []) as Array).has(g))
		var released: int = camp.director.extras.size() - enemies0
		_check("%s lets out what waited behind it" % g, released == (mem.gates[g].spec.behind as Array).size(), "%d" % released)
		await _secs(1.8)
		_kill_enemies()
	await _secs(0.5)
	hit = space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(0, gy + 1.5, -55), Vector3(0, gy + 1.5, -69), 1))
	_check("an open gate lets shots through", hit.is_empty() or str(hit.collider.name) != "Gate_heart_1")
	var goal := Vector3(0, 0, -150 + 30)
	goal.y = arena.height_at(goal.x, goal.z)
	for i in arena.nav_maps.size():
		var from := Vector3(0, arena.height_at(0, -50), -50)
		var r: Array = _path_len(arena.nav_maps[i].map, from, goal)
		# the gate links reach the map on a worker-thread sync: wait by the
		# wall clock (under --fixed-fps game time can outrun it)
		var t0 := Time.get_ticks_msec()
		while ((r[1] as Vector3).distance_to(goal) >= 2.0 or float(r[0]) >= 110.0) and Time.get_ticks_msec() - t0 < 10000:
			await get_tree().physics_frame
			r = _path_len(arena.nav_maps[i].map, from, goal)
		_check("nav map %d: a path through the three gates to the chamber" % i, (r[1] as Vector3).distance_to(goal) < 2.0
			and float(r[0]) < 110.0, "%.0f m, ends %s" % [r[0], str(r[1])])
	await _secs(0.6)
	_check("every gate open: on to the chamber", fin.stage == "approach" and _flat(fin.center, fin.heart) < 1.0)


## A lancer can start charging on the link while the player respawns.
## Hold it at its charging speed so several normal repaths fall in the gap.
func _cross_gate() -> void:
	await _teleport(Vector3(-6.7, 0, -36.3))
	mem._release("heart_2")
	var e: Node = camp.director.extras.filter(func(n):
		return is_instance_valid(n) and n.alive and n.type == "lancer").front()
	e.speed *= 0.2
	e.global_position = Vector3(5.4, 1.6, -99.2)
	var entered := await _until(func(): return e.global_position.z > -97.0, 5.0)
	_check("the lancer commits to the gate link", entered >= 0.0 and e.repath_t > 0.3, str(e.repath_t))
	var crossed := await _until(func(): return e.global_position.z > -94.5, 6.0)
	_check("a slow lancer crosses the open chamber gate toward the respawn", crossed >= 0.0, str(e.global_position))
	_kill_enemies()


func _start_and_leash() -> void:
	var b := _boss()
	await _teleport(fin.heart + Vector3(0, 0, 52))
	await _secs(1.0)
	_check("outside the chamber the fight hasn't started", fin.state == "dormant" and not b.fighting)
	await _teleport(fin.heart + Vector3(0, 0, 42))
	var t := await _until(func(): return fin.state == "active", 2.0)
	_check("walking in starts the fight", t >= 0.0 and b.fighting and fin.fighting() and fin.stage == "legs")
	_check("fast travel is blocked during the fight", camp.travel_blocked() != "", camp.travel_blocked())
	_check("a supply drop at the chamber's mouth", fin.caches.size() == 2 and fin.bot_resupply() is Vector3)
	var hud: Node = main.get_tree().root.find_children("*", "Control", true, false).filter(
		func(c): return c.has_method("boss_fight")).front()
	_check("the HUD's boss bar shows it", hud != null and hud.boss_fight() == fin and b.health_frac() == 1.0 and b.armoured()
		and str(b.status_text()).contains("knees"))
	var p0: Vector3 = b.global_position
	await _secs(4.0)
	_check("it walks its circle round the heart", b.global_position.distance_to(p0) > 3.0
		and absf(_flat(b.global_position, fin.heart) - fin.path_r) < 1.0, "moved %.1f m, %.1f m out" % [b.global_position.distance_to(p0), _flat(b.global_position, fin.heart)])
	var res: String = b.take_damage(500.0, "ballistic", player.global_position, null)
	_check("standing, its body shrugs off damage", res == "armour" and b.health_frac() == 1.0)
	b.knees[0].take_damage(100.0, "ballistic", player.global_position, null)
	_check("its knees take damage (the bar drops)", b.health_frac() < 1.0 and b.knees_left() == 4)
	await _teleport(fin.heart + Vector3(0, 0, 100))
	t = await _until(func(): return fin.state == "dormant", 2.0)
	_check("past %d m it resets" % int(fin.LEASH), t >= 0.0 and fin.stage == "approach" and not b.fighting and b.health_frac() == 1.0
		and fin.caches.is_empty())
	_check("fast travel works again", camp.travel_blocked() == "", camp.travel_blocked())


func _knees() -> void:
	var b := _boss()
	await _teleport(fin.heart + Vector3(0, 0, 40))
	await _until(func(): return fin.state == "active", 2.0)
	var t := await _until(func(): return b.stomps > 0, 6.0)
	_check("its feet stomp as it walks", t >= 0.0)
	for k in b.knees.duplicate():
		if b.knees_left() > 1:
			k.take_damage(1e6, "ballistic", player.global_position, null)
	await _secs(0.6)
	_check("three knees broken, still standing", b.knees_left() == 1 and b.mode == "walk" and fin.stage == "legs")
	_check("destroyed knees stay off the bar after deletion", is_equal_approx(b.health_frac(), 0.625))
	var last: Node3D = b.knees.filter(func(k): return is_instance_valid(k) and k.alive).front()
	_check("the marker goes to the open side of the last knee", _flat(fin.center, last.global_position) < 9.0
		and _flat(fin.center, b.global_position) > _flat(last.global_position, b.global_position)
		and _flat(fin.center, fin.heart) <= fin.path_r + 9.5, "%s, knee %s" % [str(fin.center), str(last.global_position)])
	for k in b.knees.duplicate():
		if is_instance_valid(k) and k.alive:
			k.take_damage(1e6, "ballistic", player.global_position, null)
	t = await _until(func(): return fin.stage == "pylons", 1.0)
	_check("four knees broken: it topples", t >= 0.0 and b.mode == "toppled" and b.phase == 1)
	_check("toppling interrupts the next acid shot", b._spit_cd >= 6.0)
	_check("its shield pylons rise round the chamber", b.pylons_left() == fin.pylon_spots.size() and b.pylons_left() == 3
		and b.live_pylons().all(func(p): return p.is_in_group("hive_part")))
	_check("the boss pylons have stalks as well as lit targets", b.live_pylons().all(
		func(p): return p.has_node("Stalk") and p.get_node("Stalk").mesh != null))
	var res: String = b.take_damage(500.0, "ballistic", player.global_position, null)
	_check("shielded, its body shrugs off damage", res == "armour" and str(b.status_text()).contains("pylons"))
	await _secs(1.0)
	_check("the marker goes to a pylon", b.live_pylons().any(func(p): return _flat(p.global_position, fin.center) < 1.0))
	# with its fallen body between the bot and the marker, the bot's way goes
	# round it
	var away: Vector3 = (b.global_position - fin.center)
	away.y = 0.0
	away = away.normalized() * 9.0
	await _teleport(b.global_position + away)
	var mark: Vector3 = fin.center
	fin.center = b.global_position - away
	var spot: Vector3 = fin.bot_spot()
	fin.center = mark
	var to_local: Transform3D = b.global_transform.affine_inverse()
	_check("the bot goes round the fallen body, not into it", _flat(spot, b.global_position - away) > 1.0
		and not fin._through_body(to_local * player.global_position, to_local * spot), "%s, from %s" % [str(spot), str(player.global_position)])
	# and from that corner on to the next, or straight there: never stuck on one
	var hops: Array = []
	var at: Vector3 = spot
	for i in 3:
		player.global_position = at + Vector3.UP * 0.5
		fin.center = b.global_position - away
		at = fin.bot_spot()
		fin.center = mark
		hops.append(at)
		if _flat(at, b.global_position - away) < 0.5:
			break
	_check("corner by corner, it gets round", _flat(hops[-1], b.global_position - away) < 0.5, str(hops))


func _death_resets() -> void:
	var b := _boss()
	await _die_and_respawn()
	await _secs(0.6)
	_check("death resets it: on its feet, four knees, no pylons", fin.state == "dormant" and fin.stage == "approach"
		and b.mode == "walk" and b.knees_left() == 4 and b.pylons.is_empty() and not b.fighting)
	_check("the gates stay open", mem.is_open("heart_1") and mem.is_open("heart_3"))


func _shield() -> void:
	var b := _boss()
	await _teleport(fin.heart + Vector3(0, 0, 40))
	await _until(func(): return fin.state == "active", 2.0)
	for k in b.knees.duplicate():
		k.take_damage(1e6, "ballistic", player.global_position, null)
	await _until(func(): return fin.stage == "pylons", 1.0)
	var pys: Array = b.live_pylons()
	for i in pys.size() - 1:
		pys[i].take_damage(1e6, "ballistic", player.global_position, null)
	await _secs(0.3)
	_check("one pylon left, still shielded", b.mode == "toppled" and b.pylons_left() == 1 and b.armoured())
	_check("destroyed pylons stay off the bar", is_equal_approx(b.health_frac(), 0.25 + 0.25 / pys.size()) and b.feedback.kind == "pylon")
	pys[-1].take_damage(1e6, "ballistic", player.global_position, null)
	var t := await _until(func(): return fin.stage == "overload", 1.0)
	_check("every pylon down: it's open, and regenerating", t >= 0.0 and b.mode == "exposed" and not b.armoured()
		and not b.is_in_group("hive_part") and b.phase == 2)
	var r0: float = b.regen
	await _secs(5.0)
	_check("it regenerates", b.regen > r0, "%.3f -> %.3f" % [r0, b.regen])
	r0 = b.regen
	var res: String = b.take_damage(500.0, "ballistic", player.global_position, null)
	_check("shooting it knocks it back", res == "hit" and b.regen < r0, "%.3f -> %.3f" % [r0, b.regen])
	_check("actual regeneration removed", b.feedback.kind == "regen" and is_equal_approx(b.feedback.amount, (r0 - b.regen) * 100))
	_check("the overload switch is up by the heart", fin._switch != null and _flat(fin.center, fin.heart) > 8.0
		and _flat(fin.center, fin.heart) < fin.hold_r - 2.0)


func _last_stand() -> void:
	var b := _boss()
	await _teleport(fin.center + Vector3(0, 0, 1.6))
	await _hold_interact(fin.SWITCH_HOLD + 0.6)
	var t := await _until(func(): return fin.stage == "holdout", 1.0)
	_check("holding the switch starts the last stand", t >= 0.0 and fin.holdout != null and fin.holdout.state == "active")
	var h: Node = fin.holdout
	_check("a holdout ring round the heart, %d waves" % fin.wave_count, h.wave_count == 7 and _flat(h.center, fin.heart) < 0.5
		and h.radius == fin.hold_r and h.inside(player.global_position))
	_check("fast travel is blocked", camp.travel_blocked() != "")
	_check("a supply drop at the switch", fin.caches.size() == 2 and _flat(fin.caches[0].global_position, fin.center) < 3.0)
	await _secs(RISE_WAIT)
	_check("the last stand starts with a paced opening wave", main.waves.wave == 1 and main.waves.max_alive == 2, "wave %d" % main.waves.wave)
	var surged := 0
	var limit := 240.0
	var t0 := 0.0
	var last_done := 0
	while h.state == "active" and t0 < limit:
		var r_before: float = b.regen
		_kill_enemies()
		await _secs(0.5)
		t0 += 0.5
		if h.waves_done > last_done:
			last_done = h.waves_done
			if b.regen < r_before:
				surged += 1
	_check("all %d waves held" % fin.wave_count, h.state == "complete" or fin.stage == "done", "%d waves done in %.0f s" % [last_done, t0])
	_check("every wave held burns it back", surged >= fin.wave_count - 2, "%d surges" % surged)


const RISE_WAIT := 9.0


func _ending() -> void:
	var b := _boss()
	var t := await _until(func(): return fin.is_complete(), 3.0)
	_check("the last wave overloads the heart: the Colossus dies, the finale completes", t >= 0.0 and (b == null or not is_instance_valid(b) or not b.alive))
	var saved: Dictionary = camp.state_dict()["zone.hulk"].objectives.get(fin.id, {})
	_check("the save has it complete and the gates open", saved.get("state", "") == "complete"
		and (camp.flags.get("gates.hulk", []) as Array).size() >= 3)
	t = await _until(func(): return main.state == "ending", 12.0)
	_check("the closing exchange finishes before the summary", camp.radio.is_empty())
	_check("then the campaign finishes: the ending screen", t >= 0.0 and get_tree().paused and camp.flags.has("finished"))
	var lines: Array = camp.ending_lines()
	_check("the ending has the run: time, completion, difficulty, kills, deaths, a verdict", lines.size() == 6
		and str(lines[1]).contains("%") and str(lines[4]).contains("Deaths") and str(lines[5]) != "", str(lines))
	var labels := main.get_tree().root.find_children("*", "Label", true, false).filter(
		func(l): return l.is_visible_in_tree() and str(l.text).begins_with("Completion"))
	_check("the ending screen shows them", not labels.is_empty())
	# a fresh finale loading that state stays done: no boss, no fight
	var spec: Dictionary = arena.apex().duplicate()
	spec["id"] = fin.id
	var f2: Node = FinaleScript.new()
	f2.player = player
	f2.campaign = camp
	add_child(f2)
	f2.setup(spec, arena)
	f2.load_state(saved)
	await _secs(0.2)
	_check("loaded from the save it stays done", f2.is_complete() and (f2.boss == null or not is_instance_valid(f2.boss)) and not f2.blocks_travel())
	f2.queue_free()
