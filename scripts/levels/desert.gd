extends "res://scripts/arena.gd"
## Level: Desert Relay. A walled relay station in a sandy basin ringed by
## canyon cliffs: a radio mast and dish on the roof, shipping containers and a
## stalled truck in the yard, sandstone ruins to the north-east, a dropship
## half-buried in a dune to the south-west and a dry riverbed along the north.
## The Thorn come in through eight canyon mouths.

const Canyon = preload("res://scripts/environment/canyon.gd")
const Salvage = preload("res://scripts/environment/salvage.gd")
const RelayKit = preload("res://scripts/environment/relay_kit.gd")
const Snags = preload("res://scripts/environment/snags.gd")
var canyon: Canyon
var scrubland: Snags

## Ground layers: sand, trodden trails, the cracked riverbed, cliff rock.
const DESERT_GROUND := {
	"hd_layers": {"grass": "sandy_gravel_02", "dirt": "rocky_trail_02", "mud": "mud_cracked_dry_03", "rock": "cliff_side"},
	"hd_params": {"grass_tint": Color(1.0, 0.97, 0.92), "grass_saturation": 1.0, "wet_amount": 0.0,
		"grass_tile": 0.3, "dirt_tile": 0.36, "mud_tile": 0.39, "mud_drift": 0.18, "rock_tile": 0.11},
	"proc_colors": {"grass": [Color(0.55, 0.42, 0.27), Color(0.76, 0.62, 0.42)],
		"dirt": [Color(0.38, 0.29, 0.2), Color(0.54, 0.43, 0.3)],
		"mud": [Color(0.5, 0.4, 0.28), Color(0.7, 0.58, 0.42)]},
	"proc_params": {"wet_amount": 0.0},
}

const STATION_Z := -3.0
var dust_grate: Vector3
const RUINS := Vector3(32, 0, -30)
const WRECK := Vector3(-30, 0, 28)

var wadi_pts: Array = []
var dune_noise := FastNoiseLite.new()
var cliff_noise := FastNoiseLite.new()
var m_cone: CylinderMesh


func _init() -> void:
	level_seed = 3307
	cover_color = Color(0.6, 0.48, 0.32)   # drifted sand instead of moss
	player_spawn = Vector3(0, 0.5, 9)


func _layout() -> void:
	_define_zones()
	_terrain()
	_bounds()
	_spawn_markers()
	_station()
	_towers()
	_yard()
	_ruins()
	_wreck()
	_wadi()
	_barrels()
	_rocks()
	_hoodoos()
	_dead_trees()
	_cacti()
	_scrub()
	_grass()


func _terrain_material() -> Material:
	var mat := Shaders.terrain_material(DESERT_GROUND, preload("res://scripts/environment/dunes.gdshaderinc"))
	mat.set_shader_parameter("sand", load("res://assets/environment/sand.png"))
	mat.set_shader_parameter("gravel", load("res://assets/environment/silt.png"))
	mat.set_shader_parameter("strata", load("res://assets/environment/strata.png"))
	canyon.ground = mat
	return mat


func _kit_flush() -> void:
	# Keep the shadow caster bounds local, including in wave maps.
	batch_cell = 32.0
	canyon.contacts(self, scrubland)
	canyon.build(self)
	canyon = null
	scrubland.build(self)
	scrubland = null
	batch_cell = 0.0
	super()


# ---------------------------------------------------------------- materials

func _make_hd_materials() -> void:
	super()
	var c := cover_color
	mats["stone"] = Shaders.hd_structure_material("sandstone_blocks_05", 0.32, Color(1.05, 1.0, 0.94), 0.45, 1.0, 0.0, 0.25, 1.0, c)
	mats["rock"] = Shaders.hd_structure_material("rock_boulder_cracked", 0.28, Color(1.0, 0.96, 0.92), 0.35, 1.0, 0.0, 0.15, 1.0, c)
	# desert-tan paint over the rusty metal and planks
	mats["metal"] = Shaders.hd_structure_material("green_metal_rust", 0.4, Color(1.9, 1.25, 0.78), 0.25, 1.0, 1.0, 0.25, 1.0, c)
	mats["olive"] = Shaders.hd_structure_material("green_metal_rust", 0.5, Color(1.75, 1.05, 0.7), 0.3, 1.0, 1.0, 0.25, 1.0, c)
	mats["crate"] = Shaders.hd_structure_material("weathered_planks", 0.9, Color(0.95, 0.8, 0.58), 0.2, 1.0, 0.0, 0.2, 1.0, c)
	mats["wood"] = Shaders.hd_structure_material("weathered_planks", 0.45, Color(1.05, 0.92, 0.78), 0.25, 1.0, 0.0, 0.3, 1.0, c)


