extends "res://scripts/levels/arctic.gd"
## Campaign zone: Frost, one narrow valley climbing sixty metres from the foot
## of a glacier to the Frost Array (tier 3). It folds back on itself twice, so
## each stretch looks down on the last:
##
##   1  the glacier's foot (on foot, in a whiteout), the convoy's road west
##      under the icefall, the trapped icebreaker's bow overhead
##   2  the fuel depot in the first bend, then up and east over the gorge
##      bridge; the gorge itself climbs from stretch 1 and passes underneath
##   3  the frozen lake, the icebreaker, Rime
##   4  the mast field in the second bend
##   5  the last climb west, past the station to the seed's basin
##   6  the station (scripts/environment/ice_station.gd): three storeys and a
##      broken roof round an open shaft, the capstone holdout
##
## Side ways: the gorge, the west gully (an ice tunnel from the seed's basin
## down to the depot) and an ice cave above the start.
##
## The ground is a heightfield, carved: _survey() rasterises the valley's line,
## its level places (LEVELS) and the narrow cuts (CUTS) into coarse fields of
## floor height and distance to the walls, and _raw_height() stands the walls
## and the mountain on them. Bridge, tunnels, ship and storeys are geometry on
## top; the floors the campaign puts things on are arena.gd decks.
##
## Objectives (campaign/campaign.gd builds them) follow the climb: each has the
## `leg` of the stretch it lies on. Hazard (campaign/cold.gd): at night shields
## recharge slower away from heat, and blizzards blow through.

const IceStation = preload("res://scripts/environment/ice_station.gd")
const Icebreaker = preload("res://scripts/environment/icebreaker.gd")
const IceVault = preload("res://scripts/environment/ice_vault.gd")
const IceHill = preload("res://scripts/campaign/bosses/ice_hill.gd")

const ZONE_HALF := 200.0
const ZONE_GRID_HALF := 240

# ---- named places (cutscenes stage here: keep the names)
## Where the player wakes, on foot, looking down the valley (west).
const START := Vector3(106, 0.4, 170)
## The ledge by the west uplink: the whole lower valley, the icefall and the
## depot's lights lie under it.
const VALLEY_OVERLOOK := Vector3(-63, 39, 52)
## The station: its centre is the middle of the shaft, at the ground.
const STATION := Vector3(-36, 60, -122)
## Floor heights of its three storeys, and the roof's.
const FLOORS := [60.15, 65.35, 70.55]
const ROOF_Y := 75.75
## The hole broken in the roof over the shaft, and its size: from the bottom of
## the shaft you look up through the shattered radome at the sky.
const ROOF_HOLE := Vector3(-36, 75.75, -122)
const ROOF_HOLE_SIZE := Vector2(10, 8)
## The command deck's broken front window (top storey), facing down the valley.
const STATION_WINDOW := Vector3(-26, 70.55, -108.5)
## The frozen lake and the icebreaker held in its lip over the icefall.
const LAKE_C := Vector2(56, 6)
const LAKE_RAD := Vector2(38, 38)
const LAKE_Y := 38.0
const SHIP_AT := Vector3(68, 38, 58)
const SHIP_ROT := 0.12
## The gorge bridge's deck (the gorge's floor is 14 m under it).
const BRIDGE := Vector3(-20, 36.1, 3.5)

## The Frost Array's holdout ring round the station.
const ARRAY := STATION
const HOLDOUT_R := 31.0
const LANDING := START
## The dropship's pad beside the station: usable once the station is taken.
const PAD := Vector3(-36, 60, -98)
## The fuel depot hive, in the first bend.
const DEPOT_AT := Vector3(-118, 20, 84)
const DEPOT_HEART := Vector3(-133, 20, 80)
const DEPOT_PODS := [Vector3(-105, 20, 68), Vector3(-128, 20, 103), Vector3(-103, 20, 99)]
const DEPOT_ALARMS := [Vector3(-127, 20, 67), Vector3(-104, 20, 82)]
## The mast field hive, in the second bend.
const MASTS_AT := Vector3(132, 48, -56)
const MASTS_HEART := Vector3(148, 48, -62)
const MASTS_PODS := [Vector3(116, 48, -48), Vector3(142, 48, -38), Vector3(126, 48, -76)]
const MASTS_ALARMS := [Vector3(146, 48, -46), Vector3(118, 48, -66)]
## The seed hive: the Thorn seed frozen into the valley's head.
const SEED_AT := Vector3(-136, 53, -108)
const SEED_HEART := Vector3(-148, 53, -100)
const SEED_PODS := [Vector3(-120, 53, -96), Vector3(-146, 53, -88), Vector3(-132, 53, -128)]
const SEED_ALARMS := [Vector3(-146, 53, -120), Vector3(-124, 53, -112)]
## Raised snow banks behind each hive, where its lancers stand: [centre, radius, height].
const KNOLLS := [[Vector2(-140, 92), 11.0, 3.5], [Vector2(145, -80), 11.0, 3.5], [Vector2(-156, -110), 10.0, 3.5]]
## Uplink masts, each on a ledge over the stretch below.
const UPLINK_W := Vector3(-66, 39, 42)
const UPLINK_E := Vector3(94, 50, -50)
## Minor sites.
const POD_FIELD := Vector3(4, 8, 142)
const NEST_PASS := Vector3(140, 61, -104)
const NEST_E := Vector3(40, 66, -103)
const NEST_W := Vector3(-97, 35, 42)
const CACHE_SE := Vector3(-3, 11, 179)
const CACHE_NW := Vector3(-160, 48, -62)
const INTEL_LZ := Vector3(97, 0, 171)
const INTEL_ARRAY := STATION + Vector3(9, FLOORS[2] - 60.0, 6)
const INTEL_DEPOT := Vector3(-96, 18, 104)
const INTEL_MASTS := Vector3(112, 45, -36)
const INTEL_SEED := Vector3(14, 34.9, -30)
## On her deck: the log on the forecastle, over the icefall; the stores amidships.
const INTEL_SHIP := Vector3(70.5, 46, 73.5)
const CACHE_SHIP := Vector3(71.5, 45, 55)
## The apex arena: the open ice, the icebreaker's stern to its south.
const APEX := Vector3(52, 38, -2)
const APEX_R := 26.0
## What Rime sleeps in.
var rime_hill: Node3D
## Escort roads (campaign/escort.gd): the snowcats drive these. The convoy
## climbs the whole first stretch; the ridge run goes over the gorge bridge.
const CONVOY_ROAD := [Vector3(86, 0, 158), Vector3(60, 0, 147), Vector3(34, 0, 139), Vector3(8, 0, 134), Vector3(-20, 0, 134),
	Vector3(-46, 0, 133), Vector3(-70, 0, 126), Vector3(-90, 0, 114)]
const RIDGE_ROAD := [Vector3(-122, 0, 54), Vector3(-119, 0, 38), Vector3(-108, 0, 23), Vector3(-90, 0, 12), Vector3(-66, 0, 7),
	Vector3(-46, 0, 4.5), Vector3(-34, 36, 3.5), Vector3(-6, 36, 3.5), Vector3(4, 0, -4), Vector3(14, 0, -22)]

## The valley's line: [x, z, floor height, half width].
const VALLEY := [[104, 168, 0.0, 22], [58, 147, 4, 21], [8, 135, 8, 24], [-46, 133, 12, 21], [-92, 115, 16, 24],
	[-118, 84, 20, 29], [-121, 42, 26, 20], [-92, 13, 31, 20], [-46, 5, 36, 22], [-4, 2, 36, 23], [56, 4, 38.4, 50],
	[106, -14, 42, 25], [130, -54, 48, 28], [114, -98, 54, 23.6], [66, -121, 57.5, 22], [12, -126, 60, 26], [-36, -122, 60, 36],
	[-84, -118, 57, 22], [-134, -106, 53, 28]]
## Level places: [centre, floor height, radius, metres it blends into the ground round it].
const LEVELS_AT := [
	[Vector2(104, 168), 0.4, 12.0, 14.0],
	[Vector2(-118, 84), 20.0, 21.0, 9.0], [Vector2(132, -56), 48.0, 21.0, 9.0], [Vector2(-136, -108), 53.0, 19.0, 9.0],
	[Vector2(-36, -122), 60.0, 36.0, 9.0], [Vector2(-36, -98), 60.0, 14.0, 7.0],
	[Vector2(56, 6), 38.4, 39.0, 8.0], [Vector2(68, 58), 38.4, 20.0, 6.0],
	[Vector2(-66, 44), 39.0, 11.0, 5.0], [Vector2(94, -50), 50.0, 11.0, 5.0],
	[Vector2(-41, 4), 36.0, 7.0, 6.0], [Vector2(1, 3), 36.0, 7.0, 6.0],
	[Vector2(4, 142), 8.0, 7.0, 8.0], [Vector2(-97, 42), 35.0, 7.5, 4.0], [Vector2(140, -104), 61.0, 8.0, 4.0],
	[Vector2(40, -103), 66.0, 8.0, 4.0], [Vector2(68, 116), 4.6, 13.0, 8.0],
]
## Narrow ways cut through the rock: [half width, wall steepness, [x, z, floor height] ...].
const CUTS := [
	# the gorge, from the first stretch up under the bridge, and its two ways out
	[5.5, 3.2, [-20, 122, 10], [-26, 100, 12.5], [-18, 68, 16], [-23, 38, 19], [-20, 4, 22], [-25, -20, 26], [-46, -33, 30], [-66, -20, 32.7], [-74, -2, 33]],
	[4.5, 3.2, [-20, 2, 22.3], [-13, -18, 26], [2, -29, 31], [16, -28, 36], [24, -20, 38]],
	# the west gully: the seed's basin down to the depot's far side
	[5.5, 2.8, [-134, -88, 52.8], [-148, -52, 45], [-142, -8, 35.5], [-124, 22, 28.8]],
	# the ice cave over the first stretch
	[5.0, 3.0, [-38, 140, 11.6], [-35, 160, 11.6], [-26, 173, 11], [-6, 178, 11]],
	# ways up onto the ledges
	[4.5, 2.2, [-48, 14, 36], [-52, 28, 37.4], [-62, 40, 39]],
	[4.5, 2.2, [118, -50, 47.6], [106, -56, 49.2], [98, -52, 50]],
	[4.0, 2.2, [-103, 28, 29.8], [-101, 34, 32], [-98, 40, 35]],
	[4.0, 2.2, [116, -90, 53], [126, -96, 57.2], [138, -103, 61]],
	[4.0, 2.2, [66, -114, 57.6], [54, -108, 61.8], [42, -103, 66]],
	# out of the hollow beside the ship, back up to the lake
	[4.0, 2.2, [31, 64, 36.7], [33, 54, 37.1], [38, 42, 38.3]],
	# out of the one under the east uplink's pad, back up to its ring
	[3.0, 2.2, [78, -56, 47.4], [84, -56, 48.2], [92, -55, 50]],
	[3.0, 2.2, [89, -62, 47.6], [84, -56, 48.2]],
]
## Chambers at the cuts' ends and bends: [centre, floor height, radius].
const CHAMBERS := [[Vector2(-3, 178), 11.0, 9.0], [Vector2(-156, -60), 47.0, 8.5], [Vector2(-22, 52), 17.5, 8.5]]
## The mountain where nothing is carved: heights by z, and places pulled down
## to open a view: [centre, radii, height].
const SHOULDER := [[-240, 122], [-150, 96], [-122, 88], [-60, 68], [-20, 60], [30, 50], [75, 42], [130, 36], [200, 46], [240, 60]]
const OPENINGS := [
	[Vector2(-30, 78), Vector2(62, 42), 21.0],     # the second stretch looks down on the first
	[Vector2(-36, -58), Vector2(44, 36), 38.0],    # the station's front looks down on the second
	[Vector2(80, -34), Vector2(26, 18), 42.0],     # the east uplink over the lake
	[Vector2(64, 104), Vector2(34, 24), 14.0],     # the icefall's foot
]
## The icefall: the lake's lip down to the first stretch.
const FALL_X := 67.0
const FALL_Z := Vector2(77, 104)

