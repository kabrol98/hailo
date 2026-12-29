extends "res://scripts/levels/desert.gd"
## Campaign zone: the desert, tier 2. One canyon, corner to corner across the
## 400 m square, from the player's own crashed dropship in the south-west to
## the Lancer Spire's mesa in the north-east. It splits round two tables of
## rock and rejoins at the Desert Relay (the wave map's walled station, at the
## origin). Cliff paths run along both walls 10-13 m up, joined by natural
## arches; a pumping station climbs the south wall from the floor to the path.
##
## Shape: `floors` are the canyon's reaches (a line, its half width and height),
## `shelves` the cliff paths (a line picks the stretch of wall, the shelf then
## hugs it), and all else is plateau nobody reaches. _raw_height() steps the
## ground at each edge, and environment/canyon_walls.gd stands sculpted rock in
## front of every step.
##
## Objectives (campaign/campaign.gd builds them): hives in the pumping station,
## the sandstone ruins and round the Heron; the relay holdout; uplinks on two
## cliff terraces; two sabotage sites; nests, a seed pod, caches and recorders
## along the way. Sandstorms roll through by day (campaign/hazards.gd), and the
## Spire's beam sweeps the open ground until it dies (campaign/spire_watch.gd).

const Nav = preload("res://scripts/nav.gd")
const Walls = preload("res://scripts/environment/canyon_walls.gd")
const Downed = preload("res://scripts/environment/downed.gd")
const Claws = preload("res://scripts/environment/thorn_claws.gd")
const Pumpworks = preload("res://scripts/environment/pumpworks.gd")

## The canyon: the second ground this zone has had (campaign.gd's saves).
const MAP_VERSION := 2
const ZONE_HALF := 200.0
const ZONE_GRID_HALF := 240

# Named places, for cutscenes and tests. y is the ground there.
## The player's own dropship, nose down where it stopped, and where they
## crawl out of it. Both look up the canyon at the Spire.
const CRASH := Vector3(-170, 11, 163)
const CRASH_YAW := 2.36
const LANDING := Vector3(-157, 11, 151)
## The Heron: a downed cargo lifter with a hold to walk into. The hold runs
## along local z from its open tail (+z) to the bulkhead; HERON_HOLD is the
## middle of its floor.
const HERON := Vector3(137, 2, -31)
const HERON_YAW := -1.95
const HERON_HOLD := Vector3(137, 2.95, -31)
## The Lancer Spire's mesa.
const APEX := Vector3(142, 0, -142)
const MESA_H := 22.0
## On the cliff path over the pumps: the whole canyon, the Spire at the end and
## the sky over it.
const FLEET_VIEW := Vector3(-24, 12.5, 157)
const FLEET_LOOK := Vector3(142, 40, -142)

## The Desert Relay: the holdout's beacon stands in the yard in front of the
## station, and the dropship pad south of it.
const RELAY := Vector3(0, 0, 8)
const HOLDOUT_R := 24.0
const PAD := Vector3(3, 0, 31)
## The sandstone ruins hive: heart behind the colonnade.
const RUINS_Z := Vector3(14, 0, -106)
const RUINS_HEART := Vector3(10, 0, -126)
const RUINS_PODS := [Vector3(34, 0, -104), Vector3(-8, 0, -100), Vector3(26, 0, -127)]
const RUINS_ALARMS := [Vector3(-5, 0, -116), Vector3(30, 0, -116)]
## The hive round the Heron.
const WRECK_Z := Vector3(126, 0, -34)
const WRECK_HEART := Vector3(122, 0, -49)
const WRECK_PODS := [Vector3(108, 0, -40), Vector3(140, 0, -50), Vector3(116, 0, -18)]
const WRECK_ALARMS := [Vector3(110, 0, -28), Vector3(133, 0, -54)]
## The pumping station hive: heart in the hall under the decks.
const PUMPS := Vector3(26, 0, 126)
const PUMPS_HEART := Vector3(30, 0, 127)
const PUMPS_PODS := [Vector3(12, 0, 118), Vector3(41, 0, 116), Vector3(20, 0, 129)]
const PUMPS_ALARMS := [Vector3(8, 0, 128), Vector3(42, 0, 127)]
## The uplinks, on terraces in the cliff paths.
const UPLINK_W := Vector3(-146, 0, 24)
const UPLINK_E := Vector3(92, 0, 15)
const APEX_R := 24.0
const MESA_R := 30.0
## The ramp winds up round the mesa: from RAMP_A (radians, east = 0, south =
## PI / 2) it climbs for RAMP_SWEEP.
const RING_R := 39.5
const RAMP_A := 2.75
const RAMP_SWEEP := 3.3
const PYLON_R := 13.0
const PYLON_BASE := Vector3(2.4, 0.9, 2.4)
## Sabotage: the spire's root conduits, and the hatchery that feeds the Heron's
## hive.
const SAB_ROOTS := Vector3(62, 0, -131)
const SAB_ROOTS_T := [Vector3(50, 0, -124), Vector3(66, 0, -140), Vector3(76, 0, -129)]
const SAB_HATCH := Vector3(78, 0, -11)
const SAB_HATCH_T := [Vector3(67, 0, -6), Vector3(80, 0, -20), Vector3(90, 0, -8)]
## Minor sites.
const NEST_N := Vector3(2, 0, -68)
const NEST_S := Vector3(8, 0, 95)
const POD_W := Vector3(-114, 0, 30)
const CACHE_W := Vector3(-150, 0, 2)
const CACHE_E := Vector3(77, 0, 82)
const INTEL_LZ := Vector3(-160, 0, 160)
const INTEL_RELAY := Vector3(16, 0, 32)
const INTEL_RUINS := Vector3(33, 0, -84)
const INTEL_WRECK := HERON_HOLD
const INTEL_PUMPS := Vector3(14, 7.0, 141)

## The canyon's reaches: [x, z, half width, height] along each.
var floors: Array = []
## Cliff paths: [x, z, width out from the edge below, height] along each.
var shelves: Array = []
## Circles whose edges keep to their radius: [centre, radius].
var steady: Array = []
## [from, to] trail segments (the trodden path mask)
var trails: Array = []
## The foot of every wall, from the tracer: [PackedVector2Array].
var foot: Array = []
## The tops of the two tables, as polygons: nobody walks there.
var tables: Array = []
var shape_noise := FastNoiseLite.new()

const BUCKET := 16.0
## How far from a reach the canyon still matters.
const REACH := 44.0
var _near := {}
var _near_shelf := {}


func _init() -> void:
	half = ZONE_HALF
	grid_half = ZONE_GRID_HALF
	chunk_size = 64.0
	# up to the Spire's mesa; the plateau (26 m and up) stays out of the bake
	nav_y = Vector2(-3.0, 25.0)
	grass_scale = 0.5
	player_spawn = LANDING + Vector3(0, 0.5, 0)


func _layout() -> void:
	_define_zones()
	_terrain()
	_bounds()
	_cliffs()
	_station()
	_towers()
	_yard()
	_barrels()
	_pad()
	_ruins(Vector3(RUINS_Z.x, height_at(RUINS_Z.x, RUINS_Z.z) - 0.05, RUINS_Z.z))
	_ruins_court()
	Pumpworks.new(self).build(Vector3(PUMPS.x - 2.0, 2.0, 146.0), 6.6)
	_wrecks()
	_uplink_masts()
	_spire_mesa()
	_objective_sites()
	_ledge_rocks()
	_wadi()
	_talus()
	_rocks()
	_hoodoos()
	_dead_trees()
	_cacti()
	_scrub()
	_grass()


