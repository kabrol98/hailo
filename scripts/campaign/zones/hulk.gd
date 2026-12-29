extends "res://scripts/levels/ship.gd"
## Campaign zone: the Thorn Hulk, the finale. The inside of the seed-ship that
## fell on Meridian: 420 m of it lying along z, blind and still beating. You
## come in by the wound in its left side and go down along the spine to the
## heart, 38 m lower. Four decks:
##
## - 38 m: the burning plain outside (the landing zone), the wound hall with
##   the wrecked dropship in it, a ledge over the hatchery, the top of the shaft.
## - 30 m: the shaft's middle landing, the east uplink, the lancers' gantry and
##   the gallery along the hold.
## - 22 m: the bottom of the shaft, the hatchery (the Hatchery Hive), the hold
##   with the forward base in it, and the fallen deck: from it a bridge crosses
##   the cleft you walk under later on the way to the Heart Gate.
## - 10 m: the Bulkhead and Spine hives, either side of the cleft; the vent
##   pocket (6 m), with the room off it where the survivors hide; then the throat, down through three membrane gates to
## - 0 m: the reactor chamber.
##
## The floor is one height field (height_at()), so every objective stands on
## it. What passes over it (the fallen deck, the bridge, the broken span in the
## shaft) is solid slabs from _span(). A second height field, _lid(), is the
## ship's skin overhead; scripts/environment/carcass.gd draws it, the ribs under
## it, the flank outside and the plain.
##
## Each place has a light of its own, and the way on shows the next one's:
## daylight down the wound and the tears in the skin, green off the hatchery's
## pools, the company's blue-white lamps along the way down and round the base,
## pale things growing in the cleft, violet round the spine. Red is the heart's
## (PLACES, AIRS, _lights()).
##
## There is no main installation. The finale (campaign/finale.gd) opens once
## the three hives are burned, both uplinks are up and the forward base is
## retaken.
##
## Hazards (campaign/membranes.gd): acid pools that burn, and membrane gates
## that seal passes until the pylons next to them fall. Two gates close
## shortcuts between decks; three seal the throat.

const EnemyScript = preload("res://scripts/enemy.gd")
const Carcass = preload("res://scripts/environment/carcass.gd")
const Cinders = preload("res://scripts/environment/cinders.gd")
## The ground was rebuilt as this descent (campaign.gd _map_version()).
const MAP_VERSION := 2
const ZONE_HALF := 200.0
const ZONE_GRID_HALF := 240
## What isn't ship: the height field goes up to here, over nav_y, so nothing
## is ever baked on top of a wall.
const SOLID := 92.0
## The burning plain, and the edge of what the ship's flank stands in.
const PLAIN_Y := 27.0
const FLANK_X := -112.0
## The hole in the flank: (z, y) of its middle, and its half-sizes.
const WOUND := Vector2(164, 45)
const WOUND_R := Vector2(16.5, 14.0)

const LANDING := Vector3(-146, 38, 166)
const DROPSHIP := Vector3(-42, 38, 172)
## The Hatchery Hive, grown round the wave map's hatchery.
const HATCHERY := Vector3(-56, 22, 88)
const HATCH_HEART := Vector3(-57, 22, 66)
const HATCH_PODS := [Vector3(-33, 22, 106), Vector3(-80, 22, 88), Vector3(-76, 22, 106)]
const HATCH_ALARMS := [Vector3(-69, 22, 70), Vector3(-42, 22, 74)]
## The forward base: the wave map's, moved to the hold. Its outpost is the yard
## in front of the command post; the holdout ring is on the open deck by the
## way in from the shaft.
const BASE_OFF := Vector3(30, 22, 36)
const FWD := Vector3(30, 22, 50)
const HOLD := Vector3(30, 22, 75)
const HOLD_R := 18.0
## The Bulkhead Hive, its heart behind the torn wall.
const BULKHEAD := Vector3(-70, 10, -24)
const BULK_HEART := Vector3(-70, 10, -44)
const BULK_PODS := [Vector3(-92, 10, -14), Vector3(-54, 10, 0), Vector3(-88, 10, -44)]
const BULK_ALARMS := [Vector3(-56, 10, -46), Vector3(-84, 10, -34)]
## The Spine Hive: a snapped length of the ship's spine.
const SPINE := Vector3(80, 10, -44)
const SPINE_HEART := Vector3(80, 10, -60)
const SPINE_PODS := [Vector3(101, 10, -38), Vector3(60, 10, -34), Vector3(93, 10, -70)]
const SPINE_ALARMS := [Vector3(67, 10, -67), Vector3(95, 10, -58)]
const UPLINK_W := Vector3(-104, 16, 30)
const UPLINK_E := Vector3(98, 30, 134)
## Minor sites.
const POD_DRIFT := Vector3(46, 22, 146)
const POD_VENT := Vector3(-60, 6, -75)
const NEST_G := Vector3(97, 30, 92)
const CACHE_DROP := Vector3(-64, 38, 178)
const CACHE_W := Vector3(-115, 16, 24)
const INTEL_LZ := Vector3(-134, 38, 158)
const INTEL_BASE := Vector3(21, 22, 40)
const INTEL_HATCH := Vector3(-28, 22, 90)
const INTEL_DROP := Vector3(-32, 38, 158)
const INTEL_BULK := Vector3(-50, 10, -28)
const INTEL_GATE := Vector3(14, 10, -44)
## The reactor chamber: the heart in the middle of a round floor.
const HEART := Vector3(0, 0, -150)
const CHAMBER_R := 51.0
## The Colossus walks a circle of this radius round the heart; the last
## holdout's ring is HEART_HOLD_R.
const COLOSSUS_R := 32.0
const HEART_HOLD_R := 18.0
## Where the Colossus lies folded in the cutscenes, and where you and the
## sergeant stand in the last one: no props, no acid, flat.
const FOLDED := Vector3(-25, 0, -177)
## Where the survivors hide: the middle of a dead-end room off the vent pocket,
## with 14 x 12 m of flat floor (x by z) kept clear round it, and the way they
## face, to its only mouth. No enemy can come in (_extend_nav_source()).
const SURVIVORS := Vector3(-95, 8, -80)
const SURVIVORS_YAW := -PI * 0.5

## Chambers: [centre x, z, radius x, z, floor, wall height at the edge, height
## of the vault over its middle, how ragged the outline is in metres].
const CHAMBERS := [
	[-58.0, 162.0, 46.0, 28.0, 38.0, 9.0, 21.0, 3.0],     # the wound hall
	[36.0, 140.0, 36.0, 36.0, 22.0, 24.0, 38.0, 0.0],     # the shaft
	[98.0, 134.0, 20.0, 18.0, 30.0, 7.0, 13.0, 1.5],      # the east uplink
	[96.0, 91.0, 14.0, 13.0, 30.0, 6.0, 10.0, 1.5],       # the gantry
	[-54.0, 84.0, 42.0, 36.0, 22.0, 17.0, 27.0, 3.0],      # the hatchery
	[30.0, 50.0, 46.0, 52.0, 22.0, 14.0, 31.0, 2.5],      # the hold
	[-104.0, 30.0, 19.0, 17.0, 16.0, 6.0, 12.0, 1.5],     # the west uplink
	[-66.0, -20.0, 40.0, 40.0, 10.0, 18.0, 29.0, 2.5],    # the bulkhead
	[76.0, -46.0, 40.0, 36.0, 10.0, 18.0, 27.0, 2.5],     # the spine
	[0.0, -36.0, 22.0, 18.0, 10.0, 18.0, 25.0, 1.5],      # the cleft
	[-58.0, -75.0, 16.0, 13.0, 6.0, 5.0, 9.0, 1.5],       # the vent pocket
	[0.0, -150.0, CHAMBER_R, CHAMBER_R, 0.0, 15.0, 38.0, 0.0],   # the reactor
	[-95.0, -80.0, 13.5, 11.5, 8.0, 4.6, 7.5, 0.8],       # the survivors' room
]
const SHAFT := 1
## Those that scatter and growths may land in: not the reactor, nor what's after.
const LITTERED := 11
## The landing zone: a hollow in the ploughed-up plain, open to the sky.
const OUTSIDE := [-146.0, 166.0, 36.0, 27.0]
## Ways between them and ledges in them, [from, to, half width, wall height at
## the edge, height of the vault over the middle]. The floor runs straight from
## one end's height to the other's.
var ways: Array = [
	[Vector3(-118, 38, 164), Vector3(-96, 38, 164), 13.0, 11.0, 19.0],   # through the wound
	[Vector3(-60, 38, 140), Vector3(-58, 38, 122), 9.0, 6.0, 12.0],      # the ledge over the hatchery
	[Vector3(-18, 38, 156), Vector3(6, 38, 142), 7.0, 7.0, 13.0],        # to the shaft
	[Vector3(66, 30, 138), Vector3(82, 30, 135), 6.0, 6.0, 9.0],         # to the east uplink
	[Vector3(97, 30, 118), Vector3(96, 30, 98), 5.0, 5.0, 8.0],          # to the gantry
	[Vector3(86, 30, 86), Vector3(70, 30, 74), 5.0, 6.0, 10.0],          # to the gallery
	[Vector3(70, 30, 74), Vector3(73, 30, 54), 7.0, 8.0, 14.0],          # the gallery in the hold
	[Vector3(73, 30, 54), Vector3(66, 22, 27), 8.0, 8.0, 14.0],          # and down from it
	[Vector3(12, 22, 124), Vector3(-20, 22, 100), 6.0, 6.0, 10.0],       # the shaft to the hatchery
	[Vector3(30, 22, 110), Vector3(30, 22, 92), 7.0, 7.0, 12.0],         # the shaft to the hold
	[Vector3(-20, 22, 80), Vector3(-6, 22, 68), 6.0, 6.0, 10.0],         # the hatchery to the hold
	[Vector3(-82, 22, 62), Vector3(-99, 16, 42), 5.0, 5.5, 9.0],         # the hatchery to the west uplink
	[Vector3(-101, 16, 20), Vector3(-92, 10, -6), 5.0, 5.5, 9.0],        # the west uplink to the bulkhead
	[Vector3(-60, 22, 52), Vector3(-60, 10, 16), 6.0, 7.0, 11.0],        # hatchery pass (gated)
	[Vector3(-8, 22, 34), Vector3(-32, 22, 14), 5.0, 6.0, 9.0],          # the hold to the fallen deck
	[Vector3(-32, 22, 14), Vector3(-40, 22, 4), 5.5, 6.0, 9.0],          # its root, out through the Bulkhead's wall
	[Vector3(26, 22, 6), Vector3(7, 10, -28), 7.0, 9.0, 16.0],           # the hold to the cleft
	[Vector3(62, 22, 16), Vector3(62, 10, -18), 6.0, 7.0, 11.0],         # spine pass (gated)
	[Vector3(-14, 10, -32), Vector3(-36, 10, -20), 6.0, 19.0, 23.0],     # the cleft, west
	[Vector3(16, 10, -38), Vector3(42, 10, -44), 6.0, 19.0, 23.0],       # the cleft, east
	[Vector3(-64, 10, -52), Vector3(-60, 6, -68), 5.0, 5.0, 8.0],        # the bulkhead to the vent
	[Vector3(-46, 6, -72), Vector3(-14, 10, -45), 4.5, 5.0, 7.5],        # the vent to the cleft
	[Vector3(-70, 6, -76), Vector3(-86, 8, -79.5), 2.6, 3.8, 5.0],       # the vent to the survivors
	[Vector3(0, 10, -48), Vector3(0, 10, -68), 10.0, 10.0, 15.0],        # the throat
	[Vector3(0, 0, -95), Vector3(0, 0, -106), 10.0, 11.0, 16.0],
	[Vector3(0, 10, -68), Vector3(0, 0, -95), 10.0, 10.0, 15.0],         # last: the slope wins over the flat's round end
]
## The ledge that winds down the shaft's wall.
const LEDGE_R := 32.0
const LEDGE_W := 7.5

## [from, to] trodden paths.
var trails: Array = []
## [centre, radius] acid pools (campaign/membranes.gd burns the player in them).
var acid: Array = []
## Membrane gates: id -> {body, mesh, spec} (campaign/membranes.gd opens them).
var gates := {}
## Holes in the skin overhead: [x, z, radius].
var holes: Array = [[-74.0, 170.0, 7.0], [30.0, 152.0, 6.0], [6.0, 66.0, 7.5], [66.0, 36.0, 5.0], [-76.0, -10.0, 6.5]]
var deck_noise := FastNoiseLite.new()
## cinders.gd scorches a road under its flames; the deck here is black already.
var roads: Object = self


func _init() -> void:
	level_seed = 6617
	cover_color = Color(0.1, 0.07, 0.1)
	half = ZONE_HALF
	grid_half = ZONE_GRID_HALF
	chunk_size = 64.0
	nav_y = Vector2(-4.0, 60.0)
	grass_scale = 0.5
	player_spawn = Vector3(LANDING.x + 12.0, 0.5, LANDING.z - 5.0)
	player_yaw = -PI * 0.5   # into the wound


func scorch(_at: Vector3, _r: float) -> void:
	pass


