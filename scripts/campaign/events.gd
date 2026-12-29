extends Node
## World events (design doc "World events", "Respawning", "Adaptation"): the
## dynamic fights in a zone, driven by the clock's phases (clock.gd's
## phase_changed). campaign.gd owns one per zone.
##
## - First Night is a voluntary introduction at the outpost terminal.
## - Raids march from live hives to outposts. Intercept them along the
##   route or break their occupation. A failed defense uses a reserve,
##   damages the outpost or costs control until the player retakes it.
## - Pod drop: by day or night a seed pod streaks down somewhere reachable on
##   the navmesh, in front of the player. Destroyed within POD_WINDOW s it
##   pays cores; left until dawn it grows into a small hive with a squad.
## - Night hunt: some nights a pack of 2 or 3 elites patrols a loop around a
##   captured outpost. Optional; wiping it out pays cores. Gone at dawn.
## - Patrols: at each dawn, the zone's patrol squads (members with routes, no
##   owning objective) come back to full strength at the current threat.
## - Threat (design doc "Threat level", "Adaptation"): the zone tier, raised to
##   (highest captured capstone tier - 1) for what spawns from now on. The
##   capstones are data: campaign.flags.capstones = {zone id: tier}.
##   --threat=<n> overrides it.
##
## Random events only roll while the director runs (tests that switch it off
## set `force`). --event-odds=<0..1> sets every roll's chance and
## --no-first-night skips the First Night (bot runs through a night).
## `skipping` is set while campaign.wait_until() steps the clock: the skipped
## phases grow pods and bring patrols back, but roll nothing new. All state
## saves under zone.<id>.events.

const Raid = preload("res://scripts/campaign/raid.gd")
const LongPath = preload("res://scripts/long_path.gd")
const SquadScript = preload("res://scripts/campaign/squad.gd")
const EnemyScript = preload("res://scripts/enemy.gd")
const HivePart = preload("res://scripts/campaign/hive_part.gd")
const Difficulty = preload("res://scripts/difficulty.gd")
const Effects = preload("res://scripts/effects.gd")
const Sfx = preload("res://scripts/sfx.gd")
const Shot = preload("res://scripts/thorn/shot.gd")

const TICK := 0.5
const LEAVE_R := 90.0
const CA_SALVAGE := 200
const CA_CORES := 2
const RETAKE_SALVAGE := 100
const RETAKE_CORES := 1
const FN_SALVAGE := 300
const FN_CORES := 2
const RESERVE_COST := 150
const POD_WINDOW := 300.0
const POD_HP := 300.0
const POD_CORES := 2
const POD_LATE_SALVAGE := 25
const POD_MAX := 2
const POD_CHANCE := 0.5
const POD_FALL := 2.5
const GROWN_HP := 450.0
const GROWN_RADIUS := 1.2
const GROWN_SALVAGE := 150
const GROWN_CORES := 2
const HUNT_CHANCE := 0.5
const HUNT_CORES := 3
const HUNT_R := 28.0
## The bot goes to defend an event this close; further out it carries on.
const BOT_NEAR := 150.0
## Elite modifiers (enemy.make_elite) a night hunter can carry, by type.
const ELITE_MODS := {"trooper": ["regenerating", "warden", "reflective", "volatile"],
	"stalker": ["splitter", "cloaked", "volatile"]}

var campaign: Node
var main: Node
var arena: Node
var player: Node3D
var clock: Node
var director: Node
var waves: Node
## The zone script's world_events().
var cfg: Dictionary = {}
var rng := RandomNumberGenerator.new()
## Roll random events even with the director off (tests).
var force := false
## campaign.wait_until() is stepping the clock.
var skipping := false
## Tests: fixed chances instead of the difficulty's / the defaults (< 0: off).
var ca_chance := -1.0
var pod_chance := POD_CHANCE
var hunt_chance := HUNT_CHANCE

## "" (not yet), "pending", "running", "done"
var first_night := ""
var fn_day := -1
var raid: Raid
var _resume_raid: Dictionary = {}
var last_target := ""
## outpost id -> failed counterattacks since it was last held
var fails: Dictionary = {}
## One local reserve absorbs the next failed defense.
var reserves: Dictionary = {}
## outpost id -> the squad holding it
var fallen: Dictionary = {}
## [{at, age, node (HivePart or null while falling)}]
var pods: Array = []
## [{id, at, heart (HivePart or null), squad}]
var grown: Array = []
## Saved hives awaiting the two navigation maps used to place the guards.
var _resume_grown: Array = []
## {outpost, at, squad, members (specs), ending}
var hunt: Dictionary = {}
var last_patrol_day := -1
var threat_override := 0
## Seconds until each scheduled pod drop.
var _pod_due: Array = []
var _pending_patrols: Array = []
var _serial := 0
var _t := 0.0
var _no_first_night := false


