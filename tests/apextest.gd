extends Node
## Apex hunt test (design doc "Apex hunts"): the jungle's Brood Mother fight
## and the Brood Launcher's sticky spores, with the game's own code, headless
## at a fixed frame rate:
##   godot --headless --fixed-fps 60 -- --test=apextest --zone=jungle --at=landing
## Checks: the arena starts hidden and the Temple Recorder reveals it; walking
## in starts the fight and blocks fast travel; past 80 m and on death the boss
## resets to full health; the sacs gate the body's damage; births stop once
## the sacs are down; the 50% and 25% phases charge and spit acid; the kill
## pays the key, the unlock and the cores, drops the launcher and saves as
## dead; a sticky spore sticks to an enemy, rides along and bursts.
## Prints PASS / FAIL per check, then "APEXTEST DONE: N failure(s)".

const Difficulty = preload("res://scripts/difficulty.gd")
const EnemyScript = preload("res://scripts/enemy.gd")
const ApexScript = preload("res://scripts/campaign/apex.gd")
const Weapons = preload("res://scripts/weapons.gd")
const ProjectileScript = preload("res://scripts/projectile.gd")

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
	apex = camp.by_id.get("jungle.apex.brood")
	_check("the jungle has an apex hunt, jungle.apex.brood", apex != null and apex.kind == "apex" and _boss() != null)
	if apex == null:
		main.test_finished(fails)
		return
	await _reveal()
	await _start_and_leash()
	await _armour_and_births()
	await _death_resets()
	await _phases()
	await _kill()
	await _sticky()
	print("APEXTEST DONE: %d failure(s)" % fails)
	main.test_finished(fails)


func _reveal() -> void:
	_check("the arena starts hidden (a ? on the map)", not apex.revealed and apex.state == "dormant")
	var rec: Node = camp.by_id["jungle.intel.ruins"]
	await _teleport(rec.center + Vector3(0, 0, 1.5))
	await _hold_interact(1.3)
	_check("the Temple Recorder reveals it", rec.is_complete() and apex.revealed)
	var b := _boss()
	_check("the arena floor is flat and open", absf(arena.height_at(apex.center.x + 20.0, apex.center.z) - apex.center.y) < 0.3
		and absf(arena.height_at(apex.center.x, apex.center.z - 20.0) - apex.center.y) < 0.3)
	_check("she has four egg sacs and full health", b.sacs_left() == 4 and b.health == b.max_health)
	# Check real collision shapes from eye height, first the front pair
	# and then the rear pair after the two front sacs have burst.
	var eye: Vector3 = b.to_global(Vector3(0, 1.65, -15))
	var space: PhysicsDirectSpaceState3D = b.get_world_3d().direct_space_state
	var excluded: Array[RID] = []
	for sac in b.sacs:
		var at: Vector3 = sac.global_position + Vector3.UP * sac.size
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, at, 4, excluded))
		_check("visible %s centre is hittable" % sac.name, hit.get("collider") == sac, str(hit.get("collider")))
		excluded.append(sac.get_rid())