func _layout() -> void:
	_define_zones()
	_terrain()
	deck_skin.set_shader_parameter("core_xz", Vector2(HEART.x, HEART.z))
	deck_skin.set_shader_parameter("base_xz", Vector2(FWD.x, FWD.z - 18.0))
	deck_skin.set_shader_parameter("vein_color", Color(0.45, 0.32, 0.27))
	deck_skin.set_shader_parameter("vein_energy", 0.14)
	deck_skin.set_shader_parameter("pool_color", BILE)
	deck_skin.set_shader_parameter("spark_tint", Vector3(0.35, 1.7, 0.5))
	deck_skin.set_shader_parameter("pool_energy", 0.7)
	deck_skin.set_shader_parameter("hot_core", 1.0)
	deck_skin.set_shader_parameter("deck_gain", Vector3(2.75, 2.75, 2.75))
	deck_skin.set_shader_parameter("deck_drain", 0.65)
	_bounds()
	_shifted(BASE_OFF, _base)
	_landing_pad()
	_hatchery(HATCHERY)
	_shifted(Vector3(0, BULKHEAD.y, 0), _bulkhead.bind(Vector3(BULKHEAD.x, 0, BULKHEAD.z)))
	_spine(SPINE)
	_dropship(DROPSHIP)
	_fallen_deck()
	_broken_span()
	_chamber()
	_gates()
	_uplink_masts()
	_wreckage()
	_survivors_room()
	_objective_sites()
	_fallen_ribs([[Vector3(-84, 38, 146), 9.0, 0.4], [Vector3(14, 22, 136), 9.0, 1.2],
		[Vector3(-100, 10, -30), 9.0, 0.2], [Vector3(104, 10, -26), 9.0, 2.6], [Vector3(66, 22, 60), 8.0, 1.9]])
	_shifted(BASE_OFF, _barrels_at.bind([Vector3(-8, 0, 15), Vector3(10.5, 0, 14.5), Vector3(-18, 0, -9), Vector3(17.5, 0, -10)]))
	_barrels_at([LANDING + Vector3(-8, 0, -14), DROPSHIP + Vector3(-10, 0, 7)])
	_zone_shards()
	_zone_growths()
	_zone_scatter()
	Carcass.new().build(self)
	add_child(Air.new())
	_lights()
	_flush_batches()


# ---------------------------------------------------------------- terrain

func _define_zones() -> void:
	# the ledge winds from the way in on the west, round by the stern side to
	# the middle landing on the east, and on down to the floor on the south
	var c: Array = CHAMBERS[SHAFT]
	var prev := Vector3.ZERO
	for i in 19:
		var th := lerpf(PI, -PI * 0.44, i / 18.0)
		var y := lerpf(38.0, 30.0, clampf((PI - th) / (PI * 0.94), 0.0, 1.0))
		if th < 0.0:
			y = lerpf(30.0, 22.0, clampf((-0.12 - th) / (PI * 0.44 - 0.12), 0.0, 1.0))
		var p := Vector3(float(c[0]) + cos(th) * LEDGE_R, y, float(c[1]) + sin(th) * LEDGE_R)
		if i > 0:
			ways.append([prev, p, LEDGE_W, 9.0, 14.0])
		prev = p
	_index()
	flat_zones = [
		[Vector2(LANDING.x, LANDING.z), 18.0], [Vector2(-107, 164), 12.0],
		[Vector2(BASE_OFF.x, BASE_OFF.z - 4.0), 30.0], [Vector2(HOLD.x, HOLD.z), HOLD_R + 2.0],
		[Vector2(HATCHERY.x, HATCHERY.z), 16.0], [Vector2(HATCH_HEART.x, HATCH_HEART.z), 8.0],
		[Vector2(BULKHEAD.x, BULKHEAD.z), 16.0], [Vector2(BULKHEAD.x, BULKHEAD.z + 16.0), 8.0],
		[Vector2(BULKHEAD.x + 14.0, BULKHEAD.z - 1.5), 8.0], [Vector2(BULK_HEART.x, BULK_HEART.z), 9.0],
		[Vector2(SPINE.x, SPINE.z), 26.0], [Vector2(DROPSHIP.x, DROPSHIP.z), 13.0],
		[Vector2(UPLINK_W.x, UPLINK_W.z), 11.0], [Vector2(UPLINK_E.x, UPLINK_E.z), 11.0],
		[Vector2(POD_DRIFT.x, POD_DRIFT.z), 7.0], [Vector2(POD_VENT.x, POD_VENT.z), 7.0], [Vector2(NEST_G.x, NEST_G.z), 8.0],
		[Vector2(HEART.x, HEART.z), 50.0], [Vector2(0, -52), 10.0],
		[Vector2(SURVIVORS.x, SURVIVORS.z), 13.0],
	]
	trails = [
		[Vector2(-138, 164), Vector2(-80, 162)], [Vector2(-80, 162), Vector2(-20, 156)], [Vector2(-20, 156), Vector2(4, 143)],
		[Vector2(-62, 158), Vector2(-59, 124)], [Vector2(28, 112), Vector2(30, 58)], [Vector2(12, 124), Vector2(-34, 90)],
		[Vector2(-20, 80), Vector2(6, 60)], [Vector2(28, 8), Vector2(6, -30)], [Vector2(0, -34), Vector2(0, -106)],
		[Vector2(-14, -32), Vector2(-52, -14)], [Vector2(16, -38), Vector2(62, -38)], [Vector2(-82, 62), Vector2(-104, 30)],
		[Vector2(-101, 20), Vector2(-90, -8)], [Vector2(-62, -54), Vector2(-60, -72)], [Vector2(66, 137), Vector2(94, 134)],
		[Vector2(97, 118), Vector2(96, 92)], [Vector2(96, 92), Vector2(70, 74)], [Vector2(-8, 34), Vector2(-32, 14)],
	]
	acid = [[Vector3(-84, 0, 74), 5.0], [Vector3(8, 0, 140), 0.0], [Vector3(-94, 0, -30), 5.5], [Vector3(104, 0, -30), 5.5],
		[Vector3(48, 0, 126), 6.0], [Vector3(34, 0, -174), 5.0], [Vector3(22, 0, -122), 4.0]]
	acid.remove_at(1)
	for p in [Vector3(-90, 38, 160), Vector3(36, 22, 120), Vector3(-84, 22, 96), Vector3(66, 22, 40), Vector3(-90, 10, 0), Vector3(104, 10, -50)]:
		spawn_points.append(p)
		spawn_dirs.append(Vector2(signf(p.x), 0))
	# glowing fluid: the hatchery's pools first (ship._hatchery() rings them
	# with egg pods), then the reactor bowl and a few on the deck
	pools = [[Vector2(HATCHERY.x, HATCHERY.z), 5.5], [Vector2(HATCHERY.x + 8, HATCHERY.z + 6), 3.4],
		[Vector2(HATCHERY.x - 6, HATCHERY.z - 8), 3.0], [Vector2(HATCHERY.x - 8, HATCHERY.z + 6), 3.0],
		[Vector2(HEART.x, HEART.z), 6.0], [Vector2(SPINE_HEART.x + 7, SPINE_HEART.z - 8), 2.6],
		[Vector2(24, 146), 4.0], [Vector2(-66, -82), 2.4]]
	floor_noise.seed = 23
	floor_noise.frequency = 0.035
	floor_noise.fractal_octaves = 3
	deck_noise.seed = 311
	deck_noise.frequency = 0.045
	deck_noise.fractal_octaves = 2
	hnoise2.seed = 8
	hnoise2.frequency = 0.2
	hull_noise.seed = 51
	hull_noise.frequency = 0.06
	hull_noise.fractal_octaves = 3


## Which chambers and ways lie near each 16 m cell: the height field asks for
## 231,000 points and most of them are solid ship.
const BIN := 16.0
var _bins := {}


func _index() -> void:
	_bins.clear()
	for i in CHAMBERS.size():
		var c: Array = CHAMBERS[i]
		_bin(Rect2(c[0] - c[2], c[1] - c[3], c[2] * 2.0, c[3] * 2.0), [c, null])
	for w in ways:
		var a := Vector2(w[0].x, w[0].z)
		_bin(Rect2(a, Vector2.ZERO).expand(Vector2(w[1].x, w[1].z)).grow(w[2]), [null, w])


func _bin(r: Rect2, what: Array) -> void:
	r = r.grow(9.0)
	for cz in range(floori(r.position.y / BIN), floori(r.end.y / BIN) + 1):
		for cx in range(floori(r.position.x / BIN), floori(r.end.x / BIN) + 1):
			var key := Vector2i(cx, cz)
			if not _bins.has(key):
				_bins[key] = [[], []]
			if what[0] != null:
				_bins[key][0].append(what[0])
			else:
				_bins[key][1].append(what[1])


## How far `p` is outside chamber `c` (negative inside), its outline worn
## ragged by `c[7]` metres.
func _chamber_dist(c: Array, p: Vector2) -> float:
	var k := Vector2((p.x - c[0]) / c[2], (p.y - c[1]) / c[3]).length()
	var d := (k - 1.0) * minf(c[2], c[3])
	if c[7] > 0.0 and d > -12.0:
		d += deck_noise.get_noise_2d(p.x, p.y) * c[7] * 1.6
	return d


## [the floor's height there, metres outside the ship's rooms (negative
## inside), metres outside the nearest way] at `p`. The last way in the list
## that covers a point decides its floor; it blends over 2 m, which draws a
## clean edge on the 1 m grid.
func _floor_at(p: Vector2) -> Array:
	var near: Array = _bins.get(Vector2i(floori(p.x / BIN), floori(p.y / BIN)), [])
	if near.is_empty():
		return [SOLID, 99.0, 99.0]
	var h := 0.0
	var best := 99.0
	for c in near[0]:
		var d := _chamber_dist(c, p)
		if d < best:
			best = d
			h = c[4]
	var way := 99.0
	for w in near[1]:
		var a := Vector2(w[0].x, w[0].z)
		var ab := Vector2(w[1].x, w[1].z) - a
		var t := clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
		var d := p.distance_to(a + ab * t) - float(w[2])
		way = minf(way, d)
		var y := lerpf(w[0].y, w[1].y, t)
		if d >= best and best > 0.0:
			continue
		if best > 90.0:
			h = y
		elif best > 0.0:
			h = y if d < best else h
		else:
			h = lerpf(y, h, smoothstep(-0.6, 1.4, d))
		best = minf(best, d)
	return [h, best, way]


## Out on the plain, where the wound is; further on the ship lies over it.
func _outdoors(x: float, z: float) -> bool:
	return x < FLANK_X and z > 60.0


func _raw_height(x: float, z: float) -> Array:
	var p := Vector2(x, z)
	if _outdoors(x, z):
		return _raw_outside(p)
	var f := _floor_at(p)
	var d: float = f[1]
	if d > 8.0:
		return [SOLID, 0.0, 0.0]
	var h: float = f[0]
	if d > 0.0:
		return [minf(h + 0.8 * d + 2.4 * d * d, SOLID), 0.0, 0.0]
	# the chitin deck: low swells between the plates, none on the ways
	var mask := clampf(float(f[2]) / 5.0, 0.0, 1.0) * smoothstep(0.0, 4.0, -d)
	for fz in flat_zones:
		mask = minf(mask, smoothstep(fz[1], fz[1] + 9.0, p.distance_to(fz[0])))
	if mask > 0.0:
		h += (floor_noise.get_noise_2d(x, z) * 0.9 + hnoise2.get_noise_2d(x, z) * 0.08) * mask
	# the reactor sits in a shallow bowl, level again before the claws' feet
	h -= 1.0 * (1.0 - smoothstep(5.0, 10.5, p.distance_to(Vector2(HEART.x, HEART.z))))
	var wet := 0.0
	for pl in pools:
		var r: float = pl[1]
		var pd := p.distance_to(pl[0])
		if pd < r * 1.2:
			h -= 0.4 * (1.0 - smoothstep(r * 0.6, r * 1.1, pd))
			wet = maxf(wet, 1.0 - smoothstep(r * 0.7, r * 0.95, pd))
	# acid sits in shallow dips (membranes.gd draws the acid)
	for a in acid:
		var r: float = a[1]
		var ad := p.distance_to(Vector2(a[0].x, a[0].z))
		if ad < r + 4.0:
			h -= 0.35 * (1.0 - smoothstep(r * 0.6, r + 3.0, ad))
	return [h, _trodden(p), wet]


func _trodden(p: Vector2) -> float:
	var path := 0.0
	for t in trails:
		path = maxf(path, (1.0 - smoothstep(1.0, 3.2, _seg_dist(p, t[0], t[1]))) * 0.7)
	path = maxf(path, (1.0 - smoothstep(19.0, 27.0, p.distance_to(Vector2(BASE_OFF.x, BASE_OFF.z - 4.0)))) * 0.75)
	path = maxf(path, (1.0 - smoothstep(9.0, 15.0, p.distance_to(Vector2(LANDING.x, LANDING.z)))) * 0.6)
	return clampf(path * (0.4 + 1.0 * (hnoise2.get_noise_2d(p.x * 1.5, p.y * 1.5) * 0.5 + 0.5)), 0.0, 1.0)


## The plain the ship ploughed up: the landing zone is a hollow against its
## flank, inside a bank of thrown earth that opens to the west, where the
## ship's own torn ribs close it (carcass.gd).
func _raw_outside(p: Vector2) -> Array:
	var k := Vector2((p.x - OUTSIDE[0]) / OUTSIDE[2], (p.y - OUTSIDE[1]) / OUTSIDE[3])
	var d := (k.length() - 1.0) * float(OUTSIDE[3])
	var wound := _seg_dist(p, Vector2(-118, 164), Vector2(-96, 164)) - 13.0
	d = minf(d, wound)
	var h := 38.0
	var swell := floor_noise.get_noise_2d(p.x, p.y)
	var flat := minf(smoothstep(18.0, 27.0, p.distance_to(Vector2(LANDING.x, LANDING.z))), smoothstep(0.0, 6.0, wound))
	if d <= 0.0:
		return [h + swell * 0.7 * flat, maxf(_trodden(p), 0.55), 0.0]
	var gap := smoothstep(0.80, 0.95, -k.normalized().x)
	var bank := lerpf(6.0 + swell * 3.0, 1.0, gap)
	h += minf(1.1 * d + 0.9 * d * d, bank)
	h = lerpf(h, PLAIN_Y + swell * 2.0, smoothstep(4.0, 26.0, d))
	# against the flank it banks up, and the flank covers the rest
	h = maxf(h, 38.0 + 7.0 * smoothstep(-126.0, FLANK_X, p.x) * smoothstep(0.0, 6.0, d))
	if p.x > FLANK_X - 3.0 and d > 1.0:
		h = SOLID
	return [h, 0.8, 0.0]