func setup() -> void:
	main = campaign.main
	arena = campaign.arena
	player = campaign.player
	clock = campaign.clock
	director = campaign.director
	waves = campaign.waves
	rng.seed = randi()   # from the global RNG, so --seed=N replays the events too
	if arena.has_method("world_events"):
		cfg = arena.world_events()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--threat="):
			threat_override = int(a.get_slice("=", 1))
		elif a.begins_with("--event-odds="):
			# tests: every random roll (counterattack, pod, hunt) at these odds
			var o := clampf(float(a.get_slice("=", 1)), 0.0, 1.0)
			ca_chance = o
			pod_chance = o
			hunt_chance = o
		elif a == "--no-first-night":
			_no_first_night = true
	clock.phase_changed.connect(_on_phase)
	player.died.connect(_on_player_died)


func _live() -> bool:
	return force or director.enabled


func _alive() -> bool:
	return player != null and is_instance_valid(player) and player.is_alive()


# ---------------------------------------------------------------- threat

## Threat for what spawns now: the zone tier (+ `offset`), raised by
## adaptation, capped at 6 (design doc "Threat level").
func threat(offset := 0) -> int:
	if threat_override > 0:
		return clampi(threat_override, 1, 6)
	return clampi(maxi(int(campaign.tier) + offset, adaptation()), 1, 6)


## Highest captured capstone tier - 1 (0 until a capstone is captured).
func adaptation() -> int:
	var caps = campaign.flags.get("capstones", {})
	var best := 0
	if caps is Dictionary:
		for z in caps:
			best = maxi(best, int(caps[z]))
	return maxi(best - 1, 0)


# ---------------------------------------------------------------- phases

func _on_phase(ph: String) -> void:
	if not _live():
		return
	match ph:
		"dusk":
			if first_night == "":
				start_first_night()
		"night":
			if first_night == "" and cfg.has("first_night"):
				start_first_night()
			elif not skipping and fn_day != clock.day and not occupied():
				_roll_counterattack()
				if raid == null:
					_roll_hunt()
			if not skipping:
				_schedule_pod()
		"dawn":
			_dawn()
		"day":
			if not skipping:
				_schedule_pod()


func _dawn() -> void:
	if first_night == "pending":
		first_night = "done"
		print("EVENT first night missed")
		_banner("FIRST LIGHT", "The Thorn pulled back from %s" % first_night_base(), 4.0)
	for pod in pods.duplicate():
		_grow(pod)
	respawn_patrols()
	if not hunt.is_empty():
		hunt["ending"] = true


func _physics_process(delta: float) -> void:
	_t -= delta
	if _t > 0.0:
		return
	_t = TICK
	if not director.nav_ready:
		return
	_restore_grown()
	_tick_pods(TICK)
	_tick_raid(TICK)
	if first_night == "running" and _alive() and _flat(player.global_position, fn_center()) > LEAVE_R:
		_stand_down()
	_tick_fallen()
	_tick_grown()
	_tick_hunt()
	for sq in _pending_patrols.duplicate():
		if not sq.spawned:
			sq.restore()
			_pending_patrols.erase(sq)


# ---------------------------------------------------------------- first night

func start_first_night() -> bool:
	if first_night != "" or not cfg.has("first_night"):
		return false
	first_night = "pending"
	fn_day = clock.day
	print("EVENT first night pending at %s" % cfg.first_night.get("outpost", "?"))
	_banner(str(cfg.first_night.get("title", "First Night")).to_upper(),
		"Optional · Volunteer at %s terminal before dawn · No penalty for skipping" % first_night_base(), 8.0)
	return true


func first_night_base() -> String:
	if not cfg.has("first_night"):
		return "the outpost"
	var op: Dictionary = campaign.outpost(str(cfg.first_night.get("outpost", "")))
	return str(op.get("name", "the outpost"))


func fn_center() -> Vector3:
	var c: Vector3 = cfg.first_night.center
	return Vector3(c.x, arena.floor_at(c), c.z)


func _routes_ready() -> bool:
	# Director readiness covers the world map. The separate enemy maps
	# can still be synchronizing on the first frame after loading.
	for nav in arena.nav_maps:
		if NavigationServer3D.map_get_iteration_id(nav.map) == 0 or \
				NavigationServer3D.map_get_closest_point(nav.map, Vector3(10, 0, 10)) == Vector3.ZERO:
			return false
	return not arena.nav_maps.is_empty()


func can_volunteer() -> bool:
	if first_night != "pending" or not _routes_ready() or not _alive() or occupied() or raid != null:
		return false
	var op: Dictionary = campaign.outpost(str(cfg.first_night.outpost))
	return not op.is_empty() and _flat(player.global_position, op.at) <= 12.0


func _stand_down() -> void:
	first_night = "done"
	_disband()
	_banner("FIRST NIGHT", "Garrison took over · No outposts lost", 4.0)
	if _alive():
		campaign.save()


func accept_first_night() -> bool:
	if not can_volunteer():
		return false
	var op: Dictionary = campaign.outpost(cfg.first_night.outpost)
	if not _mobilize(op, true):
		return false
	first_night = "running"
	_banner("FIRST NIGHT", "Intercept the scouts · Leave to withdraw", 4.0)
	print("EVENT first night started")
	return true


