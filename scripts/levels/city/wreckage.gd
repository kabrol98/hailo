extends RefCounted
## Impact site, collapsed building and scattered debris.

const Impact = preload("res://scripts/environment/impact.gd")
const City = preload("res://scripts/levels/city/district.gd")


## The Thorn pod: a glowing seed half-buried in its crater, one spine driven
## into the tower block behind it. The alien cache grows at the crater rim.
static func crash(city: City, o := Vector3.ZERO) -> void:
	var b := City.CRASH + o
	var ex := City.EDGE + o.x
	city._occupy(Vector2(b.x, b.z), Vector2(9, 9))
	var gy := city.height_at(b.x, b.z)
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
	city.nav_region.add_child(pod)
	var impact_parts := Impact.new()
	var rind := Impact.skin()
	rind.set_shader_parameter("seam_color", Vector3(1.0,0.044,0.211))
	var tooth := impact_parts.quill()
	city._deco_mesh(impact_parts.seed_case(), rind, Vector3.ZERO, Vector3.ONE, Vector3.ZERO, pod)
	for k in 7:
		var a := TAU * k / 7.0
		var so := Vector3(sin(a) * 1.8, city.rng.randf_range(-2.5, 2.5), cos(a) * 1.8)
		city._deco_mesh(tooth, rind, so * 1.25, Vector3(0.45, city.rng.randf_range(2.0, 3.6), 0.45), Vector3(cos(a) * 1.2, 0, -sin(a) * 1.2), pod, false)
	# the spine into the building: from the pod up through the facade at x = EDGE
	var root := Vector3(b.x + 3.0, gy + 2.5, b.z - 1.5)
	var tip := Vector3(ex + 7.0, 18.5, -5.0 + o.z)
	var hit := root.lerp(tip, (ex - root.x) / (tip.x - root.x))
	for pair: Array in [[root,tip,1.9],[root+Vector3.BACK*2.0,Vector3(ex+2.0,9.0,3.0+o.z),0.8]]:
		var a: Vector3 = pair[0]
		var end: Vector3 = pair[1]
		var blade := impact_parts.harpoon(a.distance_to(end),pair[2])
		var spine := city._deco_mesh(blade,rind,Vector3.ZERO,Vector3.ONE)
		spine.transform = city._rod_xf(a,end,1.0).orthonormalized()
	# Split the root into fingers across the facade. The main spine still
	# owns the original capsule and the two fires stay in place.
	for k in 7:
		var a := TAU * k / 7.0
		var dir := Vector3(0, sin(a), cos(a))
		var fp := hit + Vector3.LEFT*0.378 + dir*0.628
		var fe := hit + Vector3.RIGHT*0.291 + dir*(1.47+city.rng.randf_range(2.5,5.0))
		var side := Vector3.RIGHT.cross(dir)
		city._batch(tooth,rind,city._rod_xf(fp,fe,0.389),Color.WHITE,false)
		var spur := fp.lerp(fe,0.397)
		city._batch(tooth,rind,city._rod_xf(spur,fe+side*1.17-dir*0.643,0.216),Color.WHITE,false)
	var spine_body := StaticBody3D.new()
	var scs := CollisionShape3D.new()
	var scap := CapsuleShape3D.new()
	scap.radius = 1.0
	scap.height = 6.0
	scs.shape = scap
	spine_body.add_child(scs)
	spine_body.transform = Transform3D(city._rod_xf(root, root.lerp(tip, 0.25), 1.0).basis.orthonormalized(), root.lerp(tip, 0.13))
	city.nav_region.add_child(spine_body)
	# smaller spines through the crater
	for k in 9:
		var a := city.rng.randf() * TAU
		var r := city.rng.randf_range(3.5, 7.5)
		var p := Vector3(b.x + sin(a) * r, 0, b.z + cos(a) * r)
		p.y = city.height_at(p.x, p.z)
		var hgt := city.rng.randf_range(1.5, 3.8)
		var rot := Vector3(city.rng.randf_range(-0.5, 0.5), 0, city.rng.randf_range(-0.5, 0.5))
		var pose := Transform3D(Basis.from_euler(rot).scaled_local(Vector3(0.3,hgt,0.3)),p+Vector3.UP*hgt*0.4)
		city._batch(tooth,rind,pose,Color.WHITE,false)
	var paths := []
	for k in 26:
		var a := city.rng.randf() * TAU
		var r := city.rng.randf_range(4.0, 13.0)
		var p := Vector3(b.x + sin(a) * r, 0, b.z + cos(a) * r)
		p.y = city.height_at(p.x, p.z) + 0.04
		if absf(p.z - b.z) > 15.5:
			continue
		var length := city.rng.randf_range(2.0,4.5)
		var yaw := a + city.rng.randf_range(-0.3,0.3)
		paths.append([Transform3D(Basis(Vector3.UP,yaw),p),length])
	if not paths.is_empty():
		city._deco_mesh(impact_parts.runners(city,b,paths),rind,b,Vector3.ONE,Vector3.ZERO,null,false)
	torn_wall(city, hit)
	city._wreck_fire(Vector3(ex - 0.4, hit.y - 1.2, hit.z - 1.5))
	city._wreck_fire(Vector3(b.x + 3.0, gy + 2.0, b.z + 3.5))
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.25, 0.6)
	l.light_energy = 2.6
	l.omni_range = 16.0
	l.position = Vector3(b.x, gy + 4.0, b.z)
	l.add_to_group("lamp")
	l.set_meta("base_energy", 2.6)
	l.set_meta("can_shadow", true)
	city.deco.add_child(l)
	var l2 := OmniLight3D.new()
	l2.light_color = Color(1.0, 0.3, 0.6)
	l2.light_energy = 1.6
	l2.omni_range = 12.0
	l2.position = tip.lerp(root, 0.2) + Vector3(-2.0, 0, 0)
	l2.add_to_group("lamp")
	l2.set_meta("base_energy", 1.6)
	city.deco.add_child(l2)
	var cp := Vector3(b.x - 5.5, 0, b.z + 4.5)
	city._ammo_cache("alien", Vector3(cp.x, city.height_at(cp.x, cp.z), cp.z))


