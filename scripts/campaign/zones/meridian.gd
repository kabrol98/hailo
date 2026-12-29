extends "res://scripts/levels/city.gd"
## Campaign zone: Meridian, the last evening of a city, stacked on itself. You
## land on the roof the last flights leave from and work your way down and in:
##
##   +36  the evacuation roof (AT), a bridge off either side of it
##   +27  Mercer Park, a garden on a roof; the Galleria's roof; the garage's
##    +5..+22  the Galleria's five floors round their atrium, the garage's
##         decks, the offices broken open over the wound, the unfinished frame,
##         the precinct, the galleries round Meridian Square
##   +11  the elevated line, from the Galleria past the depot to the frame
##     0  the streets: narrow, bent, none of them parallel
##    -9  the metro hall and the flooded underpass, and the wound: the hole
##         the Spine tore in the middle of the city, with the seed's crater in
##         its far end. A tower lies across two streets, its foot in the road
##         and its head against the offices: it is a way up.
##
## The ground is a heightfield (streets, the wound, and the solid roofs the
## campaign fights on); everything else between them is geometry, with
## arena.gd decks telling the campaign where the floors are:
## environment/meridian_blocks.gd builds the places, environment/
## city_fabric.gd fills what is left between the open polygons (OPEN below)
## with blocks that follow them.
##
## The nearer the Spine, the darker: lived_in() puts the lamps out and lets the
## Thorn's roots in.
##
## Hazards (campaign/city_hazards.gd): weak street sections over the metro
## (WEAK) cave in under a bulwark or a blast; burning buildings (FIRES) burn
## whoever walks through.

const Spine = preload("res://scripts/campaign/bosses/spine.gd")
const Blocks = preload("res://scripts/environment/meridian_blocks.gd")
const Fabric = preload("res://scripts/environment/city_fabric.gd")
const Overgrowth = preload("res://scripts/environment/overgrowth.gd")
const Roof = preload("res://scripts/cutscene/roof.gd")
const Evacuation = preload("res://scripts/environment/evacuation.gd")

const ZONE_HALF := 200.0
const ZONE_GRID_HALF := 240
const STOREY := 5.5
## The floor of the wound, the metro and the underpass.
const LOW := -9.0

# ---- named places (cutscenes stage here: keep the names)
## The evacuation roof (cutscene/last_flights.gd, hulk_falls.gd use the same
## point): 42 x 34 m, its long side east-west.
const AT := Vector3(0, 36, 150)
const LANDING := Vector3(-1, 36, 151)
## Gaps in its parapet, local to AT: [side (-1 west, 1 east), z, width].
const ROOF_GAPS := [[-1.0, -2.0, 5.4], [1.0, 13.2, 5.4]]

## Buildings you go into: [centre, half size].
const GALLERIA := Vector3(-64, 0, 82.5)
const GALLERIA_HALF := Vector2(22, 22)
const GARAGE := Vector3(62, 0, 135)
const GARAGE_HALF := Vector2(22, 22)
const OFFICES := Vector3(22, 0, 63)
const OFFICES_HALF := Vector2(20, 21)
## How far north each of its floors still reaches (local z), ground to roof.
const OFFICES_LIP := [-20.6, -9.0, -12.0, -16.0, -15.5]
## Where the fallen tower meets the third floor (local z), and the bridge the garage roof.
const OFFICE_DOOR := -8.5
const GARAGE_GAP := 15.5
const FALLEN_FOOT := Vector3(-50, 0, 38)
const FALLEN_HEAD := Vector3(2.4, 16.5, 54.5)
const PRECINCT := Vector3(-20, 0, -3)
const PRECINCT_HALF := Vector2(13, 9)
const FRAME := Vector3(-128, 0, -24)
const FRAME_HALF := Vector2(14, 16)
const SQUARE_N := Vector3(0, 0, -147)
const SQUARE_N_HALF := Vector2(28, 9)
## Extra room the navmesh leaves round the end of a handrail.
const RAIL_ROOM := 0.5
## The metro hall (x, z): its floor at LOW, a street and houses on its roof.
const HALL := Rect2(-40, -56, 66, 20)

## The capstone: Precinct 14's yard.
const HOLDOUT := Vector3(-20, 0, 1)
const HOLDOUT_R := 25.0
## Mercer Park, on its roof.
const PARK_HOLD := Vector3(-65, 27.5, 141)
## The frame's hive (id "ruins"): the heart at the foot of its shaft.
const SITE_C := Vector3(-126, 0, -24)
const SITE_HEART := Vector3(-128, 0, -24)
const SITE_PODS := [Vector3(-108, 0, -22), Vector3(-131, 5.5, -36), Vector3(-126, 11, -11.5)]
const SITE_ALARMS := [Vector3(-109, 0, -42), Vector3(-124, 5.5, -11)]
## Meridian Square's hive: heart before the north galleries.
const SQUARE := Vector3(0, 0, -118)
const SQUARE_HEART := Vector3(1, 0, -131)
const SQUARE_PODS := [Vector3(-23, 5.5, -124), Vector3(17, 0, -127), Vector3(9, 11, -141)]
const SQUARE_ALARMS := [Vector3(-15, 0, -106), Vector3(15, 0, -113)]
## The seed's crater, at the wound's far end.
const CRATER := Vector3(114, -9, -28)
const CRASH_O := Vector3(84, 0, -29)
const CRATER_HEART := Vector3(108, -9, -41)
const CRATER_PODS := [Vector3(112, -9, -11), Vector3(94, -9, -33), Vector3(127, -9, -45)]
const CRATER_ALARMS := [Vector3(101, -9, -18), Vector3(119, -9, -50)]
## Uplinks: the depot's upper yard (west), the offices' roof (east).
const UPLINK_W := Vector3(-140, 16.5, 110)
const UPLINK_E := Vector3(24, 22, 64)
## Minor sites.
const NEST_GARAGE := Vector3(56, 27.5, 128)
const NEST_DEPOT := Vector3(-130, 11, 84)
const POD_STREET := Vector3(114, 0, 91)
const CACHE_GARAGE := Vector3(76, 27.5, 141)
const CACHE_DEPOT := Vector3(-147, 11, 75)
const INTEL_LZ := Vector3(-13, 36, 157)
const INTEL_PRECINCT := Vector3(-10, 0, 17)
const INTEL_SITE := Vector3(-130.5, 11, -36)
const INTEL_CRATER := Vector3(100, -9, -42)
const INTEL_SQUARE := Vector3(-16, 0, -120)
## The Spine: a Thorn growth up the gutted Halvorsen tower (campaign/bosses/
## spine.gd builds the growth; the tower is the zone's, so the navmesh has it).
const SPINE := Vector3(62, -9, 8)
const APEX_R := 18.0
## The burning arcade between the precinct's street and the underpass.
const ARCADE := Vector3(-72, 0, -16.5)

## The streets: [half width, points]. The road is what is left inside a 3 m
## pavement each side.
const STREETS := [
	[7.5, [Vector2(-84, 112), Vector2(-36, 112), Vector2(-8, 112), Vector2(16, 105), Vector2(44, 103), Vector2(70, 104), Vector2(94, 99), Vector2(114, 92)]],
	[7.5, [Vector2(-8, 112), Vector2(-15, 92), Vector2(-12, 74), Vector2(-15, 57)]],
	[7.5, [Vector2(-38, 53), Vector2(-62, 53), Vector2(-86, 45), Vector2(-105, 28), Vector2(-116, 8), Vector2(-117, -8)]],
	[7.0, [Vector2(-40, 1), Vector2(-62, 6), Vector2(-84, 4), Vector2(-106, -9)]],
	[7.5, [Vector2(-114, -48), Vector2(-114, -88), Vector2(-97, -106), Vector2(-66, -113), Vector2(-24, -108)]],
	[7.5, [Vector2(-12, -20), Vector2(-12, -98)]],
	[7.5, [Vector2(24, -108), Vector2(62, -108), Vector2(86, -98), Vector2(101, -80)]],
	[7.5, [Vector2(114, 92), Vector2(130, 76), Vector2(136, 60), Vector2(136, 34)]],
	[6.5, [Vector2(-102, -30), Vector2(-86, -34), Vector2(-71, -39)]],
	[5.0, [Vector2(30, 104), Vector2(28, 83)]],
]
const WALKWAY := 3.0
## Open ground beside the streets: [name, paving, outline].
const PLACES := [
	["fall", "rough", [Vector2(-57, 61), Vector2(-58, 45), Vector2(-46, 30), Vector2(-30, 26), Vector2(-9, 25.5), Vector2(3, 29), Vector2(3, 62), Vector2(-24, 63)]],
	["yard", "plaza", [Vector2(-46, -24), Vector2(-20, -29), Vector2(3, -26), Vector2(8, -8), Vector2(6, 27), Vector2(-9, 28), Vector2(-42, 26), Vector2(-49, 6)]],
	["site", "dirt", [Vector2(-152, -48), Vector2(-130, -60), Vector2(-104, -58), Vector2(-97, -34), Vector2(-99, -6), Vector2(-108, 8), Vector2(-126, 12), Vector2(-150, 2)]],
	["square", "plaza", [Vector2(-28, -139), Vector2(28, -139), Vector2(28, -94), Vector2(6, -91), Vector2(-28, -96)]],
	["wings", "plaza", [Vector2(-28.2, -156.2), Vector2(28.2, -156.2), Vector2(28.2, -137), Vector2(-28.2, -137)]],
	["forecourt", "plaza", [Vector2(-7, -88), Vector2(11, -88), Vector2(11, -75), Vector2(-7, -74)]],
	["pod", "rough", [Vector2(101, 101), Vector2(116, 106), Vector2(128, 96), Vector2(125, 81), Vector2(108, 82)]],
	["galleria", "plaza", [Vector2(-86.2, 58), Vector2(-41.8, 58), Vector2(-41.8, 106), Vector2(-86.2, 106)]],
	["garage", "plaza", [Vector2(39.8, 109), Vector2(84.2, 109), Vector2(84.2, 157.2), Vector2(39.8, 157.2)]],
	["offices", "plaza", [Vector2(1.8, 41.5), Vector2(42.2, 41.5), Vector2(42.2, 84.2), Vector2(1.8, 84.2)]],
	["arcade", "rough", [Vector2(-78.6, -36), Vector2(-65.4, -40), Vector2(-65.4, 2), Vector2(-78.6, 2)]],
	["viaduct", "rough", [Vector2(-137, 70.5), Vector2(-125, 70.5), Vector2(-131, 46), Vector2(-130, 33), Vector2(-112, 34), Vector2(-106, 20), Vector2(-122, 21), Vector2(-124, 6), Vector2(-138, 4), Vector2(-144, 46)]],
]
## The wound's outline, at LOW.
const WOUND := [Vector2(20, -20), Vector2(12, -4), Vector2(14, 14), Vector2(20, 30), Vector2(24, 41.5), Vector2(42.2, 41.5), Vector2(58, 45), Vector2(78, 42),
	Vector2(92, 32), Vector2(99, 16), Vector2(112, 6), Vector2(138, 6), Vector2(139, -54), Vector2(122, -59), Vector2(101, -59), Vector2(88, -44), Vector2(78, -36),
	Vector2(62, -36), Vector2(46, -52), Vector2(26, -55), Vector2(26, -37)]
## Ways down: [half width, top (x, z), bottom (x, z), top height, bottom height].
const DESCENTS := [
	[5.5, Vector2(-70, -39), Vector2(-39, -46.5), 0.0, LOW],
	[3.4, Vector2(2.5, -77), Vector2(2.5, -55), 0.0, LOW],
	[7.0, Vector2(100, -81), Vector2(113, -55), 0.0, LOW],
	[7.0, Vector2(136, 35), Vector2(130, 4), 0.0, LOW],
	# up to the depot from Mercer Street
	[7.0, Vector2(-83, 112), Vector2(-111, 112), 0.0, 11.0],
]
## Solid roofs and yards the campaign fights on: [name, height, outline].
const HEIGHTS := [
	["evacuation", 35.97, [Vector2(-21.4, 132.6), Vector2(21.4, 132.6), Vector2(21.4, 167.4), Vector2(-21.4, 167.4)]],
	["park", 27.5, [Vector2(-88, 119.5), Vector2(-42, 119.5), Vector2(-42, 163), Vector2(-88, 163)]],
	["depot", 11.0, [Vector2(-154, 70), Vector2(-110, 70), Vector2(-110, 121), Vector2(-154, 121)]],
	["uplink", 16.5, [Vector2(-154, 98), Vector2(-126, 98), Vector2(-126, 121), Vector2(-154, 121)]],
]
## The ramp up to the depot's upper yard (x falls as it climbs).
const YARD_RAMP := Rect2(-126, 99, 11, 6)
## Bridges off the evacuation roof, and between the garden and the Galleria.
const BRIDGES := [
	[Vector3(-21.6, 36, 148), Vector3(-42, 27.5, 146.5), 5.0],
	[Vector3(21.6, 36, 163.2), Vector3(40, 27.5, 150.5), 5.0],
	[Vector3(-76, 27.5, 119.4), Vector3(-76, 27.5, 104.6), 5.0],
]
const LINE := [Vector2(-131, 71), Vector2(-138, 46), Vector2(-131, 10), Vector2(-130.5, -8.4)]
const LINE_LINK := [Vector2(-85.6, 82.5), Vector2(-110.4, 82.5)]