# ---------------------------------------------------------------- counterattacks

## A hive stays active after disengaging, so only protect nearby fights.
func occupied() -> bool:
	if waves.in_wave or waves.auto_start:
		return true
	for o in campaign.objectives:
		if o.state == "active" and o.flat_dist(player.global_position) < o.radius + 40.0:
			return true
	return false


func _source(at: Vector3) -> Node:
	var nearest: Node
	for hive in campaign.hives:
		if not hive.is_complete() and (nearest == null or hive.flat_dist(at) < nearest.flat_dist(at)):
			nearest = hive
	return nearest


func stakes(id: String) -> String:
	var op: Dictionary = campaign.outpost(id)
	var after := int(Difficulty.campaign("fall_after"))
	if not at_risk(op):
		return "Safe if skipped · Reward only"
	if reserves.has(id):
		return "Reserve covers one missed defense"
	if int(fails.get(id, 0)) + 1 >= after:
		return "At risk · Loss cuts travel and resupply"
	return "A lost defense damages the outpost"


func reinforce(id: String) -> bool:
	var op: Dictionary = campaign.outpost(id)
	if not at_risk(op) or not op.captured or reserves.has(id):
		return false
	if campaign.salvage_banked < RESERVE_COST or _flat(player.global_position, op.at) > 12.0:
		return false
	campaign.salvage_banked -= RESERVE_COST
	reserves[id] = true
	campaign.economy_changed.emit()
	campaign.save()
	return true


func _roll_counterattack() -> void:
	if raid != null:
		return
	var chance: float = ca_chance if ca_chance >= 0.0 else float(Difficulty.campaign("counterattack"))
	if ca_chance < 0.0 and not campaign.hives.is_empty():
		var active := 0
		for hive in campaign.hives:
			if not hive.is_complete():
				active += 1
		chance *= float(active) / campaign.hives.size()
	if rng.randf() >= chance:
		return
	var ops: Array = campaign.outposts.filter(func(o): return o.captured and o.id != last_target)
	var frontier := ops.filter(func(o): return can_fall(o))
	if not frontier.is_empty():
		ops = frontier
	if not ops.is_empty():
		start_counterattack(str(ops[rng.randi() % ops.size()].id))


func _mobilize(op: Dictionary, intro: bool, saved: Dictionary = {}) -> bool:
	var column := Raid.new()
	if not column.setup(self, op, _source(op.at), intro, saved):
		return false
	raid = column
	print("RAID %s -> %s  raiders=%d" % [raid.source_name, op.name, raid.count])
	return true


func start_counterattack(id: String) -> bool:
	var op: Dictionary = campaign.outpost(id)
	if op.is_empty() or not op.captured or raid != null or not _resume_raid.is_empty():
		return false
	if not _mobilize(op, false):
		return false
	last_target = id
	_banner("DEFEND " + str(op.name).to_upper(), "Intercept the patrol from %s · %s" % [raid.source_name, stakes(id)], 7.0)
	return true


func _disband() -> void:
	if raid != null:
		raid.party.despawn()
		raid = null


func _tick_raid(dt: float) -> void:
	if not _resume_raid.is_empty():
		if not _routes_ready():
			return
		var op: Dictionary = campaign.outpost(_resume_raid.outpost)
		if op.is_empty() or not op.captured or not _mobilize(op, bool(_resume_raid.get("training", false)), _resume_raid):
			if first_night == "running":
				first_night = "pending"
		_resume_raid = {}
	if raid == null:
		return
	var id: String = raid.outpost
	var intro: bool = raid.training
	var source: Node = campaign.by_id.get(raid.source)
	var outcome := "withdrawn" if source != null and source.is_complete() else raid.advance(self, dt)
	if outcome.is_empty():
		return
	print("RAID %s %s  left=%d" % [id, outcome, raid.party.size()])
	_disband()
	if intro:
		first_night = "done"
		if outcome == "cleared":
			campaign.pay(FN_SALVAGE, FN_CORES, "First Night held")
			print("EVENT first night held")
		else:
			_banner("FIRST NIGHT", "Garrison took over · No penalty", 4.0)
	elif outcome == "overrun":
		_ca_fail(id)
	elif outcome == "withdrawn":
		_banner("RAID ENDED", "The attackers withdrew · Outpost safe", 4.0)
	else:
		fails.erase(id)
		campaign.refresh_outpost(id)
		campaign.pay(CA_SALVAGE, CA_CORES, "Raid repelled")
		_banner("OUTPOST SECURE", "Garrison relieved · Damage repaired", 4.0)
	if _alive():
		campaign.save()


func _ca_fail(id: String) -> void:
	var op: Dictionary = campaign.outpost(id)
	if reserves.has(id):
		reserves.erase(id)
		_banner("GARRISON HELD", "%s · Reserve used" % op.name, 5.0)
		return
	var n := int(fails.get(id, 0)) + 1
	fails[id] = n
	var after := int(Difficulty.campaign("fall_after"))
	print("EVENT counterattack failed %s (%d failed)" % [id, n])
	if can_fall(op) and after > 0 and n >= after:
		_fall(id)
	else:
		campaign.refresh_outpost(id)
		_banner("OUTPOST HELD", "%s · %s" % [op.name, stakes(id)], 5.0)


