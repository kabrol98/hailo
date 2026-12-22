extends "res://scripts/levels/desert.gd"
## Campaign zone: the desert, 400 m across, tier 2. The Desert Relay (the wave
## map's walled station and yard, at the origin) is the main installation in
## the middle: a capstone holdout. Canyon walls split the rest into five
## pockets joined by passes: the landing zone in the west (the edge nearest the
## jungle), the sandstone ruins and the Lancer Spire's mesa in the north, the
## buried dropship in the east and an old pumping station in the south. The
## outer ring is canyon cliff. Built from the desert level's own pieces.
##
## Objectives (campaign/campaign.gd builds them): hives at the ruins, the
## dropship and the pumping station; the relay holdout; uplinks in the west
## and east pockets; two sabotage sites (campaign/sabotage.gd), one feeding
## the Lancer Spire and one the dropship hive; nests, a seed pod, caches and
## recorders between them. Sandstorms roll through by day (hazards.gd).

const ZONE_HALF := 200.0
const ZONE_GRID_HALF := 240

const LANDING := Vector3(-165, 0, 30)
## The Desert Relay: the wave map's station sits at the origin; the holdout's
## beacon stands in the yard in front of it.
const RELAY := Vector3(0, 0, 8)
const HOLDOUT_R := 24.0
## The sandstone ruins hive (north pocket): heart behind the colonnade.
const RUINS_Z := Vector3(-30, 0, -140)
const RUINS_HEART := Vector3(-32, 0, -162)
const RUINS_PODS := [Vector3(-8, 0, -138), Vector3(-52, 0, -132), Vector3(-16, 0, -168)]
const RUINS_ALARMS := [Vector3(-48, 0, -150), Vector3(-12, 0, -154)]
## The buried dropship hive (east pocket).
const WRECK_Z := Vector3(140, 0, 35)
const WRECK_HEART := Vector3(152, 0, 16)
const WRECK_PODS := [Vector3(122, 0, 42), Vector3(146, 0, 56), Vector3(162, 0, 30)]
const WRECK_ALARMS := [Vector3(126, 0, 20), Vector3(160, 0, 46)]
## The pumping station hive (south pocket): heart in the yard behind the pump
## house.
const PUMPS := Vector3(10, 0, 148)
const PUMPS_HEART := Vector3(8, 0, 166)
const PUMPS_PODS := [Vector3(-12, 0, 150), Vector3(30, 0, 158), Vector3(22, 0, 130)]
const PUMPS_ALARMS := [Vector3(-6, 0, 134), Vector3(26, 0, 172)]
## Uplink masts.
const UPLINK_W := Vector3(-140, 0, -85)
const UPLINK_E := Vector3(150, 0, 140)
## The Lancer Spire's mesa (north-east): a flat top MESA_H m up, reached by a
## ramp from the west-south-west. The spire stands in the middle on a plinth,
## its three shield pylons round it.
const APEX := Vector3(132, 0, -140)
const APEX_R := 24.0
const MESA_R := 30.0
const MESA_H := 9.0
const RAMP_DIR := Vector2(-0.97, 0.243)
const RAMP_LEN := 30.0
const RAMP_HW := 6.0
const PYLON_R := 13.0
const PYLON_BASE := Vector3(2.4, 0.9, 2.4)
## Sabotage: the spire's root conduits west of the mesa, and the hatchery
## that feeds the dropship hive.
const SAB_ROOTS := Vector3(68, 0, -176)
const SAB_ROOTS_T := [Vector3(56, 0, -168), Vector3(72, 0, -190), Vector3(82, 0, -170)]
const SAB_HATCH := Vector3(160, 0, -30)
const SAB_HATCH_T := [Vector3(148, 0, -22), Vector3(170, 0, -18), Vector3(164, 0, -44)]
## Minor sites.
const NEST_N := Vector3(40, 0, -92)
const NEST_S := Vector3(-45, 0, 132)
const POD_W := Vector3(-130, 0, 130)
const CACHE_W := Vector3(-176, 0, -168)
const CACHE_E := Vector3(178, 0, 86)
const INTEL_LZ := Vector3(-150, 0, 42)
const INTEL_RELAY := Vector3(16, 0, 32)
const INTEL_RUINS := Vector3(-6, 0, -120)
const INTEL_WRECK := Vector3(116, 0, 54)
const INTEL_PUMPS := Vector3(-14, 0, 122)

## Canyon walls, as polylines, and the passes cut through them.
const RIDGE_H := 17.0
var ridges: Array = []
var passes: Array = []
## Free-standing mesas: [centre (x, z), radius, height]
var mesas: Array = []
## [from, to] trail segments (the trodden path mask)
var trails: Array = []


func _init() -> void:
	half = ZONE_HALF
	grid_half = ZONE_GRID_HALF
	chunk_size = 64.0
	# ridge and mesa tops (17 m and up) stay out of the bake: nothing walks there
	nav_y = Vector2(-3.0, 14.0)
	grass_scale = 0.5
	player_spawn = LANDING + Vector3(0, 0.5, -6)


func _layout() -> void:
	_define_zones()
	_terrain()
	_bounds()
	_station()
	_towers()
	_yard()
	_barrels()
	_ruins(RUINS_Z)
	_ruins_court()
	_wreck(WRECK_Z)
	_pump_station()
	_landing_pad()
	_uplink_masts()
	_spire_mesa()
	_objective_sites()
	_wadi()
	_rocks()
	_hoodoos()
	_dead_trees()
	_cacti()
	_scrub()
	_grass()


# ---------------------------------------------------------------- terrain

