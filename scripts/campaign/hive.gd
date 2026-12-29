extends "res://scripts/campaign/objective.gd"
## A hive (design doc "Hives"): a garrison of squads around a heart and
## spawner pods. Clear it by destroying the heart with no garrison left inside
## its radius.
##
## Full alert: once any garrison member has been fighting for FULL_ALERT_TIME
## seconds, the garrison joins in and pods release enemies. On Easy and
## Normal, larger hives send reserves in stages, then up to two pod enemies
## at once. With the heart down
## and only a few enemies left, the stragglers come for the player. Breaking
## the heart before full alert is the unseen bonus (+50% salvage, later).
##
## Active once the garrison fights or the player walks in; the player's death
## resets an active hive except on Easy and Normal. A cleared
## hive becomes an outpost (campaign.gd).
##
## Alarm spores (design doc "New enemy types"): a hive with `alarms` goes on
## full alert only when one of its howlers reaches a live spore (enemy.gd
## calls raise_alarm()); fighting alone doesn't do it, so killing the howlers
## first (or breaking the spores) keeps the hive split into squads. A hive
## without spores uses the FULL_ALERT_TIME rule.
##
## Elites: from tier 3 a hive makes sure its garrison has at least one.
##
## Weakened (a sabotage site that feeds it was blown, campaign/sabotage.gd):
## no reinforcements. Its pods release nothing and full alert (an alarm
## spore, or the fighting rule) rouses no other squad.
##
## Spec (from the zone script's hives()):
##   {id, title, center: Vector3, radius, heart: Vector3, pods: [Vector3],
##    alarms: [Vector3] (optional), squads: [squad spec ids],
##    outpost: {name, at: Vector3},
##    bot_at: Vector3 (optional: where the autotest bot heads while the heart
##    stands, a spot that sees it; else the centre)}

## A pod released `e` (the director counts its kill).
signal released(e: Node)

const HivePart = preload("res://scripts/campaign/hive_part.gd")
const EnemyScript = preload("res://scripts/enemy.gd")
const EnemyFactory = preload("res://scripts/enemy_factory.gd")
const Difficulty = preload("res://scripts/difficulty.gd")

const FULL_ALERT_TIME := 5.0
const POD_INTERVAL := 20.0
const POD_MAX := 4
const STRAGGLERS := 3
const ALARM_HP := 120.0
const ALARM_COLOR := Color(0.25, 1.0, 0.85)
## From this tier a hive's garrison always has an elite.
const ELITE_TIER := 3

var squads: Array = []
var heart: Node
var pods: Array = []
var alarms: Array = []
var pod_enemies: Array = []
var full_alert := false
## Full alert comes only from a howler at an alarm spore (the hive has some).
var alarm_only := false
## Who raised the alarm ("" = none yet, else the howler's type, "test", ...).
var alarm_by := ""
var heart_down := false
var done := false
var unseen := false
var weakened := false
## Close-packed sites can shorten outer watches to leave adjacent routes open.
var guard_watch := 32.0
var _heart_spec := Vector3.ZERO
## The spec's bot_at, or INF.
var bot_at := Vector3.INF
var _pod_specs: Array = []
var _alarm_specs: Array = []
var _combat_t := 0.0
var _pod_t := 0.0
var _reserves: Array = []
var _dispatch_t := 0.0
var _pod_i := 0


func _init() -> void:
	kind = "hive"
	radius = 30.0


func _build(spec: Dictionary) -> void:
	_heart_spec = spec.heart
	guard_watch = float(spec.get("guard_watch", 32.0))
	bot_at = spec.get("bot_at", Vector3.INF)
	_pod_specs = spec.pods
	_alarm_specs = spec.get("alarms", [])
	alarm_only = not _alarm_specs.is_empty()
	_grow()
	if tier >= ELITE_TIER:
		_ensure_elite()


## From ELITE_TIER: if no garrison member rolled an elite, make one (picked
## the same way every load: seeded by the hive's id).
func _ensure_elite() -> void:
	var picks: Array = []
	for sq in squads:
		if not sq.elites().is_empty():
			return
		for m in sq.original:
			if not EnemyScript.elite_mods_for(str(m.type)).is_empty():
				picks.append([sq, m])
	if picks.is_empty():
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(id + "#elite")
	var pick: Array = picks[rng.randi() % picks.size()]
	var m: Dictionary = pick[1]
	var mods := EnemyScript.elite_mods_for(str(m.type))
	pick[0].force_elite(int(m.i), str(mods[rng.randi() % mods.size()]))


