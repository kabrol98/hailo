extends "res://scripts/levels/arctic.gd"
## Campaign zone: Frost, 400 m of ice shelf (tier 3). The Frost Array (the
## wave map's radar station) stands near the middle, unheld: capturing it is
## the zone's capstone holdout. Ice ridges crowned with seracs split the rest
## into five pockets joined by passes: the Thorn seed frozen into the glacier
## to the north-west, the radio mast field to the north-east, the fuel depot
## to the east, and to the west the frozen lake where the icebreaker lies and
## Rime, the siege bulwark, waits on the ice. The dropship lands on the south
## edge. Ice cliffs ring the whole shelf.
##
## Objectives (campaign/campaign.gd builds them): hives at the fuel depot (id
## "ruins": the generic bot-hive job looks for that id), the mast field and the
## seed; the Frost Array holdout; uplinks west and east; two snowcat escorts
## (campaign/escort.gd); minor sites; Rime's apex hunt, hidden until the
## glaciologist's recorder at the seed names it.
##
## Hazard (campaign/cold.gd): at night shields recharge slower away from heat
## (fires, heaters, burning wrecks, outposts), and blizzards blow through.

const ZONE_HALF := 200.0
const ZONE_GRID_HALF := 240

## The Frost Array: the station at the wave map's spot, its holdout ring round it.
const ARRAY := Vector3(0, 0, 8)
const HOLDOUT_R := 28.0
const LANDING := Vector3(0, 0, 168)
## The fuel depot hive (east pocket): the depot's hangar, tanks and wrecks.
const DEPOT_AT := Vector3(138, 0, 58)
const DEPOT_HEART := Vector3(153, 0, 56)
const DEPOT_PODS := [Vector3(126, 0, 44), Vector3(154, 0, 74), Vector3(124, 0, 72)]
const DEPOT_ALARMS := [Vector3(146, 0, 42), Vector3(124, 0, 54)]
## The mast field hive (north-east pocket).
const MASTS_AT := Vector3(122, 0, -142)
const MASTS_HEART := Vector3(138, 0, -148)
const MASTS_PODS := [Vector3(106, 0, -134), Vector3(132, 0, -124), Vector3(116, 0, -162)]
const MASTS_ALARMS := [Vector3(136, 0, -132), Vector3(108, 0, -152)]
## The seed hive (north-west pocket): the Thorn seed frozen into the glacier.
const SEED_AT := Vector3(-122, 0, -140)
const SEED_HEART := Vector3(-110, 0, -130)
const SEED_PODS := [Vector3(-138, 0, -130), Vector3(-104, 0, -148), Vector3(-126, 0, -160)]
const SEED_ALARMS := [Vector3(-112, 0, -152), Vector3(-134, 0, -144)]
## Raised snow banks behind each hive, where its lancers stand: [centre, radius, height].
const KNOLLS := [[Vector2(162, 80), 13.0, 4.0], [Vector2(150, -168), 13.0, 4.0], [Vector2(-150, -166), 13.0, 4.0],
	[Vector2(52, -100), 12.0, 3.5]]
## Uplink masts.
const UPLINK_W := Vector3(-142, 0, 8)
const UPLINK_E := Vector3(148, 0, -26)
## Minor sites.
const POD_FIELD := Vector3(-44, 0, 76)
const NEST_PASS := Vector3(52, 0, -100)
const NEST_E := Vector3(108, 0, 134)
const NEST_W := Vector3(-108, 0, 62)
const CACHE_SE := Vector3(168, 0, 168)
const CACHE_NW := Vector3(-170, 0, -178)
const INTEL_LZ := Vector3(-14, 0, 158)
const INTEL_ARRAY := Vector3(-22, 0, 40)
const INTEL_DEPOT := Vector3(112, 0, 70)
const INTEL_MASTS := Vector3(96, 0, -122)
const INTEL_SEED := Vector3(-100, 0, -116)
const INTEL_SHIP := Vector3(-96, 0, 150)
## The apex arena: the frozen lake in the west pocket, the icebreaker frozen
## in at its western shore, Rime on the open ice (campaign/bosses/rime.gd).
const APEX := Vector3(-128, 0, 128)
const APEX_R := 26.0
const LAKE_C := Vector2(-128, 128)
const LAKE_RAD := Vector2(36, 32)
const SHIP_AT := Vector3(-168, 0, 130)
const SHIP_ROT := 0.08
const CACHE_SHIP := Vector3(-160, 0, 110)
## Escort roads (campaign/escort.gd): the snowcats drive these.
const CONVOY_ROAD := [Vector3(10, 0, 156), Vector3(12, 0, 128), Vector3(22, 0, 98), Vector3(24, 0, 66), Vector3(16, 0, 40)]
const RIDGE_ROAD := [Vector3(-34, 0, 16), Vector3(-50, 0, 5), Vector3(-70, 0, 1), Vector3(-96, 0, 6), Vector3(-118, 0, 10),
	Vector3(-130, 0, 11)]

## Ridges as polylines [points], each with the passes cut through it.
const RIDGE_H := 13.0
var ridges: Array = []
var passes: Array = []
## [from, to] trail segments (the trodden path mask)
var trails: Array = []
## Escort roads as 2D segments (flattened, kept clear of scatter).
var roads: Array = []
## Fires, heaters and burning wrecks: [position, radius] (heat_sources()).
var heat: Array = []


func _init() -> void:
	level_seed = 6151
	cover_color = Color(0.8, 0.84, 0.9)
	half = ZONE_HALF
	grid_half = ZONE_GRID_HALF
	chunk_size = 64.0
	nav_y = Vector2(-4.0, 40.0)
	grass_scale = 0.5
	player_spawn = LANDING + Vector3(0, 0.5, -6)


func _layout() -> void:
	_define_zones()
	_terrain()
	_bounds()
	_station()
	_array_yard()
	_depot(DEPOT_AT)
	_mast_field(MASTS_AT)
	# the level's mast field (arctic.gd _mast_field() spots)
	for o in [Vector3(-6, 0, -5), Vector3(5, 0, -7), Vector3(-7, 0, 6), Vector3(7, 0, 4), Vector3(0, 0, -1)]:
		_mast_guard(MASTS_AT + o)
	_seed(SEED_AT)
	_lake(LAKE_C, LAKE_RAD, SHIP_AT, SHIP_ROT)
	_ship(SHIP_AT, SHIP_ROT)
	_landing_pad()
	_uplink_masts()
	_heaters()
	_objective_sites()
	_apex_arena()
	_ridge_seracs()
	_zone_glacier()
	_zone_rocks()
	_zone_pines()
	_zone_flags()
	_tussocks()
	_snowfall()