func _make_procedural_materials() -> void:
	super()
	var c := cover_color
	mats["stone"] = Shaders.structure_material(Color(0.55, 0.44, 0.31), Color(0.72, 0.6, 0.44), 0.45, 0.25, 0.95, 0.0, 0.06, 6.0, c)
	mats["rock"] = Shaders.structure_material(Color(0.45, 0.3, 0.2), Color(0.66, 0.48, 0.32), 0.35, 0.45, 1.0, 0.0, 0.07, 8.0, c)
	mats["metal"] = Shaders.structure_material(Color(0.42, 0.36, 0.25), Color(0.58, 0.5, 0.36), 0.25, 0.4, 0.5, 0.6, 0.1, 2.0, c)
	mats["olive"] = Shaders.structure_material(Color(0.38, 0.33, 0.22), Color(0.52, 0.45, 0.31), 0.3, 0.5, 0.7, 0.3, 0.08, 2.5, c)
	mats["crate"] = Shaders.structure_material(Color(0.4, 0.32, 0.2), Color(0.55, 0.45, 0.3), 0.2, 0.5, 0.85, 0.0, 0.08, 4.0, c)
	mats["wood"] = Shaders.structure_material(Color(0.32, 0.24, 0.15), Color(0.5, 0.4, 0.27), 0.25, 0.7, 0.9, 0.0, 0.12, 6.0, c)


func _make_materials() -> void:
	canyon = Canyon.new()
	scrubland = Snags.new()
	m_cone = CylinderMesh.new()
	m_cone.top_radius = 0.0
	m_cone.bottom_radius = 1.0
	m_cone.height = 1.0
	m_cone.radial_segments = 8
	super()
	fuel_finish = RelayKit.fuel_shell()
	_std("dish", Color(0.82, 0.82, 0.8), 0.35, 0.6).cull_mode = BaseMaterial3D.CULL_DISABLED
	var cells := ShaderMaterial.new()
	cells.shader = preload("res://scripts/environment/solar.gdshader")
	cells.set_shader_parameter("dust", load("res://assets/environment/silt.png"))
	mats["solar"] = cells
	_std("tyre", Color(0.05, 0.05, 0.05), 0.9)
	_std("glass", Color(0.12, 0.15, 0.17), 0.08, 0.2)
	var canvas := ShaderMaterial.new()
	canvas.shader = preload("res://scripts/environment/canvas.gdshader")
	canvas.set_shader_parameter("dust", load("res://assets/environment/silt.png"))
	mats["canvas"] = canvas
	var beacon := StandardMaterial3D.new()
	beacon.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beacon.albedo_color = Color(4.0, 0.4, 0.2)
	mats["beacon"] = beacon
	kit_mat_override = {"rock": mats.rock}


## Dry the remaining wisps of grass to straw.
func _kit_cfg(cat: String) -> Array:
	var c: Array = KIT_CFG[cat].duplicate()
	if cat == "grass":
		c[2] = Color(1.3, 0.9, 0.85)
	return c


# ---------------------------------------------------------------- terrain

func _define_zones() -> void:
	flat_zones = [
		[Vector2(0, STATION_Z), 23.0], [Vector2(-24, -20), 9.0], [Vector2(24, 18), 9.0],
		[Vector2(RUINS.x, RUINS.z), 13.0], [Vector2(WRECK.x, WRECK.z), 12.0],
	]
	var pts := [Vector3(56, 0, -8), Vector3(56, 0, 30), Vector3(-56, 0, 6), Vector3(-56, 0, -34),
		Vector3(6, 0, -56), Vector3(-30, 0, 56), Vector3(34, 0, 56), Vector3(46, 0, -54)]
	for p in pts:
		spawn_points.append(p)
		flat_zones.append([Vector2(p.x, p.z), 6.0])
	wadi_pts = [Vector2(-75, -40), Vector2(-44, -47), Vector2(-14, -43), Vector2(12, -49), Vector2(40, -45), Vector2(75, -51)]
	dune_noise.seed = 41
	dune_noise.frequency = 0.022
	dune_noise.fractal_octaves = 3
	hnoise2.seed = 5
	hnoise2.frequency = 0.15
	cliff_noise.seed = 77
	cliff_noise.frequency = 0.035
	cliff_noise.fractal_octaves = 4


func _wadi_dist(p: Vector2) -> float:
	var d := 1e9
	for i in wadi_pts.size() - 1:
		d = minf(d, _seg_dist(p, wadi_pts[i], wadi_pts[i + 1]))
	return d


