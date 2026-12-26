extends RefCounted
## Police station, fortifications and yard.

const CivicKit = preload("res://scripts/environment/civic_kit.gd")
const City = preload("res://scripts/levels/city/district.gd")


static func build(city: City) -> void:
	var c: Material = city.mats.concrete
	var y0 := City.FLOOR_Y
	var h := 4.0
	var t := 0.5
	var hx := 9.0
	var hz := 6.0
	var z0 := City.PZ - hz
	var z1 := City.PZ + hz
	city._occupy(Vector2(-1.5, City.PZ), Vector2(12, 8))
	# ground floor: back and west walls solid, a 3 m front door and a 2.4 m east
	# door, narrower than DOOR_W: only the smaller enemies path through them
	var b := {"z": City.PZ, "hx": hx, "hz": hz, "y0": y0, "h": h, "t": t, "mat": c, "door": 3.0, "west_door": 0.0, "east_door": 2.4, "header": 1.0}
	var top := city._shell(b)
	var trim := CivicKit.new()
	trim.watch_room(top,z1)
	var dispatch := Vector3(-5.4, y0, City.PZ + 3.6)
	var counter := Vector3(3.2, y0, City.PZ - 0.4)
	trim.station(city.deco, b.merged({"dispatch": dispatch, "counter": counter}), "city")
	city._box(Vector3(hx * 2, 0.02, hz * 2), Vector3(0, City.PAVE + 0.012, City.PZ), CivicKit.duty_floor("city"), Vector3.ZERO, false)
	var ex := hx + 0.45
	# blue police band and the name over the door
	for s in [-1.0, 1.0]:
		city._box(Vector3(hx * 2 + t + 0.06, 0.35, 0.05), Vector3(0, y0 + h - 0.12, City.PZ + s * (hz + t * 0.5 + 0.03)), city.mats.blue_band, Vector3.ZERO, false)
	# barred windows on the street walls
	for s in [-1.0, 1.0]:
		for k in 2:
			var wx: float = s * (3.6 + k * 3.0)
			window_bars(city, Vector3(wx, y0 + 2.1, z1 + t * 0.5), Vector3(0, 0, 1))
		window_bars(city, Vector3(hx + t * 0.5, y0 + 2.1, City.PZ + s * 3.8), Vector3(1, 0, 0))
	# lower roof parapets (gap on the west side where the stair tower lands)
	city._box(Vector3(hx + 1.0 + 0.45, 0.9, 0.35), Vector3((-ex + 1.0) / 2, top + 0.45, z1 + 0.2), c)
	city._box(Vector3(hx + 1.0 + 0.45, 0.9, 0.35), Vector3((-ex + 1.0) / 2, top + 0.45, z0 - 0.2), c)
	var land0 := City.PZ - 2.5
	var land1 := City.PZ + 1.5
	city._box(Vector3(0.35, 0.9, land0 - (z0 - 0.4)), Vector3(-ex, top + 0.45, (land0 + z0 - 0.4) / 2), c)
	city._box(Vector3(0.35, 0.9, z1 + 0.4 - land1), Vector3(-ex, top + 0.45, (land1 + z1 + 0.4) / 2), c)
	# stair tower + ramp up the west side from the yard
	city._box(Vector3(2.8, top - y0, land1 - land0), Vector3(-hx - 0.25 - 1.4, y0 + (top - y0) / 2, (land0 + land1) / 2), c)
	city._ramp(Vector3(-hx - 1.65, y0, land1 + 10.5), Vector3(0, 0, -1), 10.5, top - y0, 2.6, city.mats.metal)
	for k in 6:
		var rz := land1 + 10.5 - k * 2.0
		var ry := y0 + (top - y0) * (k * 2.0) / 10.5
		city._rod(Vector3(-hx - 3.0, ry, rz), Vector3(-hx - 3.0, ry + 1.05, rz), 0.04, city.mats.pole, false)
	city._rod(Vector3(-hx - 3.0, y0 + 1.05, land1 + 10.5), Vector3(-hx - 3.0, top + 1.05, land1), 0.04, city.mats.pole, false)
	city._occupy(Vector2(-hx - 1.6, City.PZ + 5), Vector2(2.2, 8))
	# upper storey on the east half of the roof: a watch room with firing slots
	var ux0 := 1.0
	var h2 := 3.2
	var t2 := 0.4
	var uy := top
	var uw := hx + 0.2 - ux0
	var ucx := (ux0 + hx + 0.2) / 2
	city._box(Vector3(uw, h2, t2), Vector3(ucx, uy + h2 / 2, z0), c)
	# front wall: sill, lintel and posts, so it can be shot out of
	city._box(Vector3(uw, 1.0, t2), Vector3(ucx, uy + 0.5, z1), c)
	city._box(Vector3(uw, 0.9, t2), Vector3(ucx, uy + h2 - 0.45, z1), c)
	for k in 4:
		city._box(Vector3(0.6, h2, t2), Vector3(ux0 + 0.5 + k * (uw - 1.0) / 3.0, uy + h2 / 2, z1), c)
	# east wall the same
	city._box(Vector3(t2, 1.0, hz * 2), Vector3(hx, uy + 0.5, City.PZ), c)
	city._box(Vector3(t2, 0.9, hz * 2), Vector3(hx, uy + h2 - 0.45, City.PZ), c)
	for k in 4:
		city._box(Vector3(t2, h2, 0.6), Vector3(hx, uy + h2 / 2, z0 + 0.3 + k * (hz * 2 - 0.6) / 3.0), c)
	# west wall with a door from the lower roof
	var dz0 := City.PZ - 0.5
	var dz1 := City.PZ + 2.0
	city._box(Vector3(t2, h2, dz0 - z0), Vector3(ux0 + t2 / 2, uy + h2 / 2, (dz0 + z0) / 2), c)
	city._box(Vector3(t2, h2, z1 - dz1), Vector3(ux0 + t2 / 2, uy + h2 / 2, (dz1 + z1) / 2), c)
	city._box(Vector3(t2, 0.8, dz1 - dz0), Vector3(ux0 + t2 / 2, uy + h2 - 0.4, (dz0 + dz1) / 2), c)
	var utop := uy + h2 + 0.35
	city._box(Vector3(hx + 0.45 - ux0 + 0.2, 0.35, hz * 2 + 0.9), Vector3((ux0 + hx + 0.45) / 2 - 0.1, uy + h2 + 0.175, City.PZ), c)
	# upper roof parapet, open where the second ramp arrives
	var r0 := z0 + 0.3
	var r1 := r0 + 2.6
	city._box(Vector3(hx + 0.6 - ux0, 0.9, 0.3), Vector3((ux0 + hx + 0.6) / 2, utop + 0.45, z1 + 0.2), c)
	city._box(Vector3(hx + 0.6 - ux0, 0.9, 0.3), Vector3((ux0 + hx + 0.6) / 2, utop + 0.45, z0 - 0.15), c)
	city._box(Vector3(0.3, 0.9, hz * 2 + 0.7), Vector3(hx + 0.6, utop + 0.45, City.PZ), c)
	city._box(Vector3(0.3, 0.9, z1 + 0.35 - r1), Vector3(ux0 - 0.15, utop + 0.45, (r1 + z1 + 0.35) / 2), c)
	# second ramp: lower roof up to the watch-room roof, along the north edge
	city._ramp(Vector3(ux0 - 8.6, top, (r0 + r1) / 2), Vector3(1, 0, 0), 8.6, utop - top, 2.4, city.mats.metal)
	city._occupy(Vector2(-3, (r0 + r1) / 2), Vector2(5, 1.5))
	# inside: weapons rack, ammo cache, desks, lockers and a holding cell
	city._armory(z0 + t / 2)
	city._ammo_cache("human", Vector3(6.4, City.PAVE, City.PZ + 3.4), PI / 2)
	city._box(Vector3(3.0, 0.8, 1.0), dispatch + Vector3.UP * 0.4, city.mats.metal_dark)
	city._box(Vector3(1.0, 0.8, 2.6), counter + Vector3.UP * 0.4, city.mats.metal_dark)
	for k in 5:
		city._box(Vector3(0.55, 2.0, 0.5), Vector3(-7.4 + k * 0.6, y0 + 1.0, z1 - 0.55), city.mats.olive, Vector3.ZERO, k == 0)
	# holding cell in the north-west corner
	for k in 9:
		city._rod(Vector3(-5.6, y0, z0 + 0.3 + k * 0.4), Vector3(-5.6, y0 + 2.6, z0 + 0.3 + k * 0.4), 0.025, city.mats.pole)
	city._box(Vector3(0.12, 2.6, 3.4), Vector3(-5.6, y0 + 1.3, z0 + 1.95), city.mats.hole, Vector3.ZERO, true).visible = false
	var receiver := CivicKit.signal_face(Color("76b2bb"))
	for i in 3:
		city._deco_mesh(city.m_box, receiver, Vector3(-6.3 + i * 0.9, y0 + 1.1, City.PZ + 3.9), Vector3(0.7, 0.45, 0.05), Vector3(-0.2, 0, 0), null, false)
	city._light(Vector3(-2, y0 + h - 0.3, City.PZ), Color(1.0, 0.92, 0.78), 1.6, 12.0, true)
	city._light(Vector3(5, y0 + h - 0.3, City.PZ + 2), Color(0.85, 0.92, 1.0), 0.9, 7.0)
	city._light(Vector3(5, uy + h2 - 0.3, City.PZ), Color(1.0, 0.85, 0.65), 0.9, 8.0)
	city._box(Vector3(2.2, 0.8, 0.9), Vector3(5.0, uy + 0.4, z0 + 1.2), city.mats.metal_dark)
	# sandbags along the roof edges and out front
	city._sandbag_arc(Vector3(0, 0, z1 + 2.0), 6.5, -1.05, 1.05, 8)
	for k in 4:
		city._box(Vector3(1.5, 0.8, 0.6), Vector3(-7.0 + k * 1.7, top + 0.4, z1 - 0.6), city.mats.sandbag)
	# floodlights on the watch-room roof
	for fl in [[Vector3(8.6, utop + 1.2, z1), Vector3(City.RC, 0, City.RC)], [Vector3(8.6, utop + 1.2, z0), Vector3(City.RC, 0, -City.RC)],
			[Vector3(-8.6, top + 1.4, z0), Vector3(-City.RC, 0, -City.RC)], [Vector3(-8.6, top + 1.4, z1), Vector3(-City.RC, 0, City.RC)]]:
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
		city.deco.add_child(sl)
		sl.look_at(fl[1], Vector3.UP)
		city._rod(fl[0] - Vector3.UP * 1.2, fl[0], 0.06, city.mats.pole)
		city._deco_mesh(city.m_box, city.mats.metal_dark, fl[0], Vector3(0.5, 0.4, 0.35), sl.rotation, null, false)
	# radio mast and flag
	city._rod(Vector3(3.0, utop, City.PZ - 2.0), Vector3(3.0, utop + 9.0, City.PZ - 2.0), 0.08, city.mats.pole)
	for k in 4:
		city._rod(Vector3(3.0, utop + 2.0 + k * 2.0, City.PZ - 2.0), Vector3(3.0 + 0.8, utop + 2.0 + k * 2.0, City.PZ - 2.0), 0.03, city.mats.pole, false)
	city._rod(Vector3(-6.0, top, z1 - 0.2), Vector3(-6.0, top + 6.0, z1 - 0.2), 0.05, city.mats.pole)
	city._deco_mesh(city.m_box, city.mats.blue_band, Vector3(-5.1, top + 5.4, z1 - 0.2), Vector3(1.7, 1.0, 0.02), Vector3(0, 0, -0.08))
	yard(city, z1)


