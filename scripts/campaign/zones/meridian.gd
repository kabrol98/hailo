extends "res://scripts/levels/city.gd"
## Campaign zone: Meridian, 400 m of city, built from Meridian Block's own
## pieces. The street grid repeats the wave map's (centre lines every 44 m,
## 10 m roads, 3 m sidewalks), out to the streets at +-154 m; past them a ring
## of tall blocks is the zone's edge.
##
## Pockets. Rows of blocks with their cross streets built over split the city
## into five pockets: the centre (Precinct 14, the capstone holdout, in the
## middle block), north (Meridian Square), south (the landing zone, Mercer
## Park, a parking garage), west (the construction site, a rubble hill, the
## tram depot) and east (the pod's crater, the Halvorsen tower where the Spine
## grows, a raised terrace). The centre opens to each outer pocket through two
## streets (GATES), the north one also through a burning arcade, and each outer
## pocket to its neighbours through one more at the corners.
##
## Rooftops. The low buildings the lancers hold (nests, the hives' lookouts)
## and the uplinks' high ground are raised terrain (ROOFS): their tops are on
## the heightmap, so posts, objectives and the navmesh sit on them like on the
## ground. Walls stand over every drop (_cliff_walls()), and each has a ramp.
##
## Hazards (campaign/city_hazards.gd): weak street sections over the metro
## (WEAK) cave in under a bulwark or a blast; burning buildings (FIRES) burn
## whoever walks through.

const Spine = preload("res://scripts/campaign/bosses/spine.gd")

const ZONE_HALF := 200.0
const ZONE_GRID_HALF := 240
## Street centre lines (both axes), and the block pitch.
const LINES := [-154.0, -110.0, -66.0, -22.0, 22.0, 66.0, 110.0, 154.0]
const PITCH := 44.0
## Past this (max of |x|, |z|) the outer ring of blocks begins.
const OUTER := 162.0
## Street segments (by their midpoint) left open through the pocket walls.
const GATES := [Vector2i(-22, -88), Vector2i(66, -88), Vector2i(22, 88), Vector2i(-66, 88),
	Vector2i(88, -22), Vector2i(88, 66), Vector2i(88, -154), Vector2i(88, 154),
	Vector2i(-88, 22), Vector2i(-88, -66), Vector2i(-88, -110), Vector2i(-88, 110)]

## Where the wave map's set pieces go: offsets from their wave positions.
const PLAZA_O := Vector3(0, 0, -88)
const SITE_O := Vector3(-88, 0, 0)
const CRASH_O := Vector3(88, 0, 0)
const PARK_O := Vector3(44, 0, 88)

const LANDING := Vector3(0, 0, 176)
## The capstone: Precinct 14's yard (the precinct stands where it does in
## the wave map).
const HOLDOUT := Vector3(0, 0, 3)
const HOLDOUT_R := 25.0
## The construction site's hive (id "ruins"): heart under the frame's slab.
const SITE_C := Vector3(-128, 0, 0)
const SITE_HEART := Vector3(-135.4, 0, -9.4)
const SITE_PODS := [Vector3(-121, 0, 4.5), Vector3(-130, 0, 12.5), Vector3(-139, 0, -1)]
const SITE_ALARMS := [Vector3(-125, 0, 1), Vector3(-131.5, 0, -15.5)]
## Meridian Square's hive: heart behind the fountain.
const SQUARE := Vector3(0, 0, -128)
const SQUARE_HEART := Vector3(0, 0, -137.5)
const SQUARE_PODS := [Vector3(-14, 0, -121), Vector3(15, 0, -121), Vector3(8, 0, -139)]
const SQUARE_ALARMS := [Vector3(-13, 0, -128), Vector3(13, 0, -133)]
## The pod's crater, east.
const CRATER := Vector3(126, 0, 0)
const CRATER_HEART := Vector3(134, 0, -11)
const CRATER_PODS := [Vector3(119, 0, -13), Vector3(126, 0, 12), Vector3(137, 0, 11)]
const CRATER_ALARMS := [Vector3(131, 0, 13), Vector3(124, 0, -14)]
## Uplinks: a rubble hill (west) and the Heights terrace (east).
const UPLINK_W := Vector3(-132, 0, 132)
const UPLINK_E := Vector3(132, 0, 136)
const MOUND_H := 4.0
## Minor sites.
const NEST_GARAGE := Vector3(-44, 0, 138)
const NEST_DEPOT := Vector3(-132, 0, -137)
const POD_STREET := Vector3(0, 0, 110)
## Mercer Park: a minor holdout in the south pocket (the wave map's park).
const PARK_HOLD := Vector3(44, 0, 127.5)
const CACHE_GARAGE := Vector3(-55, 0, 143)
const CACHE_DEPOT := Vector3(-143, 0, -143)
const INTEL_LZ := Vector3(11, 0, 171)
const INTEL_PRECINCT := Vector3(3, 0, 12.5)
const INTEL_SITE := Vector3(-120, 0, 7)
const INTEL_CRATER := Vector3(116.5, 0, -12)
const INTEL_SQUARE := Vector3(-14, 0, -118)
## The Spine: a Thorn growth up the gutted Halvorsen tower (campaign/bosses/
## spine.gd builds the growth; the tower is the zone's, so the navmesh has it).
const SPINE := Vector3(132, 0, -132)
const APEX_R := 18.0
## The burning arcade through the north wall, between the centre and the square.
const ARCADE := Vector3(44, 0, -88)

## Raised terrain: [roof rects (x, z), height, ramp rect, ramp ascent dir].
## The ramp's high end meets a roof rect. Rects are inclusive grid spans.
const ROOFS := [
	# the parking garage (south): the lancer nest and a cache on top
	[[Rect2(-58, 125, 27, 21), Rect2(-58, 118, 8, 6)], 6.0, Rect2(-50, 118, 19, 6), Vector2(-1, 0)],
	# the tram depot (west)
	[[Rect2(-146, -146, 28, 20), Rect2(-146, -125, 6, 5)], 5.0, Rect2(-140, -125, 22, 5), Vector2(-1, 0)],
	# the Heights terrace (east): the east uplink
	[[Rect2(119, 125, 26, 20), Rect2(137, 119, 8, 5)], 4.5, Rect2(121, 119, 16, 5), Vector2(1, 0)],
	# shops behind Meridian Square: the hive's lancer lookout. Every ramp
	# climbs under 0.45 m a metre, or _cliff_walls() walls off each step.
	[[Rect2(-14, -146, 18, 5)], 4.5, Rect2(4, -146, 12, 4), Vector2(-1, 0)],
	# the site office roof, west of the construction site
	[[Rect2(-145, -14, 4, 10)], 4.5, Rect2(-145, -4, 4, 12), Vector2(0, -1)],
]
## Weak street sections over the metro: [id, road rect (x, z), ramp side].
## The pit under each is DEPTH m deep with a rubble ramp up at one end.
const WEAK := [
	["north_gate", Rect2(-26, -93, 8, 10), Vector2(0, -1)],
	["east_street", Rect2(106, -49, 8, 10), Vector2(0, 1)],
	["west_street", Rect2(-114, 39, 8, 10), Vector2(0, -1)],
	["square_street", Rect2(39, -114, 10, 8), Vector2(1, 0)],
	["park_street", Rect2(18, 127, 8, 10), Vector2(0, 1)],
]
const WEAK_DEPTH := 3.0
const WEAK_RAMP := 6
## Burning buildings and wrecks: [centre, radius].
const FIRES := [
	[Vector3(44, 0, -93), 3.2], [Vector3(44, 0, -82), 3.2],
	[Vector3(-157, 0, -44), 3.0], [Vector3(131, 0, 4.5), 2.2],
]

## Vector2i(i, j) block index -> kind ("built" when absent).
var block_kind := {}
## Street segments built over, keyed by their midpoint (Vector2i).
var closed := {}
## Grid cells inside a ROOFS rect or ramp (the only ones _cliff_walls() walls).
var g_roof := PackedByteArray()
var _cover_cells := {}
## Weak floors: id -> {rect, top, body (StaticBody3D, not under nav_region),
## faces (PackedVector3Array), collapsed}
var weak_floors := {}
## The parsed navmesh geometry without the weak floors' plugs (rebakes).
var nav_clean: NavigationMeshSourceGeometryData3D
var _baking := 0
var _bake_again := false
## Rebakes finished since load (tests).
var rebakes := 0


func _init() -> void:
	super()
	half = ZONE_HALF
	grid_half = ZONE_GRID_HALF
	chunk_size = 64.0
	nav_y = Vector2(-6.0, 34.0)
	grass_scale = 0.5
	fires_left = 10
	player_spawn = LANDING + Vector3(0, 0.5, -4)
	block_kind = {
		Vector2i(0, 0): "precinct", Vector2i(0, -3): "square", Vector2i(-3, 0): "site", Vector2i(3, 0): "crater",
		Vector2i(1, 3): "park", Vector2i(-1, 3): "garage", Vector2i(-3, 3): "mound", Vector2i(3, 3): "terrace",
		Vector2i(-3, -3): "depot", Vector2i(3, -3): "spine", Vector2i(1, -2): "arcade", Vector2i(1, -1): "ruin",
	}


func _layout() -> void:
	_plan_streets()
	_define_ground()
	_terrain()
	_bounds()
	_pavements()
	_markings()
	_landing_pad()
	_weak_floors()
	_city()
	_precinct()
	_plaza(PLAZA_O)
	_park(PARK_O)
	_site(SITE_O)
	_crash(CRASH_O)
	_ruin()
	_cliff_walls()
	_arcade()
	_spine_tower()
	_uplink_masts()
	_fire_sites()
	_objective_sites()
	_streets()
	_streetlights()
	_barrels()
	_debris()
	_flush_batches()