# ---------------------------------------------------------------- terrain

func _define_zones() -> void:
	floors = [
		# the crash bowl, then the fork
		[[-166, 158, 19, 11], [-131, 137, 14.5, 8], [-98, 111, 15, 4.5]],
		# south: past the pumping station
		[[-98, 111, 15, 4.5], [-60, 128, 11, 3.5], [-18, 138, 13, 2.5], [26, 125, 23, 2], [58, 98, 12, 2], [63, 62, 11, 1.5], [40, 30, 14, 0.5], [0, 2, 38, 0]],
		# north: past the crater
		[[-98, 111, 15, 4.5], [-114, 72, 12, 4], [-114, 30, 20, 3], [-95, -6, 11, 2.5], [-56, -14, 12, 1], [0, 2, 38, 0]],
		# a slot through the rock between them
		[[-24, 30, 5.5, 0.3], [-35, 60, 5.5, 1.5], [-30, 92, 5, 2.5], [-38, 124, 6, 3]],
		# the north reach, by the ruins
		[[0, 2, 38, 0], [24, -34, 14, 0], [34, -68, 12, 1], [14, -106, 30, 2], [62, -131, 18, 3], [100, -140, 14, 4]],
		# the east reach, by the Heron
		[[0, 2, 38, 0], [44, -5, 13, 0], [78, -12, 17, 1], [124, -36, 26, 2], [146, -72, 12, 3], [142, -104, 14, 4]],
		# the basin round the Spire's mesa
		[[142, -142, 48, 4], [142.5, -142, 48, 4]],
	]
	shelves = [
		# the south wall, the canyon's whole length
		[[-116, 137, 7, 6], [-96, 135, 7, 7.5], [-62, 143, 7, 11], [-22, 156, 9, 12.5], [22, 152, 9, 11.5], [50, 134, 8, 12], [74, 104, 7.5, 13],
			[80, 62, 7.5, 12.5], [62, 27, 8, 11.5], [68, 12, 9, 12], [92, 12, 24, 12.5], [116, -4, 8, 13], [144, -8, 7.5, 13.5],
			[158, -34, 7.5, 12.5], [162, -64, 7.5, 9], [160, -84, 7.5, 6], [156, -97, 7.5, 4]],
		# the north wall, from the crater to the ruins
		[[-130, 84, 7, 4.2], [-133, 66, 7, 7], [-140, 40, 9, 11], [-146, 22, 26, 13], [-136, 4, 12, 13], [-110, -18, 8, 13], [-90, -23, 7.5, 13], [-56, -31, 7.5, 12],
			[-30, -40, 7.5, 12], [-4, -48, 8, 12.5], [6, -62, 20, 12.5], [-6, -82, 8, 12], [-20, -104, 8, 11], [-14, -128, 7.5, 9.5], [8, -140, 7.5, 7.5],
			[32, -142, 7.5, 5], [48, -144, 7.5, 3.2]],
		# the western table: over the south fork, down into the relay's yard
		[[-80, 101, 7, 4.6], [-64, 113, 7.5, 7], [-42, 118, 8, 10.5], [-20, 120, 8, 11], [4, 100, 16, 11.5], [38, 90, 8, 11.5], [48, 66, 8, 10.5],
			[37, 48, 8, 6.5], [26, 42, 8, 3], [12, 43, 8, 0.4]],
		# the eastern table: from the relay over the north reach to the basin
		[[45, -22, 8, 0.6], [40, -38, 8, 5.5], [48, -58, 8, 11], [50, -76, 9, 12], [48, -92, 8, 11.5], [62, -109, 8, 8.5], [84, -120, 7.5, 5], [98, -124, 7.5, 4]],
	]
	steady = [[Vector2(0, 2), 36.0], [Vector2(PUMPS.x, 125), 23.0], [Vector2(APEX.x, APEX.z), 50.0]]
	flat_zones = [
		[Vector2(0, 2), 34.0], [Vector2(PAD.x, PAD.z), 11.0], [Vector2(LANDING.x, LANDING.z), 6.0],
		[Vector2(RUINS_Z.x, RUINS_Z.z - 6), 24.0], [Vector2(WRECK_Z.x, WRECK_Z.z), 22.0], [Vector2(PUMPS.x, PUMPS.z), 22.0],
		[Vector2(SAB_ROOTS.x, SAB_ROOTS.z), 14.0], [Vector2(SAB_HATCH.x, SAB_HATCH.z), 13.0], [Vector2(POD_W.x, POD_W.z), 10.0],
		[Vector2(APEX.x, APEX.z), 50.0], [Vector2(HERON.x, HERON.z), 13.0],
	]
	trails = []
	for r in floors.slice(0, 6):
		for i in r.size() - 1:
			trails.append([Vector2(r[i][0], r[i][1]), Vector2(r[i + 1][0], r[i + 1][1])])
	# entrances for wave spawns in tests
	for p in [Vector3(-60, 0, 128), Vector3(60, 0, 80), Vector3(-112, 0, 60), Vector3(34, 0, -68)]:
		spawn_points.append(p)
	# the dry riverbed runs down the north reach into the yard's edge
	wadi_pts = [Vector2(96, -146), Vector2(72, -146), Vector2(46, -138), Vector2(40, -118), Vector2(42, -98), Vector2(36, -72), Vector2(30, -48), Vector2(33, -30)]
	dune_noise.seed = 141
	dune_noise.frequency = 0.03
	dune_noise.fractal_octaves = 3
	hnoise2.seed = 15
	hnoise2.frequency = 0.15
	cliff_noise.seed = 177
	cliff_noise.frequency = 0.03
	cliff_noise.fractal_octaves = 4
	shape_noise.seed = 612
	shape_noise.frequency = 0.034
	shape_noise.fractal_octaves = 2
	_near = _buckets(floors, REACH, 2)
	_near_shelf = _buckets(shelves, 42.0, -1)


## Segments near each BUCKET square: {cell: [[ax, az, bx, bz, a2, b2, a3, b3]]}.
func _buckets(chains: Array, reach: float, widen: int) -> Dictionary:
	var out := {}
	for c in chains:
		for i in c.size() - 1:
			var a: Array = c[i]
			var b: Array = c[i + 1]
			var seg := [Vector2(a[0], a[1]), Vector2(b[0], b[1]), float(a[2]), float(b[2]), float(a[3]), float(b[3])]
			var r := reach + (maxf(a[2], b[2]) if widen >= 0 else 0.0)
			var lo := Vector2(minf(a[0], b[0]) - r, minf(a[1], b[1]) - r) / BUCKET
			var hi := Vector2(maxf(a[0], b[0]) + r, maxf(a[1], b[1]) + r) / BUCKET
			for iz in range(floori(lo.y), floori(hi.y) + 1):
				for ix in range(floori(lo.x), floori(hi.x) + 1):
					var key := ix * 1000 + iz
					if not out.has(key):
						out[key] = []
					out[key].append(seg)
	return out