## Footpaths (the trodden mask) beyond the escort roads.
const TRAILS := [
	[Vector2(14, -22), Vector2(30, -37), Vector2(56, -43), Vector2(82, -34), Vector2(104, -18), Vector2(118, -34), Vector2(124, -62),
		Vector2(120, -86), Vector2(108, -102), Vector2(66, -120), Vector2(14, -122)],
	[Vector2(-76, -114), Vector2(-104, -112), Vector2(-122, -104)],
	[Vector2(104, 168), Vector2(86, 158)],
	[Vector2(-90, 114), Vector2(-108, 96), Vector2(-108, 72), Vector2(-122, 54)],
	[Vector2(-20, 134), Vector2(-26, 100), Vector2(-18, 68), Vector2(-23, 38), Vector2(-20, 4), Vector2(-25, -20), Vector2(-46, -33), Vector2(-66, -20), Vector2(-74, 6)],
	[Vector2(-134, -88), Vector2(-148, -52), Vector2(-142, -8), Vector2(-122, 24)],
	[Vector2(-46, 5), Vector2(-52, 28), Vector2(-66, 40)],
	[Vector2(118, -50), Vector2(106, -56), Vector2(94, -50)],
]

const CELL := 4        # metres per cell of the valley's fields
const CUT_CELL := 2    # and of the cuts'

## What campaign_map.gd shades over, and its outline: metres past the foot of
## the walls, on the CELL grid.
var relief_range := Vector2(-6, 92)
var beyond := PackedFloat32Array()
var _walls := PackedFloat32Array()      # metres past the foot of the valley's own walls
var _floor := PackedFloat32Array()      # floor height on the CELL grid
var _calm := PackedFloat32Array()       # 1 where the ground is levelled
var _cut_d := PackedFloat32Array()
var _cut_y := PackedFloat32Array()
var _cut_k := PackedFloat32Array()
var _road_d := PackedFloat32Array()     # per metre: to the escort roads' centre line
var _trail_d := PackedFloat32Array()    # and to the footpaths'
var _n := 0
var _cn := 0
## Escort roads as 2D segments (the snowcat treads in the snow).
var roads: Array = []
## Fires, heaters and burning wrecks: [position, radius] (heat_sources()).
var heat: Array = []


func _init() -> void:
	level_seed = 6151
	cover_color = Color(0.8, 0.84, 0.9)
	half = ZONE_HALF
	grid_half = ZONE_GRID_HALF
	chunk_size = 64.0
	nav_y = Vector2(-4.0, 84.0)
	grass_scale = 0.5
	ice_y = LAKE_Y
	player_spawn = Vector3(START.x, 0.5, START.z)


func _layout() -> void:
	_define_zones()
	_terrain()
	_bounds()
	_station()
	_station_yard()
	_depot(DEPOT_AT)
	_mast_field(MASTS_AT)
	# the level's mast field (arctic.gd _mast_field() spots)
	for o in [Vector3(-6, 0, -5), Vector3(5, 0, -7), Vector3(-7, 0, 6), Vector3(7, 0, 4), Vector3(0, 0, -1)]:
		_mast_guard(MASTS_AT + o)
	_seed(SEED_AT)
	_lake(LAKE_C, LAKE_RAD, SHIP_AT, SHIP_ROT)
	Icebreaker.new().build(self, SHIP_AT, SHIP_ROT)
	_bridge()
	_vaults()
	_start_camp()
	_uplink_masts()
	_heaters()
	_objective_sites()
	_apex_arena()
	_wall_seracs()
	_icefall()
	_zone_rocks()
	_zone_pines()
	_zone_flags()
	_tussocks()
	_snowfall()


# ---------------------------------------------------------------- the ground

func _define_zones() -> void:
	roads.clear()
	for road in [CONVOY_ROAD, RIDGE_ROAD]:
		for i in road.size() - 1:
			roads.append([Vector2(road[i].x, road[i].z), Vector2(road[i + 1].x, road[i + 1].z)])
	drift_noise.seed = 23
	drift_noise.frequency = 0.03
	drift_noise.fractal_octaves = 3
	hnoise.seed = 61
	hnoise.frequency = 0.011
	hnoise.fractal_octaves = 3
	hnoise2.seed = 11
	hnoise2.frequency = 0.2
	cliff_noise.seed = 91
	cliff_noise.frequency = 0.04
	cliff_noise.fractal_octaves = 4
	_survey()


## A smooth curve through `pts` (arrays of numbers), a sample every ~3 m.
static func _curve(pts: Array) -> Array:
	var out: Array = []
	for i in pts.size() - 1:
		var p0: Array = pts[maxi(i - 1, 0)]
		var p1: Array = pts[i]
		var p2: Array = pts[i + 1]
		var p3: Array = pts[mini(i + 2, pts.size() - 1)]
		var n := maxi(int(Vector2(p2[0] - p1[0], p2[1] - p1[1]).length() / 3.0), 1)
		for k in n:
			var t := float(k) / n
			var s: Array = []
			for c in p1.size():
				# heights and widths run straight; only the line bends
				s.append(cubic_interpolate(p1[c], p2[c], p0[c], p3[c], t) if c < 2 else lerpf(p1[c], p2[c], t))
			out.append(s)
	out.append(pts[-1])
	return out


func _survey() -> void:
	# the valley: every cell keeps its distance past the nearest wall foot and
	# the floor height, weighted between the samples it is near to
	_n = grid_half * 2 / CELL + 1
	_walls.resize(_n * _n)
	_walls.fill(60.0)
	_floor.resize(_n * _n)
	_floor.fill(0.0)
	_calm.resize(_n * _n)
	_calm.fill(0.0)
	var weight := PackedFloat32Array()
	weight.resize(_n * _n)
	weight.fill(0.0)
	for s: Array in _curve(VALLEY):
		var r: float = s[3] + 36.0
		for iz in range(maxi(ceili((s[1] - r + grid_half) / CELL), 0), mini(floori((s[1] + r + grid_half) / CELL), _n - 1) + 1):
			for ix in range(maxi(ceili((s[0] - r + grid_half) / CELL), 0), mini(floori((s[0] + r + grid_half) / CELL), _n - 1) + 1):
				var dx: float = ix * CELL - grid_half - s[0]
				var dz: float = iz * CELL - grid_half - s[1]
				var d: float = sqrt(dx * dx + dz * dz) - s[3]
				if d > 36.0:
					continue
				var i := iz * _n + ix
				var w := exp(-0.3 * (d + 40.0))
				_floor[i] += w * s[2]
				weight[i] += w
				if d < _walls[i]:
					_walls[i] = d
	for i in _n * _n:
		if weight[i] > 0.0:
			_floor[i] /= weight[i]
	for l: Array in LEVELS_AT:
		var c: Vector2 = l[0]
		for iz in _n:
			var dz := iz * CELL - grid_half - c.y
			if absf(dz) > l[2] + l[3] + 24.0:
				continue
			for ix in _n:
				var dx := ix * CELL - grid_half - c.x
				var d: float = sqrt(dx * dx + dz * dz) - l[2]
				if d > l[3] + 24.0:
					continue
				var i := iz * _n + ix
				# outside the valley it stands alone: its own height right to the wall
				var t: float = 1.0 - smoothstep(0.0, l[3], d)
				if _walls[i] > d and d > 0.0:
					t = maxf(t, smoothstep(0.0, 6.0, _walls[i] - d))
				_floor[i] = lerpf(_floor[i], l[1], t)
				_calm[i] = maxf(_calm[i], 1.0 - smoothstep(0.0, 8.0, d))
				_walls[i] = minf(_walls[i], d)
	# the cuts
	_cn = grid_half * 2 / CUT_CELL + 1
	_cut_d.resize(_cn * _cn)
	_cut_d.fill(60.0)
	_cut_y.resize(_cn * _cn)
	_cut_y.fill(0.0)
	_cut_k.resize(_cn * _cn)
	_cut_k.fill(2.5)
	weight.resize(_cn * _cn)
	weight.fill(0.0)
	for cut: Array in CUTS:
		for s: Array in _curve(cut.slice(2)):
			_cut_stamp(Vector2(s[0], s[1]), s[2], cut[0], cut[1], weight)
	for ch: Array in CHAMBERS:
		_cut_stamp(ch[0], ch[1], ch[2], 3.0, weight)
	for i in _cn * _cn:
		if weight[i] > 0.0:
			_cut_y[i] /= weight[i]
	# on the map they are part of the way through
	beyond = _walls.duplicate()
	for iz in _n:
		for ix in _n:
			var c := mini(iz * CELL / CUT_CELL, _cn - 1) * _cn + mini(ix * CELL / CUT_CELL, _cn - 1)
			beyond[iz * _n + ix] = minf(beyond[iz * _n + ix], _cut_d[c])
	var n := grid_half * 2 + 1
	_road_d.resize(n * n)
	_road_d.fill(99.0)
	_trail_d.resize(n * n)
	_trail_d.fill(99.0)
	for s: Array in roads:
		_line_stamp(_road_d, s[0], s[1], 12.0)
	for t: Array in TRAILS:
		for i in t.size() - 1:
			_line_stamp(_trail_d, t[i], t[i + 1], 4.0)