func _define_zones() -> void:
	flat_zones = [
		[Vector2(0, -2), 30.0], [Vector2(-24, -20), 9.0], [Vector2(24, 18), 9.0],
		[Vector2(RELAY.x, RELAY.z), HOLDOUT_R + 2.0],
		[Vector2(RUINS_Z.x, RUINS_Z.z - 8), 26.0], [Vector2(WRECK_Z.x + 6, WRECK_Z.z + 4), 26.0],
		[Vector2(PUMPS.x + 6, PUMPS.z + 4), 28.0],
		[Vector2(LANDING.x, LANDING.z), 15.0], [Vector2(UPLINK_W.x, UPLINK_W.z), 12.0], [Vector2(UPLINK_E.x, UPLINK_E.z), 12.0],
		[Vector2(SAB_ROOTS.x, SAB_ROOTS.z), 22.0], [Vector2(SAB_HATCH.x, SAB_HATCH.z), 22.0],
		[Vector2(NEST_N.x, NEST_N.z), 9.0], [Vector2(NEST_S.x, NEST_S.z), 9.0], [Vector2(POD_W.x, POD_W.z), 10.0],
		[Vector2(CACHE_W.x, CACHE_W.z), 5.0], [Vector2(CACHE_E.x, CACHE_E.z), 5.0],
	]
	# four canyon walls: the west wall runs the zone's length; the north, east
	# and south walls box the centre, leaving five pockets
	ridges = [
		[Vector2(-78, -215), Vector2(-72, -120), Vector2(-82, -20), Vector2(-74, 60), Vector2(-80, 150), Vector2(-76, 215)],
		[Vector2(-76, -62), Vector2(-10, -70), Vector2(60, -60), Vector2(130, -68), Vector2(215, -62)],
		[Vector2(82, -62), Vector2(76, 20), Vector2(86, 100), Vector2(80, 215)],
		[Vector2(-76, 84), Vector2(-20, 90), Vector2(40, 80), Vector2(82, 86)],
	]
	passes = [
		[Vector2(-74, -128), 11.0], [Vector2(-79, 22), 12.0], [Vector2(-78, 140), 11.0],
		[Vector2(-12, -68), 12.0], [Vector2(122, -66), 11.0],
		[Vector2(78, 10), 12.0], [Vector2(84, 128), 11.0],
		[Vector2(-30, 88), 11.0], [Vector2(36, 82), 12.0],
	]
	mesas = [
		[Vector2(-125, -20), 13.0, 15.0], [Vector2(48, 46), 11.0, 12.0], [Vector2(-42, -30), 10.0, 13.0],
		[Vector2(112, 98), 12.0, 14.0], [Vector2(60, 170), 11.0, 13.0], [Vector2(-62, -178), 10.0, 14.0],
	]
	var ramp_foot := Vector2(APEX.x, APEX.z) + RAMP_DIR * (MESA_R + RAMP_LEN)
	var rl := Vector2(RELAY.x, RELAY.z + 6)
	trails = [
		[Vector2(LANDING.x, LANDING.z), Vector2(-79, 22)], [Vector2(-79, 22), rl],
		[rl, Vector2(-12, -68)], [Vector2(-12, -68), Vector2(-14, -96)], [Vector2(-14, -96), Vector2(RUINS_Z.x + 2, RUINS_Z.z + 16)],
		[Vector2(-12, -68), Vector2(NEST_N.x, NEST_N.z)], [Vector2(NEST_N.x, NEST_N.z), ramp_foot],
		[Vector2(122, -66), ramp_foot], [Vector2(ramp_foot.x - 4, ramp_foot.y - 6), Vector2(SAB_ROOTS.x, SAB_ROOTS.z + 6)],
		[rl, Vector2(78, 10)], [Vector2(78, 10), Vector2(WRECK_Z.x - 16, WRECK_Z.z)],
		[Vector2(WRECK_Z.x, WRECK_Z.z - 14), Vector2(122, -66)], [Vector2(WRECK_Z.x + 8, WRECK_Z.z - 14), Vector2(SAB_HATCH.x, SAB_HATCH.z + 8)],
		[rl, Vector2(36, 82)], [Vector2(36, 82), Vector2(PUMPS.x + 4, PUMPS.z - 12)],
		[rl, Vector2(-30, 88)], [Vector2(-30, 88), Vector2(NEST_S.x, NEST_S.z)],
		[Vector2(LANDING.x, LANDING.z), Vector2(-78, 140)], [Vector2(-78, 140), Vector2(-30, 88)],
		[Vector2(LANDING.x + 10, LANDING.z - 10), Vector2(UPLINK_W.x, UPLINK_W.z + 10)], [Vector2(UPLINK_W.x, UPLINK_W.z), Vector2(-74, -128)],
		[Vector2(-74, -128), Vector2(RUINS_Z.x - 14, RUINS_Z.z + 4)],
		[Vector2(84, 128), Vector2(UPLINK_E.x - 8, UPLINK_E.z)], [Vector2(84, 128), Vector2(WRECK_Z.x - 4, WRECK_Z.z + 16)],
	]
	# a few far-edge entrances, for wave spawns in tests
	for p in [Vector3(0, 0, -186), Vector3(186, 0, 0), Vector3(-186, 0, -40), Vector3(0, 0, 186)]:
		spawn_points.append(p)
		flat_zones.append([Vector2(p.x, p.z), 6.0])
	# the dry riverbed winds across the north pocket
	wadi_pts = [Vector2(-80, -104), Vector2(-50, -100), Vector2(-22, -110), Vector2(8, -102), Vector2(30, -112), Vector2(62, -104)]
	dune_noise.seed = 141
	dune_noise.frequency = 0.018
	dune_noise.fractal_octaves = 3
	hnoise2.seed = 15
	hnoise2.frequency = 0.15
	cliff_noise.seed = 177
	cliff_noise.frequency = 0.03
	cliff_noise.fractal_octaves = 4


## 0..1: how much of a canyon wall stands at `p` (passes cut it to 0).
func _ridge_amount(p: Vector2) -> float:
	var a := 0.0
	for r in ridges:
		var d := 1e9
		for i in r.size() - 1:
			d = minf(d, _seg_dist(p, r[i], r[i + 1]))
		if d < 12.0:
			a = maxf(a, 1.0 - smoothstep(3.0, 11.0, d))
	if a <= 0.0:
		return 0.0
	for ps in passes:
		var c: Vector2 = ps[0]
		var w: float = ps[1]
		a *= smoothstep(w, w + 14.0, p.distance_to(c))
	return a


## Mesas, the Spire's with its ramp.
func _mesa_height(p: Vector2) -> float:
	var h := 0.0
	for m in mesas:
		var c: Vector2 = m[0]
		var r: float = m[1]
		var d := p.distance_to(c)
		if d > r + 9.0:
			continue
		# ragged rims
		var ang := (p - c).angle()
		var rr := r * (1.0 + 0.12 * cliff_noise.get_noise_2d(cos(ang) * 40.0 + c.x, sin(ang) * 40.0 + c.y))
		h = maxf(h, (float(m[2]) + cliff_noise.get_noise_2d(p.x * 2.0, p.y * 2.0) * 1.2) * (1.0 - smoothstep(rr, rr + 5.0, d)))
	var ac := Vector2(APEX.x, APEX.z)
	var da := p.distance_to(ac)
	if da < MESA_R + RAMP_LEN + 10.0:
		var top := MESA_H * (1.0 - smoothstep(MESA_R, MESA_R + 5.0, da))
		var rel := p - ac
		var along := rel.dot(RAMP_DIR) - (MESA_R - 1.0)
		var across := absf(rel.dot(Vector2(-RAMP_DIR.y, RAMP_DIR.x)))
		if along > -4.0 and along < RAMP_LEN + 2.0:
			var rh := MESA_H * clampf(1.0 - along / RAMP_LEN, 0.0, 1.0)
			# flanks at ~32°: walkable, so nobody knocked off the side is
			# stranded under the ramp (the bot was: its path started overhead)
			rh *= 1.0 - clampf((across - RAMP_HW) / maxf(rh * 1.6, 0.5), 0.0, 1.0)
			top = maxf(top, rh)
		h = maxf(h, top)
	return h


