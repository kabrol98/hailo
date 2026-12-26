extends "res://scripts/arena.gd"
## Level: Meridian Block. An evacuated city district on a three-by-three street
## grid. A fortified police precinct holds the centre block. Around it are a
## paved square with a monument and fountain (north), a park (south), a
## construction site with a tower crane (west) and a crater where a Thorn pod
## came down and drove a spike into a tower block (east). A corner building
## north-east of the precinct has collapsed into the street. The Thorn come in
## along the eight streets that run out of the district.

const Impact = preload("res://scripts/environment/impact.gd")
const Cinders = preload("res://scripts/environment/cinders.gd")
const Square = preload("res://scripts/environment/square.gd")
const CivicKit = preload("res://scripts/environment/civic_kit.gd")
const MotorPool = preload("res://scripts/environment/motor_pool.gd")
const Streetworks = preload("res://scripts/environment/streetworks.gd")

## Ground layers: asphalt streets, rubble around craters and collapses, the
## park lawn, and rubble again on the crater walls.
const CITY_GROUND := {
	"hd_layers": {"grass": "asphalt_02", "dirt": "rubble", "mud": "leafy_grass", "rock": "rubble"},
	"hd_params": {"grass_tint": Color(1.0, 1.0, 1.0), "grass_saturation": 0.9, "wet_amount": 0.0,
		"uv_drift": 0.32, "grass_tile": 0.168, "dirt_tile": 0.42, "mud_tile": 0.36, "rock_tile": 0.35, "macro_dirt": 0.12},
	"proc_colors": {"grass": [Color(0.1, 0.1, 0.1), Color(0.25, 0.25, 0.24)],
		"dirt": [Color(0.3, 0.28, 0.25), Color(0.52, 0.5, 0.46)],
		"mud": [Color(0.12, 0.2, 0.07), Color(0.28, 0.36, 0.14)]},
	"proc_params": {"wet_amount": 0.0, "macro_dirt": 0.2},
}

## Street centre lines run along x = ±RC and z = ±RC.
const RC := 22.0
## Road half-width (centre line to curb) and sidewalk width.
const ROAD := 5.0
const WALK := 3.0
## Where the outer city begins behind the north / south / east / west blocks.
const EDGE := 52.0
## How far out the city is built (beyond the play area it's scenery only).
const FAR := 104.0
## Height of the paved slabs (sidewalks, plaza); the terrain under them is
## raised to just below this so they are walked on, not climbed.
const PAVE := 0.17
const FLOOR_Y := 0.14

const PZ := -3.0                         # precinct centre (z)
const PLAZA := Vector3(0, 0, -39.5)
const PARK := Vector3(0, 0, 39.5)
const SITE := Vector3(-39.5, 0, 0)
const CRASH := Vector3(40, 0, 1)
const RUIN := Rect2(30, -46, 16, 16)

var trees := preload("res://scripts/environment/elm.gd").new()
var roads := Streetworks.new()
var lots: Array = []          # [Rect2, height, material, collide]
var solid_rects: Array = []   # everything that hides a neighbour's wall
var slabs: Array = []         # [Rect2, material]
var craters: Array = []       # [Vector2, radius, depth]
var mounds: Array = []        # [Vector2, radius, height]
var batches := {}
var g_h := PackedFloat32Array()
var g_rub := PackedFloat32Array()
var g_lawn := PackedFloat32Array()
var m_cone: CylinderMesh
var m_quad: QuadMesh
var thorn: ShaderMaterial
var facade_mats: Array = []
var fires_left := 3
var fleet := {}
var wheel: ArrayMesh
var seat: ArrayMesh
var paints := [Color("a53624"), Color("dcd8c7"), Color("23436e"), Color("555e64"),
	Color("dba20c"), Color("29262a"), Color("446451")]


func _init() -> void:
	level_seed = 5521
	cover_color = Color(0.33, 0.31, 0.28)   # soot and dust instead of moss
	player_spawn = Vector3(0, 0.5, 9)


## Drop isolated patches smaller than a square metre. The two crates
## west of the precinct otherwise bake a tiny island that traps enemies
## knocked onto them. They should path from the pavement below.
func _nav_mesh(agent: Dictionary) -> NavigationMesh:
	var nm := super(agent)
	nm.region_min_size = 1.0 / nm.cell_size
	return nm


func _layout() -> void:
	_define_ground()
	_terrain()
	_bounds()
	_pavements()
	_markings()
	_city()
	_spawn_markers()
	_precinct()
	_plaza()
	_park()
	_site()
	_crash()
	_ruin()
	_streets()
	_streetlights()
	_barrels()
	_debris()
	_flush_batches()


func _terrain_material() -> Material:
	return roads.asphalt(self, CITY_GROUND)


## Each street crosses three blocks. Meridian overrides this with its
## open segments, omitting the side streets built over in the campaign.
func open_segments() -> Array:
	var segments: Array = []
	for line: float in [-RC, RC]:
		for middle: float in [-RC * 2, 0, RC * 2]:
			segments.append([Vector2(line, middle - RC), Vector2(line, middle + RC)])
			segments.append([Vector2(middle - RC, line), Vector2(middle + RC, line)])
	return segments


func _wreck_fire(fire_pos: Vector3) -> void:
	roads.scorch(fire_pos, 3.48)
	super(fire_pos)


# ---------------------------------------------------------------- materials

func _make_hd_materials() -> void:
	super()
	var c := cover_color
	mats["concrete"] = Shaders.hd_structure_material("concrete_wall_004", 0.33, Color(1.2, 1.19, 1.15), 0.3, 1.0, 0.0, 0.3, 1.0, c)
	mats["stone"] = Shaders.hd_structure_material("concrete_wall_004", 0.4, Color(1.35, 1.3, 1.2), 0.2, 1.0, 0.0, 0.2, 1.0, c)
	mats["brick"] = Shaders.hd_structure_material("brick_wall_001", 0.33, Color(0.9, 0.82, 0.78), 0.15, 1.0, 0.0, 0.55, 1.0, c)
	mats["brick_dark"] = Shaders.hd_structure_material("brick_wall_001", 0.36, Color(0.55, 0.5, 0.48), 0.15, 1.0, 0.0, 0.5, 1.0, c)
	mats["plaster_a"] = Shaders.hd_structure_material("painted_plaster_wall", 0.45, Color(0.88, 0.84, 0.76), 0.15, 1.0, 0.0, 0.6, 1.0, c)
	mats["plaster_b"] = Shaders.hd_structure_material("painted_plaster_wall", 0.45, Color(0.58, 0.62, 0.68), 0.15, 1.0, 0.0, 0.6, 1.0, c)
	mats["plaster_c"] = Shaders.hd_structure_material("painted_plaster_wall", 0.45, Color(0.85, 0.66, 0.46), 0.15, 1.0, 0.0, 0.6, 1.0, c)
	mats["plaster_d"] = Shaders.hd_structure_material("painted_plaster_wall", 0.45, Color(0.74, 0.5, 0.44), 0.15, 1.0, 0.0, 0.6, 1.0, c)
	mats["metal"] = Shaders.hd_structure_material("metal_plate", 0.5, Color(0.85, 0.87, 0.9), 0.15, 1.0, 1.0, 0.3, 1.0, c)
	mats["crate"] = Shaders.hd_structure_material("weathered_planks", 0.9, Color(0.95, 0.85, 0.7), 0.15, 1.0, 0.0, 0.2, 1.0, c)
	mats["corrugated"] = Shaders.hd_structure_material("corrugated_iron_02", 0.5, Color(0.95, 0.96, 1.0), 0.1, 1.0, 1.0, 0.3, 1.0, c)
	mats["hoarding"] = Shaders.hd_structure_material("corrugated_iron_02", 0.5, Color(0.5, 0.62, 0.85), 0.1, 1.0, 0.6, 0.3, 1.0, c)
	mats["shutter"] = Shaders.hd_structure_material("rusty_metal_shutter", 0.42, Color(1.0, 1.0, 1.0), 0.05, 1.0, 1.0, 0.25, 1.0, c)
	mats["rubble"] = Shaders.hd_structure_material("rubble", 0.45, Color(1.0, 0.98, 0.95), 0.1, 1.0, 0.0, 0.15, 1.0, c)


func _make_procedural_materials() -> void:
	super()
	var c := cover_color
	mats["concrete"] = Shaders.structure_material(Color(0.5, 0.5, 0.48), Color(0.64, 0.64, 0.6), 0.3, 0.12, 0.88, 0.0, 0.05, 3.0, c)
	mats["stone"] = Shaders.structure_material(Color(0.58, 0.56, 0.52), Color(0.72, 0.7, 0.66), 0.2, 0.2, 0.9, 0.0, 0.05, 3.0, c)
	mats["brick"] = Shaders.structure_material(Color(0.32, 0.17, 0.13), Color(0.46, 0.27, 0.21), 0.15, 0.4, 0.9, 0.0, 0.1, 5.0, c)
	mats["brick_dark"] = Shaders.structure_material(Color(0.2, 0.13, 0.11), Color(0.32, 0.22, 0.19), 0.15, 0.4, 0.9, 0.0, 0.1, 5.0, c)
	mats["plaster_a"] = Shaders.structure_material(Color(0.56, 0.53, 0.47), Color(0.68, 0.65, 0.58), 0.15, 0.2, 0.9, 0.0, 0.05, 2.0, c)
	mats["plaster_b"] = Shaders.structure_material(Color(0.38, 0.41, 0.45), Color(0.48, 0.51, 0.55), 0.15, 0.2, 0.9, 0.0, 0.05, 2.0, c)
	mats["plaster_c"] = Shaders.structure_material(Color(0.52, 0.41, 0.28), Color(0.64, 0.52, 0.37), 0.15, 0.2, 0.9, 0.0, 0.05, 2.0, c)
	mats["plaster_d"] = Shaders.structure_material(Color(0.48, 0.33, 0.28), Color(0.6, 0.44, 0.38), 0.15, 0.2, 0.9, 0.0, 0.05, 2.0, c)
	mats["metal"] = Shaders.structure_material(Color(0.32, 0.33, 0.34), Color(0.44, 0.45, 0.46), 0.15, 0.4, 0.5, 0.6, 0.1, 2.0, c)
	mats["crate"] = Shaders.structure_material(Color(0.34, 0.27, 0.18), Color(0.48, 0.39, 0.27), 0.15, 0.5, 0.85, 0.0, 0.08, 4.0, c)
	mats["corrugated"] = Shaders.structure_material(Color(0.42, 0.43, 0.44), Color(0.56, 0.57, 0.58), 0.1, 0.5, 0.5, 0.6, 0.1, 6.0, c)
	mats["hoarding"] = Shaders.structure_material(Color(0.2, 0.28, 0.42), Color(0.28, 0.38, 0.55), 0.1, 0.5, 0.6, 0.4, 0.1, 6.0, c)
	mats["shutter"] = Shaders.structure_material(Color(0.3, 0.22, 0.16), Color(0.48, 0.4, 0.32), 0.05, 0.5, 0.6, 0.5, 0.12, 6.0, c)
	mats["rubble"] = Shaders.structure_material(Color(0.36, 0.34, 0.31), Color(0.56, 0.53, 0.49), 0.1, 0.5, 1.0, 0.0, 0.12, 8.0, c)


func _make_materials() -> void:
	m_cone = CylinderMesh.new()
	m_cone.top_radius = 0.0
	m_cone.bottom_radius = 1.0
	m_cone.height = 1.0
	m_cone.radial_segments = 8
	m_quad = QuadMesh.new()
	mats["plume"] = Cinders.plume()
	super()
	var c := cover_color
	facade_mats = [mats.brick, mats.brick, mats.brick_dark, mats.plaster_a, mats.plaster_b, mats.plaster_c, mats.plaster_d, mats.concrete]
	mats["auto"] = MotorPool.coating()
	wheel = MotorPool.new().wheel()
	mats["burnt"] = Shaders.structure_material(Color(0.05, 0.045, 0.04), Color(0.2, 0.13, 0.09), 0.2, 0.6, 0.95, 0.2, 0.15, 6.0, c)
	mats["yellow"] = Shaders.structure_material(Color(0.7, 0.5, 0.05), Color(0.85, 0.65, 0.1), 0.2, 0.3, 0.55, 0.4, 0.06, 2.0, c)
	_std("glass", Color(0.09, 0.15, 0.18), 0.12, 0.5)
	mats["window"] = Shaders.windows()
	_std("hole", Color(0.015, 0.015, 0.015), 1.0)
	_std("pole", Color(0.13, 0.14, 0.14), 0.5, 0.6)
	_std("leaf_city", Color(0.17, 0.25, 0.09), 0.95)
	_std("netting", Color(0.16, 0.3, 0.22), 0.95).cull_mode = BaseMaterial3D.CULL_DISABLED
	_std("blue_band", Color(0.04, 0.09, 0.28), 0.5, 0.2)
	_std("hydrant", Color(0.55, 0.06, 0.04), 0.5, 0.3)
	mats["shop"] = Streetworks.signboard()
	mats["paint"] = Streetworks.paint()
	for kind in ["sidewalk", "plaza", "curb"]:
		mats[kind] = Streetworks.paving(kind)
	var fabric := _std("fabric", Color(1, 1, 1), 0.95)
	fabric.vertex_color_use_as_albedo = true
	fabric.cull_mode = BaseMaterial3D.CULL_DISABLED
	var sign_m := _std("sign", Color(1, 1, 1), 0.6)
	sign_m.vertex_color_use_as_albedo = true
	# night windows: drawn over the glass at dusk and night (atmosphere.gd shows
	# the "lamp_bulb" group only then)
	mats["lit"] = Shaders.windows(Color(1.0, 0.94, 0.8))
	mats["fire_glow"] = Shaders.windows(Color.BLACK, true)
	for k in [["red", Color(3.0, 0.15, 0.08)], ["amber", Color(3.0, 1.6, 0.2)],
			["green", Color(0.2, 2.6, 0.8)], ["blue", Color(0.25, 0.5, 3.5)], ["sodium", Color(3.0, 2.0, 1.0)]]:
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = k[1]
		mats[k[0]] = m
	thorn = Shaders.enemy_skin(Color(0.2, 0.06, 0.1), Color(1.0, 0.25, 0.5), 2.0)
	mats["thorn"] = thorn
	mats["thorn_dim"] = Shaders.enemy_skin(Color(0.12, 0.04, 0.07), Color(1.0, 0.25, 0.5), 0.8)