func _raw_height(x: float, z: float) -> Array:
	var p := Vector2(x, z)
	# dunes: long ridges stretched across the wind, plus small ripples
	var d := dune_noise.get_noise_2d(x * 0.7, z * 1.6) * 0.5 + 0.5
	var h := pow(d, 1.6) * 3.4 + hnoise2.get_noise_2d(x, z) * 0.12
	var mask := 1.0
	for fz in flat_zones:
		mask = minf(mask, smoothstep(fz[1], fz[1] + 10.0, p.distance_to(fz[0])))
	h *= mask
	# sand drifted up against the dropship's hull
	h += (1.0 - smoothstep(2.0, 8.0, p.distance_to(Vector2(WRECK.x - 4.5, WRECK.z + 3.0)))) * 1.7
	# dry riverbed
	var dw := _wadi_dist(p)
	h = lerpf(h, -0.6, 1.0 - smoothstep(2.0, 5.0, dw))
	var wet := 1.0 - smoothstep(3.0, 6.5, dw)
	# canyon walls all round, cut open behind each spawn point
	var edge := maxf(absf(x), absf(z))
	var cliff := smoothstep(HALF + 0.5, HALF + 7.0, edge)
	if cliff > 0.0:
		var gap := 0.0
		for sp in spawn_points:
			var dir := Vector2(sp.x, sp.z).normalized()
			if p.dot(dir) > 40.0:
				var across := absf(p.x * dir.y - p.y * dir.x)
				gap = maxf(gap, 1.0 - smoothstep(4.0, 9.0, across))
		var top := 15.0 + cliff_noise.get_noise_2d(x, z) * 7.0 + (edge - HALF) * 0.15
		h = lerpf(h, maxf(h, top * (1.0 - gap * 0.9)), cliff)
	# trodden tracks from each canyon mouth to the station, and the yard
	var path := 0.0
	if edge < HALF + 4.0:
		for sp in spawn_points:
			var d2 := _seg_dist(p, Vector2(sp.x, sp.z), Vector2(0, 8))
			path = maxf(path, (1.0 - smoothstep(1.2, 3.0, d2)) * 0.85)
		path = maxf(path, (1.0 - smoothstep(9.0, 17.0, p.distance_to(Vector2(0, 6)))) * 0.65)
		path *= 0.7 + 0.6 * (hnoise2.get_noise_2d(x * 2.0, z * 2.0) * 0.5 + 0.5)
	return [h, clampf(path, 0.0, 1.0), wet]


## Thorn growths mark where they come in: glowing spikes pushed up through the sand.
func _spawn_markers() -> void:
	var skin := Shaders.enemy_skin(Color(0.25, 0.08, 0.12), Color(1.0, 0.25, 0.5), 2.0)
	for p in spawn_points:
		_occupy(Vector2(p.x, p.z), Vector2(5, 5))
		var inward: Vector3 = (-p).normalized()
		var side := Vector3(-inward.z, 0, inward.x)
		for s in [-1.0, 1.0]:
			var base: Vector3 = p + side * 3.4 * s + inward * 2.0
			base.y = height_at(base.x, base.z)
			for k in 3:
				var off: Vector3 = side * s * (k * 0.45) - inward * (k * 0.3)
				var hgt := 2.6 - k * 0.7
				_deco_mesh(m_cone, skin, base + off + Vector3.UP * hgt * 0.45, Vector3(0.28, hgt, 0.28),
					Vector3(rng.randf_range(-0.25, 0.25), 0, s * rng.randf_range(0.1, 0.3)), null, false)


# ---------------------------------------------------------------- relay station

func _station() -> void:
	var c: Material = mats.concrete
	var h := 3.4
	var t := 0.5
	var hx := 8.0
	var hz := 5.5
	var z0 := STATION_Z - hz
	# a 3 m front door and 2.4 m side doors, narrower than DOOR_W: only the
	# smaller enemies path through them
	var b := {"z": STATION_Z, "hx": hx, "hz": hz, "h": h, "t": t, "mat": c, "door": 3.0, "side_door": 2.4, "header": 0.4}
	_occupy(Vector2(0, STATION_Z), Vector2(10, 8))
	var top := _shell(b)
	var radio := Vector3(-5.6, 0, STATION_Z + 3.4)
	var filters := Vector3(-7.0, 0, STATION_Z - 3.8)
	# Match the two access plates in RelayKit._awning.
	dust_grate = Vector3(0, 0.025, STATION_Z + hz + 1.67)
	RelayKit.new().station(deco, b.merged({"radio": radio, "filters": filters}), "desert")
	_box(Vector3(hx * 2, 0.12, hz * 2), Vector3(0, 0.06, STATION_Z), RelayKit.duty_floor("desert"), Vector3.ZERO, false)
	# back parapet leaves a gap where the ramp arrives
	_parapet(b, top, 3.4, 6.6)
	_roof_ramp(b, 5.0, top, mats.metal)
	# inside: weapons rack, ammo cache, radio desks
	_armory(z0 + t / 2)
	_ammo_cache("human", Vector3(6.4, 0.12, STATION_Z + 3.2), PI / 2)
	_comms_desk(radio.x, radio.z, RelayKit.signal_face(Color("eca84c")))
	_box(Vector3(0.9, 0.85, 2.6), filters + Vector3.UP * 0.43, mats.metal_dark)
	_light(Vector3(0, h - 0.3, STATION_Z), Color(1.0, 0.88, 0.68), 1.6, 11.0, true)
	_light(Vector3(-5.6, h - 0.3, STATION_Z + 3.2), Color(0.6, 0.85, 1.0), 0.7, 5.0)
	# canvas awning over the front door
	_awning(b, mats.canvas, Color(1.0, 0.75, 0.45), 1.1)
	# roof: radio mast, dish and solar panels
	_radio_mast(Vector3(-5.8, top, z0 + 1.6))
	_dish(Vector3(-1.5, top, STATION_Z + 2.6), 1.0, 20)
	for i in 4:
		var pz := STATION_Z - 2.6 + i * 1.5
		_box(Vector3(3.2, 0.06, 1.2), Vector3(4.2, top + 0.85, pz), mats.solar, Vector3(-0.45, 0, 0))
		_box(Vector3(0.1, 0.95, 0.1), Vector3(4.2, top + 0.475, pz + 0.2), mats.metal_dark, Vector3.ZERO, false)


