extends "res://scripts/levels/jungle.gd"
## Campaign zone: the jungle, 400 m across. The Jungle Outpost (the wave map's
## bunker courtyard) is the home base in the middle. Ridges split the rest
## into pockets joined by passes: temple ruins to the north-west, the crashed
## craft to the south-east, a landing zone to the south, a creek across the
## south half. Built from the jungle level's own pieces, at zone scale.
##
## Objectives (campaign/campaign.gd builds them): hives at the temple ruins
## and the crashed craft, a holdout at the relay station, uplinks in the west
## and east pockets, and minor sites between them. The landing zone's
## recorder starts the story and reveals the uplinks' surroundings.

const Growth = preload("res://scripts/environment/growth.gd")

const ZONE_HALF := 200.0
const ZONE_GRID_HALF := 240

const HOME := Vector3(0, 0, 0)
const RUINS := Vector3(-120, 0, -112)
const CRASH := Vector3(118, 0, 118)
const LANDING := Vector3(0, 0, 165)
const RELAY := Vector3(122, 0, -118)
## The hive grown over the temple ruins: heart behind them, pods around.
const HIVE_HEART := Vector3(-122, 0, -128)
const HIVE_PODS := [Vector3(-100, 0, -108), Vector3(-140, 0, -100), Vector3(-112, 0, -138)]
## The hive grown out of the crashed craft.
const CRASH_HEART := Vector3(114, 0, 100)
const CRASH_PODS := [Vector3(138, 0, 112), Vector3(100, 0, 126), Vector3(128, 0, 138)]
## Alarm spores: a howler that reaches one puts its hive on full alert.
const HIVE_ALARMS := [Vector3(-134, 0, -116), Vector3(-112, 0, -126)]
const CRASH_ALARMS := [Vector3(134, 0, 104), Vector3(100, 0, 110)]
const HOLDOUT_R := 33.0
## Uplink masts, each in a clearing.
const UPLINK_W := Vector3(-128, 0, 8)
const UPLINK_E := Vector3(130, 0, -14)
## Minor sites.
const POD_CREEK := Vector3(36, 0, 104)
const NEST_N := Vector3(-42, 0, -96)
const NEST_E := Vector3(106, 0, 50)
const CACHE_W := Vector3(-160, 0, -22)
const CACHE_NE := Vector3(166, 0, -162)
const INTEL_LZ := Vector3(12, 0, 158)
const INTEL_RUINS := Vector3(-112, 0, -71)
## The third hive, grown over a spring in the north pocket.
const SPRING := Vector3(30, 0, -160)
const SPRING_HEART := Vector3(34, 0, -174)
const SPRING_PODS := [Vector3(50, 0, -150), Vector3(12, 0, -150), Vector3(46, 0, -180)]
const SPRING_ALARMS := [Vector3(18, 0, -166), Vector3(44, 0, -162)]
## More recorders: the Kestrel's flight recorder by the wreck, the relay
## crew's logbook, and a scout's recorder looking down on the spring.
const INTEL_CRASH := Vector3(94, 0, 142)
const INTEL_RELAY := Vector3(118, 0, -90)
const INTEL_SPRING := Vector3(4, 0, -122)
## The apex arena: the Brood Mother's nest, a flat clearing ringed by the
## pillars of an older temple in the south-west pocket (campaign/apex.gd).
const APEX := Vector3(-138, 0, 146)
const APEX_R := 26.0
const SeedCrate = preload("res://scripts/cutscene/seed_crate.gd")
var seed_crate: Node3D
## The feet of the pillars still standing round her nest.
var lair_pillars: Array[Vector3] = []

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
	_uplink_masts()
	_objective_sites()
	_relay_yard()
	_apex_arena()
	_creek()
	_interior_trees()
	_rocks()
	_border_jungle()
	_lair_trees()   # after the rest: a tree more moves every rock placed later
	_grass()
	_ferns()


func _trail_segments() -> Array:
	return trails


