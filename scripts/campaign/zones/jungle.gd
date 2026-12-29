extends "res://scripts/levels/jungle.gd"
## Campaign zone: the Jungle, a river gorge bent round a rock. Verdant Hold (the
## wave map's bunker courtyard) stands on the rock at y = 0, sixteen metres over
## the water. The river comes in from the east over a fall, splits round the
## rock and leaves west, and cuts the ground round it into two sides:
##
##   north  the canopy side, ten to twenty-four metres up: the west uplink on
##          its cliff, the temple, the big trees, the spring, the relay's mesa,
##          the east uplink over the falls
##   south  the drowned side, a flooded forest at the river's own level: the
##          Brood Mother's basin, the seed pod, and two rocks standing out of it,
##          the landing's long bluff and the shelf the Kestrel hangs from
##
## Ways across: the long rope bridge from the landing, a rope bridge north, one
## east before the falls, a fallen tree north-west; and below them the river bed
## itself, waded, with ledges down from the rock and up both walls, a passage
## behind the falls and one under the temple's roots.
##
## The ground is a heightfield, carved: _survey() rasterises the two sides, the
## rocks (ROCKS), the river, the level places (LEVELS_AT) and the narrow ways
## (CUTS) into coarse fields, and _raw_height() puts them together. Passages are
## cuts with their roof put back on (scripts/environment/overhang.gd).
##
## Objectives (campaign/campaign.gd builds them) go by `leg`: the drowned side
## under the landing, the west and the temple, the east and the wreck, the relay
## and the spring, and last the nest.

const Growth = preload("res://scripts/environment/growth.gd")
const Overhang = preload("res://scripts/environment/overhang.gd")
const Crossings = preload("res://scripts/environment/crossings.gd")
const Cascade = preload("res://scripts/environment/cascade.gd")
const Planting = preload("res://scripts/environment/planting.gd")
const Temple = preload("res://scripts/environment/temple.gd")
const Wreck = preload("res://scripts/environment/kestrel_through.gd")

const ZONE_HALF := 200.0
const ZONE_GRID_HALF := 240

## The river's one level, all round the rock and through the drowned forest.
const RIVER_Y := -16.0
## And the stream's, over the lip of the falls.
const STREAM_Y := 7.0

const HOME := Vector3(0, 0, 0)
const RUINS := Vector3(-120, 14, -112)
## The shelf the Kestrel came down on, and the wreck itself, over its ravine.
const CRASH := Vector3(124, 0, 110)
## The bay lies west to east across the ravine, its cargo door on the shelf.
const WRECK_AT := Vector3(95.6, 1.8, 123.5)
const WRECK_ROLL := 0.05
const LANDING := Vector3(0, 4, 158)
const RELAY := Vector3(128, 24, -122)
## The hive grown through the temple: heart in its court, pods on its floors.
const TEMPLE := Vector3(-120, 14, -122)
const HIVE_HEART := Vector3(-120, 14, -125)
const HIVE_PODS := [Vector3(-104, 19, -114), Vector3(-134, 24, -133), Vector3(-126, 14, -101)]
## The hive grown out of the crashed craft.
const CRASH_HEART := Vector3(132, 0, 100)
const CRASH_PODS := [Vector3(142, 0, 112), Vector3(118, 0, 128), Vector3(113, 0, 97)]
## Alarm spores: a howler that reaches one puts its hive on full alert.
const HIVE_ALARMS := [Vector3(-135, 14, -122), Vector3(-105, 14, -125)]
const CRASH_ALARMS := [Vector3(136, 0, 122), Vector3(122, 0, 98)]
const HOLDOUT_R := 33.0
## Uplink masts, each on a cliff over the river.
const UPLINK_W := Vector3(-134, 13, -8)
const UPLINK_E := Vector3(124, 13, -18)
## Minor sites.
const POD_CREEK := Vector3(46, -14, 102)
const NEST_N := Vector3(-46, 12, -99)
## The nest's two trees, and how high their platforms are.
const NEST_TREES := [Vector3(-52, 12, -90), Vector3(-34, 12, -86)]
const NEST_DECK := 18.4
## Trees with platforms on the way from the landing to the wreck.
const PERCHES := [Vector3(38, 3.2, 117), Vector3(60, 1.4, 125)]
const NEST_E := Vector3(112, 8, 52)
const CACHE_W := Vector3(-177, 4, -14)
const CACHE_NE := Vector3(171, 24, -146)
const INTEL_LZ := Vector3(9, 4, 144)
const INTEL_RUINS := Vector3(-98, 14, -84)
## The third hive, grown over a spring in the north pocket.
const SPRING := Vector3(30, 17, -156)
const SPRING_HEART := Vector3(34, 17, -170)
const SPRING_PODS := [Vector3(48, 17, -148), Vector3(12, 17, -148), Vector3(46, 17, -172)]
const SPRING_ALARMS := [Vector3(18, 17, -162), Vector3(43, 17, -158)]
## More recorders: the Kestrel's flight recorder by the wreck, the relay
## crew's logbook, and a scout's recorder looking down on the spring.
const INTEL_CRASH := Vector3(80, 0, 130)
const INTEL_RELAY := Vector3(118, 24, -94)
const INTEL_SPRING := Vector3(2, 14, -128)
## The apex arena: the Brood Mother's nest, a flat clearing ringed by the
## pillars of an older temple in the south-west basin (campaign/apex.gd).
const APEX := Vector3(-138, 0, 146)
const APEX_R := 26.0
const SeedCrate = preload("res://scripts/cutscene/seed_crate.gd")
var seed_crate: Node3D
## The feet of the pillars still standing round her nest.
var lair_pillars: Array[Vector3] = []

# ---- the ground. Lines are [x, z, floor height, half width].
const CANOPY_SIDE := [[-150, 0, 13, 20], [-136, -44, 13, 24], [-122, -106, 14, 42], [-62, -100, 11.5, 30], [0, -104, 12, 30],
	[62, -100, 14, 30], [126, -118, 16, 37], [132, -62, 15, 26], [130, -16, 13, 24], [134, 26, 8.5, 20], [113, 54, 8, 17]]
## More of it: the spring's pocket, and the rim over the river.
const CANOPY_MORE := [[[0, -104, 12, 24], [28, -154, 17, 30]], [[-100, -8, 10, 18], [-84, -44, 9.5, 24], [-44, -78, 10, 22], [0, -84, 10, 20],
	[44, -78, 10.5, 22], [80, -44, 9, 22], [98, -20, 9, 14]]]
const DROWNED_SIDE := [[80, 66, -14, 18], [98, 88, -13, 16], [62, 104, -14, 26], [44, 142, -12, 30], [0, 100, -14.4, 34], [-46, 100, -14.4, 32], [-54, 146, -12, 34],
	[-98, 122, -12.6, 30], [-138, 146, -10.5, 38], [-150, 98, -13, 24], [-112, 66, -14.4, 26], [-60, 72, -14.4, 26], [0, 76, -14.6, 20], [50, 72, -14.6, 20]]
## Rocks that stand clear of the river side: [height, wall steepness, [x, z, radius] ...].
const ROCKS := [
	[0.0, 2.7, [0, 0, 37], [-27, 20, 18], [27, -20, 18], [0, 34, 15], [-8, 30, 16], [0, -32, 13], [34, 12, 9], [-26, -22, 12]],
	[4.0, 2.4, [0, 190, 19], [2, 176, 18], [0, 160, 17], [1, 144, 15], [-1, 130, 13.5], [0, 118, 11], [0, 108, 8]],
	[0.0, 2.6, [124, 110, 26], [140, 120, 24], [150, 104, 22], [118, 92, 18], [108, 122, 12], [104, 114, 9]],
	[0.0, 2.8, [80, 126, 10.5], [74, 134, 7]],
]
## The river's bed: the arm round the north, the one round the south, the way
## out, and the pools under the rock's two ledges.
const RIVER := [[[86, 14, 0, 9], [73, -22, 0, 8], [42, -56, 0, 9], [0, -64, 0, 9], [-40, -58, 0, 8], [-66, -28, 0, 8], [-74, 6, 0, 10]],
	[[86, 14, 0, 9], [76, 40, 0, 9], [44, 64, 0, 10], [0, 70, 0, 9], [-40, 62, 0, 10], [-64, 38, 0, 9], [-74, 6, 0, 10]],
	[[-74, 6, 0, 10], [-104, 28, 0, 10], [-142, 34, 0, 9], [-176, 22, 0, 9], [-216, 30, 0, 9]],
	[[62, 34, 0, 7], [63, 14, 0, 8.5], [63, -4, 0, 7.5], [70, -18, 0, 7]],
	[[-61, 30, 0, 6], [-62, 10, 0, 7], [-61, -8, 0, 6.5], [-64, -26, 0, 7]]]