func _define_zones() -> void:
	flat_zones = [
		[Vector2(ARRAY.x, ARRAY.z), HOLDOUT_R + 4.0],
		[Vector2(DEPOT_AT.x, DEPOT_AT.z), 20.0], [Vector2(MASTS_AT.x, MASTS_AT.z), 18.0], [Vector2(SEED_AT.x, SEED_AT.z), 14.0],
		[Vector2(LANDING.x, LANDING.z), 14.0],
		[Vector2(UPLINK_W.x, UPLINK_W.z), 11.0], [Vector2(UPLINK_E.x, UPLINK_E.z), 11.0],
		[Vector2(POD_FIELD.x, POD_FIELD.z), 7.0], [Vector2(NEST_E.x, NEST_E.z), 8.0], [Vector2(NEST_W.x, NEST_W.z), 8.0],
		[Vector2(APEX.x, APEX.z), APEX_R + 8.0], [Vector2(SHIP_AT.x, SHIP_AT.z), 14.0],
	]
	# an east-west ridge north of the array with three passes, one running
	# north from it (a pass halfway), and one each side of the middle running
	# south: five pockets, north-west, north-east, west, middle and east
	ridges = [
		[Vector2(-215, -62), Vector2(-130, -55), Vector2(-60, -66), Vector2(0, -58), Vector2(70, -64), Vector2(140, -56), Vector2(215, -60)],
		[Vector2(0, -215), Vector2(6, -150), Vector2(-4, -100), Vector2(2, -60)],
		[Vector2(-66, -58), Vector2(-72, 30), Vector2(-62, 110), Vector2(-70, 215)],
		[Vector2(68, -60), Vector2(74, 40), Vector2(64, 120), Vector2(72, 215)],
	]
	passes = [
		[Vector2(-120, -58), 11.0], [Vector2(8, -60), 12.0], [Vector2(125, -58), 11.0],
		[Vector2(2, -128), 10.0],
		[Vector2(-70, 1), 11.0], [Vector2(-65, 124), 10.0],
		[Vector2(72, -6), 10.0], [Vector2(68, 136), 10.0],
	]
	trails = [
		[Vector2(0, 26), Vector2(8, -60)], [Vector2(8, -60), Vector2(-120, -58)], [Vector2(-120, -58), Vector2(SEED_AT.x, SEED_AT.z + 14)],
		[Vector2(8, -60), Vector2(125, -58)], [Vector2(125, -58), Vector2(MASTS_AT.x, MASTS_AT.z + 14)],
		[Vector2(8, -60), Vector2(2, -128)],
		[Vector2(26, 0), Vector2(72, -6)], [Vector2(72, -6), Vector2(DEPOT_AT.x - 14, DEPOT_AT.z - 6)],
		[Vector2(72, -6), Vector2(UPLINK_E.x - 8, UPLINK_E.z)],
		[Vector2(-130, 11), Vector2(-120, -58)],
		[Vector2(-65, 124), Vector2(APEX.x + 30, APEX.z - 4)],
		[Vector2(16, 40), Vector2(68, 136)], [Vector2(68, 136), Vector2(NEST_E.x, NEST_E.z)],
	]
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


func _lake_zone_e(p: Vector2) -> float:
	return ((p - LAKE_C) / LAKE_RAD).length()


func _road_dist(p: Vector2) -> float:
	var d := 1e9
	for s in roads:
		d = minf(d, _seg_dist(p, s[0], s[1]))
	return d


func _raw_height(x: float, z: float) -> Array:
	var p := Vector2(x, z)
	# long wind drifts on a gently rolling shelf
	var dr := drift_noise.get_noise_2d(x * 1.4, z * 0.6) * 0.5 + 0.5
	var h := pow(dr, 1.4) * 2.0 + (hnoise.get_noise_2d(x, z) * 0.5 + 0.5) * 3.5 + hnoise2.get_noise_2d(x * 0.5, z * 2.0) * 0.08
	var mask := 1.0
	for fz in flat_zones:
		mask = minf(mask, smoothstep(fz[1], fz[1] + 14.0, p.distance_to(fz[0])))
	h *= mask
	var droad := _road_dist(p)
	# the escort roads are graded: the drifts fall away over a few metres
	h *= lerpf(0.25, 1.0, smoothstep(3.0, 10.0, droad))
	var wet := 0.0
	for k in KNOLLS:
		h += float(k[2]) * (1.0 - smoothstep(0.0, float(k[1]), p.distance_to(k[0])))
	h += _ridge_height(p) * (0.85 + 0.3 * (hnoise.get_noise_2d(x * 3.0, z * 3.0) * 0.5 + 0.5))
	# the frozen lake: a flat sheet with a scoured shore
	var e := _lake_zone_e(p)
	h = lerpf(h, ICE_Y - 0.05, 1.0 - smoothstep(0.9, 1.15, e))
	wet = maxf(wet, (1.0 - smoothstep(1.0, 1.3, e)) * 0.85)
	# the seed punched a shallow crater with a raised rim
	var ds := p.distance_to(Vector2(SEED_AT.x, SEED_AT.z))
	h += -1.3 * (1.0 - smoothstep(0.0, 8.0, ds)) + 0.9 * exp(-pow((ds - 9.0) / 2.5, 2.0))
	wet = maxf(wet, (1.0 - smoothstep(6.0, 11.0, ds)) * 0.7)
	wet = maxf(wet, (1.0 - smoothstep(8.0, 16.0, p.distance_to(Vector2(DEPOT_AT.x, DEPOT_AT.z)))) * 0.45)
	# ice cliffs all round
	var edge := maxf(absf(x), absf(z))
	var cliff := smoothstep(half - 10.0, half + 6.0, edge)
	if cliff > 0.0:
		var top := 18.0 + cliff_noise.get_noise_2d(x, z) * 6.0 + maxf(edge - half, 0.0) * 0.3
		h = lerpf(h, maxf(h, top), cliff)
	var path := 0.0
	if edge < half - 4.0:
		for t in trails:
			var d2 := _seg_dist(p, t[0], t[1])
			path = maxf(path, (1.0 - smoothstep(1.2, 3.0, d2)) * 0.8)
		path = maxf(path, (1.0 - smoothstep(2.0, 4.5, droad)) * 0.95)
		path = maxf(path, (1.0 - smoothstep(10.0, 18.0, p.distance_to(Vector2(0, 16)))) * 0.7)
		path = maxf(path, (1.0 - smoothstep(9.0, 15.0, p.distance_to(Vector2(DEPOT_AT.x, DEPOT_AT.z)))) * 0.6)
		path *= 0.7 + 0.6 * (hnoise2.get_noise_2d(x * 2.0, z * 2.0) * 0.5 + 0.5)
		path *= smoothstep(0.85, 1.0, e)
	return [h, clampf(path, 0.0, 1.0), clampf(wet, 0.0, 1.0)]