func _raw_height(x: float, z: float) -> Array:
	var p := Vector2(x, z)
	# dunes: long ridges stretched across the wind, plus small ripples
	var d := dune_noise.get_noise_2d(x * 0.7, z * 1.6) * 0.5 + 0.5
	var h := pow(d, 1.6) * 4.0 + hnoise2.get_noise_2d(x, z) * 0.12
	var mask := 1.0
	for fz in flat_zones:
		var fd: float = p.distance_to(fz[0])
		if fd < fz[1] + 12.0:
			mask = minf(mask, smoothstep(fz[1], fz[1] + 12.0, fd))
	h *= mask
	# sand drifted up against the dropship's hull
	h += (1.0 - smoothstep(2.0, 8.0, p.distance_to(Vector2(WRECK_Z.x - 4.5, WRECK_Z.z + 3.0)))) * 1.7
	# dry riverbed
	var dw := _wadi_dist(p)
	h = lerpf(h, -0.6, 1.0 - smoothstep(2.0, 5.0, dw))
	var wet := 1.0 - smoothstep(3.0, 6.5, dw)
	# canyon walls and mesas
	var ra := _ridge_amount(p)
	if ra > 0.0:
		h = maxf(h, ra * (RIDGE_H + cliff_noise.get_noise_2d(x, z) * 5.0))
	h = maxf(h, _mesa_height(p))
	# the canyon rim all round
	var edge := maxf(absf(x), absf(z))
	var cliff := smoothstep(half - 8.0, half + 4.0, edge)
	if cliff > 0.0:
		var top := 20.0 + cliff_noise.get_noise_2d(x, z) * 6.0 + (edge - half) * 0.2
		h = lerpf(h, maxf(h, top), cliff)
	var path := 0.0
	if edge < half - 2.0 and ra < 0.3:
		for t in trails:
			var d2 := _seg_dist(p, t[0], t[1])
			if d2 < 3.5:
				path = maxf(path, (1.0 - smoothstep(1.2, 3.2, d2)) * 0.85)
		path = maxf(path, (1.0 - smoothstep(9.0, 17.0, p.distance_to(Vector2(0, 6)))) * 0.65)
		path *= 0.7 + 0.6 * (hnoise2.get_noise_2d(x * 2.0, z * 2.0) * 0.5 + 0.5)
	return [h, clampf(path, 0.0, 1.0), wet]


## Scatter stays off the canyon walls, mesas and steep ground.
func _ground_ok(p: Vector2) -> bool:
	var h := height_at(p.x, p.y)
	if h > 4.5:
		return false
	var sx := height_at(p.x + 1.0, p.y) - height_at(p.x - 1.0, p.y)
	var sz := height_at(p.x, p.y + 1.0) - height_at(p.x, p.y - 1.0)
	return absf(sx) + absf(sz) < 1.6


# ---------------------------------------------------------------- set pieces

## The hive's court round the ruins: broken walls and more fallen columns,
## enough cover to work through the garrison.
func _ruins_court() -> void:
	var c := RUINS_Z
	for w in [[Vector3(-14, 0, -6), 0.0, 7.0], [Vector3(14, 0, -10), 0.0, 6.0], [Vector3(-12, 0, 12), PI / 2, 5.0],
			[Vector3(16, 0, 8), PI / 2, 4.5], [Vector3(12, 0, -22), 0.0, 9.0]]:
		var p: Vector3 = c + w[0]
		var len: float = w[2]
		var hgt := rng.randf_range(1.4, 2.6)
		_box(Vector3(len, hgt, 0.9), Vector3(p.x, height_at(p.x, p.z) + hgt * 0.5, p.z), mats.stone, Vector3(0, w[1], 0))
		_occupy(Vector2(p.x, p.z), Vector2(len * 0.5 + 1.0, len * 0.5 + 1.0))
	for k in 6:
		var a := TAU * k / 6.0 + 0.3
		var p := c + Vector3(cos(a) * 18.0, 0, sin(a) * 15.0)
		if Vector2(p.x - RUINS_HEART.x, p.z - RUINS_HEART.z).length() < 6.0:
			continue
		var hgt := rng.randf_range(2.0, 6.0)
		_cyl(0.55, hgt, Vector3(p.x, height_at(p.x, p.z) + hgt * 0.5, p.z), mats.stone)
		_occupy(Vector2(p.x, p.z), Vector2(1.5, 1.5))


## The pumping station: a pump house built from the outpost kit, a water
## tower, pipe runs and a fuel tank, all in the south pocket.
func _pump_station() -> void:
	var c := PUMPS
	var b := {"x": c.x, "z": c.z, "hx": 6.0, "hz": 4.5, "mat": mats.concrete}
	_occupy(Vector2(c.x, c.z), Vector2(8, 7))
	_shell(b)
	b.merge({"sign": "BASIN   /   PUMPS", "number": "P"})
	FieldKit.new().station(deco, b, "desert")
	_box(Vector3(12, 0.12, 9), Vector3(c.x, 0.06, c.z), mats.concrete, Vector3.ZERO, false)
	_awning(b, mats.canvas, Color(1.0, 0.75, 0.45), 1.0)
	# the pump inside
	_cyl(0.9, 1.6, Vector3(c.x - 2.5, 0.8, c.z - 1.5), mats.olive)
	_box(Vector3(1.6, 1.0, 1.0), Vector3(c.x + 2.5, 0.5, c.z - 2.4), mats.metal_dark)
	_light(Vector3(c.x, 3.0, c.z), Color(1.0, 0.85, 0.6), 1.0, 9.0)
	# water tower east of the house: four legs, the tank 5 m up (above any
	# enemy), a ladder
	var t := c + Vector3(16, 0, -6)
	for s in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		_box(Vector3(0.3, 5.4, 0.3), t + Vector3(s.x * 1.5, 2.7, s.y * 1.5), mats.metal_dark)
	_cyl(2.2, 3.2, t + Vector3(0, 7.0, 0), mats.metal)
	_cyl(2.4, 0.3, t + Vector3(0, 8.75, 0), mats.metal_dark, false)
	_occupy(Vector2(t.x, t.z), Vector2(3, 3))
	# pipe runs along the ground from the house to the tower and away west
	_cyl(0.35, 8.0, c + Vector3(10.5, 0.4, -6), mats.olive, true, Vector3(0, 0, PI / 2))
	_cyl(0.35, 10.0, c + Vector3(-13, 0.4, -6), mats.olive, true, Vector3(0, 0, PI / 2))
	_occupy(Vector2(c.x - 13, c.z - 6), Vector2(5.5, 1.0))
	_occupy(Vector2(c.x + 10.5, c.z - 6), Vector2(4.5, 1.0))
	_crate_stacks([c + Vector3(-8, 0, 8), c + Vector3(14, 0, 10)])
	_lamp_posts([c + Vector3(-7, 0, -8), c + Vector3(8, 0, -9)], Color(1.0, 0.8, 0.55))