func _towers() -> void:
	# ramps run in towards the station, over the flat ground
	_tower(Vector3(-24, 0, -20), Vector3(-1, 0, 0))
	_tower(Vector3(24, 0, 18), Vector3(1, 0, 0))


# ---------------------------------------------------------------- the yard

func _yard() -> void:
	# container stacks and a stalled truck give cover across the yard
	_container(Vector3(-15, 0, 6), 0.3, mats.olive)
	_container(Vector3(15.5, 0, -11), 1.45, mats.metal)
	_container(Vector3(-14, 0, -13), -0.15, mats.metal)
	_container(Vector3(-14, 2.6, -13), -0.05, mats.olive)
	_container(Vector3(17, 0, 7), 0.1, mats.metal)
	_truck(Vector3(-16, 0, 16), 1.2)
	# HESCO-style blast walls on the approaches
	_barrier(Vector3(-9, 0, 20), Vector3(-3, 0, 22))
	_barrier(Vector3(4, 0, 23), Vector3(10, 0, 20.5))
	_barrier(Vector3(-21, 0, -2), Vector3(-20, 0, 4))
	_barrier(Vector3(21, 0, -4), Vector3(22, 0, 2))
	_barrier(Vector3(-4, 0, -18), Vector3(4, 0, -19))
	_sandbag_arc(Vector3(0, 0, 13), 6.5, -0.9, 0.9, 7)
	_crate_stacks([Vector3(-9, 0, 11), Vector3(10, 0, 4), Vector3(-6, 0, -15), Vector3(12, 0, -16), Vector3(-21, 0, 8)])
	# fuel tanks and generator by the east wall
	for i in 2:
		_cyl(1.1, 4.0, Vector3(-11.5 + i * 2.6, 1.15, -7.5), mats.olive, true, Vector3(PI / 2, 0, 0))
	_occupy(Vector2(-10.2, -7.5), Vector2(3, 2.6))
	_box(Vector3(2.0, 1.5, 1.3), Vector3(11.5, 0.75, -6), mats.metal_dark)
	_light(Vector3(11.5, 1.75, -6), Color(0.6, 1.0, 0.6), 0.6, 4.0)
	_occupy(Vector2(11.5, -6), Vector2(1.5, 1.2))
	_lamp_posts([Vector3(-11, 0, 16), Vector3(12, 0, 14), Vector3(-12, 0, -16), Vector3(13, 0, -19)], Color(1.0, 0.8, 0.55))


## Stalled cargo truck: cab, flatbed with a canvas cover, six wheels.
func _truck(pos: Vector3, yaw: float) -> void:
	var b := Basis(Vector3.UP, yaw)
	var cab := _box(Vector3(2.3, 1.9, 2.0), pos + b * Vector3(0, 1.55, 2.6), mats.olive, Vector3(0, yaw, 0))
	_box(Vector3(2.0, 0.6, 0.06), Vector3(0, 0.45, 1.02), mats.glass, Vector3(-0.15, 0, 0), false, cab)
	var bed := _box(Vector3(2.4, 0.5, 4.6), pos + b * Vector3(0, 1.0, -0.9), mats.olive, Vector3(0, yaw, 0))
	_box(Vector3(2.5, 1.7, 4.4), Vector3(0, 1.1, 0), mats.canvas, Vector3.ZERO, true, bed)
	_box(Vector3(1.38, 0.65, 0.06), Vector3(0,-0.3,1.02), mats.tyre, Vector3.ZERO, false, cab)
	for k in 5:
		_box(Vector3(1.25,0.05,0.06), Vector3(0,-0.55+0.12*k,1.065), mats.metal_dark, Vector3.ZERO, false, cab)
	for s in [-1, 1]:
		_box(Vector3(0.045,0.59,1.33), Vector3(s*1.15,0.44,0.05), mats.glass, Vector3.ZERO, false, cab)
		_box(Vector3(0.28,0.16,0.045), Vector3(s*0.9,-0.28,1.02), mats.lamp, Vector3.ZERO, false, cab)
		for k in 5:
			_box(Vector3(0.048,1.78,0.09), Vector3(1.26*s,1.1,k-2.0), mats.metal_dark, Vector3.ZERO, false, bed)
	var wheel := m_cyl.duplicate() as CylinderMesh
	wheel.radial_segments = 32
	for z in [2.4, -0.4, -2.2]:
		for s in [-1.0, 1.0]:
			_deco_mesh(wheel, mats.tyre, pos + b * Vector3(s * 1.1, 0.5, z), Vector3(0.5, 0.35, 0.5), Vector3(0, yaw, PI / 2))
			_deco_mesh(wheel, mats.metal, pos + b * Vector3(s*1.28,0.5,z), Vector3(0.3,0.08,0.3),Vector3(0,yaw,PI/2))
	Salvage.new().truck(deco, Transform3D(b, pos))
	_occupy(Vector2(pos.x, pos.z), Vector2(3.5, 3.5))