## Park trees: a little dusty and autumnal next to the jungle's.
func _kit_cfg(cat: String) -> Array:
	var c: Array = KIT_CFG[cat].duplicate()
	match cat:
		"tree":
			c[2] = Color(0.82, 0.78, 0.5)
		"bush", "plant":
			c[2] = Color(0.8, 0.8, 0.56)
		"grass":
			c[2] = Color(0.95, 0.92, 0.65)
	return c


# ---------------------------------------------------------------- batching helpers

## Queue a decoration instance; all instances sharing a mesh and material are
## drawn as one MultiMesh at the end of the build.
func _batch(mesh: Mesh, mat: Material, xf: Transform3D, col := Color(1, 1, 1), shadows := true, group := "") -> void:
	var key := "%d|%d|%s|%s" % [mesh.get_instance_id(), mat.get_instance_id(), shadows, group]
	if not batches.has(key):
		batches[key] = {"mesh": mesh, "mat": mat, "xf": [], "col": [], "shadows": shadows, "group": group}
	batches[key].xf.append(xf)
	batches[key].col.append(col)


func _flush_batches() -> void:
	roads.finish()
	# A single street-wide batch can reach every shadow light. Split only
	# casters, leaving the campaign's larger cells and painted markings alone.
	var caster_cell := maxf(chunk_size, 32.0)
	batch_cell = caster_cell
	trees.flush(self)
	for key in batches:
		var b: Dictionary = batches[key]
		var first := deco.get_child_count()
		var colored: bool = b.mat in [mats.lit, mats.auto, mats.shop] or (
			b.mat is StandardMaterial3D and (b.mat as StandardMaterial3D).vertex_color_use_as_albedo)
		batch_cell = caster_cell if b.shadows else 0.0
		_multimesh(b.mesh, b.mat, b.xf, b.col if colored else [], b.shadows)
		if b.group != "":
			for i in range(first, deco.get_child_count()):
				deco.get_child(i).add_to_group(b.group)
	batch_cell = 0.0
	batches.clear()


## Box transform: `size` in the box's own axes, turned `yaw` about Y.
func _bxf(size: Vector3, pos: Vector3, yaw := 0.0) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(size), pos)


## Box on a wall: `t` along the wall, `n` out of it (both horizontal unit vectors).
func _fxf(size: Vector3, pos: Vector3, t: Vector3, n: Vector3) -> Transform3D:
	return Transform3D(Basis(t * size.x, Vector3.UP * size.y, n * size.z), pos)