## The skin of the ship over (x, z): the height of its underside, OPEN under
## the sky, SHUT where there's no room.
const OPEN := 500.0
const SHUT := -500.0


func _lid(x: float, z: float) -> float:
	if _outdoors(x, z):
		return OPEN
	var p := Vector2(x, z)
	var near: Array = _bins.get(Vector2i(floori(x / BIN), floori(z / BIN)), [])
	var top := SHUT
	if near.is_empty():
		return top
	for c in near[0]:
		var d := _chamber_dist(c, p)
		if d > 6.0:
			continue
		var k := clampf(1.0 + d / minf(c[2], c[3]), 0.0, 1.0)
		top = maxf(top, float(c[4]) + float(c[5]) + (float(c[6]) - float(c[5])) * sqrt(1.0 - k * k) - 2.5 * maxf(d, 0.0))
	for w in near[1]:
		var a := Vector2(w[0].x, w[0].z)
		var ab := Vector2(w[1].x, w[1].z) - a
		var t := clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
		var r := p.distance_to(a + ab * t)
		var d := r - float(w[2])
		if d > 6.0:
			continue
		var k := clampf(r / float(w[2]), 0.0, 1.0)
		top = maxf(top, lerpf(w[0].y, w[1].y, t) + float(w[3]) + (float(w[4]) - float(w[3])) * sqrt(1.0 - k * k) - 2.5 * maxf(d, 0.0))
	return top


## Whether (x, z) is floor at least `margin` m from any wall and off the ways.
func _roomy(p: Vector2, margin := 3.0) -> bool:
	if _outdoors(p.x, p.y):
		return false
	var f := _floor_at(p)
	return float(f[1]) < -margin and float(f[2]) > 1.5


## No quads where the terrain is inside the ship's body, over the skin.
func _terrain_mesh(ix0: int, iz0: int, ix1: int, iz1: int) -> ArrayMesh:
	var mesh := super(ix0, iz0, ix1, iz1)
	var arrays := mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var keep := PackedInt32Array()
	var solid := PackedByteArray()
	solid.resize(verts.size())
	for i in verts.size():
		var v := verts[i]
		# the wall behind the flank would stand out through it higher up
		if v.z > 60.0 and v.x > FLANK_X - 6.0 and v.y > 52.0 and v.x < FLANK_X:
			solid[i] = 3
			continue
		# nor may the height field's own edge, across the plain
		if v.x < FLANK_X and v.z > 55.0 and v.z <= 61.0 and v.y >= SOLID - 0.1:
			solid[i] = 3
			continue
		solid[i] = 1 if v.y >= SOLID - 0.1 or (not _outdoors(v.x, v.z) and v.y > _lid(v.x, v.z) + 5.0) else 0
	for i in range(0, idx.size(), 3):
		if solid[idx[i]] + solid[idx[i + 1]] + solid[idx[i + 2]] < 3:
			keep.append(idx[i])
			keep.append(idx[i + 1])
			keep.append(idx[i + 2])
	if keep.is_empty():
		return ArrayMesh.new()
	arrays[Mesh.ARRAY_INDEX] = keep
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return out


## Nobody walks on the plain past the landing zone's bank.
func _nav_mesh(agent: Dictionary) -> NavigationMesh:
	var nm := super(agent)
	var box := nm.filter_baking_aabb
	box.position.x = -183.0
	box.size.x = half + 183.0
	nm.filter_baking_aabb = box
	return nm


# ---------------------------------------------------------------- building off the ground

var _off := Vector3.ZERO


## Run a builder written for a deck at y 0 round the origin as if the origin
## were at `off`: it reads the ground there, and what it built moves there.
func _shifted(off: Vector3, build_it: Callable) -> void:
	var parents := {deco: deco.get_child_count(), nav_region: nav_region.get_child_count()}
	var lists := [cargo_trim, freight_trim, lamp_trim]
	var had := lists.map(func(l: Array) -> int: return l.size())
	var batched := {}
	for key in batches:
		batched[key] = batches[key].xf.size()
	_off = off
	build_it.call()
	_off = Vector3.ZERO
	for parent: Node in parents:
		for i in range(parents[parent], parent.get_child_count()):
			(parent.get_child(i) as Node3D).position += off
	for i in lists.size():
		for k in range(had[i], lists[i].size()):
			lists[i][k] = (lists[i][k] as Transform3D).translated(off)
	for key in batches:
		var xf: Array = batches[key].xf
		for k in range(batched.get(key, 0), xf.size()):
			xf[k] = (xf[k] as Transform3D).translated(off)


func height_at(x: float, z: float) -> float:
	return super(x + _off.x, z + _off.z) - _off.y


func _occupy(center: Vector2, extent: Vector2) -> void:
	super(center + Vector2(_off.x, _off.z), extent)


func _mask_at(arr: PackedFloat32Array, x: float, z: float) -> float:
	return super(arr, x + _off.x, z + _off.z)


# ---------------------------------------------------------------- materials

## Embers under a black crust: the heart, and the last way down to it.
const VEIN := Color(1.0, 0.13, 0.035)
## Day through a tear, the company's lamps, the hatchery's pools, what grows in
## the cleft, the spine, and the lamp the survivors have.
const DAY := Color(0.70, 0.83, 1.0)
const LAMP := Color(0.80, 0.90, 1.0)
const BILE := Color(0.42, 0.95, 0.20)
const BONE := Color(0.86, 0.95, 0.80)
const VIOLET := Color(0.60, 0.34, 1.0)
const WARM := Color(1.0, 0.62, 0.27)
## What the ship's own seams and veins carry, by place: [x, z, how far it
## holds, how far it reaches, colour] (scripts/environment/place.gdshaderinc).
const PLACES := [
	[-54.0, 86.0, 34.0, 52.0, Vector3(0.16, 0.42, 0.07)],
	[80.0, -48.0, 34.0, 52.0, Vector3(0.36, 0.14, 0.86)],
	[0.0, -34.0, 20.0, 36.0, Vector3(0.40, 0.50, 0.38)],
	[0.0, -150.0, 64.0, 98.0, Vector3(1.0, 0.13, 0.035)],
]


func _make_materials() -> void:
	super()
	for key in ["hull", "corrode", "chitin"]:
		var m: ShaderMaterial = mats[key]
		m.set_shader_parameter("vein_color", Color(0.45, 0.24, 0.2))
		m.set_shader_parameter("vein_energy", 0.3)
	mats["flesh"] = Carcass.flesh()
	(mats.brood as ShaderMaterial).set_shader_parameter("seam_color", Vector3(0.22, 0.095, 0.07))
	(mats.brood as ShaderMaterial).set_shader_parameter("hide_gain", 2.6)
	(mats.brood as ShaderMaterial).set_shader_parameter("hide_drain", 0.8)
	var where := PackedVector4Array()
	var what := PackedVector3Array()
	for pl in PLACES:
		where.append(Vector4(pl[0], pl[1], pl[2], pl[3]))
		what.append(pl[4])
	where.resize(6)
	what.resize(6)
	for m: ShaderMaterial in [mats.brood, mats.flesh]:
		m.set_shader_parameter("place_count", PLACES.size())
		m.set_shader_parameter("places", where)
		m.set_shader_parameter("place_glow", what)
	# arteries run hot at the heart only
	mats["artery"] = mats.conduit.duplicate()
	(mats.artery as ShaderMaterial).set_shader_parameter("living", Vector3(0.75, 0.075, 0.02))
	(mats.conduit as ShaderMaterial).set_shader_parameter("living", Vector3(0.16, 0.10, 0.22))
	for k in [["flare", Color(4.0, 5.0, 6.5)], ["pale", Color(1.5, 1.75, 1.35)], ["ember_lamp", Color(5.0, 2.7, 0.9)]]:
		var lit := StandardMaterial3D.new()
		lit.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		lit.albedo_color = k[1]
		mats[k[0]] = lit
	brood_spores = Color(0.9, 1.7, 0.4)
	brood_light = Color(0.45, 1.0, 0.22)
	var burning := ShaderMaterial.new()
	burning.shader = preload("res://scripts/environment/burning_heart.gdshader")
	burning.set_shader_parameter("cuticle", load("res://assets/environment/cuticle.png"))
	burning.set_shader_parameter("cells", load("res://assets/environment/froth.png"))
	mats["core"] = burning


# ---------------------------------------------------------------- batches

## Small detail draws only near the camera (layer 2, like the jungle's small
## vegetation), everything else per 64 m cell.
var small_batches := {}


func _sbatch(mesh: Mesh, mat: Material, xf: Transform3D, shadows := false) -> void:
	var key := "%d|%d|%s" % [mesh.get_instance_id(), mat.get_instance_id(), shadows]
	if not small_batches.has(key):
		small_batches[key] = {"mesh": mesh, "mat": mat, "shadows": shadows, "xf": []}
	small_batches[key].xf.append(xf)


func _flush_batches() -> void:
	super()
	for key in small_batches:
		var b: Dictionary = small_batches[key]
		_multimesh(b.mesh, b.mat, b.xf, [], b.shadows, 2)
	small_batches.clear()


# ---------------------------------------------------------------- upper storeys

## A solid slab you walk on from `a` to `b` (its top surface), `w` wide: a rib
## as long as the span down each side and struts across underneath.
func _span(a: Vector3, b: Vector3, w: float) -> void:
	var y := (b - a).normalized()
	var side := y.cross(Vector3.UP).normalized()
	var up := side.cross(y)
	var down := up * 0.35
	_solid_beam(a - down, b - down, side, w, 0.7, mats.flesh)
	var n := maxi(int(a.distance_to(b) / 4.0), 1)
	for s in [-1.0, 1.0]:
		for k in n:
			var p: Vector3 = a.lerp(b, float(k) / n) + side * s * (w * 0.5 + 0.1) - up * 0.25
			var q: Vector3 = a.lerp(b, float(k + 1) / n) + side * s * (w * 0.5 + 0.1) - up * 0.25
			_batch(m_rib, mats.brood, _beam_xf(p, q, up, 1.2, 0.9))
	for k in n + 1:
		var p := a.lerp(b, float(k) / n) - up * 1.0
		_batch(m_rib, mats.brood, _beam_xf(p - side * w * 0.5, p + side * w * 0.5, up, 1.1, 0.9))
	var mid := (a + b) * 0.5
	if absf(b.y - a.y) < 1.0:
		_deck(mid, Vector2(w, Vector2(b.x - a.x, b.z - a.z).length()), PI * 0.5 - atan2(b.z - a.z, b.x - a.x))
	_occupy(Vector2(mid.x, mid.z), Vector2(absf(b.x - a.x) * 0.5 + w * 0.5, absf(b.z - a.z) * 0.5 + w * 0.5))


## A strut from the deck up to a slab's underside at `top`.
func _strut(top: Vector3, foot: Vector2) -> void:
	var g := Vector3(foot.x, height_at(foot.x, foot.y) - 0.5, foot.y)
	var root := _solid_beam(g, top, Vector3.RIGHT, 0.9, 0.9, mats.chitin)
	root.get_child(1).visible = false
	for k in 3:
		_batch(m_rib, mats.brood, _beam_xf(g.lerp(top, k / 3.0), g.lerp(top, (k + 1) / 3.0), Vector3.RIGHT, 2.0 - k * 0.3, 1.8 - k * 0.3))


## A deck of the hold torn out over the Bulkhead Hive. One end lies on the
## hive's floor (the way down); from the other a bridge crosses the cleft to the
## Spine Hive, over the road to the Heart Gate.
func _fallen_deck() -> void:
	_span(Vector3(-40, 22, 5), Vector3(-37, 22, -10), 8.0)
	_span(Vector3(-37, 22, -8), Vector3(-37, 22, -22), 8.0)
	_span(Vector3(-41, 22, -15), Vector3(-45, 9.7, -48), 5.5)
	_span(Vector3(-36, 22, -19.5), Vector3(-14, 22, -31.5), 5.0)
	_span(Vector3(-15, 22, -31), Vector3(16, 22, -38), 5.0)
	_span(Vector3(15, 22, -37.8), Vector3(44, 22, -44.4), 5.0)
	_span(Vector3(41, 22, -44), Vector3(50, 22, -44), 7.0)
	_span(Vector3(47, 22, -46), Vector3(54, 9.7, -76), 5.5)
	for s in [[Vector3(-37, 21.3, -7), Vector2(-34.5, -5)], [Vector3(-41, 21.3, -5), Vector2(-44.5, -4)],
			[Vector3(-34, 21.3, -21), Vector2(-31.5, -27.5)], [Vector3(46, 21.3, -41.5), Vector2(47, -37)]]:
		_strut(s[0], s[1])
	# where it tore: plates hanging off the edge
	for k in 4:
		var p := Vector3(-43.6 + k * 0.6, 21.4, -2.5 - k * 2.8)
		_batch(m_box, mats.flesh, Transform3D(Basis.from_euler(Vector3(0.2 * sin(k * 2.0), 0.1, 0.5 + 0.25 * sin(k * 1.7))).scaled_local(Vector3(0.25, 2.2 + 1.3 * absf(sin(k * 2.3)), 2.6)), p))


