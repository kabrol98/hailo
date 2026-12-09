extends "res://scripts/levels/ship.gd"
## Campaign zone: the Thorn Hulk, the finale, 400 m across. The inside of the
## mothership: a chitin deck under colossal ribs, walled in by the hull and
## split by torn bulkheads into five pockets.
##
## - South: the landing zone on the south edge, the hatchery (the Hatchery
##   Hive) to the west and the burning dropship to the east.
## - Middle: the wave map's forward base (a holdout), and the two uplinks.
## - North-west and north-east: the Bulkhead Hive (the wave map's collapsed
##   bulkhead) and the Spine Hive (a fallen segment of the ship's spine).
## - North: the reactor chamber, sealed. One corridor leads to it from the
##   middle pocket, through three membrane gates.
##
## There is no main installation. The finale (campaign/finale.gd) is a
## linear assault up that corridor to the reactor heart and the Thorn
## Colossus. It opens once the three hives are burned, both uplinks are up
## and the forward base is retaken.
##
## Hazards (campaign/membranes.gd): acid pools that burn, and membrane gates
## that seal passes until the pylons next to them fall. Two gates close
## shortcuts in the open zone; three seal the corridor.

const EnemyScript = preload("res://scripts/enemy.gd")
const ZONE_HALF := 200.0
const ZONE_GRID_HALF := 240
## The outer hull rises ZWALL_TOP m over ZWALL_RUN m past the zone's edge.
const ZWALL_TOP := 22.0
const ZWALL_RUN := 14.0

const LANDING := Vector3(0, 0, 172)
## The forward base (the wave map's, built at ship.gd's BASE in the middle):
## its outpost is the yard in front of the command post; the holdout ring
## sits on the open deck south of its blast walls, where the trail from the
## landing zone comes down.
const FWD := Vector3(0, 0, 14)
const HOLD := Vector3(0, 0, 39)
const HOLD_R := 18.0
## The Hatchery Hive (south-west), grown round the wave map's hatchery.
const HATCHERY := Vector3(-125, 0, 120)
const HATCH_HEART := Vector3(-126, 0, 98)
const HATCH_PODS := [Vector3(-105, 0, 128), Vector3(-147, 0, 118), Vector3(-119, 0, 142)]
const HATCH_ALARMS := [Vector3(-138, 0, 102), Vector3(-111, 0, 106)]
## The Bulkhead Hive (north-west): the wave map's collapsed bulkhead, its
## heart behind the torn wall.
const BULKHEAD := Vector3(-120, 0, -124)
const BULK_HEART := Vector3(-120, 0, -144)
const BULK_PODS := [Vector3(-142, 0, -118), Vector3(-98, 0, -112), Vector3(-138, 0, -152)]
const BULK_ALARMS := [Vector3(-104, 0, -146), Vector3(-136, 0, -136)]
## The Spine Hive (north-east): a snapped length of the ship's spine.
const SPINE := Vector3(125, 0, -122)
const SPINE_HEART := Vector3(125, 0, -138)
const SPINE_PODS := [Vector3(146, 0, -116), Vector3(104, 0, -112), Vector3(132, 0, -158)]
const SPINE_ALARMS := [Vector3(112, 0, -146), Vector3(140, 0, -138)]
## The dropship that flew the forward base in, burning in the south-east.
const DROPSHIP := Vector3(118, 0, 126)
const UPLINK_W := Vector3(-150, 0, -12)
const UPLINK_E := Vector3(150, 0, 16)
## Minor sites.
const POD_DRIFT := Vector3(50, 0, 112)
const POD_VENT := Vector3(-72, 0, -112)
const NEST_G := Vector3(84, 0, -32)
const CACHE_DROP := Vector3(100, 0, 134)
const CACHE_W := Vector3(-172, 0, 44)
const INTEL_LZ := Vector3(12, 0, 164)
const INTEL_BASE := Vector3(-9, 0, 4)
const INTEL_HATCH := Vector3(-98, 0, 104)
const INTEL_DROP := Vector3(132, 0, 110)
const INTEL_BULK := Vector3(-100, 0, -128)
const INTEL_GATE := Vector3(14, 0, -44)
## The reactor chamber: the heart in the middle of a round floor, walled in
## (CHAMBER_R is the wall's line; the floor is open to about 42 m).
const HEART := Vector3(0, 0, -150)
const CHAMBER_R := 54.0
## The Colossus walks a circle of this radius round the heart; the last
## holdout's ring is HEART_HOLD_R.
const COLOSSUS_R := 32.0
const HEART_HOLD_R := 18.0
## The corridor from the middle pocket to the chamber: walls on x = ±CORR_X.
const CORR_X := 18.0
const CORR_Z0 := -56.0
## Where the corridor meets the chamber wall.
const CORR_Z1 := -99.1

## Walls (bulkheads) as polylines, each with the passes cut through them.
const RIDGE_H := 13.0
var ridges: Array = []
var passes: Array = []
## [from, to] trodden paths.
var trails: Array = []
## [centre, radius] acid pools (campaign/membranes.gd burns the player in them).
var acid: Array = []
## Membrane gates: id -> {body, mesh, spec} (campaign/membranes.gd opens them).
var gates := {}
var deck_noise := FastNoiseLite.new()


func _init() -> void:
	level_seed = 6617
	cover_color = Color(0.1, 0.07, 0.1)
	half = ZONE_HALF
	grid_half = ZONE_GRID_HALF
	chunk_size = 64.0
	nav_y = Vector2(-4.0, 18.0)
	grass_scale = 0.5
	player_spawn = LANDING + Vector3(0, 0.5, -6)


func _layout() -> void:
	_define_zones()
	_terrain()
	_bounds()
	_zone_hull()
	_great_ribs()
	_base()
	_landing_pad()
	_hatchery(HATCHERY)
	_bulkhead(BULKHEAD)
	_spine(SPINE)
	_dropship(DROPSHIP)
	_corridor()
	_chamber()
	_gates()
	_uplink_masts()
	_objective_sites()
	_fallen_ribs([[Vector3(-60, 0, 36), 12.0, 0.4], [Vector3(62, 0, -20), 11.0, 2.0], [Vector3(-30, 0, 128), 12.0, -0.6],
		[Vector3(160, 0, 80), 11.0, 1.2], [Vector3(-170, 0, -60), 10.0, 0.9], [Vector3(70, 0, -150), 11.0, 2.6]])
	_barrels_at([Vector3(-8, 0, 15), Vector3(10.5, 0, 14.5), Vector3(-18, 0, -9), Vector3(17.5, 0, -10), Vector3(8, 0, 160),
		Vector3(-10, 0, 158)])
	_zone_shards()
	_zone_growths()
	_zone_scatter()
	_flush_batches()


# ---------------------------------------------------------------- terrain