## Cylinder (or cone, base at `a`) transform from `a` to `b`.
func _rod_xf(a: Vector3, b: Vector3, r: float) -> Transform3D:
	var y := b - a
	var length := y.length()
	y /= length
	var ref := Vector3.FORWARD if absf(y.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT
	var x := y.cross(ref).normalized()
	var z := x.cross(y)
	return Transform3D(Basis(x * r, y * length, z * r), (a + b) * 0.5)


func _rod(a: Vector3, b: Vector3, r: float, mat: Material, shadows := true) -> void:
	_batch(m_cyl, mat, _rod_xf(a, b, r), Color(1, 1, 1), shadows)


func _emit(mat: Material, pos: Vector3, r: float) -> void:
	_batch(m_sph, mat, Transform3D(Basis.from_scale(Vector3.ONE * r), pos), Color(1, 1, 1), false)


# ---------------------------------------------------------------- ground

func _gi(x: int, z: int) -> int:
	return (z + GRID_HALF) * (GRID_HALF * 2 + 1) + x + GRID_HALF


## Paved areas, craters and rubble mounds are rasterised onto the terrain grid
## up front, so `_raw_height` is a lookup.
func _define_ground() -> void:
	var n := GRID_HALF * 2 + 1
	g_h.resize(n * n)
	g_rub.resize(n * n)
	g_lawn.resize(n * n)
	g_h.fill(0.0)
	g_rub.fill(0.0)
	g_lawn.fill(0.0)
	# centre block: precinct yard; north: plaza; park: a sidewalk ring round
	# the lawn; site and crash block: sidewalks on their street sides
	slabs.append([Rect2(-17, -17, 34, 3), mats.sidewalk])
	slabs.append([Rect2(-17, 14, 34, 3), mats.sidewalk])
	slabs.append([Rect2(-17, -14, 3, 28), mats.sidewalk])
	slabs.append([Rect2(14, -14, 3, 28), mats.sidewalk])
	slabs.append([Rect2(-12.5, -10, 22, 20), mats.plaza])   # the precinct's forecourt
	slabs.append([Rect2(-17, -EDGE, 34, EDGE - 27), mats.plaza])
	slabs.append([Rect2(-17, 27, 34, 3), mats.sidewalk])
	slabs.append([Rect2(-17, 30, 3, EDGE - 30), mats.sidewalk])
	slabs.append([Rect2(14, 30, 3, EDGE - 30), mats.sidewalk])
	slabs.append([Rect2(-30, -17, 3, 34), mats.sidewalk])          # site, street side
	slabs.append([Rect2(-EDGE, -17, EDGE - 30, 3), mats.sidewalk])
	slabs.append([Rect2(-EDGE, 14, EDGE - 30, 3), mats.sidewalk])
	slabs.append([Rect2(27, -17, 3, 34), mats.sidewalk])           # crash block
	slabs.append([Rect2(30, -17, EDGE - 30, 3), mats.sidewalk])
	slabs.append([Rect2(30, 14, EDGE - 30, 3), mats.sidewalk])
	# along the outer city's street fronts, out to the horizon
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			# corner blocks (the north-east one has collapsed into the street)
			var x0 := RC + ROAD
			var ruin: bool = sx > 0 and sz < 0
			var zs := 46.0 if ruin else 27.0
			slabs.append([_rect_signed(sx, sz, x0, x0 + WALK, zs, FAR), mats.sidewalk])
			slabs.append([_rect_signed(sx, sz, (46.0 if ruin else x0 + WALK), FAR, x0, x0 + WALK), mats.sidewalk])
		# side blocks beyond the landmark blocks
		slabs.append([_rect_signed(sx, 1.0, 14, 17, EDGE, FAR), mats.sidewalk])
		slabs.append([_rect_signed(sx, -1.0, 14, 17, EDGE, FAR), mats.sidewalk])
		slabs.append([_rect_signed(1.0, sx, EDGE, FAR, 14, 17), mats.sidewalk])
		slabs.append([_rect_signed(-1.0, sx, EDGE, FAR, 14, 17), mats.sidewalk])
	for sl in slabs:
		var r: Rect2 = sl[0]
		for z in range(int(ceil(r.position.y)), int(floor(r.end.y)) + 1):
			for x in range(int(ceil(r.position.x)), int(floor(r.end.x)) + 1):
				if absi(x) > GRID_HALF or absi(z) > GRID_HALF:
					continue
				var d := minf(minf(x - r.position.x, r.end.x - x), minf(z - r.position.y, r.end.y - z))
				var i := _gi(x, z)
				g_h[i] = maxf(g_h[i], FLOOR_Y * clampf(d, 0.0, 1.0))
	# bomb craters in the roads, the pod's crater, and rubble where buildings fell
	craters = [[Vector2(RC, 6), 3.0, 0.7], [Vector2(-6, RC), 3.0, 0.6], [Vector2(-RC, -36), 3.2, 0.75],
		[Vector2(41, RC), 3.0, 0.65], [Vector2(CRASH.x, CRASH.z), 6.5, 1.7]]
	mounds = [[Vector2(38, -38), 8.5, 2.4], [Vector2(33, -29), 3.5, 0.8], [Vector2(-43, 10), 2.6, 1.1],
		[Vector2(51, -5), 3.5, 1.3], [Vector2(-RC - 1, 50), 2.5, 0.7]]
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
	# park lawn, cut by two crossing paths
	for z in range(30, int(EDGE) + 1):
		for x in range(-14, 15):
			var p := Vector2(x, z)
			var path := minf(absf(x), absf(z - PARK.z))
			path = minf(path, absf(p.distance_to(Vector2(PARK.x, PARK.z)) - 7.5))
			g_lawn[_gi(x, z)] = smoothstep(1.0, 2.2, path)
	# grit and debris in the construction site
	for z in range(-14, 15):
		for x in range(-50, -29):
			var i := _gi(x, z)
			g_rub[i] = maxf(g_rub[i], 0.55 + mn.get_noise_2d(x * 0.5, z * 0.5) * 0.4)
	# spawn points: the ends of the streets leaving the district
	for p in [Vector3(RC, 0, -57), Vector3(-RC, 0, -57), Vector3(RC, 0, 57), Vector3(-RC, 0, 57),
			Vector3(57, 0, RC), Vector3(57, 0, -RC), Vector3(-57, 0, RC), Vector3(-57, 0, -RC)]:
		spawn_points.append(p)


## Rect from distances `a0..a1` along x and `b0..b1` along z, mirrored by sign.
func _rect_signed(sx: float, sz: float, a0: float, a1: float, b0: float, b1: float) -> Rect2:
	var xa := sx * a0
	var xb := sx * a1
	var za := sz * b0
	var zb := sz * b1
	return Rect2(minf(xa, xb), minf(za, zb), absf(xb - xa), absf(zb - za))


func _raw_height(x: float, z: float) -> Array:
	var i := _gi(int(x), int(z))
	return [g_h[i], g_rub[i], g_lawn[i]]


## The paved slabs over the raised ground, with a concrete curb on each edge.
func _on_weak(_p: Vector2, _margin: float) -> bool:
	return false  # Only the Meridian campaign has collapsible floors.


func _pavements() -> void:
	roads.drains(self)
	for sl in slabs:
		var r: Rect2 = sl[0]
		if r.size.x < 0.5 or r.size.y < 0.5:
			continue
		var ctr := r.get_center()
		_batch(m_box, sl[1], _bxf(Vector3(r.size.x, PAVE, r.size.y), Vector3(ctr.x, PAVE * 0.5, ctr.y)))
		var cw := 0.22
		for e in [[Vector2(r.size.x, cw), Vector2(ctr.x, r.position.y + cw * 0.5)], [Vector2(r.size.x, cw), Vector2(ctr.x, r.end.y - cw * 0.5)],
				[Vector2(cw, r.size.y), Vector2(r.position.x + cw * 0.5, ctr.y)], [Vector2(cw, r.size.y), Vector2(r.end.x - cw * 0.5, ctr.y)]]:
			var sz: Vector2 = e[0]
			var p: Vector2 = e[1]
			_batch(m_box, mats.curb, _bxf(Vector3(sz.x, PAVE + 0.02, sz.y), Vector3(p.x, (PAVE + 0.02) * 0.5, p.y)), Color(1, 1, 1), false)


## Lane dashes, crossings and stop lines (worn paint).
func _markings() -> void:
	for axis in [0, 1]:
		for s in [-1.0, 1.0]:
			var t := -FAR
			while t < FAR:
				t += 6.0
				if absf(absf(t) - RC) < 9.0:
					continue
				var p := Vector3(s * RC, 0.0, t) if axis == 0 else Vector3(t, 0.0, s * RC)
				if absf(height_at(p.x, p.z)) > 0.01:
					continue
				p.y = 0.012
				var yaw := 0.0 if axis == 0 else PI / 2
				_batch(m_box, mats.paint, _bxf(Vector3(0.16, 0.02, 3.0), p, yaw), Color(1, 1, 1), false)
	# zebra crossings and stop lines at the four inner junctions
	for jx in [-RC, RC]:
		for jz in [-RC, RC]:
			for d in [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]:
				var side := Vector3(-d.z, 0, d.x)
				var base: Vector3 = Vector3(jx, 0.012, jz) + d * 7.6
				for k in 9:
					var p: Vector3 = base + side * (-4.0 + k * 1.0)
					if absf(height_at(p.x, p.z)) > 0.01:
						continue
					_batch(m_box, mats.paint, _bxf(Vector3(0.5, 0.02, 2.6), p, atan2(d.x, d.z)), Color(1, 1, 1), false)
				var sp: Vector3 = Vector3(jx, 0.012, jz) + d * 9.6 + side * 2.4
				_batch(m_box, mats.paint, _bxf(Vector3(4.6, 0.02, 0.35), sp, atan2(d.x, d.z)), Color(1, 1, 1), false)


# ---------------------------------------------------------------- the city around

func _city() -> void:
	var regions: Array = []
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			regions.append([_rect_signed(sx, sz, RC + ROAD + WALK, FAR, RC + ROAD + WALK, FAR), sx, sz, true])
		regions.append([_rect_signed(1.0, sx, -14, 14, EDGE, FAR).abs(), 0.0, sx, false])
		regions.append([_rect_signed(sx, 1.0, EDGE, FAR, -14, 14).abs(), sx, 0.0, false])
	solid_rects.append(RUIN)
	var new_lots: Array = []
	for reg in regions:
		var r: Rect2 = reg[0]
		var xs := _cuts(r.position.x, r.end.x, reg[1], reg[3])
		var zs := _cuts(r.position.y, r.end.y, reg[2], reg[3])
		for i in xs.size() - 1:
			for k in zs.size() - 1:
				var lot := Rect2(xs[i], zs[k], xs[i + 1] - xs[i], zs[k + 1] - zs[k])
				if lot.intersects(RUIN):
					continue
				new_lots.append(lot)
				solid_rects.append(lot)
	for lot in new_lots:
		var near: bool = (lot as Rect2).intersects(Rect2(-61, -61, 122, 122))
		var d := maxf(absf(lot.get_center().x), absf(lot.get_center().y))
		var h := rng.randf_range(12.0, 26.0) if d < 70.0 else rng.randf_range(18.0, 46.0)
		if lot.has_point(Vector2(EDGE + 1.0, -3.0)):
			h = maxf(h, 21.0)   # the tower the pod's spine went into
		_building(lot, h, facade_mats[rng.randi() % facade_mats.size()], near)


## Cut points from `a` to `b`. Lots start at the end nearest the centre; the
## corner blocks' first lot is always 16 m so the collapsed one fits.
func _cuts(a: float, b: float, sgn: float, corner: bool) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	if sgn < 0.0:
		# build from b down to a
		var v := b
		out.append(v)
		var first := true
		while v - a > 0.5:
			var w := 16.0 if (first and corner) else rng.randf_range(10.0, 17.0)
			first = false
			v = maxf(v - w, a)
			if v - a < 7.0:
				v = a
			out.append(v)
		out.reverse()
		return out
	var u := a
	out.append(u)
	var first2 := true
	while b - u > 0.5:
		var w2 := 16.0 if (first2 and corner and sgn > 0.0) else rng.randf_range(10.0, 17.0)
		first2 = false
		u = minf(u + w2, b)
		if b - u < 7.0:
			u = b
		out.append(u)
	return out


func _covered(p: Vector2) -> bool:
	for r in solid_rects:
		if (r as Rect2).has_point(p):
			return true
	return false


## One city building: a box with a parapet, cornices, a window grid and shop
## fronts on the walls that face a street; some get a setback top, a fire
## escape or a burning floor.
func _building(r: Rect2, h: float, mat: Material, collide: bool) -> void:
	var ctr := r.get_center()
	var size := Vector3(r.size.x, h, r.size.y)
	var pos := Vector3(ctr.x, h * 0.5 - 0.3, ctr.y)
	if collide:
		_box(size + Vector3(0, 0.6, 0), pos, mat)
	else:
		_batch(m_box, mat, _bxf(size + Vector3(0, 0.6, 0), pos))
	var top := h
	var near := _near_lot(ctr)
	# parapet and coping
	var pt := 0.3
	for e in [[Vector3(r.size.x, 0.9, pt), Vector3(ctr.x, top + 0.45, r.position.y + pt * 0.5)], [Vector3(r.size.x, 0.9, pt), Vector3(ctr.x, top + 0.45, r.end.y - pt * 0.5)],
			[Vector3(pt, 0.9, r.size.y), Vector3(r.position.x + pt * 0.5, top + 0.45, ctr.y)], [Vector3(pt, 0.9, r.size.y), Vector3(r.end.x - pt * 0.5, top + 0.45, ctr.y)]]:
		_batch(m_box, mat, _bxf(e[0], e[1]))
	_batch(m_box, mats.concrete, _bxf(Vector3(r.size.x + 0.5, 0.3, r.size.y + 0.5), Vector3(ctr.x, top + 0.1, ctr.y)))
	# a setback storey or plant room on the taller ones
	if h > 22.0 and rng.randf() < 0.55 and r.size.x > 9.0 and r.size.y > 9.0:
		var inset := rng.randf_range(1.8, 3.0)
		var sh := rng.randf_range(3.5, 9.0)
		_batch(m_box, mat if rng.randf() < 0.6 else mats.concrete, _bxf(Vector3(r.size.x - inset * 2, sh, r.size.y - inset * 2), Vector3(ctr.x, top + sh * 0.5, ctr.y)))
		_batch(m_box, mats.concrete, _bxf(Vector3(r.size.x - inset * 2 + 0.4, 0.25, r.size.y - inset * 2 + 0.4), Vector3(ctr.x, top + sh, ctr.y)))
	# roof clutter
	if near:
		for i in rng.randi_range(1, 3):
			var rp := Vector3(rng.randf_range(r.position.x + 2, r.end.x - 2), top, rng.randf_range(r.position.y + 2, r.end.y - 2))
			_batch(m_box, mats.metal_dark, _bxf(Vector3(rng.randf_range(1.2, 2.4), 1.1, rng.randf_range(1.0, 2.0)), rp + Vector3.UP * 0.55, rng.randf() * 0.3))
		if rng.randf() < 0.3:
			_water_tower(Vector3(rng.randf_range(r.position.x + 3, r.end.x - 3), top, rng.randf_range(r.position.y + 3, r.end.y - 3)))
		if rng.randf() < 0.3:
			var ap := Vector3(rng.randf_range(r.position.x + 1, r.end.x - 1), top, rng.randf_range(r.position.y + 1, r.end.y - 1))
			_rod(ap, ap + Vector3.UP * rng.randf_range(4.0, 8.0), 0.05, mats.pole, false)
	var style := {
		"lit": rng.randf_range(0.05, 0.4) if rng.randf() < 0.8 else 0.0,
		"broken": rng.randf_range(0.02, 0.2),
		"ribbon": (mat == mats.concrete or mat == mats.plaster_b) and rng.randf() < 0.6,
		"ww": rng.randf_range(1.1, 1.6), "wh": rng.randf_range(1.5, 2.1), "pitch": rng.randf_range(2.6, 3.5),
		"escape": near and rng.randf() < 0.3,
		"burning": near and fires_left > 0 and rng.randf() < 0.25 and collide,
	}
	var shops := rng.randf() < 0.85
	for f in [[Vector3(1, 0, 0), r.end.x, r.size.y, ctr.y], [Vector3(-1, 0, 0), r.position.x, r.size.y, ctr.y],
			[Vector3(0, 0, 1), r.end.y, r.size.x, ctr.x], [Vector3(0, 0, -1), r.position.y, r.size.x, ctr.x]]:
		var n: Vector3 = f[0]
		var plane: float = f[1]
		var length: float = f[2]
		var mid: float = f[3]
		var fc := Vector3(plane, 0, mid) if n.x != 0.0 else Vector3(mid, 0, plane)
		if _covered(Vector2(fc.x, fc.z) + Vector2(n.x, n.z) * 1.0):
			continue
		# far walls facing away from the district are never seen
		if _unseen_wall(fc, n):
			continue
		_facade(fc, n, length, h, style, shops and near)
		style.escape = false


## A lot close enough to the play area for roof clutter, shop fronts, fire
## escapes and burning floors.
func _near_lot(ctr: Vector2) -> bool:
	return maxf(absf(ctr.x), absf(ctr.y)) < 80.0


## A wall the player never sees (`fc` its centre at ground level, `n` its
## outward normal): far out and facing away from the district.
func _unseen_wall(fc: Vector3, n: Vector3) -> bool:
	return Vector2(fc.x, fc.z).dot(Vector2(n.x, n.z)) > 90.0


## Windows (glass, broken, boarded, lit at night) and shop fronts on one wall.
## `fc` is the wall's centre at ground level, `n` its outward normal.
func _facade(fc: Vector3, n: Vector3, length: float, h: float, style: Dictionary, shops: bool) -> void:
	var t := Vector3.UP.cross(n)
	var gf := 4.4
	var fh := 3.3
	var floors := int((h - gf - 0.6) / fh)
	var lit_p: float = style.lit
	var broken_p: float = style.broken
	var ww: float = style.ww
	var wh: float = style.wh
	# string course over the shop floor and a cornice under the parapet
	_batch(m_box, mats.concrete, _fxf(Vector3(length + 0.2, 0.3, 0.3), fc + Vector3.UP * (gf - 0.1) + n * 0.15, t, n))
	_batch(m_box, mats.concrete, _fxf(Vector3(length + 0.4, 0.45, 0.45), fc + Vector3.UP * (h - 0.35) + n * 0.22, t, n))
	# one burning floor, smoke pouring out of it
	var fire_f := -1
	var fire_c := -1
	if style.burning and floors >= 2 and fc.dot(n) < 0.0:
		style.burning = false
		fires_left -= 1
		fire_f = rng.randi_range(1, mini(floors - 1, 3))
	if style.ribbon:
		for f in floors:
			var y := gf + fh * f + 1.5
			var c := fc + Vector3.UP * y
			_batch(m_box, mats.window, _fxf(Vector3(length - 1.2, 1.55, 0.04), c + n * 0.02, t, n), Color(1, 1, 1), false)
			var segs := int((length - 1.2) / 1.5)
			for k in segs + 1:
				var u := -(length - 1.2) * 0.5 + k * (length - 1.2) / segs
				_batch(m_box, mats.metal_dark, _fxf(Vector3(0.08, 1.55, 0.08), c + t * u + n * 0.05, t, n), Color(1, 1, 1), false)
			_batch(m_box, mats.metal_dark, _fxf(Vector3(length - 1.0, 0.1, 0.12), c + Vector3.DOWN * 0.8 + n * 0.06, t, n), Color(1, 1, 1), false)
			for k in segs:
				var u := -(length - 1.2) * 0.5 + (k + 0.5) * (length - 1.2) / segs
				var roll := rng.randf()
				if f == fire_f and absf(u) < 3.0:
					_batch(m_box, mats.fire_glow, _fxf(Vector3((length - 1.2) / segs - 0.1, 1.45, 0.02), c + t * u + n * 0.04, t, n), Color(1, 1, 1), false)
				elif roll < broken_p:
					_batch(m_box, mats.hole, _fxf(Vector3((length - 1.2) / segs - 0.1, 1.45, 0.02), c + t * u + n * 0.035, t, n), Color(1, 1, 1), false)
				elif roll < broken_p + lit_p:
					_batch(m_box, mats.lit, _fxf(Vector3((length - 1.2) / segs - 0.1, 1.45, 0.02), c + t * u + n * 0.04, t, n), _window_color(), false, "lamp_bulb")
			if f == fire_f:
				_soot(c,n,5.116,1.45)
				_burn(c, n, t)
	else:
		var cols := maxi(1, int((length - 2.0) / float(style.pitch)))
		var step := (length - 2.0) / cols
		fire_c = rng.randi_range(0, cols - 1)
		for i in cols:
			var u := -length * 0.5 + 1.0 + step * (i + 0.5)
			var base := fc + t * u
			for f in floors:
				var y := gf + fh * f + 1.45
				var p := base + Vector3.UP * y
				var roll := rng.randf()
				var on_fire := f == fire_f and absi(i - fire_c) <= 1
				if on_fire:
					_batch(m_box, mats.fire_glow, _fxf(Vector3(ww, wh, 0.04), p + n * 0.02, t, n), Color(1, 1, 1), false)
					_soot(p, n, ww, wh)
				elif roll < broken_p:
					_batch(m_box, mats.hole, _fxf(Vector3(ww, wh, 0.04), p + n * 0.02, t, n), Color(1, 1, 1), false)
				elif roll < broken_p + 0.04:
					_batch(m_box, mats.wood, _fxf(Vector3(ww + 0.05, wh + 0.05, 0.05), p + n * 0.03, t, n), Color(1, 1, 1), false)
				else:
					_batch(m_box, mats.window, _fxf(Vector3(ww, wh, 0.04), p + n * 0.02, t, n), Color(1, 1, 1), false)
					if rng.randf() < lit_p:
						_batch(m_box, mats.lit, _fxf(Vector3(ww - 0.06, wh - 0.06, 0.02), p + n * 0.045, t, n), _window_color(), false, "lamp_bulb")
				_batch(m_box, mats.concrete, _fxf(Vector3(ww + 0.4, 0.14, 0.24), p + Vector3.DOWN * (wh * 0.5 + 0.07) + n * 0.08, t, n), Color(1, 1, 1), false)
				_batch(m_box, mats.concrete, _fxf(Vector3(ww + 0.3, 0.2, 0.16), p + Vector3.UP * (wh * 0.5 + 0.1) + n * 0.06, t, n), Color(1, 1, 1), false)
				if on_fire and i == fire_c:
					_burn(p, n, t)
		# fire escape zig-zagging down between two window columns
		if style.escape and cols >= 3 and floors >= 2:
			var u0 := -length * 0.5 + 1.0 + step * (cols / 2)
			for f in floors:
				var py := gf + fh * f + 0.0
				var pc := fc + t * u0 + Vector3.UP * py + n * 0.7
				_batch(m_box, mats.metal_dark, _fxf(Vector3(step + 1.2, 0.08, 1.3), pc, t, n))
				_rod(pc + n * 0.62 - t * (step * 0.5 + 0.6), pc + n * 0.62 + t * (step * 0.5 + 0.6), 0.025, mats.metal_dark, false)
				_rod(pc + n * 0.62 + Vector3.UP * 0.95 - t * (step * 0.5 + 0.6), pc + n * 0.62 + Vector3.UP * 0.95 + t * (step * 0.5 + 0.6), 0.025, mats.metal_dark, false)
				for k in 4:
					var rp := pc + n * 0.62 + t * (-(step * 0.5 + 0.6) + k * (step + 1.2) / 3.0)
					_rod(rp, rp + Vector3.UP * 0.95, 0.02, mats.metal_dark, false)
				if f > 0:
					var sgn := 1.0 if f % 2 == 0 else -1.0
					_rod(pc + n * 0.3 + t * sgn * step * 0.45, pc + n * 0.3 - t * sgn * step * 0.45 + Vector3.DOWN * fh, 0.04, mats.metal_dark)
	if not shops:
		return
	# ground floor: shop windows and rusty shutters under a sign band
	var sc: Color = [Color(0.5, 0.1, 0.08), Color(0.1, 0.2, 0.35), Color(0.12, 0.28, 0.16), Color(0.55, 0.45, 0.12), Color(0.2, 0.2, 0.22), Color(0.6, 0.6, 0.58)][rng.randi() % 6]
	var street_facing := _street_front(fc,n)
	if street_facing:
		# Hash only the address. Rebuilding a neighbouring block cannot
		# move the pipe or repaint this shop's lettering.
		var address := hash(Vector3i((fc + n*0.5)*8.0))
		sc.a = float(address % 16)/15.0
		_batch(m_box, mats.shop, _fxf(Vector3(length - 0.8, 0.75, 0.14), fc + Vector3.UP * 3.65 + n * 0.07, t, n), sc)
		if length > 6.0:
			_downpipe(fc + t * (length*0.5 - 0.453)*(1 if address%2 else -1),n,t,h,address)
	var awning := rng.randf() < 0.45
	var ac: Color = [Color(0.55, 0.1, 0.08), Color(0.12, 0.3, 0.2), Color(0.2, 0.25, 0.45), Color(0.65, 0.55, 0.3)][rng.randi() % 4]
	var shop_cols := maxi(1, int((length - 1.0) / 3.4))
	var sstep := (length - 1.0) / shop_cols
	for i in shop_cols:
		var u := -length * 0.5 + 0.5 + sstep * (i + 0.5)
		var p := fc + t * u
		# Retain all the lot's draws, including shops where the
		# campaign sets a bespoke interior against the same wall.
		var shutter := rng.randf() < 0.45
		var broken := not shutter and rng.randf() < 0.3
		if not street_facing:
			continue
		if shutter:
			_batch(m_box, mats.shutter, _fxf(Vector3(sstep - 0.6, 2.9, 0.1), p + Vector3.UP * 1.6 + n * 0.05, t, n))
		else:
			var gm: Material = mats.hole if broken else mats.window
			_batch(m_box, gm, _fxf(Vector3(sstep - 0.7, 2.5, 0.04), p + Vector3.UP * 1.65 + n * 0.02, t, n), Color(1, 1, 1), false)
			_batch(m_box, mats.metal_dark, _fxf(Vector3(sstep - 0.5, 0.12, 0.12), p + Vector3.UP * 2.95 + n * 0.06, t, n), Color(1, 1, 1), false)
			if awning:
				var ab := Basis(t, Vector3.UP, n) * Basis(Vector3.RIGHT, 0.35)
				_batch(m_box, mats.fabric, Transform3D(ab * Basis.from_scale(Vector3(sstep - 0.4, 0.04, 1.5)), p + Vector3.UP * 3.0 + n * 0.75), ac)
	if not street_facing:
		return
	# a pillar between each shop
	for i in shop_cols + 1:
		var u := -length * 0.5 + 0.5 + sstep * i
		_batch(m_box, mats.concrete, _fxf(Vector3(0.45, 3.3, 0.18), fc + t * u + Vector3.UP * 1.65 + n * 0.09, t, n), Color(1, 1, 1), false)


func _downpipe(corner: Vector3, n: Vector3, t: Vector3, h: float, address: int) -> void:
	var mat: Material = mats.pole if address%5 < 3 else mats.metal_dark
	var p := corner + n*0.276
	var top := p+Vector3.UP*(h-0.332)
	_rod(p+Vector3.UP*0.317,top,0.077,mat,false)
	_rod(p+Vector3.UP*0.171,p+Vector3.UP*1.092,0.122,mats.metal_dark,false)
	_batch(m_box,mat,_fxf(Vector3(0.273,0.387,0.257),top+Vector3.DOWN*0.361,t,n),Color.WHITE,false)
	for i in range(1,ceili(h),4):
		_batch(m_box,mat,_fxf(Vector3(0.202,0.071,0.366),corner+Vector3.UP*i+n*0.186,t,n),Color.WHITE,false)


func _street_front(_fc: Vector3, _normal: Vector3) -> bool:
	return true


func _window_color() -> Color:
	var c: Color = [Color(1.0, 0.7, 0.4), Color(1.0, 0.8, 0.52), Color(0.65, 0.75, 1.0), Color(1.0, 0.6, 0.32), Color(1.0, 0.75, 0.45)][rng.randi() % 5]
	return c * rng.randf_range(0.45, 1.0)


## Scorch a tapering plume into the wall above a burning window.
func _soot(p: Vector3, normal: Vector3, w: float, h: float) -> void:
	var xf := _fxf(Vector3(w*1.673, h*2.86, 1.0), p+Vector3.UP*h*1.52 + normal*0.024, Vector3.UP.cross(normal), normal)
	_batch(m_quad,mats.plume,xf,Color.WHITE,false)


func _burn(p: Vector3, n: Vector3, _t: Vector3) -> void:
	_wreck_fire(p + n * 0.8 + Vector3.DOWN * 0.4)


func _water_tower(p: Vector3) -> void:
	for k in 4:
		var a := TAU * k / 4.0 + 0.4
		_rod(p + Vector3(sin(a), 0, cos(a)) * 1.3, p + Vector3(sin(a), 0, cos(a)) * 1.2 + Vector3.UP * 3.0, 0.08, mats.pole)
	_batch(m_cyl, mats.wood, Transform3D(Basis.from_scale(Vector3(1.6, 3.0, 1.6)), p + Vector3.UP * 4.5))
	_batch(m_cone, mats.metal_dark, Transform3D(Basis.from_scale(Vector3(1.75, 1.0, 1.75)), p + Vector3.UP * 6.5))


# ---------------------------------------------------------------- spawn points

## Each street out of the district: a burst police line and Thorn spines
## grown up the corner buildings, glowing.
func _spawn_markers() -> void:
	for p in spawn_points:
		_occupy(Vector2(p.x, p.z), Vector2(5, 5))
		var inward: Vector3 = -Vector3(signf(p.x) if absf(p.x) > 40 else 0.0, 0, signf(p.z) if absf(p.z) > 40 else 0.0)
		var side := Vector3(-inward.z, 0, inward.x)
		for s in [-1.0, 1.0]:
			var base: Vector3 = p + side * s * 7.2 + inward * 1.0
			base.y = height_at(base.x, base.z)
			for k in 4:
				var off: Vector3 = side * s * (-k * 0.35) - inward * (k * 0.9 - 0.6)
				var hgt := 4.5 - k * 0.9 + rng.randf_range(-0.4, 0.4)
				_deco_mesh(m_cone, thorn, base + off + Vector3.UP * hgt * 0.45, Vector3(0.32, hgt, 0.32),
					Vector3(rng.randf_range(-0.2, 0.2), 0, -s * rng.randf_range(0.15, 0.35)), null, false)
			# vines up the corner of the building
			for k in 3:
				var a: Vector3 = base + side * s * 0.6 + Vector3.UP * (2.0 + k * 3.0) - inward * rng.randf_range(-1.0, 2.0)
				_deco_mesh(m_cone, mats.thorn_dim, a, Vector3(0.18, 3.5, 0.18), Vector3(rng.randf_range(-0.6, 0.6), 0, rng.randf_range(-0.6, 0.6)), null, false)
		# glowing creep across the road
		for k in 10:
			var cp: Vector3 = p + side * rng.randf_range(-6.0, 6.0) + inward * rng.randf_range(-3.0, 4.0)
			cp.y = height_at(cp.x, cp.z) + 0.03
			_batch(m_box, mats.thorn_dim, _bxf(Vector3(rng.randf_range(0.15, 0.3), 0.05, rng.randf_range(1.5, 4.0)), cp, rng.randf() * TAU), Color(1, 1, 1), false)
		# the police line they broke through: barriers knocked aside
		for k in 3:
			var bp: Vector3 = p + inward * 5.0 + side * (-5.0 + k * 5.0 + rng.randf_range(-0.8, 0.8))
			bp.y = height_at(bp.x, bp.z)
			_sawhorse(bp, atan2(side.x, side.z) + rng.randf_range(-0.8, 0.8), rng.randf() < 0.6)
		_glow(p + inward * 2.0 + Vector3.UP * 1.2, Color(1.0, 0.3, 0.55), 1.6, 9.0)


## A light with no visible bulb (dimmed by day like the lamps).
func _glow(pos: Vector3, color: Color, energy: float, range_m: float, can_shadow := false) -> void:
	var l := OmniLight3D.new()
	l.light_color = color
	l.light_energy = energy
	l.omni_range = range_m
	l.position = pos
	l.add_to_group("lamp")
	l.set_meta("base_energy", energy)
	l.set_meta("can_shadow", can_shadow)
	deco.add_child(l)


## Striped police barrier on trestles; knocked over it lies on its side.
func _sawhorse(p: Vector3, yaw: float, fallen: bool) -> void:
	var b := Basis(Vector3.UP, yaw)
	if fallen:
		b = b * Basis(Vector3.RIGHT, PI / 2 - 0.1)
		p += Vector3.UP * 0.1
	for k in 3:
		var col := Color(0.85, 0.85, 0.8) if k % 2 == 0 else Color(0.75, 0.15, 0.1)
		_batch(m_box, mats.sign, Transform3D(b * Basis.from_scale(Vector3(0.8, 0.2, 0.05)), p + b * Vector3(-0.8 + k * 0.8, 1.0, 0)), col)
	for s in [-1.0, 1.0]:
		_batch(m_box, mats.metal_dark, Transform3D(b * Basis.from_scale(Vector3(0.06, 1.0, 0.5)), p + b * Vector3(s * 1.0, 0.5, 0)), Color(1, 1, 1), false)


# ---------------------------------------------------------------- precinct

func _precinct() -> void:
	var c: Material = mats.concrete
	var y0 := FLOOR_Y
	var h := 4.0
	var t := 0.5
	var hx := 9.0
	var hz := 6.0
	var z0 := PZ - hz
	var z1 := PZ + hz
	_occupy(Vector2(-1.5, PZ), Vector2(12, 8))
	# ground floor: back and west walls solid, a 3 m front door and a 2.4 m east
	# door, narrower than DOOR_W: only the smaller enemies path through them
	var b := {"z": PZ, "hx": hx, "hz": hz, "y0": y0, "h": h, "t": t, "mat": c, "door": 3.0, "west_door": 0.0, "east_door": 2.4, "header": 1.0}
	var top := _shell(b)
	var trim := CivicKit.new()
	trim.watch_room(top,z1)
	var dispatch := Vector3(-5.4, y0, PZ + 3.6)
	var counter := Vector3(3.2, y0, PZ - 0.4)
	trim.station(deco, b.merged({"dispatch": dispatch, "counter": counter}), "city")
	_box(Vector3(hx * 2, 0.02, hz * 2), Vector3(0, PAVE + 0.012, PZ), CivicKit.duty_floor("city"), Vector3.ZERO, false)
	var ex := hx + 0.45
	# blue police band and the name over the door
	for s in [-1.0, 1.0]:
		_box(Vector3(hx * 2 + t + 0.06, 0.35, 0.05), Vector3(0, y0 + h - 0.12, PZ + s * (hz + t * 0.5 + 0.03)), mats.blue_band, Vector3.ZERO, false)
	# barred windows on the street walls
	for s in [-1.0, 1.0]:
		for k in 2:
			var wx: float = s * (3.6 + k * 3.0)
			_window_bars(Vector3(wx, y0 + 2.1, z1 + t * 0.5), Vector3(0, 0, 1))
		_window_bars(Vector3(hx + t * 0.5, y0 + 2.1, PZ + s * 3.8), Vector3(1, 0, 0))
	# lower roof parapets (gap on the west side where the stair tower lands)
	_box(Vector3(hx + 1.0 + 0.45, 0.9, 0.35), Vector3((-ex + 1.0) / 2, top + 0.45, z1 + 0.2), c)
	_box(Vector3(hx + 1.0 + 0.45, 0.9, 0.35), Vector3((-ex + 1.0) / 2, top + 0.45, z0 - 0.2), c)
	var land0 := PZ - 2.5
	var land1 := PZ + 1.5
	_box(Vector3(0.35, 0.9, land0 - (z0 - 0.4)), Vector3(-ex, top + 0.45, (land0 + z0 - 0.4) / 2), c)
	_box(Vector3(0.35, 0.9, z1 + 0.4 - land1), Vector3(-ex, top + 0.45, (land1 + z1 + 0.4) / 2), c)
	# stair tower + ramp up the west side from the yard
	_box(Vector3(2.8, top - y0, land1 - land0), Vector3(-hx - 0.25 - 1.4, y0 + (top - y0) / 2, (land0 + land1) / 2), c)
	_ramp(Vector3(-hx - 1.65, y0, land1 + 10.5), Vector3(0, 0, -1), 10.5, top - y0, 2.6, mats.metal)
	for k in 6:
		var rz := land1 + 10.5 - k * 2.0
		var ry := y0 + (top - y0) * (k * 2.0) / 10.5
		_rod(Vector3(-hx - 3.0, ry, rz), Vector3(-hx - 3.0, ry + 1.05, rz), 0.04, mats.pole, false)
	_rod(Vector3(-hx - 3.0, y0 + 1.05, land1 + 10.5), Vector3(-hx - 3.0, top + 1.05, land1), 0.04, mats.pole, false)
	_occupy(Vector2(-hx - 1.6, PZ + 5), Vector2(2.2, 8))
	# upper storey on the east half of the roof: a watch room with firing slots
	var ux0 := 1.0
	var h2 := 3.2
	var t2 := 0.4
	var uy := top
	var uw := hx + 0.2 - ux0
	var ucx := (ux0 + hx + 0.2) / 2
	_box(Vector3(uw, h2, t2), Vector3(ucx, uy + h2 / 2, z0), c)
	# front wall: sill, lintel and posts, so it can be shot out of
	_box(Vector3(uw, 1.0, t2), Vector3(ucx, uy + 0.5, z1), c)
	_box(Vector3(uw, 0.9, t2), Vector3(ucx, uy + h2 - 0.45, z1), c)
	for k in 4:
		_box(Vector3(0.6, h2, t2), Vector3(ux0 + 0.5 + k * (uw - 1.0) / 3.0, uy + h2 / 2, z1), c)
	# east wall the same
	_box(Vector3(t2, 1.0, hz * 2), Vector3(hx, uy + 0.5, PZ), c)
	_box(Vector3(t2, 0.9, hz * 2), Vector3(hx, uy + h2 - 0.45, PZ), c)
	for k in 4:
		_box(Vector3(t2, h2, 0.6), Vector3(hx, uy + h2 / 2, z0 + 0.3 + k * (hz * 2 - 0.6) / 3.0), c)
	# west wall with a door from the lower roof
	var dz0 := PZ - 0.5
	var dz1 := PZ + 2.0
	_box(Vector3(t2, h2, dz0 - z0), Vector3(ux0 + t2 / 2, uy + h2 / 2, (dz0 + z0) / 2), c)
	_box(Vector3(t2, h2, z1 - dz1), Vector3(ux0 + t2 / 2, uy + h2 / 2, (dz1 + z1) / 2), c)
	_box(Vector3(t2, 0.8, dz1 - dz0), Vector3(ux0 + t2 / 2, uy + h2 - 0.4, (dz0 + dz1) / 2), c)
	var utop := uy + h2 + 0.35
	_box(Vector3(hx + 0.45 - ux0 + 0.2, 0.35, hz * 2 + 0.9), Vector3((ux0 + hx + 0.45) / 2 - 0.1, uy + h2 + 0.175, PZ), c)
	# upper roof parapet, open where the second ramp arrives
	var r0 := z0 + 0.3
	var r1 := r0 + 2.6
	_box(Vector3(hx + 0.6 - ux0, 0.9, 0.3), Vector3((ux0 + hx + 0.6) / 2, utop + 0.45, z1 + 0.2), c)
	_box(Vector3(hx + 0.6 - ux0, 0.9, 0.3), Vector3((ux0 + hx + 0.6) / 2, utop + 0.45, z0 - 0.15), c)
	_box(Vector3(0.3, 0.9, hz * 2 + 0.7), Vector3(hx + 0.6, utop + 0.45, PZ), c)
	_box(Vector3(0.3, 0.9, z1 + 0.35 - r1), Vector3(ux0 - 0.15, utop + 0.45, (r1 + z1 + 0.35) / 2), c)
	# second ramp: lower roof up to the watch-room roof, along the north edge
	_ramp(Vector3(ux0 - 8.6, top, (r0 + r1) / 2), Vector3(1, 0, 0), 8.6, utop - top, 2.4, mats.metal)
	_occupy(Vector2(-3, (r0 + r1) / 2), Vector2(5, 1.5))
	# inside: weapons rack, ammo cache, desks, lockers and a holding cell
	_armory(z0 + t / 2)
	_ammo_cache("human", Vector3(6.4, PAVE, PZ + 3.4), PI / 2)
	_box(Vector3(3.0, 0.8, 1.0), dispatch + Vector3.UP * 0.4, mats.metal_dark)
	_box(Vector3(1.0, 0.8, 2.6), counter + Vector3.UP * 0.4, mats.metal_dark)
	for k in 5:
		_box(Vector3(0.55, 2.0, 0.5), Vector3(-7.4 + k * 0.6, y0 + 1.0, z1 - 0.55), mats.olive, Vector3.ZERO, k == 0)
	# holding cell in the north-west corner
	for k in 9:
		_rod(Vector3(-5.6, y0, z0 + 0.3 + k * 0.4), Vector3(-5.6, y0 + 2.6, z0 + 0.3 + k * 0.4), 0.025, mats.pole)
	_box(Vector3(0.12, 2.6, 3.4), Vector3(-5.6, y0 + 1.3, z0 + 1.95), mats.hole, Vector3.ZERO, true).visible = false
	var receiver := CivicKit.signal_face(Color("76b2bb"))
	for i in 3:
		_deco_mesh(m_box, receiver, Vector3(-6.3 + i * 0.9, y0 + 1.1, PZ + 3.9), Vector3(0.7, 0.45, 0.05), Vector3(-0.2, 0, 0), null, false)
	_light(Vector3(-2, y0 + h - 0.3, PZ), Color(1.0, 0.92, 0.78), 1.6, 12.0, true)
	_light(Vector3(5, y0 + h - 0.3, PZ + 2), Color(0.85, 0.92, 1.0), 0.9, 7.0)
	_light(Vector3(5, uy + h2 - 0.3, PZ), Color(1.0, 0.85, 0.65), 0.9, 8.0)
	_box(Vector3(2.2, 0.8, 0.9), Vector3(5.0, uy + 0.4, z0 + 1.2), mats.metal_dark)
	# sandbags along the roof edges and out front
	_sandbag_arc(Vector3(0, 0, z1 + 2.0), 6.5, -1.05, 1.05, 8)
	for k in 4:
		_box(Vector3(1.5, 0.8, 0.6), Vector3(-7.0 + k * 1.7, top + 0.4, z1 - 0.6), mats.sandbag)
	# floodlights on the watch-room roof
	for fl in [[Vector3(8.6, utop + 1.2, z1), Vector3(RC, 0, RC)], [Vector3(8.6, utop + 1.2, z0), Vector3(RC, 0, -RC)],
			[Vector3(-8.6, top + 1.4, z0), Vector3(-RC, 0, -RC)], [Vector3(-8.6, top + 1.4, z1), Vector3(-RC, 0, RC)]]:
		var sl := SpotLight3D.new()
		sl.light_color = Color(1.0, 0.95, 0.85)
		sl.light_energy = 3.0
		sl.set_meta("base_energy", 3.0)
		sl.spot_range = 50.0
		sl.spot_angle = 28.0
		sl.spot_attenuation = 0.8
		sl.light_volumetric_fog_energy = 0.5
		sl.position = fl[0]
		sl.add_to_group("flood")
		deco.add_child(sl)
		sl.look_at(fl[1], Vector3.UP)
		_rod(fl[0] - Vector3.UP * 1.2, fl[0], 0.06, mats.pole)
		_deco_mesh(m_box, mats.metal_dark, fl[0], Vector3(0.5, 0.4, 0.35), sl.rotation, null, false)
	# radio mast and flag
	_rod(Vector3(3.0, utop, PZ - 2.0), Vector3(3.0, utop + 9.0, PZ - 2.0), 0.08, mats.pole)
	for k in 4:
		_rod(Vector3(3.0, utop + 2.0 + k * 2.0, PZ - 2.0), Vector3(3.0 + 0.8, utop + 2.0 + k * 2.0, PZ - 2.0), 0.03, mats.pole, false)
	_rod(Vector3(-6.0, top, z1 - 0.2), Vector3(-6.0, top + 6.0, z1 - 0.2), 0.05, mats.pole)
	_deco_mesh(m_box, mats.blue_band, Vector3(-5.1, top + 5.4, z1 - 0.2), Vector3(1.7, 1.0, 0.02), Vector3(0, 0, -0.08))
	_yard(z1)


func _window_bars(p: Vector3, n: Vector3) -> void:
	var t := Vector3.UP.cross(n)
	_batch(m_box, mats.glass, _fxf(Vector3(1.4, 1.3, 0.04), p + n * 0.02, t, n), Color(1, 1, 1), false)
	for k in 6:
		_batch(m_box, mats.pole, _fxf(Vector3(0.04, 1.3, 0.04), p + n * 0.08 + t * (-0.6 + k * 0.24), t, n), Color(1, 1, 1), false)
	_batch(m_box, mats.concrete, _fxf(Vector3(1.7, 0.14, 0.25), p + Vector3.DOWN * 0.72 + n * 0.1, t, n), Color(1, 1, 1), false)


## The precinct yard: patrol cars, concrete barriers and crates.
func _yard(z1: float) -> void:
	_car(Vector3(-7.5, 0, z1 + 9.0), 1.3, Color("eae9df"), "police")
	_car(Vector3(12.0, 0, 4.0), -0.15, Color("eae9df"), "police")
	_car(Vector3(-12.3, 0, -13.0), PI / 2, paints[3], "car")
	_jersey(Vector3(-15, 0, 15.0), Vector3(-6, 0, 15.5))
	_jersey(Vector3(5, 0, 15.5), Vector3(14, 0, 15.0))
	_jersey(Vector3(15.3, 0, -4), Vector3(15.3, 0, -13))
	_jersey(Vector3(-15.3, 0, -9), Vector3(-15.3, 0, -15))
	_jersey(Vector3(-4, 0, -14.8), Vector3(5, 0, -14.8))
	for p in [Vector3(9.5, 0, 10.5), Vector3(-14.5, 0, 6), Vector3(11.5, 0, -11), Vector3(-3.5, 0, -12)]:
		_box(Vector3(1.2, 1.2, 1.2), p + Vector3.UP * (FLOOR_Y + 0.6), mats.crate, Vector3(0, rng.randf() * 1.5, 0))
		if rng.randf() < 0.6:
			_box(Vector3(1.2, 1.2, 1.2), p + Vector3(0.6, FLOOR_Y + 0.6, 0.9), mats.crate, Vector3(0, rng.randf() * 1.5, 0))
		_occupy(Vector2(p.x, p.z), Vector2(2.2, 2.2))


## Row of concrete jersey barriers from `a` to `b`.
func _jersey(a: Vector3, b: Vector3) -> void:
	var n := maxi(1, int(round(a.distance_to(b) / 3.1)))
	var yaw := atan2(b.x - a.x, b.z - a.z)
	for i in n:
		var p := a.lerp(b, (i + 0.5) / n)
		p.y = height_at(p.x, p.z)
		_box(Vector3(0.6, 0.95, 2.95), p + Vector3.UP * 0.47, mats.concrete, Vector3(0, yaw + rng.randf_range(-0.06, 0.06), 0))
		_batch(m_box, mats.concrete, _bxf(Vector3(0.85, 0.3, 2.95), p + Vector3.UP * 0.15, yaw), Color(1, 1, 1), false)
	var mid := (a + b) * 0.5
	_occupy(Vector2(mid.x, mid.z), Vector2(absf(b.x - a.x) * 0.5 + 1.0, absf(b.z - a.z) * 0.5 + 1.0))


# ---------------------------------------------------------------- vehicles

## An abandoned car. kind: "car", "police", "taxi"; "burnt" leaves a charred
## shell; `roll` turns it onto its side or roof.
func _car(pos: Vector3, yaw: float, paint: Color, kind := "car", roll := 0.0) -> void:
	pos.y = height_at(pos.x, pos.z)
	var burnt := kind == "burnt"
	var lift := 0.7
	if absf(roll) > 0.1:
		lift = 0.95 if absf(roll) < 2.0 else 1.15
	var body := _box(Vector3(1.85, 0.75, 4.4), pos + Vector3.UP * lift, mats.metal_dark, Vector3(0, yaw, roll))
	var cab := _box(Vector3(1.6, 0.6, 2.2), Vector3(0, 0.67, -0.25), mats.metal_dark, Vector3.ZERO, true, body)
	body.get_child(1).visible = false
	cab.get_child(1).visible = false
	var xf := body.transform
	if absf(roll) >= 2.0:
		# Keep the collider. The rolled roof has a camber and sits
		# slightly below the top of the original axis-aligned boxes.
		xf.origin.y -= lift - 1.033
	roads.vehicle(xf, burnt)
	if not fleet.has(kind):
		fleet[kind] = MotorPool.new().build(kind)
	_batch(fleet[kind], mats.auto, xf, paint)
	for wz in [1.35, -1.35]:
		for s: float in [-1, 1]:
			if burnt and rng.randf() < 0.4:
				continue
			var rim := Transform3D(Basis(Vector3.UP, PI if s < 0 else 0.0), Vector3(s * 0.834, -0.3, wz))
			_batch(wheel, mats.auto, xf * rim)
	if kind == "police":
		var l := OmniLight3D.new()
		l.light_color = Color(0.4, 0.5, 1.0)
		l.light_energy = 0.8
		l.omni_range = 6.0
		l.position = xf * Vector3(0.3, 1.4, -0.3)
		l.add_to_group("lamp")
		l.set_meta("base_energy", 0.8)
		deco.add_child(l)
	_occupy(Vector2(pos.x, pos.z), Vector2(2.6, 2.6))


## City bus slewed across a junction.
func _bus(pos: Vector3, yaw: float) -> void:
	pos.y = height_at(pos.x, pos.z)
	var body := _box(Vector3(2.55, 2.7, 11.5), pos + Vector3.UP * 1.75, mats.metal_dark, Vector3(0, yaw, 0))
	body.get_child(1).visible = false
	var xf := body.transform
	for section: float in [-3.84,0.0,3.84]:
		roads.vehicle(xf.translated_local(Vector3(0,0,section)),false)
	_batch(MotorPool.new().bus(), mats.auto, xf, Color("d38f23"))
	for s: float in [-1,1]:
		for wz: float in [3.8,-3.6]:
			var rim := Basis(Vector3.UP, PI if s < 0 else 0.0).scaled_local(Vector3(1.58,1.24,1.24))
			_batch(wheel, mats.auto, xf * Transform3D(rim, Vector3(s*1.173,-1.258,wz)))
	for end: float in [-1,1]:
		var dest := Label3D.new()
		dest.text = "42  MERIDIAN"
		dest.font_size = 48
		dest.pixel_size = 0.0037
		dest.outline_size = 0
		dest.modulate = Color(2.0, 1.2, 0.3)
		dest.position = xf * Vector3(0, 1.1, end * 5.814)
		dest.rotation.y = yaw + (PI if end < 0 else 0.0)
		deco.add_child(dest)
	_occupy(Vector2(pos.x, pos.z), Vector2(6, 6))


## Abandoned traffic in the streets, a bus in the south-east junction, a
## crashed police roadblock and traffic lights.
func _streets() -> void:
	_bus(Vector3(RC + 1.5, 0, RC - 1.0), 0.75)
	var cars := [
		# north-south streets, parked and abandoned
		[Vector3(RC + 3.6, 0, -40), 0.05, 0], [Vector3(RC - 3.4, 0, -10.5), PI - 0.08, 1], [Vector3(RC + 2.5, 0, 33), 0.35, 2],
		[Vector3(-RC - 3.5, 0, -12), 0.04, 4, "taxi"], [Vector3(-RC + 3.6, 0, 9), PI + 0.06, 5], [Vector3(-RC - 1.0, 0, 40), 2.6, 0, "burnt"],
		[Vector3(-RC + 2.6, 0, -47), 0.4, 3], [Vector3(RC - 2.8, 0, 46), PI + 0.3, 6],
		# east-west streets
		[Vector3(-38, 0, -RC + 3.4), PI / 2, 1], [Vector3(-9, 0, -RC - 3.5), -PI / 2 + 0.1, 2], [Vector3(10, 0, -RC + 1.5), 1.1, 3, "burnt"],
		[Vector3(-40, 0, RC - 3.3), PI / 2 + 0.05, 6], [Vector3(-13, 0, RC + 3.4), -PI / 2, 4, "taxi"], [Vector3(13, 0, RC - 3.4), PI / 2 - 0.1, 0],
		[Vector3(36, 0, -RC - 3.0), -PI / 2 - 0.2, 5], [Vector3(47, 0, RC + 3.2), PI / 2 + 0.1, 3],
		# thrown by the pod's impact
		[Vector3(31.5, 0, 9.5), 2.2, 2, "burnt", PI / 2], [Vector3(34, 0, -9), 0.9, 1, "car", PI],
	]
	for cd in cars:
		var kind: String = cd[3] if cd.size() > 3 else "car"
		var roll: float = cd[4] if cd.size() > 4 else 0.0
		_car(cd[0], cd[1], paints[cd[2]], kind, roll)
	_wreck_fire(Vector3(-RC - 1.0, 1.0, 40))
	_wreck_fire(Vector3(10, 1.0, -RC + 1.5))
	# a police roadblock that didn't hold, west junction
	_jersey(Vector3(-RC - 4.0, 0, -RC + 6.5), Vector3(-RC + 1.0, 0, -RC + 7.5))
	_jersey(Vector3(RC + 7.5, 0, RC - 9.0), Vector3(RC + 7.5, 0, RC - 4.5))
	_jersey(Vector3(RC - 2.0, 0, -RC - 8.5), Vector3(RC + 3.0, 0, -RC - 8.5))
	for p in [Vector3(-RC - 2.0, 0, -RC + 3.0), Vector3(RC + 3.0, 0, -RC - 4.5), Vector3(-RC + 3.5, 0, RC + 4.0)]:
		_sawhorse(Vector3(p.x, height_at(p.x, p.z), p.z), rng.randf() * TAU, rng.randf() < 0.5)
	# traffic lights on two corners of each junction
	for jx in [-RC, RC]:
		for jz in [-RC, RC]:
			for corner in [Vector2(-1, -1), Vector2(1, 1)]:
				var p := Vector3(jx + corner.x * (ROAD + 1.2), FLOOR_Y, jz + corner.y * (ROAD + 1.2))
				_traffic_light(p, Vector3(-corner.x, 0, 0) if corner.x > 0 else Vector3(0, 0, -corner.y))


func _traffic_light(p: Vector3, arm_dir: Vector3) -> void:
	_cyl(0.11, 5.5, p + Vector3.UP * 2.75, mats.pole, true)
	var tip := p + Vector3.UP * 5.3 + arm_dir * 4.0
	_rod(p + Vector3.UP * 5.3, tip, 0.07, mats.pole)
	var yaw := atan2(arm_dir.x, arm_dir.z)
	for head in [tip, p + Vector3.UP * 2.6 + arm_dir * 0.2]:
		_batch(m_box, mats.metal_dark, _bxf(Vector3(0.36, 1.0, 0.3), head + Vector3.DOWN * 0.5, yaw))
		var side := Basis(Vector3.UP, yaw) * Vector3(1, 0, 0)
		var on := rng.randi() % 2
		for k in 3:
			var lm: Material = (mats.red if k == 0 else mats.amber) if k == on else mats.hole
			for s in [-1.0, 1.0]:
				_emit(lm, head + Vector3.DOWN * (0.18 + k * 0.32) + side * s * 0.16, 0.09)
	_occupy(Vector2(p.x, p.z), Vector2(0.6, 0.6))


## Sodium streetlights down every street, some broken.
func _streetlights() -> void:
	for axis in [0, 1]:
		for s in [-1.0, 1.0]:
			for side in [-1.0, 1.0]:
				var t := -54.0 + (9.0 if side > 0 else 0.0)
				while t < 56.0:
					var along := t
					t += 18.0
					if absf(absf(along) - RC) < 10.0:
						continue
					var off: float = s * RC + side * (ROAD + 1.2)
					var p := Vector3(off, 0, along) if axis == 0 else Vector3(along, 0, off)
					if absf(height_at(p.x, p.z) - FLOOR_Y) > 0.02:
						continue
					var inward := Vector3(-side, 0, 0) if axis == 0 else Vector3(0, 0, -side)
					_streetlight(p, inward, rng.randf() < 0.18)


func _streetlight(p: Vector3, inward: Vector3, broken: bool) -> void:
	p.y = FLOOR_Y
	var tilt := Vector3(rng.randf_range(-0.12, 0.12), 0, rng.randf_range(-0.12, 0.12)) if broken else Vector3.ZERO
	var top := p + Vector3.UP * 7.0 + tilt * 7.0
	_cyl(0.12, 0.8, p + Vector3.UP * 0.4, mats.pole, true)
	_rod(p, top, 0.09, mats.pole)
	var head := top + inward * 1.6 + Vector3.DOWN * 0.15
	_rod(top, head, 0.05, mats.pole)
	_batch(m_box, mats.metal_dark, _bxf(Vector3(0.45, 0.16, 0.8), head, atan2(inward.x, inward.z)))
	if broken:
		return
	_batch(m_box, mats.sodium, _bxf(Vector3(0.3, 0.04, 0.6), head + Vector3.DOWN * 0.09, atan2(inward.x, inward.z)), Color(1, 1, 1), false)
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.72, 0.42)
	l.light_energy = 1.3
	l.omni_range = 15.0
	l.omni_attenuation = 1.3
	l.position = head + Vector3.DOWN * 0.4
	l.add_to_group("lamp")
	l.set_meta("base_energy", 1.3)
	l.set_meta("can_shadow", rng.randf() < 0.35)
	deco.add_child(l)
	_occupy(Vector2(p.x, p.z), Vector2(0.5, 0.5))


