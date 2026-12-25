extends RefCounted
## Pavements, markings, spawn barricades, traffic and lights.

const MotorPool = preload("res://scripts/environment/motor_pool.gd")
const City = preload("res://scripts/levels/city/district.gd")


static func pavements(city: City) -> void:
	city.roads.drains(city)
	for sl in city.slabs:
		var r: Rect2 = sl[0]
		if r.size.x < 0.5 or r.size.y < 0.5:
			continue
		var ctr := r.get_center()
		city._batch(city.m_box, sl[1], city._bxf(Vector3(r.size.x, City.PAVE, r.size.y), Vector3(ctr.x, City.PAVE * 0.5, ctr.y)))
		var cw := 0.22
		for e in [[Vector2(r.size.x, cw), Vector2(ctr.x, r.position.y + cw * 0.5)], [Vector2(r.size.x, cw), Vector2(ctr.x, r.end.y - cw * 0.5)],
				[Vector2(cw, r.size.y), Vector2(r.position.x + cw * 0.5, ctr.y)], [Vector2(cw, r.size.y), Vector2(r.end.x - cw * 0.5, ctr.y)]]:
			var sz: Vector2 = e[0]
			var p: Vector2 = e[1]
			city._batch(city.m_box, city.mats.curb, city._bxf(Vector3(sz.x, City.PAVE + 0.02, sz.y), Vector3(p.x, (City.PAVE + 0.02) * 0.5, p.y)), Color(1, 1, 1), false)


## Lane dashes, crossings and stop lines (worn paint).
static func markings(city: City) -> void:
	for axis in [0, 1]:
		for s in [-1.0, 1.0]:
			var t := -City.FAR
			while t < City.FAR:
				t += 6.0
				if absf(absf(t) - City.RC) < 9.0:
					continue
				var p := Vector3(s * City.RC, 0.0, t) if axis == 0 else Vector3(t, 0.0, s * City.RC)
				if absf(city.height_at(p.x, p.z)) > 0.01:
					continue
				p.y = 0.012
				var yaw := 0.0 if axis == 0 else PI / 2
				city._batch(city.m_box, city.mats.paint, city._bxf(Vector3(0.16, 0.02, 3.0), p, yaw), Color(1, 1, 1), false)
	# zebra crossings and stop lines at the four inner junctions
	for jx in [-City.RC, City.RC]:
		for jz in [-City.RC, City.RC]:
			for d in [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]:
				var side := Vector3(-d.z, 0, d.x)
				var base: Vector3 = Vector3(jx, 0.012, jz) + d * 7.6
				for k in 9:
					var p: Vector3 = base + side * (-4.0 + k * 1.0)
					if absf(city.height_at(p.x, p.z)) > 0.01:
						continue
					city._batch(city.m_box, city.mats.paint, city._bxf(Vector3(0.5, 0.02, 2.6), p, atan2(d.x, d.z)), Color(1, 1, 1), false)
				var sp: Vector3 = Vector3(jx, 0.012, jz) + d * 9.6 + side * 2.4
				city._batch(city.m_box, city.mats.paint, city._bxf(Vector3(4.6, 0.02, 0.35), sp, atan2(d.x, d.z)), Color(1, 1, 1), false)


## Each street out of the district: a burst police line and Thorn spines
## grown up the corner buildings, glowing.
static func spawn_markers(city: City) -> void:
	for p in city.spawn_points:
		city._occupy(Vector2(p.x, p.z), Vector2(5, 5))
		var inward: Vector3 = -Vector3(signf(p.x) if absf(p.x) > 40 else 0.0, 0, signf(p.z) if absf(p.z) > 40 else 0.0)
		var side := Vector3(-inward.z, 0, inward.x)
		for s in [-1.0, 1.0]:
			var base: Vector3 = p + side * s * 7.2 + inward * 1.0
			base.y = city.height_at(base.x, base.z)
			for k in 4:
				var off: Vector3 = side * s * (-k * 0.35) - inward * (k * 0.9 - 0.6)
				var hgt := 4.5 - k * 0.9 + city.rng.randf_range(-0.4, 0.4)
				city._deco_mesh(city.m_cone, city.thorn, base + off + Vector3.UP * hgt * 0.45, Vector3(0.32, hgt, 0.32),
					Vector3(city.rng.randf_range(-0.2, 0.2), 0, -s * city.rng.randf_range(0.15, 0.35)), null, false)
			# vines up the corner of the building
			for k in 3:
				var a: Vector3 = base + side * s * 0.6 + Vector3.UP * (2.0 + k * 3.0) - inward * city.rng.randf_range(-1.0, 2.0)
				city._deco_mesh(city.m_cone, city.mats.thorn_dim, a, Vector3(0.18, 3.5, 0.18), Vector3(city.rng.randf_range(-0.6, 0.6), 0, city.rng.randf_range(-0.6, 0.6)), null, false)
		# glowing creep across the road
		for k in 10:
			var cp: Vector3 = p + side * city.rng.randf_range(-6.0, 6.0) + inward * city.rng.randf_range(-3.0, 4.0)
			cp.y = city.height_at(cp.x, cp.z) + 0.03
			city._batch(city.m_box, city.mats.thorn_dim, city._bxf(Vector3(city.rng.randf_range(0.15, 0.3), 0.05, city.rng.randf_range(1.5, 4.0)), cp, city.rng.randf() * TAU), Color(1, 1, 1), false)
		# the police line they broke through: barriers knocked aside
		for k in 3:
			var bp: Vector3 = p + inward * 5.0 + side * (-5.0 + k * 5.0 + city.rng.randf_range(-0.8, 0.8))
			bp.y = city.height_at(bp.x, bp.z)
			city._sawhorse(bp, atan2(side.x, side.z) + city.rng.randf_range(-0.8, 0.8), city.rng.randf() < 0.6)
		city._glow(p + inward * 2.0 + Vector3.UP * 1.2, Color(1.0, 0.3, 0.55), 1.6, 9.0)