## The canyon at `p`: [metres outside the floor's edge (negative on it), the
## floor's height, metres outside the cliff path (or the floor), the path's
## height].
func shape(p: Vector2) -> Array:
	var key := floori(p.x / BUCKET) * 1000 + floori(p.y / BUCKET)
	var f := REACH
	var fh := 4.0
	var near: Array = _near.get(key, [])
	if not near.is_empty():
		var ws := 0.0
		var hs := 0.0
		var wide := 12.0
		var ds := PackedFloat32Array()
		var hts := PackedFloat32Array()
		for s in near:
			var a: Vector2 = s[0]
			var ab: Vector2 = s[1] - a
			var t := clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
			var r := lerpf(s[2], s[3], t)
			var d := p.distance_to(a + ab * t) - r
			ds.append(d)
			hts.append(lerpf(s[4], s[5], t))
			if d < f:
				f = d
				wide = r
		for i in ds.size():
			var w := 1.0 / pow(maxf(ds[i] - f, 0.0) + 2.0, 4.0)
			ws += w
			hs += w * hts[i]
		fh = hs / ws
		if f < 20.0:
			var calm := 1.0
			for c in steady:
				calm = minf(calm, smoothstep(c[1] + 2.0, c[1] + 16.0, p.distance_to(c[0])))
			f += (shape_noise.get_noise_2dv(p) * 6.0 + hnoise2.get_noise_2dv(p * 0.8) * 1.3) * calm * clampf((wide - 2.0) / 12.0, 0.3, 1.0)
	# the mesa stands in its basin, its ramp a shelf round it
	var m := p - Vector2(APEX.x, APEX.z)
	var md := m.length()
	if md < 46.0:
		var turn := fposmod(m.angle() - RAMP_A, TAU)
		var up := clampf(turn / RAMP_SWEEP, 0.0, 1.0)
		# past the top, and just short of the foot, the wall is the mesa's own
		var on := turn < RAMP_SWEEP + 0.16
		# (which stands out as a buttress there and falls back over 30 degrees)
		var foot := lerpf(RING_R, MESA_R, smoothstep(0.0, 0.55, turn - RAMP_SWEEP - 0.16))
		# (ragged, but not where the ramp's own wall takes over at its foot)
		var rag := shape_noise.get_noise_2dv(p * 1.6) * 1.6 * smoothstep(0.0, 0.5, TAU - turn)
		return [maxf(f, foot + rag - md), 4.0, MESA_R - md if on else foot + rag - md, lerpf(4.0, MESA_H, up)]
	var b := f
	var bh := fh
	if f > -1.0:
		var best := 1e9
		for s in _near_shelf.get(key, []):
			var a: Vector2 = s[0]
			var ab: Vector2 = s[1] - a
			var t := clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
			var w := lerpf(s[2], s[3], t) + 0.8
			var d := p.distance_to(a + ab * t) - maxf(w - 12.0, 0.0)
			if d < best:
				best = d
				b = minf(f, maxf(f - w, d - 19.0))
				bh = lerpf(s[4], s[5], t)
	return [f, fh, b, bh]


## The plateau: low on the western table, so the Spire shows over it from the
## crash; elsewhere above the navmesh.
func _plateau(p: Vector2) -> float:
	var h := 29.5 + cliff_noise.get_noise_2dv(p) * 5.0
	var west := _seg_dist(p, Vector2(-66, 66), Vector2(14, 66))
	h = lerpf(14.6 + cliff_noise.get_noise_2dv(p) * 1.6, h, smoothstep(40.0, 56.0, west))
	var east := _seg_dist(p, Vector2(70, -60), Vector2(104, -92))
	return lerpf(27.0 + cliff_noise.get_noise_2dv(p) * 1.0, h, smoothstep(30.0, 44.0, east))


func _raw_height(x: float, z: float) -> Array:
	var p := Vector2(x, z)
	var s := shape(p)
	var f: float = s[0]
	var b: float = s[2]
	# sand on the floor: low dunes, kept off the places people build and fight
	var mask := smoothstep(0.0, 6.0, -f)
	for fz in flat_zones:
		var fd: float = p.distance_to(fz[0])
		if fd < fz[1] + 10.0:
			mask = minf(mask, smoothstep(fz[1], fz[1] + 10.0, fd))
	var d := dune_noise.get_noise_2d(x * 0.7, z * 1.6) * 0.5 + 0.5
	var h: float = s[1] + (pow(d, 1.6) * 2.6 + hnoise2.get_noise_2d(x, z) * 0.12) * mask
	var wet := 0.0
	if f < 0.0:
		var dw := _wadi_dist(p)
		h -= 0.7 * (1.0 - smoothstep(1.5, 4.5, dw)) * smoothstep(0.0, 4.0, -f)
		wet = 1.0 - smoothstep(2.6, 6.0, dw)
	# talus: broken rock and blown sand heaped against the foot of the walls
	var heap := clampf(cliff_noise.get_noise_2d(x * 1.7 + 90.0, z * 1.7) * 2.2 + 0.55, 0.0, 1.0)
	h += heap * 2.0 * pow(smoothstep(-5.5, 0.6, f), 1.6) * (1.0 - smoothstep(0.0, 6.0, f)) * (0.35 if p.length() < 42.0 else 1.0)
	if f > 0.6:
		var top: float = s[3]
		if b > 0.6:
			top = lerpf(top, MESA_H if p.distance_to(Vector2(APEX.x, APEX.z)) < 46.0 else _plateau(p), smoothstep(1.9, 3.7, b))
		h = lerpf(h, top + hnoise2.get_noise_2d(x, z) * 0.1, smoothstep(1.9, 3.7, f))
	# the pumping station's ground is graded: no sand heaped in the hall or
	# against its ramps
	var out := maxf(absf(x - 16.0) - 27.0, absf(z - 136.0) - 9.0)
	if out < 5.0:
		h = lerpf(h, 2.0, smoothstep(5.0, 0.0, out) * smoothstep(1.0, -1.5, f))
	var path := 0.0
	if f < 0.0:
		for t in trails:
			var d2 := _seg_dist(p, t[0], t[1])
			if d2 < 3.5:
				path = maxf(path, (1.0 - smoothstep(1.0, 3.2, d2)) * 0.8)
		path = maxf(path, (1.0 - smoothstep(9.0, 17.0, p.distance_to(Vector2(0, 6)))) * 0.65)
	elif b < 0.0:
		path = 0.55 * smoothstep(0.0, 2.0, -b) * smoothstep(1.9, 3.7, f)
	path *= 0.7 + 0.6 * (hnoise2.get_noise_2d(x * 2.0, z * 2.0) * 0.5 + 0.5)
	return [h, clampf(path, 0.0, 1.0), wet]


## Sculpted rock in front of every step in the ground.
func _cliffs() -> void:
	var walls := Walls.new(self, 8801)
	var t0 := Time.get_ticks_msec()
	var n := int(ZONE_HALF) + 1
	var fs := PackedFloat32Array()
	var bs := PackedFloat32Array()
	fs.resize(n * n)
	bs.resize(n * n)
	for iz in n:
		for ix in n:
			var s := shape(Vector2(ix * 2 - ZONE_HALF, iz * 2 - ZONE_HALF))
			fs[iz * n + ix] = s[0]
			bs[iz * n + ix] = s[2]
	# the canyon as a whole, then the drop from the cliff paths to the floor
	for line in Walls.trace(bs, n, 2.0, 0.0):
		walls.face(line, 1.0, 4.2, 0.3)
		if line.closed and Geometry2D.is_point_in_polygon(Vector2(-60, 60), line.pts) != Geometry2D.is_point_in_polygon(Vector2(14, 66), line.pts):
			tables.append(line.pts)
	for line in Walls.trace(fs, n, 2.0, 0.0):
		var keep := PackedByteArray()
		for p in line.pts:
			keep.append(int(shape(p)[2] < -0.05))
		walls.face(line, 1.0, 4.2, 0.12, keep, 3)
		foot.append(line.pts)
	_arches(walls)
	print("CANYON tris=%d cores=%d ms=%d" % [walls.tris, walls.cores_made, Time.get_ticks_msec() - t0])


