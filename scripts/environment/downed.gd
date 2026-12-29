extends "res://scripts/environment/kestrel.gd"
## Ships the Lancer Spire shot out of the sky, built from the expedition's own
## airframes: transports, cargo lifters, and the Heron, whose hold you can walk
## into. Every one takes a whole Transform3D, so it can lie at any angle.

const SeedCrate = preload("res://scripts/cutscene/seed_crate.gd")
## Inside the Heron's hold.
const HOLD := Vector3(6.4, 3.5, 13.0)
const DECK := 0.95

var arena: Node


func _init(on: Node = null) -> void:
	super()
	arena = on


func _part(size: Vector3, pose: Transform3D, mat: String, solid := true) -> Node3D:
	var n: Node3D = arena._box(size, Vector3.ZERO, arena.mats[mat], Vector3.ZERO, solid)
	n.transform = pose
	return n


func _turbine(pose: Transform3D, r: float, long: float) -> Node3D:
	var n: Node3D = arena._cyl(r, long, Vector3.ZERO, arena.mats.olive, true)
	n.transform = pose
	return n


static func _pose(yaw: float, pitch: float, roll: float, at: Vector3) -> Transform3D:
	return Transform3D(Basis.from_euler(Vector3(pitch, yaw, roll)), at)


## A troop transport (12 m hull, nose along +z of `pose`). `hulk`: the older,
## green one.
func transport(pose: Transform3D, hulk: bool) -> void:
	var hull := _part(Vector3(5.0, 3.4, 12.0), pose * _pose(0, 0, 0, Vector3(0, 1.1, 0)), "metal")
	var nose := _part(Vector3(4.0, 2.6, 3.5), pose * _pose(0, 0.27, -0.05, Vector3(0.3, 0.3, 7.0)), "metal_dark")
	var span := 11.0 if hulk else 10.0
	var wing := _part(Vector3(span, 0.35, 3.0), pose * _pose(0, 0, -0.2, Vector3(-4.0, 1.9, -1.0)), "metal_dark")
	var stump := _part(Vector3(3.0, 0.3, 2.4), pose * _pose(0.5, 0.2, 0.4, Vector3(5.2, 0.8, -0.5)), "metal_dark")
	var engines: Array[Transform3D] = []
	for s: float in [-1.0, 1.0]:
		engines.append(_turbine(pose * _pose(0, PI / 2, 0, Vector3(s * 1.9, 2.2, -6.5)), 0.9, 2.8).transform)
	wreck(arena.deco, hull, nose, wing, stump, engines, hulk)


## A cargo lifter (13 m hull, nose along -z). `wing_at` and `engine_at` are
## where those came to rest, in its own space.
func lifter(pose: Transform3D, title: String, wing_at: Transform3D, engine_at: Transform3D) -> void:
	var hull := _part(Vector3(5.5, 4.0, 13.0), pose * _pose(0, 0, 0, Vector3(0, 1.8, 0)), "metal")
	var cabin := _part(Vector3(4.5, 3.0, 4.5), pose * _pose(0, 0.12, 0.05, Vector3(0.2, 1.3, -8.4)), "metal_dark")
	var wing := _part(Vector3(9.0, 0.35, 3.2), pose * wing_at, "metal_dark")
	var engine := _turbine(pose * engine_at, 1.1, 3.6)
	var names := Node3D.new()
	names.name = title
	arena.deco.add_child(names)
	cargo(names, hull, cabin, wing, engine)
	_rename(names, title)


## The lifters share one set of markings; paint this one's name in.
static func _rename(names: Node, title: String) -> void:
	for l in names.find_children("*", "Label3D", true, false):
		l.text = (l.text as String).replace("KESTREL", title)


## Torn plating thrown out round a wreck, `count` pieces within `reach` m.
func litter(at: Vector3, reach: float, count: int, rng: RandomNumberGenerator, clear := 4.5) -> void:
	for i in count:
		var a := rng.randf() * TAU
		var r := sqrt(rng.randf_range(pow(clear / reach, 2.0), 1.0)) * reach
		var p := at + Vector3(cos(a), 0, sin(a)) * r
		var size := Vector3(rng.randf_range(0.6, 2.2), rng.randf_range(0.25, 0.9), rng.randf_range(0.6, 2.4))
		var tip := Vector3(rng.randf() * 0.5, rng.randf() * TAU, rng.randf() * 0.5)
		if not arena._is_free(Vector2(p.x, p.z), 1.0):
			continue
		p.y = arena.height_at(p.x, p.z) + size.y * 0.3
		shard(_part(size, Transform3D(Basis.from_euler(tip), p), "metal_dark"), size, i)
		arena._occupy(Vector2(p.x, p.z), Vector2(1.4, 1.4))