## Named places every enemy size must be able to walk between
## (tests/zonetest.gd), and where --at=<name> can start the player.
func pois() -> Dictionary:
	var d := {"landing": LANDING + Vector3(0, 0, -4), "array": ARRAY + Vector3(0, 0, 6), "holdout": ARRAY + Vector3(0, 0, 6),
		"hive approach": Vector3(96, 0, 34), "depot": DEPOT_AT + Vector3(-14, 0, 0), "depot heart": DEPOT_HEART + Vector3(-4, 0, 0),
		"masts": MASTS_AT + Vector3(0, 0, 14), "masts heart": MASTS_HEART + Vector3(-4, 0, 0),
		"seed": SEED_AT + Vector3(0, 0, 14), "seed heart": SEED_HEART + Vector3(0, 0, 4),
		"uplink west": UPLINK_W + Vector3(0, 0, 4), "uplink east": UPLINK_E + Vector3(0, 0, 4),
		"field pod": POD_FIELD + Vector3(0, 0, 4), "pass nest": NEST_PASS, "east nest": NEST_E, "west nest": NEST_W,
		"se cache": CACHE_SE + Vector3(0, 0, 2), "nw cache": CACHE_NW + Vector3(0, 0, 2), "ship cache": CACHE_SHIP + Vector3(0, 0, 2),
		"lz recorder": INTEL_LZ + Vector3(0, 0, 2), "array recorder": INTEL_ARRAY + Vector3(0, 0, 2),
		"depot recorder": INTEL_DEPOT + Vector3(0, 0, 2), "masts recorder": INTEL_MASTS + Vector3(0, 0, 2),
		"seed recorder": INTEL_SEED + Vector3(0, 0, 2), "ship recorder": INTEL_SHIP + Vector3(0, 0, 2),
		"apex": APEX + Vector3(8, 0, 8), "apex approach": APEX + Vector3(52, 0, -6)}
	for i in DEPOT_ALARMS.size():
		d["depot alarm %d" % i] = DEPOT_ALARMS[i] + Vector3(0, 0, 1.5)
	for i in MASTS_ALARMS.size():
		d["masts alarm %d" % i] = MASTS_ALARMS[i] + Vector3(0, 0, 1.5)
	for i in SEED_ALARMS.size():
		d["seed alarm %d" % i] = SEED_ALARMS[i] + Vector3(0, 0, 1.5)
	for i in passes.size():
		var c: Vector2 = passes[i][0]
		d["pass %d" % i] = Vector3(c.x, 0, c.y)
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


# ---------------------------------------------------------------- the array

## The Frost Array's yard at zone scale: two watchtowers, containers and
## barriers outside the holdout's breaches, lamp posts, fire drums.
func _array_yard() -> void:
	# (the holdout's breaches are at 24 m on the diagonals: kept clear)
	_tower(Vector3(-24, 0, 10), Vector3(-1, 0, 0))
	_tower(Vector3(24, 0, 4), Vector3(1, 0, 0))
	_container(Vector3(-8, 0, 20), 0.25, mats.blue)
	_container(Vector3(10, 0, 18), -0.3, mats.orange)
	_container(Vector3(-25, 0, -4), 1.4, mats.orange)
	_container(Vector3(-25, 2.6, -4), 1.5, mats.blue)
	_container(Vector3(-10, 0, -26), 0.1, mats.blue)
	_snowcat(Vector3(-6, 0, 28), 2.7, false)
	_barrier(Vector3(-20, 0, 38), Vector3(-14, 0, 40))
	_barrier(Vector3(24, 0, 34), Vector3(30, 0, 30))
	_barrier(Vector3(31, 0, 8), Vector3(31, 0, 14))
	_crate_stacks([Vector3(4, 0, 22), Vector3(-20, 0, 14), Vector3(20, 0, 12), Vector3(-6, 0, -24)])
	_lamp_posts([Vector3(-8, 0, 32), Vector3(8, 0, 32), Vector3(-22, 0, 2), Vector3(12, 0, -6)], Color(1.0, 0.82, 0.6))
	_barrels_at([Vector3(-14, 0, 16), Vector3(9, 0, 13), Vector3(16, 0, 14), Vector3(-2, 0, -21)])


# ---------------------------------------------------------------- heat

## Fire drums, a brazier at the landing zone and burning snowcat wrecks: the
## heat sources the cold hazard counts (heat_sources()). The station's own
## heaters warm its inside; the depot's burning wreck is one too.
func _heaters() -> void:
	heat = [[Vector3(0, 0, -3), 10.0], [DEPOT_AT + Vector3(-6.5, 0, -4.5), 9.0]]
	for p in [Vector3(-3, 0, 24), Vector3(20, 0, -4), LANDING + Vector3(-9, 0, -8), UPLINK_W + Vector3(5, 0, -8),
			UPLINK_E + Vector3(-6, 0, 8), Vector3(30, 0, 112), MASTS_AT + Vector3(-12, 0, 16), Vector3(-92, 0, 140)]:
		_fire_drum(p)
		heat.append([p, 7.0])
	for w in [[Vector3(54, 0, 22), 0.9], [Vector3(-44, 0, -36), 2.2], [Vector3(-152, 0, 48), 0.3], [Vector3(84, 0, -170), 1.7],
			[Vector3(-56, 0, -150), 2.9], [Vector3(150, 0, 128), 0.5]]:
		var p: Vector3 = w[0]
		_snowcat(p, float(w[1]), true)
		var y := height_at(p.x, p.z)
		_wreck_fire(Vector3(p.x, y + 2.2, p.z))
		_deco_mesh(m_cyl, mats.scorch, Vector3(p.x, y + 0.03, p.z), Vector3(3.2, 0.02, 2.6), Vector3(0, float(w[1]), 0), null, false)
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