## A concrete pad with landing lights where the dropship sets down.
func _landing_pad() -> void:
	var c := LANDING
	_occupy(Vector2(c.x, c.z), Vector2(10, 10))
	_box(Vector3(16, 0.2, 16), c + Vector3.UP * 0.1, Shaders.deck_material(true), Vector3.ZERO, false)
	FieldKit.new().landing(deco, c)
	for s in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		_light(c + Vector3(s.x * 7.4, 0.35, s.y * 7.4), Color(1.0, 0.55, 0.2), 0.8, 6.0)
	_sandbag_arc(c, 11.0, -0.6, 0.6, 5)
	_container(c + Vector3(-6, 0, 15), 0.1, mats.olive)


## Relay masts beside the uplink rings (built with the level so the navmesh
## bakes round them).
func _uplink_masts() -> void:
	for u in [UPLINK_W, UPLINK_E]:
		var base := Vector3(u.x - 3.5, height_at(u.x - 3.5, u.z - 3.5), u.z - 3.5)
		_occupy(Vector2(u.x, u.z), Vector2(10, 10))
		_radio_mast(base, 16.0, false)
		_box(Vector3(1.6, 0.4, 1.6), base + Vector3.UP * 0.2, mats.concrete)
		_dish(Vector3(u.x + 5.0, height_at(u.x + 5.0, u.z - 5.0), u.z - 5.0), 0.8, 16)


## The Lancer Spire's mesa top: the plinth the spire grows from and the three
## pylon plinths (solid, so the navmesh keeps clear of what apex.gd grows
## there), slabs of rock for cover from its beams, Thorn spikes round the rim,
## a supply crate by the top of the ramp.
func _spire_mesa() -> void:
	var c := Vector3(APEX.x, MESA_H, APEX.z)
	var ar := RandomNumberGenerator.new()
	ar.seed = 5521
	_occupy(Vector2(c.x, c.z), Vector2(MESA_R + 4.0, MESA_R + 4.0))
	_cyl(3.4, 1.4, c + Vector3.UP * 0.5, mats.rock)
	for p in pylons():
		_box(PYLON_BASE, Vector3(p.x, MESA_H + 0.3, p.z), mats.stone)
	# cover: low slabs between the ramp and the spire, and round the rim
	for k in 7:
		var a := atan2(RAMP_DIR.y, RAMP_DIR.x) + (k - 3) * 0.55 + ar.randf_range(-0.1, 0.1)
		var r := 20.0 + ar.randf_range(-1.5, 2.0)
		var p := c + Vector3(cos(a) * r, 0, sin(a) * r)
		var sz := Vector3(ar.randf_range(2.2, 3.4), ar.randf_range(1.2, 1.7), ar.randf_range(0.9, 1.4))
		_box(sz, p + Vector3.UP * (sz.y * 0.5 - 0.1), mats.rock, Vector3(0, -a + PI / 2 + ar.randf_range(-0.3, 0.3), 0))
	var skin := Shaders.enemy_skin(Color(0.25, 0.08, 0.12), Color(1.0, 0.25, 0.5), 2.0)
	for k in 18:
		var a := TAU * k / 18.0 + ar.randf_range(-0.08, 0.08)
		if absf(angle_difference(a, atan2(RAMP_DIR.y, RAMP_DIR.x))) < 0.45:
			continue
		var r := MESA_R - 1.5
		var base := c + Vector3(cos(a) * r, 0, sin(a) * r)
		for j in 2:
			var hgt := ar.randf_range(1.4, 3.2)
			_deco_mesh(m_cone, skin, base + Vector3(ar.randf_range(-0.8, 0.8), hgt * 0.45, ar.randf_range(-0.8, 0.8)),
				Vector3(0.3, hgt, 0.3), Vector3(ar.randf_range(-0.3, 0.3), 0, ar.randf_range(-0.3, 0.3)), null, false)
	_ammo_cache("human", spire_cache(), 0.4)


## The three plinth tops bake as isolated islands. A trooper on one
## strafes from edge to edge without ever getting a path back down.
## Keep the solid slab but exclude its top from both navigation maps.
func _extend_nav_source(src: NavigationMeshSourceGeometryData3D) -> void:
	var dx := Vector3.RIGHT * (PYLON_BASE.x * 0.5)
	var dz := Vector3.BACK * (PYLON_BASE.z * 0.5)
	for p: Vector3 in pylons():
		var corners := PackedVector3Array([p - dx - dz, p + dx - dz, p + dx + dz, p - dx + dz])
		src.add_projected_obstruction(corners, MESA_H + 0.5, 1.0, true)


## The human ammo cache on the Spire's mesa, by the top of the ramp.
func spire_cache() -> Vector3:
	var c := Vector3(APEX.x, MESA_H, APEX.z)
	return c + Vector3(RAMP_DIR.x, 0, RAMP_DIR.y) * (MESA_R - 6.0) + Vector3(-RAMP_DIR.y, 0, RAMP_DIR.x) * 7.0


## Where the Spire's shield pylons stand (on the mesa top).
func pylons() -> Array:
	var out: Array = []
	for i in 3:
		var a := atan2(RAMP_DIR.y, RAMP_DIR.x) + PI / 3.0 + TAU * i / 3.0
		out.append(Vector3(APEX.x + cos(a) * PYLON_R, 0, APEX.z + sin(a) * PYLON_R))
	return out