## The Heron: hold open at the tail (+z), floor DECK m over `at`, 14 identical
## supply crates in two rows and space down the middle for a bulwark.
func heron(at: Vector3, yaw: float) -> void:
	var pose := Transform3D(Basis(Vector3.UP, yaw), at)
	var hx := HOLD.x * 0.5
	var hz := HOLD.z * 0.5
	var names := Node3D.new()
	names.name = "Heron"
	arena.deco.add_child(names)
	# floor, and the tail ramp let down on the sand
	_part(Vector3(HOLD.x + 0.6, 0.5, HOLD.z), pose * _pose(0, 0, 0, Vector3(0, DECK - 0.25, 0)), "metal_dark")
	arena._deck(at + Vector3.UP * DECK, Vector2(HOLD.x, HOLD.z), yaw)
	var run := 4.4
	arena._ramp(pose * Vector3(0, -0.05, hz + run), pose.basis * Vector3(0, 0, -1), run, DECK + 0.05, 5.0, arena.mats.metal_dark)
	# walls: six bays a side, two torn out so daylight falls across the crates
	var pitch := HOLD.z / 6.0
	for s: float in [-1.0, 1.0]:
		for k in 6:
			var z := -hz + (k + 0.5) * pitch
			var torn := (s > 0.0 and k == 3) or (s < 0.0 and k == 1)
			var tall := 1.1 if torn else HOLD.y
			_part(Vector3(0.3, tall, pitch), pose * _pose(0, 0, 0, Vector3(s * (hx + 0.15), DECK + tall * 0.5, z)), "metal_dark")
			frame = pose * Transform3D(Basis(Vector3.UP, s * PI / 2), Vector3(s * (hx + 0.3), DECK + 1.6, z))
			if torn:
				_torn_bay(pitch)
			else:
				_bay(names, pitch, k == 4)
			# the inside of the same bay
			frame = pose * Transform3D(Basis(Vector3.UP, -s * PI / 2), Vector3(s * hx, DECK, z))
			_plate(Vector3(0, 0.55, 0), Vector3(pitch - 0.06, 1.08, 0.05), STEEL, 0.05)
			_plate(Vector3(0, 0.98, 0.05), Vector3(pitch - 0.2, 0.09, 0.04), RESCUE)
			if not torn:
				_plate(Vector3(0, 2.2, 0), Vector3(pitch - 0.06, 2.1, 0.03), SEAL, 0.08)
				_plate(Vector3(0, 2.2, 0.03), Vector3(pitch - 0.34, 1.8, 0.03), HIDE, 0.12)
				for j in 4:
					_plate(Vector3(0, 1.62 + j * 0.38, 0.06), Vector3(pitch - 0.6, 0.07, 0.05), STEEL, 0.02)
			# frames between the bays, wall and roof
			_plate(Vector3(-pitch * 0.5, 1.75, 0), Vector3(0.22, 3.5, 0.24), STEEL, 0.05, 0.0, true)
			_plate(Vector3(-pitch * 0.5, 1.75, 0.24), Vector3(0.1, 3.3, 0.02), EDGE)
	# roof, with one panel gone
	for k in 6:
		var z := -hz + (k + 0.5) * pitch
		if k == 2:
			continue
		_part(Vector3(HOLD.x + 0.6, 0.25, pitch), pose * _pose(0, 0, 0, Vector3(0, DECK + HOLD.y + 0.12, z)), "metal_dark")
		frame = pose * Transform3D(Basis(Vector3.RIGHT, -PI / 2), Vector3(0, DECK + HOLD.y + 0.25, z))
		_plate(Vector3.ZERO, Vector3(HOLD.x + 0.5, pitch, 0.05), SEAL, 0.1)
		_plate(Vector3(0, 0, 0.05), Vector3(HOLD.x + 0.2, pitch - 0.12, 0.05), HIDE, 0.1)
		for s: float in [-1.0, 1.0]:
			_plate(Vector3(s * 2.3, 0, 0.1), Vector3(0.3, pitch - 0.2, 0.05), IVORY)
		frame = pose * Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(0, DECK + HOLD.y, z))
		_plate(Vector3.ZERO, Vector3(HOLD.x, pitch, 0.03), SEAL)
		for j in 3:
			_plate(Vector3((j - 1) * 2.0, 0, 0.03), Vector3(1.6, pitch - 0.4, 0.05), STEEL, 0.1)
	for k in 7:
		frame = pose * Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(0, DECK + HOLD.y, -hz + k * pitch))
		_plate(Vector3.ZERO, Vector3(HOLD.x, 0.22, 0.22), STEEL, 0.04, 0.0, true)
	# bulkhead and its door
	_part(Vector3(HOLD.x + 0.6, HOLD.y + 0.3, 0.3), pose * _pose(0, 0, 0, Vector3(0, DECK + HOLD.y * 0.5, -hz - 0.15)), "metal_dark")
	frame = pose.translated_local(Vector3(0, DECK, -hz))
	_plate(Vector3(0, 1.75, 0), Vector3(HOLD.x - 0.1, 3.4, 0.05), HIDE, 0.2)
	_plate(Vector3(0, 1.25, 0.05), Vector3(1.7, 2.5, 0.09), STEEL, 0.25)
	_plate(Vector3(0, 1.25, 0.14), Vector3(1.4, 2.2, 0.06), DARK, 0.2)
	_plate(Vector3(0, 2.68, 0.05), Vector3(1.2, 0.12, 0.05), WARM)
	_stencil(names, Vector3(-2.1, 2.5, 0.08), "HERON", 0.34)
	_stencil(names, Vector3(2.1, 2.5, 0.08), "HOLD 1", 0.24)
	# tail frame and the hinge of the ramp
	frame = pose.translated_local(Vector3(0, DECK, hz))
	for s: float in [-1.0, 1.0]:
		_plate(Vector3(s * (hx + 0.1), 1.7, 0), Vector3(0.7, 3.9, 0.3), HIDE, 0.12, 0.0, true)
		_plate(Vector3(s * (hx - 0.05), 1.6, 0.3), Vector3(0.12, 2.6, 0.04), RESCUE)
		_plate(Vector3(s * (hx + 0.12), 0.75, 0.3), Vector3(0.3, 0.2, 0.05), WARM if s > 0.0 else SEAL)
	_plate(Vector3(0, 3.62, 0), Vector3(HOLD.x + 0.9, 0.62, 0.34), HIDE, 0.12, 0.0, true)
	_stencil(names, Vector3(0, 3.62, 0.36), "HERON    /    CARGO", 0.3)
	# below the floor: the keel ploughed into the sand
	for s: float in [-1.0, 1.0]:
		frame = pose * Transform3D(Basis(Vector3.UP, s * PI / 2), Vector3(s * (hx + 0.3), 0.3, 0))
		_plate(Vector3(0, 0, 0), Vector3(HOLD.z, 1.4, 0.06), STEEL, 0.2)
		_plate(Vector3(0, 0.42, 0.06), Vector3(HOLD.z - 0.4, 0.16, 0.04), RESCUE)
	# the cab went in first
	var cabin := _part(Vector3(4.5, 3.0, 4.5), pose * _pose(0, -0.16, 0.06, Vector3(0.1, 1.2, -hz - 2.4)), "metal_dark")
	cabin.get_child(1).visible = false
	_cab(names, cabin.transform)
	# one wing still on, folded down to the ground; the other torn off
	var wing := _part(Vector3(9.0, 0.35, 3.2), pose * _pose(0.12, 0.05, 0.44, Vector3(-7.2, 2.4, -1.6)), "metal_dark")
	wing.get_child(1).visible = false
	_wing(wing.transform, 9, 3.2, 0.35, HIDE, RESCUE)
	var far := _part(Vector3(9.0, 0.35, 3.2), pose * _pose(-0.7, 0.05, 0.08, Vector3(8.6, 0.55, -5.2)), "metal_dark")
	far.get_child(1).visible = false
	_wing(far.transform, 9, 3.2, 0.35, HIDE, RESCUE)
	_engine(_turbine(pose * _pose(0.4, PI / 2, 0, Vector3(6.6, 1.0, 3.6)), 1.1, 3.6).transform)
	_rename(names, "HERON")
	_crates(pose)
	# the emergency light still runs, and sun comes through the roof
	arena._light(pose * Vector3(0, DECK + 3.1, -hz + 0.9), Color(1.0, 0.36, 0.18), 1.3, 9.0)
	arena._light(pose * Vector3(0, DECK + 3.1, 2.6), Color(1.0, 0.8, 0.55), 0.9, 8.0)
	for v in [Vector2(0, 0), Vector2(0, 7), Vector2(0, -7)]:
		var c := pose * Vector3(v.x, 0, v.y)
		arena._occupy(Vector2(c.x, c.z), Vector2(6, 6))


