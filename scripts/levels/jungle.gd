extends "res://scripts/arena.gd"
## Level: Jungle Outpost. The original Verdant Hold map: a bunker courtyard with
## two watchtowers, temple ruins, a crashed craft and a creek, ringed by jungle.

var creek_pts: Array = []
var canopies: Array = []
var leaf_mats: Array = []
var frond_mat: ShaderMaterial
var fern_mat: ShaderMaterial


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


func _make_materials() -> void:
	for i in 3:
		canopies.append(Shaders.canopy_mesh(100 + i, 14))
	super()
	var leaf_cols := [[Color(0.1, 0.27, 0.06), Color(0.3, 0.5, 0.12)], [Color(0.13, 0.3, 0.05), Color(0.38, 0.52, 0.12)],
		[Color(0.06, 0.2, 0.07), Color(0.2, 0.4, 0.14)]]
	var tints := [Color(1, 1, 1), Color(1.05, 1.0, 0.85), Color(0.85, 0.95, 0.9)]
	for i in 3:
		var tex := Shaders.leaf_cluster_texture(31 + i, leaf_cols[i][0], leaf_cols[i][1])
		leaf_mats.append(Shaders.foliage_material(tex, tints[i], 1.0, 0.55))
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
	if edge > HALF + 2.0:
		h += pow((edge - HALF - 2.0) / 18.0, 1.5) * 5.0
	var dc := _creek_dist(p)
	var bed := 1.0 - smoothstep(1.5, 4.5, dc)
	h = lerpf(h, -0.9, bed)
	var wet := 1.0 - smoothstep(2.5, 5.5, dc)
	# trodden trails from each jungle trail to the outpost, plus the courtyard clearing
	var path := 0.0
	if edge < HALF + 4.0:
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
	var t := 0.6
	var cz := -2.0
	_occupy(Vector2(0, -7), Vector2(13, 13))
	_box(Vector3(16.6, h, t), Vector3(0, h / 2, cz - 6), c)
	for s in [-1.0, 1.0]:
		_box(Vector3(6.5, h, t), Vector3(4.75 * s, h / 2, cz + 6), c)
		_box(Vector3(t, h, 4.5), Vector3(8 * s, h / 2, cz - 3.75), c)
		_box(Vector3(t, h, 4.5), Vector3(8 * s, h / 2, cz + 3.75), c)
		_box(Vector3(t, 0.9, 3.0), Vector3(8 * s, h - 0.45, cz), c)
	_box(Vector3(3.0, 0.9, t), Vector3(0, h - 0.45, cz + 6), c)
	# floor slab and roof
	_box(Vector3(16.0, 0.12, 12.0), Vector3(0, 0.06, cz), mats.concrete, Vector3.ZERO, false)
	_box(Vector3(16.6, 0.4, 12.6), Vector3(0, h + 0.2, cz), c)
	var top := h + 0.4
	_box(Vector3(16.6, 0.9, 0.4), Vector3(0, top + 0.45, cz + 6.1), c)
	for s in [-1.0, 1.0]:
		_box(Vector3(0.4, 0.9, 12.6), Vector3(8.1 * s, top + 0.45, cz), c)
	_box(Vector3(11.0, 0.9, 0.4), Vector3(-2.8, top + 0.45, cz - 6.1), c)
	_box(Vector3(1.6, 0.9, 0.4), Vector3(7.5, top + 0.45, cz - 6.1), c)
	_ramp(Vector3(5.0, 0, cz - 6.3 - 10.0), Vector3(0, 0, 1), 10.0, top, 3.0, mats.metal)
	_occupy(Vector2(5, cz - 11.5), Vector2(2.5, 6))
	_box(Vector3(1.3, 1.3, 1.3), Vector3(-6.2, 0.65, cz - 4.2), mats.crate)
	_box(Vector3(1.3, 1.3, 1.3), Vector3(-6.2, 1.95, cz - 4.2), mats.crate, Vector3(0, 0.3, 0))
	_box(Vector3(1.3, 1.3, 1.3), Vector3(-4.8, 0.65, cz - 4.4), mats.crate)
	_box(Vector3(2.5, 1.1, 1.0), Vector3(5.5, 0.55, cz - 4.8), mats.metal_dark)
	_box(Vector3(1.0, 1.1, 2.5), Vector3(-3.0, 0.55, cz + 2.5), mats.olive)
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


func _towers() -> void:
	_tower(Vector3(-27, 0, 16), Vector3(0, 0, -1))
	_tower(Vector3(27, 0, -16), Vector3(0, 0, 1))