## Keep rocks and plants off the hives' growths, the sites and the holdout ring.
func _objective_sites() -> void:
	# no scatter on a squad member's post: a guard that can't reach it is stuck
	for sq in squads():
		for m in sq.members:
			var post: Vector3 = m.post
			_occupy(Vector2(post.x, post.z), Vector2(1.5, 1.5))
	# keep the Spire's ramp clear: it's the way up
	var t := 0.0
	while t <= RAMP_LEN + 6.0:
		_occupy(Vector2(APEX.x, APEX.z) + RAMP_DIR * (MESA_R - 1.0 + t), Vector2(RAMP_HW + 1.5, RAMP_HW + 1.5))
		t += 5.0
	for h in [RUINS_HEART, WRECK_HEART, PUMPS_HEART]:
		_occupy(Vector2(h.x, h.z), Vector2(4, 4))
	for p in RUINS_PODS + WRECK_PODS + PUMPS_PODS + RUINS_ALARMS + WRECK_ALARMS + PUMPS_ALARMS + [POD_W]:
		_occupy(Vector2(p.x, p.z), Vector2(2.5, 2.5))
	for p in SAB_ROOTS_T + SAB_HATCH_T:
		_occupy(Vector2(p.x, p.z), Vector2(3.0, 3.0))
	for p in [CACHE_W, CACHE_E, INTEL_LZ, INTEL_RELAY, INTEL_RUINS, INTEL_WRECK, INTEL_PUMPS]:
		_occupy(Vector2(p.x, p.z), Vector2(2.0, 2.0))
	_occupy(Vector2(RELAY.x, RELAY.z), Vector2(HOLDOUT_R + 2.0, HOLDOUT_R + 2.0))
	for p in [NEST_N, NEST_S]:
		_occupy(Vector2(p.x, p.z), Vector2(5.0, 5.0))


# ---------------------------------------------------------------- data

## Named places every enemy size must be able to walk between
## (tests/zonetest.gd), and where --at=<name> can start the player.
func pois() -> Dictionary:
	var ramp_foot := Vector2(APEX.x, APEX.z) + RAMP_DIR * (MESA_R + RAMP_LEN + 4.0)
	var d := {"landing": LANDING + Vector3(0, 0, -4), "relay": RELAY + Vector3(0, 0, 14), "holdout": RELAY + Vector3(0, 0, 4),
		"ruins": RUINS_Z + Vector3(2, 0, 14), "hive approach": Vector3(-14, 0, -88), "hive heart": RUINS_HEART + Vector3(0, 0, 4),
		"wreck": WRECK_Z + Vector3(-14, 0, 0), "wreck heart": WRECK_HEART + Vector3(-4, 0, 0),
		"pumps": PUMPS + Vector3(0, 0, -12), "pumps heart": PUMPS_HEART + Vector3(0, 0, -4),
		"uplink west": UPLINK_W + Vector3(0, 0, 4), "uplink east": UPLINK_E + Vector3(0, 0, 4),
		"north nest": NEST_N, "south nest": NEST_S, "crater pod": POD_W + Vector3(0, 0, 4),
		"west cache": CACHE_W + Vector3(0, 0, 2), "east cache": CACHE_E + Vector3(0, 0, 2),
		"lz recorder": INTEL_LZ + Vector3(0, 0, 2), "relay recorder": INTEL_RELAY + Vector3(0, 0, 2),
		"ruins recorder": INTEL_RUINS + Vector3(0, 0, 2), "wreck recorder": INTEL_WRECK + Vector3(0, 0, 2),
		"pumps recorder": INTEL_PUMPS + Vector3(0, 0, 2),
		"apex": APEX + Vector3(-6, MESA_H, 8), "apex approach": Vector3(ramp_foot.x, 0, ramp_foot.y),
		"roots": SAB_ROOTS, "hatchery": SAB_HATCH}
	for i in SAB_ROOTS_T.size():
		d["roots charge %d" % i] = SAB_ROOTS_T[i] + Vector3(0, 0, 1.8)
	for i in SAB_HATCH_T.size():
		d["hatchery charge %d" % i] = SAB_HATCH_T[i] + Vector3(0, 0, 1.8)
	var py := pylons()
	for i in py.size():
		var p: Vector3 = py[i]
		var out := (p - APEX).normalized()
		d["pylon %d" % i] = p + out * 3.0 + Vector3(0, MESA_H, 0)
	for i in RUINS_ALARMS.size():
		d["ruins alarm %d" % i] = RUINS_ALARMS[i] + Vector3(0, 0, 1.5)
	for i in WRECK_ALARMS.size():
		d["wreck alarm %d" % i] = WRECK_ALARMS[i] + Vector3(0, 0, 1.5)
	for i in PUMPS_ALARMS.size():
		d["pumps alarm %d" % i] = PUMPS_ALARMS[i] + Vector3(0, 0, 1.5)
	for i in passes.size():
		var c: Vector2 = passes[i][0]
		d["pass %d" % i] = Vector3(c.x, 0, c.y)
	return d