## Weak street sections over the metro: [id, road rect (x, z), ramp side].
## The pit under each is DEPTH m deep with a rubble ramp up at one end.
const WEAK := [
	["north_gate", Rect2(-15, -72, 6, 10), Vector2(0, -1)],
	["east_street", Rect2(133, 43, 6, 10), Vector2(0, 1)],
	["west_street", Rect2(-117, -80, 6, 10), Vector2(0, -1)],
	["square_street", Rect2(38, -111, 10, 6), Vector2(1, 0)],
	["park_street", Rect2(-32, 109, 10, 6), Vector2(1, 0)],
]
const WEAK_DEPTH := 3.0
const WEAK_RAMP := 6
## Burning buildings and wrecks: [centre, radius].
const FIRES := [
	[Vector3(-72, 0, -21.5), 3.2], [Vector3(-72, 0, -10.5), 3.2],
	[Vector3(-145, 0, -42), 3.0], [Vector3(127, 0, -24.5), 2.2],
]

## What the map draws (campaign_map.gd): its range of heights, metres out of
## the open ground on a 4 m grid, and the blocks' outlines.
const CELL := 4
var relief_range := Vector2(-9, 36)
var beyond := PackedFloat32Array()
var footprints: Array = []
var _n := 0
## The roof the last flights leave from; the cutscenes hide it for their own.
var evac_roof: Node3D
var fabric: Fabric
var blocks: Blocks
## Weak floors: id -> {rect, top, body (StaticBody3D, not under nav_region),
## faces (PackedVector3Array), collapsed}
var weak_floors := {}
## The parsed navmesh geometry without the weak floors' plugs (rebakes).
var nav_clean: NavigationMeshSourceGeometryData3D
## The ends of the stairs' handrails. The navmesh keeps clear of them by
## RAIL_ROOM more than its own radius: an enemy cuts a corner by up to 0.9 m
## (PATH_REACH), which would take it head-on into the end of the rail.
var rail_ends := PackedVector3Array()
var _baking := 0
var _bake_again := false
## Rebakes finished since load (tests).
var rebakes := 0
## Metres to the nearest street's centre line less its road's half width.
var _kerb := PackedFloat32Array()
var _street_polys: Array = []
var _road_polys: Array = []
var _asphalt: Material


## A point as main.gd wants a spawn: its height over the ground there.
func above_ground(p: Vector3) -> Vector3:
	return Vector3(p.x, floor_at(p) - height_at(p.x, p.z) + 0.5, p.z)


func _init() -> void:
	super()
	half = ZONE_HALF
	grid_half = ZONE_GRID_HALF
	chunk_size = 64.0
	nav_y = Vector2(-14.0, 44.0)
	grass_scale = 0.5
	fires_left = 8
	player_spawn = LANDING + Vector3(0, 0.5 - 36.0, 0)


func _layout() -> void:
	_plan()
	_define_ground()
	_terrain()
	_bounds()
	_pave()
	_markings()
	_weak_floors()
	blocks = Blocks.new(self)
	fabric.build(_part(WOUND))
	_yards()
	_evacuation_roof()
	_garden()
	blocks.galleria(GALLERIA, GALLERIA_HALF)
	blocks.garage(GARAGE, GARAGE_HALF)
	blocks.offices(OFFICES, OFFICES_HALF, OFFICES_LIP)
	blocks.fallen(FALLEN_FOOT, FALLEN_HEAD, 12.0)
	for i in BRIDGES.size():
		blocks.bridge(BRIDGES[i][0], BRIDGES[i][1], BRIDGES[i][2], 5901 + i, i != 1)
	blocks.viaduct(LINE_LINK, 11.0, 9.5, false)
	blocks.viaduct(LINE, 11.0, 9.5)
	blocks.precinct(PRECINCT, PRECINCT_HALF)
	blocks.skeleton(FRAME, FRAME_HALF, Rect2(-5, -6, 10, 12), LINE[-1].x - FRAME.x)
	blocks.galleries(SQUARE_N, SQUARE_N_HALF, 34.0, 20.0)
	blocks.metro(HALL, LOW, [[3, -52.0, -40.5], [0, -1.0, 6.0], [1, -56.0, -36.0]])
	_depot()
	_site_yard()
	_plaza(Vector3(0, 0, -76))
	_crash(CRASH_O)
	_arcade()
	_spine_tower()
	_uplink_masts()
	_fire_sites()
	_yard_defences()
	_fall_debris()
	_objective_sites()
	_underpass()
	_streets()
	_streetlights()
	_barrels()
	_debris()
	Overgrowth.new().build(self, SPINE, WOUND)
	_flush_batches()
	_lighten_shadows()


## Paving, shopfronts and other skins lie flat on something that already casts
## their shadow; drawn into the sun's four shadow maps they cost and show nothing.
func _lighten_shadows() -> void:
	var skins := {_asphalt: true}
	for key: String in ["sidewalk", "plaza", "curb", "shop", "shutter", "strip", "glass", "paint", "line", "crack", "signal", "hoarding", "auto_glass", "marble", "tile", "carpet", "lining", "glaze", "livery"]:
		if mats.has(key):
			skins[mats[key]] = true
	for n: GeometryInstance3D in deco.find_children("*", "GeometryInstance3D", true, false):
		var mat: Material = n.material_override
		if mat == null and n is MeshInstance3D and n.mesh != null and n.mesh.get_surface_count() == 1:
			mat = n.get_active_material(0)
		if skins.has(mat):
			n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _make_materials() -> void:
	super()
	var c := cover_color
	var hd := Shaders.use_hd
	var make := func(key: String, tex: String, sc: float, tint: Color, rough: float, metal: float, a: Color, b: Color) -> void:
		mats[key] = Shaders.hd_structure_material(tex, sc, tint, 0.12, rough, metal, 0.35, 1.0, c) if hd \
			else Shaders.structure_material(a, b, 0.12, 0.3, 0.85 * rough, metal * 0.5, 0.07, 3.0, c)
	make.call("lining", "painted_plaster_wall", 0.5, Color(0.78, 0.8, 0.78), 1.0, 0.0, Color(0.5, 0.52, 0.5), Color(0.62, 0.63, 0.6))
	make.call("marble", "concrete_pavement", 0.42, Color(1.12, 1.08, 1.0), 0.6, 0.0, Color(0.46, 0.44, 0.4), Color(0.58, 0.55, 0.5))
	make.call("tile", "slate_floor_02", 0.45, Color(0.85, 0.88, 0.92), 0.6, 0.0, Color(0.32, 0.34, 0.36), Color(0.44, 0.45, 0.47))
	make.call("glaze", "painted_plaster_wall", 0.6, Color(0.72, 0.84, 0.8), 0.4, 0.0, Color(0.42, 0.52, 0.49), Color(0.52, 0.6, 0.57))
	make.call("carpet", "painted_plaster_wall", 0.8, Color(0.24, 0.27, 0.32), 1.2, 0.0, Color(0.13, 0.15, 0.18), Color(0.2, 0.22, 0.26))
	make.call("roofing", "asphalt_02", 0.35, Color(0.8, 0.8, 0.82), 1.0, 0.0, Color(0.13, 0.13, 0.14), Color(0.22, 0.22, 0.23))
	make.call("rust", "rusty_metal_04", 0.6, Color(0.8, 0.7, 0.65), 1.0, 0.7, Color(0.24, 0.13, 0.08), Color(0.36, 0.2, 0.12))
	make.call("grating", "metal_grate_rusty", 0.8, Color(0.75, 0.75, 0.75), 1.0, 0.8, Color(0.2, 0.18, 0.16), Color(0.32, 0.28, 0.24))
	make.call("livery", "green_metal_rust", 0.4, Color(0.55, 0.95, 1.35), 0.8, 0.4, Color(0.12, 0.24, 0.32), Color(0.18, 0.32, 0.42))
	# guard rails: the city's dark green
	make.call("orange", "green_metal_rust", 0.6, Color(0.55, 0.7, 0.6), 0.8, 0.7, Color(0.12, 0.17, 0.14), Color(0.19, 0.25, 0.21))
	make.call("earth", "mud_forest", 0.5, Color(0.6, 0.55, 0.5), 1.0, 0.0, Color(0.12, 0.09, 0.06), Color(0.2, 0.15, 0.1))
	_std("dead", Color(0.23, 0.2, 0.11), 1.0)
	_std("signal", Color(0.33, 0.08, 0.06), 0.7)
	_std("line", Color(0.55, 0.54, 0.48), 0.9)
	_std("fabric_dark", Color(0.06, 0.065, 0.075), 0.95)
	_std("dish", Color(0.7, 0.71, 0.72), 0.4, 0.4).cull_mode = BaseMaterial3D.CULL_DISABLED
	var strip := StandardMaterial3D.new()
	strip.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	strip.albedo_color = Color(1.5, 1.4, 1.2)
	mats["strip"] = strip
	var beacon := StandardMaterial3D.new()
	beacon.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beacon.albedo_color = Color(4.0, 0.4, 0.2)
	mats["beacon"] = beacon


# ---------------------------------------------------------------- the plan

static func _part(pts: Array) -> Dictionary:
	var p := PackedVector2Array(pts)
	return {"poly": p, "box": Fabric.box_of(p)}


static func _strip_poly(a: Vector2, b: Vector2, w: float) -> PackedVector2Array:
	var s := (b - a).normalized().orthogonal() * w
	return PackedVector2Array([a + s, b + s, b - s, a - s])


## Everything open, then the blocks between.
func _plan() -> void:
	var open: Array = []
	for s: Array in STREETS:
		var line := PackedVector2Array(s[1])
		var poly: PackedVector2Array = Geometry2D.offset_polyline(line, s[0], Geometry2D.JOIN_MITER, Geometry2D.END_BUTT)[0]
		var road: PackedVector2Array = Geometry2D.offset_polyline(line, s[0] - WALKWAY, Geometry2D.JOIN_MITER, Geometry2D.END_BUTT)[0]
		_street_polys.append({"poly": poly, "box": Fabric.box_of(poly)})
		_road_polys.append({"poly": road, "box": Fabric.box_of(road)})
	open.append_array(_street_polys)
	for p: Array in PLACES:
		open.append(_part(p[2]))
	open.append(_part(WOUND))
	for d: Array in DESCENTS:
		var p := _strip_poly(d[1], d[2], d[0])
		open.append({"poly": p, "box": Fabric.box_of(p)})
	for h: Array in HEIGHTS:
		open.append(_part(h[2]))
	var wing := Rect2(-28.2, -140, 10.2, 36.2)
	open.append(_rect_part(wing))
	open.append(_rect_part(Rect2(18, -140, 10.2, 22.2)))
	var caps: Array = []
	for b: Array in BRIDGES.slice(0, 2):
		caps.append(_part(_strip_poly(Vector2(b[0].x, b[0].z), Vector2(b[1].x, b[1].z), 5.0)).merged({"h": 24.0}))
	caps.append(_rect_part(Rect2(-110, 75.5, 24, 14)).merged({"h": 9.4}))
	_open = open
	_survey()
	fabric = Fabric.new(self)
	fabric.plan(open, caps, [_rect_part(HALL).merged({"y": -0.6})])
	for l: Dictionary in fabric.lots:
		if near_open(l.box.get_center(), 24.0):
			footprints.append(l.poly)


var _open: Array = []


static func _rect_part(r: Rect2) -> Dictionary:
	return _part([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])


## `beyond`: metres from each 4 m cell to the open ground.
func _survey() -> void:
	_n = grid_half * 2 / CELL + 1
	beyond.resize(_n * _n)
	beyond.fill(99.0)
	for o: Dictionary in _open:
		var r: Rect2 = o.box
		for iz in range(maxi(ceili((r.position.y + grid_half) / CELL), 0), mini(floori((r.end.y + grid_half) / CELL), _n - 1) + 1):
			for ix in range(maxi(ceili((r.position.x + grid_half) / CELL), 0), mini(floori((r.end.x + grid_half) / CELL), _n - 1) + 1):
				if Geometry2D.is_point_in_polygon(Vector2(ix * CELL - grid_half, iz * CELL - grid_half), o.poly):
					beyond[iz * _n + ix] = 0.0
	for back in 2:   # two sweeps of a chamfer transform
		for k in _n * _n:
			var i := k if back == 0 else _n * _n - 1 - k
			var x := i % _n
			var z := i / _n
			var s := -1 if back == 0 else 1
			var d := beyond[i]
			if x + s >= 0 and x + s < _n:
				d = minf(d, beyond[i + s] + CELL)
			if z + s >= 0 and z + s < _n:
				d = minf(d, beyond[i + s * _n] + CELL)
				for t: int in [-1, 1]:
					if x + t >= 0 and x + t < _n:
						d = minf(d, beyond[i + s * _n + t] + CELL * 1.414)
			beyond[i] = d


