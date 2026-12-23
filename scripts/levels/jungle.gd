extends "res://scripts/arena.gd"
## Level: Jungle Outpost. The original Verdant Hold map: a bunker courtyard with
## two watchtowers, temple ruins, a crashed craft and a creek, ringed by jungle.

const RainKit = preload("res://scripts/environment/rain_kit.gd")
const Floodplain = preload("res://scripts/environment/floodplain.gd")
const Sedge = preload("res://scripts/environment/sedge.gd")
const Kestrel = preload("res://scripts/environment/kestrel.gd")
const Surfaces = preload("res://scripts/contact/surfaces.gd")
var site: Floodplain
# Isolation for matched visual QA. The game normally builds all three passes.
var _control := OS.get_cmdline_user_args().has("--jungle-pass=control")
var ground_pass := not _control and not OS.get_cmdline_user_args().has("--jungle-pass=plants")
var plant_pass := not _control and not OS.get_cmdline_user_args().has("--jungle-pass=ground")
var outpost_pass := ground_pass and plant_pass and not OS.get_cmdline_user_args().has("--jungle-pass=both")
var creek_pts: Array = []
var canopies: Array = []
var leaf_mats: Array = []
var frond_mat: ShaderMaterial
var fern_mat: ShaderMaterial
## What boots and bullets meet here and in the campaign zone (scripts/contact/).
var surfaces := Surfaces.new()


func _layout() -> void:
	_define_zones()
	_terrain()
	_bounds()
	_spawn_trails()
	_bunker()
	_towers()
	_ruins()
	_crash_site()
	_courtyard_cover()
	_barrels()
	_creek()
	_interior_trees()
	_rocks()
	_border_jungle()
	_grass()
	_ferns()


func _terrain_material() -> Material:
	return site.terrain() if ground_pass else super()


func _terrain() -> void:
	super()
	nav_region.get_child(-1).set_meta(&"surface", &"earth")


# A wide sheet without a collider is a floor laid over the terrain: the
# bunker's duty plates, and the campaign's landing pad.
func _box(size: Vector3, pos: Vector3, mat: Material, rot := Vector3.ZERO, collide := true, parent: Node = null) -> Node3D:
	if not collide and parent == null and size.y < 0.3 and minf(size.x, size.z) > 6.0:
		surfaces.plate(pos, size, &"deck")
	return super(size, pos, mat, rot, collide, parent)


func _kit_add(model: String, xf: Transform3D, cat: String) -> void:
	if plant_pass and site.collect(model, xf, cat):
		return
	super(model, xf, cat)


func _trail_segments() -> Array:
	var segments: Array = []
	for sp: Vector3 in spawn_points:
		segments.append([Vector2(sp.x, sp.z), Vector2(0, 6)])
	return segments


func _kit_flush() -> void:
	var trails_xz := _trail_segments()
	if ground_pass:
		site.contacts(self, trails_xz)
	if plant_pass:
		batch_cell = maxf(chunk_size, 40.0)
		site.plant(self, trails_xz)
	super()
	batch_cell = 0.0
	site = null  # release the temporary placement arrays


func _make_materials() -> void:
	site = Floodplain.new()
	for i in 3:
		canopies.append(Shaders.canopy_mesh(100 + i, 14))
	super()
	surfaces.paint(mats)
	if outpost_pass:
		fuel_finish = RainKit.fuel_shell()
	if plant_pass:
		grass_clumping = 1.0
		mats["sedge"] = Sedge.material()
	var leaf_cols := [[Color(0.1, 0.27, 0.06), Color(0.3, 0.5, 0.12)], [Color(0.13, 0.3, 0.05), Color(0.38, 0.52, 0.12)],
		[Color(0.06, 0.2, 0.07), Color(0.2, 0.4, 0.14)]]
	var tints := [Color(1, 1, 1), Color(1.05, 1.0, 0.85), Color(0.85, 0.95, 0.9)]
	for i in 3:
		var tex := Shaders.leaf_cluster_texture(31 + i, leaf_cols[i][0], leaf_cols[i][1])
		leaf_mats.append(Shaders.foliage_material(tex, tints[i], 1.0, 0.55))
	# Both frond palettes draw their leaflet colours from the global RNG.
	# Build them in the same order for every pass, before wave selection.
	frond_mat = Shaders.foliage_material(Shaders.frond_texture(Color(0.12, 0.3, 0.07), Color(0.32, 0.5, 0.14)), Color(1, 1, 1), 1.6, 0.6)
	fern_mat = Shaders.foliage_material(Shaders.frond_texture(Color(0.08, 0.24, 0.06), Color(0.24, 0.42, 0.1)), Color(1, 1, 1), 0.7, 0.5)


# ---------------------------------------------------------------- terrain

func _define_zones() -> void:
	flat_zones = [
		[Vector2(0, -2), 24.0], [Vector2(-27, 22), 11.0], [Vector2(27, -22), 11.0],
		[Vector2(-31, -29), 14.0], [Vector2(29, 27), 14.0],
	]
	var pts := [Vector3(55, 0, -12), Vector3(55, 0, 28), Vector3(-55, 0, 12), Vector3(-55, 0, -36),
		Vector3(8, 0, -55), Vector3(-34, 0, 55), Vector3(36, 0, 56), Vector3(42, 0, -52)]
	for p in pts:
		spawn_points.append(p)
		flat_zones.append([Vector2(p.x, p.z), 6.0])
	creek_pts = [Vector2(-75, 49), Vector2(-40, 43), Vector2(-20, 47), Vector2(0, 44), Vector2(18, 48), Vector2(40, 45), Vector2(75, 50)]
	hnoise.seed = 99
	hnoise.frequency = 0.03
	hnoise.fractal_octaves = 3
	hnoise2.seed = 7
	hnoise2.frequency = 0.12