## Natural arches: three join the cliff paths across the canyon, two span it
## rim to rim to be walked under.
func _arches(walls: Walls) -> void:
	for a in [
			[Vector2(-20, 118), Vector2(-23, 157), 5.0, 1.0, 1.7], [Vector2(14, -61), Vector2(51, -72), 5.0, 1.0, 1.7],
			[Vector2(-49, 115), Vector2(-24, 118), 5.0, 0.3, 1.5],
			[Vector2(-146, 112), Vector2(-117, 158), 7.0, 1.0, 3.4], [Vector2(121, -88), Vector2(168, -80), 6.0, 0.0, 3.2]]:
		var p: Vector2 = a[0]
		var q: Vector2 = a[1]
		walls.arch(Vector3(p.x, height_at(p.x, p.y), p.y), Vector3(q.x, height_at(q.x, q.y), q.y), a[2], a[3], a[4])
		var n := int(p.distance_to(q) / 3.0)
		for i in n + 1:
			_occupy(p.lerp(q, float(i) / n), Vector2(3.5, 3.5))


## The scatter's counts are for a level that is open ground from edge to edge;
## about a third of this one is.
func _count(n: int) -> int:
	return int(super(n) * 0.36)


## Flat enough ground on the canyon floor for scatter, out from the walls.
func _ground_ok(p: Vector2) -> bool:
	if shape(p)[0] > -2.0:
		return false
	var sx := height_at(p.x + 1.0, p.y) - height_at(p.x - 1.0, p.y)
	var sz := height_at(p.x, p.y + 1.0) - height_at(p.x, p.y - 1.0)
	return absf(sx) + absf(sz) < 1.6


# ---------------------------------------------------------------- set pieces

func _boulder(p: Vector2, s: float, r: RandomNumberGenerator, y := NAN) -> void:
	var body := StaticBody3D.new()
	body.set_meta(&"surface", &"stone")
	var cs := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = s * 0.85
	cs.shape = sh
	body.add_child(cs)
	body.position = Vector3(p.x, height_at(p.x, p.y) + s * 0.2 if is_nan(y) else y, p.y)
	nav_region.add_child(body)
	canyon.boulder(self, body.position, s, r.randf() * TAU, r.randi() % 3)
	_occupy(p, Vector2(s, s))


## One of the hoodoos _hoodoos() scatters, where it is wanted.
func _pillar(p: Vector2, hgt: float, r: RandomNumberGenerator) -> void:
	var body := StaticBody3D.new()
	body.set_meta(&"surface", &"stone")
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = 1.3
	sh.height = hgt
	cs.shape = sh
	cs.position.y = hgt * 0.5
	body.add_child(cs)
	body.position = Vector3(p.x, height_at(p.x, p.y), p.y)
	nav_region.add_child(body)
	canyon.stack(self, body.position, hgt, 1.8, Vector3(r.randf(), r.randf(), r.randf()) * TAU)
	_occupy(p, Vector2(2.2, 2.2))


## Blocks fallen from the walls, lying in heaps along their feet.
func _talus() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 7171
	for line in foot:
		var i := r.randi() % 9
		while i < line.size():
			var p: Vector2 = line[i]
			i += r.randi_range(5, 17)
			for k in r.randi_range(1, 4):
				var q := p + Vector2(r.randf_range(-3.5, 3.5), r.randf_range(-3.5, 3.5))
				var s := r.randf_range(0.5, 1.2) if k else r.randf_range(1.1, 2.3)
				var f: float = shape(q)[0]
				if f < -0.6 - s * 0.4 and f > -4.5 and q.length() > 40.0 and _is_free(q, s + 0.6) and _mask_at(path_mask, q.x, q.y) < 0.4:
					_boulder(q, s, r)


## Boulders along the cliff paths, against the inside wall and out on the lip,
## always leaving 4 m to walk by: something to fight from up there.
func _ledge_rocks() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 9090
	for c in shelves:
		for i in c.size() - 1:
			var a := Vector2(c[i][0], c[i][1])
			var b := Vector2(c[i + 1][0], c[i + 1][1])
			var t := r.randf_range(2.0, 9.0)
			while t < a.distance_to(b):
				var p := a.move_toward(b, t) + Vector2(r.randf_range(-5, 5), r.randf_range(-5, 5))
				t += r.randf_range(6.0, 13.0)
				var s := shape(p)
				var size := r.randf_range(0.7, 1.4)
				var inside: float = -s[2]
				var out: float = s[0]
				if inside > 0.4 and out > 1.6 and minf(inside, out) < 2.4 and maxf(inside, out) - size > 4.6 and _is_free(p, size + 1.0):
					_boulder(p, size, r)
	# where the wall folds in on itself its caps leave a hole a man can fall
	# into: a boulder jammed in each
	for hole: Vector3 in [Vector3(-24.4, 10.4, 99.3), Vector3(-7, 13.4, 77)]:
		_boulder(Vector2(hole.x, hole.z), 1.8, r, hole.y)


## The hive's court round the ruins: broken walls and more fallen columns.
func _ruins_court() -> void:
	var c := RUINS_Z
	for w in [[Vector3(-14, 0, -2), 0.3, 6.0], [Vector3(15, 0, -11), 0.0, 6.0], [Vector3(-8, 0, 13), PI / 2, 5.0],
			[Vector3(17, 0, 8), PI / 2, 4.5], [Vector3(8, 0, -15), 0.1, 7.0]]:
		var p: Vector3 = c + w[0]
		var long: float = w[2]
		var hgt := rng.randf_range(1.4, 2.6)
		_box(Vector3(long, hgt, 0.9), Vector3(p.x, height_at(p.x, p.z) + hgt * 0.5 - 0.1, p.z), mats.stone, Vector3(0, w[1], 0))
		_occupy(Vector2(p.x, p.z), Vector2(long * 0.5 + 1.0, long * 0.5 + 1.0))
	for k in 7:
		var a := TAU * k / 7.0 + 0.3
		var p := c + Vector3(cos(a) * 19.0, 0, sin(a) * 16.0)
		if Vector2(p.x - RUINS_HEART.x, p.z - RUINS_HEART.z).length() < 7.0:
			continue
		var hgt := rng.randf_range(2.0, 6.5)
		_cyl(0.55, hgt, Vector3(p.x, height_at(p.x, p.z) + hgt * 0.5 - 0.1, p.z), mats.stone)
		_occupy(Vector2(p.x, p.z), Vector2(1.5, 1.5))


## The dropship pad in the relay's yard, for flying out once the relay is held.
func _pad() -> void:
	var c := PAD
	_occupy(Vector2(c.x, c.z), Vector2(9, 9))
	_box(Vector3(16, 0.2, 16), c + Vector3.UP * 0.1, Shaders.deck_material(true), Vector3.ZERO, false)
	FieldKit.new().landing(deco, c)
	for s in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		_light(c + Vector3(s.x * 7.4, 0.35, s.y * 7.4), Color(1.0, 0.55, 0.2), 0.8, 6.0)