## Open ground with nothing built on it (blight.gd's veins).
func bare(p: Vector2) -> bool:
	return near_open(p, 2.0) and fabric.lot_at(p) < 0


func near_open(p: Vector2, r: float) -> bool:
	var x := clampi(roundi((p.x + grid_half) / CELL), 0, _n - 1)
	var z := clampi(roundi((p.y + grid_half) / CELL), 0, _n - 1)
	return beyond[z * _n + x] < r


## 1 where people were this morning, 0 where the Thorn has it.
func lived_in(p: Vector2) -> float:
	return clampf((p.distance_to(Vector2(SPINE.x, SPINE.z)) - 45.0) / 90.0, 0.0, 1.0)


## How tall a block at `p` is. Low where the evacuation roof looks north to the
## Spine and west over the river side; canyon walls everywhere else.
func lot_height(p: Vector2, k: float) -> float:
	var h := 19.0 + 17.0 * k
	var out := maxf(absf(p.x), absf(p.y))
	if out > 150.0:
		h = 28.0 + 24.0 * k
	var from := p - Vector2(AT.x, AT.z)
	if from.y < 0.0 and p.y > -40.0 and p.x > -45.0 and p.x < 100.0:
		h = 13.0 + 9.0 * k     # toward the Spine
	elif from.x < -20.0 and absf(from.y) < 34.0 - from.x * 0.25:
		h = 14.0 + 11.0 * k    # toward the west
	if p.x < -100.0 and p.x > -165.0 and p.y > 60.0 and p.y < 130.0:
		h = 17.0 + 7.0 * k     # over the depot's yards
	if p.distance_to(Vector2(20, 150)) < 45.0:
		h = 15.0 + 8.0 * k
	return h


## The street centre lines as segments: markings, lamps, the ground's wear and
## the cutscenes' lamplight follow them.
func open_segments() -> Array:
	var out: Array = []
	for s: Array in STREETS:
		var pts: Array = s[1]
		for i in pts.size() - 1:
			var a: Vector2 = pts[i]
			var b: Vector2 = pts[i + 1]
			var n := maxi(roundi(a.distance_to(b) / 40.0), 1)
			for k in n:
				out.append([a.lerp(b, float(k) / n), a.lerp(b, float(k + 1) / n)])
	return out


# ---------------------------------------------------------------- ground

func _gi(x: int, z: int) -> int:
	return (z + grid_half) * (grid_half * 2 + 1) + x + grid_half


func _in_grid(x: int, z: int) -> bool:
	return absi(x) <= grid_half and absi(z) <= grid_half


## Calls f(x, z, index) for every grid point inside `poly`.
func _each(poly: PackedVector2Array, f: Callable) -> void:
	var r := Fabric.box_of(poly)
	for z in range(maxi(ceili(r.position.y), -grid_half), mini(floori(r.end.y), grid_half) + 1):
		for x in range(maxi(ceili(r.position.x), -grid_half), mini(floori(r.end.x), grid_half) + 1):
			if Geometry2D.is_point_in_polygon(Vector2(x, z), poly):
				f.call(x, z, _gi(x, z))


static func _edge_dist(p: Vector2, poly: PackedVector2Array) -> float:
	var d := 1e9
	for i in poly.size():
		d = minf(d, Geometry2D.get_closest_point_to_segment(p, poly[i], poly[(i + 1) % poly.size()]).distance_to(p))
	return d


func _define_ground() -> void:
	var n := grid_half * 2 + 1
	g_h.resize(n * n)
	g_rub.resize(n * n)
	g_lawn.resize(n * n)
	_kerb.resize(n * n)
	g_h.fill(0.0)
	g_rub.fill(0.0)
	g_lawn.fill(0.0)
	_kerb.fill(99.0)
	var noise := FastNoiseLite.new()
	noise.seed = 13
	noise.frequency = 0.3
	var broad := FastNoiseLite.new()
	broad.seed = 29
	broad.frequency = 0.07
	for s: Array in STREETS:
		var road: float = s[0] - WALKWAY
		var pts: Array = s[1]
		for i in pts.size() - 1:
			_line_stamp(_kerb, pts[i], pts[i + 1], s[0] + 3.0, road)
	for i in _street_polys.size():
		_each(_street_polys[i].poly, func(_x: int, _z: int, k: int) -> void:
			g_h[k] = FLOOR_Y * clampf(_kerb[k], 0.0, 1.0))
	for p: Array in PLACES:
		var paving: String = p[1]
		_each(PackedVector2Array(p[2]), func(x: int, z: int, k: int) -> void:
			if paving == "plaza":
				g_h[k] = FLOOR_Y
			elif paving == "dirt":
				g_h[k] = 0.0
				g_rub[k] = maxf(g_rub[k], 0.62 + noise.get_noise_2d(x * 0.5, z * 0.5) * 0.4)
			elif paving == "rough":
				if _kerb[k] > 0.0:
					g_h[k] = 0.0
				g_rub[k] = maxf(g_rub[k], 0.25 + 0.5 * broad.get_noise_2d(x, z)))
	# the wound: a flat floor (the Spine's fight needs one) with banks of what
	# came down along its walls, but not in its mouths
	var wound := PackedVector2Array(WOUND)
	_each(wound, func(x: int, z: int, k: int) -> void:
		var q := Vector2(x, z)
		var d := _edge_dist(q, wound)
		var bank := 0.0
		if d < 9.0:
			bank = (1.0 - d / 9.0) * (2.6 + 2.2 * broad.get_noise_2d(x, z))
			for m: Array in [[Vector2(26, -46), 14.0], [Vector2(113, -56), 13.0], [Vector2(130, 5), 13.0]]:
				bank *= smoothstep(m[1] * 0.75, m[1] * 1.25, q.distance_to(m[0]))
		g_h[k] = LOW + maxf(bank, 0.0) + 0.1 * noise.get_noise_2d(x * 0.7, z * 0.7) * smoothstep(12.0, 18.0, q.distance_to(Vector2(SPINE.x, SPINE.z)))
		g_rub[k] = clampf(0.5 + 0.5 * broad.get_noise_2d(x * 1.3, z * 1.3) + 0.4 * (1.0 - d / 9.0), 0.0, 1.0))
	_each(_rect_part(HALL).poly, func(_x: int, _z: int, k: int) -> void:
		g_h[k] = LOW
		g_rub[k] = 0.15)
	for h: Array in HEIGHTS:
		var y: float = h[1]
		_each(PackedVector2Array(h[2]), func(_x: int, _z: int, k: int) -> void:
			g_h[k] = y
			g_rub[k] = 0.0)
	for d: Array in DESCENTS:
		var a: Vector2 = d[1]
		var b: Vector2 = d[2]
		var length := a.distance_to(b)
		# (one that climbs runs on under the walls beside it, or its last metre
		# would fall away and leave a slot to be wedged in)
		_each(_strip_poly(a - (b - a).normalized(), b, d[0] + (1.6 if d[4] > 0.0 else 0.0)), func(x: int, z: int, k: int) -> void:
			var t := clampf((Vector2(x, z) - a).dot(b - a) / length / length, 0.0, 1.0)
			var y := lerpf(d[3], d[4], t)
			g_h[k] = y if d[4] > 0.0 or g_h[k] > y or t < 0.98 else g_h[k]
			g_rub[k] = maxf(g_rub[k], 0.3 if d[4] < 0.0 else 0.0))
	for z in range(int(YARD_RAMP.position.y), int(YARD_RAMP.end.y) + 1):
		for x in range(int(YARD_RAMP.position.x), int(YARD_RAMP.end.x) + 1):
			g_h[_gi(x, z)] = lerpf(16.5, 11.0, (x - YARD_RAMP.position.x) / YARD_RAMP.size.x)
	# the seed's crater, the pod's, and holes in the roads
	craters = [[Vector2(CRASH.x + CRASH_O.x, CRASH.z + CRASH_O.z), 6.5, 1.7], [Vector2(POD_STREET.x, POD_STREET.z), 3.2, 0.6],
		[Vector2(-15, 80), 2.6, 0.5], [Vector2(-88, 43), 2.8, 0.55], [Vector2(76, -102), 2.8, 0.55]]
	mounds = [[Vector2(-52, 48), 4.5, 1.1], [Vector2(-31, 32), 4.0, 0.9], [Vector2(-3, 38), 4.0, 1.0], [Vector2(-146, -14), 5.0, 1.8], [Vector2(-103, -52), 3.4, 1.0]]
	for c: Array in craters:
		var ctr: Vector2 = c[0]
		var r: float = c[1]
		for z in range(int(ctr.y - r * 1.6), int(ctr.y + r * 1.6) + 2):
			for x in range(int(ctr.x - r * 1.6), int(ctr.x + r * 1.6) + 2):
				var d := Vector2(x, z).distance_to(ctr)
				var i := _gi(x, z)
				g_h[i] += -float(c[2]) * (1.0 - pow(minf(d / r, 1.0), 2.0)) + float(c[2]) * 0.3 * exp(-pow((d - r) / (r * 0.3), 2.0))
				g_rub[i] = maxf(g_rub[i], 1.0 - smoothstep(r * 0.7, r * 1.5, d))
	for m: Array in mounds:
		var ctr: Vector2 = m[0]
		var r: float = m[1]
		for z in range(int(ctr.y - r), int(ctr.y + r) + 2):
			for x in range(int(ctr.x - r), int(ctr.x + r) + 2):
				var d := Vector2(x, z).distance_to(ctr)
				if d <= r:
					var i := _gi(x, z)
					g_h[i] += float(m[2]) * (0.5 + 0.5 * cos(PI * d / r)) * (1.0 + noise.get_noise_2d(x, z) * 0.35)
					g_rub[i] = maxf(g_rub[i], 1.0 - smoothstep(r * 0.75, r * 1.05, d))
	# Mercer Park's lawn, cut by its paths
	var pc := Vector2(PARK_HOLD.x, PARK_HOLD.z)
	_each(PackedVector2Array(HEIGHTS[1][2]), func(x: int, z: int, k: int) -> void:
		var p := Vector2(x, z)
		var path := minf(absf(x - pc.x), absf(z - pc.y - 4.0))
		path = minf(path, absf(p.distance_to(pc) - 9.0))
		path = minf(path, _edge_dist(p, PackedVector2Array(HEIGHTS[1][2])) - 1.0)
		g_lawn[k] = smoothstep(1.2, 2.4, path))
	_undercut()
	_raster_pits()
	for p in [Vector3(-114, 0, -70), Vector3(40, 0, -108), Vector3(136, 0, 60), Vector3(-15, 0, 90)]:
		spawn_points.append(p)


## Ground under a block's edge goes down with what is beside it: the grid
## would otherwise slope up to the street inside the last metre and poke out of
## the block's foundation in teeth.
func _undercut() -> void:
	var was := g_h.duplicate()
	var n := grid_half * 2 + 1
	for l: Dictionary in fabric.lots:
		if l.bottom > -5.0:
			continue
		var r: Rect2 = l.box
		for z in range(maxi(ceili(r.position.y), 1 - grid_half), mini(floori(r.end.y), grid_half - 1) + 1):
			for x in range(maxi(ceili(r.position.x), 1 - grid_half), mini(floori(r.end.x), grid_half - 1) + 1):
				if not Geometry2D.is_point_in_polygon(Vector2(x, z), l.poly):
					continue
				var i := _gi(x, z)
				for k: int in [-n - 1, -n, -n + 1, -1, 1, n - 1, n, n + 1]:
					g_h[i] = minf(g_h[i], was[i + k])


func _line_stamp(to: PackedFloat32Array, a: Vector2, b: Vector2, r: float, less: float) -> void:
	for z in range(maxi(int(minf(a.y, b.y) - r), -grid_half), mini(int(maxf(a.y, b.y) + r) + 1, grid_half) + 1):
		for x in range(maxi(int(minf(a.x, b.x) - r), -grid_half), mini(int(maxf(a.x, b.x) + r) + 1, grid_half) + 1):
			var i := _gi(x, z)
			to[i] = minf(to[i], _seg_dist(Vector2(x, z), a, b) - less)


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


