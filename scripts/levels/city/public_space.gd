extends RefCounted
## The paved square and park.

const Square = preload("res://scripts/environment/square.gd")
const City = preload("res://scripts/levels/city/district.gd")


## Meridian Square: paved, with a dry fountain round an obelisk, planters,
## benches, a news kiosk, a bus shelter and the shuttered metro entrance.
static func plaza(city: City, o := Vector3.ZERO) -> void:
	var b := City.PLAZA + o
	var y := City.FLOOR_Y
	Square.new().build(city.deco,b+Vector3.UP*y)
	city._occupy(Vector2(b.x, b.z), Vector2(6, 6))
	# fountain: basin wall, dark water, plinth and obelisk
	city._cyl(5.0, 0.75, b + Vector3.UP * (y + 0.37), city.mats.stone)
	city._deco_mesh(city.m_cyl, city.mats.water, b + Vector3.UP * (y + 0.76), Vector3(4.55, 0.02, 4.55), Vector3.ZERO, null, false)
	city._box(Vector3(2.4, 2.2, 2.4), b + Vector3.UP * (y + 1.1), city.mats.stone)
	var ob := CylinderMesh.new()
	ob.top_radius = 0.42
	ob.bottom_radius = 0.75
	ob.height = 10.0
	ob.radial_segments = 4
	ob.rings = 1
	city._deco_mesh(ob, city.mats.stone, b + Vector3.UP * (y + 7.2), Vector3.ONE, Vector3(0, PI / 4, 0))
	city._deco_mesh(city.m_cone, city.mats.stone, b + Vector3.UP * (y + 12.55), Vector3(0.6, 0.7, 0.6), Vector3(0, PI / 4, 0))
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
		city.deco.add_child(lbl)
	city._light(b + Vector3(0, y + 1.0, 2.6), Color(1.0, 0.8, 0.6), 0.6, 6.0)
	# planters with trees
	for p0 in [Vector3(-10, 0, -33), Vector3(10, 0, -33), Vector3(-10, 0, -46), Vector3(10, 0, -46)]:
		var p: Vector3 = p0 + o
		city._box(Vector3(3.2, 0.9, 3.2), p + Vector3.UP * (y + 0.45), city.mats.concrete)
		park_tree(city, Vector2(p.x, p.z), y + 0.85, 0.9)
		city._occupy(Vector2(p.x, p.z), Vector2(2.2, 2.2))
	for p in [Vector3(-5, 0, -32), Vector3(5, 0, -32), Vector3(-5, 0, -47), Vector3(5, 0, -47)]:
		bench(city, p + o + Vector3.UP * y, 0.0)
	# news kiosk
	var kp := Vector3(12.0, y, -40.5) + o
	city._box(Vector3(2.4, 2.6, 2.0), kp + Vector3.UP * 1.3, city.mats.olive)
	city._batch(city.m_box, city.mats.shutter, city._bxf(Vector3(1.9, 1.4, 0.06), kp + Vector3(0, 1.4, -1.02)))
	city._batch(city.m_box, city.mats.olive, city._bxf(Vector3(2.9, 0.12, 2.6), kp + Vector3.UP * 2.66))
	city._occupy(Vector2(kp.x, kp.z), Vector2(2, 2))
	# bus shelter on the street edge
	var bs := Vector3(-8.0, y, -28.4) + o
	for s in [-1.0, 1.0]:
		city._rod(bs + Vector3(s * 1.8, 0, -0.5), bs + Vector3(s * 1.8, 2.4, -0.5), 0.05, city.mats.pole)
	city._batch(city.m_box, city.mats.glass, city._bxf(Vector3(3.6, 1.8, 0.04), bs + Vector3(0, 1.3, -0.55)), Color(1, 1, 1), false)
	city._batch(city.m_box, city.mats.metal_dark, city._bxf(Vector3(3.9, 0.08, 1.4), bs + Vector3(0, 2.45, -0.1)))
	bench(city, bs + Vector3(0, 0, -0.2), 0.0)
	# the metro entrance: a glass pavilion, shuttered
	var mp := Vector3(-11.5, y, -48.5) + o
	city._box(Vector3(5.0, 0.4, 3.0), mp + Vector3.UP * 3.2, city.mats.metal_dark)
	for s in [-1.0, 1.0]:
		city._box(Vector3(0.3, 3.0, 3.0), mp + Vector3(s * 2.35, 1.5, 0), city.mats.metal_dark)
		city._batch(city.m_box, city.mats.glass, city._bxf(Vector3(0.04, 2.6, 2.6), mp + Vector3(s * 2.12, 1.4, 0)), Color(1, 1, 1), false)
	city._box(Vector3(4.4, 2.9, 0.12), mp + Vector3(0, 1.45, -0.2), city.mats.shutter)
	city._batch(city.m_box, city.mats.hole, city._bxf(Vector3(4.4, 0.02, 1.2), mp + Vector3(0, 0.02, 0.8)), Color(1, 1, 1), false)
	city._batch(city.m_box, city.mats.metal_dark, city._bxf(Vector3(1.1, 0.96, 0.1), mp + Vector3(0, 3.65, 1.51)))
	var ms := Label3D.new()
	ms.text = "M"
	ms.font_size = 128
	ms.pixel_size = 0.005
	ms.outline_size = 0
	ms.modulate = Color(2.4, 0.6, 0.3)
	ms.position = mp + Vector3(0, 3.65, 1.57)
	city.deco.add_child(ms)
	city._cyl(0.06, 3.6, mp + Vector3(2.8, 1.8, 1.6), city.mats.pole, true)
	city._emit(city.mats.amber, mp + Vector3(2.8, 3.7, 1.6), 0.22)
	city._light(mp + Vector3(0, 2.6, 1.4), Color(1.0, 0.85, 0.7), 0.8, 7.0)
	city._occupy(Vector2(mp.x, mp.z), Vector2(3, 2.2))
	# bollards along the plaza's street edge, with gaps
	for x in range(-15, 16, 2):
		if absi(x) < 4:
			continue
		city._cyl(0.14, 0.9, Vector3(x, y + 0.45, -27.8) + o, city.mats.concrete, true)