func _creek_dist(p: Vector2) -> float:
	var d := 1e9
	for i in creek_pts.size() - 1:
		d = minf(d, _seg_dist(p, creek_pts[i], creek_pts[i + 1]))
	return d


func _raw_height(x: float, z: float) -> Array:
	var p := Vector2(x, z)
	var h := (hnoise.get_noise_2d(x, z) * 0.5 + 0.5) * 1.9 + hnoise2.get_noise_2d(x, z) * 0.18
	var mask := 1.0
	for fz in flat_zones:
		var d: float = p.distance_to(fz[0])
		mask = minf(mask, smoothstep(fz[1], fz[1] + 10.0, d))
	h *= mask
	var edge := maxf(absf(x), absf(z))
	if edge > half + 2.0:
		h += pow((edge - half - 2.0) / 18.0, 1.5) * 5.0
	var dc := _creek_dist(p)
	var bed := 1.0 - smoothstep(1.5, 4.5, dc)
	h = lerpf(h, -0.9, bed)
	var wet := 1.0 - smoothstep(2.5, 5.5, dc)
	# trodden trails from each jungle trail to the outpost, plus the courtyard clearing
	var path := 0.0
	if edge < half + 4.0:
		for sp in spawn_points:
			var d2 := _seg_dist(p, Vector2(sp.x, sp.z), Vector2(0, 6))
			path = maxf(path, (1.0 - smoothstep(1.0, 2.8, d2)) * 0.9)
		path = maxf(path, (1.0 - smoothstep(10.0, 19.0, p.distance_to(Vector2(0, 4)))) * 0.7)
		path = maxf(path, (1.0 - smoothstep(6.0, 11.0, p.distance_to(Vector2(-31, -29)))) * 0.6)
		path = maxf(path, (1.0 - smoothstep(7.0, 12.0, p.distance_to(Vector2(29, 27)))) * 0.75)
		path *= 0.75 + 0.5 * (hnoise2.get_noise_2d(x * 2.0, z * 2.0) * 0.5 + 0.5)
	return [h, clampf(path, 0.0, 1.0), wet]


func _spawn_trails() -> void:
	for p in spawn_points:
		_occupy(Vector2(p.x, p.z), Vector2(5, 5))
		var inward: Vector3 = (-p).normalized()
		var side := Vector3(-inward.z, 0, inward.x)
		for s in [-1.0, 1.0]:
			var post_pos: Vector3 = p + side * 3.2 * s + inward * 2.0
			_box(Vector3(0.6, 2.6, 0.6), post_pos + Vector3.UP * 1.3, mats.stone)
			_deco_mesh(m_box, mats.glyph, post_pos + Vector3.UP * 2.0 + inward * 0.31, Vector3(0.25, 0.3, 0.02),
				Vector3(0, atan2(-inward.x, -inward.z), 0), null, false)


# ---------------------------------------------------------------- outpost

func _bunker() -> void:
	var c: Material = mats.concrete
	var h := 3.6
	var cz := -2.0
	# 3 m doors with 3.0 m headers, narrower than DOOR_W: only the smaller
	# enemies path through them. Thick walls, flush roof, heavier parapet.
	var b := {"z": cz, "hx": 8.0, "hz": 6.0, "h": h, "t": 0.6, "mat": c, "door": 3.0, "side_door": 3.0, "header": 0.6,
		"roof_overhang": 0.0, "parapet_t": 0.4, "parapet_off": 0.1, "parapet_margin": 0.3}
	_occupy(Vector2(0, -7), Vector2(13, 13))
	var top := _shell(b)
	var stores := Vector3(5.5, 0.0, cz - 4.8)
	var table := Vector3(-3.0, 0.0, cz + 2.5)
	_trim().station(deco, b.merged({"stores": stores, "table": table}), "jungle")
	if outpost_pass:
		RainKit.survey(self, table)
	# floor slab
	var floor_mat := RainKit.duty_floor("jungle") if outpost_pass else Shaders.deck_material()
	if outpost_pass:
		floor_mat.set_shader_parameter("desk", Vector4(table.x, table.z - cz, 0.5, 1.25))
		floor_mat.set_shader_parameter("stores", Vector4(stores.x, stores.z - cz, 1.25, 0.5))
	_box(Vector3(16.0, 0.12, 12.0), Vector3(0, 0.06, cz), floor_mat, Vector3.ZERO, false)
	if outpost_pass:
		# The kit's three pairs of tread plates over the mud at the front door.
		surfaces.plate(Vector3(0, 0.04, cz + 7.63), Vector3(3.2, 0.08, 3.18), &"deck")
		# Its painted steel panels hang on the concrete either side of each
		# door, and right across the back.
		for s in [-1.0, 1.0]:
			surfaces.face(AABB(Vector3(4.69 * s - 2.45, 0.87, cz + 6.2), Vector3(4.9, 2.14, 0.2)), &"metal", 0.13)
			for side in [-8.3, 8.3]:
				surfaces.face(AABB(Vector3(side - 0.1, 0.87, cz + 3.69 * s - 1.45), Vector3(0.2, 2.14, 2.9)), &"metal", 0.13)
		surfaces.face(AABB(Vector3(-7.08, 0.82, cz - 6.4), Vector3(8.16, 2.31, 0.2)), &"metal", 0.12)
	_parapet(b, top, 2.7, 6.7)
	_roof_ramp(b, 5.0, top, mats.metal)
	_box(Vector3(1.3, 1.3, 1.3), Vector3(-6.2, 0.65, cz - 4.2), mats.crate)
	_box(Vector3(1.3, 1.3, 1.3), Vector3(-6.2, 1.95, cz - 4.2), mats.crate, Vector3(0, 0.3, 0))
	_box(Vector3(1.3, 1.3, 1.3), Vector3(-4.8, 0.65, cz - 4.4), mats.crate)
	_box(Vector3(2.5, 1.1, 1.0), stores + Vector3.UP * 0.55, mats.metal_dark)
	_box(Vector3(1.0, 1.1, 2.5), table + Vector3.UP * 0.55, mats.olive)
	# human ammo cache by the east wall
	_ammo_cache("human", Vector3(5.6, 0.12, cz + 1.2), PI / 2)
	_armory(cz - 6.0 + 0.3)
	_light(Vector3(0, h - 0.3, cz), Color(1.0, 0.85, 0.6), 1.6, 11.0, true)
	_light(Vector3(0, h - 0.2, cz + 6.6), Color(1.0, 0.7, 0.4), 1.2, 9.0)
	for s in [-1.0, 1.0]:
		_light(Vector3(8.6 * s, h - 0.2, cz), Color(1.0, 0.7, 0.4), 1.0, 8.0)
	_cyl(0.08, 6.0, Vector3(-6.5, top + 3.0, cz - 4.5), mats.metal, false)
	_deco_mesh(m_sph, Shaders.enemy_skin(Color(0.3, 0.05, 0.05), Color(1.0, 0.1, 0.05), 3.0), Vector3(-6.5, top + 6.1, cz - 4.5), Vector3.ONE * 0.12, Vector3.ZERO, null, false)
	_deco_mesh(m_cyl, mats.metal, Vector3(5.5, top + 1.0, cz + 3.5), Vector3(1.0, 0.1, 1.0), Vector3(0.6, 0.4, 0))
	_box(Vector3(1.2, 0.8, 1.2), Vector3(-3.5, top + 0.4, cz + 2.0), mats.metal_dark)