## One outside panel of the hold, `w` m along.
func _bay(names: Node, w: float, marked: bool) -> void:
	_plate(Vector3(0, 0.15, 0), Vector3(w, 3.7, 0.05), SEAL, 0.12)
	_plate(Vector3(0, 0.15, 0.05), Vector3(w - 0.12, 3.5, 0.05), HIDE, 0.2)
	_plate(Vector3(0, -0.35, 0.1), Vector3(w - 0.1, 0.46, 0.04), RESCUE)
	_plate(Vector3(0, 0.0, 0.1), Vector3(w - 0.1, 0.08, 0.03), IVORY)
	_plate(Vector3(0, 0.95, 0.1), Vector3(w - 0.4, 1.0, 0.03), EDGE, 0.16)
	_plate(Vector3(0, 0.95, 0.13), Vector3(w - 0.54, 0.86, 0.04), DARK, 0.13)
	for j in 4:
		_plate(Vector3(0, 0.62 + j * 0.2, 0.17), Vector3(w - 0.8, 0.08, 0.05), STEEL)
	_plate(Vector3(w * 0.5, 0.15, 0.05), Vector3(0.16, 3.6, 0.13), STEEL, 0.04, 0.0, true)
	if marked:
		_stencil(names, Vector3(0, -0.34, 0.145), "HERON", 0.26)


