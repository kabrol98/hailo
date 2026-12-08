extends "res://scripts/levels/jungle.gd"
## Campaign zone: the jungle, 400 m across. The Jungle Outpost (the wave map's
## bunker courtyard) is the home base in the middle. Ridges split the rest
## into pockets joined by passes: temple ruins to the north-west, the crashed
## craft to the south-east, a landing zone to the south, a creek across the
## south half. Built from the jungle level's own pieces, at zone scale.
##
## Phase 0 greybox: terrain, set pieces, vegetation, a hive at the ruins, a
## holdout at the uplink and a few squads (campaign/director.gd runs them).

const ZONE_HALF := 200.0
const ZONE_GRID_HALF := 240

const HOME := Vector3(0, 0, 0)
const RUINS := Vector3(-120, 0, -112)
const CRASH := Vector3(118, 0, 118)
const LANDING := Vector3(0, 0, 165)
const UPLINK := Vector3(122, 0, -118)
## The hive grown over the temple ruins: heart behind them, pods around.
const HIVE_HEART := Vector3(-122, 0, -128)
const HIVE_PODS := [Vector3(-100, 0, -108), Vector3(-140, 0, -100), Vector3(-112, 0, -138)]
const HOLDOUT_R := 22.0

## Ridges as polylines [points], each with the passes cut through it.
const RIDGE_H := 13.0
var ridges: Array = []
var passes: Array = []
## [from, to] trail segments (the trodden path mask)
var trails: Array = []


func _init() -> void:
	half = ZONE_HALF
	grid_half = ZONE_GRID_HALF
	chunk_size = 64.0
	nav_y = Vector2(-4.0, 34.0)
	grass_scale = 0.5
	player_spawn = Vector3(0, 0.5, 10)


func _layout() -> void:
	_define_zones()
	_terrain()
	_bounds()
	_bunker()
	_towers()
	_courtyard_cover()
	_barrels()
	_ruins(RUINS)
	_crash_site(CRASH, 0.55)
	_landing_pad()
	_objective_sites()
	_creek()
	_interior_trees()
	_rocks()
	_border_jungle()
	_grass()
	_ferns()


func _define_zones() -> void:
	flat_zones = [
		[Vector2(HOME.x, HOME.z - 2), 26.0], [Vector2(-27, 22), 11.0], [Vector2(27, -22), 11.0],
		[Vector2(RUINS.x, RUINS.z), 16.0], [Vector2(CRASH.x, CRASH.z), 16.0],
		[Vector2(LANDING.x, LANDING.z), 14.0], [Vector2(UPLINK.x, UPLINK.z), HOLDOUT_R + 2.0],
	]
	# north ridge with three passes, then two ridges running south from it,
	# which leaves four pockets: north, west, centre (home) and east
	ridges = [
		[Vector2(-215, -58), Vector2(-90, -50), Vector2(-20, -62), Vector2(70, -55), Vector2(215, -60)],
		[Vector2(-66, -55), Vector2(-72, 40), Vector2(-62, 130), Vector2(-70, 215)],
		[Vector2(68, -56), Vector2(74, 30), Vector2(64, 120), Vector2(72, 215)],
	]
	passes = [
		[Vector2(-125, -55), 11.0], [Vector2(5, -58), 12.0], [Vector2(120, -57), 11.0],
		[Vector2(-70, 5), 10.0], [Vector2(-66, 115), 10.0],
		[Vector2(72, 10), 10.0], [Vector2(68, 140), 10.0],
	]
	trails = [
		[Vector2(0, 6), Vector2(5, -58)], [Vector2(5, -58), Vector2(-125, -55)], [Vector2(-125, -55), Vector2(RUINS.x, RUINS.z)],
		[Vector2(5, -58), Vector2(120, -57)], [Vector2(120, -57), Vector2(UPLINK.x, UPLINK.z)],
		[Vector2(0, 6), Vector2(72, 10)], [Vector2(72, 10), Vector2(CRASH.x, CRASH.z)],
		[Vector2(0, 6), Vector2(-70, 5)], [Vector2(-70, 5), Vector2(-130, 40)],
		[Vector2(0, 6), Vector2(LANDING.x, LANDING.z)],
	]
	# a few far-edge entrances, for wave spawns in tests until squads exist
	for p in [Vector3(0, 0, -190), Vector3(190, 0, 0), Vector3(-190, 0, 0), Vector3(0, 0, 190)]:
		spawn_points.append(p)
		flat_zones.append([Vector2(p.x, p.z), 6.0])
	creek_pts = [Vector2(-240, 72), Vector2(-160, 64), Vector2(-100, 76), Vector2(-40, 66), Vector2(20, 74),
		Vector2(80, 64), Vector2(150, 76), Vector2(240, 68)]
	hnoise.seed = 99
	hnoise.frequency = 0.012
	hnoise.fractal_octaves = 4
	hnoise2.seed = 7
	hnoise2.frequency = 0.12