## The player's own dropship and the six the Spire shot down before it.
func _wrecks() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 6601
	var ships := Downed.new(self)
	canyon.ground.set_shader_parameter("impact", Vector2(CRASH.x, CRASH.z))
	# ours: down in the bowl, nose in the sand, looking up the canyon
	ships.lifter(Transform3D(Basis.from_euler(Vector3(-0.1, CRASH_YAW + PI, 0.1)), CRASH + Vector3(0, -0.5, 0)), "OSPREY",
		Downed._pose(0.5, 0.05, 0.24, Vector3(7.0, 0.9, 2.0)), Downed._pose(0.5, PI / 2, 0, Vector3(-5.6, 0.9, -2.0)))
	_occupy(Vector2(CRASH.x, CRASH.z), Vector2(10, 10))
	ships.litter(CRASH, 19.0, 9, r, 8.0)
	_wreck_fire(CRASH + Vector3(-2.0, 3.4, 2.0))
	# a transport at the fork, broadside: the first cover on the way
	_down(ships, Vector3(-104, 0, 100), 0.9, 0.12, -0.12, false, r)
	# an old one in the north fork, half under the sand
	_down(ships, Vector3(-74, -1.0, -8), -1.9, -0.14, 0.2, true, r)
	# a lifter by the south fork's wall
	var c := Vector3(-46, height_at(-46, 133), 133)
	ships.lifter(Downed._pose(1.25, 0.09, -0.16, c + Vector3(0, -0.6, 0)), "CURLEW",
		Downed._pose(0.2, 0, -0.32, Vector3(-6.0, 1.7, 1.0)), Downed._pose(1.0, PI / 2, 0, Vector3(5.2, 0.8, 4.4)))
	_occupy(Vector2(c.x, c.z), Vector2(8, 8))
	# another jammed between the walls of the slot, well over your head
	ships.lifter(Downed._pose(PI / 2 + 0.22, 0.1, 0.12, Vector3(-34, 9.0, 62)), "PETREL",
		Downed._pose(0.3, 0.1, 0.5, Vector3(3.4, 3.8, 0.5)), Downed._pose(0.2, PI / 2 + 0.3, 0, Vector3(-3.4, 2.4, 3.0)))
	# one that nearly made it, under the mesa
	_down(ships, Vector3(98, 0, -149), 1.2, 0.2, 0.1, true, r)
	# and the Heron
	ships.heron(Vector3(HERON.x, height_at(HERON.x, HERON.z), HERON.z), HERON_YAW)
	ships.litter(HERON, 17.0, 8, r, 10.0)
	_wreck_fire(HERON + Vector3(7.5, 2.4, 6.5))
	ships.mount(deco)
	_ammo_cache("alien", Vector3(116, height_at(116, -52), -52))


func _down(ships: Downed, at: Vector3, yaw: float, pitch: float, roll: float, hulk: bool, r: RandomNumberGenerator) -> void:
	var p := Vector3(at.x, height_at(at.x, at.z) + at.y, at.z)
	ships.transport(Downed._pose(yaw, pitch, roll, p), hulk)
	_occupy(Vector2(p.x, p.z), Vector2(8, 8))
	ships.litter(p, 13.0, 6, r, 8.0)


## Relay masts beside the uplink rings (built with the level so the navmesh
## bakes round them).
func _uplink_masts() -> void:
	for u in [[UPLINK_W, Vector2(-5.5, -4.5), Vector2(-5.5, 5.0)], [UPLINK_E, Vector2(-5.0, 5.5), Vector2(6.0, 5.5)]]:
		var c: Vector3 = u[0]
		var m: Vector2 = u[1]
		var d: Vector2 = u[2]
		var base := Vector3(c.x + m.x, height_at(c.x + m.x, c.z + m.y), c.z + m.y)
		_occupy(Vector2(c.x, c.z), Vector2(9, 9))
		_radio_mast(base, 16.0, false)
		_box(Vector3(1.6, 0.4, 1.6), base + Vector3.UP * 0.2, mats.concrete)
		_dish(Vector3(c.x + d.x, height_at(c.x + d.x, c.z + d.y), c.z + d.y), 0.8, 16)


## The Lancer Spire's mesa top: the plinth the spire grows from and the three
## pylon plinths (solid, so the navmesh keeps clear of what apex.gd grows
## there), slabs of rock for cover from its beams, Thorn spikes round the rim,
## a supply crate by the top of the ramp.
func _spire_mesa() -> void:
	var c := Vector3(APEX.x, MESA_H, APEX.z)
	var head := _ramp_head()
	var ar := RandomNumberGenerator.new()
	ar.seed = 5521
	_occupy(Vector2(c.x, c.z), Vector2(RING_R, RING_R))
	_cyl(3.4, 1.4, c + Vector3.UP * 0.5, mats.rock)
	for p in pylons():
		_box(PYLON_BASE, Vector3(p.x, MESA_H + 0.3, p.z), mats.stone)
	# cover: boulders between the ramp and the spire and round the rim, and
	# three pillars tall enough to stand behind
	var posts := squads().filter(func(sq): return str(sq.id).begins_with("pylon_"))
	for k in 9:
		var a := head.angle() + (k - 4) * 0.62 + ar.randf_range(-0.1, 0.1)
		var r := 19.5 + ar.randf_range(-1.5, 1.5)
		var p := Vector2(c.x + cos(a) * r, c.z + sin(a) * r)
		if posts.any(func(sq): return sq.members.any(func(m): return Vector2(m.post.x, m.post.z).distance_to(p) < 4.5)):
			continue
		if k % 3 == 1:
			_pillar(p, ar.randf_range(4.2, 5.4), ar)
		else:
			_boulder(p, ar.randf_range(1.7, 2.3), ar)
	var skin := Shaders.enemy_skin(Color(0.25, 0.08, 0.12), Color(1.0, 0.25, 0.5), 2.0)
	for k in 18:
		var a := TAU * k / 18.0 + ar.randf_range(-0.08, 0.08)
		if absf(angle_difference(a, head.angle())) < 0.55:
			continue
		var base := c + Vector3(cos(a), 0, sin(a)) * (MESA_R - 5.0)
		for j in 2:
			var hgt := ar.randf_range(1.4, 3.2)
			_deco_mesh(m_cone, skin, base + Vector3(ar.randf_range(-0.8, 0.8), hgt * 0.45, ar.randf_range(-0.8, 0.8)),
				Vector3(0.3, hgt, 0.3), Vector3(ar.randf_range(-0.3, 0.3), 0, ar.randf_range(-0.3, 0.3)), null, false)
	# its growth has the rock behind it by the rim: the landmark the whole
	# canyon points at. None on the canyon's side, where the eye looks out
	var roots: Array = []
	var to_canyon := Vector2(-1, 1).angle()
	for k in 7:
		var a := to_canyon + PI + (k - 3) * 0.6
		var p := Vector2(c.x, c.z) + Vector2.from_angle(a) * (57.0 + 4.0 * (k % 2))
		roots.append([Vector3(p.x, height_at(p.x, p.y), p.y), [44.0, 60.0, 74.0, 88.0, 70.0, 64.0, 40.0][k]])
	add_child(Claws.build(roots, c, Claws.hide(), 77))
	_ammo_cache("human", spire_cache(), 0.4)


## Keep off both navmeshes: the pylons' plinth tops (a trooper on one strafes
## from edge to edge without ever getting a path back down) and the tops of
## the two tables, which nothing can reach.
func _extend_nav_source(src: NavigationMeshSourceGeometryData3D) -> void:
	var dx := Vector3.RIGHT * (PYLON_BASE.x * 0.5)
	var dz := Vector3.BACK * (PYLON_BASE.z * 0.5)
	for p: Vector3 in pylons():
		var corners := PackedVector3Array([p - dx - dz, p + dx - dz, p + dx + dz, p - dx + dz])
		src.add_projected_obstruction(corners, MESA_H + 0.5, 1.0, true)
	for t: PackedVector2Array in tables:
		var rim := PackedVector3Array()
		for p in t:
			rim.append(Vector3(p.x, 0, p.y))
		src.add_projected_obstruction(rim, 12.6, 9.0, true)