# ---------------------------------------------------------------- street plan

static func _centres() -> Array:
	return [-132.0, -88.0, -44.0, 0.0, 44.0, 88.0, 132.0]


func _kind(i: int, j: int) -> String:
	return str(block_kind.get(Vector2i(i, j), "built"))


## Which street segments are built over: every one crossing a pocket wall
## (x = +-88, and z = +-88 between them) except the GATES, and the stubs out
## to the edge.
func _plan_streets() -> void:
	for line in LINES:
		for mid in _centres() + [-176.0, 176.0]:
			# vertical segment (x = line) and horizontal one (z = line)
			for seg in [Vector2i(int(line), int(mid)), Vector2i(int(mid), int(line))]:
				var vertical: bool = seg.x == int(line)
				var along: int = seg.y if vertical else seg.x
				var across: int = seg.x if vertical else seg.y
				var shut := absi(along) == 176
				if not vertical and absi(along) == 88:
					shut = true   # the east and west walls
				if vertical and absi(along) == 88 and absi(across) < 88:
					shut = true   # the north and south walls
				if shut and not GATES.has(seg):
					closed[seg] = true


func is_closed(seg: Vector2i) -> bool:
	return closed.has(seg)


## A street intersection with all four segments built over.
func _dead_junction(x: int, z: int) -> bool:
	return is_closed(Vector2i(x, z - 22)) and is_closed(Vector2i(x, z + 22)) \
		and is_closed(Vector2i(x - 22, z)) and is_closed(Vector2i(x + 22, z))


## The open street segments: [a, b] centre-line end points (intersection
## centres), for markings, lights and cars.
func open_segments() -> Array:
	var out: Array = []
	for line in LINES:
		for mid in _centres():
			var v := Vector2i(int(line), int(mid))
			if not is_closed(v):
				out.append([Vector2(line, mid - 22.0), Vector2(line, mid + 22.0)])
			var h := Vector2i(int(mid), int(line))
			if not is_closed(h):
				out.append([Vector2(mid - 22.0, line), Vector2(mid + 22.0, line)])
	return out


# ---------------------------------------------------------------- ground

func _gi(x: int, z: int) -> int:
	return (z + grid_half) * (grid_half * 2 + 1) + x + grid_half


func _in_grid(x: int, z: int) -> bool:
	return absi(x) <= grid_half and absi(z) <= grid_half


func _strips(c: Vector2, skip := "") -> void:
	if skip != "n":
		slabs.append([Rect2(c.x - 17, c.y - 17, 34, 3), mats.sidewalk])
	if skip != "s":
		slabs.append([Rect2(c.x - 17, c.y + 14, 34, 3), mats.sidewalk])
	slabs.append([Rect2(c.x - 17, c.y - 14, 3, 28), mats.sidewalk])
	slabs.append([Rect2(c.x + 14, c.y - 14, 3, 28), mats.sidewalk])


func _define_ground() -> void:
	var n := grid_half * 2 + 1
	g_h.resize(n * n)
	g_rub.resize(n * n)
	g_lawn.resize(n * n)
	g_h.fill(0.0)
	g_rub.fill(0.0)
	g_lawn.fill(0.0)
	g_roof.resize(n * n)
	g_roof.fill(0)
	# sidewalks round every block, with the wave map's landmark paving
	for i in range(-3, 4):
		for j in range(-3, 4):
			var c := Vector2(i * PITCH, j * PITCH)
			match _kind(i, j):
				"precinct":
					_strips(c)
					slabs.append([Rect2(-12.5, -10, 22, 20), mats.plaza])
				"square":
					slabs.append([Rect2(-17, -140, 34, 25), mats.plaza])
					slabs.append([Rect2(-17, -149, 34, 3), mats.sidewalk])
					slabs.append([Rect2(-17, -146, 3, 6), mats.sidewalk])
					slabs.append([Rect2(14, -146, 3, 6), mats.sidewalk])
				"spine":
					slabs.append([Rect2(c.x - 17, c.y - 17, 34, 34), mats.plaza])
				_:
					_strips(c)
	# the outer streets' far sidewalks, and across the mouths of built-over
	# streets
	for s in [-1.0, 1.0]:
		slabs.append([Rect2(-OUTER, s * 160.5 - 1.5, OUTER * 2, 3), mats.sidewalk])
		slabs.append([Rect2(s * 160.5 - 1.5, -159, 3, 318), mats.sidewalk])
	for seg in closed:
		var sg: Vector2i = seg
		if absi(sg.x) == 176 or absi(sg.y) == 176:
			continue
		var vertical := LINES.has(float(sg.x))
		for e in [-1.0, 1.0]:
			if vertical:
				var z: float = sg.y + e * 22.0
				if not _dead_junction(sg.x, int(z)):
					slabs.append([Rect2(sg.x - 8, z - e * 5.0 - (3.0 if e > 0 else 0.0), 16, 3), mats.sidewalk])
			else:
				var x: float = sg.x + e * 22.0
				if not _dead_junction(int(x), sg.y):
					slabs.append([Rect2(x - e * 5.0 - (3.0 if e > 0 else 0.0), sg.y - 8, 3, 16), mats.sidewalk])
	for sl in slabs:
		var r: Rect2 = sl[0]
		for z in range(int(ceil(r.position.y)), int(floor(r.end.y)) + 1):
			for x in range(int(ceil(r.position.x)), int(floor(r.end.x)) + 1):
				if not _in_grid(x, z):
					continue
				var d := minf(minf(x - r.position.x, r.end.x - x), minf(z - r.position.y, r.end.y - z))
				var i := _gi(x, z)
				g_h[i] = maxf(g_h[i], FLOOR_Y * clampf(d, 0.0, 1.0))
	# the wave map's craters and rubble (moved with their set pieces), the
	# pod's street crater, and the rubble hill the west uplink stands on
	craters = [[Vector2(CRASH.x + CRASH_O.x, CRASH.z + CRASH_O.z), 6.5, 1.7], [Vector2(POD_STREET.x, POD_STREET.z), 3.2, 0.6],
		[Vector2(-66, 30), 3.0, 0.6], [Vector2(22, -40), 3.0, 0.7], [Vector2(-110, -100), 3.2, 0.7], [Vector2(154, 60), 3.0, 0.6]]
	mounds = [[Vector2(38, -38), 8.5, 2.4], [Vector2(33, -29), 3.5, 0.8], [Vector2(-131, 10), 2.6, 1.1], [Vector2(139, -5), 3.5, 1.3]]
	for c in craters:
		var ctr: Vector2 = c[0]
		var r: float = c[1]
		var dep: float = c[2]
		for z in range(int(ctr.y - r * 1.6), int(ctr.y + r * 1.6) + 2):
			for x in range(int(ctr.x - r * 1.6), int(ctr.x + r * 1.6) + 2):
				var d := Vector2(x, z).distance_to(ctr)
				var i := _gi(x, z)
				var bowl := -dep * (1.0 - pow(minf(d / r, 1.0), 2.0))
				var rim := dep * 0.3 * exp(-pow((d - r) / (r * 0.3), 2.0))
				g_h[i] += bowl + rim
				g_rub[i] = maxf(g_rub[i], 1.0 - smoothstep(r * 0.7, r * 1.5, d))
	var mn := FastNoiseLite.new()
	mn.seed = 13
	mn.frequency = 0.3
	for m in mounds:
		var ctr: Vector2 = m[0]
		var r: float = m[1]
		var ht: float = m[2]
		for z in range(int(ctr.y - r), int(ctr.y + r) + 2):
			for x in range(int(ctr.x - r), int(ctr.x + r) + 2):
				var d := Vector2(x, z).distance_to(ctr)
				if d > r:
					continue
				var i := _gi(x, z)
				var k := 0.5 + 0.5 * cos(PI * d / r)
				g_h[i] += ht * k * (1.0 + mn.get_noise_2d(x, z) * 0.35)
				g_rub[i] = maxf(g_rub[i], 1.0 - smoothstep(r * 0.75, r * 1.05, d))
	# the rubble hill: a flat top 8 m across the uplink ring, sides at 27 deg
	var hc := Vector2(UPLINK_W.x, UPLINK_W.z)
	for z in range(int(hc.y) - 17, int(hc.y) + 18):
		for x in range(int(hc.x) - 17, int(hc.x) + 18):
			var d := Vector2(x, z).distance_to(hc)
			var ht := MOUND_H * (1.0 - smoothstep(8.5, 16.0, d) * 0.0 - clampf((d - 8.5) / 7.5, 0.0, 1.0))
			if ht <= 0.0:
				continue
			var i := _gi(x, z)
			g_h[i] = maxf(g_h[i], ht + mn.get_noise_2d(x * 2.0, z * 2.0) * 0.08)
			g_rub[i] = maxf(g_rub[i], 0.85)
	# park lawn, cut by its paths (the wave map's, moved)
	var pc := Vector2(PARK.x + PARK_O.x, PARK.z + PARK_O.z)
	for z in range(int(30 + PARK_O.z), int(EDGE + PARK_O.z) + 1):
		for x in range(int(-14 + PARK_O.x), int(14 + PARK_O.x) + 1):
			var p := Vector2(x, z)
			var path := minf(absf(x - pc.x), absf(z - pc.y))
			path = minf(path, absf(p.distance_to(pc) - 7.5))
			g_lawn[_gi(x, z)] = smoothstep(1.0, 2.2, path)
	# grit in the construction site
	for z in range(-14, 15):
		for x in range(-50 + int(SITE_O.x), -29 + int(SITE_O.x)):
			var i := _gi(x, z)
			g_rub[i] = maxf(g_rub[i], 0.55 + mn.get_noise_2d(x * 0.5, z * 0.5) * 0.4)
	_raster_roofs()
	_raster_pits()
	# a few far street ends for wave spawns in tests
	for p in [Vector3(0, 0, -154), Vector3(154, 0, 0), Vector3(-154, 0, 0), Vector3(0, 0, 154)]:
		spawn_points.append(p)