## A light with no visible bulb (dimmed by day like the lamps).
static func glow(city: City, pos: Vector3, color: Color, energy: float, range_m: float, can_shadow := false) -> void:
	var l := OmniLight3D.new()
	l.light_color = color
	l.light_energy = energy
	l.omni_range = range_m
	l.position = pos
	l.add_to_group("lamp")
	l.set_meta("base_energy", energy)
	l.set_meta("can_shadow", can_shadow)
	city.deco.add_child(l)


## Striped police barrier on trestles; knocked over it lies on its side.
static func sawhorse(city: City, p: Vector3, yaw: float, fallen: bool) -> void:
	var b := Basis(Vector3.UP, yaw)
	if fallen:
		b = b * Basis(Vector3.RIGHT, PI / 2 - 0.1)
		p += Vector3.UP * 0.1
	for k in 3:
		var col := Color(0.85, 0.85, 0.8) if k % 2 == 0 else Color(0.75, 0.15, 0.1)
		city._batch(city.m_box, city.mats.sign, Transform3D(b * Basis.from_scale(Vector3(0.8, 0.2, 0.05)), p + b * Vector3(-0.8 + k * 0.8, 1.0, 0)), col)
	for s in [-1.0, 1.0]:
		city._batch(city.m_box, city.mats.metal_dark, Transform3D(b * Basis.from_scale(Vector3(0.06, 1.0, 0.5)), p + b * Vector3(s * 1.0, 0.5, 0)), Color(1, 1, 1), false)


## An abandoned car. kind: "car", "police", "taxi"; "burnt" leaves a charred
## shell; `roll` turns it onto its side or roof.
static func car(city: City, pos: Vector3, yaw: float, paint: Color, kind := "car", roll := 0.0) -> void:
	pos.y = city.height_at(pos.x, pos.z)
	var burnt := kind == "burnt"
	var lift := 0.7
	if absf(roll) > 0.1:
		lift = 0.95 if absf(roll) < 2.0 else 1.15
	var body := city._box(Vector3(1.85, 0.75, 4.4), pos + Vector3.UP * lift, city.mats.metal_dark, Vector3(0, yaw, roll))
	var cab := city._box(Vector3(1.6, 0.6, 2.2), Vector3(0, 0.67, -0.25), city.mats.metal_dark, Vector3.ZERO, true, body)
	body.get_child(1).visible = false
	cab.get_child(1).visible = false
	var xf := body.transform
	if absf(roll) >= 2.0:
		# Keep the collider. The rolled roof has a camber and sits
		# slightly below the top of the original axis-aligned boxes.
		xf.origin.y -= lift - 1.033
	city.roads.vehicle(xf, burnt)
	if not city.fleet.has(kind):
		city.fleet[kind] = MotorPool.new().build(kind)
	city._batch(city.fleet[kind], city.mats.auto, xf, paint)
	for wz in [1.35, -1.35]:
		for s: float in [-1, 1]:
			if burnt and city.rng.randf() < 0.4:
				continue
			var rim := Transform3D(Basis(Vector3.UP, PI if s < 0 else 0.0), Vector3(s * 0.834, -0.3, wz))
			city._batch(city.wheel, city.mats.auto, xf * rim)
	if kind == "police":
		var l := OmniLight3D.new()
		l.light_color = Color(0.4, 0.5, 1.0)
		l.light_energy = 0.8
		l.omni_range = 6.0
		l.position = xf * Vector3(0.3, 1.4, -0.3)
		l.add_to_group("lamp")
		l.set_meta("base_energy", 0.8)
		city.deco.add_child(l)
	city._occupy(Vector2(pos.x, pos.z), Vector2(2.6, 2.6))