## Outposts captured from objectives can fall; the zone's own (home, the
## landing zone) are where the player respawns, so they can't.
func can_fall(op: Dictionary) -> bool:
	return not op.is_empty() and str(op.get("from", "")) != ""


## Can a raid still damage or take this outpost? Not where it can't fall, and
## not once the last hive is dead: raids come from living hives.
func at_risk(op: Dictionary) -> bool:
	return can_fall(op) and int(Difficulty.campaign("fall_after")) > 0 \
		and (campaign.hives.is_empty() or campaign.hives.any(func(h): return not h.is_complete()))


func _fall(id: String) -> void:
	var op: Dictionary = campaign.outpost(id)
	op.captured = false
	op["fallen"] = true
	fails.erase(id)
	_set_caches(op.at, false)
	fallen[id] = _hold_squad(id, op.at, null)
	campaign.refresh_outpost(id)
	print("EVENT outpost fell %s" % id)
	_banner("OUTPOST LOST", "The Thorn hold %s: no travel or resupply there until you clear them out" % op.name, 5.0)


## The squad holding a fallen outpost.
func _hold_squad(id: String, at: Vector3, roster) -> RefCounted:
	var types := ["trooper", "stalker", "stalker", "bulwark" if threat() >= 2 else "trooper"]
	var members: Array = []
	for i in types.size():
		var a := TAU * i / types.size() + 0.4
		members.append({"type": types[i], "post": _post_round(at, a), "yaw": -a - PI * 0.5})
	return _add_squad({"id": "event.hold." + id, "home": at, "leash": 35.0, "members": members}, roster)


func _tick_fallen() -> void:
	for id in fallen.keys():
		if fallen[id].size() == 0:
			_restore(id)


func _restore(id: String) -> void:
	_remove_squad(fallen[id])
	fallen.erase(id)
	var op: Dictionary = campaign.outpost(id)
	op.captured = true
	op.erase("fallen")
	campaign._build_outpost(op)
	_set_caches(op.at, true)
	campaign.refresh_outpost(id)   # _build_outpost() returns early once built
	campaign.pay(RETAKE_SALVAGE, RETAKE_CORES, "Outpost retaken")
	print("EVENT outpost restored %s" % id)
	_banner("OUTPOST RETAKEN", str(op.name), 4.0)
	campaign.save()


## A fallen outpost's ammo caches go dark (and come back with it).
func _set_caches(at: Vector3, on: bool) -> void:
	for c in get_tree().get_nodes_in_group("ammo_cache"):
		if _flat((c as Node3D).global_position, at) > 8.0:
			continue
		c.visible = on
		c.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED
		if on:
			c.reset_refills()


func _on_player_died() -> void:
	if first_night == "running":
		_stand_down()


# ---------------------------------------------------------------- pods

func _schedule_pod() -> void:
	if rng.randf() < pod_chance:
		_pod_due.append(rng.randf_range(60.0, 400.0))


func _tick_pods(dt: float) -> void:
	for i in range(_pod_due.size() - 1, -1, -1):
		_pod_due[i] = float(_pod_due[i]) - dt
		if _pod_due[i] <= 0.0:
			if not _alive() or occupied() or raid != null:
				_pod_due[i] = 20.0   # not in the middle of a fight
				continue
			_pod_due.remove_at(i)
			if pods.size() < POD_MAX:
				drop_pod()
	for pod in pods:
		if pod.node != null:
			pod.age = float(pod.age) + dt


## A seed pod streaks down at `at`, or somewhere visible and reachable in
## front of the player. False when there's nowhere to put it.
func drop_pod(at = null) -> bool:
	var spot: Vector3 = at if at is Vector3 else pod_spot()
	if spot == Vector3.INF:
		print("EVENT pod drop: no spot")
		return false
	spot.y = arena.floor_at(spot)
	var pod := {"at": spot, "age": 0.0, "node": null}
	pods.append(pod)
	_streak(spot, func(): _land_pod(pod, -1.0))
	print("EVENT pod drop at %s" % spot.snapped(Vector3.ONE))
	if _alive():
		player.notify("SEED POD INBOUND  ·  destroy it within %d min for Thorn cores" % int(POD_WINDOW / 60.0))
	return true