const BED_Y := -16.7
const STREAM := [[104, 14], [118, 21], [138, 22], [168, 14], [216, 20]]
## Level places: [centre, floor height, radius, metres it blends into the ground round it].
const LEVELS_AT := [
	[Vector2(0, -2), 0.0, 30.0, 6.0], [Vector2(-27, 21), 0.0, 14.0, 4.0], [Vector2(27, -21), 0.0, 14.0, 4.0], [Vector2(0, 36), 0.0, 12.0, 4.0],
	[Vector2(-120, -114), 14.0, 33.0, 10.0], [Vector2(124, 108), 0.0, 25.0, 6.0], [Vector2(0, 156), 4.0, 15.0, 4.0], [Vector2(0, 128), 4.0, 11.0, 4.0],
	[Vector2(128, -122), 24.0, 36.0, 3.0], [Vector2(-134, -8), 13.0, 11.0, 8.0], [Vector2(124, -18), 13.0, 11.0, 8.0],
	[Vector2(46, 102), -14.0, 8.0, 8.0], [Vector2(-44, -96), 12.0, 12.0, 8.0], [Vector2(112, 53), 8.0, 9.0, 6.0],
	[Vector2(-138, 146), -10.5, 33.0, 9.0], [Vector2(30, -157), 17.0, 20.0, 8.0], [Vector2(80, 127), 0.0, 9.5, 2.0], [Vector2(108, 121), 0.0, 11.0, 2.0], [Vector2(98.5, 114.5), 0.0, 5.5, 2.0],
	[Vector2(0, 106), 4.0, 6.0, 3.0], [Vector2(0, 43), 0.0, 6.0, 3.0], [Vector2(4, -40), 0.0, 6.0, 3.0], [Vector2(7, -87), 10.0, 5.0, 4.0],
	[Vector2(39, -21), 0.0, 6.0, 3.0], [Vector2(83, -44), 9.5, 5.0, 4.0], [Vector2(-32, -23), 0.0, 7.0, 3.0], [Vector2(-93, -32), 11.0, 5.0, 4.0], [Vector2(171, -146), 24.0, 7.0, 3.0],
	[Vector2(99, 125), 0.0, 5.0, 1.5],
]
## Narrow ways: [half width, wall steepness, [x, z, floor height] ...].
const CUTS := [
	# 0 the landing's ramp, down to the drowned forest
	[2.6, 2.2, [8, 134, 4], [20, 132, 1], [28, 120, -4], [29, 106, -9], [34, 94, -13.6], [38, 86, -14.6]],
	# 1 down the rock's west face, and 2 down its east
	[2.3, 2.6, [-33, 24, 0], [-46, 15, -3.2], [-50, 0, -7.4], [-47, -16, -12], [-52, -30, -15.6], [-58, -38, -16.2]],
	[2.3, 2.6, [32, 14, 0], [44, 16, -3], [51, 5, -7], [52, -9, -11.5], [58, -22, -15.6], [66, -28, -16.2]],
	# 3 under the temple's roots: the gorge up to its south-east corner
	[3.0, 3.2, [-62, -44, -15.8], [-74, -52, -11], [-86, -60, -4.5], [-94, -70, 3], [-98, -82, 10], [-99, -94, 14]],
	# 4 behind the falls: the pool's south shore up to the east uplink's side
	[3.0, 3.4, [84, 38, -15.8], [94, 34, -13.4], [102, 26, -12], [105, 14, -11.6], [105, 0, -7.4], [101, -14, -2], [97, -28, 4], [100, -42, 9.6], [110, -48, 13.4]],
	# 5 up the outlet's north wall to the west uplink, by a shelf with a cache
	[2.6, 2.4, [-128, 28, -15.6], [-144, 18, -11], [-160, 9, -4.5], [-172, -6, 2.6], [-174, -20, 5.4], [-164, -32, 10], [-150, -34, 13]],
	# 6 the drowned forest up to the shelf the wreck hangs from, and 7 round to the hive
	[2.6, 2.2, [52, 142, -11.8], [62, 150, -8], [74, 150, -3.6], [79, 140, 0]],
	[3.2, 2.2, [92, 76, -13], [98, 68, -9.5], [104, 72, -6], [110, 80, -1.5], [116, 88, 0]],
	# 8 from the hive up to the nest over the stream
	[3.0, 2.2, [130, 86, 0], [134, 74, 2.8], [128, 64, 6], [118, 58, 8]],
	# 9, 10 up to the relay's mesa, from the south and the west
	[3.2, 2.2, [138, -62, 15], [120, -68, 17.4], [104, -76, 20.6], [102, -92, 24]],
	[3.2, 2.2, [66, -112, 14.4], [80, -124, 18], [94, -128, 23], [100, -128, 24]],
	# out to the relay's cache
	[2.8, 2.2, [156, -136, 24], [171, -146, 24]],
	# the ravine under the wreck
	[2.7, 7.0, [86, 96, -13], [86, 112, -11.6], [91.5, 124, -11], [88, 141, -11.4], [72, 162, -11.6], [54, 158, -11.8]],
]
## Chambers on the cuts: [centre, floor height, radius].
const CHAMBERS := [[Vector2(100, 15), -11.8, 5.5], [Vector2(-177, -14), 4.4, 6.0], [Vector2(-88, -62), -3.4, 5.0]]
## Passages: the cut whose roof goes back on, where, and the ceiling over its floor.
const ROOFS := [[Rect2(-100, -86, 34, 44), 5.6, 31], [Rect2(95, -30, 24, 66), 6.4, 47]]
## The mountain where nothing is carved: heights by z.
const SHOULDER := [[-240, 58], [-170, 50], [-100, 40], [-20, 34], [40, 24], [120, 18], [240, 26]]

## The trodden paths.
const TRAILS := [
	[Vector2(0, 178), Vector2(0, 106)], [Vector2(0, 50), Vector2(0, 8)], [Vector2(0, -8), Vector2(4, -46)], [Vector2(8, -84), Vector2(2, -108)],
	[Vector2(8, 134), Vector2(20, 132), Vector2(28, 120), Vector2(29, 106), Vector2(34, 94), Vector2(46, 102)],
	[Vector2(-20, 24), Vector2(-33, 24), Vector2(-46, 15), Vector2(-50, 0), Vector2(-47, -16), Vector2(-52, -30)],
	[Vector2(20, 12), Vector2(32, 14), Vector2(44, 16), Vector2(51, 5), Vector2(52, -9), Vector2(58, -22)],
	[Vector2(-20, -16), Vector2(-34, -24)], [Vector2(-80, -58), Vector2(-104, -84), Vector2(-118, -96)], [Vector2(-80, -58), Vector2(-106, -34), Vector2(-134, -8)],
	[Vector2(2, -108), Vector2(-44, -96), Vector2(-90, -100), Vector2(-118, -96)], [Vector2(2, -108), Vector2(12, -132), Vector2(28, -150)],
	[Vector2(2, -108), Vector2(66, -112), Vector2(80, -124), Vector2(98, -128)],
	[Vector2(44, 0), Vector2(20, 2)], [Vector2(88, -14), Vector2(110, -26), Vector2(124, -18)], [Vector2(124, -18), Vector2(138, -62), Vector2(120, -68), Vector2(104, -76), Vector2(102, -92)],
	[Vector2(124, -18), Vector2(134, 22), Vector2(118, 56), Vector2(128, 64), Vector2(134, 74), Vector2(130, 86), Vector2(124, 100)],
	[Vector2(46, 102), Vector2(76, 88), Vector2(92, 76), Vector2(98, 68), Vector2(110, 80), Vector2(118, 90)],
	[Vector2(46, 102), Vector2(52, 142), Vector2(62, 150), Vector2(74, 150), Vector2(80, 130)],
	[Vector2(34, 94), Vector2(0, 88), Vector2(-60, 100), Vector2(-88, 134), Vector2(-114, 138)],
	[Vector2(-60, 100), Vector2(-104, 66), Vector2(-126, 30), Vector2(-144, 18), Vector2(-160, 9), Vector2(-172, -6), Vector2(-164, -32), Vector2(-150, -34), Vector2(-134, -8)],
]

## How far behind the edge a border tree still casts a shadow anyone sees.
const BACK_ROW := 6.0
const CELL := 2        # metres per cell of the ground's fields

## What campaign_map.gd shades over, and its outline: metres past the foot of
## the walls, on a 4 m grid.
var relief_range := Vector2(-18, 44)
var beyond := PackedFloat32Array()
var _up := PackedFloat32Array()         # how high the ground may climb here from any floor
var _down := PackedFloat32Array()       # how far down it has fallen from the canopy side
var _rock := PackedFloat32Array()       # and from the rocks
var _out := PackedFloat32Array()        # metres outside every floor
var _bed_d := PackedFloat32Array()      # metres from the river's bed
var _stream_d := PackedFloat32Array()
var _site_y := PackedFloat32Array()
var _site_w := PackedFloat32Array()
var _cut_d := PackedFloat32Array()
var _cut_y := PackedFloat32Array()
var _cut_k := PackedFloat32Array()
var _trail_d := PackedFloat32Array()    # per metre, to the trodden paths
var _n := 0
var _segments: Array = []
var _scatter := false                   # vegetation is being placed: keep it off the cliffs
var crossings: Crossings
## Where the great trees stand, for the smaller ones to keep away from.
var great_trees: Array = []
var _roofs: Array = []                  # the passages' overhangs


func _init() -> void:
	half = ZONE_HALF
	grid_half = ZONE_GRID_HALF
	chunk_size = 64.0
	nav_y = Vector2(-19.0, 44.0)
	grass_scale = 0.5
	player_spawn = Vector3(0, 0.5, 10)