func _define_zones() -> void:
	flat_zones = [
		[Vector2(LANDING.x, LANDING.z), 16.0],
		[Vector2(0, -4), 30.0],
		[Vector2(HATCHERY.x, HATCHERY.z), 16.0], [Vector2(HATCH_HEART.x, HATCH_HEART.z), 8.0],
		[Vector2(BULKHEAD.x, BULKHEAD.z), 14.0], [Vector2(BULKHEAD.x, BULKHEAD.z + 16.0), 8.0],
		[Vector2(BULKHEAD.x + 14.0, BULKHEAD.z - 1.5), 8.0], [Vector2(BULK_HEART.x, BULK_HEART.z), 9.0],
		[Vector2(SPINE.x, SPINE.z), 22.0],
		[Vector2(DROPSHIP.x, DROPSHIP.z), 13.0],
		[Vector2(UPLINK_W.x, UPLINK_W.z), 11.0], [Vector2(UPLINK_E.x, UPLINK_E.z), 11.0],
		[Vector2(POD_DRIFT.x, POD_DRIFT.z), 7.0], [Vector2(POD_VENT.x, POD_VENT.z), 7.0], [Vector2(NEST_G.x, NEST_G.z), 8.0],
		[Vector2(HEART.x, HEART.z), 46.0],
		[Vector2(0, -50), 8.0],
		[Vector2(HOLD.x, HOLD.z), HOLD_R + 2.0],
	]
	# the bulkheads: one across the south, one across the north that turns
	# into the corridor's walls, and the chamber's round wall
	var ring: Array = []
	var gap := asin(CORR_X / CHAMBER_R)
	for i in 41:
		var th := lerpf(gap, TAU - gap, i / 40.0)
		ring.append(Vector2(HEART.x + sin(th) * CHAMBER_R, HEART.z + cos(th) * CHAMBER_R))
	ridges = [
		[Vector2(-215, 62), Vector2(-100, 58), Vector2(0, 64), Vector2(100, 58), Vector2(215, 62)],
		[Vector2(-215, -62), Vector2(-60, -58), Vector2(-CORR_X, CORR_Z0), Vector2(-CORR_X, CORR_Z1)],
		[Vector2(215, -62), Vector2(60, -58), Vector2(CORR_X, CORR_Z0), Vector2(CORR_X, CORR_Z1)],
		ring,
	]
	passes = [
		[Vector2(-125, 60), 9.0], [Vector2(0, 64), 11.0], [Vector2(130, 60), 10.0],
		[Vector2(-150, -60), 10.0], [Vector2(-95, -59), 9.0], [Vector2(95, -59), 9.0], [Vector2(150, -60), 9.0],
	]
	trails = [
		[Vector2(LANDING.x, LANDING.z), Vector2(0, 64)], [Vector2(0, 64), Vector2(0, 24)],
		[Vector2(0, 150), Vector2(-60, 120)], [Vector2(-60, 120), Vector2(HATCHERY.x + 18, HATCHERY.z - 6)],
		[Vector2(0, 150), Vector2(70, 130)], [Vector2(70, 130), Vector2(130, 60)],
		[Vector2(0, -26), Vector2(0, -56)], [Vector2(-22, -6), Vector2(UPLINK_W.x + 12, UPLINK_W.z)],
		[Vector2(22, -6), Vector2(UPLINK_E.x - 12, UPLINK_E.z)], [Vector2(-60, -20), Vector2(-95, -59)],
		[Vector2(-95, -59), Vector2(BULKHEAD.x + 10, BULKHEAD.z + 20)], [Vector2(60, -20), Vector2(95, -59)],
		[Vector2(95, -59), Vector2(SPINE.x - 10, SPINE.z + 20)], [Vector2(-125, 60), Vector2(-140, 20)],
		[Vector2(0, -56), Vector2(0, -108)],
	]
	acid = [[Vector3(-62, 0, 92), 9.0], [Vector3(42, 0, 146), 8.0], [Vector3(-58, 0, 22), 8.0], [Vector3(66, 0, 2), 9.0],
		[Vector3(-160, 0, -92), 10.0], [Vector3(96, 0, -92), 9.0], [Vector3(0, 0, -84), 4.0],
		[Vector3(-30, 0, -176), 6.0], [Vector3(20, 0, -122), 4.0], [Vector3(170, 0, 150), 8.0]]
	# far-edge entrances in the hull (wave spawns in tests)
	for p in [Vector3(-190, 0, 120), Vector3(190, 0, 120), Vector3(-190, 0, -20), Vector3(190, 0, -20)]:
		spawn_points.append(p)
		spawn_dirs.append(Vector2(signf(p.x), 0))
		flat_zones.append([Vector2(p.x, p.z), 6.0])
	# glowing fluid: the hatchery's pools first (ship._hatchery() rings them
	# with egg pods), then the reactor bowl and a few on the deck
	pools = [[Vector2(HATCHERY.x, HATCHERY.z), 5.5], [Vector2(HATCHERY.x + 8, HATCHERY.z + 6), 3.4],
		[Vector2(HATCHERY.x - 6, HATCHERY.z - 8), 3.0], [Vector2(HATCHERY.x - 8, HATCHERY.z + 6), 3.0],
		[Vector2(HEART.x, HEART.z), 6.0], [Vector2(SPINE_HEART.x + 6, SPINE_HEART.z - 6), 3.0],
		[Vector2(-40, -30), 3.0], [Vector2(44, 70), 2.8], [Vector2(150, -150), 3.2], [Vector2(-160, 150), 3.0]]
	floor_noise.seed = 23
	floor_noise.frequency = 0.035
	floor_noise.fractal_octaves = 3
	deck_noise.seed = 311
	deck_noise.frequency = 0.009
	deck_noise.fractal_octaves = 2
	hnoise2.seed = 8
	hnoise2.frequency = 0.2
	hull_noise.seed = 51
	hull_noise.frequency = 0.06
	hull_noise.fractal_octaves = 3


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
	var edge := maxf(absf(x), absf(z))
	# the chitin deck: low swells between the plates, on long slow rises
	var h := floor_noise.get_noise_2d(x, z) * 0.9 + hnoise2.get_noise_2d(x, z) * 0.08 + (deck_noise.get_noise_2d(x, z) * 0.5 + 0.5) * 3.0
	var mask := 1.0
	for fz in flat_zones:
		mask = minf(mask, smoothstep(fz[1], fz[1] + 12.0, p.distance_to(fz[0])))
	h *= mask
	h += _ridge_height(p) * (0.88 + 0.24 * (hull_noise.get_noise_2d(x * 0.5, z * 0.5) * 0.5 + 0.5))
	# the reactor sits in a shallow bowl
	h -= 1.0 * (1.0 - smoothstep(7.0, 15.0, p.distance_to(Vector2(HEART.x, HEART.z))))
	var wet := 0.0
	for pl in pools:
		var r: float = pl[1]
		var d := p.distance_to(pl[0])
		if d < r * 1.2:
			h -= 0.4 * (1.0 - smoothstep(r * 0.6, r * 1.1, d))
			wet = maxf(wet, 1.0 - smoothstep(r * 0.7, r * 0.95, d))
	# acid sits in shallow dips (membranes.gd draws the acid)
	for a in acid:
		var c: Vector3 = a[0]
		var r: float = a[1]
		var d := p.distance_to(Vector2(c.x, c.z))
		if d < r + 4.0:
			h -= 0.35 * (1.0 - smoothstep(r * 0.6, r + 3.0, d))
	# the hull all round: a steep wall with a torn top edge
	if edge > half + 1.0:
		var t := clampf((edge - half - 1.0) / ZWALL_RUN, 0.0, 1.0)
		var wall := ZWALL_TOP * (1.0 - sqrt(1.0 - t * t)) + hull_noise.get_noise_2d(x, z) * (0.4 + 2.5 * t * t)
		if edge > half + 1.0 + ZWALL_RUN:
			wall = ZWALL_TOP + hull_noise.get_noise_2d(x * 0.4, z * 0.4) * 3.0 - maxf(edge - half - ZWALL_RUN - 4.0, 0.0) * 1.2
		var gap := 0.0
		for i in spawn_points.size():
			var sp: Vector3 = spawn_points[i]
			var dir: Vector2 = spawn_dirs[i]
			var along := p.dot(dir)
			if along > 185.0 and along < 225.0:
				var across := absf(z - sp.z) if absf(dir.x) > 0.5 else absf(x - sp.x)
				gap = maxf(gap, (1.0 - smoothstep(4.0, 6.5, across)) * (1.0 - smoothstep(214.0, 220.0, along)))
		h = maxf(h, wall * (1.0 - gap))
	var path := 0.0
	if edge < half + 4.0:
		for t2 in trails:
			path = maxf(path, (1.0 - smoothstep(1.0, 3.0, _seg_dist(p, t2[0], t2[1]))) * 0.7)
		path = maxf(path, (1.0 - smoothstep(19.0, 27.0, p.distance_to(Vector2(0, -4)))) * 0.75)
		path = maxf(path, (1.0 - smoothstep(9.0, 15.0, p.distance_to(Vector2(LANDING.x, LANDING.z)))) * 0.6)
		path *= 0.4 + 1.0 * (hnoise2.get_noise_2d(x * 1.5, z * 1.5) * 0.5 + 0.5)
	return [h, clampf(path, 0.0, 1.0), wet]