## Row of sand-filled barrier cubes from `a` to `b`.
func _barrier(a: Vector3, b: Vector3) -> void:
	var n := int(ceil(a.distance_to(b) / 1.1))
	var yaw := atan2(b.x - a.x, b.z - a.z)
	for i in n + 1:
		var p := a.lerp(b, float(i) / maxf(n, 1))
		p.y = height_at(p.x, p.z)
		_box(Vector3(1.05, 1.35, 1.05), p + Vector3.UP * 0.67, mats.sandbag, Vector3(0, yaw, 0))
	var mid := (a + b) * 0.5
	_occupy(Vector2(mid.x, mid.z), Vector2(absf(b.x - a.x) * 0.5 + 1.0, absf(b.z - a.z) * 0.5 + 1.0))


func _barrels() -> void:
	_barrels_at([Vector3(-10, 0, 7), Vector3(11, 0, 8), Vector3(9.5, 0, -10), Vector3(-21, 0, -16),
		Vector3(21, 0, 14), Vector3(-25, 0, 24), Vector3(28, 0, -22), Vector3(-3, 0, -23)])


# ---------------------------------------------------------------- landmarks

## A sandstone temple platform: broken colonnade, a gateway and fallen drums.
## `base` defaults to the wave map's spot (the campaign zone places it too).
func _ruins(base := RUINS) -> void:
	_occupy(Vector2(base.x, base.z), Vector2(10, 8))
	var ph := 1.0
	_box(Vector3(14, ph, 10), base + Vector3(0, ph / 2, 0), mats.stone)
	_ramp(base + Vector3(-7 - 4.0, 0, 1.5), Vector3(1, 0, 0), 4.0, ph, 3.5, mats.stone)
	_ramp(base + Vector3(2, 0, 5 + 4.0), Vector3(0, 0, -1), 4.0, ph, 3.5, mats.stone)
	_occupy(Vector2(base.x - 9, base.z + 1.5), Vector2(2.5, 2.2))
	_occupy(Vector2(base.x + 2, base.z + 7), Vector2(2.2, 2.5))
	for row in [-3.2, 3.2]:
		for i in 5:
			var cp := base + Vector3(-5.2 + i * 2.6, 0, row)
			var hgt := rng.randf_range(1.2, 5.0) if rng.randf() < 0.6 and i < 4 else 5.2
			_cyl(0.5, hgt, cp + Vector3.UP * (ph + hgt / 2), mats.stone)
			if hgt > 5.0:
				_box(Vector3(1.3, 0.35, 1.3), cp + Vector3.UP * (ph + hgt + 0.17), mats.stone)
	# lintel across the intact pair at the east end
	_box(Vector3(1.3, 0.6, 7.7), base + Vector3(5.2, ph + 5.7, 0), mats.stone)
	# gateway at the foot of the south steps
	for s in [-1.0, 1.0]:
		_box(Vector3(1.2, 5.0, 1.2), base + Vector3(2.0 + s * 2.7, 2.5, 10.0), mats.stone)
	_box(Vector3(6.6, 1.0, 1.6), base + Vector3(2.0, 5.5, 10.0), mats.stone)
	_occupy(Vector2(base.x + 2, base.z + 10), Vector2(3.8, 1.5))
	# altar with Thorn glyphs
	_box(Vector3(2.2, 1.0, 1.4), base + Vector3(0, ph + 0.5, 0), mats.stone)
	_deco_mesh(m_box, mats.glyph, base + Vector3(0, ph + 1.01, 0), Vector3(1.5, 0.02, 0.6), Vector3.ZERO, null, false)
	_light(base + Vector3(0, ph + 1.6, 0), Color(0.3, 1.0, 0.8), 1.2, 9.0)
	# fallen column drums half sunk in the sand
	for k in 5:
		var fp := base + Vector3(rng.randf_range(-9, 9), 0, rng.randf_range(-8, 8))
		if absf(fp.x - base.x) < 7.5 and absf(fp.z - base.z) < 5.5:
			continue
		fp.y = height_at(fp.x, fp.z) + 0.35
		_cyl(0.5, rng.randf_range(1.2, 2.4), fp, mats.stone, true, Vector3(PI / 2, rng.randf() * TAU, 0))