## A concrete pad with landing lights where the dropship sets down.
func _landing_pad() -> void:
	var c := LANDING
	_occupy(Vector2(c.x, c.z), Vector2(10, 10))
	_box(Vector3(16, 0.2, 16), c + Vector3.UP * 0.1, mats.concrete, Vector3.ZERO, false)
	for s in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		_light(c + Vector3(s.x * 7.4, 0.35, s.y * 7.4), Color(1.0, 0.55, 0.2), 0.8, 6.0)
	_sandbag_arc(c, 11.0, -0.6, 0.6, 5)
	_container(c + Vector3(-14, 0, 2), 1.5, mats.orange)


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


## Keep pines and rocks off the hives' growths, the sites, the holdout ring
## and the escort roads.
func _objective_sites() -> void:
	for h in [DEPOT_HEART, MASTS_HEART, SEED_HEART]:
		_occupy(Vector2(h.x, h.z), Vector2(4, 4))
	for p in DEPOT_PODS + MASTS_PODS + SEED_PODS + DEPOT_ALARMS + MASTS_ALARMS + SEED_ALARMS + [POD_FIELD]:
		_occupy(Vector2(p.x, p.z), Vector2(2.5, 2.5))
	for p in [CACHE_SE, CACHE_NW, CACHE_SHIP, INTEL_LZ, INTEL_ARRAY, INTEL_DEPOT, INTEL_MASTS, INTEL_SEED, INTEL_SHIP]:
		_occupy(Vector2(p.x, p.z), Vector2(2.0, 2.0))
	for p in [NEST_PASS, NEST_E, NEST_W]:
		_occupy(Vector2(p.x, p.z), Vector2(4.0, 4.0))
	_occupy(Vector2(ARRAY.x, ARRAY.z), Vector2(HOLDOUT_R + 2.0, HOLDOUT_R + 2.0))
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
	for k in KNOLLS:
		_occupy(k[0], Vector2(6.0, 6.0))


## Rime's arena: the open lake ice (the lake itself is _lake()), ice blocks
## and frozen cargo round the rim for cover, outside its reach, with a gap to
## the east where the trail from the pass comes in. Its own random stream.
func _apex_arena() -> void:
	var c := APEX
	var ar := RandomNumberGenerator.new()
	ar.seed = 5521
	_occupy(Vector2(c.x, c.z), Vector2(APEX_R + 8.0, APEX_R + 8.0))
	for i in 18:
		var a := TAU * i / 18.0
		if absf(angle_difference(a, 0.0)) < 0.4:
			continue   # the way in from the pass
		var r := APEX_R + 6.0 + ar.randf_range(-0.6, 1.2)
		var p := c + Vector3(cos(a), 0, sin(a)) * r
		if Vector2(p.x - SHIP_AT.x, p.z - SHIP_AT.z).length() < 14.0:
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
		_deco_mesh(shards[i % 3], mats.glacier, Vector3.ZERO, s * 0.6, Vector3.ZERO, col)
	# floodlights on poles at the shore, pointing in (they come on at dusk)
	for a in [0.9, 2.3, 4.0, 5.4]:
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

## Seracs along the ridge crests: faceted blue ice, no colliders (nothing
## walks up there; the crest's slopes are too steep for the navmesh).
func _ridge_seracs() -> void:
	var xfs: Array = [[], [], []]
	for r in ridges:
		for i in r.size() - 1:
			var a: Vector2 = r[i]
			var b: Vector2 = r[i + 1]
			var n := int(a.distance_to(b) / 5.0)
			for k in n:
				var p := a.lerp(b, (k + rng.randf()) / n) + Vector2(rng.randf_range(-2.0, 2.0), rng.randf_range(-2.0, 2.0))
				var gy := height_at(p.x, p.y)
				if gy < RIDGE_H * 0.7 or maxf(absf(p.x), absf(p.y)) > half - 6.0:
					continue
				var s := Vector3(rng.randf_range(1.6, 3.2), rng.randf_range(3.0, 7.5), rng.randf_range(1.4, 2.6))
				var bs := Basis.from_euler(Vector3(rng.randf_range(-0.2, 0.2), rng.randf() * TAU, rng.randf_range(-0.2, 0.2)))
				xfs[k % 3].append(Transform3D(bs * Basis.from_scale(s), Vector3(p.x, gy + s.y * 0.2, p.y)))
	for i in 3:
		_multimesh(shards[i], mats.glacier, xfs[i])


## Seracs set into the foot of the outer ice cliffs.
func _zone_glacier() -> void:
	var xfs: Array = [[], [], []]
	var steps := int(half * 2.0 / 7.0)
	for side in 4:
		for i in steps:
			var t := lerpf(-half, half, (i + rng.randf()) / steps)
			var d := half - rng.randf_range(4.0, 8.0)
			var p := [Vector2(t, d), Vector2(t, -d), Vector2(d, t), Vector2(-d, t)][side] as Vector2
			if not _is_free(p, 3.0):
				continue
			for k in rng.randi_range(1, 3):
				var q := p + Vector2(rng.randf_range(-3.0, 3.0), rng.randf_range(-3.0, 3.0))
				var s := Vector3(rng.randf_range(2.0, 3.8), rng.randf_range(4.5, 10.0), rng.randf_range(1.8, 3.0))
				var bs := Basis.from_euler(Vector3(rng.randf_range(-0.2, 0.2), rng.randf() * TAU, rng.randf_range(-0.2, 0.2)))
				xfs[(i + k) % 3].append(Transform3D(bs * Basis.from_scale(s), Vector3(q.x, height_at(q.x, q.y) + s.y * 0.15, q.y)))
	for i in 3:
		_multimesh(shards[i], mats.glacier, xfs[i])


func _zone_rocks() -> void:
	for i in _count(22):
		var p := Vector2(rng.randf_range(-(half - 8), half - 8), rng.randf_range(-(half - 8), half - 8))
		if not _is_free(p, 2.5) or _mask_at(path_mask, p.x, p.y) > 0.4 or _lake_zone_e(p) < 1.2 or _ridge_height(p) > 1.0:
			continue
		var s := rng.randf_range(0.8, 2.4)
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


