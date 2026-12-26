extends RefCounted
## Construction site and tower crane.

const City = preload("res://scripts/levels/city/district.gd")


## Construction site: hoarding, a two-storey concrete frame with scaffold
## ramps, a tower crane, a site cabin and stacked materials.
static func site(city: City, o := Vector3.ZERO) -> void:
	var y := 0.0
	var o2 := Vector2(o.x, o.z)
	city._occupy(Vector2(-45, -4) + o2, Vector2(6, 9))
	# hoarding along the street sides, with gates
	for seg in [[Vector3(-30.2, 0, -14), Vector3(-30.2, 0, -7.2)], [Vector3(-30.2, 0, -1.8), Vector3(-30.2, 0, 4)], [Vector3(-30.2, 0, 9), Vector3(-30.2, 0, 14)],
			[Vector3(-52, 0, -13.8), Vector3(-42, 0, -13.8)], [Vector3(-36, 0, -13.8), Vector3(-30.2, 0, -13.8)],
			[Vector3(-52, 0, 13.8), Vector3(-44, 0, 13.8)], [Vector3(-38, 0, 13.8), Vector3(-30.2, 0, 13.8)]]:
		var a: Vector3 = seg[0] + o
		var c: Vector3 = seg[1] + o
		var mid := (a + c) * 0.5
		var length := a.distance_to(c)
		var yaw := atan2(c.x - a.x, c.z - a.z)
		city._box(Vector3(0.12, 2.4, length), mid + Vector3.UP * 1.2, city.mats.hoarding, Vector3(0, yaw, 0))
		var k := 0.0
		while k <= length:
			city._rod(a.lerp(c, k / length), a.lerp(c, k / length) + Vector3.UP * 2.5, 0.05, city.mats.pole, false)
			k += 2.5
	# the frame: columns on a grid, two slabs, the upper one partial
	var xs := [-49.75, -45.0, -40.25]
	var zs := [-11.75, -7.0, -2.0, 3.75]
	for x in xs:
		for z in zs:
			city._box(Vector3(0.5, 3.6, 0.5), Vector3(x, 1.8, z) + o, city.mats.concrete)
	city._box(Vector3(10.0, 0.3, 16.0), Vector3(-45, 3.75, -4) + o, city.mats.concrete)
	var s1 := 3.9
	for z in zs:
		for x in [-49.75, -47.25]:
			city._box(Vector3(0.5, 3.3, 0.5), Vector3(x, s1 + 1.65, z) + o, city.mats.concrete)
	city._box(Vector3(3.0, 0.3, 16.0), Vector3(-48.5, s1 + 3.45, -4) + o, city.mats.concrete)
	var s2 := s1 + 3.6
	# bare columns with rebar where the next floor never came
	for z in zs:
		for x in [-45.0, -40.25]:
			if z == 3.75 and x == -45.0:
				continue
			city._box(Vector3(0.5, 1.2, 0.5), Vector3(x, s1 + 0.6, z) + o, city.mats.concrete)
			for k in 4:
				city._rod(Vector3(x - 0.15 + (k % 2) * 0.3, s1 + 1.2, z - 0.15 + (k / 2) * 0.3) + o, Vector3(x - 0.15 + (k % 2) * 0.3 + city.rng.randf_range(-0.2, 0.2), s1 + 2.2, z - 0.15 + (k / 2) * 0.3) + o, 0.02, city.mats.metal_dark, false)
		for k in 4:
			city._rod(Vector3(-49.75 - 0.15 + (k % 2) * 0.3, s2, z - 0.15 + (k / 2) * 0.3) + o, Vector3(-49.75 - 0.15 + (k % 2) * 0.3, s2 + 1.0, z - 0.15 + (k / 2) * 0.3) + o, 0.02, city.mats.metal_dark, false)
	# scaffold ramps: ground to the first slab, first to second
	var rz := -4.6
	city._ramp(Vector3(-30.9, y, rz) + o, Vector3(-1, 0, 0), 9.6, s1, 2.4, city.mats.wood)
	city._ramp(Vector3(-41.0, s1, 1.6) + o, Vector3(-1, 0, 0), 6.2, s2 - s1, 2.2, city.mats.wood)
	city._occupy(Vector2(-35.5, rz) + o2, Vector2(5.5, 1.8))
	for k in 6:
		var px := -31.0 - k * 1.8
		var py := s1 * (k * 1.8) / 9.6
		for side in [-1.25, 1.25]:
			city._rod(Vector3(px, 0, rz + side) + o, Vector3(px, py + 1.1, rz + side) + o, 0.04, city.mats.pole, false)
	city._rod(Vector3(-31, 1.1, rz - 1.25) + o, Vector3(-40.4, s1 + 1.1, rz - 1.25) + o, 0.03, city.mats.pole, false)
	city._rod(Vector3(-31, 1.1, rz + 1.25) + o, Vector3(-40.4, s1 + 1.1, rz + 1.25) + o, 0.03, city.mats.pole, false)
	# scaffold up the south face
	for k in 6:
		var px := -49.5 + k * 1.9
		for zz in [4.4, 5.6]:
			city._rod(Vector3(px, 0, zz) + o, Vector3(px, s2 + 1.2, zz) + o, 0.035, city.mats.pole)
	for yy in [1.0, 2.0, s1 + 0.1, s1 + 1.0, s1 + 2.0, s2 + 1.0]:
		for zz in [4.4, 5.6]:
			city._rod(Vector3(-49.5, yy, zz) + o, Vector3(-40.0, yy, zz) + o, 0.03, city.mats.pole)
	city._box(Vector3(9.6, 0.08, 1.3), Vector3(-44.75, s1 - 0.03, 5.0) + o, city.mats.wood)
	# the lower board collides like the upper one: without a collider enemies
	# walked through the scaffold with it at chest height. Under 2 m, it keeps
	# every enemy's navmesh out from under it
	city._box(Vector3(9.6, 0.08, 1.3), Vector3(-44.75, 1.95, 5.0) + o, city.mats.wood)
	city._deco_mesh(city.m_box, city.mats.netting, Vector3(-44.75, s1 + 1.2, 5.75) + o, Vector3(9.6, 2.6, 0.02))
	# tower crane
	crane(city, Vector3(-36.0, 0, 9.0) + o)
	# site cabin, skip, pipes, bricks and a sand pile
	var cp := Vector3(-48.5, 0, 9.5) + o
	city._box(Vector3(6.0, 2.7, 2.6), cp + Vector3.UP * 1.45, city.mats.corrugated, Vector3(0, PI / 2, 0))
	city._box(Vector3(6.3, 0.15, 2.9), cp + Vector3.UP * 2.85, city.mats.metal_dark, Vector3(0, PI / 2, 0), false)
	for k in 2:
		city._batch(city.m_box, city.mats.glass, city._bxf(Vector3(0.04, 0.8, 1.2), cp + Vector3(1.32, 1.7, -1.4 + k * 2.6)), Color(1, 1, 1), false)
	city._light(cp + Vector3(1.6, 2.4, 0), Color(1.0, 0.85, 0.6), 0.6, 6.0)
	city._occupy(Vector2(cp.x, cp.z), Vector2(2.2, 3.5))
	city._box(Vector3(2.0, 1.4, 4.0), Vector3(-34.0, 0.7, -10.0) + o, city.mats.olive, Vector3(0, 0.2, 0))
	city._occupy(Vector2(-34, -10) + o2, Vector2(2.4, 2.4))
	for k in 3:
		city._cyl(0.35, 6.0, Vector3(-45.3, 0.35 + (k / 2) * 0.62, -13.3 + (k % 2) * 0.7 + (k / 2) * 0.35) + o, city.mats.metal, k < 2, Vector3(0, 0, PI / 2))
	city._occupy(Vector2(-45.3, -12.8) + o2, Vector2(3.4, 1.2))
	for p0 in [Vector3(-38, 0, -11.5), Vector3(-36.5, 0, -11.5)]:
		var p: Vector3 = p0 + o
		city._box(Vector3(1.2, 1.0, 1.0), p + Vector3.UP * 0.5, city.mats.brick)
		city._batch(city.m_box, city.mats.wood, city._bxf(Vector3(1.25, 0.12, 1.05), p + Vector3.UP * 0.06))
	for k in 6:
		var cn := Vector3(-31.5 - k * 0.9, 0, 2.6 - (k % 2) * 0.6) + o
		city._batch(city.m_cone, city.mats.sign, Transform3D(Basis.from_scale(Vector3(0.18, 0.6, 0.18)), cn + Vector3.UP * 0.3), Color(0.95, 0.35, 0.05))