func _barrels() -> void:
	_barrels_at([Vector3(-RC + 4.0, 0, -6), Vector3(RC - 4.2, 0, 13), Vector3(4, 0, -RC - 4.0), Vector3(-28.5, 0, 11),
		Vector3(31, 0, -12), Vector3(-RC + 3.8, 0, 30), Vector3(RC + 4.0, 0, -32), Vector3(-6, 0, RC + 3.6)])


# ---------------------------------------------------------------- landmarks

## Meridian Square: paved, with a dry fountain round an obelisk, planters,
## benches, a news kiosk, a bus shelter and the shuttered metro entrance.
func _plaza(o := Vector3.ZERO) -> void:
	var b := PLAZA + o
	var y := FLOOR_Y
	Square.new().build(deco,b+Vector3.UP*y)
	_occupy(Vector2(b.x, b.z), Vector2(6, 6))
	# fountain: basin wall, dark water, plinth and obelisk
	_cyl(5.0, 0.75, b + Vector3.UP * (y + 0.37), mats.stone)
	_deco_mesh(m_cyl, mats.water, b + Vector3.UP * (y + 0.76), Vector3(4.55, 0.02, 4.55), Vector3.ZERO, null, false)
	_box(Vector3(2.4, 2.2, 2.4), b + Vector3.UP * (y + 1.1), mats.stone)
	var ob := CylinderMesh.new()
	ob.top_radius = 0.42
	ob.bottom_radius = 0.75
	ob.height = 10.0
	ob.radial_segments = 4
	ob.rings = 1
	_deco_mesh(ob, mats.stone, b + Vector3.UP * (y + 7.2), Vector3.ONE, Vector3(0, PI / 4, 0))
	_deco_mesh(m_cone, mats.stone, b + Vector3.UP * (y + 12.55), Vector3(0.6, 0.7, 0.6), Vector3(0, PI / 4, 0))
	for s in [-1.0, 1.0]:
		var lbl := Label3D.new()
		lbl.text = "MERIDIAN\n1907"
		lbl.font_size = 64
		lbl.pixel_size = 0.005
		lbl.outline_size = 0
		lbl.modulate = Color(0.25, 0.24, 0.22)
		lbl.shaded = true
		lbl.position = b + Vector3(0, y + 1.4, s * 1.22)
		lbl.rotation.y = 0.0 if s > 0 else PI
		deco.add_child(lbl)
	_light(b + Vector3(0, y + 1.0, 2.6), Color(1.0, 0.8, 0.6), 0.6, 6.0)
	# planters with trees
	for p0 in [Vector3(-10, 0, -33), Vector3(10, 0, -33), Vector3(-10, 0, -46), Vector3(10, 0, -46)]:
		var p: Vector3 = p0 + o
		_box(Vector3(3.2, 0.9, 3.2), p + Vector3.UP * (y + 0.45), mats.concrete)
		_park_tree(Vector2(p.x, p.z), y + 0.85, 0.9)
		_occupy(Vector2(p.x, p.z), Vector2(2.2, 2.2))
	for p in [Vector3(-5, 0, -32), Vector3(5, 0, -32), Vector3(-5, 0, -47), Vector3(5, 0, -47)]:
		_bench(p + o + Vector3.UP * y, 0.0)
	# news kiosk
	var kp := Vector3(12.0, y, -40.5) + o
	_box(Vector3(2.4, 2.6, 2.0), kp + Vector3.UP * 1.3, mats.olive)
	_batch(m_box, mats.shutter, _bxf(Vector3(1.9, 1.4, 0.06), kp + Vector3(0, 1.4, -1.02)))
	_batch(m_box, mats.olive, _bxf(Vector3(2.9, 0.12, 2.6), kp + Vector3.UP * 2.66))
	_occupy(Vector2(kp.x, kp.z), Vector2(2, 2))
	# bus shelter on the street edge
	var bs := Vector3(-8.0, y, -28.4) + o
	for s in [-1.0, 1.0]:
		_rod(bs + Vector3(s * 1.8, 0, -0.5), bs + Vector3(s * 1.8, 2.4, -0.5), 0.05, mats.pole)
	_batch(m_box, mats.glass, _bxf(Vector3(3.6, 1.8, 0.04), bs + Vector3(0, 1.3, -0.55)), Color(1, 1, 1), false)
	_batch(m_box, mats.metal_dark, _bxf(Vector3(3.9, 0.08, 1.4), bs + Vector3(0, 2.45, -0.1)))
	_bench(bs + Vector3(0, 0, -0.2), 0.0)
	# the metro entrance: a glass pavilion, shuttered
	var mp := Vector3(-11.5, y, -48.5) + o
	_box(Vector3(5.0, 0.4, 3.0), mp + Vector3.UP * 3.2, mats.metal_dark)
	for s in [-1.0, 1.0]:
		_box(Vector3(0.3, 3.0, 3.0), mp + Vector3(s * 2.35, 1.5, 0), mats.metal_dark)
		_batch(m_box, mats.glass, _bxf(Vector3(0.04, 2.6, 2.6), mp + Vector3(s * 2.12, 1.4, 0)), Color(1, 1, 1), false)
	_box(Vector3(4.4, 2.9, 0.12), mp + Vector3(0, 1.45, -0.2), mats.shutter)
	_batch(m_box, mats.hole, _bxf(Vector3(4.4, 0.02, 1.2), mp + Vector3(0, 0.02, 0.8)), Color(1, 1, 1), false)
	_batch(m_box, mats.metal_dark, _bxf(Vector3(1.1, 0.96, 0.1), mp + Vector3(0, 3.65, 1.51)))
	var ms := Label3D.new()
	ms.text = "M"
	ms.font_size = 128
	ms.pixel_size = 0.005
	ms.outline_size = 0
	ms.modulate = Color(2.4, 0.6, 0.3)
	ms.position = mp + Vector3(0, 3.65, 1.57)
	deco.add_child(ms)
	_cyl(0.06, 3.6, mp + Vector3(2.8, 1.8, 1.6), mats.pole, true)
	_emit(mats.amber, mp + Vector3(2.8, 3.7, 1.6), 0.22)
	_light(mp + Vector3(0, 2.6, 1.4), Color(1.0, 0.85, 0.7), 0.8, 7.0)
	_occupy(Vector2(mp.x, mp.z), Vector2(3, 2.2))
	# bollards along the plaza's street edge, with gaps
	for x in range(-15, 16, 2):
		if absi(x) < 4:
			continue
		_cyl(0.14, 0.9, Vector3(x, y + 0.45, -27.8) + o, mats.concrete, true)


