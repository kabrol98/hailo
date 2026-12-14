extends Node
## World events test (design doc "World events", "Blight", "Biome hazards"):
## the First Night, counterattacks (defended, undefended, an outpost falling
## and being retaken), pod drops, patrols at dawn, the night hunt, waiting at
## an outpost, blight and its shield bonus, spore fog, and all of it through a
## save and load. Runs in the jungle zone just before the first dusk:
##   godot --headless --fixed-fps 60 -- --test=eventtest --zone=jungle --at=landing --clock=0.495
## Prints PASS / FAIL per check, then "EVENTTEST DONE: N failure(s)".
##
## The director's squads are off and the random rolls are zeroed; the test
## starts each event itself and kills scripted.

const EnemyScript = preload("res://scripts/enemy.gd")
const Clock = preload("res://scripts/campaign/clock.gd")
const Save = preload("res://scripts/campaign/save.gd")
const CampaignScript = preload("res://scripts/campaign/campaign.gd")
const Difficulty = preload("res://scripts/difficulty.gd")
const SaveTest = preload("res://tests/savetest.gd")

var main: Node
var fails := 0
var player: Node3D
var arena: Node
var camp: Node
var ev: Node
var spawned: Array = []
var _cleared := 0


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


func _ground(p: Vector3) -> Vector3:
	return Vector3(p.x, arena.height_at(p.x, p.z), p.z)


func _teleport(p: Vector3) -> void:
	player.global_position = _ground(p) + Vector3.UP * 0.5
	player.velocity = Vector3.ZERO
	await _secs(0.3)


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _kill_all(list: Array) -> void:
	for e in list.duplicate():
		if is_instance_valid(e) and e.alive:
			e.take_damage(1e6, "ballistic", player.global_position, null)


func _spawn(type: String, pos: Vector3) -> Node:
	var e := EnemyScript.new()
	e.setup(type, 1)
	e.player = player
	e.aware = true
	e.post = _ground(pos)
	e.leash_home = e.post
	e.awareness = "guard"
	main.world.add_child(e)
	e.global_position = e.post + Vector3.UP * 0.3
	spawned.append(e)
	return e


func _clear() -> void:
	for e in spawned:
		if is_instance_valid(e):
			e.remove_from_group("enemy")
			e.queue_free()
	spawned.clear()


## Run the clock into `phase`: set it a moment before the phase starts and
## let it tick over.
func _cross(phase: String) -> void:
	var start := 1.0
	for ph in Clock.PHASES:
		if ph[1] == phase and float(ph[0]) > 0.0:
			start = float(ph[0])
	camp.clock.speed = 1.0
	camp.clock.set_time(start - 0.0004)
	await _until(func(): return camp.clock.phase == phase, 5.0)
	await _secs(0.6)


func _run() -> void:
	arena = main.arena
	player = main.player
	camp = main.campaign
	_check("a campaign zone is loaded", camp != null and camp.get("events") != null)
	if fails > 0:
		main.test_finished(fails)
		return
	ev = camp.events
	camp.director.disable()
	ev.force = true
	ev.ca_chance = 0.0
	ev.pod_chance = 0.0
	ev.hunt_chance = 0.0
	Save.path = "user://eventtest.cfg"
	Save.delete()
	Difficulty.level = "normal"
	main.start_game()
	player.godmode = true
	for m in arena.nav_maps:
		while NavigationServer3D.map_get_iteration_id(m.map) == 0:
			await get_tree().physics_frame
	main.waves.wave_cleared.connect(func(_n): _cleared += 1)
	await _secs(1.0)
	await _first_night()
	await _counterattack()
	await _blight()
	await _undefended()
	await _pods()
	await _patrols()
	await _hunt()
	await _wait()
	await _fog()
	await _save_load()
	Save.delete()
	print("EVENTTEST DONE: %d failure(s)" % fails)
	main.test_finished(fails)