## A point 45-110 m from the player, ahead of them if possible, on the
## largest enemy's navmesh, reachable from where the player stands and clear
## of objectives and outposts. Vector3.INF if none.
func pod_spot() -> Vector3:
	var maps: Array = arena.nav_maps
	if maps.is_empty() or not _alive():
		return Vector3.INF
	var map: RID = maps[maps.size() - 1].map
	var pp := player.global_position
	var fwd := -player.global_transform.basis.z
	var yaw0 := atan2(fwd.x, fwd.z)
	var from := NavigationServer3D.map_get_closest_point(map, pp)
	for i in 60:
		var spread := 0.9 if i < 30 else PI
		var a := yaw0 + rng.randf_range(-spread, spread)
		var p := pp + Vector3(sin(a), 0, cos(a)) * rng.randf_range(45.0, 110.0)
		if absf(p.x) > arena.half - 20.0 or absf(p.z) > arena.half - 20.0:
			continue
		p.y = arena.floor_at(p)
		var q := NavigationServer3D.map_get_closest_point(map, p)
		if _flat(q, p) > 1.5 or absf(q.y - p.y) > 1.5 or _crowded(q):
			continue
		var path := LongPath.between(map, from, q)
		if path.is_empty() or _flat(path[path.size() - 1], q) > 2.0:
			continue
		return q
	return Vector3.INF


func _crowded(p: Vector3) -> bool:
	for o in campaign.objectives:
		if _flat(o.center, p) < 25.0:
			return true
	for o in campaign.outposts:
		if _flat(o.at, p) < 25.0:
			return true
	for pod in pods:
		if _flat(pod.at, p) < 25.0:
			return true
	for g in grown:
		if _flat(g.at, p) < 25.0:
			return true
	return false


## The pod's fall: a glowing streak from high over the treeline.
func _streak(at: Vector3, landed: Callable) -> void:
	var root := Node3D.new()
	root.name = "PodStreak"
	var mi := Shot.bolt(root, Color(0.75, 1.0, 0.3), 1.2, 4.0, "pod")
	# a bolt flies down its -Z, and the root's +Y points back up the fall
	mi.rotation.x = -PI / 2
	var l := OmniLight3D.new()
	l.light_color = Color(0.7, 1.0, 0.35)
	l.light_energy = 4.0
	l.omni_range = 30.0
	root.add_child(l)
	add_child(root)
	var dir := Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)).normalized()
	var top := at + dir * 70.0 + Vector3.UP * 160.0
	root.global_position = top
	Shot.launched([mi], top, Vector3.ZERO, 0.0)
	# the pod's tail streams back up the fall
	var fall := (at - top).normalized()
	root.global_basis = Basis(Quaternion(Vector3.UP, -fall))
	var tw := root.create_tween()
	tw.tween_property(root, "global_position", at + Vector3.UP * 1.0, POD_FALL).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(func():
		Shot.splash(self, at + Vector3.UP * 0.3, Vector3.UP, Color(0.7, 1.0, 0.3), 30, 13.0, 0.9, 0.14, 12.0)
		Effects.flash(self, at + Vector3.UP * 2.0, Color(0.7, 1.0, 0.35), 8.0, 24.0, 0.6)
		Sfx.play_at(self, "explosion", at, 2.0, 0.8)
		root.queue_free()
		landed.call())


func _land_pod(pod: Dictionary, hp: float) -> void:
	if not pods.has(pod):
		return
	var at: Vector3 = pod.at
	var n := HivePart.new()
	n.kind = "pod"
	n.size = 1.0
	n.max_health = POD_HP * (1.0 + 0.5 * (threat() - 1))
	n.color = Color(0.75, 1.0, 0.2)
	_serial += 1
	n.name = "EventPod%d" % _serial
	add_child(n)
	n.global_position = Vector3(at.x, arena.floor_at(at) - 0.2, at.z)
	if hp > 0.0:
		n.health = minf(hp, n.max_health)
	n.destroyed.connect(_on_pod_destroyed.bind(pod))
	pod.node = n


func _on_pod_destroyed(_n: Node, pod: Dictionary) -> void:
	pods.erase(pod)
	var age := float(pod.age)
	if age <= POD_WINDOW:
		campaign.pay(0, POD_CORES, "Seed pod destroyed")
	else:
		campaign.pay(POD_LATE_SALVAGE, 0, "Seed pod destroyed")
	print("EVENT pod destroyed after %.0f s" % age)


## Dawn: a pod still on the ground takes root as a small hive.
func _grow(pod: Dictionary) -> void:
	pods.erase(pod)
	if pod.node != null and is_instance_valid(pod.node):
		pod.node.queue_free()
	_add_grown(pod.at, -1.0, null, "")
	print("EVENT pod grew into a hive at %s" % (pod.at as Vector3).snapped(Vector3.ONE))
	_banner("A SEED POD TOOK ROOT", "A small hive is growing out there: burn it out", 4.0)


## A small hive grown from a pod: a heart and a squad. `heart_hp` <= 0 with a
## roster means the heart was already destroyed (a save).
func _add_grown(at: Vector3, heart_hp: float, roster, id: String) -> Dictionary:
	if id == "":
		_serial += 1
		id = "event.hive.%d" % _serial
	else:
		_serial = maxi(_serial, int(id.get_slice(".", 2)))
	var g := {"id": id, "at": at, "heart": null, "squad": null}
	if heart_hp != 0.0:
		var h := HivePart.new()
		h.kind = "heart"
		h.size = GROWN_RADIUS
		h.max_health = GROWN_HP * (1.0 + 0.5 * (threat() - 1))
		h.color = Color(0.9, 0.2, 0.6)
		h.name = id.replace(".", "_")
		add_child(h)
		h.global_position = Vector3(at.x, arena.floor_at(at) - 0.2, at.z)
		if heart_hp > 0.0:
			h.health = minf(heart_hp, h.max_health)
		h.destroyed.connect(func(_n): g.heart = null)
		g.heart = h
	var types := ["stalker", "trooper", "trooper"]
	var members: Array = []
	for i in types.size():
		var a := TAU * i / types.size()
		members.append({"type": types[i], "post": _post_round(at, a), "yaw": -a - PI * 0.5})
	# Surviving guards keep their posts if the heart dies before a save.
	_move_blocked_guards(at, GROWN_RADIUS, members)
	g.squad = _add_squad({"id": id, "home": at, "leash": 30.0, "members": members}, roster)
	grown.append(g)
	return g