func _start_and_leash() -> void:
	var b := _boss()
	await _teleport(apex.center + Vector3(apex.radius + 12.0, 0, 0))
	await _secs(1.0)
	_check("outside the arena the fight hasn't started", apex.state == "dormant" and not b.fighting)
	await _teleport(apex.center + Vector3(apex.radius - 6.0, 0, 0))
	var t := await _until(func(): return apex.state == "active", 2.0)
	_check("walking in starts the fight", t >= 0.0 and b.fighting and apex.fighting())
	_check("fast travel is blocked during the fight", camp.travel_blocked() != "", camp.travel_blocked())
	var hud: Node = main.get_tree().root.find_children("*", "Control", true, false).filter(
		func(c): return c.has_method("boss_fight")).front()
	_check("the HUD's boss bar has a fight to show", hud != null and hud.boss_fight() == apex)
	# chip the sacs and the body, then walk out past 80 m
	b.sacs[0].take_damage(1e6, "ballistic", player.global_position, null)
	await _secs(0.2)
	b.take_damage(200.0, "ballistic", player.global_position, null)
	_check("damage stands while the fight runs", b.sacs_left() == 3 and b.health < b.max_health)
	await _teleport(apex.center + Vector3(60.0, 0, 0))
	await _secs(1.0)
	_check("60 m out the fight still runs", apex.state == "active")
	await _teleport(apex.center + Vector3(85.0, 0, 0))
	t = await _until(func(): return apex.state == "dormant", 2.0)
	_check("past 80 m she resets to full health", t >= 0.0 and b.health == b.max_health and b.sacs_left() == 4
		and not b.fighting and b.brood.is_empty(), "health %.0f/%.0f, sacs %d" % [b.health, b.max_health, b.sacs_left()])
	_check("fast travel works again", camp.travel_blocked() == "", camp.travel_blocked())
	_check("reset clears hit feedback", b.feedback.remaining == 0 and b.feedback.kind == "" and b.break_time == 0)
	_check("the boss bar is gone", main.get_tree().root.find_children("*", "Control", true, false).filter(
		func(c): return c.has_method("boss_fight") and c.boss_fight() != null).is_empty())


func _armour_and_births() -> void:
	var b := _boss()
	await _teleport(apex.center + Vector3(apex.radius - 4.0, 0, 6.0))
	await _until(func(): return apex.state == "active", 2.0)
	var h0: float = b.health
	var intro := Difficulty.level in ["easy", "normal"]
	if Difficulty.level == "normal":
		_check("normal hunt budget", b.max_health == 1600 and b.sacs[0].max_health == 150)
		var starter: Dictionary = Weapons.DEFS.carbine
		var hits := ceili(b.max_health / starter.damage) + 4 * ceili(b.sacs[0].max_health / starter.damage)
		_check("normal leaves at least one magazine for brood and misses", hits <= starter.start_reserve, "%d direct hits" % hits)
	var res: String = b.take_damage(100.0, "ballistic", player.global_position, null)
	_check("armour feedback shows the reduced damage", absf((h0 - b.health) - (20.0 if intro else 10.0)) < 0.01
		and res == "armour" and b.feedback.remaining > 0 and b.feedback.kind == res and is_equal_approx(b.feedback.amount, h0 - b.health),
		"%.1f damage, '%s'" % [h0 - b.health, res])
	var t := await _until(func(): return b.births >= 2, b.BIRTH_EVERY + 2.0)
	_check("a sac births a stalker pair", t >= 0.0 and b.brood.size() >= 2, "%d born" % b.births)
	var registered: bool = b.brood.all(func(e): return camp.director.extras.has(e))
	_check("the brood goes to the director's budget", registered and not b.brood.is_empty())
	_check("brood stalkers are campaign enemies in combat", b.brood.all(func(e): return e.type == "stalker" and e.aware and e.awareness == "combat"))
	await _secs(b.BIRTH_EVERY * 2.0 + 0.5)
	_check("the live brood is capped", b.brood.size() <= b.BROOD_MAX, "%d alive" % b.brood.size())
	var hp: float = b.sacs[0].health
	b.sacs[0].take_damage(50.0, "ballistic", player.global_position, null)
	_check("the sac hit has its own readout", b.feedback.kind == "sac" and b.feedback.amount == 50 and b.feedback.index == 0)
	_check("sacs take full damage", absf((hp - b.sacs[0].health) - 50.0) < 0.01)
	for s in b.sacs.duplicate():
		var total: float = s.max_health
		s.take_damage(1e6, "ballistic", player.global_position, null)
		_check("combined hits exclude overkill", is_equal_approx(b.feedback.amount, total) and b.break_time > 0)
		if b.sacs_left() > 0:
			var expected: float = 100 - b.sacs_left() * 20 if intro else 10
			h0 = b.health
			b.take_damage(100, "ballistic", player.global_position)
			_check("damage with %d sacs left" % b.sacs_left(), is_equal_approx(h0 - b.health, expected), "%.1f" % (h0 - b.health))
	await _secs(0.3)
	_check("with the sacs burst she's exposed (and a bot target)", b.sacs_left() == 0 and not b.armoured() and b.is_in_group("hive_part"))
	for e in b.brood:
		e.take_damage(1e6, "ballistic", player.global_position, null)
	var born: int = b.births
	await _secs(b.BIRTH_EVERY * 2.0 + 1.0)
	_check("births stop when the sacs are down", b.births == born, "%d -> %d" % [born, b.births])
	h0 = b.health
	res = b.take_damage(100.0, "ballistic", player.global_position, null)
	_check("exposed: the body takes full damage", absf((h0 - b.health) - 100.0) < 0.01 and res == "hit" and b.feedback.kind == "body" and b.feedback.amount == 100)