func _trim_nav(nm: NavigationMesh) -> void:
	Nav.trim(nm, LANDING)


## Keep rocks and plants off the hives' growths, the sites and the holdout ring.
func _objective_sites() -> void:
	# no scatter on a squad member's post: a guard that can't reach it is stuck
	for sq in squads():
		for m in sq.members:
			var post: Vector3 = m.post
			_occupy(Vector2(post.x, post.z), Vector2(1.5, 1.5))
	for h in [RUINS_HEART, WRECK_HEART, PUMPS_HEART]:
		_occupy(Vector2(h.x, h.z), Vector2(4, 4))
	for p in RUINS_PODS + WRECK_PODS + PUMPS_PODS + RUINS_ALARMS + WRECK_ALARMS + PUMPS_ALARMS + [POD_W]:
		_occupy(Vector2(p.x, p.z), Vector2(2.5, 2.5))
	for p in SAB_ROOTS_T + SAB_HATCH_T:
		_occupy(Vector2(p.x, p.z), Vector2(3.0, 3.0))
	for p in [CACHE_W, CACHE_E, INTEL_LZ, INTEL_RELAY, INTEL_RUINS, LANDING, FLEET_VIEW]:
		_occupy(Vector2(p.x, p.z), Vector2(2.0, 2.0))
	_occupy(Vector2(RELAY.x, RELAY.z), Vector2(HOLDOUT_R + 2.0, HOLDOUT_R + 2.0))
	for p in [NEST_N, NEST_S]:
		_occupy(Vector2(p.x, p.z), Vector2(5.0, 5.0))


# ---------------------------------------------------------------- data

## Where the ramp comes out on the mesa's top.
func _ramp_head() -> Vector2:
	return Vector2.from_angle(RAMP_A + RAMP_SWEEP - 0.08)


## A point on the ramp round the mesa, `turn` radians up it.
func ramp_at(turn: float) -> Vector3:
	var d := Vector2.from_angle(RAMP_A + turn) * (MESA_R + RING_R) * 0.5
	return Vector3(APEX.x + d.x, lerpf(4.0, MESA_H, clampf(turn / RAMP_SWEEP, 0.0, 1.0)), APEX.z + d.y)


## The human ammo cache on the Spire's mesa, by the top of the ramp.
func spire_cache() -> Vector3:
	var d := _ramp_head()
	return Vector3(APEX.x + d.x * 23.0 - d.y * 6.0, MESA_H, APEX.z + d.y * 23.0 + d.x * 6.0)


## Where the Spire's shield pylons stand (on the mesa top).
func pylons() -> Array:
	var out: Array = []
	for i in 3:
		var d := _ramp_head().rotated(PI / 3.0 + TAU * i / 3.0) * PYLON_R
		out.append(Vector3(APEX.x + d.x, 0, APEX.z + d.y))
	return out


## Named places every enemy size must be able to walk between
## (tests/zonetest.gd), and where --at=<name> can start the player.
func pois() -> Dictionary:
	var d := {"landing": LANDING, "relay": RELAY + Vector3(0, 0, 14), "holdout": RELAY + Vector3(0, 0, 4),
		"ruins": RUINS_Z + Vector3(8, 0, 17), "hive approach": Vector3(33, 0, -66), "hive heart": RUINS_HEART + Vector3(0, 0, 4),
		"wreck": WRECK_Z + Vector3(-16, 0, 6), "wreck heart": WRECK_HEART + Vector3(-4, 0, 1),
		"pumps": PUMPS + Vector3(2, 0, -14), "pumps heart": PUMPS_HEART + Vector3(-4, 0, -3),
		"uplink west": UPLINK_W + Vector3(0, 0, 4), "uplink east": UPLINK_E + Vector3(0, 0, 4),
		"north nest": NEST_N, "south nest": NEST_S, "crater pod": POD_W + Vector3(0, 0, 4),
		"west cache": CACHE_W + Vector3(2, 0, 2), "east cache": CACHE_E + Vector3(0, 0, 2.2),
		"lz recorder": INTEL_LZ + Vector3(0, 0, -2), "relay recorder": INTEL_RELAY + Vector3(0, 0, 2),
		"ruins recorder": INTEL_RUINS + Vector3(0, 0, 2),
		"apex": Vector3(APEX.x - 6, MESA_H, APEX.z + 8), "apex approach": Vector3(APEX.x - 44, 0, APEX.z + 12),
		"ramp": ramp_at(RAMP_SWEEP * 0.5),
		"roots": SAB_ROOTS, "hatchery": SAB_HATCH,
		"south cliff": Vector3(-60, 0, 143), "canyon overlook": FLEET_VIEW, "east cliff": Vector3(160, 0, -56),
		"north cliff": Vector3(-56, 0, -31), "ruins cliff": Vector3(-23.5, 0, -106), "west table": Vector3(-20, 0, 120),
		"east table": Vector3(50, 0, -76), "slot": Vector3(-33, 0, 66),
		"south arch": Vector3(-21, 13.0, 138), "north arch": Vector3(32, 13.0, -66),
		"pump deck": Vector3(26, 7.0, 139), "pump roof": Vector3(34, 11.5, 143)}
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
		d["pumps alarm %d" % i] = PUMPS_ALARMS[i] + Vector3(0, 0, -1.5)
	return d