## Half a bridge over the shaft, broken off in the air.
func _broken_span() -> void:
	_span(Vector3(9, 38, 141), Vector3(31, 38.6, 139), 4.5)
	for k in 5:
		var p := Vector3(31.5, 38.0 - k * 0.3, 137.0 + k * 1.0)
		_batch(m_box, mats.flesh, _beam_xf(p, p + Vector3(2.0 + 1.6 * absf(sin(k * 1.9)), -1.6 + 0.4 * k, 0.6), Vector3.UP, 0.5, 0.7))
	# the other half: a stump high on the far wall
	for k in 3:
		_batch(m_rib, mats.brood, _beam_xf(Vector3(72 - k * 5.0, 41 - k * 0.7, 138), Vector3(67 - k * 5.0, 40.3 - k * 0.7 - k * k * 0.3, 138), Vector3.UP, 3.4 - k * 0.7, 3.0 - k * 0.6))


# ---------------------------------------------------------------- set pieces

## A concrete pad with landing lights where the dropship sets down.
func _landing_pad() -> void:
	var c := LANDING
	_occupy(Vector2(c.x, c.z), Vector2(10, 10))
	_box(Vector3(16, 0.2, 16), c + Vector3.UP * 0.1, Shaders.deck_material(true), Vector3.ZERO, false)
	FieldKit.new().landing(deco, c)
	for s in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		_light(c + Vector3(s.x * 7.4, 0.35, s.y * 7.4), Color(1.0, 0.55, 0.2), 0.8, 6.0)
	_sandbag_arc(c, 12.0, PI * 0.5 - 0.95, PI * 0.5 - 0.35, 4)
	_flood_mast(c + Vector3(6, 0, 12), Vector3(-104, 44, 162))
	_crate_stacks([c + Vector3(-4, 0, 11), c + Vector3(1, 0, -11)], false)


## The Spine Hive's set piece: a snapped length of the ship's spine lying
## across the deck. Vertebrae (solid chitin blocks) in a curving line, a
## broken rib arching high over the hive's heart, and conduits torn loose.
func _spine(c: Vector3) -> void:
	var sr := RandomNumberGenerator.new()
	sr.seed = 9071
	# vertebrae along an arc north of the heart's clearing
	for k in 9:
		var a := lerpf(-1.1, 1.1, k / 8.0)
		var p := c + Vector3(sin(a) * 26.0, 0, -cos(a) * 9.0 - 4.0)
		if k == 4:
			continue   # the gap the trail runs through
		p.y = height_at(p.x, p.z)
		var sz := Vector3(sr.randf_range(3.2, 4.2), sr.randf_range(2.6, 3.6), sr.randf_range(2.8, 3.6))
		_box(sz, p + Vector3.UP * (sz.y * 0.45), mats.chitin, Vector3(sr.randf_range(-0.1, 0.1), a + PI * 0.5, sr.randf_range(-0.12, 0.12)))
		# a spinous process sticking up out of each
		_batch(m_cone, mats.chitin, Transform3D(Basis.from_euler(Vector3(sr.randf_range(-0.3, 0.3), a, 0)).scaled_local(Vector3(0.9, sr.randf_range(3.0, 5.0), 0.9)), p + Vector3.UP * (sz.y + 1.0)))
		_occupy(Vector2(p.x, p.z), Vector2(3.0, 3.0))
	# the broken rib: up out of the deck on the west, over the heart, down
	# behind it on the east; low parts solid, high parts out of reach
	var pts: Array = []
	for k in 13:
		var f := k / 12.0
		var x := lerpf(-24.0, 22.0, f)
		var hgt := sin(f * PI) * 17.0 - 1.0
		pts.append(c + Vector3(x, hgt, -6.0 + sin(f * PI * 1.5) * 4.0))
	for k in 12:
		var a: Vector3 = pts[k]
		var b: Vector3 = pts[k + 1]
		var lo := minf(a.y, b.y) - height_at(a.x, a.z)
		if lo < 4.0:
			_solid_beam(a, b, Vector3.UP, 2.2, 1.8, mats.hull).get_child(1).visible = false
		_batch(m_rib, mats.brood, _beam_xf(a, b, Vector3.UP, 3.0, 2.8))
	_occupy(Vector2(c.x - 23.0, c.z - 6.0), Vector2(3, 3))
	_occupy(Vector2(c.x + 21.0, c.z - 6.0), Vector2(3, 3))
	# torn conduits hanging off the rib
	for k in 3:
		var from: Vector3 = pts[4 + k * 2]
		_hanging_cable(from, from + Vector3(sr.randf_range(-3, 3), -from.y + height_at(from.x, from.z) + 3.4, sr.randf_range(-6, -3)), 1.0, 0.3, mats.conduit)
	_glow_light(c + Vector3(0, 6.0, -12.0), THORN, 1.6, 18.0)


## The reactor chamber: the heart hung in the middle of a round floor, held by
## six claws and fed by arteries out of the vault and along the deck.
func _chamber() -> void:
	var c := HEART
	var s := 1.6
	_occupy(Vector2(c.x, c.z), Vector2(11, 11))
	var floor_y := height_at(c.x, c.z)
	var core := _deco_mesh(Reactor.new().heart(), mats.core, Vector3(c.x, floor_y + 11.0, c.z), Vector3(5.0, 6.0, 4.7), Vector3(0.16, 0.5, -0.2), null, false)
	core.name = "ReactorHeart"
	core.add_to_group("reactor_core")
	_glow_light(core.position + Vector3(0, -1.0, 0), Color(1.0, 0.22, 0.06), 3.2, 34.0)
	_glow_light(core.position + Vector3(0, -7.0, 0), Color(1.0, 0.36, 0.1), 2.2, 15.0)
	var claw := Brood.new().spine(true)
	for k in 6:
		var a := deg_to_rad(15.0 + k * 60.0)
		var dir := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-dir.z, 0, dir.x)
		_claw(claw, c, floor_y, dir, side, s)
		# an artery out across the floor to the wall, half buried
		var far := c + dir * 47.0 + side * rng.randf_range(-6.0, 6.0)
		var cpts: Array = []
		for st in 13:
			var q := (c + dir * 6.4 * s).lerp(far, st / 12.0)
			q.y = height_at(q.x, q.z) - 0.27
			cpts.append(q)
		_cable(cpts, 0.45, mats.artery)
	# arteries up into the vault: thick where they leave the heart, spreading
	# as they climb
	for k in 9:
		var a := k * TAU / 9.0 + 0.2
		var out := 7.0 + 6.5 * absf(sin(k * 2.4))
		var from := core.position + Vector3(cos(a) * 1.9, 4.6, sin(a) * 1.8)
		var to := Vector3(c.x + cos(a + 0.5) * out, 0, c.z + sin(a + 0.5) * out)
		to.y = _lid(to.x, to.z) + 0.6
		var prev := from
		for st in range(1, 11):
			var f := st / 10.0
			var q := from.lerp(to, f)
			var bow := sin(f * PI) * (1.6 + 0.8 * sin(k * 1.3))
			q += Vector3(cos(a + f * 2.0), 0, sin(a + f * 2.0)) * bow
			q.y = lerpf(from.y, to.y, pow(f, 0.8))
			var r := lerpf(1.7, 0.75, f)
			_batch(m_rib, mats.flesh if k % 3 == 0 else mats.brood, _beam_xf(prev, q, Vector3.RIGHT, r, r))
			prev = q
	# low embers round the foot of the wall: enough to see the size of it, and
	# whatever stands against it
	for k in 9:
		var a := TAU * k / 9.0 + 0.3
		var p := c + Vector3(cos(a), 0, sin(a)) * 47.0
		p.y = height_at(p.x, p.z)
		_glow_light(p + Vector3.UP * 3.0, Color(1.0, 0.30, 0.08), 3.4, 20.0)
	for k in 14:
		var a := rng.randf() * TAU
		var p := c + Vector3(cos(a), 0, sin(a)) * rng.randf_range(12.0, 15.0)
		var hgt := rng.randf_range(1.0, 2.6)
		var lean := Vector3(rng.randf_range(-0.3, 0.3), 0, rng.randf_range(-0.3, 0.3))
		# the way in from the mouth, where you stand to choose, and the line
		# from there to where the Colossus lies stay clear
		if p.z > c.z + 6.0 and absf(p.x) < 8.0 or _seg_dist(Vector2(p.x, p.z), Vector2(c.x - 14.0, c.z + 20.0), Vector2(FOLDED.x, FOLDED.z)) < 4.0:
			continue
		p.y = height_at(p.x, p.z)
		_batch(m_quill, mats.brood, Transform3D(Basis.from_euler(lean).scaled_local(Vector3(0.25, hgt, 0.25)), p + Vector3.UP * hgt * 0.4), false)
	# keep scatter off the floor the Colossus walks and the holdout ring
	_occupy(Vector2(c.x, c.z), Vector2(CHAMBER_R, CHAMBER_R))


# ---------------------------------------------------------------- membrane gates

## Gate specs for campaign/membranes.gd: {id, at, yaw (0: spans x), half_w,
## pylons: [Vector3], sealed (pylons shielded until the finale opens),
## behind: [[type, Vector3]] (what charges out when it opens)}.
func membrane_gates() -> Array:
	return [
		{"id": "heart_1", "title": "Heart Gate", "at": Vector3(0, 0, -62), "yaw": 0.0, "half_w": 12.0, "sealed": true,
			"pylons": [Vector3(-7, 0, -47), Vector3(7, 0, -47)],
			"behind": [["bulwark", Vector3(0, 0, -74)], ["trooper", Vector3(-4, 0, -68)], ["trooper", Vector3(4, 0, -67)],
				["stalker", Vector3(-3, 0, -71)], ["stalker", Vector3(3, 0, -72)]]},
		{"id": "heart_2", "title": "Inner Gate", "at": Vector3(0, 0, -80), "yaw": 0.0, "half_w": 12.0,
			"pylons": [Vector3(-4.5, 0, -71), Vector3(4.5, 0, -71)],
			"behind": [["lancer", Vector3(0, 0, -92)], ["trooper", Vector3(-3, 0, -85)], ["trooper", Vector3(3, 0, -86)],
				["stalker", Vector3(-2, 0, -88)]]},
		{"id": "heart_3", "title": "Chamber Gate", "at": Vector3(0, 0, -96), "yaw": 0.0, "half_w": 12.0,
			"pylons": [Vector3(-4.5, 0, -89), Vector3(4.5, 0, -89)],
			"behind": [["bulwark", HEART + Vector3(-12, 0, 24)], ["bulwark", HEART + Vector3(12, 0, 24)],
				["trooper", HEART + Vector3(-20, 0, 12)], ["trooper", HEART + Vector3(20, 0, 12)],
				["lancer", HEART + Vector3(-24, 0, -8)], ["lancer", HEART + Vector3(24, 0, -8)]]},
		# shortcuts between decks: from the hatchery down to the Bulkhead Hive,
		# opened from below only; from the hold down to the Spine Hive, with a
		# pylon on each side
		{"id": "hatchery_pass", "title": "Hatchery Pass Gate", "at": Vector3(-60, 0, 34), "yaw": 0.0, "half_w": 8.5, "optional": true,
			"pylons": [Vector3(-68, 0, 11), Vector3(-54, 0, 13)]},
		{"id": "spine_pass", "title": "Spine Pass Gate", "at": Vector3(62, 0, -1), "yaw": 0.0, "half_w": 8.5, "optional": true,
			"pylons": [Vector3(57, 0, 22), Vector3(68, 0, -22)]},
	]


## Gate bodies (they block movement and the navmesh until membranes.gd opens
## them) and their chitin frames.
func _gates() -> void:
	# As with the original shared skin, all gates beat at one rate.
	var gate_pulse := randf_range(1.73, 2.09)
	for spec in membrane_gates():
		var at: Vector3 = spec.at
		var hw: float = spec.half_w
		var yaw: float = spec.yaw
		var b := Basis(Vector3.UP, yaw)
		var gy := height_at(at.x, at.z)
		var lo := gy
		for i in 9:
			var q: Vector3 = at + b * Vector3(lerpf(-hw, hw, i / 8.0), 0, 0)
			lo = minf(lo, height_at(q.x, q.z))
		var top := gy + 9.0
		var bottom := lo - 3.0
		var body := StaticBody3D.new()
		body.name = "Gate_" + str(spec.id)
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = Vector3(hw * 2.0, top - bottom, 1.2)
		cs.shape = sh
		body.add_child(cs)
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(hw * 2.0, top - bottom, 0.5)
		bm.subdivide_width = ceili(hw * 5.0)
		bm.subdivide_height = 48
		var skin := ShaderMaterial.new()
		skin.shader = preload("res://scripts/environment/membrane.gdshader")
		skin.set_shader_parameter("pulse_speed", gate_pulse)
		skin.set_shader_parameter("living", Vector3(0.7, 0.05, 0.022))
		skin.set_shader_parameter("node", Vector3(1.0, 0.16, 0.14))
		skin.set_shader_parameter("socket", gy + 7.0 - (top + bottom)*0.5)
		skin.set_shader_parameter("cuticle", load("res://assets/environment/cuticle.png"))
		mi.mesh = bm
		mi.material_override = skin
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		body.add_child(mi)
		body.position = Vector3(at.x, (top + bottom) * 0.5, at.z)
		body.basis = b
		nav_region.add_child(body)
		_gate_frame(Vector3(at.x,top,at.z),b,hw)
		_occupy(Vector2(at.x, at.z), Vector2(hw + 1.0, hw + 1.0) if absf(yaw) > 0.7 else Vector2(hw + 1.0, 3.0))
		for p in spec.pylons:
			_occupy(Vector2(p.x, p.z), Vector2(2.5, 2.5))
		gates[str(spec.id)] = {"body": body, "mesh": mi, "spec": spec}


