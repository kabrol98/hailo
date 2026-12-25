extends "res://scripts/arena.gd"
## Shared Meridian materials, batching, grid and lot queries for the builders.

const Cinders = preload("res://scripts/environment/cinders.gd")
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


## Rect from distances `a0..a1` along x and `b0..b1` along z, mirrored by sign.
func _rect_signed(sx: float, sz: float, a0: float, a1: float, b0: float, b1: float) -> Rect2:
	var xa := sx * a0
	var xb := sx * a1
	var za := sz * b0
	var zb := sz * b1
	return Rect2(minf(xa, xb), minf(za, zb), absf(xb - xa), absf(zb - za))


func _on_weak(_p: Vector2, _margin: float) -> bool:
	return false  # Only the Meridian campaign has collapsible floors.


func _covered(p: Vector2) -> bool:
	for r in solid_rects:
		if (r as Rect2).has_point(p):
			return true
	return false


## A lot close enough to the play area for roof clutter, shop fronts, fire
## escapes and burning floors.
func _near_lot(ctr: Vector2) -> bool:
	return maxf(absf(ctr.x), absf(ctr.y)) < 80.0


## A wall the player never sees (`fc` its centre at ground level, `n` its
## outward normal): far out and facing away from the district.
func _unseen_wall(fc: Vector3, n: Vector3) -> bool:
	return Vector2(fc.x, fc.z).dot(Vector2(n.x, n.z)) > 90.0


func _street_front(_fc: Vector3, _normal: Vector3) -> bool:
	return true