func _cut_stamp(c: Vector2, y: float, w: float, k: float, weight: PackedFloat32Array) -> void:
	var r := w + 16.0
	for iz in range(maxi(ceili((c.y - r + grid_half) / CUT_CELL), 0), mini(floori((c.y + r + grid_half) / CUT_CELL), _cn - 1) + 1):
		for ix in range(maxi(ceili((c.x - r + grid_half) / CUT_CELL), 0), mini(floori((c.x + r + grid_half) / CUT_CELL), _cn - 1) + 1):
			var d := Vector2(ix * CUT_CELL - grid_half, iz * CUT_CELL - grid_half).distance_to(c) - w
			if d > 16.0:
				continue
			var i := iz * _cn + ix
			var wt := exp(-0.6 * (d + 10.0))
			_cut_y[i] += wt * y
			weight[i] += wt
			if d < _cut_d[i]:
				_cut_d[i] = d
				_cut_k[i] = k


func _line_stamp(to: PackedFloat32Array, a: Vector2, b: Vector2, r: float) -> void:
	var n := grid_half * 2 + 1
	for iz in range(maxi(int(minf(a.y, b.y) - r) + grid_half, 0), mini(int(maxf(a.y, b.y) + r) + grid_half, n - 1) + 1):
		for ix in range(maxi(int(minf(a.x, b.x) - r) + grid_half, 0), mini(int(maxf(a.x, b.x) + r) + grid_half, n - 1) + 1):
			var i := iz * n + ix
			to[i] = minf(to[i], _seg_dist(Vector2(ix - grid_half, iz - grid_half), a, b))


## Bilinear sample of a field with `cell` metres per cell.
func _field_at(f: PackedFloat32Array, n: int, cell: int, x: float, z: float) -> float:
	var fx := clampf((x + grid_half) / cell, 0.0, n - 1.001)
	var fz := clampf((z + grid_half) / cell, 0.0, n - 1.001)
	var ix := int(fx)
	var iz := int(fz)
	var i := iz * n + ix
	return lerpf(lerpf(f[i], f[i + 1], fx - ix), lerpf(f[i + n], f[i + n + 1], fx - ix), fz - iz)


## Metres past the foot of the nearest wall (negative on the valley's floor).
func wall_dist(x: float, z: float) -> float:
	return minf(_field_at(_walls, _n, CELL, x, z), _field_at(_cut_d, _cn, CUT_CELL, x, z))


func _mountain(x: float, z: float) -> float:
	var m := 0.0
	for i in SHOULDER.size() - 1:
		if z <= SHOULDER[i + 1][0]:
			m = lerpf(SHOULDER[i][1], SHOULDER[i + 1][1], clampf((z - SHOULDER[i][0]) / (SHOULDER[i + 1][0] - SHOULDER[i][0]), 0.0, 1.0))
			break
	m += 30.0 * smoothstep(150.0, 235.0, absf(x))
	var open := 0.0
	for o: Array in OPENINGS:
		var e: float = ((Vector2(x, z) - o[0]) / o[1]).length()
		var w := 1.0 - smoothstep(0.5, 1.05, e)
		m = lerpf(m, o[2], w)
		open = maxf(open, w)
	# ribs and teeth, quieter where the view opens
	var ridge := 1.0 - absf(hnoise.get_noise_2d(x * 1.5 + 90.0, z * 1.5)) * 3.0
	var crag := absf(cliff_noise.get_noise_2d(x * 0.8, z * 0.8))
	return m + (ridge - 0.4) * lerpf(24.0, 5.0, open) - crag * lerpf(9.0, 5.0, open)


func _lake_zone_e(p: Vector2) -> float:
	return ((p - LAKE_C) / LAKE_RAD).length()


func _track_segments() -> Array:
	return roads


func _terrain_material() -> Material:
	var mat: ShaderMaterial = super()
	mat.set_shader_parameter("rock_tone", Vector3(0.62, 0.74, 0.92))
	mat.set_shader_parameter("rime", 0.85)
	return mat


func _road_dist(p: Vector2) -> float:
	return _mask_at(_road_d, p.x, p.y)


func _raw_height(x: float, z: float) -> Array:
	var p := Vector2(x, z)
	var i := (int(z) + grid_half) * (grid_half * 2 + 1) + int(x) + grid_half
	var past := _field_at(_walls, _n, CELL, x, z)
	var base := _field_at(_floor, _n, CELL, x, z)
	var calm := _field_at(_calm, _n, CELL, x, z)
	var road := _road_d[i]
	var rough := hnoise2.get_noise_2d(x * 0.5, z * 2.0)
	var crack := cliff_noise.get_noise_2d(x * 2.3, z * 2.3)
	# drifts on the floor, levelled on the sites and graded away on the roads,
	# banked up against the walls
	var dr := drift_noise.get_noise_2d(x * 1.4, z * 0.6) * 0.5 + 0.5
	var loose := (1.0 - calm) * lerpf(0.12, 1.0, smoothstep(3.0, 9.0, road))
	var h := base + (pow(dr, 1.4) * 1.7 - 0.5 + rough * 0.08) * loose
	h += 1.5 * smoothstep(-7.0, 0.5, past) * loose
	if past > 0.0:
		# rock: steep, in ledges, up (or, where the view opens, down) to the
		# mountain's own surface
		var climb := past * (2.4 + crack * 1.2) + 1.7 * sin(past * 0.8 + crack * 5.0) * smoothstep(0.0, 4.0, past)
		climb = maxf(climb, 0.0) + maxf(past - 26.0, 0.0) * 12.0
		h += clampf(_mountain(x, z) - h, -climb * 1.25, climb)
	# the icefall under the ship's bow
	if z > 66.0 and z < 122.0 and absf(x - FALL_X) < 34.0:
		var edge := absf(x - FALL_X + crack * 5.0)
		var t := smoothstep(FALL_Z.x, FALL_Z.y, z + crack * 5.0)
		var step := t * 5.0
		t = lerpf(t, (floorf(step) + smoothstep(0.25, 0.75, step - floorf(step))) / 5.0, 0.55)
		var fall := lerpf(38.4, 4.6, t) + rough * 1.6 * sin(t * PI)
		h = lerpf(h, fall, (1.0 - smoothstep(20.0, 32.0, edge)) * smoothstep(70.0, 77.0, z) * (1.0 - smoothstep(104.0, 112.0, z)))
	for k in KNOLLS:
		var dk := p.distance_to(k[0])
		if dk < k[1]:
			h += float(k[2]) * (1.0 - smoothstep(0.0, float(k[1]), dk))
	# the cuts, down through whatever is there
	var cd := _field_at(_cut_d, _cn, CUT_CELL, x, z)
	if cd < 15.0:
		var cy := _field_at(_cut_y, _cn, CUT_CELL, x, z) + rough * 0.1 * smoothstep(0.0, 1.0, dr)
		cy += maxf(cd, 0.0) * (_cut_k_at(x, z) + crack * 1.4)
		h = minf(h, cy)
		# and banked up where the ground falls away beside them
		if cd < 12.0:
			h = maxf(h, _field_at(_cut_y, _cn, CUT_CELL, x, z) - maxf(cd + 0.5, 0.0) * 1.3)
	var wet := 0.0
	# the frozen lake: a flat sheet with a scoured shore
	var e := _lake_zone_e(p)
	if e < 1.35:
		h = lerpf(h, LAKE_Y - 0.05, 1.0 - smoothstep(0.94, 1.12, e))
		wet = (1.0 - smoothstep(1.0, 1.3, e)) * 0.85
	# the seed punched a shallow crater with a raised rim
	var ds := p.distance_to(Vector2(SEED_AT.x, SEED_AT.z))
	if ds < 24.0:
		h += -1.3 * (1.0 - smoothstep(0.0, 8.0, ds)) + 0.9 * exp(-pow((ds - 9.0) / 2.5, 2.0))
		wet = maxf(wet, (1.0 - smoothstep(6.0, 11.0, ds)) * 0.7)
	wet = maxf(wet, (1.0 - smoothstep(8.0, 16.0, p.distance_to(Vector2(DEPOT_AT.x, DEPOT_AT.z)))) * 0.45)
	var path := maxf((1.0 - smoothstep(1.2, 3.0, _trail_d[i])) * 0.8, (1.0 - smoothstep(2.0, 4.5, road)) * 0.95)
	path = maxf(path, (1.0 - smoothstep(24.0, 36.0, p.distance_to(Vector2(STATION.x, STATION.z)))) * 0.7)
	path = maxf(path, (1.0 - smoothstep(9.0, 15.0, p.distance_to(Vector2(DEPOT_AT.x, DEPOT_AT.z)))) * 0.6)
	path *= 0.7 + 0.6 * (hnoise2.get_noise_2d(x * 2.0, z * 2.0) * 0.5 + 0.5)
	path *= smoothstep(0.85, 1.0, e)
	return [h, clampf(path, 0.0, 1.0), clampf(wet, 0.0, 1.0)]


## Fill the hollows in the rock with snow to the level they would spill at.
## You can drop off a ledge into any of them, so from every place on the rock
## the way must lead down, never up, to the valley or one of the cuts.
func _settle_terrain() -> bool:
	const FINE := 4.0     # buckets per metre of height
	var n := grid_half * 2 + 1
	var lips: Array[PackedInt32Array] = []
	lips.resize(int(260 * FINE))
	var done := PackedByteArray()
	done.resize(n * n)
	for iz in n:
		for ix in n:
			var x := float(ix - grid_half)
			var z := float(iz - grid_half)
			if _field_at(_walls, _n, CELL, x, z) < 0.5 or _field_at(_cut_d, _cn, CUT_CELL, x, z) < 0.5:
				var i := iz * n + ix
				done[i] = 1
				lips[clampi(int(heights[i] * FINE), 0, lips.size() - 1)].append(i)
	# outward from the floors, always over the lowest lip there is
	var changed := false
	var low := 0
	while low < lips.size():
		if lips[low].is_empty():
			low += 1
			continue
		var i := lips[low][-1]
		lips[low].remove_at(lips[low].size() - 1)
		var x := i % n
		for j: int in [i - 1 if x > 0 else -1, i + 1 if x < n - 1 else -1, i - n, i + n]:
			if j < 0 or j >= n * n or done[j] == 1:
				continue
			done[j] = 1
			if heights[j] < heights[i] + 0.04:
				heights[j] = heights[i] + 0.04
				changed = true
			var b := clampi(int(heights[j] * FINE), 0, lips.size() - 1)
			lips[b].append(j)
			low = mini(low, b)
	return changed