## Squads for campaign/director.gd (see campaign/squad.gd for the format).
## Facing: yaw 0 looks north (-z), PI south. Tier 2: heavier than the
## jungle's, with more lancers, bulwarks, sentries and howlers.
func squads() -> Array:
	var r := RUINS_Z
	var w := WRECK_Z
	var pm := PUMPS
	var py := pylons()
	var out := [
		# ---- the ruins hive: a gate guard facing the north pass (a howler
		# among them), sentries flanking the way in, a patrol round the court,
		# lancers on the colonnade's flanks and the heart's guard
		{"id": "ruins_gate", "home": r + Vector3(2, 0, 22), "leash": 45.0, "members": [
			_m("trooper", r + Vector3(8, 0, 22), PI), _m("trooper", r + Vector3(-4, 0, 24), PI),
			_m("lancer", r + Vector3(2, 0, 18), PI), _m("stalker", r + Vector3(-10, 0, 20), PI * 0.8),
			_m("stalker", r + Vector3(12, 0, 18), PI * 1.2), _m("howler", r + Vector3(4, 0, 26), PI)]},
		{"id": "ruins_sentries", "home": r + Vector3(2, 0, 26), "leash": 45.0, "members": [
			_m("sentry", r + Vector3(-9, 0, 28), PI), _m("sentry", r + Vector3(13, 0, 27), PI)]},
		{"id": "ruins_patrol", "home": r, "leash": 45.0, "members": _patrol(["stalker", "trooper", "trooper", "lancer"], [
			r + Vector3(24, 0, 2), r + Vector3(4, 0, 26), r + Vector3(-24, 0, 4), r + Vector3(-6, 0, -26)])},
		{"id": "ruins_core", "home": RUINS_HEART, "leash": 45.0, "members": [
			_m("bulwark", RUINS_HEART + Vector3(0, 0, 7), PI),
			_m("trooper", RUINS_HEART + Vector3(7, 0, 3), PI * 0.8).merged({"elite": "warden"}),
			_m("trooper", RUINS_HEART + Vector3(-7, 0, 3), -PI * 0.8), _m("lancer", RUINS_HEART + Vector3(-9, 0, -4), PI * 0.6),
			_m("stalker", RUINS_HEART + Vector3(5, 0, -5), PI * 0.5), _m("howler", RUINS_HEART + Vector3(-4, 0, -6), PI)]},
		# ---- the dropship hive: its guard (a splitter elite and a howler),
		# sentries on the trail in from the east pass, the heart's guard
		{"id": "wreck_guard", "home": w + Vector3(-12, 0, 0), "leash": 42.0, "members": [
			_m("trooper", w + Vector3(-16, 0, 4), -PI * 0.5), _m("trooper", w + Vector3(-14, 0, -8), -PI * 0.5),
			_m("lancer", w + Vector3(-6, 0, 14), -PI * 0.6),
			_m("stalker", w + Vector3(-18, 0, -2), -PI * 0.5).merged({"elite": "splitter"}),
			_m("howler", w + Vector3(-10, 0, 8), -PI * 0.4)]},
		{"id": "wreck_sentries", "home": w + Vector3(-28, 0, -4), "leash": 40.0, "members": [
			_m("sentry", w + Vector3(-30, 0, 4), -PI * 0.5), _m("sentry", w + Vector3(-28, 0, -12), -PI * 0.5)]},
		{"id": "wreck_core", "home": WRECK_HEART, "leash": 42.0, "members": [
			_m("bulwark", WRECK_HEART + Vector3(-7, 0, 2), -PI * 0.5), _m("trooper", WRECK_HEART + Vector3(-4, 0, 7), -PI * 0.7),
			_m("trooper", WRECK_HEART + Vector3(-4, 0, -6), -PI * 0.3), _m("lancer", WRECK_HEART + Vector3(6, 0, -4), -PI * 0.5)]},
		{"id": "wreck_patrol", "home": w, "leash": 42.0, "members": _patrol(["stalker", "stalker", "trooper"], [
			w + Vector3(-20, 0, -14), w + Vector3(20, 0, -16), w + Vector3(24, 0, 20), w + Vector3(-18, 0, 22)])},
		# ---- the pumping station hive: a gate on the trail up from the south
		# passes, sentries, two bulwarks round the heart
		{"id": "pumps_gate", "home": pm + Vector3(0, 0, -16), "leash": 42.0, "members": [
			_m("trooper", pm + Vector3(-6, 0, -16), 0.0), _m("trooper", pm + Vector3(6, 0, -17), 0.0),
			_m("stalker", pm + Vector3(0, 0, -20), 0.0), _m("lancer", pm + Vector3(-10, 0, -12), 0.2),
			_m("howler", pm + Vector3(3, 0, -13), 0.0)]},
		{"id": "pumps_sentries", "home": pm + Vector3(0, 0, -22), "leash": 42.0, "members": [
			_m("sentry", pm + Vector3(-12, 0, -22), 0.1), _m("sentry", pm + Vector3(14, 0, -22), -0.1)]},
		{"id": "pumps_core", "home": PUMPS_HEART, "leash": 42.0, "members": [
			_m("bulwark", PUMPS_HEART + Vector3(-6, 0, -2), 0.0), _m("bulwark", PUMPS_HEART + Vector3(7, 0, -1), 0.0),
			_m("trooper", PUMPS_HEART + Vector3(0, 0, 6), 0.0).merged({"elite": "regenerating"}),
			_m("lancer", PUMPS_HEART + Vector3(-9, 0, 5), 0.3)]},
		# ---- uplink approaches
		{"id": "uplink_west_sentries", "home": UPLINK_W + Vector3(16, 0, 14), "leash": 30.0, "members": [
			_m("sentry", UPLINK_W + Vector3(14, 0, 18), PI * 0.75), _m("sentry", UPLINK_W + Vector3(20, 0, 8), PI * 0.6)]},
		{"id": "uplink_east_sentries", "home": UPLINK_E + Vector3(-20, 0, -4), "leash": 30.0, "members": [
			_m("sentry", UPLINK_E + Vector3(-22, 0, 4), -PI * 0.5), _m("sentry", UPLINK_E + Vector3(-18, 0, -12), -PI * 0.5),
			_m("lancer", UPLINK_E + Vector3(-12, 0, 0), -PI * 0.5)]},
		# ---- patrols between objectives
		{"id": "west_patrol", "home": Vector3(-115, 0, 20), "leash": 40.0, "members": _patrol(["stalker", "trooper", "trooper"], [
			Vector3(-112, 0, -60), Vector3(-118, 0, 20), Vector3(-112, 0, 95)])},
		{"id": "centre_patrol", "home": Vector3(0, 0, -40), "leash": 40.0, "members": _patrol(["trooper", "trooper", "lancer"], [
			Vector3(-40, 0, -50), Vector3(40, 0, -42), Vector3(50, 0, 0), Vector3(30, 0, 64)])},
		{"id": "north_patrol", "home": Vector3(10, 0, -86), "leash": 40.0, "members": _patrol(["stalker", "trooper", "lancer"], [
			Vector3(-40, 0, -86), Vector3(10, 0, -84), Vector3(62, 0, -122)])},
		{"id": "east_patrol", "home": Vector3(110, 0, 0), "leash": 40.0, "members": _patrol(["trooper", "stalker", "stalker"], [
			Vector3(108, 0, -40), Vector3(108, 0, 0), Vector3(118, 0, 70)])},
		{"id": "south_patrol", "home": Vector3(0, 0, 112), "leash": 40.0, "members": _patrol(["stalker", "trooper", "trooper"], [
			Vector3(-50, 0, 108), Vector3(0, 0, 112), Vector3(50, 0, 116)])},
		# ---- minor sites
		{"id": "pod_guard", "home": POD_W, "leash": 35.0, "members": [
			_m("stalker", POD_W + Vector3(5, 0, -4), 0.0), _m("stalker", POD_W + Vector3(-5, 0, -4), 0.0),
			_m("trooper", POD_W + Vector3(0, 0, 6), PI), _m("bulwark", POD_W + Vector3(6, 0, 5), PI * 0.8)]},
		{"id": "nest_north", "home": NEST_N, "leash": 35.0, "members": [
			_m("lancer", NEST_N + Vector3(3, 0, 0), PI), _m("lancer", NEST_N + Vector3(-3, 0, 2), PI * 0.8),
			_m("lancer", NEST_N + Vector3(0, 0, -3), PI * 1.2), _m("trooper", NEST_N + Vector3(0, 0, 6), PI)]},
		{"id": "nest_south", "home": NEST_S, "leash": 35.0, "members": [
			_m("lancer", NEST_S + Vector3(0, 0, -3), 0.0), _m("lancer", NEST_S + Vector3(3, 0, 3), 0.3),
			_m("trooper", NEST_S + Vector3(-5, 0, 0), -0.4), _m("sentry", NEST_S + Vector3(0, 0, -6), 0.0)]},
		# ---- the sabotage sites' guards
		{"id": "roots_guard", "home": SAB_ROOTS, "leash": 40.0, "members": [
			_m("trooper", SAB_ROOTS + Vector3(-6, 0, 8), PI * 0.8), _m("trooper", SAB_ROOTS + Vector3(8, 0, 6), PI),
			_m("lancer", SAB_ROOTS + Vector3(0, 0, -6), PI), _m("sentry", SAB_ROOTS + Vector3(4, 0, 12), PI * 0.9)]},
		{"id": "hatch_guard", "home": SAB_HATCH, "leash": 40.0, "members": [
			_m("stalker", SAB_HATCH + Vector3(-8, 0, 6), PI), _m("stalker", SAB_HATCH + Vector3(6, 0, 8), PI),
			_m("trooper", SAB_HATCH + Vector3(-2, 0, 10), PI), _m("bulwark", SAB_HATCH + Vector3(0, 0, -4), PI)]},
	]
	# ---- the Spire's pylon guards, on the mesa: each pylon has a lancer, two
	# troopers and (on one) a sentry
	var names := ["a", "b", "c"]
	for i in py.size():
		var p: Vector3 = py[i]
		var o := Vector3(p.x - APEX.x, 0, p.z - APEX.z).normalized()
		var s := Vector3(-o.z, 0, o.x)
		var yaw := atan2(-o.x, -o.z)
		var ms: Array = [_m("lancer", p + o * 4.0, yaw), _m("trooper", p + o * 4.0 + s * 4.0, yaw), _m("trooper", p + o * 4.0 - s * 4.0, yaw)]
		if i == 1:
			ms.append(_m("sentry", p + o * 6.5, yaw))
		if i == 2:
			ms[0] = ms[0].merged({"elite": "reflective"})
		out.append({"id": "pylon_" + names[i], "home": p + o * 3.0, "leash": 30.0, "members": ms})
	return out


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
# campaign.gd prefixes ids with "desert.<kind>." ("ruins" -> desert.hive.ruins),
# and `reveals` entries with "desert.".