## A dropship nose-down in a dune, still smoking. The Thorn grew an ammo pod
## out of the wreck. `base` defaults to the wave map's spot.
func _wreck(base := WRECK) -> void:
	_occupy(Vector2(base.x, base.z), Vector2(10, 9))
	var yaw := -0.7
	var b := Basis(Vector3.UP, yaw)
	canyon.ground.set_shader_parameter("impact", Vector2(base.x, base.z))
	var fuselage := _box(Vector3(5.0, 3.4, 12.0), base + b * Vector3(0, 1.1, 0), mats.metal, Vector3(0.18, yaw, -0.1))
	var cockpit := _box(Vector3(4.0, 2.6, 3.5), base + b * Vector3(0.3, 0.4, 7.0), mats.metal_dark, Vector3(0.45, yaw, -0.15))
	var wing := _box(Vector3(10.0, 0.35, 3.0), base + b * Vector3(-4.0, 1.9, -1.0), mats.metal_dark, Vector3(0, yaw, -0.3))
	var stump := _box(Vector3(3.0, 0.3, 2.4), base + b * Vector3(5.5, 0.6, -0.5), mats.metal_dark, Vector3(0.2, yaw + 0.5, 0.5))
	var engines: Array[Transform3D] = []
	for s in [-1.0, 1.0]:
		var engine := _cyl(0.9, 2.8, base + b * Vector3(s * 1.9, 2.2, -6.5), mats.olive, true, Vector3(PI / 2 + 0.18, yaw, 0))
		engines.append(engine.transform)
	Salvage.new().wreck(deco, fuselage, cockpit, wing, stump, engines, false)
	for i in 7:
		var dp := base + Vector3(rng.randf_range(-10, 10), 0, rng.randf_range(-8, 8))
		if absf(dp.x - base.x) < 4 and absf(dp.z - base.z) < 6:
			continue
		var ds := Vector3(rng.randf_range(0.6, 2.0), rng.randf_range(0.3, 1.0), rng.randf_range(0.6, 2.2))
		dp.y = height_at(dp.x, dp.z)
		_box(ds, dp + Vector3.UP * ds.y * 0.3, mats.metal_dark, Vector3(rng.randf() * 0.4, rng.randf() * TAU, rng.randf() * 0.4))
	var pod_pos := base + b * Vector3(5.0, 0, 3.5)
	_ammo_cache("alien", Vector3(pod_pos.x, height_at(pod_pos.x, pod_pos.z), pod_pos.z))
	_wreck_fire(base + b * Vector3(0.0, 3.0, -5.5))


## Dry riverbed: cracked mud and pebbles.
func _wadi() -> void:
	for i in wadi_pts.size() - 1:
		var a: Vector2 = wadi_pts[i]
		var c: Vector2 = wadi_pts[i + 1]
		for k in 5:
			var sp := a.lerp(c, rng.randf()) + Vector2(rng.randf_range(-1, 1), rng.randf_range(-2.2, 2.2))
			if absf(sp.x) > half or absf(sp.y) > half:
				continue
			_deco_mesh(m_rock, mats.rock, Vector3(sp.x, height_at(sp.x, sp.y) + 0.05, sp.y),
				Vector3(rng.randf_range(0.3, 0.7), 0.25, rng.randf_range(0.3, 0.7)), Vector3(0, rng.randf() * TAU, 0))


# ---------------------------------------------------------------- rocks & plants

## Whether scatter may go at `p` (a campaign zone keeps it off cliffs; the
## wave map takes everywhere the other checks allow).
func _ground_ok(_p: Vector2) -> bool:
	return true


func _rocks() -> void:
	for i in _count(30):
		var p := Vector2(rng.randf_range(-(half - 4), half - 4), rng.randf_range(-(half - 4), half - 4))
		if not _is_free(p, 2.0) or p.length() < 22.0 or _mask_at(path_mask, p.x, p.y) > 0.5 or not _ground_ok(p):
			continue
		var s := rng.randf_range(0.8, 2.6)
		var body := StaticBody3D.new()
		body.set_meta(&"surface", &"stone")
		var cs := CollisionShape3D.new()
		var sh := SphereShape3D.new()
		sh.radius = s * 0.85
		cs.shape = sh
		body.add_child(cs)
		body.position = Vector3(p.x, height_at(p.x, p.y) + s * 0.2, p.y)
		nav_region.add_child(body)
		# The kit used a random model and yaw, the fallback a pitch and yaw.
		# Keep those draws so the next site and all subsequent cover match.
		var form := rng.randi_range(1, 3) - 1 if use_kit else mini(2, int(rng.randf() * 3))
		canyon.boulder(self, body.position, s, rng.randf() * TAU, form)
		_occupy(p, Vector2(s, s))
	# scree along the foot of the cliffs
	for i in int(160 * half / HALF):
		var t := rng.randf_range(-half, half)
		var d := half - rng.randf_range(0.5, 3.0)
		var p := [Vector2(t, d), Vector2(t, -d), Vector2(d, t), Vector2(-d, t)][i % 4] as Vector2
		var near_spawn := false
		for sp in spawn_points:
			if Vector2(sp.x, sp.z).distance_to(p) < 8.0:
				near_spawn = true
		if near_spawn:
			continue
		var s := rng.randf_range(0.4, 1.3)
		if use_kit:
			_kit_add("Rock_Medium_%d" % rng.randi_range(1, 3), _ground_xf(p, s * 0.6, s * 0.2), "rock")
		else:
			_deco_mesh(m_rock, mats.rock, Vector3(p.x, height_at(p.x, p.y), p.y), Vector3(s, s * 0.6, s), Vector3(0, rng.randf() * TAU, 0))