func _bench(p: Vector3, yaw: float) -> void:
	var b := _box(Vector3(1.8, 0.45, 0.6), p + Vector3.UP * 0.22, mats.wood, Vector3(0, yaw, 0))
	b.get_child(1).visible = false
	if not seat:
		seat = Square.new().seat()
	_batch(seat,seat.surface_get_material(0),Transform3D(b.basis,p))


## Keep the original trunk and draw order in either pack configuration.
func _park_tree(p: Vector2, ground: float, sc: float) -> void:
	var body := StaticBody3D.new()
	body.set_meta(&"surface", &"wood")
	var cs := CylinderShape3D.new()
	var col := CollisionShape3D.new()
	cs.radius = 0.3 * sc
	cs.height = 4.0
	col.shape = cs
	col.position.y = 2.0
	body.add_child(col)
	body.position = Vector3(p.x, ground, p.y)
	nav_region.add_child(body)
	var pick := rng.randi_range(1,5) if use_kit else hash(Vector2i(p*10))
	trees.add(body.position, rng.randf()*TAU, sc, pick%3)


## Mercer Park: lawn, trees, a bandstand, benches and a fallen tree.
func _park(o := Vector3.ZERO) -> void:
	var b := PARK + o
	var o2 := Vector2(o.x, o.z)
	# bandstand: low octagonal stage, posts and a roof
	_occupy(Vector2(b.x, b.z), Vector2(5, 5))
	var stage := CylinderMesh.new()
	stage.top_radius = 4.0
	stage.bottom_radius = 4.0
	stage.height = 0.22
	stage.radial_segments = 8
	var sbody := StaticBody3D.new()
	var scs := CollisionShape3D.new()
	var ssh := CylinderShape3D.new()
	ssh.radius = 4.0
	ssh.height = 0.22
	scs.shape = ssh
	sbody.add_child(scs)
	sbody.position = b + Vector3.UP * 0.11
	nav_region.add_child(sbody)
	_deco_mesh(stage, mats.stone, Vector3.ZERO, Vector3.ONE, Vector3.ZERO, sbody)
	for k in 8:
		var a := TAU * (k + 0.5) / 8.0
		if k == 1 or k == 5:
			continue
		_cyl(0.1, 3.0, b + Vector3(sin(a) * 3.7, 1.72, cos(a) * 3.7), mats.pole, true)
	var roof := CylinderMesh.new()
	roof.top_radius = 0.3
	roof.bottom_radius = 4.6
	roof.height = 1.6
	roof.radial_segments = 8
	_deco_mesh(roof, mats.olive, b + Vector3.UP * 4.0, Vector3.ONE)
	_light(b + Vector3.UP * 3.0, Color(1.0, 0.85, 0.6), 0.7, 7.0)
	# trees in loose rows along the paths, plus a few on the lawn
	var spots := [Vector2(-9, 33), Vector2(-4, 33), Vector2(5, 32.5), Vector2(10, 33.5), Vector2(-10, 46), Vector2(-4.5, 47),
		Vector2(4, 46.5), Vector2(9.5, 46), Vector2(-11, 39.5), Vector2(11, 40)]
	for sp0 in spots:
		var sp: Vector2 = sp0 + o2
		_park_tree(sp, height_at(sp.x, sp.y), rng.randf_range(0.95, 1.25))
		_occupy(sp, Vector2(1.2, 1.2))
	# hedges and shrubs
	for i in 22:
		var p := Vector2(rng.randf_range(-13, 13), rng.randf_range(31, 50)) + o2
		if not _is_free(p, 0.8) or g_lawn[_gi(int(round(p.x)), int(round(p.y)))] < 0.5:
			continue
		if use_kit:
			_kit_add("Bush_Common" if rng.randf() < 0.7 else "Bush_Common_Flowers", _ground_xf(p, rng.randf_range(0.9, 1.4), 0.1), "bush")
		else:
			_deco_mesh(m_sph, mats.leaf_city, Vector3(p.x, 0.4, p.y), Vector3(1.0, 0.7, 1.0))
	if use_kit:
		for i in 420:
			var p := Vector2(rng.randf_range(-14, 14), rng.randf_range(30, 51)) + o2
			if g_lawn[_gi(int(round(p.x)), int(round(p.y)))] < 0.8 or not _is_free(p, 0.3):
				continue
			_kit_add("Grass_Common_Short" if rng.randf() < 0.7 else "Grass_Wispy_Short", _ground_xf(p, rng.randf_range(0.5, 0.9), 0.03), "grass")
	for p0 in [Vector3(-2.2, 0, 31.5), Vector3(2.2, 0, 47.5), Vector3(-7, 0, 39.5), Vector3(7, 0, 39.5)]:
		var p: Vector3 = p0 + o
		_bench(p + Vector3.UP * height_at(p.x, p.z), 0.0 if p0.z < 40 else PI)
	# a fallen tree across the lawn: cover
	_cyl(0.45, 7.0, Vector3(-7.5, 0.4, 42.5) + o, mats.bark, true, Vector3(PI / 2, 0.9, 0))
	_occupy(Vector2(-7.5, 42.5) + o2, Vector2(3, 3))
	# low railing on the park's street sides
	for x in range(-13, 14):
		if absi(x) < 2:
			continue
		_rod(Vector3(x, FLOOR_Y, 30.1) + o, Vector3(x, FLOOR_Y + 0.9, 30.1) + o, 0.025, mats.pole, false)
	_rod(Vector3(-13, FLOOR_Y + 0.9, 30.1) + o, Vector3(-2, FLOOR_Y + 0.9, 30.1) + o, 0.03, mats.pole, false)
	_rod(Vector3(2, FLOOR_Y + 0.9, 30.1) + o, Vector3(13, FLOOR_Y + 0.9, 30.1) + o, 0.03, mats.pole, false)