func _cut_k_at(x: float, z: float) -> float:
	return _cut_k[clampi(roundi((z + grid_half) / CUT_CELL), 0, _cn - 1) * _cn + clampi(roundi((x + grid_half) / CUT_CELL), 0, _cn - 1)]


## The level's edge, as tall as the climb.
func _bounds() -> void:
	for s in [-1.0, 1.0]:
		for along in [Vector3(2, 160, half * 2 + 4), Vector3(half * 2 + 4, 160, 2)]:
			var wall := StaticBody3D.new()
			var cs := CollisionShape3D.new()
			var sh := BoxShape3D.new()
			sh.size = along
			cs.shape = sh
			wall.add_child(cs)
			wall.position = Vector3(s * (half + 1.0), 60, 0) if along.x < 3.0 else Vector3(0, 60, s * (half + 1.0))
			nav_region.add_child(wall)


## Named places every enemy size must be able to walk between
## (tests/zonetest.gd), and where --at=<name> can start the player.
func pois() -> Dictionary:
	var d := {"landing": START + Vector3(-4, 0, -3), "array": STATION + Vector3(0, 0.15, 8), "holdout": STATION + Vector3(0, 0.15, 8),
		"overlook": VALLEY_OVERLOOK, "icefall": Vector3(66, 0, 124), "gorge": Vector3(-20, 0, 60), "gorge crossing": Vector3(-20, 0, 6),
		"bridge": BRIDGE, "gully": Vector3(-146, 0, -40), "station yard": PAD, "station first floor": STATION + Vector3(9, 5.35, 9),
		"station top floor": STATION + Vector3(-9, 10.55, 6), "station roof": STATION + Vector3(9, ROOF_Y - 60.0, -9),
		"hive approach": Vector3(-92, 0, 112), "depot": DEPOT_AT + Vector3(14, 0, 6), "depot heart": DEPOT_HEART + Vector3(4, 0, 0),
		"masts": MASTS_AT + Vector3(-10, 0, 16), "masts heart": MASTS_HEART + Vector3(-4, 0, 0),
		"seed": SEED_AT + Vector3(16, 0, 2), "seed heart": SEED_HEART + Vector3(4, 0, 0),
		"uplink west": UPLINK_W + Vector3(0, 0, 4), "uplink east": UPLINK_E + Vector3(0, 0, 4),
		"field pod": POD_FIELD + Vector3(0, 0, 4), "pass nest": NEST_PASS, "east nest": NEST_E, "west nest": NEST_W,
		"se cache": CACHE_SE + Vector3(-2, 0, 0), "nw cache": CACHE_NW + Vector3(2, 0, 0), "ship cache": CACHE_SHIP,
		"lz recorder": INTEL_LZ + Vector3(0, 0, -2), "array recorder": INTEL_ARRAY + Vector3(0, 0, 2),
		"depot recorder": INTEL_DEPOT + Vector3(0, 0, 2), "masts recorder": INTEL_MASTS + Vector3(0, 0, 2),
		"seed recorder": INTEL_SEED + Vector3(-2, 0, 0), "ship recorder": INTEL_SHIP, "gangway": Vector3(46, 0, 54),
		"apex": APEX + Vector3(-8, 0, -8), "apex approach": Vector3(26, 0, -34)}
	for i in DEPOT_ALARMS.size():
		d["depot alarm %d" % i] = DEPOT_ALARMS[i] + Vector3(0, 0, 1.5)
	for i in MASTS_ALARMS.size():
		d["masts alarm %d" % i] = MASTS_ALARMS[i] + Vector3(0, 0, 1.5)
	for i in SEED_ALARMS.size():
		d["seed alarm %d" % i] = SEED_ALARMS[i] + Vector3(0, 0, 1.5)
	for e in escorts():
		var road: Array = e.road
		d["%s start" % e.id] = road[0]
		d["%s end" % e.id] = road[road.size() - 1]
		for i in e.ambushes.size():
			for j in e.ambushes[i].from.size():
				d["%s ambush %d.%d" % [e.id, i, j]] = e.ambushes[i].from[j]
	for k in KNOLLS:
		var c: Vector2 = k[0]
		d["knoll %d %d" % [int(c.x), int(c.y)]] = Vector3(c.x, 0, c.y)
	return d


# ---------------------------------------------------------------- the station

func _station() -> void:
	_occupy(Vector2(STATION.x, STATION.z), Vector2(HOLDOUT_R + 2.0, HOLDOUT_R + 2.0))
	IceStation.new().build(self, STATION)
	shelter = AABB(STATION + Vector3(-17, 0, -13), Vector3(34, FLOORS[2] - 60.0 + 4.6, 26))


## Outside the station: the dropship's pad before the front door, vehicles and
## cargo between the holdout's breaches.
func _station_yard() -> void:
	var c := PAD
	_box(Vector3(14, 0.2, 14), c + Vector3.UP * 0.1, Shaders.deck_material(true), Vector3.ZERO, false)
	FieldKit.new().landing(deco, c)
	for s in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		_light(c + Vector3(s.x * 6.6, 0.35, s.y * 6.6), Color(1.0, 0.55, 0.2), 0.8, 6.0)
	var y := STATION.y
	_container(Vector3(-62, y, -114), 1.45, mats.blue)
	_container(Vector3(-61, y + 2.6, -114), 1.6, mats.orange)
	_container(Vector3(-20, y, -98), 0.3, mats.orange)
	_container(Vector3(-12, y, -146), -0.35, mats.blue)
	_snowcat(Vector3(-52, y, -98), 2.2, false)
	_barrier(Vector3(-46, 0, -92), Vector3(-40, 0, -89))
	_barrier(Vector3(-30, 0, -89), Vector3(-24, 0, -92))
	_barrier(Vector3(-9, 0, -112), Vector3(-9, 0, -106))
	_crate_stacks([Vector3(-15, y, -104), Vector3(-58, y, -132), Vector3(-30, y, -149)])
	_lamp_posts([Vector3(-46, y, -102), Vector3(-26, y, -102), Vector3(-12, y, -118), Vector3(-60, y, -124)], Color(1.0, 0.82, 0.6))
	_barrels_at([Vector3(-57, 0, -104), Vector3(-14, 0, -134), Vector3(-44, 0, -148), Vector3(-25, 0, -95)])


# ---------------------------------------------------------------- crossings and caves

## The gorge bridge: a trussed road deck between two abutments. You drive over
## it and walk under it.
func _bridge() -> void:
	IceStation.new().bridge(self, BRIDGE, 32.0, 8.0)
	_deck(BRIDGE, Vector2(32.0, 8.0))
	_occupy(Vector2(BRIDGE.x, BRIDGE.z), Vector2(19, 7))


## Ice roofs over the cuts: the west gully's tunnel, the cave above the start
## and a span across the gorge.
func _vaults() -> void:
	var v := IceVault.new()
	v.build(self, _along(2, 0.4, 0.74), [6.9, 8.2, 6.8, 7.0], [6.0, 7.4, 5.6, 6.0], 71)
	v.build(self, _along(3, 0.16, 1.0) + [Vector2(1, 178), Vector2(6, 178)], [6.8, 6.6, 7.0, 10.0, 10.8, 7.0], [6.4, 5.4, 6.0, 8.6, 9.0, 5.0], 72, true)
	v.build(self, _along(0, 0.2, 0.31), [8.0, 7.6], [7.4, 6.6], 73)
	for l in [[Vector2(-146, -46), Color(0.45, 0.75, 1.0), 4.4], [Vector2(-3, 178), Color(0.5, 0.8, 1.0), 6.0], [Vector2(-32, 165), Color(0.45, 0.72, 1.0), 3.8]]:
		var at: Vector2 = l[0]
		_light(Vector3(at.x, height_at(at.x, at.y) + float(l[2]), at.y), l[1], 1.5, 13.0)


## Part of a cut's line, from share t0 of its samples to t1.
func _along(cut: int, t0: float, t1: float) -> Array:
	var c := _curve((CUTS[cut] as Array).slice(2))
	return c.slice(int(c.size() * t0), int(ceil(c.size() * t1))).map(func(s): return Vector2(s[0], s[1]))


## Where the convoy sets out: a packed stand, supplies, a fire and a tent's
## worth of cover at the glacier's foot. No pad: the way back is on foot.
func _start_camp() -> void:
	_occupy(Vector2(START.x, START.z), Vector2(4, 4))
	var y := height_at(97, 176)
	_container(Vector3(97, y - 0.1, 177), 0.5, mats.orange)
	_container(Vector3(77, height_at(77, 168) - 0.1, 168), -0.8, mats.blue)
	_crate_stacks([Vector3(90, height_at(90, 171), 171), Vector3(80, height_at(80, 151), 151)])
	_sandbag_arc(Vector3(72, height_at(72, 162), 162), 5.0, 2.4, 3.9, 5)
	_lamp_posts([Vector3(92, height_at(92, 163), 163), Vector3(70, height_at(70, 144), 144)], Color(1.0, 0.82, 0.6))


# ---------------------------------------------------------------- heat

## Fire drums, braziers and burning snowcat wrecks: the heat sources the cold
## hazard counts (heat_sources()). The station's heaters warm its shaft; the
## depot's burning wreck is one too.
func _heaters() -> void:
	heat = [[STATION + Vector3(0, 0.15, 0), 11.0], [DEPOT_AT + Vector3(-6.5, 0, -4.5), 9.0]]
	for p in [Vector3(99, 0, 163), Vector3(28, 0, 131), UPLINK_W + Vector3(6, 0, 4), UPLINK_E + Vector3(-6, 0, 5),
			MASTS_AT + Vector3(-14, 0, 14), Vector3(18, 0, -34), Vector3(-54, 0, -106), Vector3(-108, 0, -116), Vector3(-27, 0, 50)]:
		_fire_drum(p)
		heat.append([p, 7.0])
	for w in [[Vector3(-34, 0, 142), 0.9], [Vector3(-104, 0, 14), 2.2], [Vector3(112, 0, -30), 0.3], [Vector3(88, 0, -118), 1.7],
			[Vector3(-84, 0, -128), 2.9]]:
		var p: Vector3 = w[0]
		_snowcat(p, float(w[1]), true)
		var y := height_at(p.x, p.z)
		_wreck_fire(Vector3(p.x, y + 2.2, p.z))
		heat.append([p, 9.0])