## Wind-carved rock pillars: tall cover out in the open.
func _hoodoos() -> void:
	var placed := 0
	var tries := 0
	while placed < _count(5) and tries < _count(400):
		tries += 1
		var p := Vector2(rng.randf_range(-(half - 10), half - 10), rng.randf_range(-(half - 10), half - 10))
		if p.length() < 26.0 or not _is_free(p, 4.0) or _mask_at(path_mask, p.x, p.y) > 0.3 or _wadi_dist(p) < 6.0 or not _ground_ok(p):
			continue
		placed += 1
		var gy := height_at(p.x, p.y)
		var hgt := rng.randf_range(4.5, 7.5)
		var body := StaticBody3D.new()
		body.set_meta(&"surface", &"stone")
		var cs := CollisionShape3D.new()
		var sh := CylinderShape3D.new()
		sh.radius = 1.3
		sh.height = hgt
		cs.shape = sh
		cs.position.y = hgt * 0.5
		body.add_child(cs)
		body.position = Vector3(p.x, gy, p.y)
		nav_region.add_child(body)
		var w := rng.randf_range(1.6, 2.1)
		var strike := Vector3(rng.randf(), rng.randf(), rng.randf()) * TAU
		canyon.stack(self, body.position, hgt, w, strike)
		_occupy(p, Vector2(2.2, 2.2))


func _dead_trees() -> void:
	var placed := 0
	var tries := 0
	while placed < _count(16) and tries < _count(1500):
		tries += 1
		var p := Vector2(rng.randf_range(-(half - 4), half - 4), rng.randf_range(-(half - 4), half - 4))
		if p.length() < 24.0 or not _is_free(p, 2.5) or _mask_at(path_mask, p.x, p.y) > 0.4 or not _ground_ok(p):
			continue
		var ok := true
		for t in tree_spots:
			if (t as Vector2).distance_to(p) < 9.0:
				ok = false
				break
		if not ok:
			continue
		placed += 1
		var pos := Vector3(p.x, height_at(p.x, p.y), p.y)
		var body := StaticBody3D.new()
		body.set_meta(&"surface", &"wood")
		var cs := CylinderShape3D.new()
		var col := CollisionShape3D.new()
		cs.radius = 0.35
		cs.height = 6.0
		col.shape = cs
		col.position.y = 3.0
		body.add_child(col)
		body.position = pos
		nav_region.add_child(body)
		if use_kit:
			scrubland.snag(rng.randi_range(1, 5), _ground_xf(p, rng.randf_range(0.7, 1.05), 0.06))
		else:
			# Preserve the old height, lean and three draws per fallen limb
			# so all subsequent cover still has the same seed and positions.
			var h := rng.randf_range(4.0, 6.5)
			var yaw := rng.randf() * TAU
			var limbs := rng.randi_range(2, 4)
			for k in limbs * 3:
				rng.randf()
			scrubland.snag(limbs, Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * (h / 6.0)), pos))
		tree_spots.append(p)
		_occupy(p, Vector2(1.0, 1.0))


