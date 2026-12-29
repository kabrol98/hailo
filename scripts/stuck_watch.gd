extends Node
## Autotest helper: watches every live enemy and reports the ones that stop
## getting anywhere, plus waves that stop getting cleared. Each enemy is
## reported at most once, as one of:
##   STUCK <type> at (x, y, z)  (still: ...)   moved under 1 m in 10 s while
##       not attacking and not in attack range of a player it can see
##   STUCK <type> at (x, y, z)  (jitter: ...)  stayed within 3 m for 20 s
##       while not attacking (catches back-and-forth wobble over 1 m)
##   STUCK <type> at (x, y, z)  (wedged: ...)  stayed within 2 m for 30 s,
##       attacking or not, while more than 4 m from the player and heading
##       for a goal more than 2 m away (catches an enemy wedged in a doorway
##       that can still see and shoot the player)
##   STUCK <type> at (x, y, z)  (fell: ...)    left the map: outside the
##       arena walls or well below the terrain
## and, once per stall:
##   STALL wave N: no kill in 90 s with K alive ...: <type at (x, y, z)>, ...
##       nobody died and no enemy engaged the player (in sight and in range,
##       or within 4 m) for 90 s: the wave can't be finished. A bot that is
##       just losing the fight (on nightmare, with only its sidearm left, it
##       can't out-shoot the troopers' shields) doesn't count.
##   STALL wave N: last K enemies alive 120 s without a kill ...
##       the wave has nothing left to spawn and its last one or two enemies
##       outlive 120 s while the player has ammo, even if they're shooting at
##       it (waves.gd pulls stragglers within 14 m, so they should die fast).
## main.gd adds the counts to the AUTOTEST DONE line as stuck=N stalls=M.
## Each line also says how far the enemy is from its navmesh (off-nav enemies
## are on a prop or fell off the mesh) and whether a path from its spot
## reaches the player. Typical causes: a doorway or overhang lower than the
## enemy, a gap narrower than it, a prop it climbed, or a navmesh island.

const LongPath = preload("res://scripts/long_path.gd")
const Weapons = preload("res://scripts/weapons.gd")

const SAMPLE := 0.5
## Every [radius m, window s, ignores attacking?, name]: an enemy that stays
## within radius of an anchor for window seconds is stuck. The anchor resets
## whenever it leaves the circle (or, unless the tier ignores it, while it is
## attacking / holding in range).
const TIERS := [
	[1.0, 10.0, false, "still"],
	[3.0, 20.0, false, "jitter"],
	[2.0, 30.0, true, "wedged"],
]
## Wedged ignores attacking but not melee contact: an enemy this close to the
## player is where it wants to be (as is one whose goal is under its feet).
const CONTACT := 4.0
## A wave in which nobody dies and no enemy engages the player for this long,
## while enemies are alive, has stalled.
const STALL := 90.0
## The last STRAGGLERS enemies of a wave living this long without a kill,
## while the player has ammo, also stall it.
const STRAGGLE := 120.0
const STRAGGLERS := 2
## Below the terrain by more than this, or this far past the arena's edge,
## an enemy has fallen out of the map.
const FALL_DEPTH := 3.0
const EDGE := 61.0

var player: Node3D
## Optional: the arena (height_at) and waves (wave number) for richer reports.
var arena: Node3D
var waves: Node
## enemy instance id -> one [anchor position, game time at the anchor] per tier
var _track := {}
## enemy instance ids already reported, -> "type at (x, y, z) (why)"
var reported := {}
var stalls := 0
var _t := 0.0
var _sample_t := 0.0
var _last_kills := -1
## last time someone died or an enemy engaged the player
var _quiet_since := 0.0
## last kill, or the last time the wave wasn't down to armed-against stragglers
var _straggle_since := 0.0
var _stalled := false


func _physics_process(delta: float) -> void:
	_t += delta
	_sample_t -= delta
	if _sample_t > 0.0:
		return
	_sample_t = SAMPLE
	var enemies: Array = []
	var seen := {}
	for e in get_tree().get_nodes_in_group("enemy"):
		if not e.alive:
			continue
		enemies.append(e)
		var id: int = e.get_instance_id()
		seen[id] = true
		if reported.has(id):
			continue
		var pos: Vector3 = e.global_position
		if _fell(pos):
			_report(e, "fell", 0.0, 0.0)
			continue
		if not _track.has(id):
			_track[id] = []
			for tier in TIERS:
				_track[id].append([pos, _t])
		var busy := _busy(e)
		# wedged only counts while the enemy is trying to get somewhere: near
		# the player, or with its goal at its feet (a sniper on a perch), it
		# is where it wants to be
		var settled: bool = not _alive_player() or _flat_dist(e) < CONTACT or _flat(e.goal - pos) < 2.0 \
			or (e.aware and e.think_slow)   # campaign: 2 Hz updates far from the player
		for i in TIERS.size():
			var tier: Array = TIERS[i]
			var a: Array = _track[id][i]
			var held: bool = settled if tier[2] else busy
			if held or pos.distance_to(a[0]) >= float(tier[0]):
				_track[id][i] = [pos, _t]
			elif _t - float(a[1]) >= float(tier[1]):
				_report(e, tier[3], pos.distance_to(a[0]), _t - float(a[1]))
				break
	for id in _track.keys():
		if not seen.has(id):
			_track.erase(id)
	# campaign squads aren't part of any wave
	_watch_stall(enemies.filter(func(e): return not e.aware))