func _layout() -> void:
	site.water_y = RIVER_Y
	if Shaders.use_hd:
		site.finish = preload("res://scripts/environment/gorge.gdshaderinc")
		# loose rock of the same stone as the walls
		kit_mat_override["rock"] = Shaders.hd_structure_material("mossy_rock", 0.42, Color(0.66, 0.66, 0.58), 0.7, 1.0, 0.0, 0.3, 1.0, cover_color)
	_define_zones()
	_terrain()
	_passages()
	_bounds()
	_bunker()
	_towers()
	_courtyard_cover()
	_barrels()
	_landing_pad()
	_crossings()
	_temple()
	_wreck()
	_uplink_masts()
	_objective_sites()
	_plantings()
	_relay_yard()
	_apex_arena()
	_river()
	_occupy(Vector2(41, 6), Vector2(5, 5))   # the lookout over the falls
	_scatter = true
	_forest()
	_hanging_green()
	_rocks()
	_lair_trees()   # after the rest: a tree more moves every rock placed later
	_grass()
	_ferns()


func _trail_segments() -> Array:
	return _segments


# ---------------------------------------------------------------- the ground

func _define_zones() -> void:
	_segments.clear()
	for t: Array in TRAILS:
		for i in t.size() - 1:
			_segments.append([t[i], t[i + 1]])
	for p in [Vector3(0, 4, 182), Vector3(-138, 13, -50), Vector3(62, 14, -100), Vector3(142, 9, 32)]:
		spawn_points.append(p)
	# the south arm, west to east: what the banks' reeds and shallows follow
	creek_pts = [Vector2(-74, 6), Vector2(-64, 38), Vector2(-40, 62), Vector2(0, 70), Vector2(44, 64), Vector2(76, 40), Vector2(86, 14)]
	hnoise.seed = 99
	hnoise.frequency = 0.012
	hnoise.fractal_octaves = 4
	hnoise2.seed = 7
	hnoise2.frequency = 0.12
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


static func _climb(d: float) -> float:
	return maxf(d, 0.0) * 2.5 + maxf(d - 20.0, 0.0) * 6.0


func _field(v: float) -> PackedFloat32Array:
	var f := PackedFloat32Array()
	f.resize(_n * _n)
	f.fill(v)
	return f


## Calls `put` with (index, metres outside the circle) for every cell within `reach` of it.
func _around(c: Vector2, r: float, reach: float, put: Callable) -> void:
	var w := r + reach
	for iz in range(maxi(ceili((c.y - w + grid_half) / CELL), 0), mini(floori((c.y + w + grid_half) / CELL), _n - 1) + 1):
		var dz := iz * CELL - grid_half - c.y
		for ix in range(maxi(ceili((c.x - w + grid_half) / CELL), 0), mini(floori((c.x + w + grid_half) / CELL), _n - 1) + 1):
			var dx := ix * CELL - grid_half - c.x
			var d := sqrt(dx * dx + dz * dz) - r
			if d <= reach:
				put.call(iz * _n + ix, d)


## Floor height and distance outside it, of one side of the river.
func _side(lines: Array) -> Array:
	var y := _field(0.0)
	var w := _field(0.0)
	var dist := _field(99.0)
	for line: Array in lines:
		var c := _curve(line)
		for i in range(0, c.size(), 2):
			var s: Array = c[i]
			var fy: float = s[2]
			_around(Vector2(s[0], s[1]), s[3], 34.0, func(k: int, d: float) -> void:
				var wt := exp(-0.22 * (d + 40.0))
				y[k] += wt * fy
				w[k] += wt
				if d < dist[k]:
					dist[k] = d)
	for k in _n * _n:
		if w[k] > 0.0:
			y[k] /= w[k]
	return [y, dist]


func _survey() -> void:
	_n = grid_half * 2 / CELL + 1
	var high := _side([CANOPY_SIDE] + CANOPY_MORE)
	var low := _side([DROWNED_SIDE])
	var hy: PackedFloat32Array = high[0]
	var hd: PackedFloat32Array = high[1]
	var ly: PackedFloat32Array = low[0]
	var ld: PackedFloat32Array = low[1]
	_up = _field(999.0)
	_down = _field(-99.0)
	_rock = _field(-99.0)
	_out = _field(99.0)
	for k in _n * _n:
		if hd[k] < 90.0:
			_up[k] = hy[k] + _climb(hd[k])
			_down[k] = hy[k] - maxf(hd[k], 0.0) * 2.8
		if ld[k] < 90.0:
			_up[k] = minf(_up[k], ly[k] + _climb(ld[k]))
			_down[k] = maxf(_down[k], ly[k] - maxf(ld[k], 0.0) * 2.8)
		_out[k] = minf(hd[k], ld[k])
	for r: Array in ROCKS:
		var top: float = r[0]
		var steep: float = r[1]
		var home: bool = r == ROCKS[0]
		for i in range(2, r.size()):
			_around(Vector2(r[i][0], r[i][1]), r[i][2], 26.0, func(k: int, d: float) -> void:
				_rock[k] = maxf(_rock[k], top - maxf(d, 0.0) * steep)
				# round the outpost's rock nothing stands as high as its ledges
				_up[k] = minf(_up[k], top + _climb(d) if not home else (top if d < 1.0 else BED_Y + 0.9))
				_out[k] = minf(_out[k], d))
	_bed_d = _field(99.0)
	for line: Array in RIVER:
		for s: Array in _curve(line):
			_around(Vector2(s[0], s[1]), s[3], 30.0, func(k: int, d: float) -> void:
				_bed_d[k] = minf(_bed_d[k], d)
				_out[k] = minf(_out[k], d))
	_stream_d = _field(99.0)
	for s: Array in _curve(STREAM):
		_around(Vector2(s[0], s[1]), 0.0, 24.0, func(k: int, d: float) -> void:
			_stream_d[k] = minf(_stream_d[k], d))
	_site_y = _field(0.0)
	_site_w = _field(0.0)
	for l: Array in LEVELS_AT:
		var ly0: float = l[1]
		var soft: float = l[3]
		_around(l[0], l[2], soft, func(k: int, d: float) -> void:
			var w := 1.0 - smoothstep(0.0, soft, d)
			if w > _site_w[k]:
				_site_w[k] = w
				_site_y[k] = ly0)
	_cut_d = _field(60.0)
	_cut_y = _field(0.0)
	_cut_k = _field(2.5)
	var weight := _field(0.0)
	var stamp := func(c: Vector2, y: float, w: float, steep: float) -> void:
		_around(c, w, 16.0, func(k: int, d: float) -> void:
			var wt := exp(-0.7 * (d + 10.0))
			_cut_y[k] += wt * y
			weight[k] += wt
			if d < _cut_d[k]:
				_cut_d[k] = d
				_cut_k[k] = steep)
	for cut: Array in CUTS:
		for s: Array in _curve(cut.slice(2)):
			stamp.call(Vector2(s[0], s[1]), s[2], cut[0], cut[1])
	for ch: Array in CHAMBERS:
		stamp.call(ch[0], ch[1], ch[2], 3.2)
	for k in _n * _n:
		if weight[k] > 0.0:
			_cut_y[k] /= weight[k]
	# the map's outline
	@warning_ignore("integer_division")
	var bn := grid_half * 2 / 4 + 1
	beyond.resize(bn * bn)
	for iz in bn:
		for ix in bn:
			var k := iz * 2 * _n + ix * 2
			beyond[iz * bn + ix] = minf(_out[k], _cut_d[k])
	var n := grid_half * 2 + 1
	_trail_d.resize(n * n)
	_trail_d.fill(99.0)
	for t: Array in _segments:
		var a: Vector2 = t[0]
		var b: Vector2 = t[1]
		for iz in range(int(minf(a.y, b.y)) - 5 + grid_half, int(maxf(a.y, b.y)) + 6 + grid_half):
			for ix in range(int(minf(a.x, b.x)) - 5 + grid_half, int(maxf(a.x, b.x)) + 6 + grid_half):
				_trail_d[iz * n + ix] = minf(_trail_d[iz * n + ix], _seg_dist(Vector2(ix - grid_half, iz - grid_half), a, b))


## Bilinear sample of one of the fields.
func _at(f: PackedFloat32Array, x: float, z: float) -> float:
	var fx := clampf((x + grid_half) / CELL, 0.0, _n - 1.001)
	var fz := clampf((z + grid_half) / CELL, 0.0, _n - 1.001)
	var ix := int(fx)
	var iz := int(fz)
	var i := iz * _n + ix
	return lerpf(lerpf(f[i], f[i + 1], fx - ix), lerpf(f[i + _n], f[i + _n + 1], fx - ix), fz - iz)


## Metres past the foot of the nearest wall (negative on any floor).
func wall_dist(x: float, z: float) -> float:
	return minf(_at(_out, x, z), _at(_cut_d, x, z))