# ---------------------------------------------------------------- the hull

## Zone batches: small detail draws only near the camera (layer 2, like the
## jungle's small vegetation), everything else per 64 m cell.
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


## Frames up the hull walls every 16 m, the corridor entrances in them, and
## torn plates along the top.
func _zone_hull() -> void:
	var hull: Material = mats.hull
	var n := int(half * 2.0 / 16.0)
	for i in n + 1:
		var t := -half + i * 16.0
		for side in 4:
			var dir: Vector2 = [Vector2(0, 1), Vector2(0, -1), Vector2(1, 0), Vector2(-1, 0)][side]
			var along: Vector2 = Vector2(absf(dir.y), absf(dir.x))
			var foot: Vector2 = along * t + dir * (half + 1.5)
			var near := false
			for sp in spawn_points:
				if Vector2(sp.x, sp.z).distance_to(foot) < 14.0:
					near = true
			if near:
				continue
			var pts: Array = []
			var e := half + 1.5
			while e <= half + ZWALL_RUN + 1.01:
				var q: Vector2 = along * t + dir * e
				pts.append(Vector3(q.x, height_at(q.x, q.y) + 0.5, q.y))
				e += 2.0
			var side_v := Vector3(along.x, 0, along.y)
			for k in pts.size() - 1:
				_batch(m_box, hull, _beam_xf(pts[k], pts[k + 1], side_v, 2.2, 1.6))
			if i % 2 == 0 and pts.size() > 2:
				# a stringer across to the next frame
				var top: Vector3 = pts[pts.size() - 2]
				var nq: Vector2 = along * (t + 16.0) + dir * (half + ZWALL_RUN - 1.0)
				if absf(t + 16.0) <= half:
					_batch(m_box, mats.corrode, _beam_xf(top, Vector3(nq.x, height_at(nq.x, nq.y) + 0.5, nq.y), Vector3.UP, 1.0, 0.8))
	# ruptured corridors in the hull: a torn frame and a membrane ring
	for i in spawn_points.size():
		var p: Vector3 = spawn_points[i]
		var d2: Vector2 = spawn_dirs[i]
		var out := Vector3(d2.x, 0, d2.y)
		var side := Vector3(-out.z, 0, out.x)
		_occupy(Vector2(p.x, p.z), Vector2(6, 6))
		var mouth := p + out * 13.0
		mouth.y = height_at(mouth.x, mouth.z)
		for s in [-1.0, 1.0]:
			var foot: Vector3 = mouth + side * s * 7.0
			_batch(m_box, mats.hull, _beam_xf(foot + Vector3.DOWN, foot + Vector3.UP * 14.0, out, 2.6, 2.4))
		_batch(m_box, mats.hull, _beam_xf(mouth - side * 8.0 + Vector3.UP * 11.0, mouth + side * 8.0 + Vector3.UP * 11.5, out, 2.0, 2.6))
		var ring := MeshInstance3D.new()
		ring.mesh = m_torus
		ring.material_override = mats.membrane
		ring.transform = Transform3D(Basis(side, out, Vector3.UP).scaled_local(Vector3(1.0, 1.4, 1.15)), mouth + Vector3.UP * 3.4 - out * 0.6)
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		deco.add_child(ring)


## Point on a great rib across the zone at z, angle th (0 = west wall top,
## PI = east), `inset` m in from its outer edge.
func _zrib_point(z: float, th: float, inset: float) -> Vector3:
	var a := half + ZWALL_RUN - 1.0 - inset
	var b := 78.0 - inset
	return Vector3(-a * cos(th), ZWALL_TOP - 2.0 + b * sin(th), z)


## Five colossal ribs arch over the zone from wall to wall, two of them
## snapped; the one over the reactor chamber carries the heart's conduits.
const GREAT_RIBS := {-150.0: "full", -84.0: "broken", -14.0: "full", 58.0: "broken", 128.0: "full"}


func _great_ribs() -> void:
	var hull: Material = mats.hull
	for z in GREAT_RIBS:
		var spans: Array = [[0.0, PI]] if GREAT_RIBS[z] == "full" else ([[0.0, 0.9], [PI - 0.65, PI]] if z < 0 else [[0.0, 0.6], [PI - 1.1, PI]])
		for span in spans:
			var n := int(ceil((span[1] - span[0]) / 0.035))
			var prev := Vector3.ZERO
			var prev_in := Vector3.ZERO
			for k in n + 1:
				var th: float = lerpf(span[0], span[1], float(k) / n)
				var pt := _zrib_point(z, th, 0.0)
				var pin := _zrib_point(z, th, 4.5)
				if k > 0:
					_batch(m_box, hull, _beam_xf(prev, pt, Vector3.BACK, 5.0, 4.0))
					_batch(m_box, hull, _beam_xf(prev_in, pin, Vector3.BACK, 2.0, 1.4))
					if k % 2 == 0:
						_batch(m_box, hull, _beam_xf(pt, pin, Vector3.BACK, 1.0, 0.9, 0.0))
				prev = pt
				prev_in = pin
			if GREAT_RIBS[z] == "broken":
				var tip_th: float = span[1] if span[0] == 0.0 else span[0]
				var tip := _zrib_point(z, tip_th, 0.0)
				var outp := _zrib_point(z, tip_th + (0.06 if span[0] == 0.0 else -0.06), 0.0)
				_batch(m_box, mats.corrode, _beam_xf(tip, tip.lerp(outp, 0.6) + Vector3(0, -2.0, 1.2), Vector3.BACK, 2.6, 3.0))


# ---------------------------------------------------------------- set pieces