# Arc the two branches in from the banks. Small teeth bridge the seam
# at the top of the membrane. They stay on the header when it tears away.
func _gate_frame(c: Vector3, b: Basis, hw: float) -> void:
	var count := ceili(hw/3.6)
	for s: float in [-1,1]:
		var side := b.x*s
		var tip := c + side*(hw+0.568) + Vector3.UP*0.369
		var foot := tip
		foot.y = minf(height_at(tip.x,tip.z)-1.0,tip.y-0.5)
		_batch(m_rib,mats.brood,_beam_xf(foot,tip+Vector3.UP*0.437,b.x,2.11,2.18))
		for j in count:
			var f := (j+1.0)/count
			var p := c + side*(hw+0.568)*(1.0-f) + Vector3.UP*(0.146+0.264*sin(f*PI))
			_batch(m_rib,mats.brood,_beam_xf(tip,p,Vector3.UP,1.91+0.38*f,2.368))
			var fang := p + side*1.18
			_batch(m_quill,mats.brood,_beam_xf(fang,fang-Vector3.UP*(1.302+f*0.476)-side*0.56,b.x,0.543,0.813,0.0))
			tip = p


## Ribs that came down: ship.gd's boxes under real ones, broken in the middle
## and thinning to the tip.
func _fallen_ribs(ribs: Array = FALLEN_RIBS) -> void:
	for f in ribs:
		var c: Vector3 = f[0]
		var r: float = f[1]
		_occupy(Vector2(c.x, c.z), Vector2(r * 0.6, r * 0.6))
		var prev := Vector3.ZERO
		for k in 9:
			var a: float = f[2] + k * 0.19
			var p := c + Vector3(cos(a), 0, sin(a)) * r
			p.y = height_at(p.x, p.z) + 0.5 + sin(k / 8.0 * PI) * 0.5
			if k > 0 and k != 5:
				_solid_beam(prev, p, Vector3.UP, 1.5, 1.4, mats.hull).get_child(1).visible = false
				var thick := 2.3 - k * 0.12
				_batch(m_rib, mats.brood, _beam_xf(prev, p, Vector3.UP, thick, thick))
			prev = p


# ---------------------------------------------------------------- light

## A work light the company left on a stand: the trail they strung on the way
## in, which is the way to go. A bulb no higher than an enemy's chest has no
## collider to snag anyone on.
func _work_light(x: float, z: float, y := INF, energy := 2.6) -> void:
	var p := Vector3(x, height_at(x, z) if y == INF else y, z)
	_batch(m_box, mats.metal_dark, Transform3D(Basis().scaled(Vector3(0.5, 0.06, 0.5)), p + Vector3.UP * 0.03), false)
	_rod(p, p + Vector3.UP * 1.5, 0.03, mats.metal_dark)
	_light(p + Vector3.UP * 1.55, LAMP, energy, 17.0)


## A flare on the ground, burning at the mouth of a way they went down.
func _flare(x: float, z: float) -> void:
	var p := Vector3(x, height_at(x, z) + 0.06, z)
	_batch(m_cyl, mats.flare, Transform3D(Basis.from_euler(Vector3(PI * 0.5, x * 1.7, 0)).scaled_local(Vector3(0.035, 0.32, 0.035)), p), false)
	_glow_light(p + Vector3.UP * 0.5, LAMP, 3.6, 15.0)


## What grows in the cleft and gives it its light: clusters of pale bulbs up
## both walls and hung from the vault, thickest over the way to the gate.
func _pale_growth() -> void:
	var own := RandomNumberGenerator.new()
	own.seed = 88
	for k in 46:
		var a := own.randf() * TAU
		var at := Vector2(cos(a) * own.randf_range(17.0, 25.0), -36.0 + sin(a) * own.randf_range(14.0, 21.0))
		var foot := height_at(at.x, at.y)
		if foot < 11.0 or foot > 30.0:
			continue
		for i in own.randi_range(4, 9):
			var o := Vector2(own.randf_range(-1.6, 1.6), own.randf_range(-1.6, 1.6))
			var g := height_at(at.x + o.x, at.y + o.y)
			if g > 34.0:
				continue
			var r := own.randf_range(0.07, 0.26)
			_sbatch(m_blister, mats.pale, Transform3D(Basis().scaled(Vector3.ONE * r), Vector3(at.x + o.x, g + r * 0.3, at.y + o.y)))
	for k in 20:
		var at := Vector2(own.randf_range(-15, 15), own.randf_range(-49, -24))
		var top := _lid(at.x, at.y)
		if top <= SHUT or top >= OPEN:
			continue
		var drop := own.randf_range(1.5, 6.0)
		_rod(Vector3(at.x, top + 0.5, at.y), Vector3(at.x, top - drop, at.y), 0.025, mats.metal_dark)
		_batch(m_blister, mats.pale, Transform3D(Basis().scaled(Vector3.ONE * own.randf_range(0.16, 0.34)), Vector3(at.x, top - drop, at.y)), false)


## Day through a hole in the skin: a shaft of it, and the patch it makes.
func _shaft_of_light(x: float, z: float, r: float, energy: float) -> void:
	var top := _lid(x, z) + 5.0
	var foot := height_at(x, z)
	var sl := SpotLight3D.new()
	sl.light_color = DAY
	sl.light_energy = energy
	sl.spot_range = (top - foot) * 1.5
	sl.spot_angle = rad_to_deg(atan2(r + 1.0, 5.0)) * 0.5
	sl.spot_attenuation = 0.35
	sl.light_volumetric_fog_energy = 2.6
	sl.position = Vector3(x + 2.0, top, z)
	sl.add_to_group("lamp")
	sl.set_meta("base_energy", energy)
	sl.set_meta("can_shadow", true)
	deco.add_child(sl)
	sl.look_at(Vector3(x - 3.0, foot, z + 2.0), Vector3.FORWARD)


const FLARES := [[-20, 157], [9, 146], [58, 116], [31, 106], [9, 121], [-24, 82], [-79, 66], [24, 3], [-11, 37], [71, 33], [-10, -31], [-62, -56], [-3, -46]]


func _lights() -> void:
	# the day through the wound, and what of it reaches into the hall
	for l in [[Vector3(-132, 60, 176), Vector3(-86, 38, 158), 9.0, 95.0, 24.0], [Vector3(-168, 66, 190), Vector3(-114, 46, 160), 6.0, 95.0, 34.0]]:
		var sl := SpotLight3D.new()
		sl.light_color = DAY
		sl.light_energy = l[2]
		sl.spot_range = l[3]
		sl.spot_angle = l[4]
		sl.spot_attenuation = 0.5
		sl.light_volumetric_fog_energy = 2.5
		sl.position = l[0]
		sl.add_to_group("lamp")
		sl.set_meta("base_energy", l[2])
		sl.set_meta("can_shadow", true)
		deco.add_child(sl)
		sl.look_at(l[1], Vector3.UP)
	for h in holes:
		_shaft_of_light(h[0], h[1], h[2], 12.0)
	# a wash over each chamber, so that its walls and vault can be made out: the
	# colour tells you which one you're in
	for w in [[0, Color(0.62, 0.74, 0.92), 2.2], [SHAFT, Color(0.52, 0.72, 0.86), 3.2], [2, Color(0.55, 0.72, 1.0), 2.0], [3, Color(0.70, 0.74, 0.80), 1.8],
			[4, Color(0.52, 0.82, 0.34), 3.2], [5, Color(0.66, 0.76, 0.92), 3.0], [6, Color(0.55, 0.72, 1.0), 2.0], [7, Color(0.80, 0.78, 0.58), 2.8],
			[8, Color(0.54, 0.40, 1.0), 4.8], [9, Color(0.78, 0.92, 0.78), 2.8], [10, Color(0.62, 0.70, 0.66), 1.6], [11, Color(1.0, 0.36, 0.15), 8.0]]:
		var c: Array = CHAMBERS[w[0]]
		var room: float = float(c[6])
		var wash := OmniLight3D.new()
		wash.light_color = w[1]
		wash.light_energy = w[2]
		wash.light_specular = 0.25
		wash.omni_range = maxf(c[2], c[3]) * 1.25
		wash.omni_attenuation = 0.7
		wash.position = Vector3(c[0], float(c[4]) + room * 0.55, c[1])
		if w[0] == 11:   # not from inside the heart
			wash.position.y = room * 0.8
		wash.add_to_group("lamp")
		wash.set_meta("base_energy", w[2])
		deco.add_child(wash)
	# the company's lamps, from the wound to the base and on to the gate
	for p in [[-96, 156], [-74, 156], [-50, 154], [-26, 159], [-4, 152], [40, 171], [66, 146], [21, 116], [24, 98], [2, 118], [-22, 94], [-14, 70], [18, 6], [9, -14], [-9, -44], [86, 128], [90, 80], [-14, 30], [-88, 54], [-98, 14]]:
		_work_light(p[0], p[1])
	# on the fallen deck and its bridge
	for p in [Vector3(-37, 22, 6.5), Vector3(-34, 22, -20.5), Vector3(0, 22, -32.3), Vector3(42, 22, -41.5)]:
		_work_light(p.x, p.z, p.y, 2.0)
	# where a way goes down, a flare in the mouth of it
	for p in FLARES:
		_flare(p[0], p[1])
	_pale_growth()
	# the ship's own, and in each way a little of what lies at the end of it
	for l in [[-106, 164, 7.0, DAY, 2.6, 20.0], [36, 140, 5.0, DAY, 1.6, 26.0], [52, 120, 3.0, DAY, 0.9, 16.0], [24, 146, 1.5, BILE, 1.2, 12.0], [36, 168, 6.0, DAY, 0.8, 16.0],
			[-59, 128, 3.0, BILE, 1.0, 13.0], [-62, 84, 1.6, BILE, 2.4, 24.0], [-46, 96, 1.4, BILE, 2.0, 20.0], [-84, 74, 1.4, BILE, 1.8, 18.0], [-57, 64, 5.0, BILE, 1.0, 16.0],
			[-4, 112, 3.5, BILE, 1.5, 15.0], [-12, 74, 4.0, LAMP, 0.9, 14.0], [30, 60, 7.0, LAMP, 2.0, 26.0], [68, 20, 5.0, VIOLET, 0.9, 16.0], [52, 92, 6.0, LAMP, 0.8, 20.0], [70, 64, 5.0, DAY, 0.8, 14.0],
			[97, 108, 4.0, DAY, 0.9, 12.0], [100, 90, 5.0, DAY, 1.2, 15.0], [106, 138, 5.0, LAMP, 1.0, 17.0],
			[-108, 26, 5.0, LAMP, 1.0, 17.0], [-96, -6, 4.0, BILE, 0.8, 16.0], [-70, -46, 5.0, BONE, 1.4, 20.0], [-52, 2, 4.0, DAY, 1.0, 15.0], [-94, -30, 1.4, BILE, 1.6, 17.0],
			[-60, 34, 5.0, BILE, 0.8, 13.0], [62, 0, 5.0, VIOLET, 1.0, 13.0], [-60, -76, 4.0, BONE, 0.9, 14.0], [-28, -60, 4.0, BONE, 0.9, 12.0],
			[52, -56, 4.0, VIOLET, 2.0, 20.0], [80, -62, 6.0, VIOLET, 2.2, 24.0], [106, -44, 3.0, VIOLET, 2.8, 20.0], [32, -43, 4.0, VIOLET, 1.1, 14.0], [-24, -27, 4.0, BONE, 1.0, 14.0],
			[0, -36, 5.0, BONE, 1.5, 18.0], [12, -20, 5.0, BONE, 1.3, 15.0], [0, -56, 5.0, VEIN, 1.3, 13.0], [0, -72, 7.0, VEIN, 1.6, 15.0], [0, -88, 6.5, VEIN, 1.9, 15.0], [0, -104, 7.0, VEIN, 2.2, 17.0]]:
		_glow_light(Vector3(l[0], height_at(l[0], l[1]) + float(l[2]), l[1]), l[3], float(l[4]) * 2.2, float(l[5]) * 1.25)