func _terrain_material() -> Material:
	var ground := CITY_GROUND.duplicate(true)
	ground.hd_layers.dirt = "rocks_ground_08"   # what lies in the wound is soil as much as masonry
	_asphalt = roads.asphalt(self, ground)
	# the wave map's gutters and wheel tracks run on its grid; no street here does
	_asphalt.set_shader_parameter("block", 20000.0)
	return _asphalt


func _near_lot(ctr: Vector2) -> bool:
	return maxf(absf(ctr.x), absf(ctr.y)) < 168.0


## A flat sheet of `mat` over `poly` at y, no collider.
func _sheet(poly: PackedVector2Array, y: float, mat: Material) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var idx := Geometry2D.triangulate_polygon(poly)
	for k in range(0, idx.size(), 3):
		st.set_color(Color.BLACK)
		var a := Vector3(poly[idx[k]].x, y, poly[idx[k]].y)
		var b := Vector3(poly[idx[k + 1]].x, y, poly[idx[k + 1]].y)
		var c := Vector3(poly[idx[k + 2]].x, y, poly[idx[k + 2]].y)
		Fabric._tri(st, a, b, c, Vector3.UP)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	deco.add_child(mi)


## Pavements either side of every road, kerbed, and the squares' paving.
func _pave() -> void:
	var over: Array = _road_polys.duplicate()
	var below: Array = [_part(WOUND)]
	for d: Array in DESCENTS:
		var p := _strip_poly(d[1], d[2], d[0])
		below.append({"poly": p, "box": Fabric.box_of(p)})
	for w: Array in WEAK:
		below.append(_rect_part((w[1] as Rect2).grow(1.0)))
	for p: Array in PLACES:
		if p[1] != "plaza":
			over.append(_part(p[2]))
	for p: Array in PLACES:
		if p[1] == "plaza":
			for q: PackedVector2Array in Fabric.less(PackedVector2Array(p[2]), below + _street_polys):
				_slab(q, mats.plaza)
			over.append(_part(p[2]))
	for s: Dictionary in _street_polys:
		for q: PackedVector2Array in Fabric.less(s.poly, over + below):
			_slab(q, mats.sidewalk)
		over.append(s)
	# the squares' paving in strips, for what is laid over it (vessels.gd)
	for p: Array in PLACES:
		if p[1] == "plaza":
			var box := Fabric.box_of(PackedVector2Array(p[2]))
			for i in int(box.size.y / 2.0):
				var z := box.position.y + i * 2.0
				var span := Vector2(-1e9, 1e9)
				for u: float in [z, z + 1.0, z + 2.0]:
					var at := Vector2(1e9, -1e9)
					for q: PackedVector2Array in Geometry2D.intersect_polyline_with_polygon(PackedVector2Array([Vector2(-300, u), Vector2(300, u)]), PackedVector2Array(p[2])):
						for v in q:
							at = Vector2(minf(at.x, v.x), maxf(at.y, v.x))
					if at.y > at.x:
						span = Vector2(maxf(span.x, at.x), minf(span.y, at.y))
				if span.y - span.x > 1.0 and span.y < 1e8:
					slabs.append([Rect2(span.x, z, span.y - span.x, 2.0), mats.plaza])
	# the street on the metro's roof
	for s: Dictionary in _street_polys:
		for q: PackedVector2Array in Geometry2D.intersect_polygons(s.poly, _rect_part(HALL).poly):
			_sheet(q, 0.004, _asphalt)


func _slab(raw: PackedVector2Array, mat: Material) -> void:
	var p := Fabric.tidy(raw)
	if p.size() < 3 or absf(Fabric.area_of(p)) < 0.6:
		return
	_sheet(p, PAVE, mat)
	for i in p.size():
		var a := p[i]
		var b := p[(i + 1) % p.size()]
		var length := a.distance_to(b)
		if length < 0.3:
			continue
		var n := Fabric.outward(p, i)
		var mid := (a + b) * 0.5
		var out := Vector3(n.x, 0, n.y)
		var q := mid + n * 0.5
		if _kerb[_gi(roundi(q.x), roundi(q.y))] < 0.6:
			_batch(m_box, mats.curb, _fxf(Vector3(length, PAVE + 0.02, 0.22), Vector3(mid.x, (PAVE + 0.02) * 0.5, mid.y) - out * 0.11, Vector3.UP.cross(out), out), Color.WHITE, false)


## Walls round the solid roofs and yards: up from whatever is beside them to a
## parapet, with gaps where a bridge, a ramp or the line arrives.
func _yards() -> void:
	var doors := [Vector2(-42, 146.5), Vector2(-76, 119.5), Vector2(-110, 112), Vector2(-110, 82.5), Vector2(-131, 70), Vector2(-126, 102)]
	var gap := [6.0, 6.0, 14.0, 9.6, 9.6, 6.2]
	for h: Array in HEIGHTS:
		var poly := PackedVector2Array(h[2])
		var top: float = h[1]
		if h[0] == "evacuation":
			_tower_walls(poly, top)
			continue
		for i in poly.size():
			var a := poly[i]
			var b := poly[(i + 1) % poly.size()]
			var n := Fabric.outward(poly, i)
			var length := a.distance_to(b)
			var d := (b - a) / length
			var cuts: Array = []
			for k in doors.size():
				var at: Vector2 = doors[k]
				var u := (at - a).dot(d)
				if absf((at - a).dot(n)) < 1.0 and u > 0.0 and u < length:
					cuts.append([u - float(gap[k]) * 0.5, u + float(gap[k]) * 0.5])
			cuts.sort_custom(func(p: Array, q: Array) -> bool: return p[0] < q[0])
			cuts.append([length, length])
			var from := 0.0
			for g: Array in cuts:
				# in pieces, so that each reaches down to what it stands beside
				var steps := maxi(ceili((g[0] - from) / 8.0), 1)
				for k in steps:
					var u0 := lerpf(from, g[0], float(k) / steps)
					var u1 := lerpf(from, g[0], float(k + 1) / steps)
					if u1 - u0 > 0.05:
						_yard_wall(a + d * u0, a + d * u1, n, top, 1.1)
				if g[1] > g[0]:
					_yard_wall(a + d * g[0], a + d * g[1], n, top - 0.02, 0.0)
				from = g[1]


func _yard_wall(a: Vector2, b: Vector2, n: Vector2, top: float, rail: float) -> void:
	var mid := (a + b) * 0.5
	var beside := mid + n * 2.0
	var ground := height_at(beside.x, beside.y)
	var lot := fabric.lot_at(beside)
	var low := minf(ground, top) - 0.4
	if lot >= 0:
		low = minf(fabric.lots[lot].h, top) - 0.5
	# (nothing across the head of a ramp)
	if top + rail - low < 0.6 or ground > top - (0.3 if rail > 0.0 else 2.5) and lot < 0:
		return
	var out := Vector3(n.x, 0, n.y)
	var length := a.distance_to(b)
	var h := top + rail - low
	# the terrain falls away over a metre: the wall is thick enough to hold it,
	# except where a lot does
	var thick := 1.3 if lot < 0 else 0.4
	var b0 := _box(Vector3(length, h, thick), Vector3(mid.x, low + h * 0.5, mid.y) + out * (thick * 0.5 - 0.02 if lot < 0 else -0.2), mats.brick)
	b0.rotation.y = atan2(out.x, out.z)
	if rail > 0.0:
		_batch(m_box, mats.concrete, _fxf(Vector3(length + 0.1, 0.16, thick + 0.25), Vector3(mid.x, top + rail + 0.06, mid.y) + out * (thick * 0.5 - 0.02 if lot < 0 else -0.2), Vector3.UP.cross(out), out))
	if lot < 0 and top - low > 6.0 and length > 3.0:
		var style := {"lit": 0.2, "broken": 0.12, "ribbon": false, "ww": 1.4, "wh": 1.8, "pitch": 3.1, "escape": false, "burning": false}
		_facade(Vector3(mid.x, low + 0.4, mid.y) + out * (thick + 0.0), out, length, top - low, style, ground < 1.0)


## The tower the roof stands on: a slab of offices 36 m high.
func _tower_walls(poly: PackedVector2Array, top: float) -> void:
	for i in poly.size():
		var a := poly[i]
		var b := poly[(i + 1) % poly.size()]
		var n := Fabric.outward(poly, i)
		var out := Vector3(n.x, 0, n.y)
		var mid := (a + b) * 0.5
		var length := a.distance_to(b) + 2.2
		var w := _box(Vector3(length, top + 0.4, 1.1), Vector3(mid.x, top * 0.5 - 0.35, mid.y) + out * 0.55, mats.plaster_b)
		w.rotation.y = atan2(out.x, out.z)
		_facade(Vector3(mid.x, 0, mid.y) + out * 1.1, out, length, top - 0.6, {"lit": 0.5, "broken": 0.05, "ribbon": true, "ww": 1.4, "wh": 1.8, "pitch": 3.0, "escape": false, "burning": false}, false)


# ---------------------------------------------------------------- the roofs

## The evacuation roof itself is the cutscenes' (cutscene/roof.gd), with
## colliders on what stands on it and the bridges' gaps in its parapet.
func _evacuation_roof() -> void:
	evac_roof = Roof.build(self, AT, ROOF_GAPS, mats.roofing)
	for l: SpotLight3D in evac_roof.floods:
		l.set_meta("base_energy", l.light_energy)
		l.add_to_group("lamp")
	for side: float in [-1.0, 1.0]:
		var from := -17.4
		for g: Array in ROOF_GAPS + [[side, 17.4 + 100.0, 200.0]]:
			if g[0] != side:
				continue
			var to := minf(g[1] - g[2] * 0.5, 17.4)
			_solid_box(Vector3(0.6, 1.5, to - from), AT + Vector3(side * 21.2, 0.35, (from + to) * 0.5))
			from = g[1] + g[2] * 0.5
		_solid_box(Vector3(43.0, 1.5, 0.6), AT + Vector3(0, 0.35, side * 17.2))
	# hut, plant, tank, ducts, sandbags
	for b: Array in [[-16.5, -11.5, 5.0, 3.2, 4.2], [13.5, -12.5, 2.8, 2.0, 2.2], [17.1, -9.1, 2.8, 2.0, 2.2], [13.5, -5.7, 2.8, 2.0, 2.2], [17.0, -2.5, 0.7, 1.1, 9.0],
			[18.6, 10.0, 1.6, 1.0, 1.6], [-15.0, 11.0, 3.0, 6.2, 3.0], [-9.0, 14.6, 3.4, 0.7, 0.5], [4.0, 15.4, 3.9, 0.7, 0.5], [19.0, 4.0, 0.5, 0.7, 3.4]]:
		_solid_box(Vector3(b[2], b[3], b[4]), AT + Vector3(b[0], b[3] * 0.5, b[1]))
	Evacuation.build(evac_roof)


func _solid_box(size: Vector3, at: Vector3) -> void:
	var body := StaticBody3D.new()
	body.set_meta(&"surface", &"stone")
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	body.add_child(cs)
	body.position = at
	nav_region.add_child(body)