## ROOFS onto the heightmap: tops flat, ramps rising to them.
func _raster_roofs() -> void:
	for rf in ROOFS:
		var h: float = rf[1]
		for r in rf[0]:
			var rr: Rect2 = r
			for z in range(int(rr.position.y), int(rr.end.y) + 1):
				for x in range(int(rr.position.x), int(rr.end.x) + 1):
					var i := _gi(x, z)
					g_h[i] = h
					g_rub[i] = 0.0
					g_roof[i] = 1
		var ramp: Rect2 = rf[2]
		var up: Vector2 = rf[3]
		var run := ramp.size.x if up.x != 0.0 else ramp.size.y
		for z in range(int(ramp.position.y), int(ramp.end.y) + 1):
			for x in range(int(ramp.position.x), int(ramp.end.x) + 1):
				var t := 0.0
				if up.x > 0.0:
					t = (x - ramp.position.x) / run
				elif up.x < 0.0:
					t = (ramp.end.x - x) / run
				elif up.y > 0.0:
					t = (z - ramp.position.y) / run
				else:
					t = (ramp.end.y - z) / run
				var i := _gi(x, z)
				g_h[i] = h * clampf(t, 0.0, 1.0)
				g_rub[i] = 0.0
				g_roof[i] = 1


## The pits under the weak floors: DEPTH deep with a ramp at one end.
func _raster_pits() -> void:
	for w in WEAK:
		var r: Rect2 = w[1]
		var up: Vector2 = w[2]
		for z in range(int(r.position.y), int(r.end.y) + 1):
			for x in range(int(r.position.x), int(r.end.x) + 1):
				# steps from the ramp end: 0 at the edge
				var k := 99
				if up.x > 0.0:
					k = int(r.end.x) - x
				elif up.x < 0.0:
					k = x - int(r.position.x)
				elif up.y > 0.0:
					k = int(r.end.y) - z
				else:
					k = z - int(r.position.y)
				var i := _gi(x, z)
				g_h[i] = -WEAK_DEPTH * clampf(float(k) / WEAK_RAMP, 0.0, 1.0)
				g_rub[i] = 1.0


# ---------------------------------------------------------------- the city

func _near_lot(ctr: Vector2) -> bool:
	return maxf(absf(ctr.x), absf(ctr.y)) < 168.0


func _unseen_wall(fc: Vector3, n: Vector3) -> bool:
	return Vector2(fc.x, fc.z).dot(Vector2(n.x, n.z)) > 196.0


## solid_rects bucketed by 16 m cell (the zone has hundreds of lots).
func _covered(p: Vector2) -> bool:
	for r in _cover_cells.get(Vector2i(floori(p.x / 16.0), floori(p.y / 16.0)), []):
		if (r as Rect2).has_point(p):
			return true
	return false


func _solid(r: Rect2) -> void:
	solid_rects.append(r)
	for cz in range(floori(r.position.y / 16.0), floori(r.end.y / 16.0) + 1):
		for cx in range(floori(r.position.x / 16.0), floori(r.end.x / 16.0) + 1):
			var key := Vector2i(cx, cz)
			if not _cover_cells.has(key):
				_cover_cells[key] = []
			_cover_cells[key].append(r)


## Lots: every built block, the special blocks' leftovers, every built-over
## street and the outer ring. Then a building on each.
func _city() -> void:
	var lots: Array = []   # [Rect2, hmin, hmax, collide]
	for i in range(-3, 4):
		for j in range(-3, 4):
			var c := Vector2(i * PITCH, j * PITCH)
			match _kind(i, j):
				"built":
					lots.append([Rect2(c.x - 14, c.y - 14, 28, 28), 12.0, 28.0, true])
				"crater":
					# the tower the pod's spine went into, and its neighbour
					lots.append([Rect2(140, -14, 6, 19), 24.0, 26.0, true])
					lots.append([Rect2(140, 5, 6, 9), 12.0, 18.0, true])
				"park":
					lots.append([Rect2(30, 140, 28, 6), 12.0, 20.0, true])
				"arcade":
					lots.append([Rect2(30, -102, 8, 28), 14.0, 22.0, true])
					lots.append([Rect2(50, -102, 8, 28), 14.0, 22.0, true])
				"ruin":
					for r in [Rect2(30, -58, 16, 12), Rect2(46, -58, 12, 12), Rect2(46, -46, 12, 16)]:
						lots.append([r, 12.0, 26.0, true])
	# built-over streets, and junctions with every way built over
	for seg in closed:
		var sg: Vector2i = seg
		if absi(sg.x) == 176 or absi(sg.y) == 176:
			continue
		var vertical := LINES.has(float(sg.x))
		var r := Rect2(sg.x - 8, sg.y - 14, 16, 28) if vertical else Rect2(sg.x - 14, sg.y - 8, 28, 16)
		lots.append([r, 14.0, 28.0, true])
		for e in [-1, 1]:
			var jx: int = sg.x if vertical else sg.x + e * 22
			var jz: int = sg.y + e * 22 if vertical else sg.y
			if _dead_junction(jx, jz):
				lots.append([Rect2(jx - 8, jz - 8, 16, 16), 14.0, 28.0, true])
	# the outer ring past the outer streets' far sidewalks: an inner row the
	# player can touch, an outer one for the skyline; the landing zone's bay
	# is open to the south street
	var far := float(grid_half)
	var bay := 17.0
	var back := 198.0
	for s in [-1.0, 1.0]:
		# north / south rows (full width)
		if s > 0.0:
			lots.append_array(_strip_lots(Rect2(-far, OUTER, far - bay, back - OUTER), true, true))
			lots.append_array(_strip_lots(Rect2(bay, OUTER, far - bay, back - OUTER), true, true))
			lots.append([Rect2(-bay, 193, bay * 2.0, back - 193), 18.0, 30.0, true])
			lots.append_array(_strip_lots(Rect2(-far, back, far * 2.0, far - back), true, false))
		else:
			lots.append_array(_strip_lots(Rect2(-far, -back, far * 2.0, back - OUTER), true, true))
			lots.append_array(_strip_lots(Rect2(-far, -far, far * 2.0, far - back), true, false))
		# west / east rows (between the north and south ones)
		var x0 := OUTER if s > 0.0 else -back
		lots.append_array(_strip_lots(Rect2(x0, -OUTER, back - OUTER, OUTER * 2.0), false, true))
		lots.append_array(_strip_lots(Rect2(minf(s * back, s * far), -OUTER, far - back, OUTER * 2.0), false, false))
	for l in lots:
		_solid(l[0])
	for l in lots:
		var r: Rect2 = l[0]
		var h := rng.randf_range(l[1], l[2])
		if _min_norm(r) >= OUTER - 1.0:
			h = rng.randf_range(20.0, 36.0) if _min_norm(r) < back - 1.0 else rng.randf_range(24.0, 46.0)
		_building(r, h, facade_mats[rng.randi() % facade_mats.size()], l[3])


## Lots along a band of the outer ring, cut across its length.
func _strip_lots(r: Rect2, along_x: bool, collide: bool) -> Array:
	var out: Array = []
	var a := r.position.x if along_x else r.position.y
	var b := r.end.x if along_x else r.end.y
	var u := a
	while b - u > 0.5:
		var v := minf(u + rng.randf_range(10.0, 17.0), b)
		if b - v < 7.0:
			v = b
		out.append([Rect2(u, r.position.y, v - u, r.size.y) if along_x else Rect2(r.position.x, u, r.size.x, v - u), 20.0, 36.0, collide])
		u = v
	return out


## Nearest distance (max-norm) from the centre to a rect.
func _min_norm(r: Rect2) -> float:
	var dx := 0.0 if r.position.x <= 0.0 and r.end.x >= 0.0 else minf(absf(r.position.x), absf(r.end.x))
	var dz := 0.0 if r.position.y <= 0.0 and r.end.y >= 0.0 else minf(absf(r.position.y), absf(r.end.y))
	return maxf(dx, dz)


## Walls over every drop off the raised terrain (roof edges, ramp sides), as
## parapets 0.9 m over the higher side, with window rows on the long ones.
func _cliff_walls() -> void:
	var n := grid_half * 2 + 1
	var style := {"lit": 0.15, "broken": 0.1, "ribbon": false, "ww": 1.3, "wh": 1.7, "pitch": 3.0, "escape": false, "burning": false}
	for rf in ROOFS:
		var h: float = rf[1]
		var rects: Array = rf[0].duplicate()
		rects.append(rf[2])
		var x0 := 1e9
		var x1 := -1e9
		var z0 := 1e9
		var z1 := -1e9
		for r in rects:
			x0 = minf(x0, r.position.x)
			x1 = maxf(x1, r.end.x)
			z0 = minf(z0, r.position.y)
			z1 = maxf(z1, r.end.y)
		# edges between grid columns x and x + 1, then rows z and z + 1
		for axis in [0, 1]:
			var runs := {}
			for z in range(int(z0) - 1, int(z1) + 2):
				for x in range(int(x0) - 1, int(x1) + 2):
					var a := _gi(x, z)
					var b := _gi(x + 1, z) if axis == 0 else _gi(x, z + 1)
					if a < 0 or b >= n * n or (g_roof[a] == 0 and g_roof[b] == 0):
						continue
					var ha := g_h[a]
					var hb := g_h[b]
					if absf(ha - hb) < 0.45:
						continue
					var top := maxf(ha, hb)
					var lo := minf(ha, hb)
					# a wall cell: centre between the grid points
					var c := Vector3(x + 0.5, 0, z) if axis == 0 else Vector3(x, 0, z + 0.5)
					var key := "%d|%d|%.2f" % [axis, (x if axis == 0 else z), top]
					if not runs.has(key):
						runs[key] = []
					runs[key].append([c, lo, top, ha > hb])
			for key in runs:
				_wall_runs(runs[key], axis, h, style)