# Fracture the brick courses around the entry point. The plume trails up
# above the fire. Keep this seed independent of drops and street traffic.
static func torn_wall(city: City, hit: Vector3) -> void:
	var chips := RandomNumberGenerator.new()
	chips.seed = 3912
	city._soot(hit + Vector3.UP*0.46, Vector3.LEFT, 5.23, 3.08)
	for row in range(-10,11):
		var y := row*0.272
		var r := sqrt(1.0 - pow(row/10.7,2))
		var left := 2.163*r + chips.randf_range(-0.31,0.372)
		var right := 2.385*r + chips.randf_range(-0.264,0.363)
		var center := hit + Vector3(-0.171,y,(right-left)*0.5)
		city._batch(city.m_box,city.mats.hole,city._bxf(Vector3(0.102,0.273,left+right),center),Color.WHITE,false)
		for side: float in [-1,1]:
			var edge := right if side>0 else -left
			var count := chips.randi_range(1,3)
			for k in count:
				var width := chips.randf_range(0.324,0.645)
				var depth := chips.randf_range(0.206,0.52) - k*0.079
				var p := hit + Vector3(-depth*0.38,y,edge + side*(0.402*k+0.057))
				var rot := Vector3(chips.randf_range(-0.24,0.24),chips.randf_range(-0.51,0.51),0)
				var xf := Transform3D(Basis.from_euler(rot).scaled_local(Vector3(depth,0.24,width)),p)
				city._batch(city.m_box,city.mats.scorch if k==0 else city.mats.brick,xf,Color.WHITE,false)