## Mercer Park: lawns, trees and a bandstand on a roof nine floors up.
func _garden() -> void:
	var y: float = HEIGHTS[1][1]
	var c := PARK_HOLD
	_solid(Rect2(-88, 119.5, 46, 43.5))
	var paths: Array = [[Vector2(-65, 121), Vector2(-65, 161), 1.3], [Vector2(-87, 145), Vector2(-43, 145), 1.3]]
	for p: Array in paths:
		_sheet(_strip_poly(p[0], p[1], p[2]), y + 0.02, mats.plaza)
	var ring := PackedVector2Array()
	for i in 24:
		ring.append(Vector2(c.x, c.z) + Vector2.from_angle(TAU * i / 24.0) * 10.2)
	for i in 24:
		var a := Vector2.from_angle(TAU * i / 24.0)
		var b := Vector2.from_angle(TAU * (i + 1) / 24.0)
		var o := Vector2(c.x, c.z)
		_sheet(PackedVector2Array([o + a * 7.8, o + b * 7.8, o + b * 10.2, o + a * 10.2]), y + 0.03, mats.plaza)
	# the bandstand, off the middle so the holdout's beacon stands in the open
	var bs := Vector3(-77, y, 152)
	var stage := CylinderMesh.new()
	stage.top_radius = 4.0
	stage.bottom_radius = 4.0
	stage.height = 0.22
	stage.radial_segments = 8
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = 4.0
	sh.height = 0.22
	cs.shape = sh
	body.add_child(cs)
	body.position = bs + Vector3.UP * 0.11
	nav_region.add_child(body)
	_deco_mesh(stage, mats.stone, Vector3.ZERO, Vector3.ONE, Vector3.ZERO, body)
	for k in 8:
		var a := TAU * (k + 0.5) / 8.0
		_cyl(0.1, 3.2, bs + Vector3(sin(a) * 3.7, 1.8, cos(a) * 3.7), mats.pole, k in [2, 3, 6])
	var cap := CylinderMesh.new()
	cap.top_radius = 0.3
	cap.bottom_radius = 4.6
	cap.height = 1.6
	cap.radial_segments = 8
	_deco_mesh(cap, mats.olive, bs + Vector3.UP * 4.2, Vector3.ONE)
	_light(bs + Vector3.UP * 3.0, Color(1.0, 0.85, 0.6), 0.9, 9.0)
	_occupy(Vector2(bs.x, bs.z), Vector2(5, 5))
	for t: Array in [[-84, 125, 1.1], [-79, 131, 0.95], [-84, 138, 1.2], [-54, 125, 1.0], [-47, 131, 1.15], [-47, 156, 1.1], [-54, 157, 0.95], [-61, 154, 0.9], [-84, 158, 1.05], [-70, 125, 0.9]]:
		PublicSpace.park_tree(self, Vector2(t[0], t[1]), y, t[2])
		_occupy(Vector2(t[0], t[1]), Vector2(1.2, 1.2))
	for i in _count(4):
		var p := Vector2(rng.randf_range(-87, -43), rng.randf_range(121, 162))
		if not _is_free(p, 0.8) or g_lawn[_gi(roundi(p.x), roundi(p.y))] < 0.6:
			continue
		if use_kit:
			_kit_add("Bush_Common" if rng.randf() < 0.7 else "Bush_Common_Flowers", _ground_xf(p, rng.randf_range(0.8, 1.3), 0.1), "bush")
	if use_kit:
		for i in _count(48):
			var p := Vector2(rng.randf_range(-87.5, -42.5), rng.randf_range(120, 162.5))
			if g_lawn[_gi(roundi(p.x), roundi(p.y))] < 0.8 or not _is_free(p, 0.3):
				continue
			_kit_add("Grass_Common_Short" if rng.randf() < 0.7 else "Grass_Wispy_Short", _ground_xf(p, rng.randf_range(0.5, 0.95), 0.03), "grass")
	for p: Array in [[-68.5, 131, 0.0], [-61.0, 151.5, PI], [-53, 141, PI / 2], [-75.5, 139, -PI / 2]]:
		PublicSpace.bench(self, Vector3(p[0], y, p[1]), p[2])
	_cyl(0.45, 7.0, Vector3(-51.5, y + 0.4, 149.5), mats.bark, true, Vector3(PI / 2, 0.9, 0))
	_sandbag_arc(Vector3(-65, y, 141), 13.5, PI * 0.85, PI * 1.15, 5)
	_sandbag_arc(Vector3(-65, y, 141), 13.5, -0.35, 0.3, 4)
	_crate_stacks([Vector3(-57, y, 133), Vector3(-73, y, 145.5)])


# ---------------------------------------------------------------- the west side

## The depot: a yard at the height of the line with carriages in it, a canopy,
## and an upper yard for the uplink.
func _depot() -> void:
	# the ramp's flanks
	var r := YARD_RAMP
	for i in 6:
		var x := r.end.x - (i + 0.5) * r.size.x / 6.0
		var top := lerpf(11.0, 16.5, (i + 1.0) / 6.0) + 0.7
		for z: float in [r.position.y - 0.75, r.end.y + 0.75]:
			_box(Vector3(r.size.x / 6.0 + 0.02, top - 10.6, 1.3), Vector3(x, (top + 10.6) * 0.5, z), mats.concrete)
	blocks.carriage(Vector3(-118.5, 11.1, 91.0), PI / 2)
	blocks.carriage(Vector3(-140.5, 11.1, 92.6), PI / 2 + 0.02)
	blocks.carriage(Vector3(-122, 11.1, 74.0), PI / 2 - 0.05)
	for z: float in [74.0, 91.0]:
		for s: float in [-0.72, 0.72]:
			_batch(m_box, mats.rust, _bxf(Vector3(42, 0.12, 0.08), Vector3(-132, 11.06, z + s)), Color.WHITE, false)
		for k in 52:
			_batch(m_box, mats.wood, _bxf(Vector3(0.24, 0.05, 2.2), Vector3(-152.5 + k * 0.8, 11.02, z)), Color.WHITE, false)
	# the canopy over the platform, on trestles
	for i in 4:
		var x := -148.0 + i * 8.5
		_cyl(0.16, 4.6, Vector3(x, 13.3, 87.0), mats.pole)
		_rod(Vector3(x, 15.0, 87.0), Vector3(x, 15.7, 84.6), 0.07, mats.pole)
		_rod(Vector3(x, 15.0, 87.0), Vector3(x, 15.7, 89.2), 0.07, mats.pole)
	_box(Vector3(29, 0.14, 5.4), Vector3(-135.4, 15.7, 87.0), mats.corrugated, Vector3(0.03, 0, 0), false)
	_crate_stacks([Vector3(-150, 11, 82), Vector3(-116, 11, 80)], true)
	_crate_stacks([Vector3(-150, 16.5, 117), Vector3(-130, 16.5, 117.5)])
	_container(Vector3(-131, 16.5, 108.5), PI / 2, mats.hoarding)
	for p: Vector3 in [Vector3(-134, 15.2, 87), Vector3(-144, 15.2, 87)]:
		_glow(p, Color(1.0, 0.8, 0.55), 1.4, 12.0)
	_lamp_posts([Vector3(-151, 16.5, 101), Vector3(-114, 11, 117)], Color(1.0, 0.75, 0.45))
	_ammo_cache("human", Vector3(-121, 11.0, 107.6), 0.0)


## The frame's yard: hoarding, crane, cabins, what a site leaves about.
func _site_yard() -> void:
	Construction.crane(self, Vector3(-147, 0, -28))
	for seg: Array in [[Vector3(-104, 0, -57), Vector3(-97.5, 0, -40)], [Vector3(-98.5, 0, -22), Vector3(-99, 0, -16)], [Vector3(-126, 0, 11), Vector3(-138, 0, 6)]]:
		var a: Vector3 = seg[0]
		var c: Vector3 = seg[1]
		var length := a.distance_to(c)
		_box(Vector3(0.12, 2.4, length), (a + c) * 0.5 + Vector3.UP * 1.2, mats.hoarding, Vector3(0, atan2(c.x - a.x, c.z - a.z), 0))
		for k in int(length / 2.5) + 1:
			var p := a.lerp(c, minf(k * 2.5 / length, 1.0))
			_rod(p, p + Vector3.UP * 2.5, 0.05, mats.pole, false)
	_container(Vector3(-147, 0, -8), 0.2, mats.corrugated)
	_container(Vector3(-139, 0, -52), 1.25, mats.hoarding)
	_box(Vector3(2.0, 1.4, 4.0), Vector3(-106, 0.7, -3), mats.olive, Vector3(0, 0.6, 0))
	_occupy(Vector2(-106, -3), Vector2(2.4, 2.4))
	for k in 3:
		_cyl(0.35, 6.0, Vector3(-119, 0.35 + (k / 2) * 0.62, -51 + (k % 2) * 0.7 + (k / 2) * 0.35), mats.metal, k < 2, Vector3(0, 0, PI / 2))
	_crate_stacks([Vector3(-108, 0, -34), Vector3(-148, 0, -36)])
	_ammo_cache("human", Vector3(-103.5, 0.0, -14.0), -PI / 2)


## The flooded way down into the metro, its barriers and its light.
func _underpass() -> void:
	var a := Vector2(-52, -43.5)
	_sheet(_strip_poly(a, Vector2(-39, -46.5), 5.5), LOW + 0.3, mats.water)
	_sheet(_rect_part(Rect2(HALL.position.x + 1.2, HALL.position.y + 1.2, HALL.size.x * 0.55, HALL.size.y - 2.4)).poly, LOW + 0.24, mats.water)
	var side := Vector2(-DESCENTS[0][1].direction_to(DESCENTS[0][2]).y, DESCENTS[0][1].direction_to(DESCENTS[0][2]).x)
	for s: float in [-1.0, 1.0]:
		var p := Vector2(DESCENTS[0][1]) + side * s * 4.6
		_sawhorse(Vector3(p.x, 0, p.y), 1.4 * s, s > 0.0)
	_car(Vector3(-83, 0, -36.8), 1.75, paints[3], "burnt")
	# what holds the streets back either side of the ways down
	for i in 4:
		var d: Array = DESCENTS[i]
		var from: Vector2 = d[1]
		var to: Vector2 = d[2]
		var along := (to - from).normalized()
		var n := ceili(from.distance_to(to) / 3.0)
		for s: float in [-1.0, 1.0]:
			var out := along.orthogonal() * s
			for k in n:
				var mid := from.lerp(to, (k + 0.5) / n) + out * (float(d[0]) - 0.1)
				if fabric.lot_at(mid + out * 1.2) < 0:
					continue
				var w := from.distance_to(to) / n
				_batch(m_box, mats.glaze if i == 1 else mats.concrete, _fxf(Vector3(w, 9.4, 0.24), Vector3(mid.x, -4.6, mid.y), Vector3(along.x, 0, along.y), Vector3(-out.x, 0, -out.y)), Color.WHITE, false)
				_batch(m_box, mats.stone, _fxf(Vector3(0.5, 9.8, 0.46), Vector3(mid.x, -4.6, mid.y) + Vector3(along.x, 0, along.y) * w * 0.5, Vector3(along.x, 0, along.y), Vector3(-out.x, 0, -out.y)))
	# what came down the crater's ramp ahead of you: cover on the way in
	for b: Array in [[Vector3(107.5, -2.6, -70.6), Vector3(3.2, 1.7, 1.5), 0.5], [Vector3(113.6, -5.6, -63.0), Vector3(2.8, 1.8, 1.7), -0.4], [Vector3(117.6, LOW + 0.55, -51.5), Vector3(3.4, 1.5, 1.6), 0.9], [Vector3(107.2, LOW + 0.55, -52.6), Vector3(3.0, 1.5, 1.8), -0.3]]:
		_box(b[1], b[0], mats.concrete, Vector3(0.06, b[2], 0.1))
		_occupy(Vector2(b[0].x, b[0].z), Vector2(2.2, 2.2))
	# station lamps down the stair, and the sign over it
	for p: Vector3 in [Vector3(2.5, -0.9, -70), Vector3(2.5, -4.4, -61)]:
		_glow(p, Color(0.75, 0.93, 1.0), 1.5, 10.0)
	for s: float in [-1.0, 1.0]:
		_box(Vector3(0.3, 1.1, 18.0), Vector3(2.5 + s * 3.65, 0.55, -65.0), mats.stone)
		_box(Vector3(0.24, 3.4, 0.24), Vector3(2.5 + s * 3.5, 1.7, -77.4), mats.pole)
	_box(Vector3(7.4, 0.9, 0.3), Vector3(2.5, 3.6, -77.4), mats.livery)
	FieldKit.new()._stencil(deco, Vector3(2.5, 3.6, -77.23), "METRO", 0.6)
	var k := FieldKit.new()
	k.frame = Transform3D(Basis(Vector3.UP, PI), Vector3(2.5, 3.6, -77.57))
	k._stencil(deco, Vector3.ZERO, "METRO", 0.6)


# ---------------------------------------------------------------- set pieces
## The burning Halvorsen arcade from the precinct's street to the underpass: a covered shopping
## street 12 m wide with its storeys burning above. A short way
## north, if you'll walk through fire.
func _arcade() -> void:
	var c := ARCADE
	var z0 := c.z - 14.0
	var z1 := c.z + 14.0
	var hgt := 4.4
	for s in [-1.0, 1.0]:
		var x: float = c.x + s * 6.3
		_box(Vector3(0.6, hgt, z1 - z0), Vector3(x, hgt * 0.5, c.z), mats.plaster_c)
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
				if m == mats.fire_glow:
					_soot(wp, Vector3.BACK*e, 1.6, 1.9)
		_wreck_fire(Vector3(c.x - 4.0, hgt + 3.0, c.z + e * 13.0))
	# fire: smoke, glow and wreckage inside
	for f in FIRES.slice(0, 2):
		var p: Vector3 = f[0]
		_wreck_fire(p + Vector3.UP * 0.6)
		_box(Vector3(2.2, 0.5, 1.6), p + Vector3(1.8, 0.25, 0.5), mats.burnt, Vector3(0, 0.6, 0.1), false)
	CivicKit.new().arcade(deco, c, DOOR_CLEAR, FIRES.slice(0,2))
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
	var fascia := t + Vector3(0, fh - 0.44, hw + 0.04)
	_batch(m_box, mats.metal_dark, _bxf(Vector3(5.8, 0.82, 0.14), fascia))
	FieldKit.new()._stencil(deco, fascia + Vector3.BACK * 0.08, "HALVORSEN", 0.52)
	# a human ammo cache at the foot of the tower
	_ammo_cache("human", t + Vector3(-hw - 3.0, 0.02, 0.0), PI / 2)