func _first_night() -> void:
	_check("no First Night before the first dusk", ev.first_night == "" and camp.clock.phase == "day",
		"%s %s" % [ev.first_night, camp.clock.phase])
	var t := await _until(func(): return camp.clock.phase == "dusk", 40.0)
	await _secs(0.6)
	_check("the first dusk (--clock) brings the First Night", t >= 0.0 and ev.first_night == "pending", ev.first_night)
	_check("optional marker has no countdown", ev.alerts().any(func(a): return a.kind == "defense" and not a.pulse))
	_check("waiting is available while pending", ev.wait_blocked() == "")
	var cores0: int = camp.cores
	_check("cannot volunteer remotely", not ev.accept_first_night())
	await _teleport(ev.fn_center() + Vector3(0, 0, 7))
	await _secs(7.0)
	_check("entering or respawning in the courtyard never starts it", ev.first_night == "pending" and ev.raid == null)
	_check("volunteer for an open defense", ev.accept_first_night() and not ev.accept_first_night()
		and ev.raid.training and not main.waves.auto_start)
	_check("fast travel is blocked while it runs", camp.travel_blocked() != "", camp.travel_blocked())
	player.godmode = false
	player.take_damage(1e6, "ballistic", player.global_position + Vector3.FORWARD)
	await _secs(0.5)
	main.restart()
	await _secs(1.0)
	player.godmode = true
	await _teleport(ev.fn_center() + Vector3(0, 0, 7))
	_check("death ends the offer without penalty or automatic restart", ev.first_night == "done" and ev.raid == null
		and ev.fails.is_empty() and not ev.accept_first_night())
	ev.first_night = "pending"
	_check("a voluntary retreat is safe", ev.accept_first_night())
	await _teleport(camp.outpost("landing").at)
	await _secs(0.6)
	_check("leaving hands off to the garrison", ev.first_night == "done" and ev.raid == null and camp.cores == cores0)
	await _teleport(ev.fn_center())
	ev.first_night = "pending"
	_check("fresh defense starts with preparation time", ev.accept_first_night() and ev.raid.prep >= 7.9)
	if ev.raid == null:
		return
	t = await _until(func(): return ev.raid.party.spawned, 12.0)
	_check("scouts approach together without a wave director", t > 7.0 and ev.raid.party.size() == 3 and not main.waves.in_wave)
	_kill_all(ev.raid.party.members)
	await _secs(0.7)
	_check("scouts stopped, garrison pays", ev.first_night == "done" and _cleared == 0 and camp.cores == cores0 + ev.FN_CORES)
	await _secs(3.0)
	_check("the director releases travel", ev.raid == null and camp.travel_blocked() == "")
	await _cross("day")   # past midnight: a new day
	await _cross("dusk")
	_check("the First Night doesn't come again", ev.first_night == "done" and ev.raid == null and camp.clock.day == 1)