## A post can snap inside the new heart, onto the top of a building
## or onto an isolated ridge. Keep the original posts wherever possible.
func _move_blocked_guards(at: Vector3, radius: float, members: Array) -> void:
	var agent: Dictionary = arena.NAV_AGENTS[0]
	var shape := CapsuleShape3D.new()
	shape.radius = agent.radius
	shape.height = agent.height
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.collision_mask = 1 | EnemyScript.ENEMY_ONLY_LAYER
	var clearance := radius + shape.radius
	for member in members:
		if _guard_can_return(member.post, at, clearance, query):
			continue
		var a := -float(member.yaw) - PI * 0.5
		# Reserve the rim as a last resort if no clear arc exists.
		member.post = at + Vector3(cos(a), 0, sin(a)) * clearance
		for k in 11:
			var b := a + 0.6 * ceilf(k / 2.0) * (1.0 if k % 2 == 1 else -1.0)
			var p := _snap(at + Vector3(cos(b), 0, sin(b)) * 4.0, true)
			if members.any(func(other): return other != member and _flat(other.post, p) < 2.0 * shape.radius):
				continue
			if _guard_can_return(p, at, clearance, query):
				member.post = p
				break


func _guard_can_return(post: Vector3, at: Vector3, clearance: float, query: PhysicsShapeQueryParameters3D) -> bool:
	if _flat(post, at) < clearance:
		return false
	# Match Squad.spawn's actual height even if the snap found a roof.
	post.y = arena.floor_at(post)
	if not _on_navmesh(post):
		return false
	var shape := query.shape as CapsuleShape3D
	query.transform = Transform3D(Basis.IDENTITY, post + Vector3.UP * (0.3 + shape.height * 0.5))
	if not arena.get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty():
		return false
	var map: RID = arena.nav_maps[0].map
	var home := NavigationServer3D.map_get_closest_point(map, at)
	var path := LongPath.between(map, post, home)
	return not path.is_empty() and path[-1].distance_to(home) < 0.5


func _restore_grown() -> void:
	if _resume_grown.is_empty() or not _routes_ready():
		return
	for g in _resume_grown:
		_add_grown(g.at, float(g.get("heart", 0.0)), g.get("squad", []), str(g.get("id", "")))
	_resume_grown.clear()


func _tick_grown() -> void:
	for g in grown.duplicate():
		if (g.heart == null or not is_instance_valid(g.heart)) and g.squad.size() == 0:
			grown.erase(g)
			_remove_squad(g.squad)
			campaign.pay(GROWN_SALVAGE, GROWN_CORES, "Seed hive burned out")
			print("EVENT grown hive cleared %s" % g.id)


# ---------------------------------------------------------------- night hunt

func _roll_hunt() -> void:
	if rng.randf() < hunt_chance:
		start_hunt()


## A pack of elites patrols a loop round a captured outpost (`id`, else one
## away from the player).
func start_hunt(id := "") -> bool:
	if not hunt.is_empty():
		return false
	var op: Dictionary = campaign.outpost(id) if id != "" else {}
	if op.is_empty():
		var ops: Array = campaign.outposts.filter(func(o): return o.captured)
		if _alive():
			var far := ops.filter(func(o): return _flat(o.at, player.global_position) > 80.0)
			if not far.is_empty():
				ops = far
		if ops.is_empty():
			return false
		op = ops[rng.randi() % ops.size()]
	var route: Array = []
	for i in 4:
		var a := TAU * i / 4.0 + 0.4
		# round the quarter and in towards the outpost until it's on the
		# navmesh (by the city's outer ring the first try is inside a block)
		for t in [Vector2(0.0, 1.0), Vector2(0.3, 1.0), Vector2(-0.3, 1.0), Vector2(0.0, 0.6), Vector2(0.3, 0.6), Vector2(-0.3, 0.6)]:
			var p: Vector3 = op.at + Vector3(cos(a + t.x), 0, sin(a + t.x)) * HUNT_R * t.y
			var q := _snap(p, false)
			if _flat(q, p) < 6.0 and _on_navmesh(q):
				route.append(q)
				break
	if route.size() < 3:
		return false
	var types: Array = ["trooper", "stalker", "trooper"].slice(0, 2 + rng.randi() % 2)
	var members: Array = []
	var back: Vector3 = (route[0] - route[1]).normalized()
	for i in types.size():
		var mods: Array = ELITE_MODS.get(types[i], ["regenerating"])
		# in file behind the first stop, else (a wall there) toward the next
		var post: Vector3 = route[0] + back * (2.5 * i)
		if not _on_navmesh(post):
			post = route[0] - back * (2.5 * i)
		members.append({"type": types[i], "post": post, "yaw": 0.0, "route": route,
			"elite": mods[rng.randi() % mods.size()]})
	hunt = {"outpost": op.id, "at": op.at, "members": members, "ending": false,
		"squad": _add_squad({"id": "event.hunt", "home": op.at, "leash": 45.0, "members": members}, null)}
	print("EVENT night hunt near %s (%d elites)" % [op.id, types.size()])
	_banner("NIGHT HUNT", "A pack of elites is prowling near %s" % op.name, 4.0)
	return true


