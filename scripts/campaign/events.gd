extends Node
## World events (design doc "World events", "Respawning", "Adaptation"): the
## dynamic fights in a zone, driven by the clock's phases (clock.gd's
## phase_changed). campaign.gd owns one per zone.
##
## - First Night: the first dusk (or night, if the player waited past it)
##   brings a holdout at the zone's home outpost (the zone script's
##   world_events().first_night): when the player stands in its ring for
##   FN_COUNTDOWN s, barriers rise and 3 waves come through breaches. Missed
##   by dawn, it's gone. Once only, saved.
## - Counterattack: each night, with the difficulty's chance, the Thorn hit
##   one captured outpost. WARNING s of warning (banner, a pulsing compass
##   alert), then 2 or 3 waves from breaches around it if the player is within
##   DEFEND_R m: holding it pays. Away (or leaving, or dying) fails it, and
##   after the difficulty's `fall_after` failures (never on Easy) an outpost
##   captured from an objective falls: no fast travel, refill or cache until
##   the player kills the Thorn squad holding it. The zone's own outposts
##   (home, landing) never fall. The waves open at 2 x threat, or at
##   world_events().counterattack_start_wave + 1 when a zone sets it (the
##   Hulk: its threat-5 waves outgrew its finale).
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

const HoldoutScript = preload("res://scripts/campaign/holdout.gd")
const SquadScript = preload("res://scripts/campaign/squad.gd")
const HivePart = preload("res://scripts/campaign/hive_part.gd")
const Difficulty = preload("res://scripts/difficulty.gd")
const Effects = preload("res://scripts/effects.gd")
const Sfx = preload("res://scripts/sfx.gd")

const TICK := 0.5
const WARNING := 90.0
## Where the player must be when the warning runs out to defend an outpost,
## and how far they may stray while the waves run.
const DEFEND_R := 45.0
const LEAVE_R := 90.0
## Breaches around a counterattacked outpost.
const CA_RADIUS := 30.0
const CA_SALVAGE := 200
const CA_CORES := 2
const RETAKE_SALVAGE := 100
const RETAKE_CORES := 1
const FN_SALVAGE := 300
const FN_CORES := 2
const FN_COUNTDOWN := 5.0
## After a lost First Night the player respawns inside its ring: this long to
## restock before it can start again (it re-arms only while they're alive).
const FN_REARM := 30.0
const POD_WINDOW := 300.0
const POD_HP := 300.0
const POD_CORES := 2
const POD_LATE_SALVAGE := 25
const POD_MAX := 2
const POD_CHANCE := 0.5
const POD_FALL := 2.5
const GROWN_HP := 450.0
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
## {outpost, t (warning left), state: warning | running, waves}, or {}
var ca: Dictionary = {}
## outpost id -> failed counterattacks since it was last held
var fails: Dictionary = {}
## outpost id -> the squad holding it
var fallen: Dictionary = {}
## [{at, age, node (HivePart or null while falling)}]
var pods: Array = []
## [{id, at, heart (HivePart or null), squad}]
var grown: Array = []
## {outpost, at, squad, members (specs), ending}
var hunt: Dictionary = {}
var last_patrol_day := -1
var threat_override := 0
## Seconds until each scheduled pod drop.
var _pod_due: Array = []
var _pending_patrols: Array = []
## The event holdout running (First Night or a counterattack), or null.
var _holdout: Node = null
var _fn_t := 0.0
var _fn_rearm := 0.0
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
	rng.randomize()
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
			if first_night == "":
				start_first_night()
			elif not skipping and fn_day != clock.day:
				# the First Night is the only event of its night
				_roll_counterattack()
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
		_banner("FIRST LIGHT", "The Thorn pulled back from %s" % _fn_name(), 4.0)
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
	_tick_pods(TICK)
	_tick_counterattack(TICK)
	_tick_first_night(TICK)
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
	_fn_t = 0.0
	print("EVENT first night pending at %s" % cfg.first_night.get("outpost", "?"))
	_banner(str(cfg.first_night.get("title", "First Night")).to_upper(),
		"The Thorn are massing on %s. Get back and hold the courtyard: %d waves" % [_fn_name(), int(cfg.first_night.get("waves", 3))], 6.0)
	return true