## Alarm spores still standing.
func live_alarms() -> Array:
	return alarms.filter(func(a): return is_instance_valid(a) and a.alive)


## A howler reached a live spore (or a test calls it): full alert, unless the
## hive is done or already roused.
func raise_alarm(by: Node = null) -> void:
	if done or full_alert:
		return
	alarm_by = str(by.get("type")) if by != null else "?"
	print("HIVE %s ALARM raised by %s" % [id, alarm_by])
	_go_full_alert()


## Heart, pods and alarm spores, at full health.
func _grow() -> void:
	for p in pods + alarms:
		if is_instance_valid(p):
			p.queue_free()
	if heart != null and is_instance_valid(heart):
		heart.queue_free()
	pods.clear()
	alarms.clear()
	for i in _alarm_specs.size():
		var a := _part("alarm", _alarm_specs[i], arena, 0.55, ALARM_HP, ALARM_COLOR)
		a.name = "%s_alarm%d" % [id.replace(".", "_"), i]
		a.set_meta(&"i", i)
		a.destroyed.connect(func(n): alarms.erase(n))
		alarms.append(a)
	alarm_by = ""
	heart = _part("heart", _heart_spec, arena, 1.4, 600.0 * (1.0 + 0.5 * (tier - 1)), Color(0.9, 0.2, 0.6))
	heart.destroyed.connect(_on_heart_destroyed)
	for i in _pod_specs.size():
		var pod := _part("pod", _pod_specs[i], arena, 0.8, 250.0, Color(0.5, 1.0, 0.3))
		pod.set_meta(&"i", i)
		pod.destroyed.connect(func(n): pods.erase(n))
		pods.append(pod)
	heart_down = false
	full_alert = false
	_combat_t = 0.0


func _part(k: String, p: Vector3, a: Node, sz: float, hp: float, col: Color) -> Node:
	var n := HivePart.new()
	n.kind = k
	n.size = sz
	n.max_health = hp
	n.color = col
	n.name = "%s_%s" % [id.replace(".", "_"), k]
	add_child(n)
	n.global_position = Vector3(p.x, a.floor_at(p) - 0.2, p.z)
	return n


## Enemies of the garrison still standing inside the hive (despawned squads
## count by roster: they're at their posts).
func garrison_left() -> int:
	var n := 0
	for sq in squads:
		if not sq.spawned:
			n += sq.size()
			continue
		for e in sq.members:
			if _defending(e):
				n += 1
	for e in pod_enemies:
		if _defending(e):
			n += 1
	return n


func _defending(e) -> bool:
	return is_instance_valid(e) and e.alive and _flat(e.global_position) <= radius + 10.0


func _flat(p: Vector3) -> float:
	return Vector2(p.x - center.x, p.z - center.z).length()


## Called by the campaign twice a second.
func tick(dt: float) -> void:
	if done:
		return
	pod_enemies = pod_enemies.filter(func(e): return is_instance_valid(e) and e.alive)
	var fighting := false
	for sq in squads:
		if sq.in_combat():
			fighting = true
	if state == "dormant" and (fighting or heart_down or (player != null and flat_dist(player.global_position) < radius)):
		set_state("active")
	if not full_alert:
		_combat_t = _combat_t + dt if fighting else 0.0
		if _combat_t >= FULL_ALERT_TIME and not alarm_only:
			_go_full_alert()
	elif not heart_down and not weakened and player != null and _flat(player.global_position) < radius + 60.0:
		# Large garrisons defend in depth. Local sight and sound can still
		# draw multiple squads if the player pushes straight through.
		if tier > 1 and _standard_pacing():
			_dispatch_t -= dt
			if _dispatch_t <= 0.0 and not _reserves.is_empty() and _engaged() < 3:
				_dispatch(player.global_position)
		if not pods.is_empty() and _can_reinforce():
			_tick_pods(dt)
	if heart_down:
		_wither_sentries()
		var left := garrison_left()
		if left == 0:
			done = true
			for p in pods + alarms:
				if is_instance_valid(p):
					p.take_damage(1e9, "explosive", center)
			print("HIVE %s CLEARED  unseen=%s" % [id, unseen])
			complete()
		elif left <= STRAGGLERS and player != null and flat_dist(player.global_position) < radius + 40.0:
			# the last few come for the player, as in waves.gd
			for sq in squads:
				for e in sq.members:
					if is_instance_valid(e) and e.alive:
						e.leash = 1000.0
						e.alert(player.global_position)
			for e in pod_enemies:
				e.leash = 1000.0