func _trim() -> FieldKit:
	return RainKit.new() if outpost_pass else FieldKit.new()


func _towers() -> void:
	_tower(Vector3(-27, 0, 16), Vector3(0, 0, -1), _trim())
	_tower(Vector3(27, 0, -16), Vector3(0, 0, 1), _trim())


func _courtyard_cover() -> void:
	_occupy(Vector2(0, 12), Vector2(14, 9))
	_sandbag_arc(Vector3(0, 0, 13), 6.5, -0.9, 0.9, 7)
	_sandbag_arc(Vector3(-14, 0, 2), 4.0, -PI * 0.75, -PI * 0.25, 4)
	_sandbag_arc(Vector3(14, 0, 2), 4.0, PI * 0.25, PI * 0.75, 4)
	_crate_stacks([Vector3(-9, 0, 10), Vector3(9.5, 0, 9), Vector3(-12, 0, -14), Vector3(13, 0, -12), Vector3(3, 0, 20), Vector3(-5, 0, 19)], true)
	for i in 2:
		var tp := Vector3(16, 1.3, -4 + i * 3.2)
		_cyl(1.2, 4.0, tp, mats.olive, true, Vector3(PI / 2, 0, 0))
	FieldKit.new().reservoir(deco, Vector3(16, 1.3, -2.4))
	_box(Vector3(2.0, 1.6, 1.4), Vector3(18.5, 0.8, 4.5), mats.metal_dark)
	_light(Vector3(18.5, 1.9, 4.5), Color(0.6, 1.0, 0.6), 0.6, 4.0)
	_occupy(Vector2(17, 0), Vector2(3.5, 6))
	for i in 3:
		_box(Vector3(3.0, 1.1, 0.6), Vector3(-17, 0.55, -6 + i * 5), mats.concrete, Vector3(0, PI / 2 + rng.randf_range(-0.2, 0.2), 0))
	_occupy(Vector2(-17, -1), Vector2(2, 8))
	# lamp posts around the courtyard
	_lamp_posts([Vector3(-11, 0, 15), Vector3(11, 0, 15), Vector3(-12, 0, -11), Vector3(12, 0, -10)], Color(1.0, 0.78, 0.5))


func _barrels() -> void:
	_barrels_at([Vector3(-10, 0, 6), Vector3(10.5, 0, 6.5), Vector3(14.5, 0, -8), Vector3(-24, 0, 12),
		Vector3(24, 0, -12), Vector3(26, 0, 22), Vector3(-26, 0, -20), Vector3(2, 0, -22)])