## Merge wall cells (one per metre along a line) into boxes.
func _wall_runs(cells: Array, axis: int, roof_h: float, style: Dictionary) -> void:
	cells.sort_custom(func(p, q): return (p[0].z < q[0].z) if axis == 0 else (p[0].x < q[0].x))
	var i := 0
	while i < cells.size():
		var j := i
		while j + 1 < cells.size():
			var d: float = (cells[j + 1][0].z - cells[j][0].z) if axis == 0 else (cells[j + 1][0].x - cells[j][0].x)
			if d > 1.01:
				break
			j += 1
		var a: Vector3 = cells[i][0]
		var b: Vector3 = cells[j][0]
		var top: float = cells[i][2]
		var lo := 1e9
		for k in range(i, j + 1):
			lo = minf(lo, float(cells[k][1]))
		var length := (b.z - a.z if axis == 0 else b.x - a.x) + 1.0
		var mid := (a + b) * 0.5
		var hgt := top + 0.9 - lo + 0.3
		var size := Vector3(1.0, hgt, length) if axis == 0 else Vector3(length, hgt, 1.0)
		var mat: Material = mats.brick if top >= roof_h - 0.01 else mats.concrete
		_box(size, Vector3(mid.x, lo - 0.3 + hgt * 0.5, mid.z), mat)
		_batch(m_box, mats.concrete, _bxf(size + Vector3(0.2, 0.0, 0.2) * (Vector3(1, 0, 0) if axis == 0 else Vector3(0, 0, 1)) - Vector3(0, hgt - 0.25, 0), Vector3(mid.x, top + 0.9 + 0.1, mid.z)))
		# windows on a roof's long faces, toward its lower side
		if top >= roof_h - 0.01 and length > 6.0 and roof_h > 4.0:
			var high_first: bool = cells[i][3]
			var nrm := Vector3(1, 0, 0) if axis == 0 else Vector3(0, 0, 1)
			if high_first:
				pass
			else:
				nrm = -nrm
			var fc := Vector3(mid.x, lo, mid.z) + nrm * 0.5
			_facade(fc, nrm, length, roof_h + 0.9, style, false)
		i = j + 1


# ---------------------------------------------------------------- set pieces

func _landing_pad() -> void:
	var c := LANDING
	_occupy(Vector2(c.x, c.z), Vector2(10, 10))
	_box(Vector3(16, 0.2, 16), c + Vector3.UP * 0.1, mats.concrete, Vector3.ZERO, false)
	for s in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		_light(c + Vector3(s.x * 7.4, 0.35, s.y * 7.4), Color(1.0, 0.55, 0.2), 0.8, 6.0)
	_sandbag_arc(c + Vector3(0, 0, 2), 11.0, -0.6, 0.6, 5)


## The burning Halvorsen arcade through the north wall: a covered shopping
## street 12 m wide with its storeys burning above. A third way between the
## centre and the square, if you'll walk through fire.
func _arcade() -> void:
	var c := ARCADE
	var z0 := c.z - 14.0
	var z1 := c.z + 14.0
	var hgt := 4.4
	for s in [-1.0, 1.0]:
		var x: float = c.x + s * 6.3
		_box(Vector3(0.6, hgt, z1 - z0), Vector3(x, hgt * 0.5, c.z), mats.plaster_c)
		# shop fronts inside, burnt out
		for k in 5:
			var p := Vector3(x - s * 0.32, 1.6, z0 + 3.0 + k * 5.5)
			_batch(m_box, mats.hole if k % 2 == 0 else mats.burnt, _fxf(Vector3(3.6, 2.6, 0.04), p, Vector3(0, 0, 1), Vector3(-s, 0, 0)), Color(1, 1, 1), false)
	# the floors above (solid) and the ceiling, with headers at both ends
	# DOOR_CLEAR up (the bulwark fits)
	_box(Vector3(13.2, 0.5, z1 - z0), Vector3(c.x, hgt + 0.25, c.z), mats.concrete)
	for e in [z0, z1]:
		_box(Vector3(13.2, hgt - DOOR_CLEAR, 0.5), Vector3(c.x, DOOR_CLEAR + (hgt - DOOR_CLEAR) * 0.5, e), mats.plaster_c)
	var upper := Rect2(c.x - 6.6, z0, 13.2, z1 - z0)
	_solid(upper)
	var uh := 18.0 - hgt - 0.5
	_batch(m_box, mats.plaster_c, _bxf(Vector3(13.2, uh, z1 - z0), Vector3(c.x, hgt + 0.5 + uh * 0.5, c.z)))
	_batch(m_box, mats.concrete, _bxf(Vector3(13.7, 0.3, z1 - z0 + 0.5), Vector3(c.x, 18.1, c.z)))
	# burnt-out windows on both ends, fire glowing in the lower ones
	for e in [-1.0, 1.0]:
		var fz: float = c.z + e * (14.0 + 0.03)
		for row in 3:
			for col in 3:
				var wp := Vector3(c.x - 4.0 + col * 4.0, hgt + 2.2 + row * 3.4, fz)
				var m: Material = mats.fire_glow if row == 0 and col != 1 else mats.hole
				_batch(m_box, m, _bxf(Vector3(1.6, 1.9, 0.06), wp), Color(1, 1, 1), false)
		_wreck_fire(Vector3(c.x - 4.0, hgt + 3.0, c.z + e * 13.0))
	# fire: smoke, glow and wreckage inside
	for f in FIRES.slice(0, 2):
		var p: Vector3 = f[0]
		_wreck_fire(p + Vector3.UP * 0.6)
		_box(Vector3(2.2, 0.5, 1.6), p + Vector3(1.8, 0.25, 0.5), mats.burnt, Vector3(0, 0.6, 0.1), false)
	var sign_l := Label3D.new()
	sign_l.text = "HALVORSEN ARCADE"
	sign_l.font_size = 64
	sign_l.pixel_size = 0.01
	sign_l.modulate = Color(0.85, 0.8, 0.7)
	sign_l.shaded = true
	sign_l.position = Vector3(c.x, 3.75, z1 + 0.27)
	deco.add_child(sign_l)
	_occupy(Vector2(c.x, c.z), Vector2(7, 15))


## The gutted Halvorsen tower: four floors on columns, ramps up alternate
## sides through holes broken in the floor above, parapets round the edges and
## railings round the holes. The Spine's growth (bosses/spine.gd) climbs its
## east face; the core sits on the top floor.
func _spine_tower() -> void:
	var t := SPINE
	var hw: float = Spine.HALF
	var fh: float = Spine.FLOOR_H
	_occupy(Vector2(t.x, t.z), Vector2(hw + 2.0, hw + 2.0))
	var c: Material = mats.concrete
	for k in range(1, Spine.FLOORS + 1):
		var y := k * fh
		var odd := k % 2 == 1
		# the slab, less the hole the ramp from below comes up through
		var parts: Array = []
		if odd:
			parts = [Rect2(-hw, -hw, hw * 2, hw + 4.6), Rect2(-hw, 4.6, 1.5, hw - 4.6), Rect2(3.0, 4.6, hw - 3.0, hw - 4.6)]
		else:
			parts = [Rect2(-hw, -4.6, hw * 2, hw + 4.6), Rect2(-hw, -hw, hw - 3.0, hw - 4.6), Rect2(7.5, -hw, hw - 7.5, hw - 4.6)]
		for r in parts:
			var rr: Rect2 = r
			var ctr := rr.get_center()
			_box(Vector3(rr.size.x, 0.4, rr.size.y), t + Vector3(ctr.x, y - 0.2, ctr.y), c)
		# parapets on the outer edges the slab reaches
		var pz := hw - 0.15
		if odd:
			_box(Vector3(hw * 2, 1.0, 0.3), t + Vector3(0, y + 0.5, -pz), c)
			_box(Vector3(hw - 3.0, 1.0, 0.3), t + Vector3((3.0 + hw) * 0.5, y + 0.5, pz), c)
			_box(Vector3(1.5, 1.0, 0.3), t + Vector3(-hw + 0.75, y + 0.5, pz), c)
			# railing round the hole (open on the east, where the ramp arrives)
			_box(Vector3(10.5, 1.0, 0.2), t + Vector3(-2.25, y + 0.5, 4.5), mats.metal_dark)
		else:
			_box(Vector3(hw * 2, 1.0, 0.3), t + Vector3(0, y + 0.5, pz), c)
			_box(Vector3(hw - 3.0, 1.0, 0.3), t + Vector3(-(3.0 + hw) * 0.5, y + 0.5, -pz), c)
			_box(Vector3(1.5, 1.0, 0.3), t + Vector3(hw - 0.75, y + 0.5, -pz), c)
			_box(Vector3(10.5, 1.0, 0.2), t + Vector3(2.25, y + 0.5, -4.5), mats.metal_dark)
		for s in [-1.0, 1.0]:
			_box(Vector3(0.3, 1.0, hw * 2), t + Vector3(s * (hw - 0.15), y + 0.5, 0), c)
		# the ramp up to this floor, with a rail on its open side and one on
		# its inner side from 2 m up (the path runs up that edge, and the bot
		# kept falling off it; the bulwark's way on is round the foot, the
		# outer wall too close to walk up to it head on)
		var ry := (k - 1) * fh
		if odd:
			_ramp(t + Vector3(-7.0, ry, 6.5), Vector3(1, 0, 0), 10.0, fh, 3.0, mats.metal)
			_ramp_rail(t + Vector3(-7.0, ry, 8.1), Vector3(1, 0, 0), 10.0, fh)
			_ramp_rail(t + Vector3(-5.0, ry + 1.0, 4.68), Vector3(1, 0, 0), 8.0, fh - 1.0)
		else:
			_ramp(t + Vector3(7.0, ry, -6.5), Vector3(-1, 0, 0), 10.0, fh, 3.0, mats.metal)
			_ramp_rail(t + Vector3(7.0, ry, -8.1), Vector3(-1, 0, 0), 10.0, fh)
			_ramp_rail(t + Vector3(5.0, ry + 1.0, -4.68), Vector3(-1, 0, 0), 8.0, fh - 1.0)
		_light(t + Vector3(-4.0, y + 3.2, 0.0), Color(1.0, 0.35, 0.6), 0.9, 9.0)
	# columns up all four storeys, and stubs with rebar above the top
	var top: float = Spine.FLOORS * fh
	for x in [-hw + 0.3, 0.0, hw - 0.3]:
		for z in [-hw + 0.3, 0.0, hw - 0.3]:
			if x == 0.0 and z == 0.0:
				continue
			_box(Vector3(0.6, top, 0.6), t + Vector3(x, top * 0.5, z), c)
			var stub := rng.randf_range(0.6, 3.5)
			_box(Vector3(0.6, stub, 0.6), t + Vector3(x, top + stub * 0.5, z), c)
			for r in 3:
				_rod(t + Vector3(x + rng.randf_range(-0.2, 0.2), top + stub, z), t + Vector3(x + rng.randf_range(-0.4, 0.4), top + stub + rng.randf_range(0.6, 1.4), z + rng.randf_range(-0.3, 0.3)), 0.02, mats.metal_dark, false)
	var name_l := Label3D.new()
	name_l.text = "HALVORSEN"
	name_l.font_size = 96
	name_l.pixel_size = 0.012
	name_l.modulate = Color(0.55, 0.5, 0.45)
	name_l.shaded = true
	name_l.position = t + Vector3(0, fh - 0.9, hw + 0.05)
	deco.add_child(name_l)
	# a human ammo cache at the foot of the tower
	_ammo_cache("human", t + Vector3(-hw - 3.0, FLOOR_Y, 0.0), PI / 2)