## The ground before the narrow ways were cut through it: what lies over the
## passages.
func land_at(x: float, z: float) -> float:
	# the rock's faces: ribs and bays, not the fields' round edges
	var warp := hnoise2.get_noise_2d(x * 0.55, z * 0.55)
	var wx := x + warp * 4.0 + hnoise2.get_noise_2d(x * 1.9 + 60.0, z * 1.9) * 1.7
	var wz := z + hnoise2.get_noise_2d(x * 0.55 + 300.0, z * 0.55) * 4.0 + hnoise2.get_noise_2d(x * 1.9, z * 1.9 + 60.0) * 1.7
	var broad := hnoise.get_noise_2d(x, z)
	var m := 0.0
	for i in SHOULDER.size() - 1:
		if z <= SHOULDER[i + 1][0]:
			m = lerpf(SHOULDER[i][1], SHOULDER[i + 1][1], clampf((z - SHOULDER[i][0]) / (SHOULDER[i + 1][0] - SHOULDER[i][0]), 0.0, 1.0))
			break
	m += broad * 22.0 + warp * 5.0
	var h := maxf(_at(_down, wx, wz), minf(_at(_up, wx, wz), m))
	# the floors roll; the drowned one dips under the river here and there
	var low := 1.0 - smoothstep(-9.0, -3.0, h)
	h += (hnoise.get_noise_2d(x * 3.0 + 50.0, z * 3.0) * lerpf(2.2, 3.4, low) + hnoise2.get_noise_2d(x, z) * 0.22)
	var bed := _at(_bed_d, wx, wz)
	if bed < 24.0:
		# sheer on the canopy side and at the falls, a beach on the drowned one
		var steep := lerpf(3.0, 0.34, smoothstep(30.0, 52.0, z) * (1.0 - smoothstep(70.0, 84.0, x)) * smoothstep(-100.0, -84.0, x))
		if x < -84.0 and z > 24.0:
			steep = lerpf(3.0, 0.4, smoothstep(26.0, 44.0, z))
		if x > 84.0 and absf(z - 14.0) < 16.0:
			steep = 6.5
		var bar := hnoise2.get_noise_2d(x * 0.8 + 90.0, z * 0.8)
		h = minf(h, BED_Y + bar * 0.75 + maxf(bed, 0.0) * steep)
	var brook := _at(_stream_d, x, z)
	if brook < 20.0 and x > 90.0:
		h = minf(h, STREAM_Y - 0.55 + maxf(brook - 3.0, 0.0) * 0.4)
	h = maxf(h, _at(_rock, wx, wz))
	var site_w := _at(_site_w, x, z)
	return lerpf(h, _at(_site_y, x, z), site_w) if site_w > 0.0 else h


func _raw_height(x: float, z: float) -> Array:
	var h := land_at(x, z)
	var cd := _at(_cut_d, x, z)
	if cd < 15.0:
		var cy := _at(_cut_y, x, z)
		h = minf(h, cy + maxf(cd, 0.0) * (_at(_cut_k, x, z) + hnoise2.get_noise_2d(x * 1.6, z * 1.6)))
		if cd < 12.0:   # and banked up where the ground falls away beside them
			h = maxf(h, cy - maxf(cd + 0.4, 0.0) * 1.7)
	var wet := 1.0 - smoothstep(RIVER_Y - 0.1, RIVER_Y + 0.75, h)
	var brook := _at(_stream_d, x, z)
	if x > 96.0:
		wet = maxf(wet, (1.0 - smoothstep(4.0, 7.0, brook)) * (1.0 - smoothstep(STREAM_Y, STREAM_Y + 1.0, h)) * smoothstep(STREAM_Y - 3.0, STREAM_Y - 1.0, h))
	var i := (int(z) + grid_half) * (grid_half * 2 + 1) + int(x) + grid_half
	var path := (1.0 - smoothstep(1.2, 3.4, _trail_d[i])) * 0.9
	var p := Vector2(x, z)
	path = maxf(path, (1.0 - smoothstep(10.0, 19.0, p.distance_to(Vector2(0, 4)))) * 0.7)
	path = maxf(path, (1.0 - smoothstep(15.0, 24.0, p.distance_to(Vector2(RUINS.x, RUINS.z)))) * 0.6)
	path = maxf(path, (1.0 - smoothstep(8.0, 15.0, p.distance_to(Vector2(CRASH.x, CRASH.z)))) * 0.75)
	path = maxf(path, (1.0 - smoothstep(9.0, 14.0, p.distance_to(Vector2(LANDING.x, LANDING.z)))) * 0.7)
	if cd < 2.5:   # no turf where the sun never comes
		for r: Array in ROOFS:
			if (r[0] as Rect2).has_point(p):
				path = 1.0
	path *= 0.75 + 0.5 * (hnoise2.get_noise_2d(x * 2.0, z * 2.0) * 0.5 + 0.5)
	# nothing grows where she drags herself about
	var lair := p.distance_to(Vector2(APEX.x, APEX.z)) + 5.0 * hnoise2.get_noise_2d(x * 0.9 + 40.0, z * 0.9)
	path = maxf(path, 1.0 - smoothstep(14.0, 23.0, lair))
	return [h, clampf(path, 0.0, 1.0), clampf(wet, 0.0, 1.0)]


## Fill the hollows in the rock to the level they would spill at. You can drop
## off a ledge into any of them, so from every place on the rock the way must
## lead down, never up, to ground you can walk back to the landing on.
func _settle_terrain() -> bool:
	const FINE := 4.0     # buckets per metre of height
	const LOWEST := -24.0
	var n := grid_half * 2 + 1
	var lips: Array[PackedInt32Array] = []
	lips.resize(int(260 * FINE))
	var done := PackedByteArray()
	done.resize(n * n)
	# the ground you can walk from the landing, there and back
	var first := (int(LANDING.z) + grid_half) * n + int(LANDING.x) + grid_half
	var walk := PackedInt32Array([first])
	done[first] = 1
	while not walk.is_empty():
		var i := walk[-1]
		walk.remove_at(walk.size() - 1)
		lips[clampi(int((heights[i] - LOWEST) * FINE), 0, lips.size() - 1)].append(i)
		var x := i % n
		for j: int in [i - 1 if x > 0 else -1, i + 1 if x < n - 1 else -1, i - n, i + n]:
			if j >= 0 and j < n * n and done[j] == 0 and absf(heights[j] - heights[i]) < 0.8:
				done[j] = 1
				walk.append(j)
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
			var b := clampi(int((heights[j] - LOWEST) * FINE), 0, lips.size() - 1)
			lips[b].append(j)
			low = mini(low, b)
	return changed


## The level's edge, as tall as the canopy side.
func _bounds() -> void:
	for s in [-1.0, 1.0]:
		for along in [Vector3(2, 160, half * 2 + 4), Vector3(half * 2 + 4, 160, 2)]:
			var wall := StaticBody3D.new()
			var cs := CollisionShape3D.new()
			var sh := BoxShape3D.new()
			sh.size = along
			cs.shape = sh
			wall.add_child(cs)
			wall.position = Vector3(s * (half + 1.0), 40, 0) if along.x < 3.0 else Vector3(0, 40, s * (half + 1.0))
			nav_region.add_child(wall)


## Vegetation keeps to ground it could root in: no cliffs, nothing on a
## passage's floor for want of the roof over it.
func _is_free(p: Vector2, margin := 0.0) -> bool:
	if _scatter:
		if _slope(p) > 0.95 or over_passage(p, 1.0) or _at(_cut_d, p.x, p.y) < minf(margin, 1.0) * 0.8 - 0.4:
			return false
		if margin >= 2.0 and _screens_view(p):   # rocks and trees
			return false
	return super(p, margin)


## Rise over run, across two metres.
func _slope(p: Vector2) -> float:
	return Vector2(height_at(p.x + 1.0, p.y) - height_at(p.x - 1.0, p.y), height_at(p.x, p.y + 1.0) - height_at(p.x, p.y - 1.0)).length() * 0.5


## The roofs over the passages: the cuts' lost ground, put back as rock.
func _passages() -> void:
	for r: Array in ROOFS:
		var o := Overhang.new()
		o.build(self, r[0], r[1], r[2])
		_roofs.append(o)


## Whether `p` is on the ground over a passage, where height_at() is its floor.
func over_passage(p: Vector2, margin := 0.0) -> bool:
	for o in _roofs:
		if o.covers(p, margin):
			return true
	return false


## Named places every enemy size must be able to walk between
## (tests/zonetest.gd), and where --at=<name> can start the player.
func pois() -> Dictionary:
	var d := {"landing": LANDING, "home": player_spawn, "ruins": Vector3(-120, 14, -96), "crash": CRASH + Vector3(0, 0, 4),
		"relay": RELAY, "hive heart": HIVE_HEART + Vector3(0, 0, 5), "hive approach": Vector3(-92, 14, -98),
		"holdout": RELAY + Vector3(0, 0, 4), "crash heart": CRASH_HEART + Vector3(-4, 0, 0), "uplink west": UPLINK_W + Vector3(0, 0, 4),
		"uplink east": UPLINK_E + Vector3(0, 0, 4), "creek pod": POD_CREEK + Vector3(0, 0, 4), "north nest": NEST_N,
		"east nest": NEST_E, "west cache": CACHE_W + Vector3(2.4, 0, 0), "relay cache": CACHE_NE + Vector3(-2, 0, 2),
		"lz recorder": INTEL_LZ + Vector3(0, 0, 2), "ruins recorder": INTEL_RUINS + Vector3(0, 0, -2),
		"apex": APEX + Vector3(8, -10.5, 8), "apex approach": APEX + Vector3(50, -12, -16),
		"spring": SPRING + Vector3(0, 0, 14), "spring heart": SPRING_HEART + Vector3(0, 0, 4),
		"crash recorder": INTEL_CRASH + Vector3(0, 0, -2), "relay recorder": INTEL_RELAY + Vector3(0, 0, -2),
		"spring recorder": INTEL_SPRING + Vector3(0, 0, 2),
		# up, down and across
		"landing bridge": Vector3(0, 1, 74), "north bridge": Vector3(5.5, 5, -63), "east bridge": Vector3(61, 4.5, -32),
		"fallen tree": Vector3(-61, 5.2, -27), "wreck": WRECK_AT + Vector3(0, -1.7, 0), "wreck shelf": Vector3(80, 0, 128), "ravine": Vector3(90.5, -11, 122),
		"falls passage": Vector3(104.6, -11, 14), "root passage": Vector3(-86, -4, -60), "river west": Vector3(-66, -16, -28), "river south": Vector3(0, -16, 68),
		"temple gallery": TEMPLE + Vector3(15, 5, 6), "temple tower": TEMPLE + Vector3(-12, 10, -10), "outlet": Vector3(-126, -16, 32)}
	# howlers run to the alarm spores
	for i in HIVE_ALARMS.size():
		d["ruins alarm %d" % i] = HIVE_ALARMS[i] + Vector3(0, 0, 1.5)
	for i in CRASH_ALARMS.size():
		d["crash alarm %d" % i] = CRASH_ALARMS[i] + Vector3(0, 0, 1.5)
	for i in SPRING_ALARMS.size():
		d["spring alarm %d" % i] = SPRING_ALARMS[i] + Vector3(0, 0, 1.5)
	return d