## A bay burst outwards: jagged strips left round the hole.
func _torn_bay(w: float) -> void:
	_plate(Vector3(0, -1.1, 0), Vector3(w, 1.1, 0.06), HIDE, 0.12)
	for j in 7:
		var x := (j - 3) * w / 7.0
		var h := 0.5 + 0.45 * absf(sin(j * 2.4))
		_plate(Vector3(x, -0.55 + h * 0.5, 0.02 + 0.05 * (j % 2)), Vector3(w / 7.0 + 0.04, h, 0.05), EDGE if j % 2 else HIDE, 0.12, sin(j * 1.7) * 0.4)
		_plate(Vector3(x, 1.95 - h * 0.35, 0.02), Vector3(w / 7.0 + 0.03, h * 0.7, 0.05), DARK, 0.1, cos(j * 2.1) * 0.35)


## Two rows of the Brood Mother's crate, all alike: shut faces to the aisle, but
## for three that have split and grown out into it. One is built to copy from:
## its meshes are drawn as one instanced mesh for each part's material.
func _crates(pose: Transform3D) -> void:
	var spots: Array[Transform3D] = []
	for i in 7:
		for s: float in [-1.0, 1.0]:
			var open := (i == 2 and s > 0.0) or (i == 4 and s < 0.0) or (i == 5 and s > 0.0)
			var turn := s * PI * 0.5 + (PI if open else 0.0)
			spots.append(pose * Transform3D(Basis(Vector3.UP, turn), Vector3(s * (HOLD.x * 0.5 - 0.62), DECK, -HOLD.z * 0.5 + 1.1 + i * 1.74)))
	var one: Node3D = SeedCrate.build(arena, Vector3.ZERO, 0.0)
	var lumps := {}
	for mi: MeshInstance3D in one.find_children("*", "MeshInstance3D", true, false):
		var at := one.global_transform.affine_inverse() * mi.global_transform
		var look: Material = mi.material_override if mi.material_override else mi.get_active_material(0)
		if not lumps.has(look):
			lumps[look] = SurfaceTool.new()
		for k in mi.mesh.get_surface_count():
			lumps[look].append_from(mi.mesh, k, at)
	for look in lumps:
		arena._multimesh(lumps[look].commit(), look, spots)
	one.free()
	for t in spots:
		var body := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = SeedCrate.SIZE
		cs.shape = shape
		cs.position.y = SeedCrate.SIZE.y * 0.5
		body.add_child(cs)
		body.transform = t
		arena.nav_region.add_child(body)