func _courtyard_cover() -> void:
	_occupy(Vector2(0, 12), Vector2(14, 9))
	_sandbag_arc(Vector3(0, 0, 13), 6.5, -0.9, 0.9, 7)
	_sandbag_arc(Vector3(-14, 0, 2), 4.0, -PI * 0.75, -PI * 0.25, 4)
	_sandbag_arc(Vector3(14, 0, 2), 4.0, PI * 0.25, PI * 0.75, 4)
	for p in [Vector3(-9, 0, 10), Vector3(9.5, 0, 9), Vector3(-12, 0, -14), Vector3(13, 0, -12), Vector3(3, 0, 20), Vector3(-5, 0, 19)]:
		_box(Vector3(1.3, 1.3, 1.3), p + Vector3.UP * 0.65, mats.crate, Vector3(0, rng.randf() * 1.5, 0))
		if rng.randf() < 0.6:
			_box(Vector3(1.3, 1.3, 1.3), p + Vector3(0.7, 0.65, 0.9), mats.crate, Vector3(0, rng.randf() * 1.5, 0))
		if rng.randf() < 0.4:
			_box(Vector3(1.2, 1.2, 1.2), p + Vector3(0.2, 1.9, 0.2), mats.crate, Vector3(0, rng.randf() * 1.5, 0))
		_occupy(Vector2(p.x, p.z), Vector2(2.5, 2.5))
	for i in 2:
		var tp := Vector3(16, 1.3, -4 + i * 3.2)
		_cyl(1.2, 4.0, tp, mats.olive, true, Vector3(PI / 2, 0, 0))
	_box(Vector3(2.0, 1.6, 1.4), Vector3(18.5, 0.8, 4.5), mats.metal_dark)
	_light(Vector3(18.5, 1.9, 4.5), Color(0.6, 1.0, 0.6), 0.6, 4.0)
	_occupy(Vector2(17, 0), Vector2(3.5, 6))
	for i in 3:
		_box(Vector3(3.0, 1.1, 0.6), Vector3(-17, 0.55, -6 + i * 5), mats.concrete, Vector3(0, PI / 2 + rng.randf_range(-0.2, 0.2), 0))
	_occupy(Vector2(-17, -1), Vector2(2, 8))
	# lamp posts around the courtyard
	for lp in [Vector3(-11, 0, 15), Vector3(11, 0, 15), Vector3(-12, 0, -11), Vector3(12, 0, -10)]:
		_cyl(0.08, 4.0, lp + Vector3.UP * 2.0, mats.metal_dark, true)
		_light(lp + Vector3(0, 4.05, 0), Color(1.0, 0.78, 0.5), 1.4, 12.0, true)


func _barrels() -> void:
	_barrels_at([Vector3(-10, 0, 6), Vector3(10.5, 0, 6.5), Vector3(14.5, 0, -8), Vector3(-24, 0, 12),
		Vector3(24, 0, -12), Vector3(26, 0, 22), Vector3(-26, 0, -20), Vector3(2, 0, -22)])


func _ruins() -> void:
	var base := Vector3(-31, 0, -29)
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