## A point of the above as main.gd starts the player at one: over the ground.
func above_ground(p: Vector3) -> Vector3:
	return Vector3(p.x, maxf(p.y - height_at(p.x, p.z), 0.0), p.z)


## Places only the smaller enemies' navmesh reaches.
func small_pois() -> Dictionary:
	return {"nest platform": Vector3(-49, NEST_DECK, -87), "nest lookout": Vector3(-31, NEST_DECK, -83), "perch": PERCHES[0] + Vector3(0, 0, -3), "far perch": PERCHES[1] + Vector3(0, 0, 3)}


## Ways across and through that nobody should have to go round:
## [name, from, to, the longest its path may be, for a bulwark too] (tests/zonetest.gd).
func ways() -> Array:
	return [["through the wreck", Vector3(82, 0, 126), Vector3(106, 0, 122), 32.0, true],
		["behind the falls", Vector3(88, -14.8, 36), Vector3(101, 9.6, -42), 100.0, true],
		["under the temple's roots", Vector3(-62, -15.8, -44), Vector3(-99, 14, -94), 80.0, true],
		["over the fallen tree", Vector3(-88, 10.4, -36), Vector3(-34, 0, -22), 75.0, false],
		["over the landing's bridge", Vector3(0, 4, 112), Vector3(0, 0, 40), 80.0, true],
		["over the north bridge", Vector3(7, 10, -87), Vector3(4, 0, -40), 56.0, true],
		["over the east bridge", Vector3(83, 9.5, -44), Vector3(39, 0, -21), 60.0, true],
		["through the drowned trees' tops", Vector3(8, 4, 119), Vector3(76, 0, 128), 90.0, false]]


# ---------------------------------------------------------------- crossings

func _crossings() -> void:
	crossings = Crossings.new(self)
	crossings.rope_bridge(Vector3(0, 4.03, 100.2), Vector3(0, 0.03, 46.6), 4.6, 2.2)
	crossings.rope_bridge(Vector3(4, 0.03, -42.6), Vector3(6.8, 10.03, -81.0), 4.6, 1.2)
	crossings.rope_bridge(Vector3(42, 0.03, -22.5), Vector3(78.4, 9.53, -41.6), 4.6, 1.4)
	crossings.fallen_tree(Vector3(-87, 10.3, -30.4), Vector3(-35.5, 0.05, -23.4), 2.25)
	# the lancers' trees over the north rim, a ramp up to the first
	for i in 2:
		var t: Vector3 = NEST_TREES[i]
		crossings.great_tree(Vector3(t.x, height_at(t.x, t.z), t.z), 27.0 - i * 3.0, 11 + i * 6)
		crossings.tree_platform(Vector3(t.x, NEST_DECK, t.z), 9.0, [[0, 2], [2]][i])
	var a: Vector3 = NEST_TREES[0]
	var b: Vector3 = NEST_TREES[1]
	crossings.plank_way(Vector3(a.x + 4.4, NEST_DECK, a.z + 1.6), Vector3(b.x - 4.4, NEST_DECK, b.z - 1.6), 2.6)
	crossings.plank_way(Vector3(-72.5, height_at(-72.5, -92) + 0.05, -92), Vector3(a.x - 4.4, NEST_DECK, a.z), 3.0)
	# from the landing to the wreck through the tops of the drowned trees
	for i in 2:
		var t: Vector3 = PERCHES[i]
		crossings.great_tree(Vector3(t.x, height_at(t.x, t.z), t.z), 30.0 - i * 3.0, 29 + i * 5)
		crossings.tree_platform(t, 8.4, [0, 2])
	crossings.rope_bridge(Vector3(9.4, 4.03, 119), PERCHES[0] + Vector3(-4.2, 0, 0), 3.2, 0.9)
	crossings.rope_bridge(PERCHES[0] + Vector3(4.2, 0, 2.0), PERCHES[1] + Vector3(-4.2, 0, -2.0), 3.2, 0.7)
	crossings.plank_way(PERCHES[1] + Vector3(3.9, 0, 0.6), Vector3(72.6, 0.03, 128), 3.2)
	# and the rest of the old growth, where it frames the way
	for q: Array in [[Vector2(-92, -52), 30.0, 3], [Vector2(26, -112), 28.0, 8], [Vector2(98, -64), 27.0, 14], [Vector2(-70, 116), 29.0, 21],
			[Vector2(-20, 118), 27.0, 33], [Vector2(-104, 92), 28.0, 45], [Vector2(150, 40), 24.0, 52]]:
		var c: Vector2 = q[0]
		crossings.great_tree(Vector3(c.x, height_at(c.x, c.y), c.y), q[1], q[2])
	# roots through the passage under the temple, off its ceiling and down its walls
	var line := _curve((CUTS[3] as Array).slice(2))
	crossings.vault_roots(line.slice(int(line.size() * 0.16), int(line.size() * 0.72)), CUTS[3][0], ROOFS[0][1], 313)
	var wet := _curve((CUTS[4] as Array).slice(2))
	crossings.vault_roots(wet.slice(int(wet.size() * 0.2), int(wet.size() * 0.3)), CUTS[4][0], ROOFS[1][1], 77)
	for t: float in [0.3, 0.55]:
		var s: Array = line[int(t * (line.size() - 1))]
		_glow(Vector3(s[0], float(s[2]) + 2.6, s[1]), Color(0.45, 1.0, 0.7), 0.8, 9.0)
	_glow(Vector3(104, -8.4, 4), Color(0.6, 0.85, 1.0), 0.9, 12.0)


## Light with no lamp in it: what gets down a passage.
func _glow(pos: Vector3, color: Color, energy: float, reach: float) -> void:
	_light(pos, color, energy, reach)
	deco.get_child(-1).free()


func _temple() -> void:
	Temple.new().build(self, TEMPLE)


## The Kestrel, broken across the ravine between the shelf and the hive.
func _wreck() -> void:
	var tilt := Basis(Vector3.RIGHT, WRECK_ROLL)
	var hull := Transform3D(tilt * Basis(Vector3.UP, PI * 0.5), WRECK_AT)
	var nose := Transform3D(Basis.from_euler(Vector3(-0.35, 2.2, 0.5)), Vector3(80.5, height_at(80.5, 106) + 1.1, 106))
	var sail := Transform3D(Basis.from_euler(Vector3(0.12, 0.7, 0.3)), Vector3(111.5, 1.2, 131))
	var pod := Transform3D(Basis.from_euler(Vector3(PI / 2, 1.1, 0.1)), Vector3(77, 1.0, 119.6))
	Wreck.new().across(self, hull, nose, sail, pod)
	_deck(Vector3(WRECK_AT.x, 0.09, WRECK_AT.z), Vector2(13.0, 5.0))
	# her floor plates, slid out of the torn end onto the shelf
	for i in 3:
		var long: float = [5.0, 5.7, 4.6][i]
		_box(Vector3(long, 0.14, 1.52), Vector3(90.6 - long * 0.5, 0.05, WRECK_AT.z + (i - 1) * 1.56), mats.metal_dark, Vector3(0, [0.02, -0.015, 0.03][i], 0.012))
	_occupy(Vector2(WRECK_AT.x, WRECK_AT.z), Vector2(10.5, 5.0))
	_occupy(Vector2(101, 114.5), Vector2(8, 5))   # the outpost's forecourt, before her flank
	_occupy(Vector2(111.5, 131), Vector2(5, 4))
	_occupy(Vector2(77, 119.6), Vector2(2.5, 2.5))
	site.soil.set_shader_parameter("impact", Vector4(105, 123, 1, 0)) if ground_pass else null
	_light(WRECK_AT + Vector3(-1.5, 1.2, 0.8), Color(1.0, 0.32, 0.2), 1.1, 8.0)
	_light(WRECK_AT + Vector3(4.0, 1.2, -0.6), Color(0.7, 1.0, 0.45), 0.9, 7.0)
	_ammo_cache("alien", Vector3(104.5, height_at(104.5, 108), 108))
	_wreck_fire(Vector3(80.5, height_at(80.5, 106) + 2.6, 106))
	# what fell out of her
	for q: Array in [[Vector3(106, 0, 129), 0.4], [Vector3(116, 0, 117), 1.2], [Vector3(121, 0, 102), 2.3], [Vector3(130, 0, 116), 0.9], [Vector3(140, 0, 104), 0.2], [Vector3(84, 0, 134), 1.8]]:
		var c: Vector3 = q[0]
		_box(Vector3(2.0, 1.25, 1.1), Vector3(c.x, height_at(c.x, c.z) + 0.55, c.z), mats.crate if int(c.x) % 2 else mats.metal_dark, Vector3(0.05, q[1], 0.07))
		_occupy(Vector2(c.x, c.z), Vector2(1.6, 1.6))