func _ridge_height(p: Vector2) -> float:
	var h := 0.0
	for r in ridges:
		var d := 1e9
		for i in r.size() - 1:
			d = minf(d, _seg_dist(p, r[i], r[i + 1]))
		h = maxf(h, RIDGE_H * (1.0 - smoothstep(3.0, 13.0, d)))
	if h <= 0.0:
		return 0.0
	for ps in passes:
		var c: Vector2 = ps[0]
		var w: float = ps[1]
		h *= smoothstep(w, w + 14.0, p.distance_to(c))
	return h


func _raw_height(x: float, z: float) -> Array:
	var p := Vector2(x, z)
	var h := (hnoise.get_noise_2d(x, z) * 0.5 + 0.5) * 5.0 + hnoise2.get_noise_2d(x, z) * 0.2
	var mask := 1.0
	for fz in flat_zones:
		var d: float = p.distance_to(fz[0])
		mask = minf(mask, smoothstep(fz[1], fz[1] + 14.0, d))
	h *= mask
	h += _ridge_height(p) * (0.85 + 0.3 * (hnoise.get_noise_2d(x * 3.0, z * 3.0) * 0.5 + 0.5))
	var edge := maxf(absf(x), absf(z))
	if edge > half + 2.0:
		h += pow((edge - half - 2.0) / 18.0, 1.5) * 5.0
	var dc := _creek_dist(p)
	# the creek runs in a shallow valley: with the wave map's banks, 5 m of
	# hill noise dropped into the bed over 3.5 m, too steep for the bulwark's
	# navmesh (42 deg) except at a few lucky spots
	h *= lerpf(0.3, 1.0, smoothstep(4.0, 22.0, dc))
	var bed := 1.0 - smoothstep(2.0, 7.0, dc)
	h = lerpf(h, -0.9, bed)
	var wet := 1.0 - smoothstep(3.0, 6.5, dc)
	var path := 0.0
	if edge < half + 4.0:
		for t in trails:
			var d2 := _seg_dist(p, t[0], t[1])
			path = maxf(path, (1.0 - smoothstep(1.2, 3.2, d2)) * 0.9)
		path = maxf(path, (1.0 - smoothstep(10.0, 19.0, p.distance_to(Vector2(0, 4)))) * 0.7)
		path = maxf(path, (1.0 - smoothstep(6.0, 11.0, p.distance_to(Vector2(RUINS.x, RUINS.z)))) * 0.6)
		path = maxf(path, (1.0 - smoothstep(7.0, 12.0, p.distance_to(Vector2(CRASH.x, CRASH.z)))) * 0.75)
		path *= 0.75 + 0.5 * (hnoise2.get_noise_2d(x * 2.0, z * 2.0) * 0.5 + 0.5)
	return [h, clampf(path, 0.0, 1.0), wet]


## Named places every enemy size must be able to walk between
## (tests/zonetest.gd), and where --at=<name> can start the player.
func pois() -> Dictionary:
	var d := {"landing": LANDING, "home": player_spawn, "ruins": RUINS + Vector3(0, 1.2, 0), "crash": CRASH + Vector3(0, 0, 14),
		"uplink": UPLINK, "hive heart": HIVE_HEART + Vector3(0, 0, 4), "hive approach": Vector3(-125, 0, -64),
		"holdout": UPLINK + Vector3(0, 0, 4)}
	for i in passes.size():
		var c: Vector2 = passes[i][0]
		d["pass %d" % i] = Vector3(c.x, 0, c.y)
	return d


## A concrete pad with landing lights where the dropship sets down.
func _landing_pad() -> void:
	var c := LANDING
	_occupy(Vector2(c.x, c.z), Vector2(10, 10))
	_box(Vector3(16, 0.2, 16), c + Vector3.UP * 0.1, mats.concrete, Vector3.ZERO, false)
	for s in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		_light(c + Vector3(s.x * 7.4, 0.35, s.y * 7.4), Color(1.0, 0.55, 0.2), 0.8, 6.0)
	_sandbag_arc(c, 11.0, -0.6, 0.6, 5)