func _fn_name() -> String:
	if not cfg.has("first_night"):
		return "the outpost"
	var op: Dictionary = campaign.outpost(str(cfg.first_night.get("outpost", "")))
	return str(op.get("name", "the outpost"))


func fn_center() -> Vector3:
	var c: Vector3 = cfg.first_night.center
	return Vector3(c.x, arena.height_at(c.x, c.z), c.z)


func _tick_first_night(dt: float) -> void:
	if first_night != "pending" or _waves_busy():
		_fn_t = 0.0
		return
	var spec: Dictionary = cfg.first_night
	if _fn_rearm > 0.0:
		if _alive():
			_fn_rearm -= dt
		_fn_t = 0.0
		return
	if _alive() and _flat(player.global_position, fn_center()) <= float(spec.radius) - 3.0:
		if _fn_t == 0.0:
			player.notify("HOLD THE COURTYARD  ·  barriers rise in %d s" % int(FN_COUNTDOWN))
		_fn_t += dt
		if _fn_t >= FN_COUNTDOWN:
			_fn_begin()
	else:
		_fn_t = 0.0


func _fn_begin() -> void:
	var spec: Dictionary = cfg.first_night
	first_night = "running"
	_fn_t = 0.0
	var s := spec.duplicate()
	s.erase("outpost")   # (an objective spec's outpost is what it captures)
	s["id"] = "%s.event.first_night" % campaign.zone
	s["walls"] = true
	s["tier"] = threat()
	_holdout = _event_holdout(s)
	_holdout.completed.connect(func(_o): _fn_won())
	_holdout.activate()
	print("EVENT first night started")
	_banner(str(spec.get("title", "First Night")).to_upper(), "Hold the courtyard: %d waves" % int(spec.waves), 4.0)


func _fn_won() -> void:
	first_night = "done"
	_free_holdout()
	campaign.pay(FN_SALVAGE, FN_CORES, "First Night held")
	print("EVENT first night held")
	campaign.save()


# ---------------------------------------------------------------- counterattacks

func _roll_counterattack() -> void:
	if not ca.is_empty():
		return
	var chance: float = ca_chance if ca_chance >= 0.0 else float(Difficulty.campaign("counterattack"))
	if rng.randf() >= chance:
		return
	var ops: Array = campaign.outposts.filter(func(o): return o.captured)
	if not ops.is_empty():
		start_counterattack(str(ops[rng.randi() % ops.size()].id))


## Warn of a counterattack on outpost `id`; false if one is on already.
func start_counterattack(id: String) -> bool:
	var op: Dictionary = campaign.outpost(id)
	if op.is_empty() or not op.captured or not ca.is_empty():
		return false
	ca = {"outpost": id, "t": WARNING, "state": "warning", "waves": 2 + rng.randi() % 2}
	print("EVENT counterattack warning %s (%d waves)" % [id, ca.waves])
	_banner("COUNTERATTACK", "The Thorn are moving on %s: %d s to get there and hold it" % [op.name, int(WARNING)], 6.0)
	return true


func _tick_counterattack(dt: float) -> void:
	if ca.is_empty():
		return
	var op: Dictionary = campaign.outpost(str(ca.outpost))
	if op.is_empty():
		ca = {}
		return
	if ca.state == "warning":
		ca.t = float(ca.t) - dt
		if ca.t > 0.0:
			return
		if _waves_busy():
			ca.t = 5.0   # a holdout has the wave director: they wait for it
			return
		if _alive() and _flat(player.global_position, op.at) <= DEFEND_R:
			_ca_begin(op)
		else:
			_ca_fail("undefended")
	elif ca.state == "running" and _alive() and _flat(player.global_position, op.at) > LEAVE_R:
		_abort_holdout()
		_ca_fail("abandoned")