# ---------------------------------------------------------------- the river

func _river() -> void:
	var w := Cascade.new(self)
	surfaces.water(Rect2(-grid_half, -grid_half, grid_half * 2.0, grid_half * 2.0), RIVER_Y)
	w.sheet(Rect2i(-grid_half + 1, -90, grid_half * 2 - 30, 272), RIVER_Y, func(x: int, z: int) -> bool: return wall_dist(x, z) < 4.0)
	w.sheet(Rect2i(96, -8, 142, 60), STREAM_Y, func(x: int, z: int) -> bool: return _at(_stream_d, x, z) < 12.0, land_at)
	w.fall(Vector3(97.4, STREAM_Y - 0.12, 7.6), Vector3(97.4, STREAM_Y - 0.12, 20.4), Vector3(-1, 0, 0), RIVER_Y)
	_shore()


## Boulders in the bed and at the walls' feet, and reeds along the shallows.
func _shore() -> void:
	var br := RandomNumberGenerator.new()
	br.seed = 8821
	for i in 150:
		var line: Array = RIVER[i % 3]
		var s: Array = line[br.randi_range(0, line.size() - 1)]
		var p := Vector2(s[0], s[1]) + Vector2(br.randf_range(-24, 24), br.randf_range(-24, 24))
		var d := _at(_bed_d, p.x, p.y)
		if d > 3.0 or absf(p.x) > half - 4.0 or _at(_cut_d, p.x, p.y) < 3.0 or not _is_free(p, 2.0):
			continue
		if _slope(p) > 0.7:
			continue
		var big := br.randf_range(0.5, 1.5) if d < -2.0 else br.randf_range(1.0, 2.8)
		var y := height_at(p.x, p.y)
		var body := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var sh := SphereShape3D.new()
		sh.radius = big * 0.85
		cs.shape = sh
		body.add_child(cs)
		body.position = Vector3(p.x, y + big * 0.1, p.y)
		body.set_meta(&"surface", &"stone")
		nav_region.add_child(body)
		if use_kit:
			_kit_add("Rock_Medium_%d" % br.randi_range(1, 3), Transform3D(Basis.from_euler(Vector3(br.randf_range(-0.3, 0.3), br.randf() * TAU, 0)).scaled(Vector3.ONE * big * 0.75), body.position - Vector3.UP * big * 0.3), "rock")
		else:
			_deco_mesh(m_rock, mats.rock, Vector3.ZERO, Vector3(big * 1.2, big * 0.8, big), Vector3(0.2, br.randf() * TAU, 0), body)
		_occupy(p, Vector2(big, big))
	if not plant_pass:
		return
	var reeds: Array = []
	var cols: Array = []
	var tries := 0
	while reeds.size() < _count(900) and tries < 16000:
		tries += 1
		var p := Vector2(br.randf_range(-half, half), br.randf_range(-60, half))
		var h := height_at(p.x, p.y)
		if h < RIVER_Y - 0.55 or h > RIVER_Y + 0.4 or wall_dist(p.x, p.y) > 0.0 or _slope(p) > 0.8 or _at(_cut_d, p.x, p.y) < 1.0:
			continue
		# stands of them, not a lawn
		if hnoise2.get_noise_2d(p.x * 1.4 + 700.0, p.y * 1.4) < 0.08:
			continue
		var s := br.randf_range(1.3, 2.6)
		reeds.append(Transform3D(Basis(Vector3.UP, br.randf() * TAU).scaled(Vector3(s * 0.6, s, s * 0.6)), Vector3(p.x, h + 0.27 * s, p.y)))
		cols.append(Color(0.25, 0.35, 0.12).lerp(Color(0.45, 0.45, 0.2), br.randf()))
	_multimesh(Sedge.new().tuft(true), mats.sedge, reeds, cols, false, 2)


# ---------------------------------------------------------------- the forest

## Trees by the ground they stand on: inside the zone as cover, with colliders;
## on the shelves and the mountain round it as a wall of green.
func _forest() -> void:
	var placed := 0
	var tries := 0
	while placed < _count(84) and tries < _count(9000):
		tries += 1
		var p := Vector2(rng.randf_range(-(half - 5), half - 5), rng.randf_range(-(half - 5), half - 5))
		var d := wall_dist(p.x, p.y)
		if d > -1.5 or not _is_free(p, 2.5) or _mask_at(path_mask, p.x, p.y) > 0.35 or _slope(p) > 0.5 or _mask_at(_trail_d, p.x, p.y) < 4.0:
			continue
		var h := height_at(p.x, p.y)
		if h < RIVER_Y - 0.35 or _at(_bed_d, p.x, p.y) < 2.5 or _at(_cut_d, p.x, p.y) < 3.5 or _screens_view(p):
			continue
		if p.length() < 48.0 and h > -4.0:
			continue   # the rock is cleared: the outpost looks out over everything
		if _crowded(p, 6.5) or _under_a_crossing(p):
			continue
		_tree(Vector3(p.x, h, p.y), rng.randf_range(0.8, 1.3))
		_occupy(p, Vector2(1.2, 1.2))
		placed += 1
	if not use_kit and not plant_pass:
		return
	# the border
	placed = 0
	tries = 0
	var far := grid_half - 14.0
	while placed < _count(420) and tries < 9000:
		tries += 1
		var p := Vector2(rng.randf_range(-far, far), rng.randf_range(-far, far))
		if wall_dist(p.x, p.y) < 3.0 or _slope(p) > 1.5 or not _is_free(p, 1.0) or _screens_view(p) or _under_a_crossing(p):
			continue
		_kit_add("CommonTree_%d" % rng.randi_range(1, 5) if rng.randf() < 0.65 else "TwistedTree_%d" % rng.randi_range(1, 5),
			_ground_xf(p, rng.randf_range(2.0, 3.1), 0.4) if rng.randf() < 0.65 else _ground_xf(p, rng.randf_range(2.2, 2.9), 0.4), "tree")
		placed += 1
	if plant_pass:
		_back_rows()
	# undergrowth at the walls' feet and on their ledges
	placed = 0
	tries = 0
	while placed < _count(700) and tries < 20000:
		tries += 1
		var p := Vector2(rng.randf_range(-half, half), rng.randf_range(-half, half))
		var d := wall_dist(p.x, p.y)
		if d < -3.0 or d > 16.0 or _slope(p) > 1.6 or over_passage(p, 1.0) or height_at(p.x, p.y) < RIVER_Y + 0.2 or _at(_cut_d, p.x, p.y) < 2.2 \
				or (d < 0.5 and not _is_free(p, 1.0)):
			continue
		var k := 1.0 if d > 1.0 else 0.6
		if rng.randf() < 0.6:
			_kit_add("Bush_Common", _ground_xf(p, rng.randf_range(1.3, 2.6) * k, 0.25), "bush")
		else:
			_kit_add("Plant_1_Big", _ground_xf(p, rng.randf_range(1.2, 2.1) * k, 0.15), "plant")
		placed += 1


## The mountain's trees stand in depth, and past the first rows only crowns show:
## those lose their shadows, and one in two or three of them goes. Chosen by
## where they stand, so no draw moves.
func _back_rows() -> void:
	for f in site.border.size():
		var front: Array = []
		for xf: Transform3D in site.border[f]:
			var p := xf.origin
			var d := wall_dist(p.x, p.z)
			if d < BACK_ROW:
				front.append(xf)
			elif fposmod(p.x * 7.13 + p.z * 3.71, 1.0) < lerpf(0.6, 0.12, smoothstep(BACK_ROW, 42.0, d)):
				site.backdrop[f].append(xf)
		site.border[f] = front


## Ferns and creeper rooted in the walls themselves, leaning out over the water.
func _hanging_green() -> void:
	if not plant_pass:
		return
	var gr := RandomNumberGenerator.new()
	gr.seed = 5150
	var placed := 0
	var tries := 0
	while placed < _count(950) and tries < 24000:
		tries += 1
		var p := Vector2(gr.randf_range(-half, half), gr.randf_range(-half, half))
		var h := height_at(p.x, p.y)
		if h < RIVER_Y + 1.6 or wall_dist(p.x, p.y) > 26.0 or over_passage(p, 1.5):
			continue
		var s := _slope(p)
		if s < 1.3 or hnoise2.get_noise_2d(p.x * 0.8 - 300.0, p.y * 0.8 + h * 0.5) < -0.05 or _at(_cut_d, p.x, p.y) < 1.4:
			continue
		var out := Vector3(height_at(p.x - 1.0, p.y) - height_at(p.x + 1.0, p.y), 2.0, height_at(p.x, p.y - 1.0) - height_at(p.x, p.y + 1.0)).normalized()
		var lean := (out * 0.75 + Vector3.UP * 0.65).normalized()
		var side := lean.cross(Vector3(cos(p.x), 0.1, sin(p.x * 3.0))).normalized()
		var turn := Basis(side, lean, side.cross(lean))
		var at := Vector3(p.x, h, p.y) - out * 0.12
		if gr.randf() < 0.72:
			site.ferns.append(Transform3D(turn.scaled(Vector3.ONE * gr.randf_range(0.8, 1.7)), at))
		else:
			_kit_add("Bush_Common", Transform3D(turn.scaled(Vector3.ONE * gr.randf_range(0.7, 1.5)), at), "bush")
		placed += 1