## Keep trees and rocks off the hive's growths and out of the holdout ring.
func _objective_sites() -> void:
	_occupy(Vector2(HIVE_HEART.x, HIVE_HEART.z), Vector2(4, 4))
	for p in HIVE_PODS:
		_occupy(Vector2(p.x, p.z), Vector2(2.5, 2.5))
	_occupy(Vector2(UPLINK.x, UPLINK.z), Vector2(HOLDOUT_R + 2.0, HOLDOUT_R + 2.0))


## Squads for campaign/director.gd (see campaign/squad.gd for the format).
## Facing: yaw 0 looks north (-z), PI south.
func squads() -> Array:
	var r := RUINS
	return [
		# the hive garrison: a gate guard facing the pass, a patrol circling the
		# ruins, and the heart's guard
		{"id": "hive_gate", "home": r + Vector3(0, 0, 12), "leash": 45.0, "members": [
			_m("trooper", r + Vector3(6, 0, 14), PI), _m("trooper", r + Vector3(-6, 0, 14), PI),
			_m("stalker", r + Vector3(0, 0, 16), PI), _m("stalker", r + Vector3(12, 0, 8), PI * 0.75)]},
		{"id": "hive_patrol", "home": r, "leash": 45.0, "members": _patrol(["stalker", "trooper", "trooper"], [
			r + Vector3(22, 0, 0), r + Vector3(0, 0, 22), r + Vector3(-22, 0, 0), r + Vector3(0, 0, -24)])},
		{"id": "hive_core", "home": HIVE_HEART, "leash": 45.0, "members": [
			_m("bulwark", HIVE_HEART + Vector3(0, 0, 6), PI), _m("trooper", HIVE_HEART + Vector3(6, 0, 3), PI * 0.8),
			_m("trooper", HIVE_HEART + Vector3(-6, 0, 3), -PI * 0.8), _m("stalker", HIVE_HEART + Vector3(5, 0, -5), PI * 0.5),
			_m("stalker", HIVE_HEART + Vector3(-5, 0, -5), -PI * 0.5)]},
		# the crashed craft
		{"id": "crash_guard", "home": CRASH, "leash": 40.0, "members": [
			_m("trooper", CRASH + Vector3(-14, 0, 0), PI * 0.5), _m("trooper", CRASH + Vector3(0, 0, -14), 0.0),
			_m("stalker", CRASH + Vector3(14, 0, 4), -PI * 0.5), _m("stalker", CRASH + Vector3(4, 0, 14), PI)]},
		# patrols between objectives
		{"id": "creek_patrol", "home": Vector3(0, 0, 56), "leash": 40.0, "members": _patrol(["stalker", "stalker", "trooper"], [
			Vector3(-40, 0, 56), Vector3(0, 0, 52), Vector3(40, 0, 54)])},
		{"id": "north_patrol", "home": Vector3(60, 0, -82), "leash": 40.0, "members": _patrol(["trooper", "trooper", "stalker"], [
			Vector3(14, 0, -80), Vector3(60, 0, -84), Vector3(112, 0, -78)])},
		{"id": "west_camp", "home": Vector3(-130, 0, 40), "leash": 40.0, "members": [
			_m("trooper", Vector3(-130, 0, 36), PI), _m("stalker", Vector3(-125, 0, 42), PI * 0.6),
			_m("stalker", Vector3(-135, 0, 42), -PI * 0.6)]},
	]


func _m(type: String, post: Vector3, yaw: float) -> Dictionary:
	return {"type": type, "post": post, "yaw": yaw}


## Members walking one route in file: each starts a few metres behind the last.
func _patrol(types: Array, route: Array) -> Array:
	var out: Array = []
	var a: Vector3 = route[0]
	var b: Vector3 = route[1]
	var back := (a - b).normalized()
	for i in types.size():
		out.append({"type": types[i], "post": a + back * (2.5 * i), "yaw": 0.0, "route": route})
	return out


func hives() -> Array:
	return [{"id": "ruins", "center": RUINS + Vector3(0, 0, -6), "radius": 34.0, "heart": HIVE_HEART,
		"pods": HIVE_PODS, "squads": ["hive_gate", "hive_patrol", "hive_core"]}]


func holdouts() -> Array:
	return [{"id": "uplink", "center": UPLINK, "radius": HOLDOUT_R, "waves": 3, "breaches": 4}]