func _report(e: Node, why: String, moved: float, secs: float) -> void:
	var pos: Vector3 = e.global_position
	var where := "(%.1f, %.1f, %.1f)" % [pos.x, pos.y, pos.z]
	reported[e.get_instance_id()] = "%s at %s (%s)" % [e.type, where, why]
	print("STUCK %s at %s  (%s: moved %.2f m in %.0f s, state=%s, %.1f m from the player at %s, %s%s)" % [
		e.type, where, why, moved, secs, e.state, _flat_dist(e) if _alive_player() else -1.0,
		player.global_position.snapped(Vector3.ONE * 0.1) if _alive_player() else "-", _nav_note(e), _crowd(e)])


## STALL: enemies alive, but for STALL seconds nobody has died and none of
## them has engaged the player, or the wave is down to its last stragglers and
## they've outlived STRAGGLE seconds against an armed player. Uses the
## player's kill count, so it only means something while the player lives.
func _watch_stall(enemies: Array) -> void:
	if not _alive_player() or enemies.is_empty():
		_quiet_since = _t
		_straggle_since = _t
		_stalled = false
		return
	var kills: int = player.kills
	if kills != _last_kills:
		_last_kills = kills
		_quiet_since = _t
		_straggle_since = _t
		_stalled = false
	for e in enemies:
		var d := _flat_dist(e)
		if d < CONTACT or (e.los and d <= e.max_range):
			_quiet_since = _t
			break
	var stragglers: bool = waves != null and waves.to_spawn.is_empty() and enemies.size() <= STRAGGLERS and _armed()
	if not stragglers:
		_straggle_since = _t
	var why := ""
	if _t - _quiet_since >= STALL:
		why = "no kill and nobody in range of the player in %.0f s, %d alive" % [STALL, enemies.size()]
	elif _t - _straggle_since >= STRAGGLE:
		why = "last %d alive %.0f s without a kill" % [enemies.size(), STRAGGLE]
	if _stalled or why == "":
		return
	_stalled = true
	stalls += 1
	var who: Array = []
	for e in enemies:
		var p: Vector3 = e.global_position
		who.append("%s at (%.1f, %.1f, %.1f) %.0f m away, %s, %s, goal %.0f m off, %s" % [e.type, p.x, p.y, p.z, _flat_dist(e),
			e.state, "sees the player" if e.los else "no line of sight", _flat(e.goal - p), _nav_note(e)])
	print("STALL wave %s: %s (player at %s, guns %s, holding %s): %s" % [
		str(waves.wave) if waves else "?", why, player.global_position.snapped(Vector3.ONE * 0.1),
		_guns(), player.weapons[player.current].id, "; ".join(who)])


## False once every gun the player carries is empty.
func _armed() -> bool:
	for w in player.get("weapons"):
		if not Weapons.is_empty(w):
			return true
	return false


## The player's guns and their ammo, e.g. "rifle 12+40, plasma 35%".
func _guns() -> String:
	var out: Array = []
	for w in player.get("weapons"):
		if w.has("mag"):
			out.append("%s %d+%d" % [w.id, w.ammo, w.reserve])
		elif w.has("battery"):
			out.append("%s %d%%" % [w.id, roundi(float(w.battery) * 100.0)])
	return ", ".join(out)


## ", against <type> (d m), ..." for the enemies close enough to be pushing
## this one away (enemy._separation), or "" when it has room.
func _crowd(e: Node) -> String:
	var near: Array = []
	for o in get_tree().get_nodes_in_group("enemy"):
		if o == e or not o.alive:
			continue
		var d := _flat(o.global_position - e.global_position)
		if d < e.radius + o.radius + 0.6:
			near.append("%s %s %.1f m" % [o.type, o.state, d])
	return (", against " + ", ".join(near)) if not near.is_empty() else ""


func _fell(pos: Vector3) -> bool:
	# a campaign zone is bigger than a wave arena (arena.half)
	var edge := EDGE if arena == null else maxf(EDGE, float(arena.get("half")) + 1.0)
	if absf(pos.x) > edge or absf(pos.z) > edge:
		return true
	return arena != null and pos.y < arena.height_at(pos.x, pos.z) - FALL_DEPTH


## "offnav=X m" (distance to the enemy's navmesh) and whether a path from
## there reaches the player's spot on that navmesh.
func _nav_note(e: Node) -> String:
	var map: RID = e.agent.get_navigation_map()
	if NavigationServer3D.map_get_iteration_id(map) == 0:
		return "nav not ready"
	var on := NavigationServer3D.map_get_closest_point(map, e.global_position)
	var note := "offnav=%.1f m" % on.distance_to(e.global_position)
	if _alive_player():
		var goal := NavigationServer3D.map_get_closest_point(map, player.global_position)
		var path := LongPath.between(map, on, goal)
		var ok := not path.is_empty() and path[path.size() - 1].distance_to(goal) < 1.5
		note += ", path to player %s" % ("ok" if ok else "NONE")
	return note


## True while standing still is expected: winding up or firing an attack, or
## holding position within attack range of a player it can see.
func _busy(e: Node) -> bool:
	if not _alive_player():
		return true
	if e.slam_t > 0.0 or e.wind_t > 0.0 or e.charge_t > 0.0 or e.burst_left > 0 or e.leaping:
		return true
	# campaign: standing guard, at a patrol stop, waiting where the player was
	# last seen, or updating at 2 Hz far from the player
	if e.aware and (e.think_slow or ((e.awareness != "combat" or not e.los) and e.agent.is_navigation_finished())):
		return true
	var d := _flat_dist(e)
	if d < CONTACT:
		return true   # melee / slam range
	return e.los and d <= e.max_range


func _alive_player() -> bool:
	return player != null and is_instance_valid(player) and player.is_alive()


func _flat_dist(e: Node) -> float:
	return _flat(player.global_position - e.global_position)


func _flat(v: Vector3) -> float:
	return Vector2(v.x, v.z).length()