static func window_bars(city: City, p: Vector3, n: Vector3) -> void:
	var t := Vector3.UP.cross(n)
	city._batch(city.m_box, city.mats.glass, city._fxf(Vector3(1.4, 1.3, 0.04), p + n * 0.02, t, n), Color(1, 1, 1), false)
	for k in 6:
		city._batch(city.m_box, city.mats.pole, city._fxf(Vector3(0.04, 1.3, 0.04), p + n * 0.08 + t * (-0.6 + k * 0.24), t, n), Color(1, 1, 1), false)
	city._batch(city.m_box, city.mats.concrete, city._fxf(Vector3(1.7, 0.14, 0.25), p + Vector3.DOWN * 0.72 + n * 0.1, t, n), Color(1, 1, 1), false)


## The precinct yard: patrol cars, concrete barriers and crates.
static func yard(city: City, z1: float) -> void:
	city._car(Vector3(-7.5, 0, z1 + 9.0), 1.3, Color("eae9df"), "police")
	city._car(Vector3(12.0, 0, 4.0), -0.15, Color("eae9df"), "police")
	city._car(Vector3(-12.3, 0, -13.0), PI / 2, city.paints[3], "car")
	city._jersey(Vector3(-15, 0, 15.0), Vector3(-6, 0, 15.5))
	city._jersey(Vector3(5, 0, 15.5), Vector3(14, 0, 15.0))
	city._jersey(Vector3(15.3, 0, -4), Vector3(15.3, 0, -13))
	city._jersey(Vector3(-15.3, 0, -9), Vector3(-15.3, 0, -15))
	city._jersey(Vector3(-4, 0, -14.8), Vector3(5, 0, -14.8))
	for p in [Vector3(9.5, 0, 10.5), Vector3(-14.5, 0, 6), Vector3(11.5, 0, -11), Vector3(-3.5, 0, -12)]:
		city._box(Vector3(1.2, 1.2, 1.2), p + Vector3.UP * (City.FLOOR_Y + 0.6), city.mats.crate, Vector3(0, city.rng.randf() * 1.5, 0))
		if city.rng.randf() < 0.6:
			city._box(Vector3(1.2, 1.2, 1.2), p + Vector3(0.6, City.FLOOR_Y + 0.6, 0.9), city.mats.crate, Vector3(0, city.rng.randf() * 1.5, 0))
		city._occupy(Vector2(p.x, p.z), Vector2(2.2, 2.2))


## Row of concrete jersey barriers from `a` to `b`.
static func jersey(city: City, a: Vector3, b: Vector3) -> void:
	var n := maxi(1, int(round(a.distance_to(b) / 3.1)))
	var yaw := atan2(b.x - a.x, b.z - a.z)
	for i in n:
		var p := a.lerp(b, (i + 0.5) / n)
		p.y = city.height_at(p.x, p.z)
		city._box(Vector3(0.6, 0.95, 2.95), p + Vector3.UP * 0.47, city.mats.concrete, Vector3(0, yaw + city.rng.randf_range(-0.06, 0.06), 0))
		city._batch(city.m_box, city.mats.concrete, city._bxf(Vector3(0.85, 0.3, 2.95), p + Vector3.UP * 0.15, yaw), Color(1, 1, 1), false)
	var mid := (a + b) * 0.5
	city._occupy(Vector2(mid.x, mid.z), Vector2(absf(b.x - a.x) * 0.5 + 1.0, absf(b.z - a.z) * 0.5 + 1.0))