## Squads for campaign/director.gd (see campaign/squad.gd for the format).
## Facing: yaw 0 looks north (-z), PI south. A post's y counts only on a deck
## above the ground (arena.floor_at()). Tier 2: heavier than the jungle's, with
## more lancers, bulwarks, sentries and howlers.
func squads() -> Array:
	var h := WRECK_HEART
	var rh := RUINS_HEART
	var ph := PUMPS_HEART
	var py := pylons()
	var out := [
		# ---- the ruins hive: a gate guard across the way up from the north
		# reach, sentries on its flanks, a patrol round the court, the heart's
		# guard
		{"id": "ruins_gate", "home": Vector3(26, 0, -84), "leash": 45.0, "members": [
			_m("trooper", Vector3(31, 0, -81), PI), _m("trooper", Vector3(22, 0, -82), PI),
			_m("lancer", Vector3(26, 0, -88), PI), _m("stalker", Vector3(17, 0, -84), PI * 0.8),
			_m("stalker", Vector3(35, 0, -87), PI * 1.2), _m("howler", Vector3(27, 0, -79), PI)]},
		{"id": "ruins_sentries", "home": Vector3(24, 0, -82), "leash": 45.0, "members": [
			_m("sentry", Vector3(12, 0, -81), PI), _m("sentry", Vector3(38, 0, -92), PI)]},
		{"id": "ruins_patrol", "home": RUINS_Z, "leash": 45.0, "members": _patrol(["stalker", "trooper", "trooper", "lancer"], [
			Vector3(35, 0, -99), Vector3(20, 0, -86), Vector3(-9, 0, -94), Vector3(-6, 0, -121)])},
		{"id": "ruins_core", "home": rh, "leash": 45.0, "members": [
			_m("bulwark", rh + Vector3(0, 0, 7), PI),
			_m("trooper", rh + Vector3(7, 0, 3), PI * 0.8).merged({"elite": "warden"}),
			_m("trooper", rh + Vector3(-7, 0, 3), -PI * 0.8), _m("lancer", rh + Vector3(-9, 0, 0), PI * 0.6),
			_m("stalker", rh + Vector3(5, 0, -4), PI * 0.5), _m("howler", rh + Vector3(-5, 0, -4), PI)]},
		# ---- the Heron's hive: its guard (a splitter elite and a howler) at the
		# way in from the hatchery, sentries, the heart's guard
		{"id": "wreck_guard", "home": Vector3(108, 0, -30), "leash": 42.0, "members": [
			_m("trooper", Vector3(105, 0, -32), PI * 0.5), _m("trooper", Vector3(107, 0, -24), PI * 0.5),
			_m("lancer", Vector3(113, 0, -36), PI * 0.6),
			_m("stalker", Vector3(103, 0, -27), PI * 0.5).merged({"elite": "splitter"}),
			_m("howler", Vector3(112, 0, -26), PI * 0.4)]},
		{"id": "wreck_sentries", "home": Vector3(104, 0, -28), "leash": 40.0, "members": [
			_m("sentry", Vector3(106, 0, -38), PI * 0.5), _m("sentry", Vector3(105, 0, -19), PI * 0.5)]},
		{"id": "wreck_core", "home": h, "leash": 42.0, "members": [
			_m("bulwark", h + Vector3(-6, 0, 5), PI * 0.6), _m("trooper", h + Vector3(4, 0, 7), PI * 0.7),
			_m("trooper", h + Vector3(-7, 0, -1), PI * 0.4), _m("lancer", h + Vector3(6, 0, 1), PI * 0.6)]},
		{"id": "wreck_patrol", "home": WRECK_Z, "leash": 42.0, "members": _patrol(["stalker", "stalker", "trooper"], [
			Vector3(112, 0, -44), Vector3(124, 0, -40), Vector3(120, 0, -26), Vector3(126, 0, -17)])},
		# ---- the pumping station hive: a gate across the floor, a sentry on it
		# and one up on the first deck, two bulwarks round the heart
		{"id": "pumps_gate", "home": Vector3(18, 0, 116), "leash": 42.0, "members": [
			_m("trooper", Vector3(8, 0, 114), PI * 0.5), _m("trooper", Vector3(10, 0, 122), PI * 0.5),
			_m("stalker", Vector3(6, 0, 118), PI * 0.5), _m("lancer", Vector3(38, 0, 112), -PI * 0.2),
			_m("howler", Vector3(16, 0, 114), PI * 0.5)]},
		{"id": "pumps_sentries", "home": Vector3(20, 0, 120), "leash": 42.0, "members": [
			_m("sentry", Vector3(12, 0, 110), PI * 0.4), _m("sentry", Vector3(38, 7.0, 135), 0.2)]},
		{"id": "pumps_core", "home": ph, "leash": 42.0, "members": [
			_m("bulwark", ph + Vector3(-7, 0, -5), 0.4), _m("bulwark", ph + Vector3(5, 0, -7), 0.0),
			_m("trooper", ph + Vector3(-2, 0, -7), 0.0).merged({"elite": "regenerating"}),
			_m("lancer", Vector3(22, 7.0, 139), 0.3)]},
		# ---- uplink approaches, along the cliff paths
		{"id": "uplink_west_sentries", "home": Vector3(-141, 0, 34), "leash": 30.0, "members": [
			_m("sentry", Vector3(-140, 0, 40), PI * 0.9), _m("sentry", Vector3(-137, 0, 9), PI * 0.1)]},
		{"id": "uplink_east_sentries", "home": Vector3(92, 0, 12), "leash": 30.0, "members": [
			_m("sentry", Vector3(76, 0, 13), PI * 0.5), _m("sentry", Vector3(108, 0, 3), -PI * 0.4),
			_m("lancer", Vector3(92, 0, 10), PI * 0.1)]},
		# ---- patrols: the west and centre ones on the floor, the others up on
		# the cliff paths
		{"id": "west_patrol", "home": Vector3(-114, 0, 44), "leash": 40.0, "members": _patrol(["stalker", "trooper", "trooper"], [
			Vector3(-98, 0, 2), Vector3(-108, 0, 38), Vector3(-113, 0, 70)])},
		{"id": "centre_patrol", "home": Vector3(24, 0, -8), "leash": 40.0, "members": _patrol(["trooper", "trooper", "lancer"], [
			Vector3(-32, 0, -8), Vector3(24, 0, -30), Vector3(42, 0, -5), Vector3(38, 0, 28)])},
		{"id": "north_patrol", "home": Vector3(-29, 0, -35.5), "leash": 40.0, "members": _patrol(["stalker", "trooper", "lancer"], [
			Vector3(-50, 0, -31.8), Vector3(-29, 0, -35.5), Vector3(-8, 0, -43)])},
		{"id": "east_patrol", "home": Vector3(154, 0, -26), "leash": 40.0, "members": _patrol(["trooper", "stalker", "stalker"], [
			Vector3(128, 0, -6.5), Vector3(150, 0, -17), Vector3(161, 0, -56)])},
		{"id": "south_patrol", "home": Vector3(-30, 0, 154), "leash": 40.0, "members": _patrol(["stalker", "trooper", "trooper"], [
			Vector3(-62, 0, 144.5), Vector3(-42, 0, 149), Vector3(-6, 0, 155)])},
		# ---- minor sites
		{"id": "pod_guard", "home": POD_W, "leash": 35.0, "members": [
			_m("stalker", POD_W + Vector3(5, 0, -4), 0.0), _m("stalker", POD_W + Vector3(-5, 0, -4), 0.0),
			_m("trooper", POD_W + Vector3(0, 0, 6), PI), _m("bulwark", POD_W + Vector3(6, 0, 5), PI * 0.8)]},
		{"id": "nest_north", "home": NEST_N, "leash": 35.0, "members": [
			_m("lancer", NEST_N + Vector3(5, 0, 1), -PI * 0.6), _m("lancer", NEST_N + Vector3(-2, 0, 5), PI * 0.8),
			_m("lancer", NEST_N + Vector3(3, 0, -4), -PI * 0.4), _m("trooper", NEST_N + Vector3(0, 0, 9), PI)]},
		{"id": "nest_south", "home": NEST_S, "leash": 35.0, "members": [
			_m("lancer", NEST_S + Vector3(3, 0, 5), PI), _m("lancer", NEST_S + Vector3(6, 0, -1), PI * 1.3),
			_m("trooper", NEST_S + Vector3(-5, 0, 4), PI * 0.6), _m("sentry", NEST_S + Vector3(-3, 0, 7), PI)]},
		# ---- the sabotage sites' guards
		{"id": "roots_guard", "home": SAB_ROOTS, "leash": 40.0, "members": [
			_m("trooper", SAB_ROOTS + Vector3(-6, 0, 6), PI * 0.8), _m("trooper", SAB_ROOTS + Vector3(6, 0, 6), PI),
			_m("lancer", SAB_ROOTS + Vector3(-2, 0, -7), PI), _m("sentry", SAB_ROOTS + Vector3(-9, 0, 1), PI * 0.6)]},
		{"id": "hatch_guard", "home": SAB_HATCH, "leash": 40.0, "members": [
			_m("stalker", SAB_HATCH + Vector3(-7, 0, -4), PI * 0.5), _m("stalker", SAB_HATCH + Vector3(5, 0, 7), PI * 0.6),
			_m("trooper", SAB_HATCH + Vector3(-3, 0, 8), PI * 0.5), _m("bulwark", SAB_HATCH + Vector3(4, 0, -2), PI * 0.5)]},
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
		out.append({"type": types[i], "post": a + back * (2.0 * i), "yaw": 0.0, "route": route})
	return out


# ---------------------------------------------------------------- objectives
# campaign.gd prefixes ids with "desert.<kind>." ("ruins" -> desert.hive.ruins),
# and `reveals` entries with "desert.".

func hives() -> Array:
	return [
		{"id": "ruins", "title": "Sandstone Hive", "center": RUINS_Z + Vector3(0, 0, -4), "radius": 34.0, "heart": RUINS_HEART, "bot_at": RUINS_HEART + Vector3(0, 0, 8),
			"pods": RUINS_PODS, "alarms": RUINS_ALARMS, "squads": ["ruins_gate", "ruins_sentries", "ruins_patrol", "ruins_core"],
			"outpost": {"name": "Ruins Outpost", "at": RUINS_Z + Vector3(12, 0, 19)}},
		{"id": "wreck", "title": "Dropship Hive", "center": WRECK_Z + Vector3(-2, 0, 0), "radius": 30.0, "heart": WRECK_HEART, "bot_at": WRECK_HEART + Vector3(-2, 0, 8),
			"pods": WRECK_PODS, "alarms": WRECK_ALARMS, "squads": ["wreck_guard", "wreck_sentries", "wreck_core", "wreck_patrol"],
			"outpost": {"name": "Dropship Outpost", "at": WRECK_Z + Vector3(-16, 0, 8)}},
		{"id": "pumps", "title": "Pumping Station Hive", "center": PUMPS + Vector3(0, 0, 0), "radius": 30.0, "heart": PUMPS_HEART, "bot_at": PUMPS_HEART + Vector3(-2, 0, -8),
			"pods": PUMPS_PODS, "alarms": PUMPS_ALARMS, "squads": ["pumps_gate", "pumps_sentries", "pumps_core"],
			"outpost": {"name": "Pumping Station", "at": PUMPS + Vector3(2, 0, -13)}},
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
			"approaches": [Vector3(-135, 0, 58), Vector3(-116, 0, -5), Vector3(-125, 0, 4)]},
		{"id": "east", "title": "East Uplink", "center": UPLINK_E, "revealed": true, "waves": heavy,
			"reveals": ["hive.wreck", "cache.east", "intel.wreck", "intel.relay"],
			"approaches": [Vector3(64, 0, 11), Vector3(124, 0, -5), Vector3(69, 0, 39)]},
	]