## Temple ruins on a raised platform centred on `base` (campaign zones place
## them elsewhere).
func _ruins(base := Vector3(-31, 0, -29)) -> void:
	_occupy(Vector2(base.x, base.z), Vector2(10, 10))
	var ph := 1.2
	_box(Vector3(12, ph, 12), base + Vector3(0, ph / 2, 0), mats.stone)
	_ramp(base + Vector3(6 + 4.5, 0, 2), Vector3(-1, 0, 0), 4.5, ph, 3.5, mats.stone)
	_ramp(base + Vector3(-2, 0, 6 + 4.5), Vector3(0, 0, -1), 4.5, ph, 3.5, mats.stone)
	_occupy(Vector2(base.x + 8, base.z + 2), Vector2(3, 2.5))
	_occupy(Vector2(base.x - 2, base.z + 8), Vector2(2.5, 3))
	var pillar_pos := [Vector3(-4.5, 0, -4.5), Vector3(0, 0, -4.8), Vector3(4.5, 0, -4.5), Vector3(-4.8, 0, 0),
		Vector3(-4.5, 0, 4.5), Vector3(4.5, 0, 4.5)]
	for i in pillar_pos.size():
		var h := rng.randf_range(2.0, 6.0)
		var pp: Vector3 = base + pillar_pos[i]
		_box(Vector3(1.1, h, 1.1), pp + Vector3.UP * (ph + h / 2), mats.stone)
		_box(Vector3(1.4, 0.3, 1.4), pp + Vector3.UP * (ph + h + 0.15), mats.stone)
		if rng.randf() < 0.6:
			_deco_mesh(m_box, mats.glyph, pp + Vector3(0, ph + 1.4, 0.56), Vector3(0.4, 0.5, 0.02), Vector3.ZERO, null, false)
		_deco_mesh(canopies[i % 3], fern_mat, pp + Vector3.UP * (ph + h + 0.35), Vector3(0.8, 0.35, 0.8))
		for v in rng.randi_range(1, 3):
			var vl := rng.randf_range(1.0, h * 0.8)
			_deco_mesh(m_cyl, mats.vine, pp + Vector3(rng.randf_range(-0.56, 0.56), ph + h - vl * 0.5, 0.57), Vector3(0.03, vl, 0.03), Vector3.ZERO, null, false)
	_box(Vector3(2.4, 1.0, 1.4), base + Vector3(0.5, ph + 0.5, 0.5), mats.stone)
	_deco_mesh(m_box, mats.glyph, base + Vector3(0.5, ph + 1.01, 0.5), Vector3(1.6, 0.02, 0.6), Vector3.ZERO, null, false)
	_light(base + Vector3(0.5, ph + 1.6, 0.5), Color(0.3, 1.0, 0.8), 1.2, 9.0)
	_box(Vector3(1.1, 1.1, 6.0), base + Vector3(9.5, 0.55, -6), mats.stone, Vector3(0, 0.5, 0.1))
	_box(Vector3(5.0, 2.6, 0.9), base + Vector3(-9, 1.3, 4), mats.stone, Vector3(0, 0.3, 0))
	_box(Vector3(3.5, 1.6, 0.9), base + Vector3(3, 0.8, -10), mats.stone, Vector3(0, -0.2, 0))
	_occupy(Vector2(base.x + 9.5, base.z - 6), Vector2(3, 3.5))
	_occupy(Vector2(base.x - 9, base.z + 4), Vector2(3, 2))
	_occupy(Vector2(base.x + 3, base.z - 10), Vector2(2.5, 1.5))


## The crashed cargo craft centred on `base`, its nose turned `yaw`, with the
## alien ammo cache grown out of it.
func _crash_site(base := Vector3(29, 0, 27), yaw := 0.55) -> void:
	_occupy(Vector2(base.x, base.z), Vector2(11, 9))
	var b := Basis(Vector3.UP, yaw)
	if ground_pass:
		site.soil.set_shader_parameter("impact", Vector4(base.x, base.z, b.z.x, b.z.z))
	else:
		_deco_mesh(m_cyl, mats.scorch, base + Vector3(0, 0.02, 0), Vector3(10, 0.02, 8), Vector3.ZERO, null, false)
	var fuselage := _box(Vector3(5.5, 4.0, 13.0), base + b * Vector3(0, 1.4, 0), mats.metal, Vector3(0, yaw, 0.12))
	if not outpost_pass:
		_old_freighter(fuselage)
	var cabin := _box(Vector3(4.5, 3.0, 4.5), base + b * Vector3(0.4, 0.9, -8.5), mats.metal_dark, Vector3(0.25, yaw, 0.2))
	var wing := _box(Vector3(9.0, 0.35, 3.2), base + b * Vector3(5.5, 1.6, 1.5), mats.metal_dark, Vector3(0, yaw, 0.35))
	var engine := _cyl(1.1, 3.6, base + b * Vector3(-4.0, 1.0, 3.0), mats.olive, true, Vector3(PI / 2, yaw, 0))
	var wreck := Kestrel.new()
	if outpost_pass:
		wreck.cargo(deco, fuselage, cabin, wing, engine)
	for i in 8:
		var dp := base + Vector3(rng.randf_range(-10, 10), 0, rng.randf_range(-8, 8))
		var ds := Vector3(rng.randf_range(0.6, 2.0), rng.randf_range(0.3, 1.2), rng.randf_range(0.6, 2.4))
		if absf(dp.x - base.x) < 4 and absf(dp.z - base.z) < 7:
			continue
		var chunk := _box(ds, dp + Vector3.UP * ds.y * 0.4, mats.metal_dark, Vector3(rng.randf() * 0.4, rng.randf() * TAU, rng.randf() * 0.4))
		if outpost_pass:
			wreck.shard(chunk, ds, i)
	if outpost_pass:
		wreck.mount(deco)
	# the Thorn have grown an ammo pod out of the wreck
	var pod_pos := base + b * Vector3(-5.5, 0, -3.0)
	_ammo_cache("alien", Vector3(pod_pos.x, height_at(pod_pos.x, pod_pos.z), pod_pos.z))
	var fire_pos := base + b * Vector3(0.4, 2.8, -8.0)
	_wreck_fire(fire_pos)