## The air by where the camera stands. It is lighter than what stands in it, so
## that shapes stay readable to 40 m and beyond. [middle x, z, radius it holds
## to, radius it's gone by, fog colour, fog density, ambient colour, energy].
const AIRS := [
	[-150.0, 166.0, 42.0, 80.0, Color(0.40, 0.36, 0.37), 0.0060, Color(0.60, 0.65, 0.76), 0.45],     # outside
	[-58.0, 162.0, 34.0, 56.0, Color(0.27, 0.32, 0.38), 0.0070, Color(0.56, 0.62, 0.72), 0.38],      # the wound hall
	[36.0, 140.0, 34.0, 50.0, Color(0.22, 0.30, 0.34), 0.0085, Color(0.46, 0.59, 0.66), 0.45],       # the shaft
	[-54.0, 90.0, 42.0, 54.0, Color(0.18, 0.26, 0.13), 0.0095, Color(0.52, 0.61, 0.44), 0.5],       # the hatchery
	[30.0, 50.0, 46.0, 60.0, Color(0.25, 0.29, 0.35), 0.0095, Color(0.54, 0.60, 0.68), 0.46],        # the hold
	[-66.0, -20.0, 38.0, 54.0, Color(0.29, 0.29, 0.21), 0.0105, Color(0.62, 0.60, 0.48), 0.46],      # the bulkhead
	[80.0, -46.0, 38.0, 54.0, Color(0.32, 0.25, 0.48), 0.0110, Color(0.58, 0.53, 0.76), 0.55],       # the spine
	[0.0, -34.0, 24.0, 38.0, Color(0.30, 0.35, 0.30), 0.0105, Color(0.62, 0.68, 0.61), 0.46],        # the cleft
	[-95.0, -80.0, 13.0, 20.0, Color(0.20, 0.13, 0.07), 0.0080, Color(0.72, 0.58, 0.44), 0.55],      # the survivors
	[0.0, -150.0, 62.0, 90.0, Color(0.44, 0.14, 0.06), 0.0085, Color(0.72, 0.46, 0.37), 0.55],     # the heart
]
const AIR := [Color(0.18, 0.20, 0.22), 0.0085, Color(0.54, 0.57, 0.61), 0.45]


## Keeps the air going while the game is paused, for tests/views.gd (which
## pauses it before it takes its pictures) as much as for photo mode.
class Air extends Node:
	func _init() -> void:
		name = "Air"
		process_mode = Node.PROCESS_MODE_ALWAYS

	func _process(_delta: float) -> void:
		get_parent()._breathe()


func _breathe() -> void:
	var env := get_world_3d().environment
	var cam := get_viewport().get_camera_3d()
	if env == null or cam == null:
		return
	var p := cam.global_position
	var fog: Color = AIR[0]
	var density: float = AIR[1]
	var amb: Color = AIR[2]
	var energy: float = AIR[3]
	for a in AIRS:
		var f := 1.0 - smoothstep(a[2], a[3], Vector2(p.x - a[0], p.z - a[1]).length())
		if f <= 0.0:
			continue
		fog = fog.lerp(a[4], f)
		density = lerpf(density, a[5], f)
		amb = amb.lerp(a[6], f)
		energy = lerpf(energy, a[7], f)
	env.fog_light_color = fog
	env.fog_density = density * (0.6 if env.volumetric_fog_enabled else 1.0)
	env.ambient_light_color = amb
	env.ambient_light_energy = energy


# ---------------------------------------------------------------- where people have been

## The survivors' room: a lantern in the middle of the back wall and one by the
## mouth, warm where nothing else in the ship is, and what they carried in along
## the walls. The floor stays clear.
func _survivors_room() -> void:
	var c := SURVIVORS
	_occupy(Vector2(c.x, c.z), Vector2(14, 12))
	_occupy(Vector2(-80, -78), Vector2(7, 4))
	for p: Vector3 in [Vector3(-104.5, 8, -78), Vector3(-83.5, 8, -76.9)]:
		var y := height_at(p.x, p.z)
		_box(Vector3(0.7, 0.55, 0.5), Vector3(p.x, y + 0.27, p.z), mats.crate, Vector3(0, 0.3, 0))
		_batch(m_cyl, mats.ember_lamp, Transform3D(Basis().scaled(Vector3(0.07, 0.2, 0.07)), Vector3(p.x, y + 0.67, p.z)), false)
	_glow_light(c + Vector3(-8.6, 1.9, 1.6), WARM, 9.0, 24.0)
	_glow_light(c + Vector3(0, 4.6, 0), WARM, 5.0, 18.0)
	_glow_light(Vector3(-79.5, 9.6, -77.6), WARM, 8.0, 22.0)
	for p: Vector3 in [Vector3(-104.0, 0, -86.0), Vector3(-101.0, 0, -87.8), Vector3(-92.0, 0, -89.6), Vector3(-90.2, 0, -89.7), Vector3(-100.0, 0, -71.4)]:
		_box(Vector3(1.1, 0.7, 0.8), Vector3(p.x, height_at(p.x, p.z) + 0.35, p.z), mats.crate, Vector3(0, p.x, 0))
	# nothing on the enemies' layer gets past the mouth
	var guard := StaticBody3D.new()
	guard.name = "SurvivorsGuard"
	guard.collision_layer = EnemyScript.ENEMY_ONLY_LAYER
	guard.collision_mask = 0
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(1.0, 7.0, 9.0)
	cs.shape = sh
	guard.add_child(cs)
	guard.position = Vector3(-77.5, 9.0, -77.6)
	guard.rotation.y = 0.2
	add_child(guard)


## Off both navmeshes: the survivors' room and the way into it.
func _extend_nav_source(src: NavigationMeshSourceGeometryData3D) -> void:
	src.add_projected_obstruction(PackedVector3Array([Vector3(-112, 0, -96), Vector3(-76.5, 0, -96), Vector3(-76.5, 0, -66), Vector3(-112, 0, -66)]), 2.0, 16.0, true)


## Whether `p` is somewhere enemies are kept out of on purpose.
func off_nav(p: Vector3) -> bool:
	return p.x < -75.0 and p.x > -112.0 and p.z < -66.0 and p.z > -96.0


## What the company lost on the way in, along the way they went: containers off
## a sled at the wound, a hauler that went over the edge of the shaft and still
## has its lamps on, plates and crates down to the cleft.
func _wreckage() -> void:
	var lost := RandomNumberGenerator.new()
	lost.seed = 515
	_container(Vector3(-84, 38, 151), 0.5, mats.olive)
	_occupy(Vector2(-84, 151), Vector2(4, 4))
	_hauler(Vector3(24.5, 22, 126), -2.5)
	_container(Vector3(59, 22, 72), 1.25, mats.olive)
	_occupy(Vector2(59, 72), Vector2(4, 4))
	_crate_stacks([Vector3(-31, 38, 151), Vector3(44, 22, 112), Vector3(17, 22, 98), Vector3(-27, 22, 101), Vector3(-47, 10, 6), Vector3(16, 10, -28)], false)
	# wing skin and hull plate off the dropship, dropped where they were dragged
	for p: Vector2 in [Vector2(-70, 170), Vector2(-20, 163), Vector2(48, 160), Vector2(14, 128), Vector2(-14, 92), Vector2(44, 82), Vector2(12, 76), Vector2(-52, 12), Vector2(9, -26), Vector2(58, -22)]:
		if not _roomy(p, 2.0):
			continue
		for k in 3:
			var o := p + Vector2(lost.randf_range(-2.4, 2.4), lost.randf_range(-2.4, 2.4))
			var size := Vector3(lost.randf_range(0.9, 2.6), 0.07, lost.randf_range(0.7, 1.7))
			_batch(m_box, [mats.olive, mats.metal, mats.metal_dark][k], Transform3D(Basis.from_euler(Vector3(lost.randf_range(-0.12, 0.12), lost.randf() * TAU, lost.randf_range(-0.16, 0.16))).scaled_local(size), Vector3(o.x, height_at(o.x, o.y) + 0.1, o.y)))
		_occupy(p, Vector2(2, 2))


## A hauler on its side with one pair of lamps still burning.
func _hauler(pos: Vector3, yaw: float) -> void:
	var b := Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, 0.14)
	var rot := b.get_euler()
	_box(Vector3(2.3, 1.9, 2.0), pos + b * Vector3(0, 1.45, 2.6), mats.olive, rot)
	_box(Vector3(2.4, 0.5, 4.6), pos + b * Vector3(0, 0.9, -0.9), mats.olive, rot)
	_box(Vector3(2.4, 1.2, 0.12), pos + b * Vector3(0, 1.7, -3.1), mats.olive, rot)
	for z: float in [2.4, -0.4, -2.2]:
		for s in [-1.0, 1.0]:
			_deco_mesh(m_cyl, mats.tyre, pos + b * Vector3(s * 1.1, 0.4, z), Vector3(0.5, 0.35, 0.5), (b * Basis(Vector3.BACK, PI * 0.5)).get_euler())
	for s in [-0.8, 0.8]:
		_deco_mesh(m_box, mats.flare, pos + b * Vector3(s, 1.2, 3.62), Vector3(0.3, 0.2, 0.05), rot, null, false)
	Salvage.new().truck(deco, Transform3D(b, pos))
	_occupy(Vector2(pos.x, pos.z), Vector2(4, 4))
	var beam := SpotLight3D.new()
	beam.light_color = LAMP
	beam.light_energy = 7.0
	beam.spot_range = 34.0
	beam.spot_angle = 26.0
	beam.light_volumetric_fog_energy = 3.0
	beam.position = pos + b * Vector3(0, 1.2, 3.9)
	beam.add_to_group("lamp")
	beam.set_meta("base_energy", 7.0)
	deco.add_child(beam)
	beam.look_at(beam.position + b * Vector3(0, -0.12, 1), Vector3.UP)


# ---------------------------------------------------------------- objective props

## Relay masts beside the uplink rings, cut down to fit under the skin.
func _uplink_masts() -> void:
	for u in [UPLINK_W, UPLINK_E]:
		var base := Vector3(u.x - 3.5, height_at(u.x - 3.5, u.z - 3.5), u.z - 3.5)
		_occupy(Vector2(u.x, u.z), Vector2(10, 10))
		_radio_mast(base, 8.0, false)
		_box(Vector3(1.6, 0.4, 1.6), base + Vector3.UP * 0.2, mats.concrete)


## Keep scatter off the hives, the sites, the holdout ring and the acid.
func _objective_sites() -> void:
	for p in [HATCH_HEART, BULK_HEART, SPINE_HEART]:
		_occupy(Vector2(p.x, p.z), Vector2(5, 5))
	for p in HATCH_PODS + BULK_PODS + SPINE_PODS + HATCH_ALARMS + BULK_ALARMS + SPINE_ALARMS + [POD_DRIFT, POD_VENT]:
		_occupy(Vector2(p.x, p.z), Vector2(3.0, 3.0))
	for p in [CACHE_DROP, CACHE_W, INTEL_LZ, INTEL_BASE, INTEL_HATCH, INTEL_DROP, INTEL_BULK, INTEL_GATE, NEST_G]:
		_occupy(Vector2(p.x, p.z), Vector2(2.5, 2.5))
	for h in hives():
		_occupy(Vector2(h.outpost.at.x, h.outpost.at.z), Vector2(3.0, 3.0))
	for sq in squads():
		for m in sq.members:
			_occupy(Vector2(m.post.x, m.post.z), Vector2(1.6, 1.6))
	_occupy(Vector2(HOLD.x, HOLD.z), Vector2(HOLD_R + 2.0, HOLD_R + 2.0))
	_occupy(Vector2(BASE_OFF.x, BASE_OFF.z - 4.0), Vector2(27, 27))
	for a in acid:
		_occupy(Vector2(a[0].x, a[0].z), Vector2(a[1] + 1.0, a[1] + 1.0))
	for u in uplinks():
		for p in u.approaches:
			_occupy(Vector2(p.x, p.z), Vector2(3.0, 3.0))
	for p in spawn_points:
		_occupy(Vector2(p.x, p.z), Vector2(3.0, 3.0))


# ---------------------------------------------------------------- scatter

## A point somewhere in the ship's rooms, `margin` m from the walls and off
## the ways, or INF.
func _spot(margin: float) -> Vector2:
	var c: Array = CHAMBERS[rng.randi_range(0, LITTERED - 1)]
	var p := Vector2(rng.randf_range(c[0] - c[2], c[0] + c[2]), rng.randf_range(c[1] - c[3], c[1] + c[3]))
	return p if _roomy(p, margin) else Vector2.INF


## Broken hull plates standing out of the deck: tall cover in the open.
func _zone_shards() -> void:
	var placed := 0
	var tries := 0
	while placed < 24 and tries < 2500:
		tries += 1
		var p := _spot(5.0)
		if p == Vector2.INF or not _is_free(p, 4.5) or _mask_at(path_mask, p.x, p.y) > 0.25 or _mask_at(wet_mask, p.x, p.y) > 0.2:
			continue
		placed += 1
		var hgt := rng.randf_range(3.0, 6.0)
		var w := rng.randf_range(2.5, 4.5)
		var yaw := rng.randf() * TAU
		var tilt := rng.randf_range(-0.25, 0.25)
		_shard(Vector3(p.x, height_at(p.x, p.y) + hgt * 0.42, p.y), Vector3(w, hgt, 0.5), Vector3(0, yaw, tilt), placed)
		_occupy(p, Vector2(w * 0.6, w * 0.6))