func _death_resets() -> void:
	var b := _boss()
	await _die_and_respawn()
	await _secs(0.6)
	_check("death resets her: full health, four sacs, not fighting", apex.state == "dormant" and b.health == b.max_health
		and b.sacs_left() == 4 and not b.fighting and b.phase == 0)
	_check("and her brood is gone", b.brood.is_empty())


func _phases() -> void:
	var b := _boss()
	await _teleport(apex.center + Vector3(apex.radius - 4.0, 0, 0))
	await _until(func(): return apex.state == "active", 2.0)
	for s in b.sacs.duplicate():
		s.take_damage(1e6, "ballistic", player.global_position, null)
	await _secs(0.3)
	# stand off so she charges rather than stomps
	await _teleport(apex.center + Vector3(-18.0, 0, 0))
	b.take_damage(b.max_health * 0.48, "ballistic", player.global_position, null)
	_check("above 50% no phase yet", b.phase == 0)
	b.take_damage(b.max_health * 0.03, "ballistic", player.global_position, null)
	_check("at 50% the charge phase starts", b.phase == 1)
	var t := await _until(func(): return b.charges > 0, 12.0)
	_check("in phase 1 she charges", t >= 0.0, "after %.1f s" % t)
	_check("no acid before 25%", b.spits == 0 and b.pools.is_empty())
	b.take_damage(b.max_health * 0.25, "ballistic", player.global_position, null)
	_check("at 25% the acid phase starts", b.phase == 2, "%.0f%%" % (b.health_frac() * 100.0))
	await _teleport(apex.center + Vector3(-18.0, 0, 10.0))
	t = await _until(func(): return not b.pools.is_empty(), 12.0)
	_check("in phase 2 she spits acid pools", t >= 0.0 and b.spits > 0)
	if not b.pools.is_empty():
		var pool: Node3D = b.pools[0]
		player.godmode = false
		player.health = player.max_health
		player.shield = 0.0
		var h0: float = player.health
		player.global_position = pool.global_position + Vector3.UP * 0.3
		await _secs(1.0)
		_check("standing in a pool burns", player.health < h0, "%.0f -> %.0f" % [h0, player.health])
		player.godmode = true
		player.health = player.max_health
		await _teleport(apex.center + Vector3(-18.0, 0, 10.0))