func hives() -> Array:
	return [
		{"id": "ruins", "title": "Sandstone Hive", "center": RUINS_Z + Vector3(0, 0, -6), "radius": 34.0, "heart": RUINS_HEART, "bot_at": RUINS_HEART + Vector3(0, 0, 8),
			"pods": RUINS_PODS, "alarms": RUINS_ALARMS, "squads": ["ruins_gate", "ruins_sentries", "ruins_patrol", "ruins_core"],
			"outpost": {"name": "Ruins Outpost", "at": RUINS_Z + Vector3(2, 0, 16)}},
		{"id": "wreck", "title": "Dropship Hive", "center": WRECK_Z + Vector3(2, 0, 0), "radius": 32.0, "heart": WRECK_HEART, "bot_at": WRECK_HEART + Vector3(0, 0, 8),
			"pods": WRECK_PODS, "alarms": WRECK_ALARMS, "squads": ["wreck_guard", "wreck_sentries", "wreck_core", "wreck_patrol"],
			"outpost": {"name": "Dropship Outpost", "at": WRECK_Z + Vector3(-16, 0, 6)}},
		{"id": "pumps", "title": "Pumping Station Hive", "center": PUMPS + Vector3(2, 0, 4), "radius": 32.0, "heart": PUMPS_HEART, "bot_at": PUMPS_HEART + Vector3(0, 0, -8),
			"pods": PUMPS_PODS, "alarms": PUMPS_ALARMS, "squads": ["pumps_gate", "pumps_sentries", "pumps_core"],
			"outpost": {"name": "Pumping Station", "at": PUMPS + Vector3(-4, 0, -14)}},
	]


## The Desert Relay: the zone's main installation, a five-wave capstone.
func holdouts() -> Array:
	# the waves come in at the front and the sides: behind the station the
	# yard is too tight for a bulwark to walk round inside the ring. Within
	# 18 m of the centre (waves.gd scatters spawns 2.5 m), clear of the props.
	return [{"id": "relay", "title": "Desert Relay", "center": RELAY, "radius": HOLDOUT_R, "breaches": 4,
		"groups": [[5, ""], [6, ""], [6, "bulwark"], [7, ""], [8, "lancer"]],
		"breach_points": [Vector3(-16, 0, 0), Vector3(16, 0, 0), Vector3(-6, 0, 24), Vector3(13, 0, 19)],
		"capstone": true, "revealed": true, "outpost": {"name": "Desert Relay", "at": RELAY + Vector3(0, 0, 14), "pad": true}}]


func uplinks() -> Array:
	var heavy := [["stalker", "stalker", "trooper"], ["trooper", "lancer", "stalker"], ["trooper", "trooper", "bulwark"]]
	return [
		{"id": "west", "title": "West Uplink", "center": UPLINK_W, "revealed": true, "waves": heavy,
			"reveals": ["hive.ruins", "nest.north", "cache.west", "intel.ruins", "hive.pumps", "nest.south", "intel.pumps"],
			"approaches": [UPLINK_W + Vector3(30, 0, 24), UPLINK_W + Vector3(-30, 0, -20), UPLINK_W + Vector3(10, 0, -36)]},
		{"id": "east", "title": "East Uplink", "center": UPLINK_E, "revealed": true, "waves": heavy,
			"reveals": ["hive.wreck", "cache.east", "intel.wreck", "intel.relay"],
			"approaches": [UPLINK_E + Vector3(-34, 0, -10), UPLINK_E + Vector3(0, 0, 34), UPLINK_E + Vector3(26, 0, -28)]},
	]