func _crash_site() -> void:
	var base := Vector3(29, 0, 27)
	_occupy(Vector2(base.x, base.z), Vector2(11, 9))
	var yaw := 0.55
	var b := Basis(Vector3.UP, yaw)
	_deco_mesh(m_cyl, mats.scorch, base + Vector3(0, 0.02, 0), Vector3(10, 0.02, 8), Vector3.ZERO, null, false)
	_box(Vector3(5.5, 4.0, 13.0), base + b * Vector3(0, 1.4, 0), mats.metal, Vector3(0, yaw, 0.12))
	_box(Vector3(4.5, 3.0, 4.5), base + b * Vector3(0.4, 0.9, -8.5), mats.metal_dark, Vector3(0.25, yaw, 0.2))
	_box(Vector3(9.0, 0.35, 3.2), base + b * Vector3(5.5, 1.6, 1.5), mats.metal_dark, Vector3(0, yaw, 0.35))
	_cyl(1.1, 3.6, base + b * Vector3(-4.0, 1.0, 3.0), mats.olive, true, Vector3(PI / 2, yaw, 0))
	for i in 8:
		var dp := base + Vector3(rng.randf_range(-10, 10), 0, rng.randf_range(-8, 8))
		var ds := Vector3(rng.randf_range(0.6, 2.0), rng.randf_range(0.3, 1.2), rng.randf_range(0.6, 2.4))
		if absf(dp.x - base.x) < 4 and absf(dp.z - base.z) < 7:
			continue
		_box(ds, dp + Vector3.UP * ds.y * 0.4, mats.metal_dark, Vector3(rng.randf() * 0.4, rng.randf() * TAU, rng.randf() * 0.4))
	# the Thorn have grown an ammo pod out of the wreck
	var pod_pos := base + b * Vector3(-5.5, 0, -3.0)
	_ammo_cache("alien", Vector3(pod_pos.x, height_at(pod_pos.x, pod_pos.z), pod_pos.z))
	var fire_pos := base + b * Vector3(0.4, 2.8, -8.0)
	var p := CPUParticles3D.new()
	p.amount = 40
	p.lifetime = 5.0
	p.preprocess = 5.0
	var sm := SphereMesh.new()
	sm.radius = 0.8
	sm.height = 1.6
	sm.radial_segments = 8
	sm.rings = 4
	var smat := StandardMaterial3D.new()
	smat.albedo_color = Color(0.12, 0.12, 0.11, 0.35)
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.material = smat
	p.mesh = sm
	p.direction = Vector3.UP
	p.spread = 12.0
	p.initial_velocity_min = 1.5
	p.initial_velocity_max = 2.5
	p.gravity = Vector3(0.4, 0.3, 0)
	p.scale_amount_min = 0.8
	p.scale_amount_max = 2.5
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.position = fire_pos
	deco.add_child(p)
	# flickering embers
	var em := CPUParticles3D.new()
	em.amount = 24
	em.lifetime = 1.4
	var emm := SphereMesh.new()
	emm.radius = 0.04
	emm.height = 0.08
	var emat := StandardMaterial3D.new()
	emat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	emat.albedo_color = Color(4.0, 1.6, 0.4)
	emm.material = emat
	em.mesh = emm
	em.direction = Vector3.UP
	em.spread = 25.0
	em.initial_velocity_min = 1.0
	em.initial_velocity_max = 3.0
	em.gravity = Vector3(0, 0.5, 0)
	em.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	em.emission_sphere_radius = 0.6
	em.position = fire_pos
	deco.add_child(em)
	_light(fire_pos + Vector3.UP * 0.3, Color(1.0, 0.5, 0.15), 2.5, 10.0)


func _creek() -> void:
	for i in creek_pts.size() - 1:
		var a: Vector2 = creek_pts[i]
		var bpt: Vector2 = creek_pts[i + 1]
		var mid := (a + bpt) * 0.5
		var len := a.distance_to(bpt)
		var ang := atan2(bpt.y - a.y, bpt.x - a.x)
		_deco_mesh(m_box, mats.water, Vector3(mid.x, -0.35, mid.y), Vector3(len + 3.0, 0.02, 8.0), Vector3(0, -ang, 0), null, false)
		for k in 6:
			var t := rng.randf()
			var sp := a.lerp(bpt, t) + Vector2(rng.randf_range(-1, 1), rng.randf_range(-2.5, 2.5))
			_deco_mesh(m_rock, mats.rock, Vector3(sp.x, height_at(sp.x, sp.y) + 0.05, sp.y), Vector3(rng.randf_range(0.3, 0.8), 0.3, rng.randf_range(0.3, 0.8)), Vector3(0, rng.randf() * TAU, 0))
	# reeds along the banks
	var reeds: Array = []
	var cols: Array = []
	for i in 900:
		var seg := rng.randi() % (creek_pts.size() - 1)
		var a: Vector2 = creek_pts[seg]
		var b: Vector2 = creek_pts[seg + 1]
		var side := 1.0 if rng.randf() < 0.5 else -1.0
		var dirv := (b - a).normalized()
		var p := a.lerp(b, rng.randf()) + Vector2(-dirv.y, dirv.x) * side * rng.randf_range(2.8, 4.5)
		var s := rng.randf_range(1.4, 2.6)
		reeds.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s * 0.6, s, s * 0.6)), Vector3(p.x, height_at(p.x, p.y) + 0.27 * s, p.y)))
		cols.append(Color(0.25, 0.35, 0.12).lerp(Color(0.45, 0.45, 0.2), rng.randf()))
	var blade := PrismMesh.new()
	blade.size = Vector3(0.14, 0.55, 0.01)
	_multimesh(blade, mats.grass, reeds, cols, false, 2)


func _rocks() -> void:
	for i in 26:
		var p := Vector2(rng.randf_range(-56, 56), rng.randf_range(-56, 56))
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
		nav_region.add_child(body)
		if use_kit:
			_kit_add("Rock_Medium_%d" % rng.randi_range(1, 3), Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * s * 0.75), body.position - Vector3.UP * s * 0.3), "rock")
		else:
			_deco_mesh(m_rock, mats.rock, Vector3.ZERO, Vector3(s * 1.2, s * 0.8, s), Vector3(rng.randf() * 0.3, rng.randf() * TAU, 0), body)
		_occupy(p, Vector2(s, s))