## A 1 m rail along a ramp's open side (`side_at` is its bottom end).
func _ramp_rail(side_at: Vector3, dir: Vector3, run: float, rise: float) -> void:
	var length := sqrt(run * run + rise * rise)
	var angle := atan2(rise, run)
	var yaw := atan2(-dir.x, -dir.z)
	var b := _box(Vector3(0.15, 1.0, length), side_at + dir * run * 0.5 + Vector3.UP * (rise * 0.5 + 0.5), mats.metal_dark)
	b.basis = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, angle)

## Relay masts on the uplinks' high ground.
func _uplink_masts() -> void:
	for u: Vector3 in [UPLINK_W, UPLINK_E]:
		var base := u + Vector3(-3.5, 0, -3.5 if u == UPLINK_W else 4.5)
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
	var post := BoxMesh.new()
	post.size = Vector3(RAIL_ROOM * 2.0, 1.0, RAIL_ROOM * 2.0)
	var faces := post.get_faces()
	for p in rail_ends:
		src.add_faces(faces, Transform3D(Basis.IDENTITY, p + Vector3.UP * 0.45))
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
		if ProjectSettings.get_setting("navigation/world/map_use_async_iterations"):
			NavigationServer3D.bake_from_source_geometry_data_async(nm, src, _on_baked.bind(i, nm))
		else:   # repeatable runs (tools/godot.py): done this frame, not when a thread gets to it
			BuildCache.bake(nm, src)
			_on_baked(i, nm)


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
	Cinders.new().scatter(self, FIRES)
	for f in FIRES.slice(2):
		var p: Vector3 = f[0]
		_wreck_fire(Vector3(p.x, height_at(p.x, p.z) + 0.7, p.z))
	_car(Vector3(-144, 0, -41), 0.4, paints[1], "burnt", PI / 2)


## What Precinct 14 held its yard with.
func _yard_defences() -> void:
	for j: Array in [[Vector3(-44, 0, 9), Vector3(-44, 0, 15)], [Vector3(-43, 0, -14), Vector3(-43, 0, -8)], [Vector3(-26, 0, 22), Vector3(-20, 0, 23)], [Vector3(-1, 0, 21), Vector3(4, 0, 20)],
			[Vector3(-22, 0, -24), Vector3(-17, 0, -24.5)], [Vector3(2, 0, -18), Vector3(5, 0, -12)]]:
		_jersey(j[0], j[1])
	_sandbag_arc(Vector3(-20, 0.14, 1), 19.0, -0.35, 0.25, 6)
	_sandbag_arc(Vector3(-20, 0.14, 1), 19.0, PI * 0.42, PI * 0.58, 4)
	for c: Array in [[Vector3(-39, 0, 2.5), 0.2], [Vector3(-3, 0, 12), 2.3], [Vector3(-34, 0, 18), 1.2]]:
		_car(c[0], c[1], paints[1], "police")
	# the yard's edge over the wound: a wall you can look across
	for i in 4:
		var a := Vector2(8.0, -6.0).lerp(Vector2(6.4, 25.0), i / 4.0)
		var b := Vector2(8.0, -6.0).lerp(Vector2(6.4, 25.0), (i + 1) / 4.0)
		if i == 2:
			continue
		var mid := (a + b) * 0.5
		var w := _box(Vector3(0.4, 1.1, a.distance_to(b) - 0.4), Vector3(mid.x - 0.6, 0.6, mid.y), mats.stone)
		w.rotation.y = atan2(b.x - a.x, b.y - a.y)
	_lamp_posts([Vector3(-41, 0.14, 20), Vector3(1, 0.14, -21), Vector3(-40, 0.14, -20)], Color(1.0, 0.78, 0.5))
	_ammo_cache("human", Vector3(-31, 0.14, 12.0), PI)


## Round the fallen tower: what it shed.
func _fall_debris() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 4099
	var poly := PackedVector2Array(PLACES[0][2])
	for i in 150:
		var p := Vector2(r.randf_range(-58, 3), r.randf_range(26, 62))
		if not Geometry2D.is_point_in_polygon(p, poly) or _edge_dist(p, poly) < 0.8:
			continue
		var s := r.randf_range(0.2, 0.9)
		_batch(m_box, mats.rubble if r.randf() < 0.55 else (mats.concrete if r.randf() < 0.6 else mats.plaster_c),
			Transform3D(Basis.from_euler(Vector3(r.randf() * TAU, r.randf() * TAU, r.randf() * TAU)) * Basis.from_scale(Vector3(s * 1.5, s * 0.5, s)), Vector3(p.x, height_at(p.x, p.y) + s * 0.1, p.y)))
	for b: Array in [[Vector3(-36, 0.5, 55.5), Vector3(3.4, 1.3, 1.6), 0.5], [Vector3(-6, 0.5, 35), Vector3(3.0, 1.4, 2.0), 1.1], [Vector3(-26, 0.4, 33), Vector3(4.0, 1.1, 1.4), -0.3], [Vector3(-46, 0.6, 57), Vector3(2.4, 1.5, 2.0), 0.9]]:
		_box(b[1], b[0], mats.concrete, Vector3(0.08, b[2], 0.12))
		_occupy(Vector2(b[0].x, b[0].z), Vector2(2.4, 2.4))
	_wreck_fire(Vector3(-37, 1.0, 34))


## Keep props off the hives' growths, the sites and the holdout ring.
func _objective_sites() -> void:
	for p: Vector3 in [SITE_HEART, SQUARE_HEART, CRATER_HEART, SPINE]:
		_occupy(Vector2(p.x, p.z), Vector2(5, 5))
	for p: Vector3 in SITE_PODS + SQUARE_PODS + CRATER_PODS + SITE_ALARMS + SQUARE_ALARMS + CRATER_ALARMS + [POD_STREET]:
		_occupy(Vector2(p.x, p.z), Vector2(2.5, 2.5))
	for p: Vector3 in [INTEL_PRECINCT, INTEL_CRATER, INTEL_SQUARE]:
		_occupy(Vector2(p.x, p.z), Vector2(2.0, 2.0))
	for sq: Dictionary in squads():   # nobody stands in a parked car
		for m: Dictionary in sq.members:
			_occupy(Vector2(m.post.x, m.post.z), Vector2(1.6, 1.6))
	_occupy(Vector2(HOLDOUT.x, HOLDOUT.z), Vector2(6, 6))
	_occupy(Vector2(FALLEN_FOOT.x, FALLEN_FOOT.z), Vector2(9, 9))


# ---------------------------------------------------------------- streets

func _on_street(p: Vector2) -> bool:
	return not _on_weak(p, 1.5) and absf(height_at(p.x, p.y)) < 0.25 and not HALL.grow(2.0).has_point(p) and _is_free(p, 1.4)


## Lane dashes down the roads (not over the weak floors or craters).
func _markings() -> void:
	for seg in open_segments():
		var a: Vector2 = seg[0]
		var b: Vector2 = seg[1]
		var dir := (b - a).normalized()
		var t := 2.0
		while t < a.distance_to(b) - 1.0:
			var p := a + dir * t
			t += 6.0
			if _on_weak(p, 1.0) or absf(height_at(p.x, p.y)) > 0.05 or craters.any(func(c: Array) -> bool:
					return p.distance_to(c[0]) < 1.5 * float(c[1]) + 1.5):
				continue
			_batch(m_box, mats.paint, _bxf(Vector3(0.16, 0.02, 3.0), Vector3(p.x, 0.012, p.y), atan2(dir.x, dir.y)), Color(1, 1, 1), false)


func _on_weak(p: Vector2, margin: float) -> bool:
	for w in WEAK:
		if (w[1] as Rect2).grow(margin + 1.0).has_point(p):
			return true
	return false


## The evacuation's traffic, against the kerbs so that the biggest of them
## still has the middle of the road; thinner and burnt out toward the Spine.
func _streets() -> void:
	for seg in open_segments():
		var a: Vector2 = seg[0]
		var b: Vector2 = seg[1]
		var dir := (b - a).normalized()
		var side := Vector2(-dir.y, dir.x)
		var life := lived_in((a + b) * 0.5)
		for k in (2 if life > 0.6 else 1):
			var p := a.lerp(b, rng.randf_range(0.12, 0.88)) + side * (3.4 if rng.randf() < 0.5 else -3.4)
			if not _on_street(p) or rng.randf() < 0.2:
				continue
			var yaw := atan2(dir.x, dir.y) + (PI if rng.randf() < 0.5 else 0.0) + rng.randf_range(-0.12, 0.12)
			var kind := "burnt" if rng.randf() < 0.45 - 0.35 * life else ("taxi" if rng.randf() < 0.14 else "car")
			_car(Vector3(p.x, 0, p.y), yaw, paints[rng.randi() % paints.size()], kind)
	_bus(Vector3(-55, 0, 109.0), PI / 2 + 0.1)
	_bus(Vector3(85, 0, 97.6), PI / 2 + 0.55)
	# thrown by the pod's impact
	_car(Vector3(104, 0, -20), 2.2, paints[2], "burnt", PI / 2)
	_car(Vector3(107, 0, -36), 0.9, paints[1], "car", PI)
	# police lines
	_jersey(Vector3(-5, 0, 103), Vector3(-2, 0, 104))
	_jersey(Vector3(-108, 0, -84), Vector3(-108, 0, -80))
	_jersey(Vector3(27, 0, -102), Vector3(27, 0, -98))
	for p: Vector3 in [Vector3(-8, 0, 60), Vector3(-20, 0, 104), Vector3(-90, 0, 40), Vector3(-104, 0, -96), Vector3(66, 0, -102), Vector3(141, 0, 40)]:
		_sawhorse(Vector3(p.x, height_at(p.x, p.z), p.z), rng.randf() * TAU, rng.randf() < 0.5)
	# the queue for the roof: barriers, lamps on stands and what was left
	for k in 6:
		_sawhorse(Vector3(-26 + k * 2.6, height_at(-26 + k * 2.6, 117.6), 117.6), 0.04 * k, k == 4)


func _car(pos: Vector3, yaw: float, paint: Color, kind := "car", roll := 0.0) -> void:
	super(pos, yaw, paint, kind, roll)


## A parked car on a storey (car() only knows the ground).
func car_on(at: Vector3, yaw: float, r: RandomNumberGenerator) -> void:
	var body := StaticBody3D.new()
	body.set_meta(&"surface", &"metal")
	for part: Array in [[Vector3(1.85, 0.75, 4.4), Vector3.ZERO], [Vector3(1.6, 0.6, 2.2), Vector3(0, 0.67, -0.25)]]:
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = part[0]
		cs.shape = sh
		cs.position = part[1]
		body.add_child(cs)
	body.transform = Transform3D(Basis(Vector3.UP, yaw), at + Vector3.UP * 0.7)
	nav_region.add_child(body)
	if not fleet.has("car"):
		fleet["car"] = MotorPool.new().build("car")
	_batch(fleet["car"], mats.auto, body.transform, paints[r.randi() % paints.size()])
	for wz: float in [1.35, -1.35]:
		for s: float in [-1.0, 1.0]:
			_batch(wheel, mats.auto, body.transform * Transform3D(Basis(Vector3.UP, PI if s < 0 else 0.0), Vector3(s * 0.834, -0.3, wz)))


## Sodium lamps down the streets, alternating sides; most are out near the wound.
func _streetlights() -> void:
	var k := 0
	for seg in open_segments():
		var a: Vector2 = seg[0]
		var b: Vector2 = seg[1]
		var dir := (b - a).normalized()
		for u: float in [0.27, 0.77]:
			k += 1
			var side := Vector2(-dir.y, dir.x) * (1.0 if k % 2 == 0 else -1.0)
			var p := a.lerp(b, u) + side * 5.6
			var life := lived_in(p)
			var dead := rng.randf() < 0.75 - 0.65 * life
			if not _on_street(p) or fabric.lot_at(p + side * 0.6) >= 0:
				continue
			_streetlight(Vector3(p.x, 0, p.y), Vector3(-side.x, 0, -side.y).normalized(), dead)
			if not dead:   # bent streets this narrow want deeper pools than the avenues
				var l := deco.get_child(deco.get_child_count() - 1) as OmniLight3D
				l.light_energy = 2.6
				l.omni_range = 18.0
				l.set_meta("base_energy", 2.6)