## A 1 m rail along a ramp's open side (`side_at` is its bottom end).
func _ramp_rail(side_at: Vector3, dir: Vector3, run: float, rise: float) -> void:
	var length := sqrt(run * run + rise * rise)
	var angle := atan2(rise, run)
	var yaw := atan2(-dir.x, -dir.z)
	var b := _box(Vector3(0.15, 1.0, length), side_at + dir * run * 0.5 + Vector3.UP * (rise * 0.5 + 0.5), mats.metal_dark)
	b.basis = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, angle)


## Relay masts on the uplinks' high ground.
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


## Weak floors: a cracked slab of road over each pit, a collider (not under
## nav_region: _extend_nav_source() adds it to the bake, and a rebake leaves
## it out once it's gone), cracks, and cones round it.
func _weak_floors() -> void:
	if not mats.has("weak"):
		mats["weak"] = Shaders.structure_material(Color(0.09, 0.09, 0.09), Color(0.2, 0.2, 0.19), 0.3, 0.35, 0.9, 0.0, 0.08, 3.0, cover_color)
		mats["crack"] = _std("crack", Color(0.01, 0.01, 0.01), 1.0)
	var holder := Node3D.new()
	holder.name = "WeakFloors"
	add_child(holder)
	for w in WEAK:
		var id: String = w[0]
		var r: Rect2 = w[1]
		var plug := Rect2(r.position - Vector2.ONE, r.size + Vector2.ONE * 2.0)
		var ctr := plug.get_center()
		var top := 0.02
		var depth := WEAK_DEPTH + 0.3
		var size := Vector3(plug.size.x, depth + top, plug.size.y)
		var at := Vector3(ctr.x, top - size.y * 0.5, ctr.y)
		var body := StaticBody3D.new()
		body.name = "Weak_" + id
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = size
		cs.shape = sh
		body.add_child(cs)
		var mi := MeshInstance3D.new()
		mi.mesh = m_box
		mi.scale = size
		mi.material_override = mats.weak
		body.add_child(mi)
		body.position = at
		holder.add_child(body)
		# cracks across it (children, so they go with it)
		var crng := RandomNumberGenerator.new()
		crng.seed = hash(id)
		for k in 9:
			var p := Vector3(crng.randf_range(-plug.size.x * 0.4, plug.size.x * 0.4), size.y * 0.5 + 0.005, crng.randf_range(-plug.size.y * 0.4, plug.size.y * 0.4))
			var crack := MeshInstance3D.new()
			crack.mesh = m_box
			crack.material_override = mats.crack
			crack.position = p
			crack.rotation.y = crng.randf() * TAU
			crack.scale = Vector3(crng.randf_range(0.05, 0.12), 0.012, crng.randf_range(1.5, 4.0)) / size
			crack.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.add_child(crack)
		var faces := BoxMesh.new()
		faces.size = size
		var tri := faces.get_faces()
		var xf := Transform3D(Basis.IDENTITY, at)
		for i in tri.size():
			tri[i] = xf * tri[i]
		weak_floors[id] = {"id": id, "rect": plug, "top": top, "body": body, "faces": tri, "collapsed": false,
			"ramp": w[2]}
		# cones and tape at the corners, on the sidewalk side
		for s in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			var cp := Vector3(ctr.x + s.x * (plug.size.x * 0.5 + 0.4), 0.0, ctr.y + s.y * (plug.size.y * 0.5 + 0.4))
			_batch(m_cone, mats.sign, Transform3D(Basis.from_scale(Vector3(0.18, 0.6, 0.18)), cp + Vector3.UP * 0.3), Color(0.95, 0.35, 0.05))
		_occupy(ctr, plug.size * 0.5 + Vector2.ONE)


## The bake reads colliders as surfaces, so the ground inside every closed
## building block (and every roof) baked as a navmesh island. Spawns snapped
## to the nearest navmesh then dropped enemies inside the outer ring's
## blocks. No island is bigger than a block (~1500 m² once eroded), and
## everything that's meant to be walkable joins up into one mesh, so drop the
## islands under NAV_ISLAND m².
const NAV_ISLAND := 2500.0


func _nav_mesh(agent: Dictionary) -> NavigationMesh:
	var nm := super(agent)
	nm.region_min_size = sqrt(NAV_ISLAND) / nm.cell_size
	return nm


func _extend_nav_source(src: NavigationMeshSourceGeometryData3D) -> void:
	nav_clean = NavigationMeshSourceGeometryData3D.new()
	nav_clean.merge(src)
	for id in weak_floors:
		src.add_faces(weak_floors[id].faces, Transform3D.IDENTITY)


## A weak floor gives way: its slab goes, debris drops into the pit, and the
## navmesh rebakes without it (both maps, on worker threads; the old one
## serves until the new one is in).
func collapse_floor(id: String) -> void:
	var w: Dictionary = weak_floors.get(id, {})
	if w.is_empty() or w.collapsed:
		return
	w.collapsed = true
	var r: Rect2 = w.rect
	var body: Node3D = w.body
	if is_instance_valid(body):
		body.queue_free()
	var drng := RandomNumberGenerator.new()
	drng.seed = hash(id) + 7
	for k in 7:
		var p := Vector2(drng.randf_range(r.position.x + 1.5, r.end.x - 1.5), drng.randf_range(r.position.y + 1.5, r.end.y - 1.5))
		var gy := height_at(p.x, p.y)
		_deco_mesh(m_box, mats.weak, Vector3(p.x, gy + 0.2, p.y), Vector3(drng.randf_range(1.5, 3.0), 0.3, drng.randf_range(1.2, 2.5)),
			Vector3(drng.randf_range(-0.4, 0.4), drng.randf() * TAU, drng.randf_range(-0.4, 0.4)))
	print("MERIDIAN floor %s collapsed" % id)
	rebake_nav()


## Rebake both navmeshes from the parsed geometry plus the plugs still
## standing.
func rebake_nav() -> void:
	if _baking > 0:
		_bake_again = true
		return
	var src := NavigationMeshSourceGeometryData3D.new()
	src.merge(nav_clean)
	for id in weak_floors:
		if not weak_floors[id].collapsed:
			src.add_faces(weak_floors[id].faces, Transform3D.IDENTITY)
	_baking = nav_maps.size()
	for i in nav_maps.size():
		var nm := _nav_mesh(NAV_AGENTS[i])
		NavigationServer3D.bake_from_source_geometry_data_async(nm, src, _on_baked.bind(i, nm))


func _on_baked(i: int, nm: NavigationMesh) -> void:
	_finish_bake.call_deferred(i, nm)


func _finish_bake(i: int, nm: NavigationMesh) -> void:
	if not is_inside_tree():
		return
	nav_maps[i].region.navigation_mesh = nm
	nav_maps[i].mesh = nm
	_baking -= 1
	if _baking == 0:
		rebakes += 1
		print("MERIDIAN navmesh rebaked (%d)" % rebakes)
		if _bake_again:
			_bake_again = false
			rebake_nav()