## An oil drum with a fire in it: flames, embers and a warm light.
func _fire_drum(at: Vector3) -> void:
	var y := height_at(at.x, at.z)
	_cyl(0.34, 0.95, Vector3(at.x, y + 0.47, at.z), mats.metal_dark)
	_occupy(Vector2(at.x, at.z), Vector2(1.5, 1.5))
	var f := CPUParticles3D.new()
	f.amount = 18
	f.lifetime = 0.8
	f.preprocess = 0.8
	var sm := SphereMesh.new()
	sm.radius = 0.16
	sm.height = 0.32
	sm.radial_segments = 6
	sm.rings = 3
	var fm := StandardMaterial3D.new()
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.albedo_color = Color(3.0, 1.2, 0.3)
	fm.vertex_color_use_as_albedo = true
	sm.material = fm
	f.mesh = sm
	f.direction = Vector3.UP
	f.spread = 14.0
	f.initial_velocity_min = 0.8
	f.initial_velocity_max = 1.6
	f.gravity = Vector3(0, 0.6, 0)
	f.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	f.emission_sphere_radius = 0.2
	f.scale_amount_min = 0.6
	f.scale_amount_max = 1.4
	var g := Gradient.new()
	g.set_color(0, Color(1.0, 0.85, 0.4))
	g.set_color(1, Color(0.6, 0.1, 0.02))
	f.color_ramp = g
	f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	f.position = Vector3(at.x, y + 1.0, at.z)
	deco.add_child(f)
	_light(Vector3(at.x, y + 1.5, at.z), Color(1.0, 0.55, 0.2), 1.6, 9.0)


# ---------------------------------------------------------------- sites

## Relay masts beside the uplink rings (built with the level so the navmesh
## bakes round them).
func _uplink_masts() -> void:
	for u in [UPLINK_W, UPLINK_E]:
		var base := Vector3(u.x - 3.5, height_at(u.x - 3.5, u.z - 3.5), u.z - 3.5)
		_occupy(Vector2(u.x, u.z), Vector2(10, 10))
		_radio_mast(base, 16.0, false, mats.flag)
		_box(Vector3(1.6, 0.4, 1.6), base + Vector3.UP * 0.2, mats.concrete)
		_mast_guard(base)


## A mast's 0.5 m base is low enough for a shoved trooper to end up on top,
## where its navmesh is an island it can't leave (CI: STUCK "wedged ... path
## to player NONE" on the masts). A collider-only column over it, which the
## navmesh bakes round, so nothing stands there. Zone-only: the arctic wave
## level keeps its masts as they are.
func _mast_guard(at: Vector3) -> void:
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(1.6, 2.6, 1.6)
	cs.shape = sh
	body.add_child(cs)
	body.position = Vector3(at.x, height_at(at.x, at.z) + 1.3, at.z)
	nav_region.add_child(body)


## Keep pines and rocks off the hives' growths, the sites, the caves and
## the roads.
func _objective_sites() -> void:
	for h in [DEPOT_HEART, MASTS_HEART, SEED_HEART]:
		_occupy(Vector2(h.x, h.z), Vector2(4, 4))
	for p in DEPOT_PODS + MASTS_PODS + SEED_PODS + DEPOT_ALARMS + MASTS_ALARMS + SEED_ALARMS + [POD_FIELD]:
		_occupy(Vector2(p.x, p.z), Vector2(2.5, 2.5))
	for p in [CACHE_SE, CACHE_NW, CACHE_SHIP, INTEL_LZ, INTEL_DEPOT, INTEL_MASTS, INTEL_SEED, INTEL_SHIP]:
		_occupy(Vector2(p.x, p.z), Vector2(2.0, 2.0))
	for p in [NEST_PASS, NEST_E, NEST_W]:
		_occupy(Vector2(p.x, p.z), Vector2(5.0, 5.0))
	for s in roads:
		var a: Vector2 = s[0]
		var b: Vector2 = s[1]
		var n := int(ceil(a.distance_to(b) / 4.0))
		for i in n + 1:
			_occupy(a.lerp(b, float(i) / n), Vector2(4.5, 4.5))
	for e in escorts():
		for amb in e.ambushes:
			for p in amb.from:
				_occupy(Vector2(p.x, p.z), Vector2(3.0, 3.0))
	for cut in CUTS.size():
		var line := _along(cut, 0.0, 1.0)
		for i in range(0, line.size(), 3):
			_occupy(line[i], Vector2(3.5, 3.5))
	for k in KNOLLS:
		_occupy(k[0], Vector2(6.0, 6.0))
	_occupy(Vector2(VALLEY_OVERLOOK.x, VALLEY_OVERLOOK.z + 4.0), Vector2(9.0, 7.0))
	for q in squads():
		for m in q.members:
			_occupy(Vector2(m.post.x, m.post.z), Vector2(1.4, 1.4))


## Rime's arena: the open lake ice (the lake itself is _lake()), ice blocks
## and frozen cargo round the rim for cover, outside its reach, with a gap to
## the north-west where the road comes down. Its own random stream.
func _apex_arena() -> void:
	var c := APEX
	rime_hill = IceHill.new()
	rime_hill.name = "RimeHill"
	deco.add_child(rime_hill)
	rime_hill.position = Vector3(c.x, LAKE_Y, c.z)
	var ar := RandomNumberGenerator.new()
	ar.seed = 5521
	_occupy(Vector2(c.x, c.z), Vector2(APEX_R + 8.0, APEX_R + 8.0))
	for i in 18:
		var a := TAU * i / 18.0
		if absf(angle_difference(a, -2.2)) < 0.4:
			continue   # the way in from the road
		var r := APEX_R + 6.0 + ar.randf_range(-0.6, 1.2)
		var p := c + Vector3(cos(a), 0, sin(a)) * r
		if Vector2(p.x - SHIP_AT.x, p.z - SHIP_AT.z).length() < 30.0 and absf(p.x - SHIP_AT.x) < 13.0:
			continue   # the icebreaker's hull is the cover on that side
		var py := height_at(p.x, p.z)
		if ar.randf() < 0.35:
			_box(Vector3(2.4, 1.3, 1.6), Vector3(p.x, py + 0.65, p.z), mats.crate if ar.randf() < 0.5 else mats.blue, Vector3(0, -a + ar.randf_range(-0.3, 0.3), 0))
			continue
		var s := Vector3(ar.randf_range(1.6, 2.6), ar.randf_range(2.2, 4.2), ar.randf_range(1.4, 2.2))
		var col := StaticBody3D.new()
		var bs := CollisionShape3D.new()
		var bx := BoxShape3D.new()
		bx.size = Vector3(s.x * 0.95, s.y, s.z * 0.95)
		bs.shape = bx
		col.add_child(bs)
		col.position = Vector3(p.x, py + s.y * 0.45, p.z)
		col.rotation = Vector3(ar.randf_range(-0.12, 0.12), -a, ar.randf_range(-0.12, 0.12))
		nav_region.add_child(col)
		Drift.stamp(scour_mask, Vector2(p.x, p.z), (s.x + s.z) * 0.69)
		_deco_mesh(shards[i % 3], mats.glacier, Vector3.ZERO, s * 0.6, Vector3.ZERO, col)
	# floodlights on poles at the shore, pointing in (they come on at dusk)
	for a in [0.2, 2.6, 3.9, 5.2]:
		var p := c + Vector3(cos(a), 0, sin(a)) * (APEX_R + 10.0)
		var py := height_at(p.x, p.z)
		_cyl(0.12, 6.0, Vector3(p.x, py + 3.0, p.z), mats.metal_dark)
		var sl := SpotLight3D.new()
		sl.light_color = Color(1.0, 0.92, 0.78)
		sl.light_energy = 2.5
		sl.set_meta("base_energy", 2.5)
		sl.spot_range = 50.0
		sl.spot_angle = 35.0
		sl.position = Vector3(p.x, py + 6.2, p.z)
		sl.add_to_group("flood")
		deco.add_child(sl)
		sl.look_at(Vector3(c.x, py, c.z), Vector3.UP)


# ---------------------------------------------------------------- scatter

## Glacier ice breaking out of the valley's walls: seracs standing at their
## feet and hanging in the rock above, thickest round the glacier's foot and
## the icefall. No colliders on the hanging ones; nothing walks there.
func _wall_seracs() -> void:
	var xfs: Array = [[], [], []]
	var k := 0
	for iz in range(-half + 4, half - 4, 5):
		for ix in range(-half + 4, half - 4, 5):
			var p := Vector2(ix + rng.randf_range(-2.4, 2.4), iz + rng.randf_range(-2.4, 2.4))
			var d := wall_dist(p.x, p.y)
			if d < 1.2 or d > 10.0:
				continue
			var icy := maxf(1.0 - p.distance_to(Vector2(START.x + 14.0, START.z)) / 46.0, 1.0 - p.distance_to(Vector2(SEED_AT.x - 14.0, SEED_AT.z)) / 44.0)
			var odds := 0.26 if d < 4.5 else 0.05
			if rng.randf() > odds + maxf(icy, 0.0) * 0.6 or not _is_free(p, 2.0):
				continue
			var gy := height_at(p.x, p.y)
			var big := 1.0 + maxf(icy, 0.0) * 0.7
			var s := Vector3(rng.randf_range(1.6, 3.6), rng.randf_range(3.2, 8.0), rng.randf_range(1.4, 2.8)) * big
			var bs := Basis.from_euler(Vector3(rng.randf_range(-0.22, 0.22), rng.randf() * TAU, rng.randf_range(-0.22, 0.22)))
			xfs[k % 3].append(Transform3D(bs * Basis.from_scale(s), Vector3(p.x, gy - s.y * (0.12 if d < 4.0 else 0.35), p.y)))
			k += 1
	for i in 3:
		_multimesh(shards[i], mats.glacier, xfs[i])


## The icefall below the ship: broken blocks all the way down, with colliders
## on the lower ones a player can reach.
func _icefall() -> void:
	var ir := RandomNumberGenerator.new()
	ir.seed = 881
	_ice_sheet(ir)
	var xfs: Array = [[], [], []]
	for i in 130:
		var t := ir.randf()
		var p := Vector2(FALL_X + ir.randf_range(-25.0, 25.0), lerpf(FALL_Z.x + 1.0, FALL_Z.y + 5.0, t))
		var gy := height_at(p.x, p.y)
		var s := Vector3(ir.randf_range(1.0, 2.8), ir.randf_range(1.6, 5.4), ir.randf_range(1.0, 2.4)) * lerpf(1.15, 0.75, t)
		if t < 0.12 and absf(p.x - SHIP_AT.x) < 9.0:
			s.y = minf(s.y, 1.2)
		var bs := Basis.from_euler(Vector3(ir.randf_range(0.0, 0.5), ir.randf() * TAU, ir.randf_range(-0.3, 0.3)))
		var at := Vector3(p.x, gy - s.y * 0.15, p.y)
		xfs[i % 3].append(Transform3D(bs * Basis.from_scale(s), at))
		if t > 0.7:
			var body := StaticBody3D.new()
			var cs := CollisionShape3D.new()
			var sh := BoxShape3D.new()
			sh.size = Vector3(s.x * 1.3, s.y * 0.9, s.z * 1.3)
			cs.shape = sh
			body.add_child(cs)
			body.transform = Transform3D(bs, at + bs.y * s.y * 0.4)
			nav_region.add_child(body)
			_occupy(p, Vector2(s.x, s.z))
	for i in 3:
		_multimesh(shards[i], mats.glacier, xfs[i])