## The north-east corner building came down into the junction: a rubble slope
## up to what is left of its first floor, wall stubs and burning wreckage.
static func ruin(city: City) -> void:
	var r := City.RUIN
	var fy := 4.6
	# what's left of the first floor, against the neighbours' walls
	city._box(Vector3(7.0, 0.35, 9.0), Vector3(r.end.x - 3.5, fy - 0.17, r.position.y + 4.5), city.mats.concrete)
	for p in [Vector2(r.end.x - 6.6, r.position.y + 0.6), Vector2(r.end.x - 6.6, r.position.y + 8.4), Vector2(r.end.x - 0.6, r.position.y + 8.4)]:
		city._box(Vector3(0.5, fy - 0.3, 0.5), Vector3(p.x, (fy - 0.3) / 2, p.y), city.mats.concrete)
	# fallen slab ramp from the rubble up onto it
	var rb := Vector3(r.end.x - 13.5, 0, r.position.y + 4.0)
	rb.y = city.height_at(rb.x, rb.z)
	city._ramp(rb, Vector3(1, 0, 0), 6.5, fy - rb.y, 3.0, city.mats.concrete)
	city._occupy(Vector2(rb.x + 3.0, rb.z), Vector2(4.0, 2.0))
	# low broken walls on the slab for cover
	city._box(Vector3(0.35, 1.1, 2.4), Vector3(r.end.x - 6.6, fy + 0.55, r.position.y + 7.4), city.mats.brick)
	city._box(Vector3(3.0, 0.9, 0.35), Vector3(r.end.x - 3.0, fy + 0.45, r.position.y + 8.8), city.mats.brick)
	# jagged facade remnants standing on the street side
	var rem := [[Vector3(r.position.x + 0.3, 0, r.position.y + 1.0), 9.5],
		[Vector3(r.end.x - 1.5, 0, r.end.y - 0.3), 7.5], [Vector3(r.end.x - 3.8, 0, r.end.y - 0.3), 3.5]]
	for e in rem:
		var p: Vector3 = e[0]
		var hh: float = e[1]
		var along_x := absf(p.z - r.end.y) < 1.0
		city._box(Vector3(2.0 if along_x else 0.5, hh, 0.5 if along_x else 2.0), p + Vector3.UP * hh * 0.5, city.mats.brick)
	# broken floor slabs leaning in the rubble
	for k in 5:
		var p := Vector3(city.rng.randf_range(r.position.x + 1, r.end.x - 8), 0, city.rng.randf_range(r.position.y + 6, r.end.y - 1))
		p.y = city.height_at(p.x, p.z)
		city._box(Vector3(city.rng.randf_range(2.0, 3.5), 0.3, city.rng.randf_range(1.5, 3.0)), p + Vector3.UP * 0.4, city.mats.concrete,
			Vector3(city.rng.randf_range(-0.5, 0.5), city.rng.randf() * TAU, city.rng.randf_range(-0.4, 0.4)))
	for k in 18:
		var p := Vector3(city.rng.randf_range(r.position.x, r.end.x), 0, city.rng.randf_range(r.position.y, r.end.y))
		p.y = city.height_at(p.x, p.z) + 0.4
		city._rod(p, p + Vector3(city.rng.randf_range(-1, 1), city.rng.randf_range(0.5, 1.5), city.rng.randf_range(-1, 1)), 0.02, city.mats.metal_dark, false)
	# floor slabs still hanging off the neighbours' walls higher up
	for e in [[Vector3(r.end.x - 3.0, 8.4, r.position.y + 6.0), Vector3(0.0, 0.0, 0.5), Vector3(6.0, 0.35, 8.0)],
			[Vector3(r.position.x + 5.0, 11.8, r.position.y + 2.5), Vector3(-0.45, 0.0, 0.0), Vector3(8.0, 0.35, 5.0)],
			[Vector3(r.end.x - 2.5, 15.2, r.position.y + 9.0), Vector3(0.0, 0.0, 0.7), Vector3(5.0, 0.35, 6.0)]]:
		city._batch(city.m_box, city.mats.concrete, Transform3D(Basis.from_euler(e[1]) * Basis.from_scale(e[2]), e[0]))
	city._batch(city.m_box, city.mats.brick, city._bxf(Vector3(0.5, 7.0, 6.0), Vector3(r.end.x - 0.25, 12.0, r.position.y + 3.0)))
	city._wreck_fire(Vector3(r.position.x + 6.0, 1.8, r.position.y + 10.0))
	city._wreck_fire(Vector3(r.end.x - 2.0, fy + 0.3, r.position.y + 2.0))


## Rubble chunks around craters, mounds and the ruin; litter on the streets.
static func debris(city: City) -> void:
	var chunk := city.m_box
	for c in city.craters + city.mounds:
		var ctr: Vector2 = c[0]
		var rad: float = c[1]
		for k in int(rad * 6):
			var a := city.rng.randf() * TAU
			var d := city.rng.randf_range(rad * 0.4, rad * 1.5)
			var p := ctr + Vector2(sin(a), cos(a)) * d
			var s := city.rng.randf_range(0.15, 0.7)
			var xf := Transform3D(Basis.from_euler(Vector3(city.rng.randf() * TAU, city.rng.randf() * TAU, city.rng.randf() * TAU)) * Basis.from_scale(Vector3(s, s * city.rng.randf_range(0.4, 1.0), s * city.rng.randf_range(0.6, 1.4))), Vector3(p.x, city.height_at(p.x, p.y) + s * 0.15, p.y))
			city._batch(chunk, city.mats.rubble if city.rng.randf() < 0.6 else city.mats.concrete, xf)
	# dust and debris along building bases near damaged facades
	for k in 140:
		var p := Vector2(city.rng.randf_range(-58, 58), city.rng.randf_range(-58, 58))
		if city._covered(p) or not city._is_free(p, 0.6):
			continue
		var s := city.rng.randf_range(0.08, 0.35)
		var xf := Transform3D(Basis.from_euler(Vector3(city.rng.randf() * 0.4, city.rng.randf() * TAU, city.rng.randf() * 0.4)) * Basis.from_scale(Vector3(s * 2.0, s * 0.5, s * 1.4)), Vector3(p.x, city.height_at(p.x, p.y) + s * 0.15, p.y))
		city._batch(chunk, city.mats.rubble, xf, Color(1, 1, 1), false)
	# hydrants and bins on the sidewalks
	for p in [Vector3(-15.6, 0, 15.8), Vector3(15.6, 0, -15.8), Vector3(28.5, 0, 15.5), Vector3(-28.5, 0, -15.5), Vector3(-15.5, 0, -28.6)]:
		p.y = city.height_at(p.x, p.z)
		city._cyl(0.18, 0.75, p + Vector3.UP * 0.37, city.mats.hydrant, true)
		city._emit(city.mats.hydrant, p + Vector3.UP * 0.8, 0.16)