# ---------------------------------------------------------------- vegetation

func _canopy(parent: Node3D, pos: Vector3, cr: float) -> void:
	var v := rng.randi() % 3
	_deco_mesh(canopies[v], leaf_mats[v], pos, Vector3(cr, cr * 0.7, cr), Vector3(0, rng.randf() * TAU, 0), parent)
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
	nav_region.add_child(body)
	var bark: Material = mats.bark2 if palm else mats.bark
	var lean := Vector3(rng.randf_range(-0.05, 0.05), 0, rng.randf_range(-0.05, 0.05))
	_deco_mesh(m_trunk, bark, Vector3(0, h * 0.5 - 0.5, 0), Vector3(r, h + 1.0, r), lean, body)
	if palm:
		var crown := Vector3(-lean.z * h, h, lean.x * h)
		var fm := Shaders.frond_mesh(0.55)
		for i in 10:
			var a := TAU * i / 10.0 + rng.randf() * 0.3
			var pitch := rng.randf_range(-0.15, 0.35)
			_deco_mesh(fm, frond_mat, crown, Vector3(1.3, 4.0, 4.6) * rng.randf_range(0.85, 1.1), Vector3(pitch, a, 0), body)
		_deco_mesh(m_sph, mats.bark2, crown, Vector3.ONE * 0.45, Vector3.ZERO, body)
	else:
		for i in 4:
			var a := TAU * i / 4.0 + rng.randf() * 0.5
			_deco_mesh(m_box, bark, Vector3(sin(a) * r * 1.2, 0.6 * scale_f, cos(a) * r * 1.2), Vector3(0.18 * scale_f, 1.5 * scale_f, 1.6 * scale_f), Vector3(0, a, 0), body)
		var n := rng.randi_range(3, 5)
		for i in n:
			var cr := rng.randf_range(2.6, 4.4) * scale_f
			var off := Vector3(rng.randf_range(-2.5, 2.5), rng.randf_range(-1.2, 1.5), rng.randf_range(-2.5, 2.5)) * scale_f
			_canopy(body, Vector3(0, h, 0) + off, cr)
		for i in rng.randi_range(2, 5):
			var vl := rng.randf_range(3.0, 7.0)
			var vp := Vector3(rng.randf_range(-2.5, 2.5), h - 1.5 - vl * 0.5, rng.randf_range(-2.5, 2.5))
			_deco_mesh(m_cyl, mats.vine, vp, Vector3(0.04, vl, 0.04), Vector3.ZERO, body, false)
	tree_spots.append(Vector2(pos.x, pos.z))


func _interior_trees() -> void:
	var placed := 0
	var tries := 0
	while placed < 55 and tries < 2000:
		tries += 1
		var p := Vector2(rng.randf_range(-57, 57), rng.randf_range(-57, 57))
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
	for i in 560:
		var p := Vector2(rng.randf_range(-100, 100), rng.randf_range(-100, 100))
		var edge := maxf(absf(p.x), absf(p.y))
		if edge < HALF + 1.5:
			continue
		var gy := height_at(p.x, p.y)
		var h := rng.randf_range(12, 24)
		var r := rng.randf_range(0.5, 1.0)
		trunks.append(Transform3D(Basis().scaled(Vector3(r, h, r)), Vector3(p.x, gy + h * 0.5, p.y)))
		for k in rng.randi_range(2, 4):
			var cr := rng.randf_range(3.5, 6.0)
			var off := Vector3(rng.randf_range(-3, 3), rng.randf_range(-2, 2), rng.randf_range(-3, 3))
			var pos := Vector3(p.x, gy + h, p.y) + off
			cans[rng.randi() % 3].append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(cr, cr * 0.7, cr)), pos))
			cores.append(Transform3D(Basis().scaled(Vector3(cr * 0.6, cr * 0.36, cr * 0.6)), pos))
	var steps := 170
	for side in 4:
		for i in steps:
			var t := lerpf(-HALF - 3, HALF + 3, float(i) / steps)
			var d := HALF + rng.randf_range(0.5, 3.5)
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
			bushes[rng.randi() % 3].append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(br, br * rng.randf_range(0.6, 1.0), br)), Vector3(p.x, height_at(p.x, p.y) + br * 0.35, p.y)))
	_multimesh(m_trunk, mats.bark, trunks)
	_multimesh(m_sph, mats.leaf_dark, cores, [], false)
	for k in 3:
		_multimesh(canopies[k], leaf_mats[k], cans[k])
		_multimesh(canopies[(k + 1) % 3], leaf_mats[k], bushes[k], [], true)