## A concrete pad with landing lights where the dropship sets down.
func _landing_pad() -> void:
	var c := LANDING
	_occupy(Vector2(c.x, c.z), Vector2(10, 10))
	_box(Vector3(16, 0.2, 16), c + Vector3.UP * 0.1, mats.concrete, Vector3.ZERO, false)
	for s in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		_light(c + Vector3(s.x * 7.4, 0.35, s.y * 7.4), Color(1.0, 0.55, 0.2), 0.8, 6.0)
	_sandbag_arc(c, 11.0, PI - 0.6, PI + 0.6, 5)
	_flood_mast(c + Vector3(-9, 0, 6), c + Vector3(0, 0, -30))
	_crate_stacks([c + Vector3(9, 0, 4), c + Vector3(-9, 0, -2)], false)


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
			_solid_beam(a, b, Vector3.UP, 2.2, 1.8, mats.hull)
		else:
			_batch(m_box, mats.hull, _beam_xf(a, b, Vector3.UP, 2.2, 1.8))
		if k % 2 == 0:
			_batch(m_box, mats.corrode, _beam_xf(a + Vector3.UP * 1.4, b + Vector3.UP * 1.4, Vector3.UP, 1.0, 0.8))
	_occupy(Vector2(c.x - 23.0, c.z - 6.0), Vector2(3, 3))
	_occupy(Vector2(c.x + 21.0, c.z - 6.0), Vector2(3, 3))
	# torn conduits hanging off the rib
	for k in 3:
		var from: Vector3 = pts[4 + k * 2]
		_hanging_cable(from, from + Vector3(sr.randf_range(-3, 3), -from.y + height_at(from.x, from.z) + 3.4, sr.randf_range(-6, -3)), 1.0, 0.3, mats.conduit)
	_glow_light(c + Vector3(0, 6.0, -12.0), THORN, 1.6, 18.0)


## The corridor to the reactor: hull frames arching over it every 6 m (well
## out of reach), torn plating hanging off them, and Thorn light.
func _corridor() -> void:
	var z := CORR_Z0 - 4.0
	var k := 0
	while z > CORR_Z1 + 2.0:
		var pts: Array = []
		for i in 9:
			var th := lerpf(0.0, PI, i / 8.0)
			var x := -cos(th) * (CORR_X - 8.0)
			pts.append(Vector3(x, 4.5 + sin(th) * 8.0, z))
		pts[0].y = height_at(pts[0].x, z) + 0.5
		pts[8].y = height_at(pts[8].x, z) + 0.5
		for i in 8:
			_batch(m_box, mats.hull, _beam_xf(pts[i], pts[i + 1], Vector3.BACK, 1.4, 1.2))
		if k % 2 == 0:
			_hanging_cable(pts[2], pts[6], 1.4, 0.24, mats.conduit)
		if k % 3 == 1:
			_glow_light(Vector3(0, 7.0, z), THORN, 1.0, 12.0)
		z -= 6.0
		k += 1


## The reactor chamber: the heart in its bowl and claws (the wave map's
## reactor at 1.6x), conduits running out to the walls and up to the great
## rib overhead, and Thorn light round the walls.
func _chamber() -> void:
	var c := HEART
	var s := 1.6
	_occupy(Vector2(c.x, c.z), Vector2(11, 11))
	var floor_y := height_at(c.x, c.z)
	var core_y := floor_y + 6.3 * s
	var core := MeshInstance3D.new()
	core.mesh = m_sph
	core.material_override = mats.core
	core.position = Vector3(c.x, core_y, c.z)
	core.scale = Vector3.ONE * 2.5 * s
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	deco.add_child(core)
	core.add_to_group("reactor_core")
	var rmesh := TorusMesh.new()
	rmesh.inner_radius = 3.1 * s
	rmesh.outer_radius = 3.5 * s
	rmesh.rings = 40
	rmesh.ring_segments = 8
	for k in 2:
		var ring := MeshInstance3D.new()
		ring.mesh = rmesh
		ring.material_override = mats.hull
		ring.position = core.position
		ring.rotation = Vector3(0.5 + k * 0.9, k * 1.3, 0.3 - k * 0.5)
		deco.add_child(ring)
	_glow_light(core.position, THORN, 2.0, 30.0)
	for k in 6:
		var a := deg_to_rad(15.0 + k * 60.0)
		var dir := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-dir.z, 0, dir.x)
		var pts: Array = []
		for st in 7:
			var f := st / 6.0
			pts.append(c + dir * (6.2 - 3.4 * f * f) * s + Vector3.UP * (floor_y - 0.6 + f * 8.6 * s))
		for st in 6:
			var w := lerpf(1.1, 0.45, st / 6.0) * s
			if st < 2:
				_solid_beam(pts[st], pts[st + 1], side, w, w * 1.2, mats.chitin)
			else:
				_batch(m_box, mats.chitin, _beam_xf(pts[st], pts[st + 1], side, w, w * 1.2))
		var tip: Vector3 = pts[6]
		_batch(m_cone, mats.spike, Transform3D(Basis(side, (tip - (pts[5] as Vector3)).normalized(), dir).scaled_local(Vector3(0.35, 1.6, 0.35) * s), tip + Vector3.UP * 0.6 * s), false)
		# a conduit out across the floor to the wall, half buried
		var far := c + dir * 44.0 + side * rng.randf_range(-6.0, 6.0)
		var cpts: Array = []
		for st in 13:
			var q := (c + dir * 6.4 * s).lerp(far, st / 12.0)
			q.y = height_at(q.x, q.z) - 0.25
			cpts.append(q)
		_cable(cpts, 0.45, mats.conduit)
	# conduits up to the great rib overhead
	for k in 4:
		var from := Vector3(c.x + cos(k * 1.6) * 2.6, core_y + 2.4, c.z + sin(k * 1.6) * 2.6)
		var to := _zrib_point(-150.0, 0.5 * PI + (k - 1.5) * 0.12, 4.5)
		_hanging_cable(from, to, 6.0 + k * 2.0, 0.4, mats.conduit)
	# light round the walls, spikes in the bowl's rim
	for k in 10:
		var a := TAU * k / 10.0 + 0.3
		var p := c + Vector3(cos(a), 0, sin(a)) * 44.0
		p.y = height_at(p.x, p.z)
		_glow_light(p + Vector3.UP * 4.0, THORN, 1.2, 16.0)
	for k in 14:
		var a := rng.randf() * TAU
		var p := c + Vector3(cos(a), 0, sin(a)) * rng.randf_range(12.0, 15.0)
		p.y = height_at(p.x, p.z)
		var hgt := rng.randf_range(1.0, 2.6)
		_batch(m_cone, mats.spike, Transform3D(Basis.from_euler(Vector3(rng.randf_range(-0.3, 0.3), 0, rng.randf_range(-0.3, 0.3))).scaled_local(Vector3(0.25, hgt, 0.25)), p + Vector3.UP * hgt * 0.4), false)
	# keep scatter off the floor the Colossus walks and the holdout ring
	_occupy(Vector2(c.x, c.z), Vector2(44, 44))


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
		# open-zone shortcuts: the hatchery pass, opened from the north side
		# only; the north-east pass, with a pylon on each side
		{"id": "hatchery_pass", "title": "Hatchery Pass Gate", "at": Vector3(-125, 0, 60), "yaw": 0.0, "half_w": 17.0, "optional": true,
			"pylons": [Vector3(-136, 0, 43), Vector3(-114, 0, 43)]},
		{"id": "spine_pass", "title": "Spine Pass Gate", "at": Vector3(150, 0, -60), "yaw": 0.0, "half_w": 17.0, "optional": true,
			"pylons": [Vector3(140, 0, -44), Vector3(160, 0, -77)]},
	]