func _counterattack() -> void:
	ev.ca_chance = 1.0
	await _cross("night")
	ev.ca_chance = 0.0
	_check("a night sends a raiding party from a live hive", ev.raid != null and ev.raid.source != "" and ev.raid.route.size() > 1)
	if ev.raid == null:
		return
	var r = ev.raid
	var op: Dictionary = camp.outpost(r.outpost)
	_check("the compass marks the raiders", ev.alerts().any(func(a): return a.kind == "alert" and _flat(a.at, r.front) < 0.1))
	_check("deliberate holdouts pause the raid", (func():
		var prep: float = r.prep
		main.waves.auto_start = true
		ev._tick_raid(2.0)
		main.waves.auto_start = false
		return r.paused and r.prep == prep).call())
	await _teleport(op.at + Vector3(4, 0, 4))
	_check("the bot can defend a nearby base", ev.drive_bot(player) and _flat(player.bot_goal, op.at) < 0.1)
	var cores0: int = camp.cores
	var salvage0: int = camp.salvage_carried + camp.salvage_banked
	var t := await _until(func(): return r.party.spawned, 18.0)
	_check("one squad deploys with no waves or barrier", t >= 0.0 and r.party.size() == 5 and not main.waves.auto_start)
	t = await _until(func(): return _flat(r.front, r.origin) > 10.0, 20.0)
	_check("attackers physically leave their staging point", t >= 0.0 and r.front.distance_to(op.at) > 14.0)
	# A save mid-march must not resurrect a casualty or send the column
	# back to the hive. A real ConfigFile round trip is checked below.
	_kill_all([r.party.members.front()])
	var march: Dictionary = r.save_state()
	ev._disband()
	ev._resume_raid = march
	ev._tick_raid(0.0)
	r = ev.raid
	var same_positions := true
	for e in r.party.members:
		var slot: int = e.get_meta(&"spec").i
		same_positions = same_positions and _flat(e.global_position, march.positions[slot]) < 0.1
	_check("resuming a march preserves losses and location", r.party.size() == 4 and same_positions and r.prep == 0.0)
	_kill_all(r.party.members.slice(0, r.party.size() - 2))
	await _secs(0.7)
	_check("garrison finishes two survivors after interception and pays", ev.raid == null and camp.cores == cores0 + ev.CA_CORES
		and camp.salvage_carried + camp.salvage_banked >= salvage0 + ev.CA_SALVAGE and _cleared == 0)
	await _secs(3.0)
	# No teleporting this party. From the opposite end of the zone,
	# check that the attack really reaches the outpost and can take it.
	await _teleport(camp.outpost("landing").at)
	_check("a new party can stage at the crash hive", ev.start_counterattack("home"))
	t = await _until(func(): return ev.raid == null or ev.raid.pressure > 0.0, 200.0)
	_check("an unattended raid reaches and contests the base", t > 15.0 and ev.raid != null and ev.raid.inside >= 3)
	t = await _until(func(): return ev.raid == null, 60.0)
	_check("holding the perimeter resolves a raid offscreen", t >= 0.0 and ev.fails.get("home", 0) == 1)
	ev._disband()


## A blight pocket by id (pockets are kept in zone order).
func _pk(b: Node, id: String) -> Dictionary:
	for pk in b.pockets:
		if pk.id == id:
			return pk
	return {}


func _blight() -> void:
	var b: Node = camp.blight
	_check("four blight pockets, all at 100% at first landing", b.pockets.size() == 4
		and b.pockets.all(func(pk): return float(pk.level) == 1.0) and absf(b.zone_level() - 1.0) < 0.001)
	_check("home's ground isn't blighted", b.level_at(Vector3(0, 0, 10)) == 0.0)
	var crash := Vector3(118, 0, 150)
	var temple: Vector3 = Vector3(-100, 0, -80)
	var e_c := _spawn("trooper", crash)
	var e_t := _spawn("trooper", temple)
	var e_h := _spawn("trooper", Vector3(6, 0, 24))
	await _secs(1.0)
	_check("inside blight Thorn shields recharge 25% faster (only there)",
		e_c.shield_boost == 1.25 and e_t.shield_boost == 1.25 and e_h.shield_boost == 1.0,
		"%.2f %.2f %.2f" % [e_c.shield_boost, e_t.shield_boost, e_h.shield_boost])
	for e in [e_c, e_h]:
		e.shield = 0.0
		e.shield_delay = 0.0
	await _secs(0.5)
	var ratio: float = e_c.shield / maxf(e_h.shield, 0.01)
	_check("and they do", absf(ratio - 1.25) < 0.08 or e_c.shield >= e_c.max_shield, "%.1f vs %.1f" % [e_c.shield, e_h.shield])
	var hive: Node = camp.by_id["jungle.hive.crash"]
	hive.complete()
	await _secs(1.0)
	_check("clearing a hive starts its pocket's blight receding", float(_pk(b, "crash").level) < 1.0 and float(_pk(b, "crash").level) > 0.0)
	await _secs(5.0)
	_check("in 5 s it's gone, and only there", float(_pk(b, "crash").level) == 0.0 and float(_pk(b, "temple").level) == 1.0,
		"%.2f %.2f" % [_pk(b, "temple").level, _pk(b, "crash").level])
	_check("the shield bonus goes with it", e_c.shield_boost == 1.0 and e_t.shield_boost == 1.25)
	_check("its veins fade out", _pk(b, "crash").mesh == null or not _pk(b, "crash").mesh.visible)
	_clear()