## The falling ice itself: a sheet over the rock from the lip to the foot, split
## into steps and pinnacles.
func _ice_sheet(ir: RandomNumberGenerator) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	const W := 27
	const D := 22
	var pts := PackedVector3Array()
	for iz in D + 1:
		for ix in W + 1:
			var p := Vector2(FALL_X - 27.0 + ix * 2.0 + ir.randf_range(-0.7, 0.7), FALL_Z.x - 3.0 + iz * 1.7 + ir.randf_range(-0.6, 0.6))
			var rim := minf(minf(ix, W - ix) / 3.0, minf(iz / 2.0, (D - iz) / 2.0))
			var up := lerpf(-1.6, ir.randf_range(0.3, 1.2) + pow(ir.randf(), 3.0) * 2.6, clampf(rim, 0.0, 1.0))
			pts.append(Vector3(p.x, height_at(p.x, p.y) + up, p.y))
	var faces := PackedVector3Array()
	for iz in D:
		for ix in W:
			var i := iz * (W + 1) + ix
			for t: Array in [[i, i + 1, i + W + 1], [i + 1, i + W + 2, i + W + 1]]:
				st.set_color(Color(ir.randf_range(0.45, 1.0), 0.97, ir.randf_range(0.0, 0.4)))
				for k: int in t:
					st.add_vertex(pts[k])
					faces.append(pts[k])
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mats.glacier
	deco.add_child(mi)
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var sh := ConcavePolygonShape3D.new()
	sh.set_faces(faces)
	cs.shape = sh
	body.add_child(cs)
	nav_region.add_child(body)


func _zone_rocks() -> void:
	for i in _count(80):
		var p := Vector2(rng.randf_range(-(half - 8), half - 8), rng.randf_range(-(half - 8), half - 8))
		if not _is_free(p, 2.5) or _mask_at(path_mask, p.x, p.y) > 0.4 or _lake_zone_e(p) < 1.2 or wall_dist(p.x, p.y) > -1.0 \
				or _mask_at(_trail_d, p.x, p.y) < 5.0:
			continue
		var s := rng.randf_range(0.8, 2.4)
		Drift.stamp(scour_mask, p, 1.68 * s)
		var body := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var sh := SphereShape3D.new()
		sh.radius = s * 0.85
		cs.shape = sh
		body.add_child(cs)
		body.position = Vector3(p.x, height_at(p.x, p.y) + s * 0.2, p.y)
		nav_region.add_child(body)
		if use_kit:
			_kit_add("Rock_Medium_%d" % rng.randi_range(1, 3), Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * s * 0.75), body.position - Vector3.UP * s * 0.3), "rock")
		else:
			_deco_mesh(m_rock, mats.rock, Vector3.ZERO, Vector3(s * 1.2, s * 0.8, s), Vector3(rng.randf() * 0.3, rng.randf() * TAU, 0), body)
		_occupy(p, Vector2(s, s))


## Snow-laden pines on the lower climb, thinning out with height: along the
## walls' feet and on the shelves above them. None by the station.
func _zone_pines() -> void:
	var spots: Array = []
	var tries := 0
	var want := _count(42)
	while spots.size() < want and tries < want * 60:
		tries += 1
		var p := Vector2(rng.randf_range(-(half - 6), half - 6), rng.randf_range(-(half - 6), half - 6))
		var gy := height_at(p.x, p.y)
		var d := wall_dist(p.x, p.y)
		if rng.randf() < smoothstep(12.0, 50.0, gy) or d > 26.0:
			continue
		# on the floor only near the walls; on the rock only where it is a shelf
		if d < 0.0 and (d < -9.0 and rng.randf() < 0.85):
			continue
		if d >= 0.0 and absf(height_at(p.x + 1.5, p.y) - height_at(p.x - 1.5, p.y)) + absf(height_at(p.x, p.y + 1.5) - height_at(p.x, p.y - 1.5)) > 3.4:
			continue
		if not _is_free(p, 2.5) or _mask_at(path_mask, p.x, p.y) > 0.3 or _lake_zone_e(p) < 1.2 or _mask_at(_trail_d, p.x, p.y) < 5.0 \
				or _field_at(_cut_d, _cn, CUT_CELL, p.x, p.y) < 7.0:
			continue
		# keep the views open: up the icefall to the ship, and at the glacier's foot
		if (absf(p.x - FALL_X) < 34.0 and p.y > 40.0 and p.y < 150.0) or p.distance_to(Vector2(START.x, START.z)) < 26.0 \
				or (p.x > -76.0 and p.x < 4.0 and p.y > -80.0 and p.y < -2.0) \
				or ((p - OPENINGS[0][0]) / OPENINGS[0][1]).length() < 1.15:
			continue
		var ok := true
		for t in spots:
			if (t as Vector2).distance_squared_to(p) < 14.0:
				ok = false
				break
		if ok:
			spots.append(p)
	var trees := Conifer.new()
	for p in spots:
		var sc := rng.randf_range(0.8, 1.35)
		var body := StaticBody3D.new()
		var col := CollisionShape3D.new()
		var cs := CylinderShape3D.new()
		cs.radius = 0.35 * sc
		cs.height = 5.0
		col.shape = cs
		col.position.y = 2.5
		body.add_child(col)
		body.position = Vector3(p.x, height_at(p.x, p.y), p.y)
		nav_region.add_child(body)
		_occupy(p, Vector2(1.2, 1.2))
		_mark_cover(p)
		tree_spots.append(p)
		_place_conifer(trees, p, sc)
	trees.plant(self)


## Bamboo route flags along the escort roads and the footpaths.
func _zone_flags() -> void:
	var poles: Array = []
	var flags: Array = []
	var segs: Array = roads.duplicate()
	for t: Array in TRAILS:
		for i in t.size() - 1:
			segs.append([t[i], t[i + 1]])
	for s in segs:
		var a: Vector2 = s[0]
		var b: Vector2 = s[1]
		var dir := (b - a).normalized()
		var side := Vector2(-dir.y, dir.x)
		var n := int(a.distance_to(b) / 9.0)
		for k in range(1, n + 1):
			var p := a + dir * (k * 9.0 - 3.0) + side * 3.6 * (1.0 if k % 2 == 0 else -1.0)
			if wall_dist(p.x, p.y) > -1.0 or _lake_zone_e(p) < 1.05 or p.distance_to(Vector2(ARRAY.x, ARRAY.z)) < HOLDOUT_R + 2.0 \
					or p.distance_to(Vector2(BRIDGE.x, BRIDGE.z)) < 19.0:
				continue
			var y := height_at(p.x, p.y)
			var lean := Basis(Vector3(side.x, 0, side.y), rng.randf_range(-0.08, 0.08))
			poles.append(Transform3D(lean * Basis.from_scale(Vector3(0.025, 1.7, 0.025)), Vector3(p.x, y + 0.7, p.y)))
			var fb := lean * Basis(Vector3.UP, rng.randf_range(-0.4, 0.4) + atan2(dir.x, dir.y))
			flags.append(Transform3D(fb, Vector3(p.x, y + 0.7, p.y) + lean.y * 0.68))
	_markers(poles, flags)


## Dead grass and snowy bushes by the pines (the wave map's, at zone scale).
func _tussocks() -> void:
	var bushes: Array = []
	for t in tree_spots:
		if rng.randf() < 0.5:
			continue
		var p: Vector2 = t + Vector2(rng.randf_range(-3.0, 3.0), rng.randf_range(-3.0, 3.0))
		if not _is_free(p, 0.5) or _mask_at(path_mask, p.x, p.y) > 0.4 or wall_dist(p.x, p.y) > 0.0:
			continue
		if use_kit:
			if rng.randf() < 0.4:
				_kit_add("Bush_Common", _ground_xf(p, rng.randf_range(0.5, 0.9), 0.3), "bush")
			else:
				_kit_add("Grass_Wispy_Short", _ground_xf(p, rng.randf_range(0.35, 0.6), 0.1), "grass")
		else:
			var s := rng.randf_range(0.4, 0.8)
			bushes.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * 0.5, s)), Vector3(p.x, height_at(p.x, p.y) + s * 0.1, p.y)))
	if not bushes.is_empty():
		_multimesh(m_sph, mats.snowcap, bushes, [], true, 2)


# ---------------------------------------------------------------- squads