## Fire in the burning buildings and wrecks (the arcade's are its own).
func _fire_sites() -> void:
	for f in FIRES.slice(2):
		var p: Vector3 = f[0]
		_wreck_fire(Vector3(p.x, height_at(p.x, p.z) + 0.7, p.z))
	# a burnt-out bus across the west street, still burning
	_bus(Vector3(-157.5, 0, -40), 0.12)


## Keep props off the hives' growths, the sites and the holdout ring.
func _objective_sites() -> void:
	for p in [SITE_HEART, SQUARE_HEART, CRATER_HEART]:
		_occupy(Vector2(p.x, p.z), Vector2(4, 4))
	for p in SITE_PODS + SQUARE_PODS + CRATER_PODS + SITE_ALARMS + SQUARE_ALARMS + CRATER_ALARMS + [POD_STREET]:
		_occupy(Vector2(p.x, p.z), Vector2(2.5, 2.5))
	for p in [CACHE_GARAGE, CACHE_DEPOT, INTEL_LZ, INTEL_PRECINCT, INTEL_SITE, INTEL_CRATER, INTEL_SQUARE]:
		_occupy(Vector2(p.x, p.z), Vector2(2.0, 2.0))
	_occupy(Vector2(HOLDOUT.x, HOLDOUT.z), Vector2(6, 6))
	for b in [Vector2(-132, 132), Vector2(132, 132), Vector2(-132, -132), Vector2(-44, 132), Vector2(132, -132)]:
		_occupy(b, Vector2(17, 17))


# ---------------------------------------------------------------- streets

## Lane dashes down the open streets (not over the weak floors).
func _markings() -> void:
	for seg in open_segments():
		var a: Vector2 = seg[0]
		var b: Vector2 = seg[1]
		var dir := (b - a).normalized()
		var t := 7.0
		while t < 38.0:
			var p := a + dir * t
			t += 6.0
			if _on_weak(p, 1.0):
				continue
			_batch(m_box, mats.paint, _bxf(Vector3(0.16, 0.02, 3.0), Vector3(p.x, 0.012, p.y), 0.0 if absf(dir.y) > 0.5 else PI / 2), Color(1, 1, 1), false)


func _on_weak(p: Vector2, margin: float) -> bool:
	for w in WEAK:
		if (w[1] as Rect2).grow(margin + 1.0).has_point(p):
			return true
	return false


## Abandoned cars along the open streets (parked against the curb, so a
## bulwark always has the middle of the road), a few burnt out.
func _streets() -> void:
	for seg in open_segments():
		var a: Vector2 = seg[0]
		var b: Vector2 = seg[1]
		var dir := (b - a).normalized()
		var side := Vector2(-dir.y, dir.x)
		for k in rng.randi_range(0, 2):
			var t := rng.randf_range(10.0, 34.0)
			var s := -1.0 if rng.randf() < 0.5 else 1.0
			var p := a + dir * t + side * s * 3.6
			if _on_weak(p, 3.0) or not _is_free(p, 1.5):
				continue
			var yaw := atan2(dir.x, dir.y) + (PI if rng.randf() < 0.5 else 0.0) + rng.randf_range(-0.08, 0.08)
			var kind := "burnt" if rng.randf() < 0.15 else ("taxi" if rng.randf() < 0.12 else "car")
			_car(Vector3(p.x, 0, p.y), yaw, paints[rng.randi() % paints.size()], kind)
	# the pod's impact threw these
	_car(Vector3(31.5 + CRASH_O.x, 0, 9.5), 2.2, paints[2], "burnt", PI / 2)
	_car(Vector3(34 + CRASH_O.x, 0, -9), 0.9, paints[1], "car", PI)
	# police lines at the gates into the centre (gaps wide enough to pass)
	_jersey(Vector3(-27, 0, -70), Vector3(-25, 0, -70))
	_jersey(Vector3(84, 0, -27), Vector3(84, 0, -25))
	_jersey(Vector3(-84, 0, 25), Vector3(-84, 0, 27))
	_jersey(Vector3(25, 0, 70), Vector3(27, 0, 70))
	for p in [Vector3(-19, 0, -72), Vector3(84, 0, -18), Vector3(-84, 0, 18), Vector3(18, 0, 72)]:
		_sawhorse(Vector3(p.x, height_at(p.x, p.z), p.z), rng.randf() * TAU, rng.randf() < 0.5)


## A sodium light halfway down each open street, alternating sides.
func _streetlights() -> void:
	var k := 0
	for seg in open_segments():
		var a: Vector2 = seg[0]
		var b: Vector2 = seg[1]
		var dir := (b - a).normalized()
		var side := Vector2(-dir.y, dir.x) * (1.0 if k % 2 == 0 else -1.0)
		k += 1
		var p := (a + b) * 0.5 + dir * 4.0 + side * (ROAD + 1.2)
		if not _is_free(p, 0.5):
			continue
		_streetlight(Vector3(p.x, 0, p.y), Vector3(-side.x, 0, -side.y).normalized(), rng.randf() < 0.18)


## Explosive barrels by the weak floors (shoot one and the road goes) and
## round the hives.
func _barrels() -> void:
	var pts: Array = []
	for w in WEAK:
		var r: Rect2 = w[1]
		var up: Vector2 = w[2]
		var side := Vector2(up.y, up.x).abs()
		var p := r.get_center() + side * (r.size.dot(side) * 0.5 + 2.2)
		pts.append(Vector3(p.x, 0, p.y))
	pts.append_array([Vector3(-114, 0, -14), Vector3(-17, 0, -125), Vector3(116, 0, 15), Vector3(-26, 0, 30), Vector3(60, 0, -26)])
	_barrels_at(pts)


## Rubble round craters, mounds and the ruin; litter down the streets.
func _debris() -> void:
	var chunk := m_box
	for c in craters + mounds:
		var ctr: Vector2 = c[0]
		var rad: float = c[1]
		for k in int(rad * 6):
			var a := rng.randf() * TAU
			var d := rng.randf_range(rad * 0.4, rad * 1.5)
			var p := ctr + Vector2(sin(a), cos(a)) * d
			var s := rng.randf_range(0.15, 0.7)
			var xf := Transform3D(Basis.from_euler(Vector3(rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU)) * Basis.from_scale(Vector3(s, s * rng.randf_range(0.4, 1.0), s * rng.randf_range(0.6, 1.4))), Vector3(p.x, height_at(p.x, p.y) + s * 0.15, p.y))
			_batch(chunk, mats.rubble if rng.randf() < 0.6 else mats.concrete, xf)
	for k in _count(140):
		var p := Vector2(rng.randf_range(-158, 158), rng.randf_range(-158, 158))
		if _covered(p) or not _is_free(p, 0.6) or _on_weak(p, 0.5):
			continue
		var s := rng.randf_range(0.08, 0.35)
		var xf := Transform3D(Basis.from_euler(Vector3(rng.randf() * 0.4, rng.randf() * TAU, rng.randf() * 0.4)) * Basis.from_scale(Vector3(s * 2.0, s * 0.5, s * 1.4)), Vector3(p.x, height_at(p.x, p.y) + s * 0.15, p.y))
		_batch(chunk, mats.rubble, xf, Color(1, 1, 1), false)


# ---------------------------------------------------------------- data

## Named places every enemy size must be able to walk between
## (tests/zonetest.gd), and where --at=<name> can start the player.
func pois() -> Dictionary:
	var d := {"landing": LANDING + Vector3(0, 0, -4), "holdout": PARK_HOLD + Vector3(0, 0, -4), "precinct": HOLDOUT + Vector3(0, 0, 4),
		"hive approach": Vector3(-110, 0, -40), "ruins": SITE_C + Vector3(4, 0, 6), "site heart": SITE_HEART + Vector3(0, 0, 3.5),
		"square": SQUARE + Vector3(0, 0, 9), "square heart": SQUARE_HEART + Vector3(0, 0, 3.5),
		"crater": CRATER + Vector3(-6, 0, 10), "crater heart": CRATER_HEART + Vector3(0, 0, 3.5),
		"uplink west": UPLINK_W + Vector3(0, 0, 4), "uplink east": UPLINK_E + Vector3(0, 0, 4),
		"garage nest": NEST_GARAGE, "depot nest": NEST_DEPOT, "street pod": POD_STREET + Vector3(0, 0, 4),
		"garage cache": CACHE_GARAGE + Vector3(2, 0, 0), "depot cache": CACHE_DEPOT + Vector3(2, 0, 0),
		"lz recorder": INTEL_LZ + Vector3(0, 0, 2), "precinct recorder": INTEL_PRECINCT + Vector3(0, 0, 1.5),
		"site recorder": INTEL_SITE + Vector3(0, 0, 2), "crater recorder": INTEL_CRATER + Vector3(0, 0, 2),
		"square recorder": INTEL_SQUARE + Vector3(-1.5, 0, 0),
		"apex": SPINE + Vector3(-13, 0, 0), "apex approach": SPINE + Vector3(-22, 0, 30),
		"arcade": ARCADE + Vector3(0, 0, 18)}
	for i in SITE_ALARMS.size():
		d["site alarm %d" % i] = SITE_ALARMS[i] + Vector3(0, 0, 1.5)
	for i in SQUARE_ALARMS.size():
		d["square alarm %d" % i] = SQUARE_ALARMS[i] + Vector3(0, 0, 1.5)
	for i in CRATER_ALARMS.size():
		d["crater alarm %d" % i] = CRATER_ALARMS[i] + Vector3(0, 0, 1.5)
	for i in GATES.size():
		var g: Vector2i = GATES[i]
		d["gate %d" % i] = Vector3(g.x, 0, g.y)
	return d