static func bench(city: City, p: Vector3, yaw: float) -> void:
	var b := city._box(Vector3(1.8, 0.45, 0.6), p + Vector3.UP * 0.22, city.mats.wood, Vector3(0, yaw, 0))
	b.get_child(1).visible = false
	if not city.seat:
		city.seat = Square.new().seat()
	city._batch(city.seat,city.seat.surface_get_material(0),Transform3D(b.basis,p))


## Keep the original trunk and draw order in either pack configuration.
static func park_tree(city: City, p: Vector2, ground: float, sc: float) -> void:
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
	city.nav_region.add_child(body)
	var pick := city.rng.randi_range(1,5) if city.use_kit else hash(Vector2i(p*10))
	city.trees.add(body.position, city.rng.randf()*TAU, sc, pick%3)


## Mercer Park: lawn, trees, a bandstand, benches and a fallen tree.
static func park(city: City, o := Vector3.ZERO) -> void:
	var b := City.PARK + o
	var o2 := Vector2(o.x, o.z)
	# bandstand: low octagonal stage, posts and a roof
	city._occupy(Vector2(b.x, b.z), Vector2(5, 5))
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
	city.nav_region.add_child(sbody)
	city._deco_mesh(stage, city.mats.stone, Vector3.ZERO, Vector3.ONE, Vector3.ZERO, sbody)
	for k in 8:
		var a := TAU * (k + 0.5) / 8.0
		if k == 1 or k == 5:
			continue
		city._cyl(0.1, 3.0, b + Vector3(sin(a) * 3.7, 1.72, cos(a) * 3.7), city.mats.pole, true)
	var roof := CylinderMesh.new()
	roof.top_radius = 0.3
	roof.bottom_radius = 4.6
	roof.height = 1.6
	roof.radial_segments = 8
	city._deco_mesh(roof, city.mats.olive, b + Vector3.UP * 4.0, Vector3.ONE)
	city._light(b + Vector3.UP * 3.0, Color(1.0, 0.85, 0.6), 0.7, 7.0)
	# trees in loose rows along the paths, plus a few on the lawn
	var spots := [Vector2(-9, 33), Vector2(-4, 33), Vector2(5, 32.5), Vector2(10, 33.5), Vector2(-10, 46), Vector2(-4.5, 47),
		Vector2(4, 46.5), Vector2(9.5, 46), Vector2(-11, 39.5), Vector2(11, 40)]
	for sp0 in spots:
		var sp: Vector2 = sp0 + o2
		park_tree(city, sp, city.height_at(sp.x, sp.y), city.rng.randf_range(0.95, 1.25))
		city._occupy(sp, Vector2(1.2, 1.2))
	# hedges and shrubs
	for i in 22:
		var p := Vector2(city.rng.randf_range(-13, 13), city.rng.randf_range(31, 50)) + o2
		if not city._is_free(p, 0.8) or city.g_lawn[city._gi(int(round(p.x)), int(round(p.y)))] < 0.5:
			continue
		if city.use_kit:
			city._kit_add("Bush_Common" if city.rng.randf() < 0.7 else "Bush_Common_Flowers", city._ground_xf(p, city.rng.randf_range(0.9, 1.4), 0.1), "bush")
		else:
			city._deco_mesh(city.m_sph, city.mats.leaf_city, Vector3(p.x, 0.4, p.y), Vector3(1.0, 0.7, 1.0))
	if city.use_kit:
		for i in 420:
			var p := Vector2(city.rng.randf_range(-14, 14), city.rng.randf_range(30, 51)) + o2
			if city.g_lawn[city._gi(int(round(p.x)), int(round(p.y)))] < 0.8 or not city._is_free(p, 0.3):
				continue
			city._kit_add("Grass_Common_Short" if city.rng.randf() < 0.7 else "Grass_Wispy_Short", city._ground_xf(p, city.rng.randf_range(0.5, 0.9), 0.03), "grass")
	for p0 in [Vector3(-2.2, 0, 31.5), Vector3(2.2, 0, 47.5), Vector3(-7, 0, 39.5), Vector3(7, 0, 39.5)]:
		var p: Vector3 = p0 + o
		bench(city, p + Vector3.UP * city.height_at(p.x, p.z), 0.0 if p0.z < 40 else PI)
	# a fallen tree across the lawn: cover
	city._cyl(0.45, 7.0, Vector3(-7.5, 0.4, 42.5) + o, city.mats.bark, true, Vector3(PI / 2, 0.9, 0))
	city._occupy(Vector2(-7.5, 42.5) + o2, Vector2(3, 3))
	# low railing on the park's street sides
	for x in range(-13, 14):
		if absi(x) < 2:
			continue
		city._rod(Vector3(x, City.FLOOR_Y, 30.1) + o, Vector3(x, City.FLOOR_Y + 0.9, 30.1) + o, 0.025, city.mats.pole, false)
	city._rod(Vector3(-13, City.FLOOR_Y + 0.9, 30.1) + o, Vector3(-2, City.FLOOR_Y + 0.9, 30.1) + o, 0.03, city.mats.pole, false)
	city._rod(Vector3(2, City.FLOOR_Y + 0.9, 30.1) + o, Vector3(13, City.FLOOR_Y + 0.9, 30.1) + o, 0.03, city.mats.pole, false)