func _undefended() -> void:
	var id := "jungle.hive.crash"
	var op: Dictionary = camp.outpost(id)
	_check("the cleared hive's outpost is held", op.captured)
	await _teleport(op.at)
	camp.salvage_banked += ev.RESERVE_COST
	var before: int = camp.salvage_banked
	_check("one reserve per outpost", ev.reinforce(id) and not ev.reinforce(id) and camp.salvage_banked == before - ev.RESERVE_COST
		and ev.save_state().reserves.has(id))
	await _teleport(camp.outpost("landing").at)
	await _fail_ca(id)
	_check("the reserve absorbs exactly one missed defense", not ev.reserves.has(id) and op.captured and not ev.fails.has(id))
	await _teleport(camp.outpost("landing").at)
	_check("Normal: outposts fall after 2 failed counterattacks", int(Difficulty.campaign("fall_after")) == 2)
	await _fail_ca(id)
	_check("undefended once: it holds", op.captured and int(ev.fails.get(id, 0)) == 1)
	await _fail_ca(id)
	_check("undefended twice: it falls", not op.captured and ev.fallen.has(id))
	_check("a fallen outpost has no fast travel", not camp.travel_points().any(func(p): return p.id == id))
	var caches: Array = get_tree().get_nodes_in_group("ammo_cache").filter(func(c): return _flat(c.global_position, op.at) < 8.0)
	_check("nor its cache", not caches.is_empty() and caches.all(func(c): return not c.visible and c.process_mode == Node.PROCESS_MODE_DISABLED))
	_check("a Thorn squad holds it", camp.director.by_id.has("event.hold." + id) and ev.fallen[id].size() == 4)
	_check("its alert is on the compass", ev.alerts().any(func(a): return a.kind == "fallen"))
	await _teleport(op.at + Vector3(0, 0, 30))
	var sq = ev.fallen[id]
	sq.spawn(main.world, player, arena)
	await _secs(0.5)
	var cores0: int = camp.cores
	_kill_all(sq.members)
	await _until(func(): return op.captured, 3.0)
	_check("clearing its squad retakes it", op.captured and not ev.fallen.has(id) and camp.travel_points().any(func(p): return p.id == id)
		and not camp.director.by_id.has("event.hold." + id) and camp.cores == cores0 + ev.RETAKE_CORES)
	_check("with its cache back", caches.all(func(c): return c.visible and c.process_mode == Node.PROCESS_MODE_INHERIT and c.refills > 0))
	Difficulty.level = "easy"
	await _teleport(camp.outpost("landing").at)
	for i in 3:
		await _fail_ca(id)
	_check("on Easy outposts never fall", op.captured and int(ev.fails.get(id, 0)) == 3)
	Difficulty.level = "normal"
	ev.fails.clear()
	await _teleport(camp.outpost("home").at + Vector3(0, 0, 25))
	for i in 2:
		await _fail_ca("landing")
	_check("the zone's own outposts (home, landing) never fall", camp.outpost("landing").captured)
	ev.fails.clear()


func _fail_ca(id: String) -> void:
	ev.start_counterattack(id)
	ev.raid.prep = 0.0
	ev._tick_raid(0.5)
	for e in ev.raid.party.members:
		e.global_position = e.post
	ev._tick_raid(1.0)
	_check("a breach takes sustained occupation", ev.raid != null and ev.raid.pressure > 0.0)
	ev._tick_raid(45.0)