## Squads (campaign/squad.gd). Tier 4: lancers on the rooftops round every
## hive and nest, two forced elites per hive core, bulwarks at the hearts.
## Facing: yaw 0 looks north (-z), PI south.
func squads() -> Array:
	var s := SITE_C
	var q := SQUARE
	var c := CRATER
	return [
		# the construction site (hive "ruins"): the gate on the street, the
		# site office roof's lancers, a patrol round the frame, the heart's guard
		{"id": "site_gate", "home": s + Vector3(10, 0, -4), "leash": 45.0, "members": [
			_m("trooper", Vector3(-114, 0, -8), PI * 0.5), _m("trooper", Vector3(-115.5, 0, 4), PI * 0.5),
			_m("stalker", Vector3(-112, 0, -2), PI * 0.5), _m("stalker", Vector3(-116, 0, 10), PI * 0.4),
			_m("howler", Vector3(-117, 0, -12), PI * 0.6)]},
		{"id": "site_roof", "home": Vector3(-143, 0, -8), "leash": 40.0, "members": [
			_m("lancer", Vector3(-143, 0, -12), PI * 0.5), _m("lancer", Vector3(-143, 0, -7), PI * 0.5),
			_m("lancer", Vector3(-143, 0, -2), PI * 0.5), _m("trooper", Vector3(-139, 0, 9), PI * 0.5)]},
		{"id": "site_patrol", "home": s, "leash": 45.0, "members": _patrol(["stalker", "trooper", "lancer"], [
			Vector3(-119.5, 0, -10), Vector3(-121, 0, 9), Vector3(-138, 0, 14.5), Vector3(-139, 0, -16)])},
		{"id": "site_core", "home": SITE_HEART, "leash": 45.0, "members": [
			_m("bulwark", Vector3(-128, 0, -9), PI * 0.5),
			_m("trooper", Vector3(-131, 0, -11.5), PI * 0.5).merged({"elite": "warden"}),
			_m("lancer", Vector3(-130, 0, -5), PI * 0.5).merged({"elite": "regenerating"}),
			_m("stalker", Vector3(-126, 0, -14), PI * 0.6), _m("trooper", Vector3(-138, 0, -6), PI * 0.5)]},
		# Meridian Square: a gate on the south street, lancers on the shop
		# roofs behind, a patrol round the fountain, the heart's guard
		{"id": "square_gate", "home": q + Vector3(0, 0, 12), "leash": 45.0, "members": [
			_m("trooper", q + Vector3(-6, 0, 12), PI), _m("trooper", q + Vector3(6, 0, 12), PI),
			_m("stalker", q + Vector3(0, 0, 14), PI), _m("stalker", q + Vector3(12, 0, 8), PI * 0.8),
			_m("howler", q + Vector3(-11, 0, 9), PI)]},
		{"id": "square_roof", "home": Vector3(-5, 0, -143), "leash": 40.0, "members": [
			_m("lancer", Vector3(-11, 0, -144), PI), _m("lancer", Vector3(-4, 0, -144), PI),
			_m("lancer", Vector3(2, 0, -145), PI), _m("trooper", Vector3(-8, 0, -144.5), PI)]},
		{"id": "square_patrol", "home": q, "leash": 45.0, "members": _patrol(["stalker", "trooper", "lancer"], [
			q + Vector3(-10, 0, 9.5), q + Vector3(10, 0, 9.5), q + Vector3(10, 0, -4), q + Vector3(-10, 0, -4)])},
		{"id": "square_core", "home": SQUARE_HEART, "leash": 45.0, "members": [
			_m("bulwark", SQUARE_HEART + Vector3(0, 0, 4), PI),
			_m("trooper", SQUARE_HEART + Vector3(5, 0, 3), PI).merged({"elite": "warden"}),
			_m("trooper", SQUARE_HEART + Vector3(-5, 0, 3), PI).merged({"elite": "reflective"}),
			_m("stalker", SQUARE_HEART + Vector3(8, 0, 0), PI * 0.8), _m("lancer", SQUARE_HEART + Vector3(-8, 0, 1), PI)]},
		# the crater: its guard round the rim (lancers on the rubble), and the
		# heart's guard by the tower
		{"id": "crater_guard", "home": c, "leash": 45.0, "members": [
			_m("trooper", c + Vector3(-8, 0, -12), PI * 0.5), _m("trooper", c + Vector3(-8, 0, 13), PI * 0.5),
			_m("stalker", c + Vector3(-9, 0, 0), PI * 0.5), _m("stalker", c + Vector3(4, 0, 13), PI * 0.6),
			_m("howler", c + Vector3(-6, 0, 6), PI * 0.5)]},
		{"id": "crater_lancers", "home": Vector3(138, 0, -4), "leash": 40.0, "members": [
			_m("lancer", Vector3(138.5, 0, -6), PI * 0.5), _m("lancer", Vector3(137, 0, 2), PI * 0.5),
			_m("lancer", Vector3(130, 0, 14.5), PI * 0.6)]},
		{"id": "crater_core", "home": CRATER_HEART, "leash": 45.0, "members": [
			_m("bulwark", CRATER_HEART + Vector3(-5, 0, 0), PI * 0.5),
			_m("trooper", CRATER_HEART + Vector3(-4, 0, 3), PI * 0.5).merged({"elite": "regenerating"}),
			_m("lancer", CRATER_HEART + Vector3(-2, 0, -2), PI * 0.5).merged({"elite": "warden"}),
			_m("stalker", CRATER_HEART + Vector3(-8, 0, -2), PI * 0.5)]},
		# the nests: lancers on the garage and depot roofs
		{"id": "nest_garage", "home": NEST_GARAGE, "leash": 35.0, "members": [
			_m("lancer", NEST_GARAGE + Vector3(10, 0, -10), PI * 0.75), _m("lancer", NEST_GARAGE + Vector3(-8, 0, -10), PI),
			_m("lancer", NEST_GARAGE + Vector3(10, 0, 4), PI * 0.5), _m("trooper", NEST_GARAGE + Vector3(0, 0, -4), PI)]},
		{"id": "nest_depot", "home": NEST_DEPOT, "leash": 35.0, "members": [
			_m("lancer", NEST_DEPOT + Vector3(10, 0, 6), PI * 0.5), _m("lancer", NEST_DEPOT + Vector3(10, 0, -6), PI * 0.5),
			_m("lancer", NEST_DEPOT + Vector3(0, 0, 8), PI), _m("stalker", NEST_DEPOT + Vector3(4, 0, 0), PI * 0.5)]},
		# the seed pod in the street, and its guard
		{"id": "pod_guard", "home": POD_STREET, "leash": 35.0, "members": [
			_m("stalker", POD_STREET + Vector3(5, 0, -2), PI), _m("stalker", POD_STREET + Vector3(-5, 0, -2), PI),
			_m("trooper", POD_STREET + Vector3(0, 0, 3), PI), _m("lancer", POD_STREET + Vector3(10, 0, 0), PI)]},
		# sentries on the uplinks' approaches
		{"id": "uplink_east_sentries", "home": Vector3(110, 0, 122), "leash": 30.0, "members": [
			_m("sentry", Vector3(112, 0, 118), PI * 0.5), _m("sentry", Vector3(112, 0, 128), PI * 0.5)]},
		{"id": "uplink_west_sentries", "home": Vector3(-110, 0, 130), "leash": 30.0, "members": [
			_m("sentry", Vector3(-112, 0, 124), -PI * 0.5), _m("sentry", Vector3(-112, 0, 136), -PI * 0.5)]},
		# patrols down the streets between objectives
		{"id": "centre_patrol", "home": Vector3(0, 0, -22), "leash": 40.0, "members": _patrol(["trooper", "trooper", "stalker"], [
			Vector3(-22, 0, -44), Vector3(-22, 0, 22), Vector3(22, 0, 44), Vector3(22, 0, -44)])},
		{"id": "north_patrol", "home": Vector3(0, 0, -154), "leash": 40.0, "members": _patrol(["lancer", "trooper", "stalker"], [
			Vector3(-60, 0, -154), Vector3(0, 0, -154), Vector3(60, 0, -154)])},
		{"id": "east_patrol", "home": Vector3(154, 0, 66), "leash": 40.0, "members": _patrol(["trooper", "stalker", "stalker"], [
			Vector3(154, 0, 22), Vector3(154, 0, 66), Vector3(154, 0, 110)])},
		{"id": "west_patrol", "home": Vector3(-154, 0, -22), "leash": 40.0, "members": _patrol(["trooper", "lancer", "stalker"], [
			Vector3(-154, 0, -66), Vector3(-154, 0, -22), Vector3(-154, 0, 22)])},
		{"id": "south_camp", "home": Vector3(-66, 0, 110), "leash": 40.0, "members": [
			_m("trooper", Vector3(-66, 0, 106), PI), _m("stalker", Vector3(-62, 0, 112), PI * 0.6),
			_m("bulwark", Vector3(-70, 0, 114), PI)]},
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
# campaign.gd prefixes ids with "meridian.<kind>." ("ruins" -> meridian.hive.ruins).

func hives() -> Array:
	return [
		{"id": "ruins", "title": "Site Hive", "center": SITE_C + Vector3(0, 0, -9), "radius": 30.0, "heart": SITE_HEART,
			"pods": SITE_PODS, "alarms": SITE_ALARMS, "squads": ["site_gate", "site_roof", "site_patrol", "site_core"],
			"outpost": {"name": "Site Outpost", "at": Vector3(-112, 0, -4)}},
		{"id": "square", "title": "Square Hive", "center": SQUARE + Vector3(0, 0, -2), "radius": 30.0, "heart": SQUARE_HEART,
			"pods": SQUARE_PODS, "alarms": SQUARE_ALARMS, "squads": ["square_gate", "square_roof", "square_patrol", "square_core"],
			"outpost": {"name": "Square Outpost", "at": Vector3(0, 0, -118)}},
		{"id": "crater", "title": "Crater Hive", "center": CRATER, "radius": 30.0, "heart": CRATER_HEART,
			"pods": CRATER_PODS, "alarms": CRATER_ALARMS, "squads": ["crater_guard", "crater_lancers", "crater_core"],
			"outpost": {"name": "Crater Outpost", "at": Vector3(112, 0, 8)}},
	]


## Mercer Park, a minor holdout near the landing zone (two waves at tier 2),
## and Precinct 14, the capstone: three tier-4 waves through six breaches in
## the streets round the precinct block.
func holdouts() -> Array:
	return [
		{"id": "park", "title": "Mercer Park", "center": PARK_HOLD, "radius": 18.0, "waves": 2, "breaches": 4, "tier": 1,
			"revealed": true, "outpost": {"name": "Park Outpost", "at": PARK_HOLD + Vector3(0, 0, -6)}},
		{"id": "precinct", "title": "Precinct 14", "center": HOLDOUT, "radius": HOLDOUT_R, "waves": 3, "breaches": 6, "tier": 3,
			"capstone": true, "revealed": true, "outpost": {"name": "Precinct 14", "at": Vector3(0, 0, 10), "pad": true}},
	]


func uplinks() -> Array:
	return [
		{"id": "west", "title": "West Uplink", "center": UPLINK_W, "revealed": true,
			"reveals": ["hive.ruins", "nest.depot", "cache.depot", "intel.site", "hive.square", "intel.square"],
			"approaches": [Vector3(-110, 0, 154), Vector3(-154, 0, 110), Vector3(-110, 0, 88)],
			"waves": [["stalker", "stalker", "lancer"], ["trooper", "stalker", "lancer"], ["trooper", "trooper", "lancer", "stalker"]]},
		{"id": "east", "title": "East Uplink", "center": UPLINK_E, "revealed": true,
			"reveals": ["hive.crater", "intel.crater", "pod.street", "intel.precinct"],
			"approaches": [Vector3(110, 0, 154), Vector3(154, 0, 110), Vector3(110, 0, 88)],
			"waves": [["stalker", "stalker", "lancer"], ["trooper", "stalker", "lancer"], ["trooper", "trooper", "lancer", "stalker"]]},
	]


func sites() -> Array:
	return [
		{"id": "landing", "kind": "intel", "title": "Landing Zone Recorder", "center": INTEL_LZ, "revealed": true,
			"reveals": ["nest.garage", "cache.garage"], "text": [
				"COMMAND: Meridian, this is Command. You're on the ground in what's left of the city.",
				"COMMAND: Precinct 14 still has the only long-range array for two hundred klicks. Hold it and we can track the Hulk.",
				"COMMAND: Thorn on every rooftop. Their lancers own the high ground here, so take it back a roof at a time.",
				"COMMAND: And watch the streets over the metro. They're hollow. Anything heavy goes straight through."]},
		{"id": "precinct", "kind": "intel", "title": "Precinct Duty Log", "center": INTEL_PRECINCT, "text": [
			"LT. ABARA: Precinct 14, duty log. We held the yard four nights. The fifth they came up the streets all at once.",
			"LT. ABARA: The array caught it before the power went: a contact in high orbit, kilometres long. Thorn. Alive.",
			"LT. ABARA: It's steering. Every pod that comes down is a seed off that thing. If anyone hears this, it's called the Hulk."]},
		{"id": "site", "kind": "intel", "title": "Foreman's Recorder", "center": INTEL_SITE, "reveals": ["cache.depot"], "text": [
			"FOREMAN DIAS: Crane cab, day three. They nest in the frame now. Can't get down.",
			"FOREMAN DIAS: The heavy ones won't cross the road by the depot. Ground's hollow, metro under it. They know.",
			"FOREMAN DIAS: Left the depot keys on the roof. Supplies up there, if you can get past what's watching it."]},
		{"id": "square", "kind": "intel", "title": "Square Recorder", "center": INTEL_SQUARE, "text": [
			"PARAMEDIC LIN: We set up triage in the square. The pod came down east of here and the sky went pink.",
			"PARAMEDIC LIN: Something big passed over at dawn, low enough to block the sun. No engines. It was breathing.",
			"PARAMEDIC LIN: They're carrying people toward the crater. I don't know what for. I'm going after them."]},
		{"id": "crater", "kind": "intel", "title": "Crater Survey", "center": INTEL_CRATER, "reveals": ["apex.spine"], "text": [
			"DR. OKONJO: Survey of the impact site. The seed drove a root into the Halvorsen tower and it's climbing.",
			"DR. OKONJO: We're calling it the Spine. It's a mast: it's signalling up, to the Hulk, on a cycle. Feeding it a map.",
			"DR. OKONJO: The core's at the top. The tendrils guard each floor. Cut the roots and the core is soft. Kill it and the Hulk goes deaf here."]},
		{"id": "garage", "kind": "nest", "title": "Garage Lancer Nest", "center": NEST_GARAGE, "squads": ["nest_garage"]},
		{"id": "depot", "kind": "nest", "title": "Depot Lancer Nest", "center": NEST_DEPOT, "squads": ["nest_depot"]},
		{"id": "street", "kind": "pod", "title": "Street Seed Pod", "center": POD_STREET, "squads": ["pod_guard"]},
		{"id": "garage", "kind": "cache", "title": "Garage Roof Cache", "center": CACHE_GARAGE},
		{"id": "depot", "kind": "cache", "title": "Depot Roof Cache", "center": CACHE_DEPOT},
	]


## The Spine (campaign/bosses/spine.gd) up the Halvorsen tower. Hidden until
## the Crater Survey plays.
func apex() -> Dictionary:
	return {"id": "spine", "title": "The Spine", "center": SPINE, "radius": APEX_R, "boss": "spine", "yaw": 0.0,
		"unlock": "grapple", "cores": 12}


func outposts() -> Array:
	return [{"id": "landing", "name": "Landing Zone", "at": LANDING + Vector3(0, 0, -4), "pad": true}]


# ---------------------------------------------------------------- world

## Blight pockets: the five pockets, each owned by the hive or site that
## holds it (the centre by the precinct's holdout).
func blight_pockets() -> Array:
	return [
		{"id": "west", "name": "Construction site", "hive": "hive.ruins", "poly": [Vector2(-200, -200), Vector2(-88, -200),
			Vector2(-88, 200), Vector2(-200, 200)]},
		{"id": "north", "name": "Meridian Square", "hive": "hive.square", "poly": [Vector2(-88, -200), Vector2(88, -200),
			Vector2(88, -88), Vector2(-88, -88)]},
		{"id": "east", "name": "Crater", "hive": "hive.crater", "poly": [Vector2(88, -200), Vector2(200, -200),
			Vector2(200, 200), Vector2(88, 200)]},
		{"id": "south", "name": "Mercer Park", "hive": "pod.street", "poly": [Vector2(-88, 88), Vector2(88, 88),
			Vector2(88, 200), Vector2(-88, 200)]},
		{"id": "centre", "name": "Precinct", "hive": "holdout.precinct", "poly": [Vector2(-88, -88), Vector2(88, -88),
			Vector2(88, 88), Vector2(-88, 88)]},
	]


## Meridian's hazards (campaign/city_hazards.gd).
func weak_floor_list() -> Array:
	var out: Array = []
	for id in weak_floors:
		out.append(weak_floors[id])
	return out


func fires() -> Array:
	return FIRES


## The First Night (campaign/events.gd): at the landing zone.
func world_events() -> Dictionary:
	return {"first_night": {"outpost": "landing", "title": "First Night", "center": LANDING + Vector3(0, 0, -4),
		"radius": 14.0, "waves": 2, "breaches": 4}}


## The campaign map (campaign_ui.gd): the terrain alone shows nothing of a
## city, so draw the streets, pavements, park, raised roofs and buildings.
func render_map(px := 256) -> Image:
	var img := Image.create(px, px, false, Image.FORMAT_RGB8)
	var span := half + 8.0
	for py in px:
		for pxx in px:
			var x := -span + (pxx + 0.5) / px * span * 2.0
			var z := -span + (py + 0.5) / px * span * 2.0
			var i := _gi(clampi(int(round(x)), -grid_half, grid_half), clampi(int(round(z)), -grid_half, grid_half))
			var col := Color(0.2, 0.2, 0.21)
			if g_lawn[i] > 0.5:
				col = Color(0.22, 0.32, 0.17)
			elif g_roof[i] == 1:
				col = Color(0.42, 0.36, 0.3).lerp(Color(0.55, 0.5, 0.42), clampf(g_h[i] / 6.0, 0.0, 1.0))
			elif g_h[i] > 0.1:
				col = Color(0.36, 0.36, 0.35)
			elif g_h[i] < -0.5 or g_rub[i] > 0.6:
				col = Color(0.3, 0.27, 0.22)
			if _covered(Vector2(x, z)):
				col = Color(0.5, 0.47, 0.44)
				# shade the south-east edges so blocks read as raised
				if not _covered(Vector2(x - 1.5, z - 1.5)):
					col = col.lightened(0.15)
				elif not _covered(Vector2(x + 1.5, z + 1.5)):
					col = col.darkened(0.3)
			if absf(x) > half or absf(z) > half:
				col = col * 0.45
			img.set_pixel(pxx, py, Color(col.r, col.g, col.b))
	return img