## The hive's sentries grow from it: with the heart gone they wither and die
## (rooted, they could never come for the player as the stragglers do). A
## despawned squad's sentries die in its roster.
func _wither_sentries() -> void:
	for sq in squads:
		if not sq.spawned:
			sq.roster = sq.roster.filter(func(m): return str(m.type) != "sentry")
			continue
		for e in sq.members.duplicate():
			if is_instance_valid(e) and e.alive and e.type == "sentry":
				e.take_damage(e.health + 1.0, "explosive", e.global_position, null)


func _engaged() -> int:
	var count := pod_enemies.size()
	for sq in squads:
		for e in sq.members:
			if is_instance_valid(e) and e.alive and e.awareness == "combat":
				count += 1
	return count


func _can_reinforce() -> bool:
	return tier <= 1 or not _standard_pacing() or (_reserves.is_empty() and _engaged() < 4)


func _tick_pods(dt: float) -> void:
	_pod_t -= dt
	if _pod_t <= 0.0 and pod_enemies.size() < (2 if _standard_pacing() else pod_max()):
		_pod_t = POD_INTERVAL
		_release(pods[_pod_i % pods.size()])
		_pod_i += 1


func _dispatch(at: Vector3) -> void:
	while not _reserves.is_empty():
		var sq = _reserves.pop_front()
		if sq.spawned and not sq.members.is_empty() and not sq.in_combat():
			sq.alert_all(at)
			_dispatch_t = 8.0
			return


func _go_full_alert() -> void:
	full_alert = true
	_pod_t = 10.0 if _standard_pacing() else 2.0
	if weakened:
		print("HIVE %s FULL ALERT, but it's weakened: no reinforcements" % id)
		return
	print("HIVE %s FULL ALERT" % id)
	var at: Vector3 = player.global_position if player != null else center
	if tier > 1 and _standard_pacing():
		_reserves = squads.filter(func(sq): return not sq.in_combat())
		_reserves.sort_custom(func(a, b): return a.home.distance_squared_to(at) < b.home.distance_squared_to(at))
		_dispatch_t = 6.0
	else:
		for sq in squads:
			sq.alert_all(at)


## Pod enemies alive at once: POD_MAX scaled like a wave's size by the
## difficulty (3 on easy, 4 normal, 5 hard, 6 nightmare).
static func pod_max() -> int:
	return roundi(POD_MAX * Difficulty.v("wave"))


func _release(pod: Node) -> void:
	var e := EnemyFactory.create("stalker" if _pod_i % 2 == 0 else "trooper", 1 + (tier - 1) * 2, str(id), _pod_i)
	e.player = player
	e.aware = true
	e.leash = radius
	e.leash_home = center
	e.awareness = "combat"
	# out of the pod's collider, on the hive side; that's also where it
	# returns to (the pod itself is solid)
	var out: Vector3 = center - pod.global_position
	out.y = 0.0
	var at: Vector3 = pod.global_position + out.normalized() * 3.0 + Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0))
	# a pod beside a wall or a wreck (Meridian's): off the navmesh, step out
	# onto it, or the enemy lands inside the collider and drops through
	var map := get_world_3d().navigation_map
	if NavigationServer3D.map_get_iteration_id(map) > 0:
		var c := NavigationServer3D.map_get_closest_point(map, at)
		if Vector2(c.x - at.x, c.z - at.z).length() > 0.5:
			at = c
		else:
			# at the pod's height it can start under a rise in the ground and
			# drop through the terrain
			at.y = maxf(at.y, c.y)
	e.post = at
	get_parent().add_child(e)
	e.global_position = at + Vector3.UP * 0.5
	e.known_pos = player.global_position
	pod_enemies.append(e)
	released.emit(e)


## Cut off from what feeds it (a sabotage): no reinforcements from now on.
func weaken() -> void:
	if weakened:
		return
	weakened = true
	print("HIVE %s WEAKENED" % id)
	changed.emit(self)


func _on_heart_destroyed(_n: Node) -> void:
	heart_down = true
	unseen = not full_alert
	print("HIVE %s HEART DESTROYED  unseen=%s" % [id, unseen])
	changed.emit(self)