## Explosive barrels by the weak floors (shoot one and the road goes) and
## round the hives.
func _barrels() -> void:
	var pts: Array = []
	for w in WEAK:
		var r: Rect2 = w[1]
		var up: Vector2 = w[2]
		var side := Vector2(up.y, up.x).abs()
		var p := r.get_center() + side * (r.size.dot(side) * 0.5 + 2.0)
		pts.append(Vector3(p.x, 0, p.y))
	pts.append_array([Vector3(-107, 0, -28), Vector3(-19, 0, -113), Vector3(108, -9, -14), Vector3(-37, 0, 12), Vector3(-100, 0, 25), Vector3(120, 0, 98), Vector3(40, -9, 22)])
	_barrels_at(pts)


## Rubble round the craters and mounds and along the wound's walls; litter.
func _debris() -> void:
	var chunk := m_box
	for c in craters + mounds:
		var ctr: Vector2 = c[0]
		var rad: float = c[1]
		for k in int(rad * 6):
			var a := rng.randf() * TAU
			_chunk(ctr + Vector2(sin(a), cos(a)) * rng.randf_range(rad * 0.4, rad * 1.5), rng.randf_range(0.15, 0.7))
	var wound := PackedVector2Array(WOUND)
	for i in wound.size():
		var a := wound[i]
		var b := wound[(i + 1) % wound.size()]
		var n := Fabric.outward(wound, i)
		for k in int(a.distance_to(b) * 1.7):
			var p := a.lerp(b, rng.randf()) - n * pow(rng.randf(), 1.6) * 9.0
			if Geometry2D.is_point_in_polygon(p, wound) and not _in_mouth(p):
				_chunk(p, rng.randf_range(0.25, 1.5) * (1.2 - 0.5 * rng.randf()))
	for k in _count(120):
		var p := Vector2(rng.randf_range(-150, 150), rng.randf_range(-158, 118))
		if not near_open(p, 0.5) or not _on_street(p) or absf(height_at(p.x, p.y)) > 0.2:
			continue
		var s := rng.randf_range(0.08, 0.3)
		_batch(chunk, mats.rubble, Transform3D(Basis.from_euler(Vector3(rng.randf() * 0.4, rng.randf() * TAU, rng.randf() * 0.4)) * Basis.from_scale(Vector3(s * 2.0, s * 0.5, s * 1.4)), Vector3(p.x, height_at(p.x, p.y) + s * 0.15, p.y)), Color(1, 1, 1), false)


func _in_mouth(p: Vector2) -> bool:
	return p.distance_to(Vector2(26, -46)) < 13.0 or p.distance_to(Vector2(113, -56)) < 11.0 or p.distance_to(Vector2(130, 5)) < 11.0


func _chunk(p: Vector2, s: float) -> void:
	var m: Material = mats.rubble if rng.randf() < 0.55 else (mats.concrete if rng.randf() < 0.6 else mats.brick)
	_batch(m_box, m, Transform3D(Basis.from_euler(Vector3(rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU)) * Basis.from_scale(Vector3(s, s * rng.randf_range(0.35, 0.9), s * rng.randf_range(0.6, 1.5))),
		Vector3(p.x, height_at(p.x, p.y) + s * 0.12, p.y)))


func _street_front(fc: Vector3, normal: Vector3) -> bool:
	var offset := ARCADE - fc
	return not (absf(normal.x) > 0.9 and absf(offset.z) < 15.0 and absf(offset.x) < 7.5)


func _covered(p: Vector2) -> bool:
	return fabric != null and fabric.lot_at(p) >= 0


func _solid(r: Rect2) -> void:
	solid_rects.append(r)
	footprints.append(_rect_part(r).poly)


# ---------------------------------------------------------------- data

## Named places every enemy size must be able to walk between
## (tests/zonetest.gd), and where --at=<name> can start the player.
func pois() -> Dictionary:
	var d := {"landing": LANDING, "holdout": PARK_HOLD + Vector3(0, 0, -4), "precinct": HOLDOUT + Vector3(0, 0, 14),
		"precinct roof": PRECINCT + Vector3(0, 16.5, 0), "hive approach": Vector3(-114, 0, -66), "ruins": SITE_C + Vector3(20, 0, 4), "site heart": SITE_HEART + Vector3(0, 0, 4.5),
		"frame top": FRAME + Vector3(0, 16.5, -11),
		"square": SQUARE + Vector3(0, 0, 14), "square heart": SQUARE_HEART + Vector3(0, 0, 3.8), "square gallery": Vector3(0, 11, -142),
		"crater": CRATER + Vector3(-2, 0, 12), "crater heart": CRATER_HEART + Vector3(0, 0, 3.8),
		"uplink west": UPLINK_W + Vector3(0, 0, 4), "uplink east": UPLINK_E + Vector3(0, 0, 4),
		"garage nest": NEST_GARAGE, "depot nest": NEST_DEPOT, "street pod": POD_STREET + Vector3(-5, 0, 2),
		"garage cache": CACHE_GARAGE + Vector3(-2, 0, 0), "depot cache": CACHE_DEPOT + Vector3(2, 0, 0),
		"lz recorder": INTEL_LZ + Vector3(1.5, 0, 0), "precinct recorder": INTEL_PRECINCT + Vector3(0, 0, 1.5),
		"site recorder": INTEL_SITE + Vector3(0, 0, 1.8), "crater recorder": INTEL_CRATER + Vector3(0, 0, 2),
		"square recorder": INTEL_SQUARE + Vector3(1.5, 0, 0),
		"apex": SPINE + Vector3(-13, 0, 0), "apex approach": SPINE + Vector3(-22, 0, -30),
		"arcade": ARCADE + Vector3(0, 0, 20), "metro": Vector3(-8, LOW, -46), "underpass": Vector3(-58, -2.9, -42),
		"galleria roof": GALLERIA + Vector3(14, 27.5, 0), "galleria hall": GALLERIA + Vector3(6.5, 0, 6), "galleria line": GALLERIA + Vector3(-18, 11, 0),
		"garage street": GARAGE + Vector3(0, 0, -16), "garage deck": GARAGE + Vector3(0, 16.5, 15), "offices street": OFFICES + Vector3(0, 0, 18),
		"offices third": OFFICES + Vector3(-12, 16.5, -8), "fallen tower": Vector3(-24, 8.2, 46.3), "the line": Vector3(-135, 11, 36),
		"mercer street": Vector3(-58, 0, 114), "mint street": Vector3(62, 0, -108), "east street": Vector3(136, 0, 62)}
	for i in SITE_ALARMS.size():
		d["site alarm %d" % i] = SITE_ALARMS[i] + Vector3(1.6, 0, 0)
	for i in SQUARE_ALARMS.size():
		d["square alarm %d" % i] = SQUARE_ALARMS[i] + Vector3(0, 0, 1.6)
	for i in CRATER_ALARMS.size():
		d["crater alarm %d" % i] = CRATER_ALARMS[i] + Vector3(-1.6, 0, 0)
	return d


## Squads (campaign/squad.gd). Tier 4: every fight has somebody over it. A
## post's y is its storey. Two forced elites per hive core, bulwarks at the
## hearts. Facing: yaw 0 looks north (-z), PI south.
func squads() -> Array:
	var q := SQUARE_HEART
	var c := CRATER
	var g := NEST_GARAGE
	var d := NEST_DEPOT
	return [
		# the frame (hive "ruins"): the gate on the street, lancers on its
		# floors, a patrol round its foot, the heart's guard in the shaft
		{"id": "site_gate", "home": Vector3(-106, 0, -18), "leash": 45.0, "members": [
			_m("trooper", Vector3(-104, 0, -20), -PI * 0.5), _m("trooper", Vector3(-110.5, 0, -7), PI * 0.8),
			_m("stalker", Vector3(-103, 0, -26), -PI * 0.5), _m("stalker", Vector3(-112, 0, 2), PI),
			_m("howler", Vector3(-110, 0, -46), 0.0)]},
		{"id": "site_roof", "home": Vector3(-128, 11, -30), "leash": 40.0, "members": [
			_m("lancer", Vector3(-121, 11, -37.5), -PI * 0.3), _m("lancer", Vector3(-136, 5.5, -37), 0.0),
			_m("lancer", Vector3(-121, 16.5, -36), -PI * 0.5), _m("trooper", Vector3(-134, 5.5, -11), PI)]},
		{"id": "site_patrol", "home": SITE_C, "leash": 45.0, "members": _patrol(["stalker", "trooper", "lancer"], [
			Vector3(-109, 0, -12), Vector3(-110, 0, -48), Vector3(-130, 0, -47), Vector3(-110, 0, -48)])},
		{"id": "site_core", "home": SITE_HEART, "leash": 45.0, "members": [
			_m("bulwark", Vector3(-128, 0, -15), PI),
			_m("trooper", Vector3(-124, 0, -31), -PI * 0.5).merged({"elite": "warden"}),
			_m("lancer", Vector3(-132, 5.5, -13), PI).merged({"elite": "regenerating"}),
			_m("stalker", Vector3(-124, 0, -14), PI), _m("trooper", Vector3(-129, 0, -34), -PI * 0.5)]},
		# Meridian Square: the gate at the metro's forecourt, lancers along the
		# galleries, a patrol round the fountain, the heart's guard
		{"id": "square_gate", "home": Vector3(-8, 0, -98), "leash": 45.0, "members": [
			_m("trooper", Vector3(-15, 0, -99), PI), _m("trooper", Vector3(-5, 0, -98), PI),
			_m("stalker", Vector3(2, 0, -96), PI), _m("stalker", Vector3(13, 0, -100), PI * 1.2),
			_m("howler", Vector3(-22, 0, -103), PI)]},
		{"id": "square_roof", "home": Vector3(0, 5.5, -141), "leash": 40.0, "members": [
			_m("lancer", Vector3(-12, 5.5, -140.5), PI), _m("lancer", Vector3(4, 11, -140.5), PI),
			_m("lancer", Vector3(21, 5.5, -124), PI * 0.5), _m("trooper", Vector3(-21, 5.5, -112), -PI * 0.5)]},
		{"id": "square_patrol", "home": SQUARE, "leash": 45.0, "members": _patrol(["stalker", "trooper", "lancer"], [
			Vector3(-14, 0, -101), Vector3(12, 0, -101), Vector3(15, 0, -121), Vector3(12, 0, -101)])},
		{"id": "square_core", "home": SQUARE_HEART, "leash": 45.0, "members": [
			_m("bulwark", q + Vector3(0, 0, 4.4), PI),
			_m("trooper", q + Vector3(5, 0, 3), PI).merged({"elite": "warden"}),
			_m("trooper", q + Vector3(-5, 0, 2), PI).merged({"elite": "reflective"}),
			_m("stalker", q + Vector3(9, 0, 0), PI * 0.8), _m("lancer", q + Vector3(-8, 0, -1), PI)]},
		# the crater: its guard toward the wound, lancers on the banks, and the
		# heart's guard
		{"id": "crater_guard", "home": c, "leash": 45.0, "members": [
			_m("trooper", Vector3(97, 0, -23), PI * 0.5), _m("trooper", Vector3(104, 0, -8), PI * 0.6),
			_m("stalker", Vector3(99, 0, -12), PI * 0.5), _m("stalker", Vector3(120, 0, -8), PI),
			_m("howler", Vector3(106, 0, -16), PI * 0.5)]},
		{"id": "crater_lancers", "home": Vector3(130, -9, -40), "leash": 40.0, "members": [
			_m("lancer", Vector3(131, 0, -38), PI * 0.5), _m("lancer", Vector3(130, 0, -10), PI * 0.7),
			_m("lancer", Vector3(127, 0, -26), PI * 0.6)]},
		{"id": "crater_core", "home": CRATER_HEART, "leash": 45.0, "members": [
			_m("bulwark", CRATER_HEART + Vector3(-9, 0, 5), PI * 0.6),
			_m("trooper", CRATER_HEART + Vector3(4, 0, 4), PI * 0.8).merged({"elite": "regenerating"}),
			_m("lancer", CRATER_HEART + Vector3(5, 0, -4), PI * 0.5).merged({"elite": "warden"}),
			_m("stalker", CRATER_HEART + Vector3(-5, 0, -3), PI * 0.5)]},
		# the nests: lancers over the garage's roof and the depot's yard
		{"id": "nest_garage", "home": g, "leash": 35.0, "members": [
			_m("lancer", g + Vector3(-6, 0, 6), PI * 0.5), _m("lancer", g + Vector3(16, 0, 4), PI * 0.5),
			_m("lancer", g + Vector3(6, -5.5, -5), PI), _m("trooper", g + Vector3(0, 0, -7), PI)]},
		{"id": "nest_depot", "home": d, "leash": 35.0, "members": [
			_m("lancer", d + Vector3(12, 0, -3), -PI * 0.5), _m("lancer", d + Vector3(-3, 5.5, 20.5), 0.0),
			_m("lancer", d + Vector3(-12, 0, -2), -PI * 0.5), _m("stalker", d + Vector3(6, 0, 2), -PI * 0.5)]},
		# the seed pod in the street, and its guard
		{"id": "pod_guard", "home": POD_STREET, "leash": 35.0, "members": [
			_m("stalker", Vector3(108, 0, 94), PI * 0.5), _m("stalker", Vector3(112, 0, 98), PI * 0.5),
			_m("trooper", Vector3(109, 0, 88), PI * 0.5), _m("lancer", Vector3(121, 0, 88), PI * 0.5)]},
		# sentries on the uplinks' approaches
		{"id": "uplink_east_sentries", "home": Vector3(22, 0, 72), "leash": 30.0, "members": [
			_m("sentry", Vector3(18, 0, 74), PI), _m("sentry", Vector3(14, 5.5, 62), 0.0)]},
		{"id": "uplink_west_sentries", "home": Vector3(-115, 11, 112), "leash": 30.0, "members": [
			_m("sentry", Vector3(-117, 0, 109).move_toward(Vector3(-117, 11, 109), 11.0), -PI * 0.5), _m("sentry", Vector3(-119, 11, 116), -PI * 0.5)]},
		# patrols between them: through the Galleria's floors, along the line,
		# down the north and east streets
		{"id": "centre_patrol", "home": Vector3(-58, 11, 82), "leash": 40.0, "members": _patrol(["trooper", "trooper", "stalker"], [
			Vector3(-74.6, 11, 90), Vector3(-74.6, 11, 72.5), Vector3(-53.4, 11, 70.5), Vector3(-53.4, 11, 95)])},
		{"id": "north_patrol", "home": Vector3(-70, 0, -112), "leash": 40.0, "members": _patrol(["lancer", "trooper", "stalker"], [
			Vector3(-40, 0, -110), Vector3(-66, 0, -112), Vector3(-97, 0, -105)])},
		{"id": "east_patrol", "home": Vector3(134, 0, 66), "leash": 40.0, "members": _patrol(["trooper", "stalker", "stalker"], [
			Vector3(134.5, 0, 36), Vector3(131.5, 0, 66), Vector3(126, 0, 78)])},
		{"id": "west_patrol", "home": Vector3(-136, 11, 40), "leash": 40.0, "members": _patrol(["trooper", "lancer", "stalker"], [
			Vector3(-132, 11, 64), Vector3(-137, 11, 45), Vector3(-131, 11, 14)])},
		{"id": "south_camp", "home": Vector3(-66, 0, 54), "leash": 40.0, "members": [
			_m("trooper", Vector3(-70, 0, 52), -PI * 0.5), _m("stalker", Vector3(-63, 0, 55), 0.0),
			_m("bulwark", Vector3(-78, 0, 48), 0.0)]},
	]