## Tower crane: lattice mast, jib, counter-jib with weights, and a load on the hook.
static func crane(city: City, base: Vector3) -> void:
	var y: Material = city.mats.yellow
	var hgt := 30.0
	var w := 1.0
	city._box(Vector3(3.0, 0.8, 3.0), base + Vector3.UP * 0.4, city.mats.concrete)
	city._occupy(Vector2(base.x, base.z), Vector2(2.0, 2.0))
	var legs := [Vector3(-w, 0, -w), Vector3(w, 0, -w), Vector3(w, 0, w), Vector3(-w, 0, w)]
	for l in legs:
		city._rod(base + l + Vector3.UP * 0.8, base + l + Vector3.UP * hgt, 0.08, y)
	var seg := 2.5
	var k := 0.8
	while k < hgt - 0.1:
		for i in 4:
			var a: Vector3 = base + legs[i] + Vector3.UP * k
			var b: Vector3 = base + legs[(i + 1) % 4] + Vector3.UP * minf(k + seg, hgt)
			city._rod(a, b, 0.04, y, false)
			city._rod(a, base + legs[(i + 1) % 4] + Vector3.UP * k, 0.04, y, false)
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
	city.nav_region.add_child(body)
	# slewing unit and cab
	var top := base + Vector3.UP * hgt
	city._batch(city.m_box, y, city._bxf(Vector3(2.6, 1.2, 2.6), top + Vector3.UP * 0.6))
	city._batch(city.m_box, y, city._bxf(Vector3(1.6, 1.8, 1.8), top + Vector3(1.6, 0.4, 1.4)))
	city._batch(city.m_box, city.mats.glass, city._bxf(Vector3(1.62, 1.0, 1.82), top + Vector3(1.6, 0.6, 1.4)), Color(1, 1, 1), false)
	# jib out over the street (+x) and counter-jib (-x), slewed a little
	var yaw := 0.35
	var dir := Vector3(cos(yaw), 0, -sin(yaw))
	var side := Vector3(-dir.z, 0, dir.x)
	var j0 := top + Vector3.UP * 1.2
	var jl := 32.0
	for s in [-1.0, 1.0]:
		city._rod(j0 + side * s * 0.6, j0 + dir * jl + side * s * 0.3, 0.05, y)
	city._rod(j0 + Vector3.UP * 1.6, j0 + dir * jl + Vector3.UP * 0.2, 0.05, y)
	var d := 0.0
	while d < jl - 1.0:
		var f := d / jl
		var ww := lerpf(0.6, 0.3, f)
		var hh := lerpf(1.6, 0.2, f)
		city._rod(j0 + dir * d + side * ww, j0 + dir * (d + 2.0) + Vector3.UP * lerpf(1.6, 0.2, (d + 2.0) / jl), 0.03, y, false)
		city._rod(j0 + dir * d - side * ww, j0 + dir * d + Vector3.UP * hh, 0.03, y, false)
		d += 2.0
	city._rod(top + Vector3.UP * 1.2, top + Vector3.UP * 6.0, 0.1, y)
	city._rod(top + Vector3.UP * 6.0, j0 + dir * jl * 0.6 + Vector3.UP * 0.8, 0.03, city.mats.pole, false)
	city._rod(top + Vector3.UP * 6.0, j0 - dir * 11.0, 0.03, city.mats.pole, false)
	for s in [-1.0, 1.0]:
		city._rod(j0 + side * s * 0.6, j0 - dir * 12.0 + side * s * 0.6, 0.06, y)
	city._batch(city.m_box, city.mats.concrete, city._bxf(Vector3(3.0, 2.0, 1.8), j0 - dir * 10.5 + Vector3.DOWN * 0.8, -yaw + PI / 2))
	# hook and a bundle of steel beams swinging over the site
	var hook := j0 + dir * 19.0
	var bundle := Vector3(hook.x, 14.0, hook.z)
	city._rod(hook, bundle + Vector3.UP * 1.2, 0.02, city.mats.pole, false)
	city._batch(city.m_box, city.mats.metal_dark, city._bxf(Vector3(0.4, 0.5, 0.4), bundle + Vector3.UP * 1.1))
	for i in 3:
		city._batch(city.m_box, city.mats.metal, city._bxf(Vector3(6.0, 0.3, 0.3), bundle + Vector3(0, 0, -0.35 + i * 0.35), 0.4))
	city._emit(city.mats.red, j0 + dir * jl + Vector3.UP * 0.3, 0.15)
	city._emit(city.mats.red, top + Vector3.UP * 6.1, 0.15)