## Squads for campaign/director.gd (see campaign/squad.gd for the format).
## Facing: yaw 0 looks north (-z), PI south, PI / 2 west, -PI / 2 east.
## Tier 3: fourteen guards per hive, including a pair of lancers on the
## bank, a sentry at the gate and a warden at the heart. Every gate faces the
## way the climb comes in.
func squads() -> Array:
	var d := DEPOT_AT
	var m := MASTS_AT
	var s := SEED_AT
	var out: Array = [
		# ---- the fuel depot hive: its gate faces east, down the convoy's road
		{"id": "depot_gate", "home": d + Vector3(20, 0, 8), "leash": 45.0, "members": [
			_m("bulwark", d + Vector3(20, 0, 12), -PI * 0.6),
			_m("trooper", d + Vector3(18, 0, 6), -PI / 2), _m("trooper", d + Vector3(14, 0, 19), -PI * 0.6),
			_m("stalker", d + Vector3(23, 0, 17), -PI / 2), _m("howler", d + Vector3(12, 0, 12), -PI / 2)]},
		{"id": "depot_sentries", "home": d + Vector3(18, 0, -4), "leash": 45.0, "members": [
			_m("sentry", d + Vector3(19, 0, 0), -PI * 0.6)]},
		{"id": "depot_bank", "home": Vector3(-140, 0, 92), "leash": 45.0, "members": [
			_m("lancer", Vector3(-139, 0, 90), -PI * 0.6), _m("lancer", Vector3(-141, 0, 95), -PI * 0.65)]},
		{"id": "depot_patrol", "home": d, "leash": 45.0, "members": _patrol(["stalker", "trooper"], [
			d + Vector3(-20, 0, 14), d + Vector3(-18, 0, -16), d + Vector3(2, 0, -21), d + Vector3(-18, 0, -16)])},
		{"id": "depot_core", "home": DEPOT_HEART, "leash": 45.0, "members": [
			_m("bulwark", DEPOT_HEART + Vector3(3, 0, 5), -PI / 2),
			_m("trooper", DEPOT_HEART + Vector3(5, 0, -4), -PI * 0.6).merged({"elite": "warden"}),
			_m("trooper", DEPOT_HEART + Vector3(-3, 0, -6), -PI * 0.4), _m("stalker", DEPOT_HEART + Vector3(-4, 0, 5), -PI * 0.5)]},
		# ---- the mast field hive: its gate faces south, to the road up from the lake
		{"id": "masts_gate", "home": m + Vector3(-12, 0, 18), "leash": 45.0, "members": [
			_m("bulwark", m + Vector3(-12, 0, 20), PI), _m("trooper", m + Vector3(-17, 0, 16), PI * 0.9),
			_m("trooper", m + Vector3(-5, 0, 18), PI).merged({"elite": "reflective"}),
			_m("stalker", m + Vector3(-9, 0, 24), PI), _m("howler", m + Vector3(-6, 0, 12), PI)]},
		{"id": "masts_sentries", "home": m + Vector3(-18, 0, 10), "leash": 45.0, "members": [
			_m("sentry", m + Vector3(1, 0, 22), PI * 0.9)]},
		{"id": "masts_bank", "home": Vector3(145, 0, -80), "leash": 45.0, "members": [
			_m("lancer", Vector3(143, 0, -79), PI * 0.8), _m("lancer", Vector3(147, 0, -81), PI * 0.85)]},
		{"id": "masts_patrol", "home": m, "leash": 45.0, "members": _patrol(["trooper", "stalker"], [
			m + Vector3(-20, 0, -14), m + Vector3(-8, 0, -24), m + Vector3(20, 0, 8), m + Vector3(-8, 0, -24)])},
		{"id": "masts_core", "home": MASTS_HEART, "leash": 45.0, "members": [
			_m("bulwark", MASTS_HEART + Vector3(-4, 0, 6), PI * 0.7),
			_m("trooper", MASTS_HEART + Vector3(1, 0, 7), PI).merged({"elite": "warden"}),
			_m("trooper", MASTS_HEART + Vector3(-6, 0, -5), PI / 2), _m("stalker", MASTS_HEART + Vector3(4, 0, 4), PI)]},
		# ---- the seed hive: its gate faces east, to the road past the station
		{"id": "seed_gate", "home": s + Vector3(20, 0, 0), "leash": 45.0, "members": [
			_m("bulwark", s + Vector3(22, 0, 1), -PI / 2), _m("trooper", s + Vector3(18, 0, -8), -PI / 2),
			_m("trooper", s + Vector3(19, 0, 8), -PI / 2), _m("stalker", s + Vector3(25, 0, -5), -PI / 2).merged({"elite": "cloaked"}),
			_m("howler", s + Vector3(14, 0, 4), -PI / 2)]},
		{"id": "seed_sentries", "home": s + Vector3(16, 0, -14), "leash": 45.0, "members": [
			_m("sentry", s + Vector3(14, 0, -14), -PI * 0.55)]},
		{"id": "seed_bank", "home": Vector3(-156, 0, -110), "leash": 45.0, "members": [
			_m("lancer", Vector3(-155, 0, -108), -PI * 0.5), _m("lancer", Vector3(-156, 0, -112), -PI * 0.45)]},
		{"id": "seed_patrol", "home": s, "leash": 45.0, "members": _patrol(["stalker", "trooper"], [
			s + Vector3(6, 0, 17), s + Vector3(18, 0, -4), s + Vector3(8, 0, -20), s + Vector3(18, 0, -4)])},
		{"id": "seed_core", "home": SEED_HEART, "leash": 45.0, "members": [
			_m("bulwark", SEED_HEART + Vector3(6, 0, 4), -PI / 2),
			_m("trooper", SEED_HEART + Vector3(3, 0, 6), -PI * 0.8).merged({"elite": "warden"}),
			_m("trooper", SEED_HEART + Vector3(-3, 0, -6), -PI * 0.4), _m("stalker", SEED_HEART + Vector3(-3, 0, 5), -PI / 2)]},
		# ---- sentries on the ways up to the uplinks
		{"id": "uplink_east_sentries", "home": UPLINK_E + Vector3(14, 0, -4), "leash": 30.0, "members": [
			_m("sentry", UPLINK_E + Vector3(7, 0, -7), -PI / 2), _m("sentry", UPLINK_E + Vector3(8, 0, 4), -PI / 2)]},
		{"id": "uplink_west_sentries", "home": UPLINK_W + Vector3(8, 0, -8), "leash": 30.0, "members": [
			_m("sentry", UPLINK_W + Vector3(8, 0, -4), -PI / 4), _m("sentry", UPLINK_W + Vector3(2, 0, -8), 0.0)]},
		# ---- patrols, one per stretch of the climb: under the icefall, on the
		# road over the gorge, by the lake, and in the last climb
		{"id": "south_patrol", "home": Vector3(40, 0, 144), "leash": 40.0, "members": _patrol(["trooper", "stalker", "stalker", "lancer"], [
			Vector3(56, 0, 134), Vector3(34, 0, 146), Vector3(10, 0, 128)])},
		{"id": "west_patrol", "home": Vector3(-66, 0, 6), "leash": 40.0, "members": _patrol(["trooper", "trooper", "stalker"], [
			Vector3(-84, 0, 4), Vector3(-54, 0, -4), Vector3(-96, 0, 20)])},
		{"id": "east_patrol", "home": Vector3(100, 0, -14), "leash": 40.0, "members": _patrol(["stalker", "trooper", "trooper", "bulwark"], [
			Vector3(108, 0, -2), Vector3(96, 0, -20), Vector3(118, 0, -24)])},
		{"id": "north_patrol", "home": Vector3(60, 0, -122), "leash": 40.0, "members": _patrol(["trooper", "stalker", "lancer"], [
			Vector3(84, 0, -110), Vector3(50, 0, -126), Vector3(22, 0, -118)])},
		# ---- minor sites
		{"id": "pod_guard", "home": POD_FIELD, "leash": 35.0, "members": [
			_m("stalker", POD_FIELD + Vector3(5, 0, -4), -PI / 2), _m("stalker", POD_FIELD + Vector3(-5, 0, -4), 0.0),
			_m("trooper", POD_FIELD + Vector3(-2, 0, 5), -PI / 2), _m("bulwark", POD_FIELD + Vector3(6, 0, 3), -PI / 2)]},
		{"id": "nest_pass", "home": NEST_PASS, "leash": 35.0, "members": [
			_m("lancer", NEST_PASS + Vector3(-3, 0, 3), PI * 0.75), _m("lancer", NEST_PASS + Vector3(-4, 0, -2), PI * 0.6),
			_m("lancer", NEST_PASS + Vector3(1, 0, 4), PI * 0.9), _m("trooper", NEST_PASS + Vector3(3, 0, -2), PI * 0.6)]},
		{"id": "nest_east", "home": NEST_E, "leash": 35.0, "members": [
			_m("lancer", NEST_E + Vector3(-3, 0, -3), PI * 0.1), _m("lancer", NEST_E + Vector3(3, 0, -4), -PI * 0.1),
			_m("trooper", NEST_E + Vector3(0, 0, 3), -PI / 2).merged({"elite": "volatile"})]},
		{"id": "nest_west", "home": NEST_W, "leash": 35.0, "members": [
			_m("lancer", NEST_W + Vector3(-4, 0, -2), PI / 2), _m("lancer", NEST_W + Vector3(-3, 0, 3), PI * 0.6),
			_m("stalker", NEST_W + Vector3(3, 0, 2), 0.0), _m("trooper", NEST_W + Vector3(2, 0, -3), 0.2)]},
	]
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
# campaign.gd prefixes ids with "frost.<kind>." ("ruins" -> frost.hive.ruins),
# and `reveals` entries with "frost.". `leg` is the stretch of the climb a thing
# lies on (the header's numbers): the tracker takes them in that order.

func hives() -> Array:
	return [
		# id "ruins": the generic bot-hive job (tools/test.sh) tracks hive.ruins
		# (each centre, where the bot walks, is open ground with the heart in sight)
		{"id": "ruins", "leg": 2, "title": "Fuel Depot Hive", "center": DEPOT_HEART + Vector3(6, 0, 2), "radius": 34.0, "heart": DEPOT_HEART,
			"guard_watch": 20.0, "pods": DEPOT_PODS, "alarms": DEPOT_ALARMS, "reveals": ["intel.depot"],
			"squads": ["depot_gate", "depot_sentries", "depot_bank", "depot_patrol", "depot_core"],
			"outpost": {"name": "Depot Outpost", "at": DEPOT_AT + Vector3(12, 0, 10)}},
		{"id": "masts", "leg": 4, "title": "Mast Field Hive", "center": MASTS_HEART + Vector3(-6, 0, 8), "radius": 34.0, "heart": MASTS_HEART,
			"guard_watch": 20.0, "pods": MASTS_PODS, "alarms": MASTS_ALARMS, "reveals": ["intel.masts", "nest.pass"],
			"squads": ["masts_gate", "masts_sentries", "masts_bank", "masts_patrol", "masts_core"],
			"outpost": {"name": "Mast Field Outpost", "at": MASTS_AT + Vector3(-10, 0, 16)}},
		{"id": "seed", "leg": 5, "title": "Seed Hive", "center": SEED_HEART + Vector3(7, 0, 5), "radius": 32.0, "heart": SEED_HEART,
			"guard_watch": 26.0, "pods": SEED_PODS, "alarms": SEED_ALARMS, "reveals": ["cache.nw"],
			"squads": ["seed_gate", "seed_sentries", "seed_bank", "seed_patrol", "seed_core"],
			"outpost": {"name": "Seed Outpost", "at": SEED_AT + Vector3(18, 0, 2)}},
	]


## The capstone, fought across the station's floors: four breaches in the yard,
## one on the first floor's balcony and one on the roof, over the shaft.
func holdouts() -> Array:
	return [{"id": "array", "leg": 6, "title": "Frost Array", "center": ARRAY + Vector3(0, 0.15, 0), "radius": HOLDOUT_R, "breaches": 6,
		"breach_points": [ARRAY + Vector3(18, 0, 19), ARRAY + Vector3(-9, ROOF_Y - 60.0, -9), ARRAY + Vector3(-19, 0, 19),
			ARRAY + Vector3(6, 5.35, 16), ARRAY + Vector3(21, 0, -19), ARRAY + Vector3(-21, 0, -15)],
		"groups": [[5, ""], [6, "lancer"], [7, ""], [7, "bulwark"], [8, "lancer"]], "reveals": ["intel.array"],
		"capstone": true, "revealed": true, "outpost": {"name": "Frost Array", "at": PAD + Vector3(0, 0, -9), "pad": true}}]