func _ca_begin(op: Dictionary) -> void:
	ca.state = "running"
	_holdout = _event_holdout({"id": "%s.event.counterattack" % campaign.zone, "title": "Counterattack", "center": op.at,
		"radius": CA_RADIUS, "waves": ca.waves, "breaches": 4, "walls": false, "tier": threat(),
		"start_wave": int(cfg.get("counterattack_start_wave", -1))})
	_holdout.completed.connect(func(_o): _ca_won())
	_holdout.activate()
	print("EVENT counterattack started %s" % op.id)
	_banner("HOLD %s" % str(op.name).to_upper(), "%d waves from every side" % int(ca.waves), 4.0)


func _ca_won() -> void:
	var id := str(ca.outpost)
	ca = {}
	fails.erase(id)
	_free_holdout()
	campaign.pay(CA_SALVAGE, CA_CORES, "Counterattack repelled")
	print("EVENT counterattack defended %s" % id)
	campaign.save()


func _ca_fail(why: String) -> void:
	var id := str(ca.outpost)
	ca = {}
	var op: Dictionary = campaign.outpost(id)
	var n := int(fails.get(id, 0)) + 1
	fails[id] = n
	var after := int(Difficulty.campaign("fall_after"))
	print("EVENT counterattack failed %s (%s, %d failed)" % [id, why, n])
	if can_fall(op) and after > 0 and n >= after:
		_fall(id)
	else:
		_banner("COUNTERATTACK", "The Thorn hit %s. It held, this time" % op.get("name", id), 4.0)


## Outposts captured from objectives can fall; the zone's own (home, the
## landing zone) are where the player respawns, so they can't.
func can_fall(op: Dictionary) -> bool:
	return not op.is_empty() and str(op.get("from", "")) != ""


func _fall(id: String) -> void:
	var op: Dictionary = campaign.outpost(id)
	op.captured = false
	op["fallen"] = true
	fails.erase(id)
	_set_caches(op.at, false)
	fallen[id] = _hold_squad(id, op.at, null)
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


# ---------------------------------------------------------------- event holdouts