func _m(type: String, post: Vector3, yaw: float) -> Dictionary:
	return {"type": type, "post": post, "yaw": yaw}


## Members walking one route in file: each starts a few metres behind the last.
func _patrol(types: Array, route: Array) -> Array:
	var out: Array = []
	var a: Vector3 = route[0]
	var b: Vector3 = route[1]
	var on := (b - a).normalized()
	for i in types.size():
		out.append({"type": types[i], "post": a + on * (2.5 * i), "yaw": 0.0, "route": route})
	return out


# ---------------------------------------------------------------- objectives
# campaign.gd prefixes ids with "meridian.<kind>." ("ruins" -> meridian.hive.ruins).
# `leg` orders the tracker: the roofs, the shops and streets under them, the
# line and the frame, the precinct, the square, and down into the wound.

func hives() -> Array:
	return [
		{"id": "ruins", "title": "Site Hive", "center": SITE_C, "radius": 30.0, "heart": SITE_HEART, "leg": 3,
			"guard_watch": 22.0, "pods": SITE_PODS, "alarms": SITE_ALARMS, "squads": ["site_gate", "site_roof", "site_patrol", "site_core"],
			"outpost": {"name": "Site Outpost", "at": Vector3(-105, 0, -10)}},
		{"id": "square", "title": "Square Hive", "center": SQUARE + Vector3(0, 0, -2), "radius": 30.0, "heart": SQUARE_HEART, "leg": 5,
			"guard_watch": 22.0, "pods": SQUARE_PODS, "alarms": SQUARE_ALARMS, "squads": ["square_gate", "square_roof", "square_patrol", "square_core"],
			"outpost": {"name": "Square Outpost", "at": Vector3(2, 0, -100)}},
		{"id": "crater", "title": "Crater Hive", "center": CRATER, "radius": 30.0, "heart": CRATER_HEART, "leg": 6,
			"pods": CRATER_PODS, "alarms": CRATER_ALARMS, "squads": ["crater_guard", "crater_lancers", "crater_core"],
			"outpost": {"name": "Crater Outpost", "at": Vector3(104, -9, -28)}},
	]


## Mercer Park, a two-wave holdout on the first roof, and Precinct 14, the
## capstone: three waves through six breaches round the yard.
func holdouts() -> Array:
	return [
		{"id": "park", "title": "Mercer Park", "center": PARK_HOLD, "radius": 18.0, "breaches": 4, "tier": 1, "leg": 1,
			"groups": [[5, ""], [7, "bulwark"]],
			"revealed": true, "outpost": {"name": "Park Outpost", "at": PARK_HOLD + Vector3(0, 0, -6)}},
		{"id": "precinct", "title": "Precinct 14", "center": HOLDOUT, "radius": HOLDOUT_R, "breaches": 6, "tier": 3, "leg": 4,
			"groups": [[6, ""], [7, "lancer"], [9, "bulwark"]],
			"capstone": true, "revealed": true, "outpost": {"name": "Precinct 14", "at": Vector3(-16, 0, 14), "pad": true}},
	]


func uplinks() -> Array:
	return [
		{"id": "west", "title": "West Uplink", "center": UPLINK_W, "revealed": true, "leg": 3,
			"reveals": ["hive.ruins", "nest.depot", "cache.depot", "intel.site", "hive.square", "intel.square"],
			"approaches": [Vector3(-90, 0, 112), Vector3(-138, 11, 48), Vector3(-93, 11, 82.5)],
			"waves": [["stalker", "stalker", "lancer"], ["trooper", "stalker", "lancer"], ["trooper", "trooper", "lancer", "stalker"]]},
		{"id": "east", "title": "East Uplink", "center": UPLINK_E, "revealed": true, "leg": 5,
			"reveals": ["hive.crater", "intel.crater", "pod.street", "intel.precinct"],
			"approaches": [Vector3(29, 0, 105), Vector3(-30, 6.3, 44.2), Vector3(22, 5.5, 74)],
			"waves": [["stalker", "stalker", "lancer"], ["trooper", "stalker", "lancer"], ["trooper", "trooper", "lancer", "stalker"]]},
	]


func sites() -> Array:
	return [
		{"id": "landing", "leg": 1, "kind": "intel", "title": "Landing Zone Recorder", "center": INTEL_LZ, "revealed": true,
			"reveals": ["nest.garage", "cache.garage"], "text": [
				"COMMAND: Meridian, this is Command. You're on the ground in what's left of the city.",
				"COMMAND: Precinct 14 still has the only long-range array for two hundred klicks. Hold it and we can track the Hulk.",
				"COMMAND: Thorn on every rooftop. Their lancers own the high ground here, so take it back a roof at a time.",
				"COMMAND: And watch the streets over the metro. They're hollow. Anything heavy goes straight through."]},
		{"id": "precinct", "leg": 4, "kind": "intel", "title": "Precinct Duty Log", "center": INTEL_PRECINCT, "text": [
			"LT. ABARA: Precinct 14, duty log. We held the yard four nights. The fifth they came up the streets all at once.",
			"LT. ABARA: The array caught it before the power went: a contact in high orbit, kilometres long. Thorn. Alive.",
			"LT. ABARA: It's steering. Every pod that comes down is a seed off that thing. If anyone hears this, it's called the Hulk."]},
		{"id": "site", "leg": 3, "kind": "intel", "title": "Foreman's Recorder", "center": INTEL_SITE, "reveals": ["cache.depot"], "text": [
			"FOREMAN DIAS: Crane cab, day three. They nest in the frame now. Can't get down.",
			"FOREMAN DIAS: The heavy ones won't cross the road by the depot. Ground's hollow, metro under it. They know.",
			"FOREMAN DIAS: Left the depot keys on the roof. Supplies up there, if you can get past what's watching it."]},
		{"id": "square", "leg": 5, "kind": "intel", "title": "Square Recorder", "center": INTEL_SQUARE, "text": [
			"PARAMEDIC LIN: We set up triage in the square. The pod came down east of here and the sky went pink.",
			"PARAMEDIC LIN: Something big passed over at dawn, low enough to block the sun. No engines. It was breathing.",
			"PARAMEDIC LIN: They're carrying people toward the crater. I don't know what for. I'm going after them."]},
		{"id": "crater", "leg": 6, "kind": "intel", "title": "Crater Survey", "center": INTEL_CRATER, "reveals": ["apex.spine"], "text": [
			"DR. OKONJO: Survey of the impact site. The seed drove a root into the Halvorsen tower and it's climbing.",
			"DR. OKONJO: We're calling it the Spine. It's a mast: it's signalling up, to the Hulk, on a cycle. Feeding it a map.",
			"DR. OKONJO: The core's at the top. The tendrils guard each floor. Cut the roots and the core is soft. Kill it and the Hulk goes deaf here."]},
		{"id": "garage", "leg": 2, "kind": "nest", "title": "Garage Lancer Nest", "center": NEST_GARAGE, "squads": ["nest_garage"]},
		{"id": "depot", "leg": 3, "kind": "nest", "title": "Depot Lancer Nest", "center": NEST_DEPOT, "squads": ["nest_depot"]},
		{"id": "street", "leg": 2, "kind": "pod", "title": "Street Seed Pod", "center": POD_STREET, "squads": ["pod_guard"]},
		{"id": "garage", "leg": 2, "kind": "cache", "title": "Garage Roof Cache", "center": CACHE_GARAGE},
		{"id": "depot", "leg": 3, "kind": "cache", "title": "Depot Roof Cache", "center": CACHE_DEPOT},
	]


## The Spine (campaign/bosses/spine.gd) up the Halvorsen tower. Hidden until
## the Crater Survey plays.
func apex() -> Dictionary:
	return {"id": "spine", "title": "The Spine", "center": SPINE, "radius": APEX_R, "boss": "spine", "yaw": 0.0, "leg": 6,
		"unlock": "grapple", "cores": 12, "scenes": {"end": "hulk_falls"}}


func outposts() -> Array:
	return [{"id": "landing", "name": "Landing Zone", "at": LANDING, "pad": true}]


# ---------------------------------------------------------------- world

## Blight pockets, each owned by the hive or site that holds it: the west side
## to the frame, the square and the north, the wound's far end, the roofs and
## the streets under them, and the precinct's middle.
func blight_pockets() -> Array:
	return [
		{"id": "west", "name": "Construction site", "hive": "hive.ruins", "poly": [Vector2(-200, -78), Vector2(-90, -78),
			Vector2(-90, 66), Vector2(-104, 122), Vector2(-200, 122)]},
		{"id": "north", "name": "Meridian Square", "hive": "hive.square", "poly": [Vector2(-200, -200), Vector2(108, -200),
			Vector2(108, -70), Vector2(-90, -70), Vector2(-90, -78), Vector2(-200, -78)]},
		{"id": "east", "name": "Crater", "hive": "hive.crater", "poly": [Vector2(108, -200), Vector2(200, -200),
			Vector2(200, 40), Vector2(84, 40), Vector2(84, -70), Vector2(108, -70)]},
		{"id": "south", "name": "Mercer Park", "hive": "pod.street", "poly": [Vector2(-104, 122), Vector2(-90, 66), Vector2(-4, 66),
			Vector2(44, 46), Vector2(84, 40), Vector2(200, 40), Vector2(200, 200),
			Vector2(23, 200), Vector2(23, 131), Vector2(-23, 131), Vector2(-23, 200), Vector2(-104, 200)]},
		{"id": "centre", "name": "Precinct", "hive": "holdout.precinct", "poly": [Vector2(-90, -70), Vector2(84, -70),
			Vector2(84, 40), Vector2(44, 46), Vector2(-4, 66), Vector2(-90, 66)]},
	]


## Meridian's hazards (campaign/city_hazards.gd).
func weak_floor_list() -> Array:
	var out: Array = []
	for id in weak_floors:
		out.append(weak_floors[id])
	return out


func fires() -> Array:
	return FIRES


## The First Night (campaign/events.gd): on the evacuation roof.
func world_events() -> Dictionary:
	return {"first_night": {"outpost": "landing", "title": "First Night", "center": LANDING}}