## Chitin growths: knobbly mounds, some sprouting Thorn spikes.
func _zone_growths() -> void:
	var placed := 0
	var tries := 0
	while placed < 90 and tries < 4000:
		tries += 1
		var p := _spot(1.2)
		if p == Vector2.INF or not _is_free(p, 2.5) or _mask_at(path_mask, p.x, p.y) > 0.4:
			continue
		placed += 1
		var s := rng.randf_range(0.8, 2.2)
		var body := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var sh := SphereShape3D.new()
		sh.radius = s * 0.85
		cs.shape = sh
		body.add_child(cs)
		body.position = Vector3(p.x, height_at(p.x, p.y) + s * 0.15, p.y)
		nav_region.add_child(body)
		# a mound's top is a flat enough cap to bake a navmesh island, and a
		# shoved trooper ended up on one with no way down (CI: STUCK wedged,
		# path to player NONE). A column over the cap on the enemy-only layer
		# keeps enemies off it; shots, grenades and the player pass through.
		var guard := StaticBody3D.new()
		guard.collision_layer = EnemyScript.ENEMY_ONLY_LAYER
		guard.collision_mask = 0
		var cap := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = sh.radius * 0.78
		cyl.height = 3.0
		cap.shape = cyl
		guard.add_child(cap)
		guard.position = body.position + Vector3.UP * (sh.radius * 0.6 + 1.5)
		add_child(guard)
		for k in 3:
			var o := Vector3(rng.randf_range(-0.5, 0.5), rng.randf_range(0.0, 0.4), rng.randf_range(-0.5, 0.5)) * s
			_batch(m_knuckle, mats.brood, Transform3D(Basis.from_euler(Vector3(rng.randf() * 0.4, rng.randf() * TAU, 0)).scaled_local(Vector3(s * 1.0, s * 0.75, s * 0.9) * (1.0 - k * 0.2)), body.position + o))
		if rng.randf() < 0.5:
			for k in rng.randi_range(1, 3):
				var hgt := rng.randf_range(1.0, 2.2) * s
				var o := Vector3(rng.randf_range(-0.4, 0.4), 0, rng.randf_range(-0.4, 0.4)) * s
				_batch(m_quill, mats.brood, Transform3D(Basis.from_euler(Vector3(rng.randf_range(-0.35, 0.35), 0, rng.randf_range(-0.35, 0.35))).scaled_local(Vector3(0.18, hgt, 0.18) * s), body.position + o + Vector3.UP * (s * 0.4 + hgt * 0.4)), false)
		_occupy(p, Vector2(s, s))


## Small batched detail: debris on the decks, vein blisters, and spores hanging
## round the set pieces.
func _zone_scatter() -> void:
	for i in 1100:
		var p := _spot(-0.8)
		if p == Vector2.INF or not _is_free(p, 0.5):
			continue
		var s := Vector3(rng.randf_range(0.2, 0.8), rng.randf_range(0.05, 0.25), rng.randf_range(0.2, 0.7)) * (1.0 if _roomy(p, 3.0) else 2.0)
		_sbatch(m_box, mats.hull if rng.randf() < 0.5 else mats.corrode, Transform3D(Basis.from_euler(Vector3(rng.randf_range(-0.3, 0.3), rng.randf() * TAU, rng.randf_range(-0.3, 0.3))).scaled_local(s), Vector3(p.x, height_at(p.x, p.y) + s.y * 0.3, p.y)))
	for i in 170:
		var cpos := _spot(1.0)
		if cpos == Vector2.INF or not _is_free(cpos, 1.0):
			continue
		for k in rng.randi_range(3, 7):
			var p := cpos + Vector2(rng.randf_range(-1.5, 1.5), rng.randf_range(-1.5, 1.5))
			var s := rng.randf_range(0.12, 0.3)
			_sbatch(m_blister, mats.brood, Transform3D(Basis().scaled(Vector3(s, s * 0.6, s)), Vector3(p.x, height_at(p.x, p.y) + s * 0.1, p.y)))
	var spore_mesh := SphereMesh.new()
	spore_mesh.radius = 1.0
	spore_mesh.height = 2.0
	spore_mesh.radial_segments = 6
	spore_mesh.rings = 3
	(mats.spore as ShaderMaterial).set_shader_parameter("color", Color(1.0, 0.42, 0.2))
	for centre in [HATCHERY, HEART, SPINE, BULKHEAD, Vector3(0, 0, -78), Vector3(36, 22, 140), Vector3(-60, 0, 158), Vector3(0, 0, -34)]:
		for k in 40:
			var p: Vector3 = centre + Vector3(rng.randf_range(-16, 16), 0, rng.randf_range(-16, 16))
			if float(_floor_at(Vector2(p.x, p.z))[1]) > -1.0:
				continue
			p.y = height_at(p.x, p.z) + rng.randf_range(0.5, 9.0)
			var s := rng.randf_range(0.02, 0.05)
			_sbatch(spore_mesh, mats.spore, Transform3D(Basis().scaled(Vector3.ONE * s), p))


# ---------------------------------------------------------------- points

func _flat(p: Vector3) -> Vector3:
	return Vector3(p.x, 0, p.z)


## Named places every enemy size must be able to walk between
## (tests/zonetest.gd), and where --at=<name> can start the player (so on the
## ground, at y 0). The throat past the Heart Gate and the chamber are sealed
## until the finale, so they aren't listed.
func pois() -> Dictionary:
	var d := {"landing": Vector3(LANDING.x + 12.0, 0, LANDING.z - 5.0), "wound": Vector3(-104, 0, 162), "wound hall": Vector3(-66, 0, 158),
		"hatchery ledge": Vector3(-59, 0, 126), "shaft top": Vector3(6, 0, 142), "shaft landing": Vector3(66, 0, 140), "shaft floor": Vector3(30, 0, 132),
		"gantry": NEST_G + Vector3(0, 0, 3), "gallery": Vector3(71, 0, 64), "hive approach": Vector3(-24, 0, 96),
		"hatchery": HATCHERY + Vector3(0, 0, -14), "hatchery heart": HATCH_HEART + Vector3(0, 0, 5),
		"base": FWD, "holdout": HOLD + Vector3(0, 0, 3), "fallen deck": Vector3(-26, 0, 19),
		"bulkhead": BULKHEAD + Vector3(0, 0, 20), "bulkhead heart": BULK_HEART + Vector3(0, 0, -4), "vent": POD_VENT + Vector3(0, 0, 4),
		"cleft": Vector3(0, 0, -34), "spine": SPINE + Vector3(0, 0, 10), "spine heart": SPINE_HEART + Vector3(0, 0, 4),
		"uplink west": UPLINK_W + Vector3(0, 0, 4), "uplink east": UPLINK_E + Vector3(0, 0, 4), "drift pod": POD_DRIFT + Vector3(0, 0, -4),
		"dropship cache": CACHE_DROP + Vector3(0, 0, -2), "west cache": CACHE_W + Vector3(0, 0, 2),
		"lz recorder": INTEL_LZ + Vector3(0, 0, 2), "base recorder": INTEL_BASE + Vector3(0, 0, 2),
		"hatchery recorder": INTEL_HATCH + Vector3(0, 0, 2), "dropship recorder": INTEL_DROP + Vector3(0, 0, 2),
		"bulkhead recorder": INTEL_BULK + Vector3(0, 0, 2), "gate recorder": INTEL_GATE + Vector3(0, 0, 2),
		"heart gate": Vector3(0, 0, -50), "hatchery pass north": Vector3(-60, 0, 22), "spine pass south": Vector3(62, 0, 12)}
	for i in HATCH_ALARMS.size():
		d["hatchery alarm %d" % i] = HATCH_ALARMS[i] + Vector3(0, 0, 1.5)
	for i in BULK_ALARMS.size():
		d["bulkhead alarm %d" % i] = BULK_ALARMS[i] + Vector3(0, 0, 1.5)
	for i in SPINE_ALARMS.size():
		d["spine alarm %d" % i] = SPINE_ALARMS[i] + Vector3(0, 0, 1.5)
	for k in d:
		d[k] = _flat(d[k])
	return d


## Places on the slabs over the floor, at their own height, that every enemy
## size must be able to walk to as well.
func upper_pois() -> Dictionary:
	return {"the fallen deck": Vector3(-38.5, 22, -4), "the bridge over the cleft": Vector3(0, 22, -34.4), "the spine perch": Vector3(46, 22, -44),
		"the broken span": Vector3(24, 38.4, 139.6)}


## Points beyond the sealed gates (tests walk them once the gates are open).
func sealed_pois() -> Dictionary:
	return {"corridor": Vector3(0, 0, -72), "inner corridor": Vector3(0, 0, -90), "chamber": HEART + Vector3(0, 0, 30),
		"heart": HEART + Vector3(0, 0, 20), "chamber north": HEART + Vector3(0, 0, -30)}


## Whether someone can stand at `p`: a save from before the ship was laid out
## like this can hold a position that is now inside its walls.
func standable(p: Vector3) -> bool:
	if height_at(p.x, p.z) >= SOLID - 1.0:
		return false
	if _outdoors(p.x, p.z):   # in the hollow, not out on the plain
		return p.x > -118.0 and absf(p.z - 164.0) < 12.0 or Vector2((p.x - OUTSIDE[0]) / OUTSIDE[2], (p.z - OUTSIDE[1]) / OUTSIDE[3]).length() < 0.97
	return float(_floor_at(Vector2(p.x, p.z))[1]) < -0.5


# ---------------------------------------------------------------- squads