func _crowded(p: Vector2, apart: float) -> bool:
	for t: Vector2 in tree_spots:
		if t.distance_squared_to(p) < apart * apart:
			return true
	for t: Vector2 in great_trees:
		if t.distance_squared_to(p) < 64.0:
			return true
	return false


## A crown coming up through a bridge's deck hides the way over it.
func _under_a_crossing(p: Vector2) -> bool:
	for q: Array in [[Vector2(0, 102), Vector2(0, 46), 8.0], [Vector2(4, -42), Vector2(7, -81), 8.0], [Vector2(42, -22), Vector2(80, -42), 8.0],
			[Vector2(-87, -30), Vector2(-35, -23), 9.0], [Vector2(11, 119), Vector2(34, 117), 5.5], [Vector2(42, 119), Vector2(56, 123), 5.5], [Vector2(64, 126), Vector2(73, 128), 5.5],
			[Vector2(-72, -92), Vector2(-56, -90), 4.0], [Vector2(-52, -90), Vector2(-34, -86), 4.0]]:
		if Geometry2D.get_closest_point_to_segment(p, q[0], q[1]).distance_to(p) < q[2]:
			return true
	return false


## The long views the zone is laid out for stay open: from the landing over the
## bridge to the outpost, across the pool to the falls, over the north bridge.
func _screens_view(p: Vector2) -> bool:
	return (absf(p.x) < 15.0 + clampf((120.0 - p.y) * 0.3, 0.0, 16.0) and p.y > 40.0 and p.y < 178.0) or (p.x > 44.0 and p.x < 100.0 and p.y > -36.0 and p.y < 34.0) \
		or (p.x > -2.0 and p.x < 20.0 and p.y < -40.0 and p.y > -92.0) or _over_the_fall(p)


## Where the Kestrel goes down in the opening (scripts/cutscene/kestrel_falls.gd),
## seen from the bunker's roof.
func _over_the_fall(p: Vector2) -> bool:
	var from := p - Vector2(2, 3)
	return from.length() < 84.0 and absf(from.angle_to(Vector2(52, 36))) < 0.46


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
	# and one behind the bunker, to steer by from anywhere in the gorge
	_occupy(Vector2(11, -13), Vector2(1.5, 1.5))
	_radio_mast(Vector3(11, height_at(11, -13), -13), 24.0, true)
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
	for squad: Dictionary in squads():
		for m: Dictionary in squad.members:
			_occupy(Vector2(m.post.x, m.post.z), Vector2(1.6, 1.6))
	_occupy(Vector2(RELAY.x, RELAY.z), Vector2(HOLDOUT_R + 2.0, HOLDOUT_R + 2.0))


## What the recorders at the temple and the spring talk about: garden rows behind
## the shrine that something big has lain on, and our own digger by fresh holes.
func _plantings() -> void:
	var plot := Vector3(-117, 14, -147.6)
	_occupy(Vector2(plot.x, plot.z), Vector2(8.5, 2.2))
	Planting.new().bed(self, plot, 0.0, 16, 4, Vector2(1.0, 1.05), 0.7, Vector3(1.5, 0.0, 2.6))
	var fresh := Vector3(-7, 0, -127.5)
	_occupy(Vector2(fresh.x, fresh.z), Vector2(5, 4))
	Planting.new().bed(self, fresh, 0.2, 8, 5, Vector2(1.05, 1.1), 0.0)
	var stands := Vector3(-6.5, height_at(-6.5, -134.5), -134.5)
	_occupy(Vector2(stands.x, stands.z), Vector2(2, 2.6))
	Planting.new().digger(self, stands, 0.25)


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
		# under the cliff the ground is nobody's: trees stand right up to it
		if not corner and not _is_free(Vector2(at.x, at.z), 2.0) and (cos(a) > 0.2 or _slope(Vector2(at.x, at.z)) > 1.3):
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
	var t := TEMPLE
	return [
		# the temple hive (the campaign's first, so the smallest: 12; a full
		# alert on normal was a wall the bot never got past): a gate guard before
		# the court (with a howler, who runs for an alarm spore when it sees you),
		# two sentries up on the front of the galleries, a patrol that goes up
		# one stair, round and down the other, and the heart's guard (its
		# warden elite tethers the bulwark and troopers round the heart)
		{"id": "hive_gate", "home": Vector3(-118, 14, -95), "leash": 45.0, "members": [
			_m("trooper", Vector3(-112, 14, -94), PI * 1.15), _m("trooper", Vector3(-124, 14, -94), PI),
			_m("stalker", Vector3(-118, 14, -90), PI * 1.1), _m("stalker", Vector3(-106, 14, -92), PI * 1.2),
			_m("howler", Vector3(-114, 14, -98), PI)]},
		{"id": "hive_sentries", "home": t + Vector3(0, 0, 14), "leash": 45.0, "members": [
			_m("sentry", t + Vector3(-13, 5, 11.5), PI), _m("sentry", t + Vector3(13, 5, 11.5), PI)]},
		{"id": "hive_patrol", "home": t, "leash": 45.0, "members": _patrol(["stalker", "trooper"], [
			t + Vector3(15.5, 0, 29), t + Vector3(15.5, 5, 4), t + Vector3(7, 5, -13), t + Vector3(-12, 5, -4), t + Vector3(-15.5, 5, 9), t + Vector3(-15.5, 0, 29)])},
		{"id": "hive_core", "home": HIVE_HEART, "leash": 45.0, "members": [
			_m("bulwark", HIVE_HEART + Vector3(0, 0, 8), PI),
			_m("trooper", HIVE_HEART + Vector3(6, 0, 4), PI * 0.8).merged({"elite": "warden"}),
			_m("trooper", HIVE_HEART + Vector3(-6, 0, 4), -PI * 0.8)]},
		# the wreck's shelf: its guard (a howler among them, and a splitter
		# elite), and two sentries over the way up from the drowned side
		{"id": "crash_guard", "home": CRASH, "leash": 40.0, "members": [
			_m("trooper", Vector3(108, 0, 116), PI * 0.5), _m("trooper", Vector3(122, 0, 94), 0.0),
			_m("stalker", Vector3(138, 0, 116), -PI * 0.5).merged({"elite": "splitter"}),
			_m("stalker", Vector3(126, 0, 122), PI), _m("howler", Vector3(114, 0, 106), PI * 0.4)]},
		{"id": "crash_sentries", "home": Vector3(114, 0, 92), "leash": 40.0, "members": [
			_m("sentry", Vector3(109, 0, 106), 1.2), _m("sentry", Vector3(124, 0, 88), 0.4)]},
		# sentries on the east uplink's approach along the rim
		{"id": "uplink_east_sentries", "home": Vector3(114, 13, -34), "leash": 30.0, "members": [
			_m("sentry", Vector3(108, 13, -26), 1.2), _m("sentry", Vector3(122, 14, -36), 0.6)]},
		# patrols between objectives
		{"id": "creek_patrol", "home": Vector3(-20, -14, 86), "leash": 40.0, "members": _patrol(["stalker", "stalker", "trooper"], [
			Vector3(-58, -14, 90), Vector3(-26, -14, 86), Vector3(14, -14, 84)])},
		{"id": "north_patrol", "home": Vector3(60, 14, -98), "leash": 40.0, "members": _patrol(["trooper", "trooper", "stalker"], [
			Vector3(18, 12, -96), Vector3(58, 14, -102), Vector3(92, 15, -82)])},
		{"id": "west_camp", "home": Vector3(-132, 13, -48), "leash": 40.0, "members": [
			_m("trooper", Vector3(-130, 13, -50), PI * 0.2), _m("stalker", Vector3(-125, 13, -44), -PI * 0.3),
			_m("stalker", Vector3(-138, 13, -44), PI * 0.4)]},
		# the crash hive's heart guard (crash_guard holds the craft itself)
		{"id": "crash_core", "home": CRASH_HEART, "leash": 40.0, "members": [
			_m("bulwark", CRASH_HEART + Vector3(-6, 0, 3), PI * 0.6), _m("trooper", CRASH_HEART + Vector3(-3, 0, 7), PI * 0.8),
			_m("trooper", CRASH_HEART + Vector3(-4, 0, -6), PI * 0.4)]},
		# the spring hive: a gate on the trail up from the north rim, two
		# sentries, a howler, and the heart's guard
		{"id": "spring_gate", "home": SPRING + Vector3(-4, 0, 16), "leash": 40.0, "members": [
			_m("trooper", SPRING + Vector3(-10, 0, 18), PI * 0.9), _m("trooper", SPRING + Vector3(2, 0, 20), PI),
			_m("stalker", SPRING + Vector3(-4, 0, 24), PI), _m("howler", SPRING + Vector3(8, 0, 8), PI * 0.8)]},
		{"id": "spring_sentries", "home": SPRING + Vector3(0, 0, 8), "leash": 40.0, "members": [
			_m("sentry", SPRING + Vector3(-16, 0, 10), PI * 0.85), _m("sentry", SPRING + Vector3(14, 0, 12), PI * 1.1)]},
		{"id": "spring_core", "home": SPRING_HEART, "leash": 40.0, "members": [
			_m("bulwark", SPRING_HEART + Vector3(0, 0, 7), PI), _m("trooper", SPRING_HEART + Vector3(6, 0, 4), PI * 0.8),
			_m("lancer", SPRING_HEART + Vector3(-8, 0, 4), -PI * 0.8)]},
		# minor sites
		{"id": "pod_guard", "home": POD_CREEK, "leash": 35.0, "members": [
			_m("stalker", POD_CREEK + Vector3(5, 0, -4), 0.0), _m("stalker", POD_CREEK + Vector3(-5, 0, -4), 0.0),
			_m("trooper", POD_CREEK + Vector3(0, 0, 6), PI)]},
		# the lancers shoot from the trees; what guards them waits below
		{"id": "nest_north", "home": NEST_N, "leash": 35.0, "members": [
			_m("lancer", Vector3(-49.4, NEST_DECK, -87.4), PI * 0.9), _m("lancer", Vector3(-31.2, NEST_DECK, -83.4), PI * 1.1),
			_m("trooper", NEST_N + Vector3(3, 0, -4), PI)]},
		{"id": "nest_east", "home": NEST_E, "leash": 35.0, "members": [
			_m("lancer", NEST_E + Vector3(0, 0, -3), PI * 0.5), _m("lancer", NEST_E + Vector3(-3, 0, 3), PI),
			_m("stalker", NEST_E + Vector3(5, 0, 0), -PI * 0.5)]},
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
		{"id": "ruins", "leg": 2, "title": "Temple Hive", "center": TEMPLE + Vector3(0, 0, 6), "radius": 34.0, "heart": HIVE_HEART,
			"pods": HIVE_PODS, "alarms": HIVE_ALARMS, "squads": ["hive_gate", "hive_sentries", "hive_patrol", "hive_core"],
			"outpost": {"name": "Temple Outpost", "at": Vector3(-116, 14, -92)}},
		{"id": "crash", "leg": 3, "title": "Crash Hive", "center": CRASH, "radius": 32.0, "heart": CRASH_HEART,
			"pods": CRASH_PODS, "alarms": CRASH_ALARMS, "squads": ["crash_guard", "crash_sentries", "crash_core"],
			"outpost": {"name": "Crash Site Outpost", "at": Vector3(112, 0, 114)}},
		{"id": "spring", "leg": 4, "title": "Spring Hive", "center": SPRING + Vector3(2, 0, -4), "radius": 30.0, "heart": SPRING_HEART,
			"pods": SPRING_PODS, "alarms": SPRING_ALARMS, "squads": ["spring_gate", "spring_sentries", "spring_core"],
			"outpost": {"name": "Spring Outpost", "at": SPRING + Vector3(-4, 0, 14)}},
	]