## Sabotage sites (campaign/sabotage.gd): plant charges on three Thorn
## structures, then hold for 45 s until they blow. Each weakens what it feeds.
func sabotages() -> Array:
	return [
		{"id": "roots", "title": "Spire Root Conduits", "center": SAB_ROOTS, "targets": SAB_ROOTS_T, "weakens": "apex.spire",
			"squads": ["roots_guard"], "approaches": [SAB_ROOTS + Vector3(-34, 0, 4), SAB_ROOTS + Vector3(30, 0, -12),
				SAB_ROOTS + Vector3(4, 0, 34)], "look": "conduit"},
		{"id": "hatchery", "title": "Dropship Hatchery", "center": SAB_HATCH, "targets": SAB_HATCH_T, "weakens": "hive.wreck",
			"squads": ["hatch_guard"], "approaches": [SAB_HATCH + Vector3(-34, 0, -10), SAB_HATCH + Vector3(20, 0, 30),
				SAB_HATCH + Vector3(-24, 0, 30)], "look": "hatchery"},
	]


func sites() -> Array:
	return [
		{"id": "landing", "kind": "intel", "title": "Landing Zone Recorder", "center": INTEL_LZ, "revealed": true,
			"reveals": ["pod.crater"], "text": [
				"COMMAND: Verdant Hold, you're down in the canyons. The jungle's behind you; this is the Desert Relay's ground now.",
				"COMMAND: The relay in the middle is the one that matters. Hold it and we get the dropship routes back.",
				"COMMAND: Get the uplinks up, west and east, and watch the sky: the sandstorms here blind everyone, them included.",
				"COMMAND: Something came down in the crater south of you last night. Burn it before it takes."]},
		{"id": "crater", "kind": "pod", "title": "Crater Seed Pod", "center": POD_W, "squads": ["pod_guard"]},
		{"id": "north", "kind": "nest", "title": "Riverbed Lancer Nest", "center": NEST_N, "squads": ["nest_north"]},
		{"id": "south", "kind": "nest", "title": "South Lancer Nest", "center": NEST_S, "squads": ["nest_south"]},
		{"id": "west", "kind": "cache", "title": "Canyon Supply Cache", "center": CACHE_W},
		{"id": "east", "kind": "cache", "title": "East Supply Cache", "center": CACHE_E},
		{"id": "relay", "kind": "intel", "title": "Relay Logbook", "center": INTEL_RELAY, "reveals": ["cache.east"], "text": [
			"LT. HASSAN: Relay log, day twelve. The Thorn built a tower on the north-east mesa. It doesn't move. It doesn't have to.",
			"LT. HASSAN: Anything that walks into the open up there gets a beam through it. We lost the whole survey team.",
			"LT. HASSAN: We're sealing the relay and pulling out. If you can hold it, the dish still talks to the jungle."]},
		{"id": "ruins", "kind": "intel", "title": "Survey Recorder", "center": INTEL_RUINS, "reveals": ["apex.spire", "sabotage.roots"],
			"text": [
				"DR. OYELARAN: Survey team, sandstone ruins. The growth on the mesa is fed through roots, there, west of it.",
				"DR. OYELARAN: Three conduits, like arteries. Blow them and whatever lives in that tower goes hungry.",
				"DR. OYELARAN: The pylons round it are a shield. Break those and it has to open up to breathe. We call it the Spire."]},
		{"id": "wreck", "kind": "intel", "title": "Dropship Flight Recorder", "center": INTEL_WRECK, "reveals": ["sabotage.hatchery"],
			"text": [
				"PILOT: Heron to Relay, we're hit, setting down in the east pocket. The beam came off the mesa. Nothing on the scope.",
				"PILOT: They're nesting in the hull. There's a hatchery up north of us feeding them, pods stacked like eggs.",
				"PILOT: Take out the hatchery first and the hive can't call for more. Heron out."]},
		{"id": "pumps", "kind": "intel", "title": "Pump Station Log", "center": INTEL_PUMPS, "text": [
			"ENG. PARK: Pumps are dry. The Thorn drank the aquifer in a week and grew a hive on the wellhead.",
			"ENG. PARK: The Spire on the mesa is what's calling them in from the dunes. Kill it and the canyons go quiet.",
			"ENG. PARK: Command says its key opens the route north. Frost, they said. Bring a coat."]},
	]


## The Lancer Spire (campaign/apex.gd, campaign/bosses/lancer_spire.gd) on its
## mesa. Hidden until the Survey Recorder plays. Its pylons are data; their
## guard squads are the apex's squads (restored when the fight resets).
func apex() -> Dictionary:
	return {"id": "spire", "title": "The Lancer Spire", "center": APEX, "radius": APEX_R, "boss": "lancer_spire",
		"yaw": atan2(-RAMP_DIR.x, -RAMP_DIR.y), "unlock": "hive_lance", "cores": 10, "pylons": pylons(), "cache": spire_cache(),
		"guard_watch": 24.0, "squads": ["pylon_a", "pylon_b", "pylon_c"]}


## Spots where the coarse zone navmesh floats over a dip, each with a post to
## walk to (tests/zonetest.gd).
func hollows() -> Array:
	return []


## Held from the start: the landing pad.
func outposts() -> Array:
	return [{"id": "landing", "name": "Landing Zone", "at": LANDING + Vector3(0, 0, -4), "pad": true}]


# ---------------------------------------------------------------- world events

## Blight pockets (campaign/blight.gd), split by the canyon walls. The relay's
## own pocket in the middle was never blighted.
func blight_pockets() -> Array:
	return [
		{"id": "west", "name": "West canyon", "hive": "pod.crater", "poly": [Vector2(-200, -200), Vector2(-77, -200),
			Vector2(-77, 200), Vector2(-200, 200)]},
		{"id": "north", "name": "Ruins", "hive": "hive.ruins", "poly": [Vector2(-77, -200), Vector2(200, -200),
			Vector2(200, -65), Vector2(-77, -65)]},
		{"id": "east", "name": "Dropship", "hive": "hive.wreck", "poly": [Vector2(81, -65), Vector2(200, -65),
			Vector2(200, 200), Vector2(81, 200)]},
		{"id": "south", "name": "Pumping station", "hive": "hive.pumps", "poly": [Vector2(-77, 86), Vector2(81, 86),
			Vector2(81, 200), Vector2(-77, 200)]},
	]


## Sandstorms (the desert's hazard, campaign/hazards.gd): by day only, each
## `min`..`max` s long, the next `gap` s of daytime after the last. Sight
## ranges drop to `sight` for both sides, and lancers can't lock beyond
## `lock` m.
func sandstorm() -> Dictionary:
	return {"min": 180.0, "max": 300.0, "gap": [240.0, 600.0], "sight": 0.5, "lock": 25.0}


## No scripted events here: the First Night is the jungle's.
func world_events() -> Dictionary:
	return {}