## City bus slewed across a junction.
static func bus(city: City, pos: Vector3, yaw: float) -> void:
	pos.y = city.height_at(pos.x, pos.z)
	var body := city._box(Vector3(2.55, 2.7, 11.5), pos + Vector3.UP * 1.75, city.mats.metal_dark, Vector3(0, yaw, 0))
	body.get_child(1).visible = false
	var xf := body.transform
	for section: float in [-3.84,0.0,3.84]:
		city.roads.vehicle(xf.translated_local(Vector3(0,0,section)),false)
	city._batch(MotorPool.new().bus(), city.mats.auto, xf, Color("d38f23"))
	for s: float in [-1,1]:
		for wz: float in [3.8,-3.6]:
			var rim := Basis(Vector3.UP, PI if s < 0 else 0.0).scaled_local(Vector3(1.58,1.24,1.24))
			city._batch(city.wheel, city.mats.auto, xf * Transform3D(rim, Vector3(s*1.173,-1.258,wz)))
	for end: float in [-1,1]:
		var dest := Label3D.new()
		dest.text = "42  MERIDIAN"
		dest.font_size = 48
		dest.pixel_size = 0.0037
		dest.outline_size = 0
		dest.modulate = Color(2.0, 1.2, 0.3)
		dest.position = xf * Vector3(0, 1.1, end * 5.814)
		dest.rotation.y = yaw + (PI if end < 0 else 0.0)
		city.deco.add_child(dest)
	city._occupy(Vector2(pos.x, pos.z), Vector2(6, 6))


## Abandoned traffic in the streets, a bus in the south-east junction, a
## crashed police roadblock and traffic lights.
static func place_traffic(city: City) -> void:
	city._bus(Vector3(City.RC + 1.5, 0, City.RC - 1.0), 0.75)
	var cars := [
		# north-south streets, parked and abandoned
		[Vector3(City.RC + 3.6, 0, -40), 0.05, 0], [Vector3(City.RC - 3.4, 0, -10.5), PI - 0.08, 1], [Vector3(City.RC + 2.5, 0, 33), 0.35, 2],
		[Vector3(-City.RC - 3.5, 0, -12), 0.04, 4, "taxi"], [Vector3(-City.RC + 3.6, 0, 9), PI + 0.06, 5], [Vector3(-City.RC - 1.0, 0, 40), 2.6, 0, "burnt"],
		[Vector3(-City.RC + 2.6, 0, -47), 0.4, 3], [Vector3(City.RC - 2.8, 0, 46), PI + 0.3, 6],
		# east-west streets
		[Vector3(-38, 0, -City.RC + 3.4), PI / 2, 1], [Vector3(-9, 0, -City.RC - 3.5), -PI / 2 + 0.1, 2], [Vector3(10, 0, -City.RC + 1.5), 1.1, 3, "burnt"],
		[Vector3(-40, 0, City.RC - 3.3), PI / 2 + 0.05, 6], [Vector3(-13, 0, City.RC + 3.4), -PI / 2, 4, "taxi"], [Vector3(13, 0, City.RC - 3.4), PI / 2 - 0.1, 0],
		[Vector3(36, 0, -City.RC - 3.0), -PI / 2 - 0.2, 5], [Vector3(47, 0, City.RC + 3.2), PI / 2 + 0.1, 3],
		# thrown by the pod's impact
		[Vector3(31.5, 0, 9.5), 2.2, 2, "burnt", PI / 2], [Vector3(34, 0, -9), 0.9, 1, "car", PI],
	]
	for cd in cars:
		var kind: String = cd[3] if cd.size() > 3 else "car"
		var roll: float = cd[4] if cd.size() > 4 else 0.0
		city._car(cd[0], cd[1], city.paints[cd[2]], kind, roll)
	city._wreck_fire(Vector3(-City.RC - 1.0, 1.0, 40))
	city._wreck_fire(Vector3(10, 1.0, -City.RC + 1.5))
	# a police roadblock that didn't hold, west junction
	city._jersey(Vector3(-City.RC - 4.0, 0, -City.RC + 6.5), Vector3(-City.RC + 1.0, 0, -City.RC + 7.5))
	city._jersey(Vector3(City.RC + 7.5, 0, City.RC - 9.0), Vector3(City.RC + 7.5, 0, City.RC - 4.5))
	city._jersey(Vector3(City.RC - 2.0, 0, -City.RC - 8.5), Vector3(City.RC + 3.0, 0, -City.RC - 8.5))
	for p in [Vector3(-City.RC - 2.0, 0, -City.RC + 3.0), Vector3(City.RC + 3.0, 0, -City.RC - 4.5), Vector3(-City.RC + 3.5, 0, City.RC + 4.0)]:
		city._sawhorse(Vector3(p.x, city.height_at(p.x, p.z), p.z), city.rng.randf() * TAU, city.rng.randf() < 0.5)
	# traffic lights on two corners of each junction
	for jx in [-City.RC, City.RC]:
		for jz in [-City.RC, City.RC]:
			for corner in [Vector2(-1, -1), Vector2(1, 1)]:
				var p := Vector3(jx + corner.x * (City.ROAD + 1.2), City.FLOOR_Y, jz + corner.y * (City.ROAD + 1.2))
				traffic_light(city, p, Vector3(-corner.x, 0, 0) if corner.x > 0 else Vector3(0, 0, -corner.y))