## Gate bodies (they block movement and the navmesh until membranes.gd opens
## them) and their chitin frames.
func _gates() -> void:
	if not mats.has("gate"):
		var m := Shaders.enemy_skin(Color(0.3, 0.05, 0.16), THORN, 1.4)
		mats["gate"] = m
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
		mi.mesh = bm
		mi.material_override = mats.gate
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		body.add_child(mi)
		body.position = Vector3(at.x, (top + bottom) * 0.5, at.z)
		body.basis = b
		nav_region.add_child(body)
		# frame: posts at the ends (up the walls) and a lintel
		for s in [-1.0, 1.0]:
			var foot: Vector3 = at + b * Vector3(s * (hw + 0.4), 0, 0)
			foot.y = height_at(foot.x, foot.z) - 1.0
			_batch(m_box, mats.hull, _beam_xf(foot, Vector3(foot.x, top + 1.5, foot.z), b.x, 1.6, 1.8))
		_batch(m_box, mats.hull, _beam_xf(at + b * Vector3(-hw - 1.0, 0, 0) + Vector3.UP * (top + 0.6 - at.y),
			at + b * Vector3(hw + 1.0, 0, 0) + Vector3.UP * (top + 0.6 - at.y), Vector3.UP, 1.4, 2.0))
		_occupy(Vector2(at.x, at.z), Vector2(hw + 1.0, hw + 1.0) if absf(yaw) > 0.7 else Vector2(hw + 1.0, 3.0))
		for p in spec.pylons:
			_occupy(Vector2(p.x, p.z), Vector2(2.5, 2.5))
		gates[str(spec.id)] = {"body": body, "mesh": mi, "spec": spec}


# ---------------------------------------------------------------- objective props

## Relay masts beside the uplink rings.
func _uplink_masts() -> void:
	for u in [UPLINK_W, UPLINK_E]:
		var base := Vector3(u.x - 3.5, height_at(u.x - 3.5, u.z - 3.5), u.z - 3.5)
		_occupy(Vector2(u.x, u.z), Vector2(10, 10))
		_radio_mast(base, 16.0, false)
		_box(Vector3(1.6, 0.4, 1.6), base + Vector3.UP * 0.2, mats.concrete)


## Keep scatter off the hives, the sites, the holdout ring and the acid.
func _objective_sites() -> void:
	for p in [HATCH_HEART, BULK_HEART, SPINE_HEART]:
		_occupy(Vector2(p.x, p.z), Vector2(5, 5))
	for p in HATCH_PODS + BULK_PODS + SPINE_PODS + HATCH_ALARMS + BULK_ALARMS + SPINE_ALARMS + [POD_DRIFT, POD_VENT]:
		_occupy(Vector2(p.x, p.z), Vector2(3.0, 3.0))
	for p in [CACHE_DROP, CACHE_W, INTEL_LZ, INTEL_BASE, INTEL_HATCH, INTEL_DROP, INTEL_BULK, INTEL_GATE, NEST_G]:
		_occupy(Vector2(p.x, p.z), Vector2(2.5, 2.5))
	_occupy(Vector2(HOLD.x, HOLD.z), Vector2(HOLD_R + 2.0, HOLD_R + 2.0))
	_occupy(Vector2(0, -4), Vector2(27, 27))
	for a in acid:
		var c: Vector3 = a[0]
		_occupy(Vector2(c.x, c.z), Vector2(a[1], a[1]))
	# the corridor floor stays clear
	_occupy(Vector2(0, (CORR_Z0 + CORR_Z1) * 0.5), Vector2(CORR_X, (CORR_Z0 - CORR_Z1) * 0.5 + 4.0))


# ---------------------------------------------------------------- scatter

## Broken hull plates standing out of the deck: tall cover in the open.
func _zone_shards() -> void:
	var placed := 0
	var tries := 0
	var want := 70
	while placed < want and tries < 3000:
		tries += 1
		var p := Vector2(rng.randf_range(-half + 8, half - 8), rng.randf_range(-half + 8, half - 8))
		if not _is_free(p, 5.0) or _mask_at(path_mask, p.x, p.y) > 0.25 or _mask_at(wet_mask, p.x, p.y) > 0.2 \
				or _ridge_height(p) > 0.3:
			continue
		placed += 1
		var hgt := rng.randf_range(3.5, 7.5)
		var w := rng.randf_range(2.5, 4.5)
		var yaw := rng.randf() * TAU
		var tilt := rng.randf_range(-0.25, 0.25)
		var y := height_at(p.x, p.y)
		_box(Vector3(w, hgt, 0.5), Vector3(p.x, y + hgt * 0.42, p.y), mats.hull if placed % 3 else mats.corrode, Vector3(0, yaw, tilt))
		var bs := Basis.from_euler(Vector3(0, yaw, tilt))
		_batch(m_box, mats.hull, Transform3D(bs.scaled_local(Vector3(0.5, hgt * 1.05, 1.1)), Vector3(p.x, y + hgt * 0.42, p.y) + bs * Vector3(w * 0.5, 0, 0)))
		_occupy(p, Vector2(w * 0.6, w * 0.6))


## Chitin growths: knobbly mounds, some sprouting Thorn spikes.
func _zone_growths() -> void:
	var placed := 0
	var tries := 0
	while placed < 220 and tries < 5000:
		tries += 1
		var p := Vector2(rng.randf_range(-half + 6, half - 6), rng.randf_range(-half + 6, half - 6))
		if not _is_free(p, 2.5) or _mask_at(path_mask, p.x, p.y) > 0.4 or _ridge_height(p) > 0.5:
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
			_batch(m_rock, mats.chitin, Transform3D(Basis.from_euler(Vector3(rng.randf() * 0.4, rng.randf() * TAU, 0)).scaled_local(Vector3(s * 1.0, s * 0.75, s * 0.9) * (1.0 - k * 0.2)), body.position + o))
		if rng.randf() < 0.5:
			for k in rng.randi_range(1, 3):
				var hgt := rng.randf_range(1.0, 2.2) * s
				var o := Vector3(rng.randf_range(-0.4, 0.4), 0, rng.randf_range(-0.4, 0.4)) * s
				_batch(m_cone, mats.spike, Transform3D(Basis.from_euler(Vector3(rng.randf_range(-0.35, 0.35), 0, rng.randf_range(-0.35, 0.35))).scaled_local(Vector3(0.18, hgt, 0.18) * s), body.position + o + Vector3.UP * (s * 0.4 + hgt * 0.4)), false)
		_occupy(p, Vector2(s, s))