# Keep the original shell available to the ground and vegetation studies.
func _old_freighter(fuselage: Node3D) -> void:
	for s in [-1, 1]:
		for k in 6:
			var z := k*2.15 - 5.35
			_box(Vector3(0.09,3.9,0.18),Vector3(s*2.77,0,z),mats.metal_dark,Vector3.ZERO,false,fuselage)
			_box(Vector3(0.08,0.69,1.15),Vector3(s*2.78,0.85,z+0.75),mats.scorch,Vector3.ZERO,false,fuselage)
			_box(Vector3(0.08,0.07,0.48),Vector3(s*2.82,0.56,z+0.75),mats.lamp,Vector3.ZERO,false,fuselage)
	_box(Vector3(4.5,3.4,0.16),Vector3(0,0,6.52),mats.metal_dark,Vector3.ZERO,false,fuselage)
	for k in 8:
		_box(Vector3(3.9,0.24,0.085),Vector3(0,1.3-k*0.38,6.63),mats.olive,Vector3.ZERO,false,fuselage)


func _creek() -> void:
	# The sheet floods the band round the creek wherever the ground is lower.
	var band := Rect2(creek_pts[0], Vector2.ZERO)
	for p: Vector2 in creek_pts:
		band = band.expand(p)
	band = band.grow(6.0)
	surfaces.water(Rect2(-grid_half, floorf(band.position.y), grid_half * 2.0, ceilf(band.end.y) - floorf(band.position.y)), Floodplain.WATER_Y)
	if ground_pass:
		site.creek(self, creek_pts)
		# Draw the sheet before everything else that is see-through. Whatever
		# floats, burns or splashes over it is in front of it.
		(deco.get_child(-1) as MeshInstance3D).material_override.render_priority = -2
	else:
		mats.water.render_priority = -2
	for i in creek_pts.size() - 1:
		var a: Vector2 = creek_pts[i]
		var bpt: Vector2 = creek_pts[i + 1]
		if not ground_pass:
			var mid := (a + bpt) * 0.5
			var reach := a.distance_to(bpt)
			var ang := atan2(bpt.y - a.y, bpt.x - a.x)
			_deco_mesh(m_box, mats.water, Vector3(mid.x, -0.35, mid.y), Vector3(reach + 3.0, 0.02, 8.0), Vector3(0, -ang, 0), null, false)
		for k in 6:
			var t := rng.randf()
			var sp := a.lerp(bpt, t) + Vector2(rng.randf_range(-1, 1), rng.randf_range(-2.5, 2.5))
			_deco_mesh(m_rock, mats.rock, Vector3(sp.x, height_at(sp.x, sp.y) + 0.05, sp.y), Vector3(rng.randf_range(0.3, 0.8), 0.3, rng.randf_range(0.3, 0.8)), Vector3(0, rng.randf() * TAU, 0))
	# reeds along the banks
	var reeds: Array = []
	var cols: Array = []
	var flowering := []
	var copper := []
	var stands := 150 * (creek_pts.size() - 1)
	for i in stands:
		var seg := rng.randi() % (creek_pts.size() - 1)
		var a: Vector2 = creek_pts[seg]
		var b: Vector2 = creek_pts[seg + 1]
		var side := 1.0 if rng.randf() < 0.5 else -1.0
		var dirv := (b - a).normalized()
		var p := a.lerp(b, rng.randf()) + Vector2(-dirv.y, dirv.x) * side * rng.randf_range(2.8, 4.5)
		var s := rng.randf_range(1.4, 2.6)
		var scale_v := Vector3(s * 0.6, s, s * 0.6)
		var pos := Vector3(p.x, height_at(p.x, p.y) + 0.27 * s, p.y)
		var xf := Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(scale_v), pos)
		var tint := Color(0.25, 0.35, 0.12).lerp(Color(0.45, 0.45, 0.2), rng.randf())
		if plant_pass and i % 7 == (stands - 1) % 7:
			flowering.append(xf)
			copper.append(tint)
		else:
			reeds.append(xf)
			cols.append(tint)
	if not plant_pass:
		_multimesh(Shaders.grass_clump(0.55), mats.grass, reeds, cols, false, 2)
		return
	var rushes := Sedge.new()
	_multimesh(rushes.tuft(true), mats.sedge, reeds, cols, false, 2)
	_multimesh(rushes.tuft(true, true), mats.sedge, flowering, copper, false, 2)


func _rocks() -> void:
	for i in _count(26):
		var p := Vector2(rng.randf_range(-(half - 4), half - 4), rng.randf_range(-(half - 4), half - 4))
		if not _is_free(p, 2.0) or p.length() < 22.0 or _mask_at(path_mask, p.x, p.y) > 0.5:
			continue
		var s := rng.randf_range(0.8, 2.4)
		var body := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var sh := SphereShape3D.new()
		sh.radius = s * 0.85
		cs.shape = sh
		body.add_child(cs)
		body.position = Vector3(p.x, height_at(p.x, p.y) + s * 0.2, p.y)
		body.set_meta(&"surface", &"stone")
		nav_region.add_child(body)
		site.stones.append(Vector3(p.x, p.y, s))
		if use_kit:
			_kit_add("Rock_Medium_%d" % rng.randi_range(1, 3), Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * s * 0.75), body.position - Vector3.UP * s * 0.3), "rock")
		else:
			_deco_mesh(m_rock, mats.rock, Vector3.ZERO, Vector3(s * 1.2, s * 0.8, s), Vector3(rng.randf() * 0.3, rng.randf() * TAU, 0), body)
		_occupy(p, Vector2(s, s))