func _pods() -> void:
	await _teleport(camp.outpost("landing").at + Vector3(0, 0, -8))
	player.rotation.y = 0.0   # facing north
	_check("a pod drop finds a spot", ev.drop_pod())
	if ev.pods.is_empty():
		return
	var pod: Dictionary = ev.pods[0]
	var t := await _until(func(): return pod.node != null, 6.0)
	_check("it streaks down and lands", t > 1.0)
	var maps: Array = arena.nav_maps
	var map: RID = maps[maps.size() - 1].map
	var q := NavigationServer3D.map_get_closest_point(map, pod.at)
	var path := NavigationServer3D.map_get_path(map, NavigationServer3D.map_get_closest_point(map, player.global_position), q, true)
	var d: float = _flat(player.global_position, pod.at)
	_check("on the navmesh, reachable, in sight range", _flat(q, pod.at) < 1.5 and not path.is_empty()
		and _flat(path[path.size() - 1], q) < 2.0 and d > 40.0 and d < 115.0, "%s, %.0f m" % [pod.at, d])
	_check("on the compass with its timer", ev.alerts().any(func(a): return a.kind == "pod" and a.pulse))
	var cores0: int = camp.cores
	pod.node.take_damage(1e6, "explosive", player.global_position, null)
	await _secs(0.3)
	_check("destroyed within 5 min it pays cores", ev.pods.is_empty() and camp.cores == cores0 + ev.POD_CORES)
	# one left alone until dawn
	var spot := _ground(camp.outpost("landing").at + Vector3(40, 0, -30))
	ev.drop_pod(spot)
	await _until(func(): return not ev.pods.is_empty() and ev.pods[0].node != null, 6.0)
	await _cross("dawn")
	_check("left until dawn it grows into a small hive", ev.pods.is_empty() and ev.grown.size() == 1
		and camp.director.by_id.has(ev.grown[0].id) and ev.grown[0].heart != null)
	if ev.grown.is_empty():
		return
	var g: Dictionary = ev.grown[0]
	await _teleport(g.at + Vector3(0, 0, 20))
	g.squad.spawn(main.world, player, arena)
	await _secs(0.5)
	cores0 = camp.cores
	_kill_all(g.squad.members)
	g.heart.take_damage(1e6, "explosive", player.global_position, null)
	await _until(func(): return ev.grown.is_empty(), 3.0)
	_check("burning it out pays", ev.grown.is_empty() and camp.cores == cores0 + ev.GROWN_CORES
		and not camp.director.by_id.has(g.id))


func _patrols() -> void:
	var sq = camp.director.by_id["creek_patrol"]
	var owned = camp.director.by_id["hive_patrol"]
	sq.roster.remove_at(0)
	sq.roster.remove_at(0)
	owned.roster.remove_at(0)
	camp.flags["capstones"] = {"desert": 3}
	await _cross("dawn")
	_check("adaptation: a tier-3 capstone raises new Thorn to threat 2", ev.adaptation() == 2 and ev.threat() == 2)
	_check("patrols come back to strength at dawn", sq.size() == sq.original.size(), "%d/%d" % [sq.size(), sq.original.size()])
	_check("at the current threat", sq.tier == 2)
	_check("a hive's own patrol doesn't", owned.size() == owned.original.size() - 1)
	camp.flags.erase("capstones")
	owned.restore()


func _hunt() -> void:
	await _teleport(camp.outpost("landing").at)
	_check("a night hunt circles an outpost", ev.start_hunt("home") and ev.hunt.squad.size() >= 2 and ev.hunt.squad.size() <= 3)
	if ev.hunt.is_empty():
		return
	var sq = ev.hunt.squad
	_check("on a route round it", sq.original.all(func(m): return (m.route as Array).size() >= 3 and m.has("elite")))
	await _teleport(camp.outpost("home").at + Vector3(0, 0, 10))
	sq.spawn(main.world, player, arena)
	await _secs(1.0)
	var e = sq.members[0]
	if e.has_method("make_elite"):
		_check("its members are elites", str(e.get("elite")) not in ["", "<null>"], str(e.get("elite")))
	var cores0: int = camp.cores
	_kill_all(sq.members)
	await _until(func(): return ev.hunt.is_empty(), 3.0)
	_check("wiping it out pays cores", ev.hunt.is_empty() and camp.cores == cores0 + ev.HUNT_CORES)
	# a splitter elite (the hunt's stalker rolls one some runs) leaves three
	# squadless minions fighting by home, which would block _wait()
	_kill_all(get_tree().get_nodes_in_group("enemy").filter(func(e): return e.alive and e.minion))
	await _secs(0.3)