## A holdout run by an event: no beacon (it starts when the event says), and
## with "walls": false no barriers either (a counterattack), just breaches.
class EventHoldout extends "res://scripts/campaign/holdout.gd":
	var walls_on := true

	func _build(spec: Dictionary) -> void:
		wave_count = int(spec.get("waves", 3))
		breach_count = int(spec.get("breaches", 4))
		walls_on = bool(spec.get("walls", true))
		start_wave = int(spec.get("start_wave", -1))

	func _physics_process(_delta: float) -> void:
		pass

	func _has_walls() -> bool:
		return walls_on

	func _raise_walls() -> void:
		if walls_on:
			super()
		else:
			breaches.clear()
			for i in breach_count:
				var a := TAU * (float(i) + 0.5) / breach_count
				var bp := center + Vector3(cos(a), 0, sin(a)) * radius
				breaches.append(Vector3(bp.x, arena.height_at(bp.x, bp.z), bp.z))
			Sfx.play_at(self, "roar", center, 2.0, 0.6)
		# waves.gd drops each enemy within 2.5 m of a breach: move each one to
		# open ground every enemy size can stand on (not beside a crate stack,
		# where a stalker landed on top and never got down)
		var maps: Array = arena.nav_maps
		if not maps.is_empty():
			var map: RID = maps[maps.size() - 1].map
			var rmax := radius - 3.0 if walls_on else radius + 6.0
			for i in breaches.size():
				breaches[i] = _open_ground(map, breaches[i], rmax)
		var lights := walls.filter(func(w): return w is OmniLight3D)
		for i in breaches.size():
			if i < lights.size():
				lights[i].global_position = breaches[i] + Vector3.UP * 1.5
				continue
			var l := OmniLight3D.new()
			l.light_color = Color(0.9, 0.3, 0.7)
			l.light_energy = 2.0
			l.omni_range = 7.0
			add_child(l)
			l.global_position = breaches[i] + Vector3.UP * 1.5
			walls.append(l)

	## The nearest point to `p` (turning round the centre and in or out, up
	## to `rmax` from it) whose 5 m square is all on the navmesh.
	func _open_ground(map: RID, p: Vector3, rmax: float) -> Vector3:
		var off := Vector2(p.x - center.x, p.z - center.z)
		var a0 := atan2(off.y, off.x)
		var r0 := off.length()
		for dr in [0.0, -3.0, 3.0, -6.0, 6.0]:
			var r: float = minf(r0 + dr, rmax)
			for k in 9:
				var a := a0 + 0.12 * ceilf(k / 2.0) * (1.0 if k % 2 == 1 else -1.0)
				var q := center + Vector3(cos(a), 0, sin(a)) * r
				if _clear(map, q):
					return NavigationServer3D.map_get_closest_point(map, Vector3(q.x, arena.height_at(q.x, q.z), q.z))
		# nothing near (a centre by the city's outer ring, whose blocks fill
		# half the circle): the nearest open ground all round, in towards the
		# centre, that has a way to it
		var rr := rmax - 2.0
		while rr >= 6.0:
			for k in 24:
				var a := a0 + PI / 12.0 * ceilf(k / 2.0) * (1.0 if k % 2 == 1 else -1.0)
				var q := center + Vector3(cos(a), 0, sin(a)) * rr
				if _clear(map, q) and _reaches(map, q):
					return NavigationServer3D.map_get_closest_point(map, Vector3(q.x, arena.height_at(q.x, q.z), q.z))
			rr -= 4.0
		var c := NavigationServer3D.map_get_closest_point(map, p)
		return c if Vector2(c.x - p.x, c.z - p.z).length() < 8.0 else p

	func _reaches(map: RID, q: Vector3) -> bool:
		var from := NavigationServer3D.map_get_closest_point(map, Vector3(q.x, arena.height_at(q.x, q.z), q.z))
		var to := NavigationServer3D.map_get_closest_point(map, Vector3(center.x, arena.height_at(center.x, center.z), center.z))
		var path := NavigationServer3D.map_get_path(map, from, to, true)
		return not path.is_empty() and path[path.size() - 1].distance_to(to) < 2.0

	func _clear(map: RID, q: Vector3) -> bool:
		for o in [Vector2(0, 0), Vector2(2.6, 0), Vector2(-2.6, 0), Vector2(0, 2.6), Vector2(0, -2.6),
				Vector2(2.6, 2.6), Vector2(-2.6, 2.6), Vector2(2.6, -2.6), Vector2(-2.6, -2.6)]:
			var s := Vector3(q.x + o.x, 0, q.z + o.y)
			s.y = arena.height_at(s.x, s.z)
			var c := NavigationServer3D.map_get_closest_point(map, s)
			if Vector2(c.x - s.x, c.z - s.z).length() > 0.35 or absf(c.y - s.y) > 1.2:
				return false
		return true


func _event_holdout(spec: Dictionary) -> Node:
	var h := EventHoldout.new()
	h.waves = waves
	h.player = player
	h.campaign = campaign
	h.name = str(spec.id).replace(".", "_")
	add_child(h)
	h.setup(spec, arena)
	return h


func _waves_busy() -> bool:
	if _holdout != null and is_instance_valid(_holdout) and _holdout.state == "active":
		return true
	for h in campaign.holdouts:
		if h.blocks_travel():
			return true
	return waves.in_wave or waves.auto_start


func _abort_holdout() -> void:
	if _holdout != null and is_instance_valid(_holdout):
		_holdout.reset()
	_free_holdout()