func _tick_hunt() -> void:
	if hunt.is_empty():
		return
	var sq = hunt.squad
	for e in sq.members:
		if is_instance_valid(e) and e.alive and not e.has_meta(&"elite_set"):
			e.set_meta(&"elite_set", true)
			var m: Dictionary = e.get_meta(&"spec")
			if e.has_method("make_elite"):
				e.make_elite(str(m.get("elite", "regenerating")))
	if sq.size() == 0:
		_remove_squad(sq)
		hunt = {}
		campaign.pay(0, HUNT_CORES, "Night hunt")
		print("EVENT night hunt cleared")
	elif hunt.ending and not sq.in_combat():
		_remove_squad(sq)
		hunt = {}
		print("EVENT night hunt ended")


# ---------------------------------------------------------------- patrols

## Dawn: patrol squads (members with routes, no owning objective) come back
## to full strength at the current threat; one the player is near waits until
## it despawns. Returns how many came back now.
func respawn_patrols() -> int:
	var n := 0
	var t := threat()
	for sq in director.squads:
		if sq.owner_obj != null or str(sq.id).begins_with("event.") or not sq.original.any(func(m): return not (m.get("route", []) as Array).is_empty()):
			continue
		sq.tier = t
		if sq.spawned:
			if not _pending_patrols.has(sq):
				_pending_patrols.append(sq)
			continue
		sq.restore()
		n += 1
	last_patrol_day = clock.day
	print("EVENT dawn: %d patrol(s) back on their routes at threat %d" % [n, t])
	return n


# ---------------------------------------------------------------- squads

func _add_squad(spec: Dictionary, roster) -> RefCounted:
	spec["tier"] = threat()
	var sq := SquadScript.new(spec)
	if roster is Array:
		sq.load_state(roster)
	director.squads.append(sq)
	director.by_id[sq.id] = sq
	return sq


func _remove_squad(sq) -> void:
	sq.despawn()
	director.squads.erase(sq)
	director.by_id.erase(sq.id)
	_pending_patrols.erase(sq)


## A guard post 6 m from `at` toward angle `a`, on the bulwark's navmesh.
## With a wall there (a pod in a city street, an outpost by a block) it
## turns round `at` and comes in to 4 m, and else stands on `at`.
func _post_round(at: Vector3, a: float) -> Vector3:
	var post := _snap(at + Vector3(cos(a), 0, sin(a)) * 6.0, true)
	for k in range(1, 7):
		if _on_navmesh(post):
			return post
		var b := a + 0.6 * ceilf(k / 2.0) * (1.0 if k % 2 == 1 else -1.0)
		post = _snap(at + Vector3(cos(b), 0, sin(b)) * 4.0, true)
	return post if _on_navmesh(post) else at


## Whether `p` is on the world navmesh.
func _on_navmesh(p: Vector3) -> bool:
	var maps: Array = arena.nav_maps
	if maps.is_empty():
		return true
	var q := NavigationServer3D.map_get_closest_point(maps[0].map, p)
	return _flat(q, p) < 0.5 and absf(q.y - p.y) < 1.5


## `p` on the navmesh (the bulwark's when `big`), if it's close.
func _snap(p: Vector3, big: bool) -> Vector3:
	var maps: Array = arena.nav_maps
	if maps.is_empty():
		return p
	var map: RID = maps[maps.size() - 1].map if big else maps[0].map
	var q := NavigationServer3D.map_get_closest_point(map, Vector3(p.x, arena.floor_at(p), p.z))
	return q if _flat(q, p) < 4.0 else p


# ---------------------------------------------------------------- campaign hooks

## Why fast travel is blocked by an event, or "".
func travel_blocked() -> String:
	return "First Night is underway" if first_night == "running" else ""


func wait_blocked() -> String:
	return "An outpost is under attack" if raid != null else ""


## Autotest: defend an event that's near (the bot ignores far ones). Sets
## player.bot_goal and returns true while it's handling one.
func drive_bot(p: Node3D) -> bool:
	for h in campaign.holdouts:
		if h.blocks_travel():
			return false
	var pp := p.global_position
	if raid != null and not occupied() and _flat(pp, raid.target) < BOT_NEAR:
		p.bot_goal = raid.target
		return true
	if first_night == "pending" and not occupied() and raid == null and _flat(pp, fn_center()) < BOT_NEAR:
		p.bot_goal = campaign.outpost(str(cfg.first_night.outpost)).at
		accept_first_night()
		return true
	return false