func uplinks() -> Array:
	return [
		{"id": "west", "leg": 2, "title": "West Uplink", "center": UPLINK_W, "revealed": true,
			"reveals": ["escort.ridge", "nest.west", "intel.seed", "intel.ship"],
			"waves": [["stalker", "stalker", "trooper"], ["trooper", "trooper", "stalker", "lancer"], ["bulwark", "trooper", "stalker", "stalker"]],
			"approaches": [Vector3(-46, 0, 8), Vector3(-70, 0, 4), Vector3(-88, 0, 14)]},
		{"id": "east", "leg": 4, "title": "East Uplink", "center": UPLINK_E, "revealed": true,
			"reveals": ["hive.masts", "nest.pass", "nest.east", "intel.masts"],
			"waves": [["stalker", "stalker", "trooper"], ["trooper", "trooper", "stalker", "lancer"], ["bulwark", "trooper", "stalker", "stalker"]],
			"approaches": [Vector3(116, 0, -20), Vector3(124, 0, -44), Vector3(116, 0, -80)]},
	]


func sites() -> Array:
	return [
		{"id": "landing", "kind": "intel", "leg": 1, "title": "Command's Recorder", "center": INTEL_LZ, "revealed": true,
			"reveals": ["escort.convoy", "pod.field", "cache.se"], "text": [
				"COMMAND: Verdant Hold, Command. The Frost Array went quiet four days ago. Last thing they sent was a weather report.",
				"COMMAND: The Thorn followed the cold down off the glacier. They're dug in at the depot, the mast field and that seed in the ice.",
				"COMMAND: There's a snowcat on the pad loaded with heater cores for the array. Walk it up the road; it won't drive into a fight alone.",
				"COMMAND: Get the uplinks talking and take the array back. And stay near a fire after dark: your shields hate this cold."]},
		{"id": "array", "kind": "intel", "leg": 6, "title": "Array Logbook", "center": INTEL_ARRAY, "text": [
				"DR. HALVORSEN: Generator two is down. We're burning drums in the yard to keep the shield packs charging.",
				"DR. HALVORSEN: Night four. They come out of the blizzards. You can't see them, and they can see you fine.",
				"DR. HALVORSEN: We're taking the second snowcat west, to the uplink. If the dish is up, someone will hear us."]},
		{"id": "field", "kind": "pod", "leg": 1, "title": "Field Seed Pod", "center": POD_FIELD, "squads": ["pod_guard"]},
		{"id": "pass", "kind": "nest", "leg": 4, "title": "Mast Road Lancer Nest", "center": NEST_PASS, "squads": ["nest_pass"]},
		{"id": "east", "kind": "nest", "leg": 5, "title": "Upper Lancer Nest", "center": NEST_E, "squads": ["nest_east"]},
		{"id": "west", "kind": "nest", "leg": 2, "title": "Bridge Road Lancer Nest", "center": NEST_W, "squads": ["nest_west"]},
		{"id": "se", "kind": "cache", "leg": 1, "title": "Ice Cave Supply Cache", "center": CACHE_SE},
		{"id": "nw", "kind": "cache", "leg": 5, "title": "Gully Supply Cache", "center": CACHE_NW},
		{"id": "ship", "kind": "cache", "leg": 3, "title": "Icebreaker Stores", "center": CACHE_SHIP},
		{"id": "depot", "kind": "intel", "leg": 2, "title": "Depot Foreman's Log", "center": INTEL_DEPOT, "reveals": ["nest.west", "escort.ridge"], "text": [
				"FOREMAN OYELARAN: We set the old snowcats burning so the crews could warm up between runs. Funny how that worked.",
				"FOREMAN OYELARAN: Then the Thorn got into the fuel. The tanks hum now. Something's growing in the hangar.",
				"FOREMAN OYELARAN: If you're cold and you're stuck out here, find a wreck that's still burning. Stay by it."]},
		{"id": "masts", "kind": "intel", "leg": 4, "title": "Mast Field Recorder", "center": INTEL_MASTS, "reveals": ["hive.seed", "nest.pass"], "text": [
				"TECH WIRTH: The masts are picking up something under the ice to the north-west. A pulse, like a heartbeat.",
				"TECH WIRTH: It's the seed. The one the glaciologists were studying. It's awake, and everything out here answers it.",
				"TECH WIRTH: Something big went past the masts last night, heading for the lake. The ground shook."]},
		{"id": "seed", "kind": "intel", "leg": 3, "title": "Glaciologist's Recorder", "center": INTEL_SEED, "reveals": ["apex.rime", "cache.ship"], "text": [
				"DR. SANTOS: Core sample twelve. The seed is feeding something out on the frozen lake, by the icebreaker.",
				"DR. SANTOS: The crews call it Rime. A bulwark, but grown huge, plated in ice-hard chitin. It shakes the ice when it walks.",
				"DR. SANTOS: Its plates crack under sustained fire. When it slams the ice, jump. And when it starts lobbing, keep moving."]},
		{"id": "ship", "kind": "intel", "leg": 3, "title": "Icebreaker Captain's Log", "center": INTEL_SHIP, "reveals": ["cache.ship"], "text": [
				"CAPT. MOREAU: The Aurora's been frozen in since October. We moved the stores to the hold and the crew to the array.",
				"CAPT. MOREAU: There's a creature out on the ice that won't leave the ship alone. It circles, it slams, the hull rings like a bell.",
				"CAPT. MOREAU: Whoever reads this: the stores are yours. Just don't go out on the ice alone."]},
	]


## Snowcat escorts (campaign/escort.gd): {id, title, road: [Vector3], vehicle,
## hp, speed, ambushes: [{at: metres along the road, from: [Vector3], types}],
## revealed, reveals}. The convoy carries heater cores up the whole first
## stretch, from the glacier's foot to the depot's gate; the ridge run takes
## the second snowcat on from the depot, over the gorge bridge to the lake.
func escorts() -> Array:
	return [
		{"id": "convoy", "leg": 1, "title": "Heater Convoy", "road": CONVOY_ROAD, "vehicle": "snowcat", "reveals": ["hive.ruins", "intel.depot"],
			"ambushes": [
				{"at": 38.0, "from": [Vector3(66, 0, 116), Vector3(30, 0, 124)], "types": ["stalker", "stalker", "trooper", "trooper"]},
				{"at": 104.0, "from": [Vector3(-24, 0, 106), Vector3(-36, 0, 146)], "types": ["trooper", "lancer", "bulwark", "stalker", "stalker"]},
			]},
		{"id": "ridge", "leg": 2, "title": "Ridge Run", "road": RIDGE_ROAD, "vehicle": "snowcat", "reveals": ["intel.seed", "intel.ship"],
			"ambushes": [
				{"at": 44.0, "from": [Vector3(-76, 0, -2), Vector3(-134, 0, 10)], "types": ["stalker", "stalker", "trooper", "lancer"]},
				{"at": 104.0, "from": [Vector3(8, 0, 12), Vector3(-50, 0, -10)], "types": ["trooper", "trooper", "bulwark", "stalker"]},
			]},
	]


## Rime, the siege bulwark, on the frozen lake (campaign/apex.gd,
## campaign/bosses/rime.gd). Hidden until the Glaciologist's Recorder plays.
## Drops the frost key and the Shatter Core.
func apex() -> Dictionary:
	return {"id": "rime", "leg": 3, "title": "Rime, the Siege Bulwark", "center": APEX, "radius": APEX_R, "boss": "rime",
		"yaw": atan2(1.0, 1.0), "unlock": "shatter_core", "cores": 12,
		"scenes": {"start": "rime_breathes"}, "scene_props": {"hill": rime_hill}}


## Spots where the coarse zone navmesh floats over a dip, each with a post to
## walk to (tests/zonetest.gd): the seed's crater,
## and the dip under the east uplink.
func hollows() -> Array:
	return [[SEED_AT + Vector3(5, 0, 5), SEED_AT + Vector3(16, 0, 6)],
		[Vector3(80, 0, -57), UPLINK_E + Vector3(-6, 0, 0)], [Vector3(87, 0, -60), UPLINK_E + Vector3(-5, 0, 2)]]


## Held from the start: the camp at the glacier's foot. It has no pad: the
## dropship lands at the station once that is taken.
func outposts() -> Array:
	return [{"id": "landing", "name": "Glacier's Foot", "at": START + Vector3(-8, 0, -4)}]


# ---------------------------------------------------------------- world events
# Data for campaign/events.gd, blight.gd, hazards.gd and cold.gd.

## Blight pockets (campaign/blight.gd), one per stretch of the climb.
func blight_pockets() -> Array:
	return [
		{"id": "seed", "name": "Seed basin", "hive": "hive.seed", "poly": [Vector2(-200, -200), Vector2(-72, -200),
			Vector2(-72, -72), Vector2(-200, -56)]},
		{"id": "masts", "name": "Mast field", "hive": "hive.masts", "poly": [Vector2(4, -200), Vector2(200, -200),
			Vector2(200, -28), Vector2(110, -40), Vector2(90, -72), Vector2(4, -84)]},
		{"id": "depot", "name": "Fuel depot", "hive": "hive.ruins", "poly": [Vector2(-200, 48), Vector2(-104, 58),
			Vector2(-70, 104), Vector2(-70, 200), Vector2(-200, 200)]},
		{"id": "lake", "name": "Lake road", "hive": "nest.west", "poly": [Vector2(-200, -50), Vector2(100, -34),
			Vector2(110, 60), Vector2(-60, 60), Vector2(-104, 58), Vector2(-200, 48)]},
		{"id": "field", "name": "Glacier's foot", "hive": "pod.field", "poly": [Vector2(-70, 104), Vector2(100, 104),
			Vector2(200, 130), Vector2(200, 200), Vector2(-70, 200)]},
	]


## The cold (campaign/cold.gd): fires, heaters and burning wrecks, [position,
## radius]. Captured outposts are warm too.
func heat_sources() -> Array:
	return heat


## Blizzards (campaign/cold.gd): how often one may blow in and how long it
## lasts. The zone opens in one, which clears as you set out.
func blizzards() -> Dictionary:
	return {"chance": 0.35, "every": 300.0, "length": [90.0, 150.0], "opening": 45.0}