## Columnar cacti with one to three arms.
func _cacti() -> void:
	var placed := 0
	var tries := 0
	while placed < _count(34) and tries < _count(3000):
		tries += 1
		var p := Vector2(rng.randf_range(-(half - 3), half - 3), rng.randf_range(-(half - 3), half - 3))
		if p.length() < 20.0 or not _is_free(p, 1.0) or _mask_at(path_mask, p.x, p.y) > 0.35 or _mask_at(wet_mask, p.x, p.y) > 0.5 \
				or not _ground_ok(p):
			continue
		placed += 1
		var hgt := rng.randf_range(1.6, 4.2)
		var body := StaticBody3D.new()
		body.set_meta(&"surface", &"wood")
		var col := CollisionShape3D.new()
		var cs := CylinderShape3D.new()
		cs.radius = 0.35
		cs.height = hgt
		col.shape = cs
		col.position.y = hgt * 0.5
		body.add_child(col)
		body.position = Vector3(p.x, height_at(p.x, p.y) - 0.1, p.y)
		body.rotation.y = rng.randf() * TAU
		nav_region.add_child(body)
		var r := rng.randf_range(0.28, 0.38)
		scrubland.cane(body, Vector3(0, hgt * 0.5, 0), Vector3.ZERO, r, hgt)
		if hgt > 2.4:
			for k in rng.randi_range(1, 3):
				var side := 1.0 if k % 2 == 0 else -1.0
				var y := rng.randf_range(hgt * 0.35, hgt * 0.6)
				var up := rng.randf_range(0.7, 1.4)
				var ar := r * 0.75
				var a := Basis(Vector3.UP, k * 1.9)
				# elbow out, then up; each with a matching collider, so enemies
				# (and the navmesh) go round the arms instead of through them
				var elbow_pos := a * Vector3(side * (r + 0.3), y, 0)
				var elbow_rot := a.get_euler() + Vector3(0, 0, PI / 2)
				var arm_pos := a * Vector3(side * (r + 0.55), y + up * 0.5, 0)
				scrubland.cane(body, elbow_pos, elbow_rot, ar, 0.7)
				scrubland.cane(body, arm_pos, a.get_euler(), ar, up)
				_cactus_arm_collider(body, elbow_pos, elbow_rot, ar, 0.7)
				_cactus_arm_collider(body, arm_pos, a.get_euler(), ar, up)
		_occupy(p, Vector2(0.8, 0.8))


## A capsule collider matching the round caps on each cactus arm.
func _cactus_arm_collider(body: StaticBody3D, pos: Vector3, rot: Vector3, radius: float, length: float) -> void:
	var shape := CapsuleShape3D.new()
	shape.radius = radius
	shape.height = maxf(length, radius * 2.0)
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position = pos
	col.rotation = rot
	body.add_child(col)


## Dry bushes and tufts of straw-coloured grass.
func _scrub() -> void:
	var spots: Array = tree_spots.duplicate()
	for i in _count(90):
		spots.append(Vector2(rng.randf_range(-half, half), rng.randf_range(-half, half)))
	for t in spots:
		for k in 2:
			var p: Vector2 = t + Vector2(rng.randf_range(-3.0, 3.0), rng.randf_range(-3.0, 3.0))
			if not _is_free(p, 0.5) or _mask_at(path_mask, p.x, p.y) > 0.4 or absf(p.x) > half or absf(p.y) > half or not _ground_ok(p):
				continue
			var scale_m := rng.randf_range(0.6, 1.1) if use_kit else rng.randf_range(0.5, 1.0)
			scrubland.scrub(_ground_xf(p, scale_m, 0.02))
	if not use_kit:
		return
	var placed := 0
	var tries := 0
	while placed < int(_count(1100) * grass_scale) and tries < _count(8000):
		tries += 1
		var p := Vector2(rng.randf_range(-half, half), rng.randf_range(-half, half))
		if not _is_free(p, 0.4) or _mask_at(path_mask, p.x, p.y) > 0.4 or _mask_at(wet_mask, p.x, p.y) > 0.6 or not _ground_ok(p):
			continue
		# clumps: denser in the dune hollows, thin on the crests
		if rng.randf() < height_at(p.x, p.y) * 0.18:
			continue
		placed += 1
		var model := "Grass_Wispy_Short" if rng.randf() < 0.6 else "Grass_Wispy_Tall"
		_kit_add(model, _ground_xf(p, rng.randf_range(0.35, 0.7), 0.03), "grass")


## Sparse procedural grass blades, sun-bleached.
func _grass() -> void:
	var blade := Shaders.grass_clump(0.45)
	var tufts: Array = []
	var cols: Array = []
	var target := int(_count(GRASS_BASE_COUNT) * GRASS_MAX_DENSITY * 0.3 * grass_scale)
	var tries := 0
	while tufts.size() < target and tries < target * 4:
		tries += 1
		var p := Vector2(rng.randf_range(-half, half), rng.randf_range(-half, half))
		if not _is_free(p, 0.3) or _mask_at(path_mask, p.x, p.y) > 0.4 or _mask_at(wet_mask, p.x, p.y) > 0.6 or not _ground_ok(p):
			continue
		if rng.randf() < height_at(p.x, p.y) * 0.22:
			continue
		var s := rng.randf_range(0.5, 1.3)
		var basis := Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, rng.randf_range(-0.35, 0.35))
		tufts.append(Transform3D(basis.scaled(Vector3(s, s, s)), Vector3(p.x, height_at(p.x, p.y) + 0.2 * s, p.y)))
		cols.append(Color(0.52, 0.44, 0.26).lerp(Color(0.72, 0.62, 0.38), rng.randf()))
	grass_total = tufts.size()
	grass_mm = _multimesh(blade, mats.grass, tufts, cols, false, 2)
	if chunk_size > 0.0:
		grass_mms = last_mms