static func traffic_light(city: City, p: Vector3, arm_dir: Vector3) -> void:
	city._cyl(0.11, 5.5, p + Vector3.UP * 2.75, city.mats.pole, true)
	var tip := p + Vector3.UP * 5.3 + arm_dir * 4.0
	city._rod(p + Vector3.UP * 5.3, tip, 0.07, city.mats.pole)
	var yaw := atan2(arm_dir.x, arm_dir.z)
	for head in [tip, p + Vector3.UP * 2.6 + arm_dir * 0.2]:
		city._batch(city.m_box, city.mats.metal_dark, city._bxf(Vector3(0.36, 1.0, 0.3), head + Vector3.DOWN * 0.5, yaw))
		var side := Basis(Vector3.UP, yaw) * Vector3(1, 0, 0)
		var on := city.rng.randi() % 2
		for k in 3:
			var lm: Material = (city.mats.red if k == 0 else city.mats.amber) if k == on else city.mats.hole
			for s in [-1.0, 1.0]:
				city._emit(lm, head + Vector3.DOWN * (0.18 + k * 0.32) + side * s * 0.16, 0.09)
	city._occupy(Vector2(p.x, p.z), Vector2(0.6, 0.6))


## Sodium streetlights down every street, some broken.
static func streetlights(city: City) -> void:
	for axis in [0, 1]:
		for s in [-1.0, 1.0]:
			for side in [-1.0, 1.0]:
				var t := -54.0 + (9.0 if side > 0 else 0.0)
				while t < 56.0:
					var along := t
					t += 18.0
					if absf(absf(along) - City.RC) < 10.0:
						continue
					var off: float = s * City.RC + side * (City.ROAD + 1.2)
					var p := Vector3(off, 0, along) if axis == 0 else Vector3(along, 0, off)
					if absf(city.height_at(p.x, p.z) - City.FLOOR_Y) > 0.02:
						continue
					var inward := Vector3(-side, 0, 0) if axis == 0 else Vector3(0, 0, -side)
					city._streetlight(p, inward, city.rng.randf() < 0.18)


static func streetlight(city: City, p: Vector3, inward: Vector3, broken: bool) -> void:
	p.y = City.FLOOR_Y
	var tilt := Vector3(city.rng.randf_range(-0.12, 0.12), 0, city.rng.randf_range(-0.12, 0.12)) if broken else Vector3.ZERO
	var top := p + Vector3.UP * 7.0 + tilt * 7.0
	city._cyl(0.12, 0.8, p + Vector3.UP * 0.4, city.mats.pole, true)
	city._rod(p, top, 0.09, city.mats.pole)
	var head := top + inward * 1.6 + Vector3.DOWN * 0.15
	city._rod(top, head, 0.05, city.mats.pole)
	city._batch(city.m_box, city.mats.metal_dark, city._bxf(Vector3(0.45, 0.16, 0.8), head, atan2(inward.x, inward.z)))
	if broken:
		return
	city._batch(city.m_box, city.mats.sodium, city._bxf(Vector3(0.3, 0.04, 0.6), head + Vector3.DOWN * 0.09, atan2(inward.x, inward.z)), Color(1, 1, 1), false)
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.72, 0.42)
	l.light_energy = 1.3
	l.omni_range = 15.0
	l.omni_attenuation = 1.3
	l.position = head + Vector3.DOWN * 0.4
	l.add_to_group("lamp")
	l.set_meta("base_energy", 1.3)
	l.set_meta("can_shadow", city.rng.randf() < 0.35)
	city.deco.add_child(l)
	city._occupy(Vector2(p.x, p.z), Vector2(0.5, 0.5))


static func barrels(city: City) -> void:
	city._barrels_at([Vector3(-City.RC + 4.0, 0, -6), Vector3(City.RC - 4.2, 0, 13), Vector3(4, 0, -City.RC - 4.0), Vector3(-28.5, 0, 11),
		Vector3(31, 0, -12), Vector3(-City.RC + 3.8, 0, 30), Vector3(City.RC + 4.0, 0, -32), Vector3(-6, 0, City.RC + 3.6)])