func _free_holdout() -> void:
	if _holdout != null and is_instance_valid(_holdout):
		var h := _holdout
		# after the barriers have sunk
		get_tree().create_timer(HoldoutScript.RISE_TIME + 0.5).timeout.connect(func():
			if is_instance_valid(h):
				h.queue_free())
	_holdout = null


func _on_player_died() -> void:
	if _holdout == null or not is_instance_valid(_holdout) or _holdout.state != "active":
		return
	if first_night == "running":
		_abort_holdout()
		first_night = "pending"
		_fn_rearm = FN_REARM
		print("EVENT first night reset")
		get_tree().create_timer(2.0).timeout.connect(func():
			if first_night == "pending" and is_instance_valid(player):
				player.notify("THE THORN REGROUP  ·  restock: they come again in %d s" % int(FN_REARM)))
	elif ca.get("state", "") == "running":
		_abort_holdout()
		_ca_fail("lost")


# ---------------------------------------------------------------- pods

func _schedule_pod() -> void:
	if rng.randf() < pod_chance:
		_pod_due.append(rng.randf_range(60.0, 400.0))


func _tick_pods(dt: float) -> void:
	for i in range(_pod_due.size() - 1, -1, -1):
		_pod_due[i] = float(_pod_due[i]) - dt
		if _pod_due[i] <= 0.0:
			if not _alive() or _waves_busy():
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
	spot.y = arena.height_at(spot.x, spot.z)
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
		p.y = arena.height_at(p.x, p.z)
		var q := NavigationServer3D.map_get_closest_point(map, p)
		if _flat(q, p) > 1.5 or absf(q.y - p.y) > 1.5 or _crowded(q):
			continue
		var path := NavigationServer3D.map_get_path(map, from, q, true)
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
	var mi := MeshInstance3D.new()
	var cm := CapsuleMesh.new()
	cm.radius = 0.5
	cm.height = 9.0
	mi.mesh = cm
	mi.material_override = Effects.glow_mat(Color(0.75, 1.0, 0.3), 6.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	var l := OmniLight3D.new()
	l.light_color = Color(0.7, 1.0, 0.35)
	l.light_energy = 4.0
	l.omni_range = 30.0
	root.add_child(l)
	add_child(root)
	var dir := Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)).normalized()
	var top := at + dir * 70.0 + Vector3.UP * 160.0
	root.global_position = top
	# the capsule's long axis along the fall
	var fall := (at - top).normalized()
	root.global_basis = Basis(Quaternion(Vector3.UP, -fall))
	var tw := root.create_tween()
	tw.tween_property(root, "global_position", at + Vector3.UP * 1.0, POD_FALL).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(func():
		Effects.burst(self, at + Vector3.UP, Vector3.UP, Color(0.7, 1.0, 0.3), 30, 10.0, 0.9, 0.14, 12.0, 180.0)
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
	n.global_position = Vector3(at.x, arena.height_at(at.x, at.z) - 0.2, at.z)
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
		h.size = 1.2
		h.max_health = GROWN_HP * (1.0 + 0.5 * (threat() - 1))
		h.color = Color(0.9, 0.2, 0.6)
		h.name = id.replace(".", "_")
		add_child(h)
		h.global_position = Vector3(at.x, arena.height_at(at.x, at.z) - 0.2, at.z)
		if heart_hp > 0.0:
			h.health = minf(heart_hp, h.max_health)
		h.destroyed.connect(func(_n): g.heart = null)
		g.heart = h
	var types := ["stalker", "trooper", "trooper"]
	var members: Array = []
	for i in types.size():
		var a := TAU * i / types.size()
		members.append({"type": types[i], "post": _post_round(at, a), "yaw": -a - PI * 0.5})
	g.squad = _add_squad({"id": id, "home": at, "leash": 30.0, "members": members}, roster)
	grown.append(g)
	return g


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
	var q := NavigationServer3D.map_get_closest_point(map, Vector3(p.x, arena.height_at(p.x, p.z), p.z))
	return q if _flat(q, p) < 4.0 else p


# ---------------------------------------------------------------- campaign hooks

## Why fast travel is blocked by an event, or "".
func travel_blocked() -> String:
	if _holdout != null and is_instance_valid(_holdout) and _holdout.state == "active":
		return "First Night is underway" if first_night == "running" else "A counterattack is underway"
	return ""


## Why the outpost terminal's Wait is blocked by an event, or "".
func wait_blocked() -> String:
	if not ca.is_empty():
		return "A counterattack is coming"
	if first_night in ["pending", "running"]:
		return "The Thorn are coming for %s tonight" % _fn_name()
	return ""


## Autotest: defend an event that's near (the bot ignores far ones). Sets
## player.bot_goal and returns true while it's handling one.
func drive_bot(p: Node3D) -> bool:
	for h in campaign.holdouts:
		if h.blocks_travel():
			return false
	var pp := p.global_position
	if _holdout != null and is_instance_valid(_holdout) and _holdout.state == "active":
		p.bot_goal = _holdout.center
		return true
	if ca.get("state", "") == "warning":
		var op: Dictionary = campaign.outpost(str(ca.outpost))
		if not op.is_empty() and _flat(pp, op.at) < BOT_NEAR:
			p.bot_goal = op.at
			return true
	if first_night == "pending" and _flat(pp, fn_center()) < BOT_NEAR:
		p.bot_goal = fn_center()
		return true
	return false


## Compass alerts (campaign_hud.gd): [{at, kind, pulse, text}].
func alerts() -> Array:
	var out: Array = []
	if not ca.is_empty():
		var op: Dictionary = campaign.outpost(str(ca.outpost))
		if not op.is_empty():
			out.append({"at": op.at, "kind": "alert", "pulse": true,
				"text": ("%d s" % ceili(float(ca.t))) if ca.state == "warning" else "HOLD"})
	if first_night in ["pending", "running"]:
		out.append({"at": fn_center(), "kind": "alert", "pulse": true, "text": "FIRST NIGHT"})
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
	var d := {"first_night": "pending" if first_night == "running" else first_night, "fn_day": fn_day,
		"fails": fails.duplicate(), "last_patrol_day": last_patrol_day}
	if not ca.is_empty():
		# no mid-fight saves: a running counterattack comes back as a warning
		d["counterattack"] = {"outpost": ca.outpost, "waves": ca.waves,
			"t": float(ca.t) if ca.state == "warning" else WARNING}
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
	var gs: Array = []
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
	var f = d.get("fails", {})
	fails = (f as Dictionary).duplicate() if f is Dictionary else {}
	var c = d.get("counterattack", {})
	if c is Dictionary and not c.is_empty() and not campaign.outpost(str(c.get("outpost", ""))).is_empty():
		ca = {"outpost": str(c.outpost), "t": float(c.get("t", WARNING)), "state": "warning", "waves": int(c.get("waves", 2))}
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
		var pod := {"at": p.at, "age": float(p.get("age", 0.0)), "node": null}
		pods.append(pod)
		_land_pod(pod, float(p.get("hp", -1.0)))
	for g in d.get("grown", []):
		_add_grown(g.at, float(g.get("heart", 0.0)), g.get("squad", []), str(g.get("id", "")))
	var h = d.get("hunt", {})
	if h is Dictionary and not h.is_empty():
		var members: Array = h.get("members", [])
		hunt = {"outpost": str(h.outpost), "at": h.at, "members": members, "ending": bool(h.get("ending", false)),
			"squad": _add_squad({"id": "event.hunt", "home": h.at, "leash": 45.0, "members": members}, h.get("squad", []))}
	if _no_first_night and first_night == "":
		first_night = "done"   # --no-first-night: as if it had been played


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