## Sabotage sites (campaign/sabotage.gd): plant charges on three Thorn
## structures, then hold for 45 s until they blow. Each weakens what it feeds.
func sabotages() -> Array:
	return [
		{"id": "roots", "title": "Spire Root Conduits", "center": SAB_ROOTS, "targets": SAB_ROOTS_T, "weakens": "apex.spire",
			"squads": ["roots_guard"], "approaches": [Vector3(34, 0, -112), Vector3(94, 0, -138), Vector3(38, 0, -122)], "look": "conduit"},
		{"id": "hatchery", "title": "Dropship Hatchery", "center": SAB_HATCH, "targets": SAB_HATCH_T, "weakens": "hive.wreck",
			"squads": ["hatch_guard"], "approaches": [Vector3(44, 0, -5), Vector3(106, 0, -28), Vector3(102, 0, -24)], "look": "hatchery"},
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
		{"id": "ruins", "kind": "intel", "title": "Survey Recorder", "center": INTEL_RUINS, "reveals": ["sabotage.roots"],
			"text": [
				"DR. OYELARAN: Survey team, sandstone ruins. The growth on the mesa is fed through roots, there, west of it.",
				"DR. OYELARAN: Three conduits, like arteries. Blow them and whatever lives in that tower goes hungry.",
				"DR. OYELARAN: The pylons round it are a shield. Break those and it has to open up to breathe. We call it the Spire."]},
		{"id": "wreck", "kind": "intel", "title": "Dropship Flight Recorder", "center": INTEL_WRECK, "reveals": ["sabotage.hatchery", "apex.spire"],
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
## mesa. Hidden until the Heron's recorder plays, so that whoever kills it has
## been told what it was for. Its pylons are data; their
## guard squads are the apex's squads (restored when the fight resets).
func apex() -> Dictionary:
	return {"id": "spire", "title": "The Lancer Spire", "center": APEX, "radius": APEX_R, "boss": "lancer_spire",
		"yaw": PI * 0.75, "unlock": "hive_lance", "cores": 10, "scenes": {"end": "sky_opens"}, "end_after": 0.5, "pylons": pylons(), "cache": spire_cache(),
		"guard_watch": 24.0, "squads": ["pylon_a", "pylon_b", "pylon_c"]}


## Spots where the coarse zone navmesh floats over a dip, each with a post to
## walk to (tests/zonetest.gd).
func hollows() -> Array:
	return []


## Held from the start: the crash site. Nothing can land there.
func outposts() -> Array:
	return [{"id": "landing", "name": "Crash Site", "said": "Desert landing zone", "at": LANDING}]


# ---------------------------------------------------------------- world events

## Blight pockets (campaign/blight.gd), one to a stretch of the canyon. The
## relay's yard was never blighted.
func blight_pockets() -> Array:
	return [
		{"id": "west", "name": "West canyon", "hive": "pod.crater",
			"poly": _reach_of([Vector2(-108, 84), Vector2(-114, 60), Vector2(-120, 30), Vector2(-104, -2), Vector2(-66, -14)], 30.0)},
		{"id": "north", "name": "Ruins", "hive": "hive.ruins",
			"poly": _reach_of([Vector2(26, -46), Vector2(28, -70), Vector2(14, -104), Vector2(36, -122), Vector2(68, -132)], 27.0)},
		{"id": "east", "name": "Dropship", "hive": "hive.wreck",
			"poly": _reach_of([Vector2(68, -10), Vector2(90, -14), Vector2(124, -34), Vector2(146, -62)], 28.0)},
		{"id": "south", "name": "Pumping station", "hive": "hive.pumps",
			"poly": _reach_of([Vector2(-48, 132), Vector2(-18, 138), Vector2(26, 128), Vector2(56, 100), Vector2(64, 66)], 27.0)},
	]


## The ground within `wide` m of a line up the canyon, as one polygon.
static func _reach_of(line: Array, wide: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in Geometry2D.offset_polyline(PackedVector2Array(line), wide, Geometry2D.JOIN_ROUND, Geometry2D.END_ROUND)[0]:
		if out.is_empty() or out[-1].distance_to(p) > 6.0:
			out.append(p)
	return out


## Sandstorms (the desert's hazard, campaign/hazards.gd): by day only, each
## `min`..`max` s long, the next `gap` s of daytime after the last. Sight
## ranges drop to `sight` for both sides, and lancers can't lock beyond
## `lock` m.
func sandstorm() -> Dictionary:
	return {"min": 180.0, "max": 300.0, "gap": [240.0, 600.0], "sight": 0.5, "lock": 25.0}


## The Spire shoots down the canyon at whoever crosses open ground
## (campaign/spire_watch.gd). `sweep`: where its light wanders while it has
## nobody, end to end.
func spire_watch() -> Dictionary:
	return {"reach": 480.0, "sweep": [Vector3(-150, 11, 146), Vector3(-104, 5, 112), Vector3(-60, 11, 143), Vector3(-22, 12.5, 156),
		Vector3(26, 11.5, 151), Vector3(20, 0, 14), Vector3(-14, 0, -14), Vector3(26, 0, -38), Vector3(50, 12, -76),
		Vector3(14, 2, -100), Vector3(66, 3, -128), Vector3(98, 4, -128), Vector3(120, 2, -44), Vector3(154, 12, -40)]}


## No scripted events here: the First Night is the jungle's.
func world_events() -> Dictionary:
	return {}