## Construction site: hoarding, a two-storey concrete frame with scaffold
## ramps, a tower crane, a site cabin and stacked materials.
func _site(o := Vector3.ZERO) -> void:
	var y := 0.0
	var o2 := Vector2(o.x, o.z)
	_occupy(Vector2(-45, -4) + o2, Vector2(6, 9))
	# hoarding along the street sides, with gates
	for seg in [[Vector3(-30.2, 0, -14), Vector3(-30.2, 0, -7.2)], [Vector3(-30.2, 0, -1.8), Vector3(-30.2, 0, 4)], [Vector3(-30.2, 0, 9), Vector3(-30.2, 0, 14)],
			[Vector3(-52, 0, -13.8), Vector3(-42, 0, -13.8)], [Vector3(-36, 0, -13.8), Vector3(-30.2, 0, -13.8)],
			[Vector3(-52, 0, 13.8), Vector3(-44, 0, 13.8)], [Vector3(-38, 0, 13.8), Vector3(-30.2, 0, 13.8)]]:
		var a: Vector3 = seg[0] + o
		var c: Vector3 = seg[1] + o
		var mid := (a + c) * 0.5
		var length := a.distance_to(c)
		var yaw := atan2(c.x - a.x, c.z - a.z)
		_box(Vector3(0.12, 2.4, length), mid + Vector3.UP * 1.2, mats.hoarding, Vector3(0, yaw, 0))
		var k := 0.0
		while k <= length:
			_rod(a.lerp(c, k / length), a.lerp(c, k / length) + Vector3.UP * 2.5, 0.05, mats.pole, false)
			k += 2.5
	# the frame: columns on a grid, two slabs, the upper one partial
	var xs := [-49.75, -45.0, -40.25]
	var zs := [-11.75, -7.0, -2.0, 3.75]
	for x in xs:
		for z in zs:
			_box(Vector3(0.5, 3.6, 0.5), Vector3(x, 1.8, z) + o, mats.concrete)
	_box(Vector3(10.0, 0.3, 16.0), Vector3(-45, 3.75, -4) + o, mats.concrete)
	var s1 := 3.9
	for z in zs:
		for x in [-49.75, -47.25]:
			_box(Vector3(0.5, 3.3, 0.5), Vector3(x, s1 + 1.65, z) + o, mats.concrete)
	_box(Vector3(3.0, 0.3, 16.0), Vector3(-48.5, s1 + 3.45, -4) + o, mats.concrete)
	var s2 := s1 + 3.6
	# bare columns with rebar where the next floor never came
	for z in zs:
		for x in [-45.0, -40.25]:
			if z == 3.75 and x == -45.0:
				continue
			_box(Vector3(0.5, 1.2, 0.5), Vector3(x, s1 + 0.6, z) + o, mats.concrete)
			for k in 4:
				_rod(Vector3(x - 0.15 + (k % 2) * 0.3, s1 + 1.2, z - 0.15 + (k / 2) * 0.3) + o, Vector3(x - 0.15 + (k % 2) * 0.3 + rng.randf_range(-0.2, 0.2), s1 + 2.2, z - 0.15 + (k / 2) * 0.3) + o, 0.02, mats.metal_dark, false)
		for k in 4:
			_rod(Vector3(-49.75 - 0.15 + (k % 2) * 0.3, s2, z - 0.15 + (k / 2) * 0.3) + o, Vector3(-49.75 - 0.15 + (k % 2) * 0.3, s2 + 1.0, z - 0.15 + (k / 2) * 0.3) + o, 0.02, mats.metal_dark, false)
	# scaffold ramps: ground to the first slab, first to second
	var rz := -4.6
	_ramp(Vector3(-30.9, y, rz) + o, Vector3(-1, 0, 0), 9.6, s1, 2.4, mats.wood)
	_ramp(Vector3(-41.0, s1, 1.6) + o, Vector3(-1, 0, 0), 6.2, s2 - s1, 2.2, mats.wood)
	_occupy(Vector2(-35.5, rz) + o2, Vector2(5.5, 1.8))
	for k in 6:
		var px := -31.0 - k * 1.8
		var py := s1 * (k * 1.8) / 9.6
		for side in [-1.25, 1.25]:
			_rod(Vector3(px, 0, rz + side) + o, Vector3(px, py + 1.1, rz + side) + o, 0.04, mats.pole, false)
	_rod(Vector3(-31, 1.1, rz - 1.25) + o, Vector3(-40.4, s1 + 1.1, rz - 1.25) + o, 0.03, mats.pole, false)
	_rod(Vector3(-31, 1.1, rz + 1.25) + o, Vector3(-40.4, s1 + 1.1, rz + 1.25) + o, 0.03, mats.pole, false)
	# scaffold up the south face
	for k in 6:
		var px := -49.5 + k * 1.9
		for zz in [4.4, 5.6]:
			_rod(Vector3(px, 0, zz) + o, Vector3(px, s2 + 1.2, zz) + o, 0.035, mats.pole)
	for yy in [1.0, 2.0, s1 + 0.1, s1 + 1.0, s1 + 2.0, s2 + 1.0]:
		for zz in [4.4, 5.6]:
			_rod(Vector3(-49.5, yy, zz) + o, Vector3(-40.0, yy, zz) + o, 0.03, mats.pole)
	_box(Vector3(9.6, 0.08, 1.3), Vector3(-44.75, s1 - 0.03, 5.0) + o, mats.wood)
	# the lower board collides like the upper one: without a collider enemies
	# walked through the scaffold with it at chest height. Under 2 m, it keeps
	# every enemy's navmesh out from under it
	_box(Vector3(9.6, 0.08, 1.3), Vector3(-44.75, 1.95, 5.0) + o, mats.wood)
	_deco_mesh(m_box, mats.netting, Vector3(-44.75, s1 + 1.2, 5.75) + o, Vector3(9.6, 2.6, 0.02))
	# tower crane
	_crane(Vector3(-36.0, 0, 9.0) + o)
	# site cabin, skip, pipes, bricks and a sand pile
	var cp := Vector3(-48.5, 0, 9.5) + o
	_box(Vector3(6.0, 2.7, 2.6), cp + Vector3.UP * 1.45, mats.corrugated, Vector3(0, PI / 2, 0))
	_box(Vector3(6.3, 0.15, 2.9), cp + Vector3.UP * 2.85, mats.metal_dark, Vector3(0, PI / 2, 0), false)
	for k in 2:
		_batch(m_box, mats.glass, _bxf(Vector3(0.04, 0.8, 1.2), cp + Vector3(1.32, 1.7, -1.4 + k * 2.6)), Color(1, 1, 1), false)
	_light(cp + Vector3(1.6, 2.4, 0), Color(1.0, 0.85, 0.6), 0.6, 6.0)
	_occupy(Vector2(cp.x, cp.z), Vector2(2.2, 3.5))
	_box(Vector3(2.0, 1.4, 4.0), Vector3(-34.0, 0.7, -10.0) + o, mats.olive, Vector3(0, 0.2, 0))
	_occupy(Vector2(-34, -10) + o2, Vector2(2.4, 2.4))
	for k in 3:
		_cyl(0.35, 6.0, Vector3(-45.3, 0.35 + (k / 2) * 0.62, -13.3 + (k % 2) * 0.7 + (k / 2) * 0.35) + o, mats.metal, k < 2, Vector3(0, 0, PI / 2))
	_occupy(Vector2(-45.3, -12.8) + o2, Vector2(3.4, 1.2))
	for p0 in [Vector3(-38, 0, -11.5), Vector3(-36.5, 0, -11.5)]:
		var p: Vector3 = p0 + o
		_box(Vector3(1.2, 1.0, 1.0), p + Vector3.UP * 0.5, mats.brick)
		_batch(m_box, mats.wood, _bxf(Vector3(1.25, 0.12, 1.05), p + Vector3.UP * 0.06))
	for k in 6:
		var cn := Vector3(-31.5 - k * 0.9, 0, 2.6 - (k % 2) * 0.6) + o
		_batch(m_cone, mats.sign, Transform3D(Basis.from_scale(Vector3(0.18, 0.6, 0.18)), cn + Vector3.UP * 0.3), Color(0.95, 0.35, 0.05))