## Small batched detail: debris at the foot of the walls and across the deck,
## glowing vein blisters, and spores hanging round the set pieces.
func _zone_scatter() -> void:
	for i in 900:
		var p := Vector2(rng.randf_range(-half + 2, half - 2), rng.randf_range(-half + 2, half - 2))
		if not _is_free(p, 0.5):
			continue
		var wall := _ridge_height(p) > 1.0
		var s := Vector3(rng.randf_range(0.2, 0.8), rng.randf_range(0.05, 0.25), rng.randf_range(0.2, 0.7)) * (2.2 if wall else 1.0)
		_sbatch(m_box, mats.hull if rng.randf() < 0.5 else mats.corrode, Transform3D(Basis.from_euler(Vector3(rng.randf_range(-0.3, 0.3), rng.randf() * TAU, rng.randf_range(-0.3, 0.3))).scaled_local(s), Vector3(p.x, height_at(p.x, p.y) + s.y * 0.3, p.y)))
	for i in 260:
		var cpos := Vector2(rng.randf_range(-half + 4, half - 4), rng.randf_range(-half + 4, half - 4))
		if not _is_free(cpos, 1.0) or _ridge_height(cpos) > 0.5:
			continue
		for k in rng.randi_range(3, 7):
			var p := cpos + Vector2(rng.randf_range(-1.5, 1.5), rng.randf_range(-1.5, 1.5))
			var s := rng.randf_range(0.12, 0.3)
			_sbatch(m_sph, mats.membrane, Transform3D(Basis().scaled(Vector3(s, s * 0.6, s)), Vector3(p.x, height_at(p.x, p.y) + s * 0.1, p.y)))
	var spore_mesh := SphereMesh.new()
	spore_mesh.radius = 1.0
	spore_mesh.height = 2.0
	spore_mesh.radial_segments = 6
	spore_mesh.rings = 3
	for centre in [HATCHERY, HEART, SPINE, BULKHEAD, Vector3(0, 0, -78), DROPSHIP, Vector3(-60, 0, -10), Vector3(70, 0, 40)]:
		for k in 40:
			var p: Vector3 = centre + Vector3(rng.randf_range(-16, 16), 0, rng.randf_range(-16, 16))
			p.y = height_at(p.x, p.z) + rng.randf_range(0.5, 9.0)
			var s := rng.randf_range(0.03, 0.07)
			_sbatch(spore_mesh, mats.spore, Transform3D(Basis().scaled(Vector3.ONE * s), p))


# ---------------------------------------------------------------- points

## Named places every enemy size must be able to walk between
## (tests/zonetest.gd), and where --at=<name> can start the player. The
## corridor past the Heart Gate and the chamber are sealed until the finale,
## so they aren't listed.
func pois() -> Dictionary:
	var d := {"landing": LANDING + Vector3(0, 0, -6), "base": FWD, "holdout": HOLD + Vector3(0, 0, 3),
		"hive approach": HATCHERY + Vector3(36, 0, -30), "hatchery": HATCHERY + Vector3(0, 0, -14),
		"hatchery heart": HATCH_HEART + Vector3(0, 0, -4), "bulkhead": BULKHEAD + Vector3(0, 0, 18),
		"bulkhead heart": BULK_HEART + Vector3(0, 0, -4), "spine": SPINE + Vector3(0, 0, 10), "spine heart": SPINE_HEART + Vector3(0, 0, 4),
		"dropship": DROPSHIP + Vector3(-14, 0, 0), "uplink west": UPLINK_W + Vector3(0, 0, 4), "uplink east": UPLINK_E + Vector3(0, 0, 4),
		"drift pod": POD_DRIFT + Vector3(0, 0, 4), "vent pod": POD_VENT + Vector3(0, 0, 4), "gantry nest": NEST_G + Vector3(0, 0, 3),
		"dropship cache": CACHE_DROP + Vector3(0, 0, 2), "west cache": CACHE_W + Vector3(0, 0, 2),
		"lz recorder": INTEL_LZ + Vector3(0, 0, 2), "base recorder": INTEL_BASE + Vector3(0, 0, 2),
		"hatchery recorder": INTEL_HATCH + Vector3(0, 0, 2), "dropship recorder": INTEL_DROP + Vector3(0, 0, 2),
		"bulkhead recorder": INTEL_BULK + Vector3(0, 0, 2), "gate recorder": INTEL_GATE + Vector3(0, 0, 2),
		"heart gate": Vector3(0, 0, -50), "hatchery pass north": Vector3(-125, 0, 44), "spine pass south": Vector3(150, 0, -44)}
	for i in HATCH_ALARMS.size():
		d["hatchery alarm %d" % i] = HATCH_ALARMS[i] + Vector3(0, 0, 1.5)
	for i in BULK_ALARMS.size():
		d["bulkhead alarm %d" % i] = BULK_ALARMS[i] + Vector3(0, 0, 1.5)
	for i in SPINE_ALARMS.size():
		d["spine alarm %d" % i] = SPINE_ALARMS[i] + Vector3(0, 0, 1.5)
	for i in passes.size():
		if i == 0 or i == 6:
			continue   # gated
		var c: Vector2 = passes[i][0]
		d["pass %d" % i] = Vector3(c.x, 0, c.y)
	return d


## Points beyond the sealed gates (tests walk them once the gates are open).
func sealed_pois() -> Dictionary:
	return {"corridor": Vector3(0, 0, -72), "inner corridor": Vector3(0, 0, -90), "chamber": HEART + Vector3(0, 0, 30),
		"heart": HEART + Vector3(0, 0, 20), "chamber north": HEART + Vector3(0, 0, -30)}


# ---------------------------------------------------------------- squads