func _wait() -> void:
	await _teleport(camp.outpost("home").at)
	await _secs(0.6)
	# a patrol back on its route at dawn may have found the player at home;
	# this checks waiting, not that fight
	var near := []
	for e in get_tree().get_nodes_in_group("enemy"):
		if e.alive and ((not e.aware) or e.awareness == "combat") \
				and (e as Node3D).global_position.distance_to(player.global_position) < camp.TRAVEL_SAFE + 10.0:
			near.append(e)
	_kill_all(near)
	await _secs(0.3)
	camp.clock.set_time(0.2)
	_check("waiting is allowed at an outpost", camp.wait_blocked() == "", camp.wait_blocked())
	var day0: int = camp.clock.day
	_check("wait until night", camp.wait_until("night") and camp.clock.phase == "night" and absf(camp.clock.t - 0.6) < 0.001)
	_check("wait until dawn", camp.wait_until("dawn") and camp.clock.phase == "dawn")
	_check("wait until dusk (past midnight)", camp.wait_until("dusk") and camp.clock.phase == "dusk" and camp.clock.day == day0 + 1)
	ev.start_counterattack("landing")
	_check("blocked while a counterattack is pending", not camp.wait_until("night") and camp.clock.phase == "dusk")
	ev._disband()
	# a pod on the ground grows when a wait passes dawn
	ev.drop_pod(_ground(camp.outpost("home").at + Vector3(45, 0, 30)))
	await _until(func(): return not ev.pods.is_empty() and ev.pods[0].node != null, 6.0)
	_check("a wait past dawn grows pods", camp.wait_until("day") and ev.pods.is_empty() and ev.grown.size() == 1)
	for g in ev.grown.duplicate():
		ev._remove_squad(g.squad)
		if g.heart != null:
			g.heart.queue_free()
	ev.grown.clear()
	await _teleport(Vector3(40, 0, 40))
	_check("only at an outpost", not camp.wait_until("night") and camp.wait_blocked() == "Only at an outpost")


func _fog() -> void:
	camp.clock.set_time(0.2)   # by day (night shortens sight on its own)
	var hz: Node = camp.hazards
	var pt: Dictionary = hz.patches[0]
	var inside: Vector3 = pt.at + Vector3.UP * 0.5
	var out := _ground(pt.at + Vector3(pt.r + 12.0, 0, 0))
	_check("spore fog lies in the low ground", hz.patches.size() >= 5 and hz.in_fog(inside) and not hz.in_fog(out)
		and not hz.in_fog(inside + Vector3.UP * 4.0))
	await _teleport(out + Vector3(0, 0, 30))
	var e := _spawn("trooper", pt.at)
	await _secs(1.0)
	_check("an enemy in the fog sees half as far", e.sight_mult == 0.5 and absf(e.sight_range() - EnemyScript.SIGHT * 0.5) < 0.01,
		"%.1f m" % e.sight_range())
	e.global_position = out + Vector3.UP * 0.3
	e.post = out
	await _teleport(pt.at)
	await _secs(1.0)
	_check("so does one looking at a player in it", e.sight_mult == 0.5)
	await _teleport(out + Vector3(0, 0, 10))
	await _secs(1.0)
	_check("out of the fog, full sight", e.sight_mult == 1.0 and absf(e.sight_range() - EnemyScript.SIGHT) < 0.01)
	_clear()


## A second campaign controller that loads the current save file (savetest).
func _load_copy() -> Node:
	var c := CampaignScript.new()
	c.main = main
	c.arena = main.arena
	c.player = main.player
	c.waves = main.waves
	main.world.add_child(c)
	c.setup()
	c.director.disable()
	return c