# ---------------------------------------------------------------- vegetation

func _canopy(parent: Node3D, pos: Vector3, cr: float) -> void:
	var v := rng.randi() % 3
	var yaw := rng.randf() * TAU
	if plant_pass:
		return  # The fig carries its own crown. Keep the level RNG in step.
	_deco_mesh(canopies[v], leaf_mats[v], pos, Vector3(cr, cr * 0.7, cr), Vector3(0, yaw, 0), parent)
	_deco_mesh(m_sph, mats.leaf_dark, pos + Vector3.DOWN * cr * 0.05, Vector3(cr * 0.62, cr * 0.38, cr * 0.62), Vector3.ZERO, parent, false)


func _tree(pos: Vector3, scale_f: float) -> void:
	var palm := rng.randf() < 0.3
	if use_kit and not palm:
		_kit_tree(pos, scale_f)
		return
	var h := rng.randf_range(10.0, 17.0) * scale_f
	var r := rng.randf_range(0.45, 0.75) * scale_f
	if palm:
		h = rng.randf_range(8.0, 12.0)
		r = 0.3
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = r
	sh.height = h + 2.0
	cs.shape = sh
	cs.position.y = h * 0.5 - 1.0
	body.add_child(cs)
	body.position = pos
	body.set_meta(&"surface", &"wood")
	nav_region.add_child(body)
	var bark: Material = mats.bark2 if palm else mats.bark
	var lean := Vector3(rng.randf_range(-0.05, 0.05), 0, rng.randf_range(-0.05, 0.05))
	if palm:
		site.palm(pos, lean, h, r)
	else:
		site.fig(pos, r, h / 13.0, atan2(lean.x, lean.z))
	if not plant_pass:
		_deco_mesh(m_trunk, bark, Vector3(0, h * 0.5 - 0.5, 0), Vector3(r, h + 1.0, r), lean, body)
	if palm:
		var crown := Vector3(-lean.z * h, h, lean.x * h)
		var fm := Shaders.frond_mesh(0.55) if not plant_pass else null
		for i in 10:
			var a := TAU * i / 10.0 + rng.randf() * 0.3
			var pitch := rng.randf_range(-0.15, 0.35)
			var sc := rng.randf_range(0.85, 1.1)
			if plant_pass:
				var turn := Basis(Vector3.UP, a) * Basis(Vector3.RIGHT, pitch)
				site.fronds.append(Transform3D(turn.scaled(Vector3.ONE * sc), pos + crown))
			else:
				_deco_mesh(fm, frond_mat, crown, Vector3(1.3, 4.0, 4.6) * sc, Vector3(pitch, a, 0), body)
		if not plant_pass:
			_deco_mesh(m_sph, mats.bark2, crown, Vector3.ONE * 0.45, Vector3.ZERO, body)
	else:
		for i in 4:
			var a := TAU * i / 4.0 + rng.randf() * 0.5
			if not plant_pass:
				_deco_mesh(m_box, bark, Vector3(sin(a) * r * 1.2, 0.6 * scale_f, cos(a) * r * 1.2), Vector3(0.18 * scale_f, 1.5 * scale_f, 1.6 * scale_f), Vector3(0, a, 0), body)
		var n := rng.randi_range(3, 5)
		for i in n:
			var cr := rng.randf_range(2.6, 4.4) * scale_f
			var off := Vector3(rng.randf_range(-2.5, 2.5), rng.randf_range(-1.2, 1.5), rng.randf_range(-2.5, 2.5)) * scale_f
			_canopy(body, Vector3(0, h, 0) + off, cr)
		for i in rng.randi_range(2, 5):
			var vl := rng.randf_range(3.0, 7.0)
			var vp := Vector3(rng.randf_range(-2.5, 2.5), h - 1.5 - vl * 0.5, rng.randf_range(-2.5, 2.5))
			if not plant_pass:
				_deco_mesh(m_cyl, mats.vine, vp, Vector3(0.04, vl, 0.04), Vector3.ZERO, body, false)
	tree_spots.append(Vector2(pos.x, pos.z))


func _interior_trees() -> void:
	var placed := 0
	var tries := 0
	while placed < _count(55) and tries < _count(2000):
		tries += 1
		var p := Vector2(rng.randf_range(-(half - 3), half - 3), rng.randf_range(-(half - 3), half - 3))
		if absf(p.x) < 20 and p.y > -24 and p.y < 24:
			continue
		if not _is_free(p, 2.5) or _mask_at(path_mask, p.x, p.y) > 0.45 or _creek_dist(p) < 4.5:
			continue
		var ok := true
		for t in tree_spots:
			if (t as Vector2).distance_to(p) < 6.0:
				ok = false
				break
		if not ok:
			continue
		_tree(Vector3(p.x, height_at(p.x, p.y), p.y), rng.randf_range(0.8, 1.25))
		_occupy(p, Vector2(1.2, 1.2))
		placed += 1