## Squads for campaign/director.gd (see campaign/squad.gd). Tier 5: every
## type, bigger squads and forced elites. The corridor and the chamber have
## none: what waits behind each heart gate pours out when it tears open
## (membrane_gates() "behind").
## Facing: yaw 0 looks north (-z), PI south.
func squads() -> Array:
	var h := HATCHERY
	var b := BULKHEAD
	var s := SPINE
	return [
		# the Hatchery Hive: gate (with a howler for the alarm spores),
		# sentries, a patrol round the pools and the heart's guard
		{"id": "hatch_gate", "home": h + Vector3(20, 0, -18), "leash": 45.0, "members": [
			_m("trooper", h + Vector3(24, 0, -16), 0.8), _m("trooper", h + Vector3(16, 0, -22), 0.6).merged({"elite": "reflective"}),
			_m("stalker", h + Vector3(26, 0, -24), 0.7), _m("stalker", h + Vector3(18, 0, -12), 0.9),
			_m("howler", h + Vector3(22, 0, -20), 0.7), _m("lancer", h + Vector3(12, 0, -26), 0.5)]},
		{"id": "hatch_sentries", "home": h + Vector3(0, 0, -26), "leash": 45.0, "members": [
			_m("sentry", h + Vector3(-10, 0, -28), 0.0), _m("sentry", h + Vector3(10, 0, -28), 0.0)]},
		{"id": "hatch_patrol", "home": h, "leash": 45.0, "members": _patrol(["stalker", "trooper", "trooper", "stalker"], [
			h + Vector3(22, 0, 8), h + Vector3(4, 0, 26), h + Vector3(-24, 0, 6), h + Vector3(-4, 0, -20)])},
		{"id": "hatch_core", "home": HATCH_HEART, "leash": 45.0, "members": [
			_m("bulwark", HATCH_HEART + Vector3(0, 0, 7), PI).merged({"elite": "warden"}),
			_m("trooper", HATCH_HEART + Vector3(6, 0, 3), PI * 0.8).merged({"elite": "regenerating"}),
			_m("trooper", HATCH_HEART + Vector3(-6, 0, 3), -PI * 0.8), _m("lancer", HATCH_HEART + Vector3(-7, 0, -5), -PI * 0.5),
			_m("stalker", HATCH_HEART + Vector3(5, 0, -5), PI * 0.5).merged({"elite": "splitter"})]},
		# the Bulkhead Hive: the gate on the trail up from the west passes,
		# lancers by the raised deck, the heart's guard behind the wall
		{"id": "bulk_gate", "home": b + Vector3(6, 0, 22), "leash": 45.0, "members": [
			_m("trooper", b + Vector3(0, 0, 24), PI), _m("trooper", b + Vector3(10, 0, 22), PI * 0.9).merged({"elite": "cloaked"}),
			_m("stalker", b + Vector3(-6, 0, 26), PI), _m("stalker", b + Vector3(14, 0, 26), PI * 0.8),
			_m("howler", b + Vector3(4, 0, 18), PI)]},
		{"id": "bulk_deck", "home": b + Vector3(18, 0, 2), "leash": 40.0, "members": [
			_m("lancer", b + Vector3(19, 0, 6), PI * 0.6), _m("lancer", b + Vector3(-12, 0, 8), -PI * 0.8).merged({"elite": "reflective"}),
			_m("sentry", b + Vector3(18, 0, -6), PI * 0.5)]},
		{"id": "bulk_core", "home": BULK_HEART, "leash": 45.0, "members": [
			_m("bulwark", BULK_HEART + Vector3(0, 0, 6), PI).merged({"elite": "volatile"}),
			_m("trooper", BULK_HEART + Vector3(7, 0, 2), PI * 0.8).merged({"elite": "warden"}),
			_m("trooper", BULK_HEART + Vector3(-7, 0, 2), -PI * 0.8), _m("stalker", BULK_HEART + Vector3(5, 0, -5), PI * 0.5),
			_m("stalker", BULK_HEART + Vector3(-5, 0, -5), -PI * 0.5)]},
		# the Spine Hive: a gate at the vertebrae, sentries, the heart's guard
		{"id": "spine_gate", "home": s + Vector3(-4, 0, 18), "leash": 45.0, "members": [
			_m("trooper", s + Vector3(-10, 0, 18), PI), _m("trooper", s + Vector3(2, 0, 20), PI).merged({"elite": "regenerating"}),
			_m("stalker", s + Vector3(-4, 0, 24), PI), _m("stalker", s + Vector3(8, 0, 24), PI),
			_m("howler", s + Vector3(6, 0, 14), PI * 0.8), _m("bulwark", s + Vector3(-2, 0, 12), PI)]},
		{"id": "spine_sentries", "home": s + Vector3(0, 0, 6), "leash": 45.0, "members": [
			_m("sentry", s + Vector3(-18, 0, 8), PI * 0.85), _m("sentry", s + Vector3(18, 0, 8), PI * 1.15)]},
		{"id": "spine_core", "home": SPINE_HEART, "leash": 45.0, "members": [
			_m("bulwark", SPINE_HEART + Vector3(0, 0, 7), PI).merged({"elite": "reflective"}),
			_m("lancer", SPINE_HEART + Vector3(8, 0, 3), PI * 0.8).merged({"elite": "warden"}),
			_m("trooper", SPINE_HEART + Vector3(-8, 0, 3), -PI * 0.8), _m("stalker", SPINE_HEART + Vector3(5, 0, -6), PI * 0.5).merged({"elite": "cloaked"})]},
		# uplink approaches
		{"id": "uplink_w_guard", "home": UPLINK_W + Vector3(22, 0, 4), "leash": 35.0, "members": [
			_m("sentry", UPLINK_W + Vector3(24, 0, -8), -1.6), _m("trooper", UPLINK_W + Vector3(20, 0, 10), -1.6),
			_m("trooper", UPLINK_W + Vector3(26, 0, 4), -1.6)]},
		{"id": "uplink_e_guard", "home": UPLINK_E + Vector3(-22, 0, -2), "leash": 35.0, "members": [
			_m("sentry", UPLINK_E + Vector3(-24, 0, 8), 1.6), _m("lancer", UPLINK_E + Vector3(-20, 0, -10), 1.6),
			_m("stalker", UPLINK_E + Vector3(-26, 0, 0), 1.6)]},
		# patrols
		{"id": "south_patrol", "home": Vector3(0, 0, 112), "leash": 40.0, "members": _patrol(["stalker", "trooper", "trooper", "stalker"], [
			Vector3(-50, 0, 108), Vector3(0, 0, 100), Vector3(60, 0, 96)])},
		{"id": "middle_patrol", "home": Vector3(0, 0, -30), "leash": 40.0, "members": _patrol(["trooper", "lancer", "stalker", "stalker"], [
			Vector3(-70, 0, -36), Vector3(0, 0, -34), Vector3(72, 0, -40)])},
		{"id": "west_camp", "home": Vector3(-160, 0, 30), "leash": 40.0, "members": [
			_m("trooper", Vector3(-160, 0, 26), PI), _m("stalker", Vector3(-155, 0, 32), PI * 0.6),
			_m("stalker", Vector3(-165, 0, 32), -PI * 0.6), _m("bulwark", Vector3(-160, 0, 36), PI)]},
		# minor sites
		{"id": "drift_guard", "home": POD_DRIFT, "leash": 35.0, "members": [
			_m("stalker", POD_DRIFT + Vector3(5, 0, -4), 0.0), _m("stalker", POD_DRIFT + Vector3(-5, 0, -4), 0.0),
			_m("trooper", POD_DRIFT + Vector3(0, 0, 6), PI).merged({"elite": "volatile"})]},
		{"id": "vent_guard", "home": POD_VENT, "leash": 35.0, "members": [
			_m("trooper", POD_VENT + Vector3(5, 0, 4), PI), _m("trooper", POD_VENT + Vector3(-5, 0, 4), PI),
			_m("lancer", POD_VENT + Vector3(0, 0, -6), PI)]},
		{"id": "nest_gantry", "home": NEST_G, "leash": 35.0, "members": [
			_m("lancer", NEST_G + Vector3(3, 0, 0), PI), _m("lancer", NEST_G + Vector3(-3, 0, 2), PI * 0.8),
			_m("lancer", NEST_G + Vector3(0, 0, -4), PI).merged({"elite": "cloaked"}), _m("trooper", NEST_G + Vector3(0, 0, 6), PI)]},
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
# and `reveals` / `requires` entries with "hulk.".

func hives() -> Array:
	return [
		# "ruins": the id the generic bot-hive job tracks
		{"id": "ruins", "title": "Hatchery Hive", "center": HATCHERY + Vector3(0, 0, -6), "radius": 34.0, "heart": HATCH_HEART,
			"pods": HATCH_PODS, "alarms": HATCH_ALARMS, "squads": ["hatch_gate", "hatch_sentries", "hatch_patrol", "hatch_core"],
			"outpost": {"name": "Hatchery Outpost", "at": HATCHERY + Vector3(22, 0, -28)}},
		{"id": "bulkhead", "title": "Bulkhead Hive", "center": BULKHEAD + Vector3(0, 0, -6), "radius": 34.0, "heart": BULK_HEART,
			"pods": BULK_PODS, "alarms": BULK_ALARMS, "squads": ["bulk_gate", "bulk_deck", "bulk_core"],
			"outpost": {"name": "Bulkhead Outpost", "at": BULKHEAD + Vector3(14, 0, 22)}},
		{"id": "spine", "title": "Spine Hive", "center": SPINE + Vector3(0, 0, -6), "radius": 34.0, "heart": SPINE_HEART,
			"pods": SPINE_PODS, "alarms": SPINE_ALARMS, "squads": ["spine_gate", "spine_sentries", "spine_core"],
			"outpost": {"name": "Spine Outpost", "at": SPINE + Vector3(-16, 0, 22)}},
	]


## The forward base: the wave map's base, overrun. Holding it takes it back.
func holdouts() -> Array:
	return [{"id": "base", "title": "Forward Base", "center": HOLD, "radius": HOLD_R, "waves": 3, "breaches": 4, "start_wave": 2,
		"outpost": {"name": "Forward Base", "at": FWD}}]


func uplinks() -> Array:
	return [
		{"id": "west", "title": "West Uplink", "center": UPLINK_W, "revealed": true,
			"reveals": ["hive.ruins", "hive.bulkhead", "cache.west", "intel.hatchery", "intel.bulkhead", "pod.vent"],
			"approaches": [UPLINK_W + Vector3(0, 0, 36), UPLINK_W + Vector3(32, 0, -14), UPLINK_W + Vector3(30, 0, 22)]},
		{"id": "east", "title": "East Uplink", "center": UPLINK_E, "revealed": true,
			"reveals": ["hive.spine", "nest.gantry", "cache.dropship", "intel.dropship", "pod.drift"],
			"approaches": [UPLINK_E + Vector3(0, 0, 36), UPLINK_E + Vector3(-34, 0, -8), UPLINK_E + Vector3(-24, 0, 28)]},
	]


func sites() -> Array:
	return [
		{"id": "landing", "kind": "intel", "title": "Landing Zone Recorder", "center": INTEL_LZ, "revealed": true,
			"reveals": ["holdout.base", "intel.base"], "text": [
				"COMMAND: That's the Hulk. Every hive you've burned grew from something that came out of this ship.",
				"COMMAND: The heart of it is still beating. Its reactor feeds every Thorn on the planet.",
				"COMMAND: Captain Hale's forward base is in the middle of the deck. We lost contact two days ago.",
				"COMMAND: Get the uplinks back up, take the base back, and find us a way to that reactor."]},
		{"id": "base", "kind": "intel", "title": "Forward Base Log", "center": INTEL_BASE, "reveals": ["intel.gate"], "text": [
				"CPT. HALE: Forward base, day thirty. The ribs groan at night like the whole ship is breathing.",
				"CPT. HALE: There's a corridor north to the reactor. A membrane closed it the day we got here.",
				"CPT. HALE: The three hives feed that membrane. Burn them, and Osei thinks it starves open.",
				"CPT. HALE: If you're hearing this, we didn't hold. Don't make the same mistake. Hold it."]},
		{"id": "hatchery", "kind": "intel", "title": "Dr. Osei's Notes", "center": INTEL_HATCH, "text": [
				"DR. OSEI: The hatchery pools are warm. The eggs aren't laid here, they're grown, straight out of the deck.",
				"DR. OSEI: Everything here is one organism. The ship, the hives, the soldiers. The reactor is its heart.",
				"DR. OSEI: The pylons by the gates are glands. Kill one and the membrane it feeds goes slack.",
				"DR. OSEI: Mind the green pools. That isn't water. It took the skin off Private Danjuma's hands."]},
		{"id": "dropship", "kind": "intel", "title": "Magpie Flight Recorder", "center": INTEL_DROP, "text": [
				"PILOT: Magpie, inbound with the last load. Something's moving under the ribs. Something big.",
				"PILOT: It's standing up. It's walking round the reactor like it's guarding it.",
				"PILOT: Pulling up, I can't, it's... Magpie going down short of the pad. Tell Hale. Tell Hale it's a Colossus."]},
		{"id": "bulkhead", "kind": "intel", "title": "Engineer's Recorder", "center": INTEL_BULK, "text": [
				"ENG. VARGA: The Colossus never leaves the chamber. It walks the same circle, round and round.",
				"ENG. VARGA: Its knees glow when it steps. Joints like that are weak points, on anything that walks.",
				"ENG. VARGA: Put it on the deck and the shield pylons in the chamber light up to cover it while it heals.",
				"ENG. VARGA: The reactor can be overloaded from the beacon at its foot. It'd take a while. You'd have to hold."]},
		{"id": "gate", "kind": "intel", "title": "Hale's Last Recorder", "center": INTEL_GATE, "text": [
				"CPT. HALE: This is the Heart Gate. It only opens when the hives are dead and the uplinks can see the chamber.",
				"CPT. HALE: Past it, three gates, a corridor, and the Colossus. Then the heart.",
				"CPT. HALE: Okafor, Reyes, Vance, everyone who held a jungle or a desert or a city so we could get here.",
				"CPT. HALE: Finish it. Overload the heart, and every Thorn on this world goes dark with it."]},
		{"id": "drift", "kind": "pod", "title": "Drift Seed Pod", "center": POD_DRIFT, "squads": ["drift_guard"]},
		{"id": "vent", "kind": "pod", "title": "Vent Seed Pod", "center": POD_VENT, "squads": ["vent_guard"]},
		{"id": "gantry", "kind": "nest", "title": "Gantry Lancer Nest", "center": NEST_G, "squads": ["nest_gantry"]},
		{"id": "dropship", "kind": "cache", "title": "Magpie's Cargo", "center": CACHE_DROP},
		{"id": "west", "kind": "cache", "title": "West Supply Cache", "center": CACHE_W},
	]


## The finale (campaign/finale.gd): the assault up the corridor to the
## reactor heart and the Thorn Colossus (campaign/bosses/colossus.gd). Opens
## when the hives, the uplinks and the forward base are done.
func apex() -> Dictionary:
	return {"id": "colossus", "title": "The Reactor Heart", "center": HEART, "radius": 46.0, "boss": "colossus",
		"script": "res://scripts/campaign/finale.gd", "revealed": true,
		"requires": ["hive.ruins", "hive.bulkhead", "hive.spine", "uplink.west", "uplink.east", "holdout.base"],
		"gates": ["heart_1", "heart_2", "heart_3"], "entry": Vector3(0, 0, -50),
		"path_r": COLOSSUS_R, "hold_r": HEART_HOLD_R, "waves": 7, "breaches": 4, "start_wave": 0,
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

## Blight pockets (campaign/blight.gd), each cleared by an objective.
func blight_pockets() -> Array:
	return [
		{"id": "hatchery", "name": "Hatchery", "hive": "hive.ruins", "poly": [Vector2(-200, 62), Vector2(-20, 62),
			Vector2(-20, 200), Vector2(-200, 200)]},
		{"id": "wreck", "name": "Dropship wreck", "hive": "pod.drift", "poly": [Vector2(20, 62), Vector2(200, 62),
			Vector2(200, 200), Vector2(20, 200)]},
		{"id": "deck", "name": "Middle deck", "hive": "holdout.base", "poly": [Vector2(-200, -60), Vector2(200, -60),
			Vector2(200, 60), Vector2(-200, 60)]},
		{"id": "bulkhead", "name": "Bulkhead", "hive": "hive.bulkhead", "poly": [Vector2(-200, -200), Vector2(-56, -200),
			Vector2(-56, -60), Vector2(-200, -60)]},
		{"id": "spine", "name": "Spine", "hive": "hive.spine", "poly": [Vector2(56, -200), Vector2(200, -200),
			Vector2(200, -60), Vector2(56, -60)]},
		{"id": "chamber", "name": "Reactor chamber", "hive": "apex.colossus", "poly": [Vector2(-56, -200), Vector2(56, -200),
			Vector2(56, -98), Vector2(-56, -98)]},
	]


## Acid pools (campaign/membranes.gd): [centre, radius].
func acid_pools() -> Array:
	return acid


## No First Night here: the Hulk's nights bring counterattacks, hunts and
## pods. A counterattack opens at wave 5, not at 2 x threat (wave 11 at
## threat 5, bigger than the finale's last stand).
func world_events() -> Dictionary:
	return {"counterattack_start_wave": 4}