func holdouts() -> Array:
	return [{"id": "relay", "leg": 4, "title": "Relay Station", "center": RELAY, "radius": HOLDOUT_R,
		"breaches": 3, "groups": [[5, ""], [7, ""], [9, "bulwark"]],
		"breach_points": [RELAY + Vector3(-15, 0, -23), RELAY + Vector3(15, 0, -23), RELAY + Vector3(27, 0, 6)],
		"outpost": {"name": "Relay Station", "at": RELAY + Vector3(0, 0, 6)}}]


func uplinks() -> Array:
	return [
		{"id": "west", "leg": 2, "title": "West Uplink", "center": UPLINK_W, "revealed": true,
			"reveals": ["hive.ruins", "nest.north", "cache.west", "intel.ruins", "intel.spring"],
			"approaches": [Vector3(-128, 13, -46), Vector3(-154, 13, -20), Vector3(-104, 10, -32)]},
		{"id": "east", "leg": 3, "title": "East Uplink", "center": UPLINK_E, "revealed": true,
			"reveals": ["hive.crash", "holdout.relay", "nest.east", "cache.relay", "intel.crash", "intel.relay"],
			"approaches": [Vector3(134, 9, 20), Vector3(136, 14, -52), Vector3(104, 12, -46)]},
	]


func sites() -> Array:
	return [
		{"id": "landing", "leg": 1, "kind": "intel", "title": "Landing Zone Recorder", "center": INTEL_LZ, "revealed": true,
			"reveals": ["pod.creek"]},
		{"id": "creek", "leg": 1, "kind": "pod", "title": "Creek Seed Pod", "center": POD_CREEK, "squads": ["pod_guard"]},
		{"id": "north", "leg": 2, "kind": "nest", "title": "North Lancer Nest", "center": NEST_N, "squads": ["nest_north"]},
		{"id": "east", "leg": 3, "kind": "nest", "title": "Creek Lancer Nest", "center": NEST_E, "squads": ["nest_east"]},
		{"id": "west", "leg": 2, "kind": "cache", "title": "West Supply Cache", "center": CACHE_W},
		{"id": "relay", "leg": 4, "kind": "cache", "title": "Relay Supply Cache", "center": CACHE_NE},
		{"id": "ruins", "leg": 2, "kind": "intel", "title": "Temple Recorder", "center": INTEL_RUINS, "reveals": ["cache.relay", "apex.brood"]},
		{"id": "crash", "leg": 3, "kind": "intel", "title": "Kestrel Flight Recorder", "center": INTEL_CRASH},
		{"id": "relay", "leg": 4, "kind": "intel", "title": "Relay Logbook", "center": INTEL_RELAY, "reveals": ["hive.spring"]},
		{"id": "spring", "leg": 4, "kind": "intel", "title": "Scout's Recorder", "center": INTEL_SPRING, "reveals": ["hive.spring"]},
	]


## The jungle's apex hunt: the Brood Mother in her nest (campaign/apex.gd,
## campaign/bosses/brood_mother.gd). Hidden until the Temple Recorder plays.
func apex() -> Dictionary:
	return {"id": "brood", "leg": 5, "title": "The Brood Mother", "center": APEX, "radius": APEX_R, "boss": "brood_mother",
		"yaw": atan2(-1.0, 0.35), "unlock": "brood_launcher", "cores": 10,
		"scenes": {"start": "brood_wakes", "end": "what_she_guarded"}, "scene_props": {"crate": seed_crate, "pillars": lair_pillars}}


## Spots where the coarse zone navmesh floats over a dip, each with a post to
## walk to (tests/zonetest.gd).
func hollows() -> Array:
	return []


func outposts() -> Array:
	return [{"id": "home", "name": "Jungle Outpost", "at": Vector3(0, 0, 8)},
		{"id": "landing", "name": "Landing Zone", "at": LANDING + Vector3(0, 0, -4), "pad": true}]


# ---------------------------------------------------------------- world events
# Data for campaign/events.gd, blight.gd and hazards.gd.

## Blight pockets (campaign/blight.gd): polygons on the ground plane (x, z),
## each owned by the objective whose completion clears it ("hive.ruins"). The
## river parts them: the temple hive holds the west cliffs, the spring the north
## rim, the wreck the east, and the creek pod the whole drowned side. The rock
## itself was never blighted.
func blight_pockets() -> Array:
	return [
		{"id": "temple", "name": "Temple", "hive": "hive.ruins", "poly": [Vector2(-200, -200), Vector2(-70, -200),
			Vector2(-70, -74), Vector2(-62, -44), Vector2(-76, -14), Vector2(-86, 16), Vector2(-200, 26)]},
		{"id": "spring", "name": "Spring", "hive": "hive.spring", "poly": [Vector2(-70, -200), Vector2(86, -200),
			Vector2(86, -96), Vector2(56, -60), Vector2(0, -74), Vector2(-62, -66), Vector2(-70, -74)]},
		{"id": "crash", "name": "Crash site", "hive": "hive.crash", "poly": [Vector2(86, -200), Vector2(200, -200),
			Vector2(200, 200), Vector2(72, 200), Vector2(72, 120), Vector2(92, 84), Vector2(92, 40), Vector2(84, -20), Vector2(64, -58), Vector2(86, -96)]},
		{"id": "creek", "name": "Creek", "hive": "pod.creek", "poly": [Vector2(-200, 26), Vector2(-86, 16), Vector2(-60, 54),
			Vector2(0, 66), Vector2(56, 60), Vector2(92, 40), Vector2(92, 84), Vector2(72, 120), Vector2(72, 200), Vector2(-200, 200)]},
	]


## Spore fog (the jungle's hazard, campaign/hazards.gd): patches of low fog on
## the drowned side and in the gorge, [centre, radius]. Inside one, below its top
## (3 m over the ground at its centre), sight ranges halve for both sides.
func spore_fog() -> Array:
	return [[Vector3(-48, -14, 96), 18.0], [Vector3(-108, -14, 76), 17.0], [Vector3(-150, -13, 102), 15.0],
		[Vector3(70, -14, 88), 14.0], [Vector3(42, -12, 144), 13.0], [Vector3(-30, -14, 128), 14.0],
		[Vector3(-60, -16, -36), 11.0]]


## Optional introduction to defense at the home terminal.
func world_events() -> Dictionary:
	return {"first_night": {"outpost": "home", "title": "First Night", "center": Vector3(0, 0, 3)}}