func _border_jungle() -> void:
	if use_kit:
		_border_kit()
		return
	var trunks: Array = []
	var cans: Array[Array] = [[], [], []]
	var cores: Array = []
	var bushes: Array[Array] = [[], [], []]
	var far := grid_half - 20.0
	for i in _count(560):
		var p := Vector2(rng.randf_range(-far, far), rng.randf_range(-far, far))
		var edge := maxf(absf(p.x), absf(p.y))
		if edge < half + 1.5:
			continue
		var gy := height_at(p.x, p.y)
		var h := rng.randf_range(12, 24)
		var r := rng.randf_range(0.5, 1.0)
		if plant_pass:
			site.border_fig(Vector3(p.x, gy, p.y), h, r)
		else:
			trunks.append(Transform3D(Basis().scaled(Vector3(r, h, r)), Vector3(p.x, gy + h * 0.5, p.y)))
		for k in rng.randi_range(2, 4):
			var cr := rng.randf_range(3.5, 6.0)
			var off := Vector3(rng.randf_range(-3, 3), rng.randf_range(-2, 2), rng.randf_range(-3, 3))
			var pos := Vector3(p.x, gy + h, p.y) + off
			var variety := rng.randi() % 3
			var angle := rng.randf() * TAU
			if not plant_pass:
				cans[variety].append(Transform3D(Basis(Vector3.UP, angle).scaled(Vector3(cr, cr * 0.7, cr)), pos))
				cores.append(Transform3D(Basis().scaled(Vector3(cr * 0.6, cr * 0.36, cr * 0.6)), pos))
	var steps := int(170 * half / HALF)
	for side in 4:
		for i in steps:
			var t := lerpf(-half - 3, half + 3, float(i) / steps)
			var d := half + rng.randf_range(0.5, 3.5)
			var p := Vector2(t, d)
			match side:
				1: p = Vector2(t, -d)
				2: p = Vector2(d, t)
				3: p = Vector2(-d, t)
			var near_spawn := false
			for sp in spawn_points:
				if Vector2(sp.x, sp.z).distance_to(p) < 6.0:
					near_spawn = true
			var br := rng.randf_range(1.8, 3.4) * (0.5 if near_spawn else 1.0)
			var form := rng.randi() % 3
			var shrub_basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(br, br * rng.randf_range(0.6, 1.0), br))
			var xf := Transform3D(shrub_basis, Vector3(p.x, height_at(p.x, p.y), p.y))
			if plant_pass:
				if form == 0:
					site.collect("Plant_1_Big", xf.scaled_local(Vector3.ONE * 0.72), "plant")
				else:
					site.collect("Bush_Common", xf, "bush")
			else:
				xf.origin.y += br * 0.35
				bushes[form].append(xf)
	if not plant_pass:
		_multimesh(m_trunk, mats.bark, trunks)
		_multimesh(m_sph, mats.leaf_dark, cores, [], false)
		for k in 3:
			_multimesh(canopies[k], leaf_mats[k], cans[k])
			_multimesh(canopies[(k + 1) % 3], leaf_mats[k], bushes[k], [], true)


func _grass() -> void:
	var blade := Sedge.new().tuft(false) if plant_pass else Shaders.grass_clump(0.55)
	var tufts: Array = []
	var cols: Array = []
	var target := int(_count(GRASS_BASE_COUNT) * GRASS_MAX_DENSITY * grass_scale)
	var tries := 0
	while tufts.size() < target and tries < target * 3:
		tries += 1
		var p := Vector2(rng.randf_range(-half, half), rng.randf_range(-half, half))
		if not _is_free(p, 0.3):
			continue
		var path := _mask_at(path_mask, p.x, p.y)
		if path > 0.55 and rng.randf() < 0.9:
			continue
		if _mask_at(wet_mask, p.x, p.y) > 0.75:
			continue
		var s := rng.randf_range(0.6, 1.6) * (1.0 - path * 0.4)
		var tuft_basis := Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, rng.randf_range(-0.25, 0.25))
		tufts.append(Transform3D(tuft_basis.scaled(Vector3(s, s, s)), Vector3(p.x, height_at(p.x, p.y) + 0.25 * s, p.y)))
		cols.append(Color(0.14, 0.3, 0.07).lerp(Color(0.4, 0.43, 0.14), rng.randf()))
	grass_total = tufts.size()
	grass_mm = _multimesh(blade, mats.sedge if plant_pass else mats.grass, tufts, cols, false, 2)
	if chunk_size > 0.0:
		grass_mms = last_mms


func _ferns() -> void:
	if use_kit:
		_undergrowth_kit()
		return
	var ferns: Array = []
	var spots: Array = tree_spots.duplicate()
	for i in _count(140):
		spots.append(Vector2(rng.randf_range(-half, half), rng.randf_range(-half, half)))
	for t in spots:
		for k in 3:
			var p: Vector2 = t + Vector2(rng.randf_range(-3.5, 3.5), rng.randf_range(-3.5, 3.5))
			if not _is_free(p, 0.5) or _mask_at(path_mask, p.x, p.y) > 0.4 or absf(p.x) > half or absf(p.y) > half:
				continue
			var s := rng.randf_range(0.7, 1.5)
			ferns.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s, s)), Vector3(p.x, height_at(p.x, p.y) + 0.05, p.y)))
			_mark_cover(p)
	if plant_pass:
		for xf: Transform3D in ferns:
			site.collect("Fern_1", xf, "plant")
	else:
		_multimesh(Shaders.fern_mesh(), fern_mat, ferns, [], true, 2)


# ---------------------------------------------------------------- stylized asset pack