func _define_zones() -> void:
	flat_zones = [
		[Vector2(SPRING.x, SPRING.z), 17.0],
		[Vector2(HOME.x, HOME.z - 2), 26.0], [Vector2(-27, 22), 11.0], [Vector2(27, -22), 11.0],
		[Vector2(RUINS.x, RUINS.z), 16.0], [Vector2(CRASH.x, CRASH.z), 16.0],
		[Vector2(LANDING.x, LANDING.z), 14.0], [Vector2(RELAY.x, RELAY.z), HOLDOUT_R + 2.0],
		[Vector2(UPLINK_W.x, UPLINK_W.z), 11.0], [Vector2(UPLINK_E.x, UPLINK_E.z), 11.0],
		[Vector2(POD_CREEK.x, POD_CREEK.z), 7.0], [Vector2(NEST_N.x, NEST_N.z), 8.0], [Vector2(NEST_E.x, NEST_E.z), 8.0],
		[Vector2(APEX.x, APEX.z), APEX_R + 6.0],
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
		[Vector2(5, -58), Vector2(120, -57)], [Vector2(120, -57), Vector2(RELAY.x, RELAY.z)],
		[Vector2(0, 6), Vector2(72, 10)], [Vector2(72, 10), Vector2(CRASH.x, CRASH.z)],
		[Vector2(0, 6), Vector2(-70, 5)], [Vector2(-70, 5), Vector2(-130, 40)],
		[Vector2(0, 6), Vector2(LANDING.x, LANDING.z)],
		[Vector2(5, -58), Vector2(SPRING.x - 4, SPRING.z + 18)],
		[Vector2(-66, 115), Vector2(APEX.x + 24, APEX.z - 8)],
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
		# nothing grows where she drags herself about
		var lair := p.distance_to(Vector2(APEX.x, APEX.z)) + 5.0 * hnoise2.get_noise_2d(x * 0.9 + 40.0, z * 0.9)
		path = maxf(path, 1.0 - smoothstep(14.0, 23.0, lair))
	return [h, clampf(path, 0.0, 1.0), wet]


## Named places every enemy size must be able to walk between
## (tests/zonetest.gd), and where --at=<name> can start the player.
func pois() -> Dictionary:
	var d := {"landing": LANDING, "home": player_spawn, "ruins": RUINS + Vector3(0, 1.2, 0), "crash": CRASH + Vector3(0, 0, 14),
		"relay": RELAY, "hive heart": HIVE_HEART + Vector3(0, 0, 4), "hive approach": Vector3(-125, 0, -64),
		"holdout": RELAY + Vector3(0, 0, 4), "crash heart": CRASH_HEART + Vector3(0, 0, -4), "uplink west": UPLINK_W + Vector3(0, 0, 4),
		"uplink east": UPLINK_E + Vector3(0, 0, 4), "creek pod": POD_CREEK + Vector3(0, 0, 4), "north nest": NEST_N,
		"east nest": NEST_E, "west cache": CACHE_W + Vector3(0, 0, 2), "relay cache": CACHE_NE + Vector3(0, 0, 2),
		"lz recorder": INTEL_LZ + Vector3(0, 0, 2), "ruins recorder": INTEL_RUINS + Vector3(0, 0, 2),
		"apex": APEX + Vector3(8, 0, 8), "apex approach": APEX + Vector3(50, 0, -16),
		"spring": SPRING + Vector3(0, 0, 14), "spring heart": SPRING_HEART + Vector3(0, 0, 4),
		"crash recorder": INTEL_CRASH + Vector3(0, 0, 2), "relay recorder": INTEL_RELAY + Vector3(0, 0, 2),
		"spring recorder": INTEL_SPRING + Vector3(0, 0, 2)}
	# howlers run to the alarm spores
	for i in HIVE_ALARMS.size():
		d["ruins alarm %d" % i] = HIVE_ALARMS[i] + Vector3(0, 0, 1.5)
	for i in CRASH_ALARMS.size():
		d["crash alarm %d" % i] = CRASH_ALARMS[i] + Vector3(0, 0, 1.5)
	for i in SPRING_ALARMS.size():
		d["spring alarm %d" % i] = SPRING_ALARMS[i] + Vector3(0, 0, 1.5)
	for i in passes.size():
		var c: Vector2 = passes[i][0]
		d["pass %d" % i] = Vector3(c.x, 0, c.y)
	return d


## A concrete pad with landing lights where the dropship sets down.
func _landing_pad() -> void:
	var c := LANDING
	_occupy(Vector2(c.x, c.z), Vector2(10, 10))
	_box(Vector3(16, 0.2, 16), c + Vector3.UP * 0.1, Shaders.deck_material(true), Vector3.ZERO, false)
	FieldKit.new().landing(deco, c)
	for s in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		_light(c + Vector3(s.x * 7.4, 0.35, s.y * 7.4), Color(1.0, 0.55, 0.2), 0.8, 6.0)
	_sandbag_arc(c, 11.0, -0.6, 0.6, 5)


## Relay masts beside the uplink rings (built with the level so the navmesh
## bakes round them).
func _uplink_masts() -> void:
	if not mats.has("beacon"):
		var beacon := StandardMaterial3D.new()
		beacon.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		beacon.albedo_color = Color(4.0, 0.4, 0.2)
		mats["beacon"] = beacon
	for u in [UPLINK_W, UPLINK_E]:
		var base := Vector3(u.x - 3.5, height_at(u.x - 3.5, u.z - 3.5), u.z - 3.5)
		_occupy(Vector2(u.x, u.z), Vector2(10, 10))
		_radio_mast(base, 16.0, false)
		_box(Vector3(1.6, 0.4, 1.6), base + Vector3.UP * 0.2, mats.concrete)


## Keep trees and rocks off the hives' growths, the sites and the holdout ring.
func _objective_sites() -> void:
	_occupy(Vector2(HIVE_HEART.x, HIVE_HEART.z), Vector2(4, 4))
	_occupy(Vector2(CRASH_HEART.x, CRASH_HEART.z), Vector2(4, 4))
	_occupy(Vector2(SPRING_HEART.x, SPRING_HEART.z), Vector2(4, 4))
	for p in HIVE_PODS + CRASH_PODS + SPRING_PODS + SPRING_ALARMS + [POD_CREEK]:
		_occupy(Vector2(p.x, p.z), Vector2(2.5, 2.5))
	for p in [CACHE_W, CACHE_NE, INTEL_LZ, INTEL_RUINS, INTEL_CRASH, INTEL_RELAY, INTEL_SPRING]:
		_occupy(Vector2(p.x, p.z), Vector2(2.0, 2.0))
	_occupy(Vector2(RELAY.x, RELAY.z), Vector2(HOLDOUT_R + 2.0, HOLDOUT_R + 2.0))


## Two hard flanks and staggered firing positions facing the northern ridge.
## The south lane remains clear for the logbook and the captured station.
func _relay_yard() -> void:
	_lamp_posts([RELAY + Vector3(-10, 0, -9), RELAY + Vector3(10, 0, 11)], Color(1.0, 0.83, 0.59))
	for side in [-1, 1]:
		var freight := RELAY + Vector3(side * 13, 0, side * 3)
		_container(freight, PI * 0.5, mats.metal_dark)
		if side < 0:
			_radio_mast(freight + Vector3.UP * 2.6, 16.0, false, mats.metal)
		for i in 4:
			_box(Vector3(1.5, 1.05, 0.7), RELAY + Vector3(side * (3.25 + 1.5 * i), 0.52, -8 + side), mats.sandbag)
		for i in 3:
			_box(Vector3(1.5, 1.05, 0.7), RELAY + Vector3(side * (6 + 1.5 * i), 0.52, 11), mats.sandbag)
		for i in 3:
			var pos := Vector3(side * (5.8 + 1.46 * (i % 2)), 0.72 + 1.45 * floori(i / 2.0), -2)
			_box(Vector3(1.45, 1.45, 1.45), RELAY + pos, mats.crate)
		_ammo_cache("human" if side < 0 else "alien", RELAY + Vector3(side * 7, 0, 9))


## The Brood Mother's nest: a flat, open floor for her to move on (bosses
## don't use the navmesh), a membrane where she sleeps with egg clusters round
## it, and broken temple pillars on the rim, outside her reach. Its own random
## stream, so the rest of the zone's scatter doesn't depend on it.
func _apex_arena() -> void:
	var c := APEX
	var ar := RandomNumberGenerator.new()
	ar.seed = 4417
	_occupy(Vector2(c.x, c.z), Vector2(APEX_R + 8.0, APEX_R + 8.0))
	# The game's random stream must not move: the enemy skin the membrane used
	# to wear took one of these for its pulse.
	randf_range(1.8, 2.8)
	var gy := height_at(c.x, c.z)
	# the nest: a membrane sheet with a rolled rim, reaching out to its six
	# clutches (no collider; it's flat)
	var nest := Growth.plant(deco, "nest", Color(1.0, 0.3, 0.6))
	nest.position = Vector3(c.x, gy, c.z)
	nest.set_instance_shader_parameter("rate", 1.3)
	for i in 14 * 3:   # what its rim used to take from this stream
		ar.randf_range(0.0, 1.0)
	# the Kestrel's crate, beside her with a hand on it: where her waking
	# (scripts/cutscene/brood_wakes.gd) finds it, in the way she faces here
	var facing := atan2(-1.0, 0.35)
	var beside := Vector3(c.x, 0, c.z) + Basis(Vector3.UP, facing) * Vector3(2.85, 0, -3.95)
	seed_crate = SeedCrate.build(deco, Vector3(beside.x, height_at(beside.x, beside.z) - 0.05, beside.z), facing + PI * 0.5 + deg_to_rad(62.0))
	# egg clusters on the nest's edge, knee high
	var spin := RandomNumberGenerator.new()
	spin.seed = 4418
	var clutch := {"egg_whole": [] as Array[Transform3D], "egg_slack": [] as Array[Transform3D], "egg_hatched": [] as Array[Transform3D]}
	for k in 6:
		var a := TAU * k / 6.0 + 0.4
		var p := c + Vector3(cos(a) * 10.5, 0, sin(a) * 10.5)
		for e in 6:
			var off := Vector3(ar.randf_range(-0.7, 0.7), 0, ar.randf_range(-0.7, 0.7))
			var sz := ar.randf_range(0.16, 0.24)
			var age: String = ["egg_whole", "egg_whole", "egg_slack", "egg_whole", "egg_hatched", "egg_slack"][(k * 7 + e) % 6]
			clutch[age].append(Transform3D(Basis(Vector3.UP, spin.randf() * TAU).scaled(Vector3.ONE * sz * 1.25), Vector3(p.x + off.x, gy + 0.02, p.z + off.z)))
	for age: String in clutch:
		Growth.scatter(deco, age, Color(0.7, 1.0, 0.25), clutch[age]).set_instance_shader_parameter("rate", 0.9 if age != "egg_hatched" else 0.0)
	for a in [0.4, 0.4 + PI]:
		var l := OmniLight3D.new()
		l.light_color = Color(0.7, 1.0, 0.3)
		l.light_energy = 1.4
		l.omni_range = 10.0
		l.omni_attenuation = 1.4
		l.position = c + Vector3(cos(a) * 10.5, gy + 1.2, sin(a) * 10.5)
		deco.add_child(l)
	_lair_floor(c, gy)
	# the old temple's pillars on the rim, some fallen; a gap to the east,
	# where the trail from the pass comes in
	for i in 16:
		var a := TAU * i / 16.0
		if absf(angle_difference(a, -0.3)) < 0.35:
			continue
		var r := APEX_R + 5.0 + ar.randf_range(-0.6, 0.8)
		var p := c + Vector3(cos(a) * r, 0, sin(a) * r)
		var py := height_at(p.x, p.z)
		if ar.randf() < 0.3:
			# toppled: a drum lying on the ground, cover for the player
			_box(Vector3(1.1, 1.1, ar.randf_range(3.0, 4.5)), Vector3(p.x, py + 0.5, p.z), mats.stone, Vector3(0, -a + ar.randf_range(-0.4, 0.4), 0))
			continue
		var h := ar.randf_range(2.5, 7.0)
		lair_pillars.append(Vector3(p.x, py, p.z))
		_box(Vector3(1.3, 0.5, 1.3), Vector3(p.x, py + 0.25, p.z), mats.stone)
		_box(Vector3(1.0, h, 1.0), Vector3(p.x, py + 0.5 + h / 2, p.z), mats.stone, Vector3(0, ar.randf() * 0.4, 0))
		if h > 4.0:
			_box(Vector3(1.4, 0.3, 1.4), Vector3(p.x, py + 0.5 + h + 0.15, p.z), mats.stone)
			_deco_mesh(canopies[i % 3], fern_mat, Vector3(p.x, py + 0.8 + h, p.z), Vector3(0.8, 0.35, 0.8))
		for v in ar.randi_range(1, 2):
			var vl := ar.randf_range(1.0, h * 0.8)
			_deco_mesh(m_cyl, mats.vine, Vector3(p.x + ar.randf_range(-0.5, 0.5), py + 0.5 + h - vl * 0.5, p.z + 0.52), Vector3(0.03, vl, 0.03), Vector3.ZERO, null, false)


## What spreads from the nest: roots feeling their way over the bare earth, on
## a random stream of their own.
func _lair_floor(c: Vector3, gy: float) -> void:
	var lr := RandomNumberGenerator.new()
	lr.seed = 90210
	var roots: Array[Transform3D] = []
	for i in 22:
		var a := TAU * (i + lr.randf_range(-0.3, 0.3)) / 22.0
		if absf(angle_difference(a, -0.33)) < 0.3:   # the way in
			continue
		var out := Vector3(cos(a), 0, sin(a))
		var size := lr.randf_range(0.8, 1.7)
		var turn := Basis(Vector3.UP, atan2(out.x, out.z) + lr.randf_range(-0.6, 0.6))
		roots.append(Transform3D(turn.scaled(Vector3(size, size * 0.8, size)), c + out * lr.randf_range(9.5, 15.0) + Vector3.UP * (gy - c.y + 0.02)))
	Growth.scatter(deco, "tendril", Color(1.0, 0.3, 0.6), roots).set_instance_shader_parameter("rate", 0.8)


## The big old trees that close the nest in.
func _lair_trees() -> void:
	if not plant_pass:
		return
	var c := APEX
	var lr := RandomNumberGenerator.new()
	lr.seed = 90211
	for i in 26:
		var a := TAU * (i + lr.randf_range(-0.35, 0.35)) / 26.0
		if absf(angle_difference(a, -0.3)) < 0.45:
			continue
		var d := APEX_R + (9.5 if i % 2 == 0 else 14.5) + lr.randf_range(-0.8, 2.0)
		var at := Vector3(c.x + cos(a) * d, 0.0, c.z + sin(a) * d)
		if absf(at.x) > half - 2.0 or absf(at.z) > half - 2.0:
			continue
		# the nest keeps a square clear; past its circle, the corners are ours
		var corner := absf(at.x - c.x) < APEX_R + 7.0 and absf(at.z - c.z) < APEX_R + 7.0
		if not corner and not _is_free(Vector2(at.x, at.z), 2.0):
			continue
		at.y = height_at(at.x, at.z)
		var r := lr.randf_range(0.7, 1.05)
		var body := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var trunk := CylinderShape3D.new()
		trunk.radius = r
		trunk.height = 16.0
		cs.shape = trunk
		cs.position.y = 6.0
		body.add_child(cs)
		body.position = at
		body.set_meta(&"surface", &"wood")
		nav_region.add_child(body)
		site.fig(at, r, lr.randf_range(1.15, 1.6), a)
		_occupy(Vector2(at.x, at.z), Vector2(1.5, 1.5))


## Squads for campaign/director.gd (see campaign/squad.gd for the format).
## Facing: yaw 0 looks north (-z), PI south.
func squads() -> Array:
	var r := RUINS
	return [
		# the hive garrison (the campaign's first, so the smallest: 12; a
		# full alert on normal was a wall the bot never got past): a gate
		# guard facing the pass (with a howler, who
		# runs for an alarm spore when it sees you), two sentries flanking the
		# way in, a patrol circling the ruins, and the heart's guard (its
		# warden elite tethers the bulwark and troopers round the heart)
		{"id": "hive_gate", "home": r + Vector3(0, 0, 12), "leash": 45.0, "members": [
			_m("trooper", r + Vector3(6, 0, 14), PI), _m("trooper", r + Vector3(-6, 0, 14), PI),
			_m("stalker", r + Vector3(0, 0, 16), PI), _m("stalker", r + Vector3(12, 0, 8), PI * 0.75),
			_m("howler", r + Vector3(6, 0, 18), PI)]},
		{"id": "hive_sentries", "home": r + Vector3(0, 0, 18), "leash": 45.0, "members": [
			_m("sentry", r + Vector3(-10, 0, 18), PI), _m("sentry", r + Vector3(10, 0, 18), PI)]},
		{"id": "hive_patrol", "home": r, "leash": 45.0, "members": _patrol(["stalker", "trooper"], [
			r + Vector3(22, 0, 0), r + Vector3(0, 0, 22), r + Vector3(-22, 0, 0), r + Vector3(0, 0, -24)])},
		{"id": "hive_core", "home": HIVE_HEART, "leash": 45.0, "members": [
			_m("bulwark", HIVE_HEART + Vector3(0, 0, 6), PI),
			_m("trooper", HIVE_HEART + Vector3(6, 0, 3), PI * 0.8).merged({"elite": "warden"}),
			_m("trooper", HIVE_HEART + Vector3(-6, 0, 3), -PI * 0.8)]},
		# the crashed craft: its guard (a howler among them, and a splitter
		# elite), and two sentries covering the trail in from the north-west
		{"id": "crash_guard", "home": CRASH, "leash": 40.0, "members": [
			_m("trooper", CRASH + Vector3(-14, 0, 0), PI * 0.5), _m("trooper", CRASH + Vector3(0, 0, -14), 0.0),
			_m("stalker", CRASH + Vector3(14, 0, 4), -PI * 0.5).merged({"elite": "splitter"}),
			_m("stalker", CRASH + Vector3(4, 0, 14), PI), _m("howler", CRASH + Vector3(-10, 0, -10), PI * 0.25)]},
		{"id": "crash_sentries", "home": CRASH + Vector3(-12, 0, -30), "leash": 40.0, "members": [
			_m("sentry", CRASH + Vector3(-20, 0, -26), 0.4), _m("sentry", CRASH + Vector3(-4, 0, -34), 0.4)]},
		# sentries on the east uplink's approach from the pass
		{"id": "uplink_east_sentries", "home": UPLINK_E + Vector3(-22, 0, -1), "leash": 30.0, "members": [
			_m("sentry", UPLINK_E + Vector3(-24, 0, 8), 1.8), _m("sentry", UPLINK_E + Vector3(-20, 0, -10), 1.8)]},
		# patrols between objectives
		{"id": "creek_patrol", "home": Vector3(0, 0, 56), "leash": 40.0, "members": _patrol(["stalker", "stalker", "trooper"], [
			Vector3(-40, 0, 56), Vector3(0, 0, 52), Vector3(40, 0, 54)])},
		{"id": "north_patrol", "home": Vector3(60, 0, -82), "leash": 40.0, "members": _patrol(["trooper", "trooper", "stalker"], [
			Vector3(14, 0, -80), Vector3(60, 0, -84), Vector3(112, 0, -78)])},
		{"id": "west_camp", "home": Vector3(-130, 0, 40), "leash": 40.0, "members": [
			_m("trooper", Vector3(-130, 0, 36), PI), _m("stalker", Vector3(-125, 0, 42), PI * 0.6),
			_m("stalker", Vector3(-135, 0, 42), -PI * 0.6)]},
		# the crash hive's heart guard (crash_guard holds the craft itself)
		{"id": "crash_core", "home": CRASH_HEART, "leash": 40.0, "members": [
			_m("bulwark", CRASH_HEART + Vector3(0, 0, 6), PI), _m("trooper", CRASH_HEART + Vector3(6, 0, 2), PI * 0.7),
			_m("trooper", CRASH_HEART + Vector3(-6, 0, 2), -PI * 0.7)]},
		# the spring hive: a gate on the trail up from the middle pass, two
		# sentries, a howler, and the heart's guard
		{"id": "spring_gate", "home": SPRING + Vector3(-4, 0, 16), "leash": 40.0, "members": [
			_m("trooper", SPRING + Vector3(-10, 0, 18), PI * 0.9), _m("trooper", SPRING + Vector3(2, 0, 20), PI),
			_m("stalker", SPRING + Vector3(-4, 0, 24), PI), _m("howler", SPRING + Vector3(8, 0, 8), PI * 0.8)]},
		{"id": "spring_sentries", "home": SPRING + Vector3(0, 0, 8), "leash": 40.0, "members": [
			_m("sentry", SPRING + Vector3(-16, 0, 10), PI * 0.85), _m("sentry", SPRING + Vector3(14, 0, 12), PI * 1.1)]},
		{"id": "spring_core", "home": SPRING_HEART, "leash": 40.0, "members": [
			_m("bulwark", SPRING_HEART + Vector3(0, 0, 7), PI), _m("trooper", SPRING_HEART + Vector3(7, 0, 3), PI * 0.8),
			_m("lancer", SPRING_HEART + Vector3(-8, 0, 2), -PI * 0.8)]},
		# minor sites
		{"id": "pod_guard", "home": POD_CREEK, "leash": 35.0, "members": [
			_m("stalker", POD_CREEK + Vector3(5, 0, -4), 0.0), _m("stalker", POD_CREEK + Vector3(-5, 0, -4), 0.0),
			_m("trooper", POD_CREEK + Vector3(0, 0, 6), PI)]},
		{"id": "nest_north", "home": NEST_N, "leash": 35.0, "members": [
			_m("lancer", NEST_N + Vector3(3, 0, 0), PI), _m("lancer", NEST_N + Vector3(-3, 0, 2), PI * 0.8),
			_m("trooper", NEST_N + Vector3(0, 0, 6), PI)]},
		{"id": "nest_east", "home": NEST_E, "leash": 35.0, "members": [
			_m("lancer", NEST_E + Vector3(0, 0, -3), PI * 0.5), _m("lancer", NEST_E + Vector3(3, 0, 3), PI),
			_m("stalker", NEST_E + Vector3(-5, 0, 0), -PI * 0.5)]},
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


# ---------------------------------------------------------------- objectives
# campaign.gd prefixes ids with "jungle.<kind>." ("ruins" -> jungle.hive.ruins),
# and `reveals` entries with "jungle.".

func hives() -> Array:
	return [
		{"id": "ruins", "title": "Temple Hive", "center": RUINS + Vector3(0, 0, -6), "radius": 34.0, "heart": HIVE_HEART,
			"pods": HIVE_PODS, "alarms": HIVE_ALARMS, "squads": ["hive_gate", "hive_sentries", "hive_patrol", "hive_core"],
			"outpost": {"name": "Temple Outpost", "at": RUINS + Vector3(0, 0, 16)}},
		# bot_at: east of the heart; from the centre the wreck's nose hides it
		{"id": "crash", "title": "Crash Hive", "center": CRASH + Vector3(0, 0, 2), "radius": 32.0, "heart": CRASH_HEART,
			"bot_at": CRASH_HEART + Vector3(8, 0, 3),
			"pods": CRASH_PODS, "alarms": CRASH_ALARMS, "squads": ["crash_guard", "crash_sentries", "crash_core"],
			"outpost": {"name": "Crash Site Outpost", "at": CRASH + Vector3(0, 0, 14)}},
		{"id": "spring", "title": "Spring Hive", "center": SPRING + Vector3(2, 0, -4), "radius": 30.0, "heart": SPRING_HEART,
			"pods": SPRING_PODS, "alarms": SPRING_ALARMS, "squads": ["spring_gate", "spring_sentries", "spring_core"],
			"outpost": {"name": "Spring Outpost", "at": SPRING + Vector3(-4, 0, 14)}},
	]


func holdouts() -> Array:
	return [{"id": "relay", "title": "Relay Station", "center": RELAY, "radius": HOLDOUT_R,
		"breaches": 3, "groups": [[5, ""], [7, ""], [9, "bulwark"]],
		"breach_points": [RELAY + Vector3(-15, 0, -23), RELAY + Vector3(15, 0, -23), RELAY + Vector3(27, 0, 6)],
		"outpost": {"name": "Relay Station", "at": RELAY + Vector3(0, 0, 6)}}]


func uplinks() -> Array:
	return [
		{"id": "west", "title": "West Uplink", "center": UPLINK_W, "revealed": true,
			"reveals": ["hive.ruins", "nest.north", "cache.west", "intel.ruins", "intel.spring"],
			"approaches": [UPLINK_W + Vector3(0, 0, 36), UPLINK_W + Vector3(-34, 0, -10), UPLINK_W + Vector3(30, 0, -20)]},
		{"id": "east", "title": "East Uplink", "center": UPLINK_E, "revealed": true,
			"reveals": ["hive.crash", "holdout.relay", "nest.east", "cache.relay", "intel.crash", "intel.relay"],
			"approaches": [UPLINK_E + Vector3(0, 0, 38), UPLINK_E + Vector3(34, 0, -8), UPLINK_E + Vector3(-20, 0, -26)]},
	]


func sites() -> Array:
	return [
		{"id": "landing", "kind": "intel", "title": "Landing Zone Recorder", "center": INTEL_LZ, "revealed": true,
			"reveals": ["pod.creek"], "text": [
				"COMMAND: Verdant Hold, this is Command. The outpost is the last thing we hold in this jungle.",
				"COMMAND: The Thorn have rooted two hives out there, at the temple and on the wreck of the Kestrel.",
				"COMMAND: Get the relay uplinks back online, west and east. They'll show you what we're up against.",
				"COMMAND: And a seed pod came down by the creek last night. Burn it before it takes."]},
		{"id": "creek", "kind": "pod", "title": "Creek Seed Pod", "center": POD_CREEK, "squads": ["pod_guard"]},
		{"id": "north", "kind": "nest", "title": "North Lancer Nest", "center": NEST_N, "squads": ["nest_north"]},
		{"id": "east", "kind": "nest", "title": "Creek Lancer Nest", "center": NEST_E, "squads": ["nest_east"]},
		{"id": "west", "kind": "cache", "title": "West Supply Cache", "center": CACHE_W},
		{"id": "relay", "kind": "cache", "title": "Relay Supply Cache", "center": CACHE_NE},
		{"id": "ruins", "kind": "intel", "title": "Temple Recorder", "center": INTEL_RUINS, "reveals": ["cache.relay", "apex.brood"], "text": [
			"SGT. OKAFOR: Third day at the temple. The growths in the old shrine are spreading.",
			"SGT. OKAFOR: They don't sleep, but they're slow to notice. Keep low and they'll walk right past you.",
			"SGT. OKAFOR: We stashed what we had left at the relay station, north-east. If anyone hears this, it's yours."]},
		{"id": "crash", "kind": "intel", "title": "Kestrel Flight Recorder", "center": INTEL_CRASH, "text": [
			"PILOT: Kestrel to Verdant Hold, we're hit, going down short of the outpost. Something came up out of the canopy at us.",
			"PILOT: It's in the hull. It's growing in the hull. The cargo bay is full of it.",
			"PILOT: If anyone finds this: the seed stock we were carrying. Don't let them have the seed stock."]},
		{"id": "relay", "kind": "intel", "title": "Relay Logbook", "center": INTEL_RELAY, "reveals": ["hive.spring"], "text": [
			"CPL. VANCE: Day nine at the relay. Readings from the spring up north are off the scale. The water's gone milky.",
			"CPL. VANCE: The growths there feed the others. Cut it out and the whole north side starves.",
			"CPL. VANCE: We're pulling back to the outpost tonight. Leaving the beacon up so someone can hold this place again."]},
		{"id": "spring", "kind": "intel", "title": "Scout's Recorder", "center": INTEL_SPRING, "reveals": ["hive.spring"], "text": [
			"SCOUT REYES: Eyes on the spring. The Thorn are packed in round it like it's a well.",
			"SCOUT REYES: There's a big one in the south-west they all answer to. The old temple crew called it the Brood Mother.",
			"SCOUT REYES: Kill her and they'll stop coming. That's the word, anyway. Command wants her key for the dropship routes."]},
	]


## The jungle's apex hunt: the Brood Mother in her nest (campaign/apex.gd,
## campaign/bosses/brood_mother.gd). Hidden until the Temple Recorder plays.
func apex() -> Dictionary:
	return {"id": "brood", "title": "The Brood Mother", "center": APEX, "radius": APEX_R, "boss": "brood_mother",
		"yaw": atan2(-1.0, 0.35), "unlock": "brood_launcher", "cores": 10,
		"scenes": {"start": "brood_wakes", "end": "what_she_guarded"}, "scene_props": {"crate": seed_crate, "pillars": lair_pillars}}


## Held from the start: the bunker and the landing pad.
## Spots where the coarse zone navmesh floats ~1 m over the ground, each with
## a post to walk to (tests/zonetest.gd): the creek bed and the slope below
## the crash site, where enemies were found circling.
func hollows() -> Array:
	return [[Vector3(60.4, 0, 65.0), Vector3(48.5, 0, 55.7)], [Vector3(64.7, 0, 131.3), Vector3(52.0, 0, 131.5)]]


func outposts() -> Array:
	return [{"id": "home", "name": "Jungle Outpost", "at": Vector3(0, 0, 8)},
		{"id": "landing", "name": "Landing Zone", "at": LANDING + Vector3(0, 0, -4), "pad": true}]


# ---------------------------------------------------------------- world events
# Data for campaign/events.gd, blight.gd and hazards.gd.

## Blight pockets (campaign/blight.gd): polygons on the ground plane (x, z),
## each owned by the objective whose completion clears it ("hive.ruins").
## The ridges split them: the temple hive holds the north-west and the west
## pocket, the crash hive the north-east and the east, and the creek pod the
## low ground south of home. Home's own pocket was never blighted.
func blight_pockets() -> Array:
	return [
		{"id": "temple", "name": "Temple", "hive": "hive.ruins", "poly": [Vector2(-200, -200), Vector2(-68, -200),
			Vector2(-68, 200), Vector2(-200, 200)]},
		{"id": "spring", "name": "Spring", "hive": "hive.spring", "poly": [Vector2(-68, -200), Vector2(70, -200),
			Vector2(70, -58), Vector2(-68, -58)]},
		{"id": "crash", "name": "Crash site", "hive": "hive.crash", "poly": [Vector2(70, -200), Vector2(200, -200),
			Vector2(200, 200), Vector2(70, 200)]},
		{"id": "creek", "name": "Creek", "hive": "pod.creek", "poly": [Vector2(-68, 40), Vector2(70, 40),
			Vector2(70, 200), Vector2(-68, 200)]},
	]


## Spore fog (the jungle's hazard, campaign/hazards.gd): patches of low fog in
## the creek bed and the hollows, [centre, radius]. Inside one, below its top
## (3 m over the ground at its centre), sight ranges halve for both sides.
func spore_fog() -> Array:
	return [[Vector3(-150, 0, 66), 18.0], [Vector3(-98, 0, 75), 15.0], [Vector3(-40, 0, 66), 17.0],
		[Vector3(52, 0, 68), 16.0], [Vector3(108, 0, 70), 17.0], [Vector3(165, 0, 74), 15.0],
		[Vector3(64, 0, 131), 11.0]]


## Optional introduction to defense at the home terminal.
func world_events() -> Dictionary:
	return {"first_night": {"outpost": "home", "title": "First Night", "center": Vector3(0, 0, 3)}}