func _kill() -> void:
	var b := _boss()
	var cores0: int = camp.cores
	b.take_damage(1e6, "ballistic", player.global_position, null)
	await _secs(0.6)
	_check("killing her completes the apex", apex.is_complete() and not b.alive)
	_check("the zone key is granted", camp.keys.has("jungle"), str(camp.keys))
	_check("the Brood Launcher is unlocked", int(camp.unlocks.get("brood_launcher", 0)) >= 1, str(camp.unlocks))
	_check("she pays 10 cores", camp.cores == cores0 + 10, "%d -> %d" % [cores0, camp.cores])
	var drops := get_tree().get_nodes_in_group("weapon_pickup").filter(func(p): return p.state.get("id", "") == "brood_launcher")
	_check("the Brood Launcher drops as a field pickup", drops.size() == 1)
	_check("fast travel works after the kill", camp.travel_blocked() == "", camp.travel_blocked())
	var d: Dictionary = camp.state_dict()
	var saved: Dictionary = d["zone.jungle"].objectives.get(apex.id, {})
	_check("the save has her dead, the key and the unlock", saved.get("state", "") == "complete" and d.bank["keys"].has("jungle")
		and d.unlocks.has("brood_launcher"))
	# a fresh apex loading that state stays dead (no boss, no fight)
	var spec: Dictionary = arena.apex().duplicate()
	spec["id"] = apex.id
	var a2: Node = ApexScript.new()
	a2.player = player
	add_child(a2)
	a2.setup(spec, arena)
	_check("a fresh apex has a live boss before loading", a2.boss != null and a2.boss.alive)
	a2.load_state(saved)
	await _secs(0.2)
	_check("loaded from the save she stays dead", a2.is_complete() and (a2.boss == null or not is_instance_valid(a2.boss)))
	a2.tick(0.5)
	_check("and walking in doesn't start a fight", not a2.blocks_travel())
	a2.queue_free()
	await _secs(1.0)
	_check("the brood withered with her", get_tree().get_nodes_in_group("enemy").filter(func(e): return e.alive and e.aware).is_empty())


func _sticky() -> void:
	var drops := get_tree().get_nodes_in_group("weapon_pickup").filter(func(p): return p.state.get("id", "") == "brood_launcher")
	if drops.is_empty():
		_check("a Brood Launcher to test", false)
		return
	var drop: Node = drops[0]
	await _teleport(drop.global_position + Vector3(0, 0, 0.5))
	player.combat.take(drop)
	await _secs(0.5)
	var w: Dictionary = player.weapons[player.current]
	_check("picked up, it's in hand: an alien battery weapon", w.id == "brood_launcher" and w.family == "alien" and Weapons.uses_battery(w))
	# a trooper 9 m ahead, standing still
	var e := EnemyScript.new()
	e.setup("trooper", 1)
	e.player = player
	main.world.add_child(e)
	var fwd := -player.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var at: Vector3 = player.global_position + fwd * 9.0
	e.global_position = Vector3(at.x, arena.height_at(at.x, at.z) + 0.1, at.z)
	e.set_physics_process(false)
	await _secs(0.3)
	# aim at its chest: the lob leaves 0.12 rad over the line and drops
	# ~0.7 m over 9 m
	var aim: Vector3 = e.global_position + Vector3.UP * 1.7
	var cam: Camera3D = player.camera
	var to := aim - cam.global_position
	player.rotation.y = atan2(-to.x, -to.z)
	player.head.rotation.x = atan2(to.y, Vector2(to.x, to.z).length()) - atan(0.12)
	await get_tree().physics_frame
	var b0: float = w.battery
	player.combat._fire(w)
	_check("a shot drains the battery", w.battery < b0)
	var found: Array = []   # (lambdas capture locals by value)
	var t := await _until(func():
		for n in main.world.get_children():
			if n is ProjectileScript and n.sticky and n.stuck:
				found.append(n)
				return true
		return false, 2.0)
	_check("the spore sticks to what it hits", t >= 0.0 and not found.is_empty())
	if found.is_empty():
		e.queue_free()
		return
	var spore: Node = found[0]
	var on_enemy: bool = spore._stuck_to == e
	_check("it stuck to the trooper", on_enemy, str(spore._stuck_to))
	var hp0: float = e.health + e.shield
	var rel0: Vector3 = spore.global_position - e.global_position
	e.global_position += Vector3(1.5, 0, 0)
	await _secs(0.2)
	_check("it rides along when the enemy moves", on_enemy and (spore.global_position - e.global_position).distance_to(rel0) < 0.05)
	var ref: WeakRef = weakref(spore)
	var alive_t := await _until(func(): return ref.get_ref() == null, 2.5)
	_check("it bursts about 1.5 s after landing", alive_t > 0.9 and alive_t < 1.6, "%.2f s after the check" % alive_t)
	_check("the burst hurts the enemy", not e.alive or e.health + e.shield < hp0, "%.0f -> %.0f" % [hp0, e.health + e.shield])
	if is_instance_valid(e):
		e.queue_free()