## Compass alerts (campaign_hud.gd): [{at, kind, pulse, text}].
func alerts() -> Array:
	var out: Array = []
	if raid != null and not raid.paused:
		out.append({"at": raid.front, "kind": "alert", "pulse": true, "text": "RAID"})
	if first_night == "pending":
		out.append({"at": fn_center(), "kind": "defense", "pulse": false, "text": "OPTIONAL"})
	for pod in pods:
		var left := POD_WINDOW - float(pod.age)
		out.append({"at": pod.at, "kind": "pod", "pulse": left > 0.0,
			"text": ("%d:%02d" % [int(left) / 60, int(left) % 60]) if left > 0.0 else "POD"})
	for g in grown:
		out.append({"at": g.at, "kind": "hive", "pulse": false, "text": "HIVE"})
	for id in fallen:
		out.append({"at": campaign.outpost(id).at, "kind": "fallen", "pulse": false, "text": "LOST"})
	if not hunt.is_empty() and not hunt.ending:
		out.append({"at": hunt.at, "kind": "hunt", "pulse": false, "text": "HUNT"})
	return out


func _banner(t: String, sub: String, dur: float) -> void:
	if main != null and main.hud != null and main.game_started:
		main.hud.show_banner(t, sub, dur)


# ---------------------------------------------------------------- save

func save_state() -> Dictionary:
	var d := {"first_night": first_night, "last_target": last_target, "fn_day": fn_day,
		"fails": fails.duplicate(), "reserves": reserves.duplicate(), "last_patrol_day": last_patrol_day}
	if raid != null:
		d["counterattack"] = raid.save_state()
	elif not _resume_raid.is_empty():
		d["counterattack"] = _resume_raid.duplicate(true)
	var fl := {}
	for id in fallen:
		fl[id] = fallen[id].save_state()
	d["fallen"] = fl
	var ps: Array = []
	for pod in pods:
		var hp := -1.0
		if pod.node != null and is_instance_valid(pod.node):
			hp = float(pod.node.health)
		ps.append({"at": pod.at, "age": float(pod.age), "hp": hp})
	d["pods"] = ps
	var gs := _resume_grown.duplicate()
	for g in grown:
		var hp := 0.0
		if g.heart != null and is_instance_valid(g.heart):
			hp = float(g.heart.health)
		gs.append({"id": g.id, "at": g.at, "heart": hp, "squad": g.squad.save_state()})
	d["grown"] = gs
	if not hunt.is_empty():
		d["hunt"] = {"outpost": hunt.outpost, "at": hunt.at, "members": hunt.members, "ending": hunt.ending,
			"squad": hunt.squad.save_state()}
	return d


func load_state(d: Dictionary) -> void:
	first_night = str(d.get("first_night", ""))
	fn_day = int(d.get("fn_day", -1))
	last_patrol_day = int(d.get("last_patrol_day", -1))
	reserves = d.get("reserves", {}).duplicate() if d.get("reserves") is Dictionary else {}
	var f = d.get("fails", {})
	fails = (f as Dictionary).duplicate() if f is Dictionary else {}
	last_target = str(d.get("last_target", ""))
	var c = d.get("counterattack", {})
	if c is Dictionary and c.has("outpost"):
		# Old wave warnings only have an outpost and timer. Mobilize a
		# fresh column when the navigation maps finish synchronizing.
		_resume_raid = c.duplicate(true)
	var fl = d.get("fallen", {})
	if fl is Dictionary:
		for id in fl:
			var op: Dictionary = campaign.outpost(str(id))
			if op.is_empty():
				continue
			op.captured = false
			op["fallen"] = true
			_set_caches(op.at, false)
			fallen[str(id)] = _hold_squad(str(id), op.at, fl[id])
	for p in d.get("pods", []):
		if not campaign._standable(p.at):
			continue
		var pod := {"at": p.at, "age": float(p.get("age", 0.0)), "node": null}
		pods.append(pod)
		_land_pod(pod, float(p.get("hp", -1.0)))
	_resume_grown = d.get("grown", []).filter(func(g): return campaign._standable(g.at))
	_restore_grown()
	var h = d.get("hunt", {})
	if h is Dictionary and not h.is_empty() and campaign._standable(h.at):
		var members: Array = h.get("members", [])
		hunt = {"outpost": str(h.outpost), "at": h.at, "members": members, "ending": bool(h.get("ending", false)),
			"squad": _add_squad({"id": "event.hunt", "home": h.at, "leash": 45.0, "members": members}, h.get("squad", []))}
	if _no_first_night and first_night == "":
		first_night = "done"   # --no-first-night: as if it had been played
	# the outposts were built from the objectives, before this knew which fell
	for op in campaign.outposts:
		campaign.refresh_outpost(op.id, true)


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