## Tower crane: lattice mast, jib, counter-jib with weights, and a load on the hook.
func _crane(base: Vector3) -> void:
	var y: Material = mats.yellow
	var hgt := 30.0
	var w := 1.0
	_box(Vector3(3.0, 0.8, 3.0), base + Vector3.UP * 0.4, mats.concrete)
	_occupy(Vector2(base.x, base.z), Vector2(2.0, 2.0))
	var legs := [Vector3(-w, 0, -w), Vector3(w, 0, -w), Vector3(w, 0, w), Vector3(-w, 0, w)]
	for l in legs:
		_rod(base + l + Vector3.UP * 0.8, base + l + Vector3.UP * hgt, 0.08, y)
	var seg := 2.5
	var k := 0.8
	while k < hgt - 0.1:
		for i in 4:
			var a: Vector3 = base + legs[i] + Vector3.UP * k
			var b: Vector3 = base + legs[(i + 1) % 4] + Vector3.UP * minf(k + seg, hgt)
			_rod(a, b, 0.04, y, false)
			_rod(a, base + legs[(i + 1) % 4] + Vector3.UP * k, 0.04, y, false)
		k += seg
	# collision for the bottom of the mast
	var body := StaticBody3D.new()
	body.set_meta(&"surface", &"stone")
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(2.2, 6.0, 2.2)
	cs.shape = sh
	body.add_child(cs)
	body.position = base + Vector3.UP * 3.0
	nav_region.add_child(body)
	# slewing unit and cab
	var top := base + Vector3.UP * hgt
	_batch(m_box, y, _bxf(Vector3(2.6, 1.2, 2.6), top + Vector3.UP * 0.6))
	_batch(m_box, y, _bxf(Vector3(1.6, 1.8, 1.8), top + Vector3(1.6, 0.4, 1.4)))
	_batch(m_box, mats.glass, _bxf(Vector3(1.62, 1.0, 1.82), top + Vector3(1.6, 0.6, 1.4)), Color(1, 1, 1), false)
	# jib out over the street (+x) and counter-jib (-x), slewed a little
	var yaw := 0.35
	var dir := Vector3(cos(yaw), 0, -sin(yaw))
	var side := Vector3(-dir.z, 0, dir.x)
	var j0 := top + Vector3.UP * 1.2
	var jl := 32.0
	for s in [-1.0, 1.0]:
		_rod(j0 + side * s * 0.6, j0 + dir * jl + side * s * 0.3, 0.05, y)
	_rod(j0 + Vector3.UP * 1.6, j0 + dir * jl + Vector3.UP * 0.2, 0.05, y)
	var d := 0.0
	while d < jl - 1.0:
		var f := d / jl
		var ww := lerpf(0.6, 0.3, f)
		var hh := lerpf(1.6, 0.2, f)
		_rod(j0 + dir * d + side * ww, j0 + dir * (d + 2.0) + Vector3.UP * lerpf(1.6, 0.2, (d + 2.0) / jl), 0.03, y, false)
		_rod(j0 + dir * d - side * ww, j0 + dir * d + Vector3.UP * hh, 0.03, y, false)
		d += 2.0
	_rod(top + Vector3.UP * 1.2, top + Vector3.UP * 6.0, 0.1, y)
	_rod(top + Vector3.UP * 6.0, j0 + dir * jl * 0.6 + Vector3.UP * 0.8, 0.03, mats.pole, false)
	_rod(top + Vector3.UP * 6.0, j0 - dir * 11.0, 0.03, mats.pole, false)
	for s in [-1.0, 1.0]:
		_rod(j0 + side * s * 0.6, j0 - dir * 12.0 + side * s * 0.6, 0.06, y)
	_batch(m_box, mats.concrete, _bxf(Vector3(3.0, 2.0, 1.8), j0 - dir * 10.5 + Vector3.DOWN * 0.8, -yaw + PI / 2))
	# hook and a bundle of steel beams swinging over the site
	var hook := j0 + dir * 19.0
	var bundle := Vector3(hook.x, 14.0, hook.z)
	_rod(hook, bundle + Vector3.UP * 1.2, 0.02, mats.pole, false)
	_batch(m_box, mats.metal_dark, _bxf(Vector3(0.4, 0.5, 0.4), bundle + Vector3.UP * 1.1))
	for i in 3:
		_batch(m_box, mats.metal, _bxf(Vector3(6.0, 0.3, 0.3), bundle + Vector3(0, 0, -0.35 + i * 0.35), 0.4))
	_emit(mats.red, j0 + dir * jl + Vector3.UP * 0.3, 0.15)
	_emit(mats.red, top + Vector3.UP * 6.1, 0.15)