## Snow-laden pines: stands at the foot of the ridges and the outer cliffs,
## and a few out on the open shelf.
func _zone_pines() -> void:
	var spots: Array = []
	var tries := 0
	var want := _count(60)
	while spots.size() < want and tries < want * 30:
		tries += 1
		var p := Vector2(rng.randf_range(-(half - 6), half - 6), rng.randf_range(-(half - 6), half - 6))
		var rh := _ridge_height(p)
		var edge := maxf(absf(p.x), absf(p.y))
		# mostly where the ground rises: ridge feet and the outer ring
		var near_wall := (rh > 0.3 and rh < 5.0) or edge > half - 24.0
		if not near_wall and rng.randf() < 0.75:
			continue
		if not _is_free(p, 2.5) or _mask_at(path_mask, p.x, p.y) > 0.3 or _lake_zone_e(p) < 1.2 or rh >= 5.0:
			continue
		var ok := true
		for t in spots:
			if (t as Vector2).distance_squared_to(p) < 16.0:
				ok = false
				break
		if ok:
			spots.append(p)
	var trunks: Array = []
	var tiers: Array = []
	var caps: Array = []
	for p in spots:
		var sc := rng.randf_range(0.8, 1.3)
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
		if use_kit:
			_kit_add("Pine_%d" % rng.randi_range(1, 5), _ground_xf(p, sc, 0.2), "tree")
			continue
		var base := body.position
		var hgt := 7.5 * sc
		trunks.append(Transform3D(Basis().scaled(Vector3(0.22 * sc, hgt * 0.5, 0.22 * sc)), base + Vector3.UP * hgt * 0.25))
		for k in 4:
			var f := float(k) / 4.0
			var w := (2.4 - f * 1.7) * sc
			var y := hgt * (0.22 + f * 0.2)
			var tb := Basis(Vector3.UP, rng.randf() * TAU)
			tiers.append(Transform3D(tb.scaled(Vector3(w, hgt * 0.32, w)), base + Vector3.UP * (y + hgt * 0.16)))
			caps.append(Transform3D(tb.scaled(Vector3(w * 0.82, hgt * 0.14, w * 0.82)), base + Vector3.UP * (y + hgt * 0.2)))
	if not trunks.is_empty():
		_multimesh(m_cyl, mats.bark, trunks)
		_multimesh(m_cone, mats.pine, tiers)
		_multimesh(m_cone, mats.snowcap, caps)


## Bamboo route flags along both escort roads and the trails to the passes.
func _zone_flags() -> void:
	var poles: Array = []
	var flags: Array = []
	var segs: Array = roads.duplicate()
	segs.append_array(trails)
	for s in segs:
		var a: Vector2 = s[0]
		var b: Vector2 = s[1]
		var dir := (b - a).normalized()
		var side := Vector2(-dir.y, dir.x)
		var n := int(a.distance_to(b) / 9.0)
		for k in range(1, n):
			var p := a + dir * (k * 9.0) + side * 3.6 * (1.0 if k % 2 == 0 else -1.0)
			if _ridge_height(p) > 0.5 or _lake_zone_e(p) < 1.05 or p.distance_to(Vector2(ARRAY.x, ARRAY.z)) < HOLDOUT_R + 2.0:
				continue
			var y := height_at(p.x, p.y)
			var lean := Basis(Vector3(side.x, 0, side.y), rng.randf_range(-0.08, 0.08))
			poles.append(Transform3D(lean * Basis.from_scale(Vector3(0.025, 1.7, 0.025)), Vector3(p.x, y + 0.7, p.y)))
			var fb := lean * Basis(Vector3.UP, rng.randf_range(-0.4, 0.4) + atan2(dir.x, dir.y))
			flags.append(Transform3D(fb * Basis.from_scale(Vector3(0.4, 0.26, 0.01)), Vector3(p.x, y + 1.38, p.y) + fb * Vector3(0.2, 0, 0)))
	_multimesh(m_cyl, mats.wood, poles, [], false, 2)
	_multimesh(m_box, mats.flag, flags, [], false, 2)


