extends RefCounted
## One physical raiding party. The outpost is each member's guard post.
## The usual return-to-post AI marches there, breaking off to fight on sight.
## A raid stays simulated outside the normal streaming radius so an intercepted
## column cannot respawn at its destination.
const Squad = preload("res://scripts/campaign/squad.gd")
const CAPTURE_RADIUS := 14.0
const CAPTURE_TIME := 45.0
const MAX_MARCH := 210.0
const GARRISON := 2

var party: RefCounted
var target: Vector3
var origin: Vector3
var front: Vector3
var route := PackedVector3Array()
var source := ""
var source_name := ""
var outpost := ""
var training := false
var count := 0
var prep := 0.0
var age := 0.0
var pressure := 0.0
var inside := 0
var paused := false
var _map: RID


func setup(ev: Node, op: Dictionary, hive: Node, intro: bool, saved: Dictionary = {}) -> bool:
	_map = ev.arena.nav_maps[0].map
	if NavigationServer3D.map_get_iteration_id(_map) == 0:
		return false
	target = op.at
	outpost = op.id
	training = intro
	source = saved.get("source", hive.id if hive else "")
	source_name = saved.get("source_name", hive.title if hive else "Outer patrol")
	var from: Vector3 = hive.center if hive else target + Vector3.FORWARD * 90.0
	origin = saved.get("origin", from)
	# A hive centre can be an isolated patch of navmesh on a wreck.
	# Pick a connected staging point facing the destination.
	var bearing := atan2(target.z - origin.z, target.x - origin.x)
	for i in 13:
		var a := bearing + TAU * i / 12.0
		var start := origin if i == 0 else origin + Vector3(cos(a), 0, sin(a)) * 18.0
		start.y = ev.arena.height_at(start.x, start.z)
		route = NavigationServer3D.map_get_path(_map, start, target, true)
		if route.size() >= 2 and route[-1].distance_to(target) < 12.0:
			origin = route[0]
			break
		route.clear()
	if route.is_empty():
		return false
	# The tutorial uses a short approach, even if the last hive is far away.
	if training and not saved.has("origin"):
		var left := 58.0
		for i in range(route.size() - 1, 0, -1):
			origin = route[i].move_toward(route[i - 1], left)
			left -= route[i].distance_to(route[i - 1])
			if left <= 0.0:
				break
		route = NavigationServer3D.map_get_path(_map, origin, target, true)
	count = int(saved.get("count", 3 if intro else clampi(4 + ev.threat(), 5, 7)))
	prep = float(saved.get("prep", 8.0 if intro else 15.0))
	age = float(saved.get("age", 0.0))
	pressure = float(saved.get("pressure", 0.0))
	var members := []
	for i in count:
		var angle := TAU * i / count
		var start := NavigationServer3D.map_get_closest_point(_map, origin + Vector3(cos(angle), 0, sin(angle)) * 3.5)
		members.append({"type": "trooper" if i % 2 == 0 else "stalker", "post": ev._post_round(target, angle),
			"at": start, "elite": "", "yaw": 0.0})
	party = Squad.new({"id": "event.raid", "home": origin, "tier": 1 if intro else ev.threat(), "leash": 38.0, "members": members})
	if saved.has("roster"):
		party.load_state(saved.roster)
		for m in party.roster:
			m.at = saved.positions[int(m.i)]
	front = saved.get("front", origin)
	return true


func _deploy(ev: Node) -> void:
	party.spawn(ev.main.world, ev.player, ev.arena)
	for e in party.members:
		ev.campaign.enemy_spawned(e)
		e.awareness = "return"
		e.goal = e.post


## Return an outcome only when combat or sustained occupation decides it.
func advance(ev: Node, dt: float) -> String:
	paused = ev.occupied()
	if paused:
		party.despawn()
		return ""
	if prep > 0.0:
		prep = maxf(0.0, prep - dt)
		return ""
	if not party.spawned:
		_deploy(ev)
	if party.size() == 0:
		return "cleared"
	age += dt
	inside = 0
	var nearest := INF
	for e in party.members:
		e.think_slow = e.global_position.distance_to(ev.player.global_position) > Squad.FULL
		e.leash_home = e.post if e.global_position.distance_to(target) < 25.0 else front
		var d: float = e.global_position.distance_to(target)
		if d < nearest:
			nearest = d
			front = e.global_position
		if d < CAPTURE_RADIUS:
			inside += 1
	if route.is_empty() or front.distance_to(route[0]) > 6.0:
		route = NavigationServer3D.map_get_path(_map, front, target, true)
	# Two attackers are within a garrison's strength. Break up the column
	# en route and the outpost can finish the defense without the player.
	if not training and party.size() <= GARRISON:
		return "repelled"
	var contested: bool = ev.player.is_alive() and ev.player.global_position.distance_to(target) < 25.0
	var excess := maxi(inside - (0 if training else GARRISON), 0)
	if excess > 0:
		pressure += dt * minf(2.0, excess) * (0.45 if contested else 1.0)
	else:
		pressure = maxf(0.0, pressure - dt)
	if pressure >= CAPTURE_TIME:
		return "overrun"
	if age >= MAX_MARCH:
		return "withdrawn"
	return ""


func save_state() -> Dictionary:
	var positions := PackedVector3Array()
	positions.resize(count)
	for m in party.roster:
		positions[int(m.i)] = m.at
	for e in party.members:
		positions[int(e.get_meta(&"spec").i)] = e.global_position
	return {"outpost": outpost, "source": source, "source_name": source_name, "origin": origin,
		"count": count, "roster": party.save_state(), "positions": positions, "front": front,
		"prep": prep, "age": age, "pressure": pressure, "training": training}


func status() -> String:
	if paused:
		return "Raid paused during objective"
	if prep > 0.0:
		return "Mobilizing  ·  %d s" % ceili(prep)
	if inside > 0:
		return "%d inside  ·  Garrison %d%%" % [inside, ceili(100.0 * (1.0 - pressure / CAPTURE_TIME))]
	return "%d inbound  ·  %d m to base" % [party.size(), roundi(front.distance_to(target))]