## Where the autotest bot heads (campaign._drive_bot).
func bot_target() -> Vector3:
	if is_complete():
		return center
	if not heart_down:
		return bot_at if bot_at != Vector3.INF else center
	# The marker can be out of sight of an entire guard squad (Frost's
	# fuel tanks). Sweep for defenders instead of waiting for a rush that
	# only starts once the garrison is down to STRAGGLERS.
	var candidates := pod_enemies.duplicate()
	for sq in squads:
		if sq.spawned:
			candidates.append_array(sq.members)
	var nearest := center
	var best := INF
	for e in candidates:
		if _defending(e):
			var d := player.global_position.distance_squared_to(e.global_position)
			if d < best:
				best = d
				nearest = e.global_position
	return nearest


func step_text() -> String:
	if state == "complete":
		return "Cleared"
	if not heart_down:
		var s := "Destroy the hive heart"
		if weakened:
			s += "  ·  cut off"
		elif full_alert and not pods.is_empty():
			s += "  ·  pods %d" % pods.size()
		return s
	return "Kill the garrison: %d left" % garrison_left()


func _on_complete(loading: bool) -> void:
	done = true
	if loading:
		for p in pods + alarms:
			if is_instance_valid(p):
				p.queue_free()
		pods.clear()
		alarms.clear()
		if heart != null and is_instance_valid(heart):
			heart.queue_free()
		heart = null
		heart_down = true
		for sq in squads:
			sq.despawn()
			sq.roster.clear()


func _standard_pacing() -> bool:
	return campaign != null and campaign.difficulty in ["easy", "normal"]


## Leave a route past the outer sentries and keep the heavy at the heart.
func tune_guard(e: Node) -> void:
	if not _standard_pacing():
		return
	if tier > 1:
		# A shot at the perimeter used to pull even the far side of the
		# hive up to 60 m off post before the howler reached an alarm.
		e.watch_radius = guard_watch
		if _heart_spec.distance_to(e.squad.home) < 10.0:
			e.watch_radius = minf(20.0, guard_watch * 0.75)
	if e.type == "sentry":
		e.sentry_range = 25.0 + tier
		e.sentry_burst = 2
	elif e.type == "bulwark":
		e.leash = minf(e.leash, 20.0 + tier)


func _reset() -> void:
	_reserves.clear()
	for e in pod_enemies:
		if is_instance_valid(e):
			e.remove_from_group("enemy")
			e.remove_from_group("aware")
			e.queue_free()
	pod_enemies.clear()
	# Keep the same progress as leaving and returning. Surviving guards
	# fall back to their posts instead of camping the player's last position.
	var retry: bool = _standard_pacing() and player != null and not player.is_alive()
	for sq in squads:
		if retry:
			sq.despawn()
			for member in sq.roster:
				member.erase("at")
		else:
			sq.restore()
	if retry:
		full_alert = false
		_combat_t = 0.0
		alarm_by = ""
	else:
		_grow()
		unseen = false
	print("HIVE %s RESET" % id)


func save_state() -> Dictionary:
	var d := super.save_state()
	if state != "complete":
		# an engaged hive is saved as the player left it: heart and pods
		d["state"] = "dormant"
		d["heart"] = heart.health if heart != null and is_instance_valid(heart) and not heart_down else 0.0
		if heart_down:
			d["heart_down"] = true
			d["unseen"] = unseen
		var alive: Array = []
		for i in _pod_specs.size():
			alive.append(false)
		for p in pods:
			if is_instance_valid(p):
				alive[int(p.get_meta(&"i", 0))] = true
		d["pods"] = alive
		if not _alarm_specs.is_empty():
			var up: Array = []
			for i in _alarm_specs.size():
				up.append(false)
			for a in live_alarms():
				up[int(a.get_meta(&"i", 0))] = true
			d["alarms"] = up
	return d


func load_state(d: Dictionary) -> void:
	super.load_state(d)
	if state == "complete":
		return
	if d.get("heart_down", false) and heart != null:
		heart.queue_free()
		heart = null
		heart_down = true
		unseen = bool(d.get("unseen", false))
	elif d.has("heart") and float(d.heart) > 0.0 and heart != null:
		heart.health = minf(float(d.heart), heart.max_health)
	var alive: Array = d.get("pods", [])
	for p in pods.duplicate():
		var i := int(p.get_meta(&"i", 0))
		if i < alive.size() and not bool(alive[i]):
			pods.erase(p)
			p.queue_free()
	var up: Array = d.get("alarms", [])
	for a in alarms.duplicate():
		var i := int(a.get_meta(&"i", 0))
		if i < up.size() and not bool(up[i]):
			alarms.erase(a)
			a.queue_free()