## Dead grass and snowy bushes by the pines (the wave map's, at zone scale).
func _tussocks() -> void:
	var bushes: Array = []
	for t in tree_spots:
		if rng.randf() < 0.5:
			continue
		var p: Vector2 = t + Vector2(rng.randf_range(-3.0, 3.0), rng.randf_range(-3.0, 3.0))
		if not _is_free(p, 0.5) or _mask_at(path_mask, p.x, p.y) > 0.4:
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
## Tier 3: hives hold 20 or so with lancers on the snow banks behind them, a
## bulwark at the gate and the heart, sentries, a howler, and forced elites.
func squads() -> Array:
	var d := DEPOT_AT
	var m := MASTS_AT
	var s := SEED_AT
	var out: Array = [
		# ---- the fuel depot hive: its gate faces the trail in from the pass
		{"id": "depot_gate", "home": d + Vector3(-22, 0, -4), "leash": 45.0, "members": [
			_m("bulwark", d + Vector3(-22, 0, -4), PI / 2).merged({"elite": "regenerating"}),
			_m("trooper", d + Vector3(-20, 0, -10), PI / 2), _m("trooper", d + Vector3(-20, 0, 2), PI / 2),
			_m("stalker", d + Vector3(-26, 0, -2), PI / 2), _m("howler", d + Vector3(-16, 0, -6), PI / 2)]},
		{"id": "depot_sentries", "home": d + Vector3(-18, 0, 6), "leash": 45.0, "members": [
			_m("sentry", d + Vector3(-18, 0, 10), PI * 0.6), _m("sentry", d + Vector3(-16, 0, -16), PI * 0.4)]},
		{"id": "depot_bank", "home": Vector3(162, 0, 80), "leash": 45.0, "members": [
			_m("lancer", Vector3(160, 0, 78), PI * 0.75), _m("lancer", Vector3(165, 0, 82), PI * 0.8),
			_m("lancer", Vector3(158, 0, 84), PI * 0.6), _m("trooper", Vector3(156, 0, 76), PI * 0.7)]},
		{"id": "depot_patrol", "home": d, "leash": 45.0, "members": _patrol(["stalker", "trooper", "trooper", "stalker"], [
			d + Vector3(-24, 0, 16), d + Vector3(8, 0, 24), d + Vector3(26, 0, 2), d + Vector3(6, 0, -24)])},
		{"id": "depot_core", "home": DEPOT_HEART, "leash": 45.0, "members": [
			_m("bulwark", DEPOT_HEART + Vector3(-6, 0, 0), PI / 2),
			_m("trooper", DEPOT_HEART + Vector3(-4, 0, 6), PI * 0.6).merged({"elite": "warden"}),
			_m("trooper", DEPOT_HEART + Vector3(-4, 0, -6), PI * 0.4), _m("stalker", DEPOT_HEART + Vector3(4, 0, 6), PI * 0.5),
			_m("stalker", DEPOT_HEART + Vector3(4, 0, -6), PI * 0.5), _m("lancer", DEPOT_HEART + Vector3(6, 0, 0), PI / 2)]},
		# ---- the mast field hive: its gate faces south, to the trail from the pass
		{"id": "masts_gate", "home": m + Vector3(0, 0, 18), "leash": 45.0, "members": [
			_m("bulwark", m + Vector3(0, 0, 20), PI), _m("trooper", m + Vector3(-6, 0, 18), PI),
			_m("trooper", m + Vector3(6, 0, 18), PI).merged({"elite": "reflective"}),
			_m("stalker", m + Vector3(-10, 0, 22), PI), _m("howler", m + Vector3(4, 0, 14), PI)]},
		{"id": "masts_sentries", "home": m + Vector3(0, 0, 24), "leash": 45.0, "members": [
			_m("sentry", m + Vector3(-14, 0, 22), PI * 0.9), _m("sentry", m + Vector3(14, 0, 22), PI * 1.1)]},
		{"id": "masts_bank", "home": Vector3(150, 0, -168), "leash": 45.0, "members": [
			_m("lancer", Vector3(148, 0, -166), PI * 0.8), _m("lancer", Vector3(153, 0, -170), PI * 0.85),
			_m("lancer", Vector3(146, 0, -172), PI * 0.7), _m("trooper", Vector3(144, 0, -164), PI * 0.8)]},
		{"id": "masts_patrol", "home": m, "leash": 45.0, "members": _patrol(["trooper", "stalker", "stalker", "trooper"], [
			m + Vector3(-22, 0, 10), m + Vector3(-18, 0, -22), m + Vector3(20, 0, -22), m + Vector3(24, 0, 10)])},
		{"id": "masts_core", "home": MASTS_HEART, "leash": 45.0, "members": [
			_m("bulwark", MASTS_HEART + Vector3(-6, 0, 4), PI * 0.7),
			_m("trooper", MASTS_HEART + Vector3(-2, 0, 8), PI).merged({"elite": "warden"}),
			_m("trooper", MASTS_HEART + Vector3(-8, 0, -2), PI / 2), _m("stalker", MASTS_HEART + Vector3(4, 0, 6), PI),
			_m("lancer", MASTS_HEART + Vector3(6, 0, -4), PI * 0.8)]},
		# ---- the seed hive: its gate faces south, to the trail from the west pass
		{"id": "seed_gate", "home": s + Vector3(0, 0, 18), "leash": 45.0, "members": [
			_m("bulwark", s + Vector3(-2, 0, 20), PI), _m("trooper", s + Vector3(-8, 0, 18), PI),
			_m("trooper", s + Vector3(6, 0, 18), PI), _m("stalker", s + Vector3(10, 0, 22), PI).merged({"elite": "cloaked"}),
			_m("howler", s + Vector3(0, 0, 14), PI)]},
		{"id": "seed_sentries", "home": s + Vector3(0, 0, 22), "leash": 45.0, "members": [
			_m("sentry", s + Vector3(-14, 0, 20), PI * 1.1), _m("sentry", s + Vector3(14, 0, 22), PI * 0.9)]},
		{"id": "seed_bank", "home": Vector3(-150, 0, -166), "leash": 45.0, "members": [
			_m("lancer", Vector3(-148, 0, -164), PI * 1.2), _m("lancer", Vector3(-153, 0, -168), PI * 1.15),
			_m("lancer", Vector3(-146, 0, -170), PI * 1.3), _m("trooper", Vector3(-144, 0, -162), PI * 1.2)]},
		{"id": "seed_patrol", "home": s, "leash": 45.0, "members": _patrol(["stalker", "trooper", "stalker", "trooper"], [
			s + Vector3(22, 0, 10), s + Vector3(20, 0, -22), s + Vector3(-20, 0, -22), s + Vector3(-24, 0, 10)])},
		{"id": "seed_core", "home": SEED_HEART, "leash": 45.0, "members": [
			_m("bulwark", SEED_HEART + Vector3(0, 0, 7), PI),
			_m("trooper", SEED_HEART + Vector3(6, 0, 4), PI * 0.8).merged({"elite": "warden"}),
			_m("trooper", SEED_HEART + Vector3(-6, 0, 4), PI * 1.2), _m("stalker", SEED_HEART + Vector3(6, 0, -4), PI / 2),
			_m("lancer", SEED_HEART + Vector3(8, 0, -2), PI * 0.6)]},
		# ---- sentries on the uplinks' approaches
		{"id": "uplink_east_sentries", "home": UPLINK_E + Vector3(-22, 0, 4), "leash": 30.0, "members": [
			_m("sentry", UPLINK_E + Vector3(-24, 0, 12), PI / 2), _m("sentry", UPLINK_E + Vector3(-20, 0, -6), PI / 2)]},
		{"id": "uplink_west_sentries", "home": UPLINK_W + Vector3(20, 0, 2), "leash": 30.0, "members": [
			_m("sentry", UPLINK_W + Vector3(22, 0, 10), -PI / 2), _m("sentry", UPLINK_W + Vector3(20, 0, -8), -PI / 2)]},
		# ---- patrols, one per open pocket
		# (out of earshot of the array and the landing zone, whose fights would
		# otherwise drag it in)
		{"id": "south_patrol", "home": Vector3(38, 0, 92), "leash": 40.0, "members": _patrol(["trooper", "stalker", "stalker", "lancer"], [
			Vector3(18, 0, 80), Vector3(46, 0, 84), Vector3(50, 0, 112)])},
		{"id": "west_patrol", "home": Vector3(-120, 0, 30), "leash": 40.0, "members": _patrol(["trooper", "trooper", "stalker"], [
			Vector3(-104, 0, -22), Vector3(-160, 0, 26), Vector3(-112, 0, 86)])},
		{"id": "east_patrol", "home": Vector3(120, 0, 10), "leash": 40.0, "members": _patrol(["stalker", "trooper", "trooper", "bulwark"], [
			Vector3(100, 0, -6), Vector3(166, 0, 12), Vector3(120, 0, 104)])},
		{"id": "north_patrol", "home": Vector3(60, 0, -82), "leash": 40.0, "members": _patrol(["trooper", "stalker", "lancer"], [
			Vector3(26, 0, -84), Vector3(84, 0, -86), Vector3(70, 0, -170)])},
		# ---- minor sites
		{"id": "pod_guard", "home": POD_FIELD, "leash": 35.0, "members": [
			_m("stalker", POD_FIELD + Vector3(5, 0, -4), 0.0), _m("stalker", POD_FIELD + Vector3(-5, 0, -4), 0.0),
			_m("trooper", POD_FIELD + Vector3(0, 0, 6), PI), _m("bulwark", POD_FIELD + Vector3(6, 0, 4), -PI / 2)]},
		{"id": "nest_pass", "home": NEST_PASS, "leash": 35.0, "members": [
			_m("lancer", NEST_PASS + Vector3(-2, 0, 2), PI * 1.25), _m("lancer", NEST_PASS + Vector3(3, 0, -1), PI * 1.2),
			_m("lancer", NEST_PASS + Vector3(0, 0, -4), PI * 1.3), _m("trooper", NEST_PASS + Vector3(-4, 0, 6), PI * 1.25)]},
		{"id": "nest_east", "home": NEST_E, "leash": 35.0, "members": [
			_m("lancer", NEST_E + Vector3(0, 0, -3), PI / 2), _m("lancer", NEST_E + Vector3(3, 0, 3), PI * 0.6),
			_m("trooper", NEST_E + Vector3(-5, 0, 0), PI / 2).merged({"elite": "volatile"})]},
		{"id": "nest_west", "home": NEST_W, "leash": 35.0, "members": [
			_m("lancer", NEST_W + Vector3(0, 0, -3), -PI / 2), _m("lancer", NEST_W + Vector3(-3, 0, 3), -PI * 0.6),
			_m("stalker", NEST_W + Vector3(5, 0, 0), -PI / 2), _m("trooper", NEST_W + Vector3(2, 0, 5), -PI / 2)]},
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
# and `reveals` entries with "frost.".

func hives() -> Array:
	return [
		# id "ruins": the generic bot-hive job (tools/test.sh) tracks hive.ruins
		# (each centre, where the bot walks, is open ground with the heart in
		# sight: the depot's hangar and the mast field's hut stood in the way)
		{"id": "ruins", "title": "Fuel Depot Hive", "center": DEPOT_HEART + Vector3(-3, 0, 8), "radius": 34.0, "heart": DEPOT_HEART,
			"pods": DEPOT_PODS, "alarms": DEPOT_ALARMS,
			"squads": ["depot_gate", "depot_sentries", "depot_bank", "depot_patrol", "depot_core"],
			"outpost": {"name": "Depot Outpost", "at": DEPOT_AT + Vector3(-14, 0, 2)}},
		{"id": "masts", "title": "Mast Field Hive", "center": MASTS_HEART + Vector3(-6, 0, 8), "radius": 34.0, "heart": MASTS_HEART,
			"pods": MASTS_PODS, "alarms": MASTS_ALARMS,
			"squads": ["masts_gate", "masts_sentries", "masts_bank", "masts_patrol", "masts_core"],
			"outpost": {"name": "Mast Field Outpost", "at": MASTS_AT + Vector3(0, 0, 14)}},
		{"id": "seed", "title": "Seed Hive", "center": SEED_HEART + Vector3(-2, 0, 8), "radius": 32.0, "heart": SEED_HEART,
			"pods": SEED_PODS, "alarms": SEED_ALARMS,
			"squads": ["seed_gate", "seed_sentries", "seed_bank", "seed_patrol", "seed_core"],
			"outpost": {"name": "Seed Outpost", "at": SEED_AT + Vector3(0, 0, 16)}},
	]


func holdouts() -> Array:
	return [{"id": "array", "title": "Frost Array", "center": ARRAY, "radius": HOLDOUT_R, "waves": 5, "breaches": 4,
		"capstone": true, "revealed": true, "outpost": {"name": "Frost Array", "at": ARRAY + Vector3(0, 0, 10), "pad": true}}]


func uplinks() -> Array:
	return [
		{"id": "west", "title": "West Uplink", "center": UPLINK_W, "revealed": true,
			"reveals": ["hive.seed", "nest.west", "cache.nw", "intel.seed", "intel.ship", "escort.ridge"],
			"waves": [["stalker", "stalker", "trooper"], ["trooper", "trooper", "stalker", "lancer"], ["bulwark", "trooper", "stalker", "stalker"]],
			"approaches": [UPLINK_W + Vector3(0, 0, 38), UPLINK_W + Vector3(-30, 0, -24), UPLINK_W + Vector3(34, 0, -14)]},
		{"id": "east", "title": "East Uplink", "center": UPLINK_E, "revealed": true,
			"reveals": ["hive.ruins", "hive.masts", "nest.pass", "nest.east", "cache.se", "intel.depot", "intel.masts"],
			"waves": [["stalker", "stalker", "trooper"], ["trooper", "trooper", "stalker", "lancer"], ["bulwark", "trooper", "stalker", "stalker"]],
			"approaches": [UPLINK_E + Vector3(0, 0, 38), UPLINK_E + Vector3(28, 0, -14), UPLINK_E + Vector3(-34, 0, 8)]},
	]


func sites() -> Array:
	return [
		{"id": "landing", "kind": "intel", "title": "Landing Zone Recorder", "center": INTEL_LZ, "revealed": true,
			"reveals": ["escort.convoy", "pod.field", "intel.array"], "text": [
				"COMMAND: Verdant Hold, Command. The Frost Array went quiet four days ago. Last thing they sent was a weather report.",
				"COMMAND: The Thorn followed the cold down off the glacier. They're dug in at the depot, the mast field and that seed in the ice.",
				"COMMAND: There's a snowcat on the pad loaded with heater cores for the array. Walk it up the road; it won't drive into a fight alone.",
				"COMMAND: Get the uplinks talking and take the array back. And stay near a fire after dark: your shields hate this cold."]},
		{"id": "array", "kind": "intel", "title": "Array Logbook", "center": INTEL_ARRAY, "reveals": ["escort.ridge"], "text": [
				"DR. HALVORSEN: Generator two is down. We're burning drums in the yard to keep the shield packs charging.",
				"DR. HALVORSEN: Night four. They come out of the blizzards. You can't see them, and they can see you fine.",
				"DR. HALVORSEN: We're taking the second snowcat west, to the uplink. If the dish is up, someone will hear us."]},
		{"id": "field", "kind": "pod", "title": "Field Seed Pod", "center": POD_FIELD, "squads": ["pod_guard"]},
		{"id": "pass", "kind": "nest", "title": "Pass Lancer Nest", "center": NEST_PASS, "squads": ["nest_pass"]},
		{"id": "east", "kind": "nest", "title": "Shelf Lancer Nest", "center": NEST_E, "squads": ["nest_east"]},
		{"id": "west", "kind": "nest", "title": "Lake Road Lancer Nest", "center": NEST_W, "squads": ["nest_west"]},
		{"id": "se", "kind": "cache", "title": "Shelf Supply Cache", "center": CACHE_SE},
		{"id": "nw", "kind": "cache", "title": "Glacier Supply Cache", "center": CACHE_NW},
		{"id": "ship", "kind": "cache", "title": "Icebreaker Stores", "center": CACHE_SHIP},
		{"id": "depot", "kind": "intel", "title": "Depot Foreman's Log", "center": INTEL_DEPOT, "reveals": ["cache.se"], "text": [
				"FOREMAN OYELARAN: We set the old snowcats burning so the crews could warm up between runs. Funny how that worked.",
				"FOREMAN OYELARAN: Then the Thorn got into the fuel. The tanks hum now. Something's growing in the hangar.",
				"FOREMAN OYELARAN: If you're cold and you're stuck out here, find a wreck that's still burning. Stay by it."]},
		{"id": "masts", "kind": "intel", "title": "Mast Field Recorder", "center": INTEL_MASTS, "reveals": ["hive.seed"], "text": [
				"TECH WIRTH: The masts are picking up something under the ice to the north-west. A pulse, like a heartbeat.",
				"TECH WIRTH: It's the seed. The one the glaciologists were studying. It's awake, and everything out here answers it.",
				"TECH WIRTH: Something big went past the masts last night, heading for the lake. The ground shook."]},
		{"id": "seed", "kind": "intel", "title": "Glaciologist's Recorder", "center": INTEL_SEED, "reveals": ["apex.rime", "cache.ship"], "text": [
				"DR. SANTOS: Core sample twelve. The seed is feeding something out on the frozen lake, by the icebreaker.",
				"DR. SANTOS: The crews call it Rime. A bulwark, but grown huge, plated in ice-hard chitin. It shakes the ice when it walks.",
				"DR. SANTOS: Its plates crack under sustained fire. When it slams the ice, jump. And when it starts lobbing, keep moving."]},
		{"id": "ship", "kind": "intel", "title": "Icebreaker Captain's Log", "center": INTEL_SHIP, "reveals": ["cache.ship"], "text": [
				"CAPT. MOREAU: The Aurora's been frozen in since October. We moved the stores to the hold and the crew to the array.",
				"CAPT. MOREAU: There's a creature out on the ice that won't leave the ship alone. It circles, it slams, the hull rings like a bell.",
				"CAPT. MOREAU: Whoever reads this: the stores are yours. Just don't go out on the ice alone."]},
	]


## Snowcat escorts (campaign/escort.gd): {id, title, road: [Vector3], vehicle,
## hp, speed, ambushes: [{at: metres along the road, from: [Vector3], types}],
## revealed, reveals}. The convoy carries heater cores from the landing zone
## up to the array; the ridge run drives the second snowcat west through the
## pass to the uplink.
func escorts() -> Array:
	return [
		{"id": "convoy", "title": "Heater Convoy", "road": CONVOY_ROAD, "vehicle": "snowcat",
			"ambushes": [
				{"at": 30.0, "from": [Vector3(-14, 0, 112), Vector3(42, 0, 120)], "types": ["stalker", "stalker", "trooper", "trooper"]},
				{"at": 78.0, "from": [Vector3(50, 0, 70), Vector3(-4, 0, 78)], "types": ["trooper", "lancer", "bulwark", "stalker", "stalker"]},
			]},
		{"id": "ridge", "title": "Ridge Run", "road": RIDGE_ROAD, "vehicle": "snowcat", "reveals": ["intel.ship"],
			"ambushes": [
				{"at": 34.0, "from": [Vector3(-94, 0, -16), Vector3(-96, 0, 30)], "types": ["stalker", "stalker", "trooper", "lancer"]},
				{"at": 72.0, "from": [Vector3(-116, 0, -22), Vector3(-120, 0, 36)], "types": ["trooper", "trooper", "bulwark", "stalker"]},
			]},
	]


## Rime, the siege bulwark, on the frozen lake (campaign/apex.gd,
## campaign/bosses/rime.gd). Hidden until the Glaciologist's Recorder plays.
## Drops the frost key and the Shatter Core.
func apex() -> Dictionary:
	return {"id": "rime", "title": "Rime, the Siege Bulwark", "center": APEX, "radius": APEX_R, "boss": "rime",
		"yaw": atan2(-1.0, 0.2), "unlock": "shatter_core", "cores": 12}


## Spots where the coarse zone navmesh floats over a dip, each with a post to
## walk to (tests/zonetest.gd): the seed's crater.
func hollows() -> Array:
	return [[SEED_AT + Vector3(-5, 0, 5), SEED_AT + Vector3(-6, 0, 16)]]


## Held from the start: the landing zone (with its pad).
func outposts() -> Array:
	return [{"id": "landing", "name": "Landing Zone", "at": LANDING + Vector3(0, 0, -4), "pad": true}]


# ---------------------------------------------------------------- world events
# Data for campaign/events.gd, blight.gd, hazards.gd and cold.gd.

## Blight pockets (campaign/blight.gd), split along the ridges.
func blight_pockets() -> Array:
	return [
		{"id": "seed", "name": "Seed glacier", "hive": "hive.seed", "poly": [Vector2(-200, -200), Vector2(2, -200),
			Vector2(2, -60), Vector2(-200, -60)]},
		{"id": "masts", "name": "Mast field", "hive": "hive.masts", "poly": [Vector2(2, -200), Vector2(200, -200),
			Vector2(200, -60), Vector2(2, -60)]},
		{"id": "depot", "name": "Fuel depot", "hive": "hive.ruins", "poly": [Vector2(70, -60), Vector2(200, -60),
			Vector2(200, 200), Vector2(70, 200)]},
		{"id": "lake", "name": "Lake shore", "hive": "nest.west", "poly": [Vector2(-200, -60), Vector2(-68, -60),
			Vector2(-68, 200), Vector2(-200, 200)]},
		{"id": "field", "name": "South field", "hive": "pod.field", "poly": [Vector2(-68, 40), Vector2(70, 40),
			Vector2(70, 200), Vector2(-68, 200)]},
	]


## The cold (campaign/cold.gd): fires, heaters and burning wrecks, [position,
## radius]. Captured outposts are warm too.
func heat_sources() -> Array:
	return heat


## Blizzards (campaign/cold.gd): how often one may blow in and how long it lasts.
func blizzards() -> Dictionary:
	return {"chance": 0.35, "every": 300.0, "length": [90.0, 150.0]}