## Squads for campaign/director.gd (see campaign/squad.gd). Tier 5: every
## type, bigger squads and forced elites. The throat and the chamber have
## none: what waits behind each heart gate pours out when it tears open
## (membrane_gates() "behind"). A post on
## a slab gives the slab's height (arena.floor_at()).
## Facing: yaw 0 looks along -z, PI along +z.
func squads() -> Array:
	var h := HATCHERY
	var b := BULKHEAD
	var s := SPINE
	return [
		# the Hatchery Hive: gate (with a howler for the alarm spores) on the
		# way in from the shaft, sentries, a patrol round the pools and the
		# heart's guard
		{"id": "hatch_gate", "home": h + Vector3(24, 0, 2), "leash": 45.0, "members": [
			_m("trooper", h + Vector3(27, 0, 6), -2.2), _m("trooper", h + Vector3(24, 0, -4), -1.7).merged({"elite": "reflective"}),
			_m("stalker", h + Vector3(22, 0, 10), -2.4),
			_m("howler", h + Vector3(20, 0, 2), -2.0), _m("lancer", h + Vector3(17, 0, -8), -1.9)]},
		{"id": "hatch_sentries", "home": h + Vector3(0, 0, -20), "leash": 45.0, "members": [
			_m("sentry", h + Vector3(-9, 0, -17), PI), _m("sentry", h + Vector3(10, 0, -19), PI)]},
		{"id": "hatch_patrol", "home": h, "leash": 45.0, "members": _patrol(["stalker", "trooper", "trooper", "stalker"], [
			h + Vector3(15, 0, 10), h + Vector3(0, 0, 18), h + Vector3(-17, 0, 6), h + Vector3(0, 0, -13)])},
		{"id": "hatch_core", "home": HATCH_HEART, "leash": 45.0, "members": [
			_m("bulwark", HATCH_HEART + Vector3(0, 0, 7), PI).merged({"elite": "warden"}),
			_m("trooper", HATCH_HEART + Vector3(6, 0, 3), PI * 0.8).merged({"elite": "regenerating"}),
			_m("trooper", HATCH_HEART + Vector3(-6, 0, 3), -PI * 0.8), _m("lancer", HATCH_HEART + Vector3(-7, 0, -3), -PI * 0.5),
			_m("stalker", HATCH_HEART + Vector3(6, 0, -3), PI * 0.5).merged({"elite": "splitter"})]},
		# the Bulkhead Hive: the gate faces the cleft, lancers by the raised
		# deck, the heart's guard behind the wall
		{"id": "bulk_gate", "home": b + Vector3(16, 0, 10), "leash": 45.0, "members": [
			_m("trooper", b + Vector3(18, 0, 6), -1.7), _m("trooper", b + Vector3(20, 0, 16), -2.0).merged({"elite": "cloaked"}),
			_m("stalker", b + Vector3(25, 0, 10), -1.7), _m("stalker", b + Vector3(12, 0, 20), PI * 0.9),
			_m("howler", b + Vector3(10, 0, 14), -2.0)]},
		{"id": "bulk_deck", "home": b + Vector3(8, 0, 4), "leash": 40.0, "members": [
			_m("lancer", b + Vector3(17, 0, -6), -1.6), _m("lancer", b + Vector3(-12, 0, 8), -PI * 0.8).merged({"elite": "reflective"}),
			_m("sentry", b + Vector3(17, 0, -13), -1.6)]},
		{"id": "bulk_core", "home": BULK_HEART, "leash": 45.0, "members": [
			_m("bulwark", BULK_HEART + Vector3(0, 0, 6), PI).merged({"elite": "volatile"}),
			_m("trooper", BULK_HEART + Vector3(7, 0, 2), PI * 0.8).merged({"elite": "warden"}),
			_m("trooper", BULK_HEART + Vector3(-7, 0, 2), -PI * 0.8), _m("stalker", BULK_HEART + Vector3(5, 0, -5), PI * 0.5),
			_m("stalker", BULK_HEART + Vector3(-5, 0, -5), -PI * 0.5)]},
		# the Spine Hive: a gate at the vertebrae, sentries, the heart's guard
		{"id": "spine_gate", "home": s + Vector3(-8, 0, 10), "leash": 45.0, "members": [
			_m("trooper", s + Vector3(-14, 0, 12), PI * 0.7), _m("trooper", s + Vector3(2, 0, 16), PI).merged({"elite": "regenerating"}),
			_m("stalker", s + Vector3(-10, 0, 18), PI), _m("stalker", s + Vector3(8, 0, 18), PI),
			_m("howler", s + Vector3(6, 0, 10), PI * 0.8), _m("bulwark", s + Vector3(-4, 0, 9), PI)]},
		{"id": "spine_sentries", "home": s + Vector3(0, 0, 6), "leash": 45.0, "members": [
			_m("sentry", s + Vector3(-18, 0, 5), PI * 0.65), _m("sentry", s + Vector3(18, 0, 8), PI * 1.15)]},
		# Flank the central gap on the approach side of the solid vertebrae.
		{"id": "spine_core", "home": SPINE_HEART, "leash": 45.0, "members": [
			_m("bulwark", SPINE_HEART + Vector3(0, 0, 7), PI).merged({"elite": "reflective"}),
			_m("lancer", SPINE_HEART + Vector3(8, 0, 9), PI * 0.8).merged({"elite": "warden"}),
			_m("trooper", SPINE_HEART + Vector3(-8, 0, 9), -PI * 0.8), _m("stalker", SPINE_HEART + Vector3(5, 0, -6), PI * 0.5).merged({"elite": "cloaked"})]},
		# uplink approaches
		{"id": "uplink_w_guard", "home": UPLINK_W + Vector3(4, 0, 8), "leash": 35.0, "members": [
			_m("sentry", UPLINK_W + Vector3(9, 0, 6), -2.6), _m("trooper", UPLINK_W + Vector3(3, 0, 11), -2.6),
			_m("trooper", UPLINK_W + Vector3(-6, 0, 9), PI)]},
		{"id": "uplink_e_guard", "home": UPLINK_E + Vector3(-8, 0, 0), "leash": 35.0, "members": [
			_m("sentry", UPLINK_E + Vector3(9, 0, 7), 1.6), _m("lancer", UPLINK_E + Vector3(-9, 0, -7), 1.6),
			_m("stalker", UPLINK_E + Vector3(-12, 0, 3), 1.6)]},
		# patrols
		{"id": "south_patrol", "home": Vector3(-56, 38, 160), "leash": 40.0, "members": _patrol(["stalker", "trooper", "trooper", "stalker"], [
			Vector3(-26, 38, 156), Vector3(-58, 38, 154), Vector3(-82, 38, 160)])},
		{"id": "middle_patrol", "home": Vector3(0, 10, -34), "leash": 40.0, "members": _patrol(["trooper", "lancer", "stalker", "stalker"], [
			Vector3(12, 10, -36), Vector3(0, 10, -32), Vector3(-26, 10, -25)])},
		{"id": "west_camp", "home": Vector3(4, 22, 38), "leash": 40.0, "members": [
			_m("trooper", Vector3(2, 22, 40), -PI * 0.5), _m("stalker", Vector3(-3, 22, 46), -PI * 0.6),
			_m("stalker", Vector3(-2, 22, 33), -PI * 0.4), _m("bulwark", Vector3(-6, 22, 38), -PI * 0.5)]},
		# minor sites
		{"id": "drift_guard", "home": POD_DRIFT, "leash": 35.0, "members": [
			_m("stalker", POD_DRIFT + Vector3(5, 0, -4), 0.0), _m("stalker", POD_DRIFT + Vector3(-5, 0, -4), 0.0),
			_m("trooper", POD_DRIFT + Vector3(-6, 0, 2), PI * 0.5).merged({"elite": "volatile"})]},
		{"id": "vent_guard", "home": POD_VENT, "leash": 35.0, "members": [
			_m("trooper", POD_VENT + Vector3(5, 0, 4), PI), _m("trooper", POD_VENT + Vector3(-5, 0, 4), PI),
			_m("lancer", POD_VENT + Vector3(8, 0, 0), -PI * 0.5)]},
		{"id": "nest_gantry", "home": NEST_G, "leash": 35.0, "members": [
			_m("lancer", NEST_G + Vector3(3, 0, 1), PI), _m("lancer", NEST_G + Vector3(-3, 0, 2), PI * 0.8),
			_m("lancer", NEST_G + Vector3(0, 0, -4), PI).merged({"elite": "cloaked"}), _m("trooper", NEST_G + Vector3(0, 0, 6), PI)]},
		# on the bridge, over the road to the Heart Gate
		{"id": "bridge_watch", "home": Vector3(0, 22, -34.5), "leash": 30.0, "members": [
			_m("lancer", Vector3(6, 22, -35.8), PI), _m("trooper", Vector3(-8, 22, -32.6), PI)]},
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
# campaign.gd prefixes ids with "hulk.<kind>." ("ruins" -> hulk.hive.ruins),
# and `reveals` / `requires` entries with "hulk.". `leg` numbers the stretches of
# the way down: the tracker takes them in order, so it never sends you through
# a hive to something behind it.

func hives() -> Array:
	return [
		# "ruins": the id the generic bot-hive job tracks
		{"id": "ruins", "leg": 3, "title": "Hatchery Hive", "center": HATCHERY + Vector3(0, 0, -6), "radius": 34.0, "guard_watch": 22.0, "heart": HATCH_HEART,
			"pods": HATCH_PODS, "alarms": HATCH_ALARMS, "squads": ["hatch_gate", "hatch_sentries", "hatch_patrol", "hatch_core"],
			"outpost": {"name": "Hatchery Outpost", "at": HATCHERY + Vector3(26, 0, -6)}},
		{"id": "bulkhead", "title": "Bulkhead Hive", "leg": 6, "center": BULKHEAD + Vector3(0, 0, -6), "radius": 34.0, "guard_watch": 22.0, "heart": BULK_HEART,
			"pods": BULK_PODS, "alarms": BULK_ALARMS, "squads": ["bulk_gate", "bulk_deck", "bulk_core"],
			"outpost": {"name": "Bulkhead Outpost", "at": BULKHEAD + Vector3(24, 0, 14)}},
		{"id": "spine", "title": "Spine Hive", "leg": 7, "center": SPINE + Vector3(0, 0, -6), "radius": 34.0, "guard_watch": 22.0, "heart": SPINE_HEART,
			"pods": SPINE_PODS, "alarms": SPINE_ALARMS, "squads": ["spine_gate", "spine_sentries", "spine_core"],
			"outpost": {"name": "Spine Outpost", "at": SPINE + Vector3(-22, 0, 8)}},
	]


## The forward base: the wave map's base, overrun. Holding it takes it back.
func holdouts() -> Array:
	return [{"id": "base", "leg": 4, "title": "Forward Base", "center": HOLD, "radius": HOLD_R, "breaches": 4,
		"groups": [[5, ""], [7, "bulwark"], [8, "lancer"]],
		"outpost": {"name": "Forward Base", "at": FWD}}]


func uplinks() -> Array:
	return [
		{"id": "west", "title": "West Uplink", "leg": 5, "center": UPLINK_W, "revealed": true,
			"reveals": ["hive.ruins", "hive.bulkhead", "cache.west", "intel.hatchery", "intel.bulkhead", "pod.vent"],
			"approaches": [Vector3(-80, 22, 66), Vector3(-92, 10, -8), Vector3(-86, 22, 80)]},
		{"id": "east", "title": "East Uplink", "leg": 2, "center": UPLINK_E, "revealed": true,
			"reveals": ["hive.ruins", "intel.hatchery", "hive.spine", "nest.gantry", "cache.dropship", "intel.dropship", "pod.drift"],
			"approaches": [Vector3(66, 30, 140), Vector3(97, 30, 100), Vector3(60, 32, 158)]},
	]


func sites() -> Array:
	return [
		{"id": "landing", "kind": "intel", "leg": 1, "title": "Landing Zone Recorder", "center": INTEL_LZ, "revealed": true,
			"reveals": ["holdout.base", "intel.base"], "text": [
				"COMMAND: That's the Hulk. Every hive you've burned grew from something that came out of this ship.",
				"COMMAND: The heart of it is still beating. Its reactor feeds every Thorn on the planet.",
				"COMMAND: Captain Hale's forward base is in the middle of the deck. We lost contact two days ago.",
				"COMMAND: Get the uplinks back up, take the base back, and find us a way to that reactor."]},
		{"id": "base", "kind": "intel", "leg": 4, "title": "Forward Base Log", "center": INTEL_BASE, "reveals": ["intel.gate"], "text": [
				"CPT. HALE: Forward base, day thirty. The ribs groan at night like the whole ship is breathing.",
				"CPT. HALE: There's a corridor north to the reactor. A membrane closed it the day we got here.",
				"CPT. HALE: The three hives feed that membrane. Burn them, and Osei thinks it starves open.",
				"CPT. HALE: If you're hearing this, we didn't hold. Don't make the same mistake. Hold it."]},
		{"id": "hatchery", "kind": "intel", "leg": 3, "title": "Dr. Osei's Notes", "center": INTEL_HATCH, "text": [
				"DR. OSEI: The hatchery pools are warm. The eggs aren't laid here, they're grown, straight out of the deck.",
				"DR. OSEI: Everything here is one organism. The ship, the hives, the soldiers. The reactor is its heart.",
				"DR. OSEI: The pylons by the gates are glands. Kill one and the membrane it feeds goes slack.",
				"DR. OSEI: Mind the green pools. That isn't water. It took the skin off Private Danjuma's hands."]},
		{"id": "dropship", "kind": "intel", "leg": 1, "title": "Magpie Flight Recorder", "center": INTEL_DROP, "text": [
				"PILOT: Magpie, inbound with the last load. Something's moving under the ribs. Something big.",
				"PILOT: It's standing up. It's walking round the reactor like it's guarding it.",
				"PILOT: Pulling up, I can't, it's... Magpie going down short of the pad. Tell Hale. Tell Hale it's a Colossus."]},
		{"id": "bulkhead", "kind": "intel", "leg": 6, "title": "Engineer's Recorder", "center": INTEL_BULK, "text": [
				"ENG. VARGA: The Colossus never leaves the chamber. It walks the same circle, round and round.",
				"ENG. VARGA: Its knees glow when it steps. Joints like that are weak points, on anything that walks.",
				"ENG. VARGA: Put it on the deck and the shield pylons in the chamber light up to cover it while it heals.",
				"ENG. VARGA: The reactor can be overloaded from the beacon at its foot. It'd take a while. You'd have to hold."]},
		{"id": "gate", "kind": "intel", "leg": 7, "title": "Hale's Last Recorder", "center": INTEL_GATE, "text": [
				"CPT. HALE: This is the Heart Gate. It only opens when the hives are dead and the uplinks can see the chamber.",
				"CPT. HALE: Past it, three gates, a corridor, and the Colossus. Then the heart.",
				"CPT. HALE: Okafor, Reyes, Vance, everyone who held a jungle or a desert or a city so we could get here.",
				"CPT. HALE: Finish it. Overload the heart, and every Thorn on this world goes dark with it."]},
		{"id": "drift", "kind": "pod", "leg": 2, "title": "Drift Seed Pod", "center": POD_DRIFT, "squads": ["drift_guard"]},
		{"id": "vent", "kind": "pod", "leg": 6, "title": "Vent Seed Pod", "center": POD_VENT, "squads": ["vent_guard"]},
		{"id": "gantry", "kind": "nest", "leg": 2, "title": "Gantry Lancer Nest", "center": NEST_G, "squads": ["nest_gantry"]},
		{"id": "dropship", "kind": "cache", "leg": 1, "title": "Magpie's Cargo", "center": CACHE_DROP},
		{"id": "west", "kind": "cache", "leg": 5, "title": "West Supply Cache", "center": CACHE_W},
	]


## The finale (campaign/finale.gd): the assault up the corridor to the
## reactor heart and the Thorn Colossus (campaign/bosses/colossus.gd). Opens
## when the hives, the uplinks and the forward base are done.
func apex() -> Dictionary:
	return {"id": "colossus", "leg": 8, "title": "The Reactor Heart", "center": HEART, "radius": 46.0, "boss": "colossus",
		"script": "res://scripts/campaign/finale.gd", "revealed": true,
		"requires": ["hive.ruins", "hive.bulkhead", "hive.spine", "uplink.west", "uplink.east", "holdout.base"],
		"gates": ["heart_1", "heart_2", "heart_3"], "entry": Vector3(0, 0, -50),
		"path_r": COLOSSUS_R, "hold_r": HEART_HOLD_R, "breaches": 4,
		"groups": [[5, ""], [6, ""], [6, "bulwark"], [7, ""], [7, "lancer"], [8, ""], [9, "bulwark"]],
		"pylons": [HEART + Vector3(sin(1.0) * 36.0, 0, cos(1.0) * 36.0), HEART + Vector3(sin(3.1) * 36.0, 0, cos(3.1) * 36.0),
			HEART + Vector3(sin(5.2) * 36.0, 0, cos(5.2) * 36.0)]}


## Spots where the coarse zone navmesh floats over a dip, each with a post
## to walk to (tests/zonetest.gd).
func hollows() -> Array:
	return []


## Held from the start: the landing pad.
func outposts() -> Array:
	return [{"id": "landing", "name": "Landing Zone", "at": LANDING + Vector3(0, 0, -4), "pad": true}]


# ---------------------------------------------------------------- world events

## An octagon just inside a chamber's walls.
func _pocket(i: int) -> Array:
	var c: Array = CHAMBERS[i]
	var out: Array = []
	for k in 8:
		var a := (k + 0.5) * TAU / 8.0
		out.append(Vector2(c[0] + cos(a) * c[2] * 0.92, c[1] + sin(a) * c[3] * 0.92))
	return out


## Blight pockets (campaign/blight.gd), each cleared by an objective.
func blight_pockets() -> Array:
	return [
		{"id": "hatchery", "name": "Hatchery", "hive": "hive.ruins", "poly": _pocket(4)},
		{"id": "wreck", "name": "Shaft", "hive": "pod.drift", "poly": _pocket(SHAFT)},
		{"id": "deck", "name": "Hold", "hive": "holdout.base", "poly": _pocket(5)},
		{"id": "bulkhead", "name": "Bulkhead", "hive": "hive.bulkhead", "poly": _pocket(7)},
		{"id": "spine", "name": "Spine", "hive": "hive.spine", "poly": _pocket(8)},
		{"id": "chamber", "name": "Reactor chamber", "hive": "apex.colossus", "poly": _pocket(11)},
	]


## Acid pools (campaign/membranes.gd): [centre, radius].
func acid_pools() -> Array:
	return acid