func _kit_tree(pos: Vector3, scale_f: float) -> void:
	var model: String
	var cat: String
	var sc: float
	var r: float
	if rng.randf() < 0.55:
		model = "CommonTree_%d" % rng.randi_range(1, 5)
		cat = "tree"
		sc = rng.randf_range(1.9, 2.6) * scale_f
		r = 0.32 * sc
	else:
		model = "TwistedTree_%d" % rng.randi_range(1, 5)
		cat = "twisted"
		sc = rng.randf_range(0.75, 1.0) * scale_f
		r = 0.6 * sc
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = r
	sh.height = 12.0
	cs.shape = sh
	cs.position.y = 5.0
	body.add_child(cs)
	body.position = pos
	body.set_meta(&"surface", &"wood")
	nav_region.add_child(body)
	var xf := _ground_xf(Vector2(pos.x, pos.z), sc, 0.15)
	site.fig(pos, r, scale_f, xf.basis.get_euler().y)
	if not plant_pass:
		_kit_add(model, xf, cat)
	tree_spots.append(Vector2(pos.x, pos.z))


func _border_kit() -> void:
	var far := grid_half - 20.0
	for i in _count(430):
		var p := Vector2(rng.randf_range(-far, far), rng.randf_range(-far, far))
		var edge := maxf(absf(p.x), absf(p.y))
		if edge < half + 1.5:
			continue
		if rng.randf() < 0.65:
			_kit_add("CommonTree_%d" % rng.randi_range(1, 5), _ground_xf(p, rng.randf_range(2.2, 3.2), 0.2), "tree")
		else:
			_kit_add("TwistedTree_%d" % rng.randi_range(1, 5), _ground_xf(p, rng.randf_range(0.9, 1.25), 0.2), "twisted")
	# dense undergrowth wall along the playable edge
	var steps := int(150 * half / HALF)
	for side in 4:
		for i in steps:
			var t := lerpf(-half - 3, half + 3, float(i) / steps)
			var d := half + rng.randf_range(0.5, 3.5)
			var p := Vector2(t, d)
			match side:
				1: p = Vector2(t, -d)
				2: p = Vector2(d, t)
				3: p = Vector2(-d, t)
			var near_spawn := false
			for sp in spawn_points:
				if Vector2(sp.x, sp.z).distance_to(p) < 6.0:
					near_spawn = true
			var k := 0.5 if near_spawn else 1.0
			if rng.randf() < 0.6:
				_kit_add("Bush_Common", _ground_xf(p, rng.randf_range(1.5, 2.6) * k), "bush")
			else:
				_kit_add("Plant_1_Big", _ground_xf(p, rng.randf_range(1.3, 2.1) * k), "plant")


func _undergrowth_kit() -> void:
	var spots: Array = tree_spots.duplicate()
	for i in _count(160):
		spots.append(Vector2(rng.randf_range(-half, half), rng.randf_range(-half, half)))
	for t in spots:
		for k in 3:
			var p: Vector2 = t + Vector2(rng.randf_range(-4.0, 4.0), rng.randf_range(-4.0, 4.0))
			if not _is_free(p, 0.5) or _mask_at(path_mask, p.x, p.y) > 0.4 or absf(p.x) > half or absf(p.y) > half:
				continue
			var r := rng.randf()
			if r < 0.8:
				_mark_cover(p)
			if r < 0.35:
				_kit_add("Fern_1", _ground_xf(p, rng.randf_range(1.0, 1.8), 0.05), "plant")
			elif r < 0.55:
				_kit_add("Plant_1_Big", _ground_xf(p, rng.randf_range(0.8, 1.3), 0.05), "plant")
			elif r < 0.7:
				_kit_add("Plant_7_Big", _ground_xf(p, rng.randf_range(1.5, 2.5), 0.02), "plant")
			elif r < 0.8:
				_kit_add("Bush_Common_Flowers", _ground_xf(p, rng.randf_range(0.8, 1.2), 0.1), "bush")
			elif r < 0.9:
				_kit_add("Mushroom_Common" if rng.randf() < 0.6 else "Mushroom_Laetiporus", _ground_xf(p, rng.randf_range(0.8, 1.5), 0.02), "small")
			else:
				_kit_add("Clover_1", _ground_xf(p, rng.randf_range(0.8, 1.2), 0.02), "flower")
	# tall grass clumps and wildflowers across open ground
	var placed := 0
	var tries := 0
	while placed < int(_count(3200) * grass_scale) and tries < _count(12000):
		tries += 1
		var p := Vector2(rng.randf_range(-half, half), rng.randf_range(-half, half))
		if not _is_free(p, 0.4) or _mask_at(path_mask, p.x, p.y) > 0.5 or _mask_at(wet_mask, p.x, p.y) > 0.7:
			continue
		placed += 1
		var r := rng.randf()
		if r < 0.65:
			_kit_add("Grass_Common_Tall", _ground_xf(p, rng.randf_range(0.45, 0.85), 0.03), "grass")
		elif r < 0.92:
			_kit_add("Grass_Wispy_Tall", _ground_xf(p, rng.randf_range(0.45, 0.75), 0.03), "grass")
		else:
			_kit_add("Flower_3_Group" if rng.randf() < 0.5 else "Flower_4_Group", _ground_xf(p, rng.randf_range(0.45, 0.75), 0.03), "flower")
	# pebbles scattered along the trodden trails
	placed = 0
	tries = 0
	while placed < _count(500) and tries < _count(20000):
		tries += 1
		var p := Vector2(rng.randf_range(-half, half), rng.randf_range(-half, half))
		if _mask_at(path_mask, p.x, p.y) < 0.5 or not _is_free(p, 0.2):
			continue
		placed += 1
		_kit_add("Pebble_Round_%d" % rng.randi_range(1, 5), _ground_xf(p, rng.randf_range(0.8, 1.8), 0.02), "small")