func _grass() -> void:
	var blade := PrismMesh.new()
	blade.size = Vector3(0.14, 0.55, 0.01)
	var tufts: Array = []
	var cols: Array = []
	var target := int(GRASS_BASE_COUNT * GRASS_MAX_DENSITY)
	var tries := 0
	while tufts.size() < target and tries < target * 3:
		tries += 1
		var p := Vector2(rng.randf_range(-HALF, HALF), rng.randf_range(-HALF, HALF))
		if not _is_free(p, 0.3):
			continue
		var path := _mask_at(path_mask, p.x, p.y)
		if path > 0.55 and rng.randf() < 0.9:
			continue
		if _mask_at(wet_mask, p.x, p.y) > 0.75:
			continue
		var s := rng.randf_range(0.6, 1.6) * (1.0 - path * 0.4)
		var basis := Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, rng.randf_range(-0.25, 0.25))
		tufts.append(Transform3D(basis.scaled(Vector3(s, s, s)), Vector3(p.x, height_at(p.x, p.y) + 0.25 * s, p.y)))
		cols.append(Color(0.14, 0.3, 0.07).lerp(Color(0.4, 0.43, 0.14), rng.randf()))
	grass_total = tufts.size()
	grass_mm = _multimesh(blade, mats.grass, tufts, cols, false, 2)


func _ferns() -> void:
	if use_kit:
		_undergrowth_kit()
		return
	var ferns: Array = []
	var spots: Array = tree_spots.duplicate()
	for i in 140:
		spots.append(Vector2(rng.randf_range(-HALF, HALF), rng.randf_range(-HALF, HALF)))
	for t in spots:
		for k in 3:
			var p: Vector2 = t + Vector2(rng.randf_range(-3.5, 3.5), rng.randf_range(-3.5, 3.5))
			if not _is_free(p, 0.5) or _mask_at(path_mask, p.x, p.y) > 0.4 or absf(p.x) > HALF or absf(p.y) > HALF:
				continue
			var s := rng.randf_range(0.7, 1.5)
			ferns.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s, s)), Vector3(p.x, height_at(p.x, p.y) + 0.05, p.y)))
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
	nav_region.add_child(body)
	_kit_add(model, _ground_xf(Vector2(pos.x, pos.z), sc, 0.15), cat)
	tree_spots.append(Vector2(pos.x, pos.z))


func _border_kit() -> void:
	for i in 430:
		var p := Vector2(rng.randf_range(-100, 100), rng.randf_range(-100, 100))
		var edge := maxf(absf(p.x), absf(p.y))
		if edge < HALF + 1.5:
			continue
		if rng.randf() < 0.65:
			_kit_add("CommonTree_%d" % rng.randi_range(1, 5), _ground_xf(p, rng.randf_range(2.2, 3.2), 0.2), "tree")
		else:
			_kit_add("TwistedTree_%d" % rng.randi_range(1, 5), _ground_xf(p, rng.randf_range(0.9, 1.25), 0.2), "twisted")
	# dense undergrowth wall along the playable edge
	var steps := 150
	for side in 4:
		for i in steps:
			var t := lerpf(-HALF - 3, HALF + 3, float(i) / steps)
			var d := HALF + rng.randf_range(0.5, 3.5)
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
	for i in 160:
		spots.append(Vector2(rng.randf_range(-HALF, HALF), rng.randf_range(-HALF, HALF)))
	for t in spots:
		for k in 3:
			var p: Vector2 = t + Vector2(rng.randf_range(-4.0, 4.0), rng.randf_range(-4.0, 4.0))
			if not _is_free(p, 0.5) or _mask_at(path_mask, p.x, p.y) > 0.4 or absf(p.x) > HALF or absf(p.y) > HALF:
				continue
			var r := rng.randf()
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
	while placed < 3200 and tries < 12000:
		tries += 1
		var p := Vector2(rng.randf_range(-HALF, HALF), rng.randf_range(-HALF, HALF))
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
	while placed < 500 and tries < 20000:
		tries += 1
		var p := Vector2(rng.randf_range(-HALF, HALF), rng.randf_range(-HALF, HALF))
		if _mask_at(path_mask, p.x, p.y) < 0.5 or not _is_free(p, 0.2):
			continue
		placed += 1
		_kit_add("Pebble_Round_%d" % rng.randi_range(1, 5), _ground_xf(p, rng.randf_range(0.8, 1.8), 0.02), "small")