func _save_load() -> void:
	# a bit of everything in flight
	await _teleport(camp.outpost("landing").at)
	ev.start_counterattack("landing")
	ev.raid.prep = 10.0
	ev.fails["home"] = 1
	ev._fall("jungle.hive.crash")
	ev.fallen["jungle.hive.crash"].roster.remove_at(0)
	ev.drop_pod(_ground(camp.outpost("landing").at + Vector3(-40, 0, -30)))
	await _until(func(): return not ev.pods.is_empty() and ev.pods[0].node != null, 6.0)
	ev.pods[0].node.take_damage(60.0, "ballistic", player.global_position, null)
	ev.pods[0].age = 77.0
	var g: Dictionary = ev._add_grown(_ground(Vector3(-30, 0, 120)), -1.0, null, "")
	g.squad.roster.remove_at(1)
	ev.start_hunt("home")
	camp.blight.reduce("temple", 0.2)
	await _secs(1.5)
	var d1: Dictionary = camp.state_dict()
	_check("the save writes", Save.write(d1))
	var c2 := _load_copy()
	var d3: Dictionary = c2.state_dict()
	var z1: Dictionary = d1["zone.jungle"]
	var z3: Dictionary = d3["zone.jungle"]
	var diff: String = SaveTest.same(z1.events, z3.events, "events")
	_check("events load back as saved", diff == "", diff)
	diff = SaveTest.same(z1.blight, z3.blight, "blight")
	_check("blight loads back as saved", diff == "" and absf(float(z3.blight.temple) - 0.8) < 0.001, diff)
	# (only the events' own: a hive cleared in play keeps its garrison's
	# roster until a load clears it, which isn't this test's business)
	var ev1 := {}
	var ev3 := {}
	for k in z1.squads:
		if str(k).begins_with("event."):
			ev1[k] = z1.squads[k]
	for k in z3.squads:
		if str(k).begins_with("event."):
			ev3[k] = z3.squads[k]
	diff = SaveTest.same(ev1, ev3, "squads")
	_check("there are three", ev1.size() == 3, str(ev1.keys()))
	_check("the events' squads load back (holding, grown hive, hunt)", diff == "", diff)
	var e2: Node = c2.events
	_check("loaded: First Night done", e2.first_night == "done")
	e2._tick_raid(0.0)
	_check("loaded: the same raiding party and mobilization", e2.raid != null and e2.raid.outpost == "landing"
		and absf(e2.raid.prep - float(z1.events.counterattack.prep)) < 0.01 and e2.raid.count == ev.raid.count)
	_check("loaded: the fallen outpost", not c2.outpost("jungle.hive.crash").captured and e2.fallen.has("jungle.hive.crash")
		and e2.fallen["jungle.hive.crash"].size() == 3)
	_check("loaded: the pod, its damage and age", e2.pods.size() == 1 and e2.pods[0].node != null
		and absf(e2.pods[0].node.health - (e2.pods[0].node.max_health - 60.0)) < 0.5 and absf(float(e2.pods[0].age) - float(ev.pods[0].age)) < 1.0)
	_check("loaded: the grown hive", e2.grown.size() == 1 and e2.grown[0].squad.size() == 2 and e2.grown[0].heart != null)
	_check("loaded: the hunt", not e2.hunt.is_empty() and e2.hunt.squad.size() == ev.hunt.squad.size())
	_check("loaded: the crash pocket stays clean", float(_pk(c2.blight, "crash").level) == 0.0)
	# and the First Night doesn't come back at the loaded campaign's next dusk
	e2.force = true
	e2._disband()
	c2.clock.set_time(0.4996)
	await _until(func(): return c2.clock.phase == "dusk", 5.0)
	await _secs(0.6)
	_check("not again after a load", c2.clock.phase == "dusk" and e2.first_night == "done" and e2.raid == null)
	c2.queue_free()
	await _secs(0.2)