## The Thorn pod: a glowing seed half-buried in its crater, one spine driven
## into the tower block behind it. The alien cache grows at the crater rim.
func _crash(o := Vector3.ZERO) -> void:
	var b := CRASH + o
	var ex := EDGE + o.x
	_occupy(Vector2(b.x, b.z), Vector2(9, 9))
	var gy := height_at(b.x, b.z)
	# pod body
	var pod := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 2.4
	cap.height = 9.0
	cs.shape = cap
	pod.add_child(cs)
	pod.position = Vector3(b.x + 1.0, gy + 1.2, b.z - 0.5)
	pod.rotation = Vector3(0.0, 0.5, 1.15)
	nav_region.add_child(pod)
	var impact_parts := Impact.new()
	var rind := Impact.skin()
	rind.set_shader_parameter("seam_color", Vector3(1.0,0.044,0.211))
	var tooth := impact_parts.quill()
	_deco_mesh(impact_parts.seed_case(), rind, Vector3.ZERO, Vector3.ONE, Vector3.ZERO, pod)
	for k in 7:
		var a := TAU * k / 7.0
		var so := Vector3(sin(a) * 1.8, rng.randf_range(-2.5, 2.5), cos(a) * 1.8)
		_deco_mesh(tooth, rind, so * 1.25, Vector3(0.45, rng.randf_range(2.0, 3.6), 0.45), Vector3(cos(a) * 1.2, 0, -sin(a) * 1.2), pod, false)
	# the spine into the building: from the pod up through the facade at x = EDGE
	var root := Vector3(b.x + 3.0, gy + 2.5, b.z - 1.5)
	var tip := Vector3(ex + 7.0, 18.5, -5.0 + o.z)
	var hit := root.lerp(tip, (ex - root.x) / (tip.x - root.x))
	for pair: Array in [[root,tip,1.9],[root+Vector3.BACK*2.0,Vector3(ex+2.0,9.0,3.0+o.z),0.8]]:
		var a: Vector3 = pair[0]
		var end: Vector3 = pair[1]
		var blade := impact_parts.harpoon(a.distance_to(end),pair[2])
		var spine := _deco_mesh(blade,rind,Vector3.ZERO,Vector3.ONE)
		spine.transform = _rod_xf(a,end,1.0).orthonormalized()
	# Split the root into fingers across the facade. The main spine still
	# owns the original capsule and the two fires stay in place.
	for k in 7:
		var a := TAU * k / 7.0
		var dir := Vector3(0, sin(a), cos(a))
		var fp := hit + Vector3.LEFT*0.378 + dir*0.628
		var fe := hit + Vector3.RIGHT*0.291 + dir*(1.47+rng.randf_range(2.5,5.0))
		var side := Vector3.RIGHT.cross(dir)
		_batch(tooth,rind,_rod_xf(fp,fe,0.389),Color.WHITE,false)
		var spur := fp.lerp(fe,0.397)
		_batch(tooth,rind,_rod_xf(spur,fe+side*1.17-dir*0.643,0.216),Color.WHITE,false)
	var spine_body := StaticBody3D.new()
	var scs := CollisionShape3D.new()
	var scap := CapsuleShape3D.new()
	scap.radius = 1.0
	scap.height = 6.0
	scs.shape = scap
	spine_body.add_child(scs)
	spine_body.transform = Transform3D(_rod_xf(root, root.lerp(tip, 0.25), 1.0).basis.orthonormalized(), root.lerp(tip, 0.13))
	nav_region.add_child(spine_body)
	# smaller spines through the crater
	for k in 9:
		var a := rng.randf() * TAU
		var r := rng.randf_range(3.5, 7.5)
		var p := Vector3(b.x + sin(a) * r, 0, b.z + cos(a) * r)
		p.y = height_at(p.x, p.z)
		var hgt := rng.randf_range(1.5, 3.8)
		var rot := Vector3(rng.randf_range(-0.5, 0.5), 0, rng.randf_range(-0.5, 0.5))
		var pose := Transform3D(Basis.from_euler(rot).scaled_local(Vector3(0.3,hgt,0.3)),p+Vector3.UP*hgt*0.4)
		_batch(tooth,rind,pose,Color.WHITE,false)
	var paths := []
	for k in 26:
		var a := rng.randf() * TAU
		var r := rng.randf_range(4.0, 13.0)
		var p := Vector3(b.x + sin(a) * r, 0, b.z + cos(a) * r)
		p.y = height_at(p.x, p.z) + 0.04
		if absf(p.z - b.z) > 15.5:
			continue
		var length := rng.randf_range(2.0,4.5)
		var yaw := a + rng.randf_range(-0.3,0.3)
		paths.append([Transform3D(Basis(Vector3.UP,yaw),p),length])
	if not paths.is_empty():
		_deco_mesh(impact_parts.runners(self,b,paths),rind,b,Vector3.ONE,Vector3.ZERO,null,false)
	_torn_wall(hit)
	_wreck_fire(Vector3(ex - 0.4, hit.y - 1.2, hit.z - 1.5))
	_wreck_fire(Vector3(b.x + 3.0, gy + 2.0, b.z + 3.5))
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.25, 0.6)
	l.light_energy = 2.6
	l.omni_range = 16.0
	l.position = Vector3(b.x, gy + 4.0, b.z)
	l.add_to_group("lamp")
	l.set_meta("base_energy", 2.6)
	l.set_meta("can_shadow", true)
	deco.add_child(l)
	var l2 := OmniLight3D.new()
	l2.light_color = Color(1.0, 0.3, 0.6)
	l2.light_energy = 1.6
	l2.omni_range = 12.0
	l2.position = tip.lerp(root, 0.2) + Vector3(-2.0, 0, 0)
	l2.add_to_group("lamp")
	l2.set_meta("base_energy", 1.6)
	deco.add_child(l2)
	var cp := Vector3(b.x - 5.5, 0, b.z + 4.5)
	_ammo_cache("alien", Vector3(cp.x, height_at(cp.x, cp.z), cp.z))


# Fracture the brick courses around the entry point. The plume trails up
# above the fire. Keep this seed independent of drops and street traffic.
func _torn_wall(hit: Vector3) -> void:
	var chips := RandomNumberGenerator.new()
	chips.seed = 3912
	_soot(hit + Vector3.UP*0.46, Vector3.LEFT, 5.23, 3.08)
	for row in range(-10,11):
		var y := row*0.272
		var r := sqrt(1.0 - pow(row/10.7,2))
		var left := 2.163*r + chips.randf_range(-0.31,0.372)
		var right := 2.385*r + chips.randf_range(-0.264,0.363)
		var center := hit + Vector3(-0.171,y,(right-left)*0.5)
		_batch(m_box,mats.hole,_bxf(Vector3(0.102,0.273,left+right),center),Color.WHITE,false)
		for side: float in [-1,1]:
			var edge := right if side>0 else -left
			var count := chips.randi_range(1,3)
			for k in count:
				var width := chips.randf_range(0.324,0.645)
				var depth := chips.randf_range(0.206,0.52) - k*0.079
				var p := hit + Vector3(-depth*0.38,y,edge + side*(0.402*k+0.057))
				var rot := Vector3(chips.randf_range(-0.24,0.24),chips.randf_range(-0.51,0.51),0)
				var xf := Transform3D(Basis.from_euler(rot).scaled_local(Vector3(depth,0.24,width)),p)
				_batch(m_box,mats.scorch if k==0 else mats.brick,xf,Color.WHITE,false)


## The north-east corner building came down into the junction: a rubble slope
## up to what is left of its first floor, wall stubs and burning wreckage.
func _ruin() -> void:
	var r := RUIN
	var fy := 4.6
	# what's left of the first floor, against the neighbours' walls
	_box(Vector3(7.0, 0.35, 9.0), Vector3(r.end.x - 3.5, fy - 0.17, r.position.y + 4.5), mats.concrete)
	for p in [Vector2(r.end.x - 6.6, r.position.y + 0.6), Vector2(r.end.x - 6.6, r.position.y + 8.4), Vector2(r.end.x - 0.6, r.position.y + 8.4)]:
		_box(Vector3(0.5, fy - 0.3, 0.5), Vector3(p.x, (fy - 0.3) / 2, p.y), mats.concrete)
	# fallen slab ramp from the rubble up onto it
	var rb := Vector3(r.end.x - 13.5, 0, r.position.y + 4.0)
	rb.y = height_at(rb.x, rb.z)
	_ramp(rb, Vector3(1, 0, 0), 6.5, fy - rb.y, 3.0, mats.concrete)
	_occupy(Vector2(rb.x + 3.0, rb.z), Vector2(4.0, 2.0))
	# low broken walls on the slab for cover
	_box(Vector3(0.35, 1.1, 2.4), Vector3(r.end.x - 6.6, fy + 0.55, r.position.y + 7.4), mats.brick)
	_box(Vector3(3.0, 0.9, 0.35), Vector3(r.end.x - 3.0, fy + 0.45, r.position.y + 8.8), mats.brick)
	# jagged facade remnants standing on the street side
	var rem := [[Vector3(r.position.x + 0.3, 0, r.position.y + 1.0), 9.5],
		[Vector3(r.end.x - 1.5, 0, r.end.y - 0.3), 7.5], [Vector3(r.end.x - 3.8, 0, r.end.y - 0.3), 3.5]]
	for e in rem:
		var p: Vector3 = e[0]
		var hh: float = e[1]
		var along_x := absf(p.z - r.end.y) < 1.0
		_box(Vector3(2.0 if along_x else 0.5, hh, 0.5 if along_x else 2.0), p + Vector3.UP * hh * 0.5, mats.brick)
	# broken floor slabs leaning in the rubble
	for k in 5:
		var p := Vector3(rng.randf_range(r.position.x + 1, r.end.x - 8), 0, rng.randf_range(r.position.y + 6, r.end.y - 1))
		p.y = height_at(p.x, p.z)
		_box(Vector3(rng.randf_range(2.0, 3.5), 0.3, rng.randf_range(1.5, 3.0)), p + Vector3.UP * 0.4, mats.concrete,
			Vector3(rng.randf_range(-0.5, 0.5), rng.randf() * TAU, rng.randf_range(-0.4, 0.4)))
	for k in 18:
		var p := Vector3(rng.randf_range(r.position.x, r.end.x), 0, rng.randf_range(r.position.y, r.end.y))
		p.y = height_at(p.x, p.z) + 0.4
		_rod(p, p + Vector3(rng.randf_range(-1, 1), rng.randf_range(0.5, 1.5), rng.randf_range(-1, 1)), 0.02, mats.metal_dark, false)
	# floor slabs still hanging off the neighbours' walls higher up
	for e in [[Vector3(r.end.x - 3.0, 8.4, r.position.y + 6.0), Vector3(0.0, 0.0, 0.5), Vector3(6.0, 0.35, 8.0)],
			[Vector3(r.position.x + 5.0, 11.8, r.position.y + 2.5), Vector3(-0.45, 0.0, 0.0), Vector3(8.0, 0.35, 5.0)],
			[Vector3(r.end.x - 2.5, 15.2, r.position.y + 9.0), Vector3(0.0, 0.0, 0.7), Vector3(5.0, 0.35, 6.0)]]:
		_batch(m_box, mats.concrete, Transform3D(Basis.from_euler(e[1]) * Basis.from_scale(e[2]), e[0]))
	_batch(m_box, mats.brick, _bxf(Vector3(0.5, 7.0, 6.0), Vector3(r.end.x - 0.25, 12.0, r.position.y + 3.0)))
	_wreck_fire(Vector3(r.position.x + 6.0, 1.8, r.position.y + 10.0))
	_wreck_fire(Vector3(r.end.x - 2.0, fy + 0.3, r.position.y + 2.0))


## Rubble chunks around craters, mounds and the ruin; litter on the streets.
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
	# dust and debris along building bases near damaged facades
	for k in 140:
		var p := Vector2(rng.randf_range(-58, 58), rng.randf_range(-58, 58))
		if _covered(p) or not _is_free(p, 0.6):
			continue
		var s := rng.randf_range(0.08, 0.35)
		var xf := Transform3D(Basis.from_euler(Vector3(rng.randf() * 0.4, rng.randf() * TAU, rng.randf() * 0.4)) * Basis.from_scale(Vector3(s * 2.0, s * 0.5, s * 1.4)), Vector3(p.x, height_at(p.x, p.y) + s * 0.15, p.y))
		_batch(chunk, mats.rubble, xf, Color(1, 1, 1), false)
	# hydrants and bins on the sidewalks
	for p in [Vector3(-15.6, 0, 15.8), Vector3(15.6, 0, -15.8), Vector3(28.5, 0, 15.5), Vector3(-28.5, 0, -15.5), Vector3(-15.5, 0, -28.6)]:
		p.y = height_at(p.x, p.z)
		_cyl(0.18, 0.75, p + Vector3.UP * 0.37, mats.hydrant, true)
		_emit(mats.hydrant, p + Vector3.UP * 0.8, 0.16)
