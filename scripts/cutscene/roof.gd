extends Node3D
## The last roof in Meridian that ships still land on: a tower over the
## Mercer Park blocks, with what an evacuation leaves lying about on it.

const HALF := Vector2(21.0, 17.0)

var floods: Array[SpotLight3D] = []
var gaps: Array = []
var cover: Material
var _rng := RandomNumberGenerator.new()


## Hides the zone's own roof and the campaign's gear (consoles, beacons, rings)
## on the roofs round `at` while a scene plays there; put_back() what it returns.
static func clear(campaign: Node, scene: Node, at: Vector3) -> Array:
	var gone: Array = []
	if campaign.arena.get("evac_roof") != null:
		gone.append(campaign.arena.evac_roof)
	for n: Node3D in campaign.find_children("*", "VisualInstance3D", true, false):
		var p := n.global_position
		if n.visible and p.y > at.y - 18.0 and Vector2(p.x - at.x, p.z - at.z).length() < 110.0 and not scene.is_ancestor_of(n):
			gone.append(n)
	for n: Node3D in gone:
		n.visible = false
	return gone


static func put_back(gone: Array) -> void:
	for n: Variant in gone:
		if is_instance_valid(n):
			n.visible = true


## `gaps` in the parapet, where bridges come over it: [side (-1 west, 1 east),
## z, width]. `cover` is the material of the deck; without one it is plain felt.
static func build(parent: Node, at: Vector3, gaps: Array = [], cover: Material = null) -> Node3D:
	var r: Node3D = load("res://scripts/cutscene/roof.gd").new()
	r.gaps = gaps
	r.cover = cover
	r.name = "Roof"
	parent.add_child(r)
	r.position = at
	r._make()
	return r


class Fit extends "res://scripts/field_kit.gd":
	const TAR := Color("4b4d50")
	const STONE := Color("8d8a83")
	const PALE := Color("b7b3a6")
	const RUST := Color("7d4b31")
	const TIN := Color("6f7a7c")

	func _at(x: float, y: float, z: float, turn := Vector3.ZERO) -> void:
		frame = Transform3D(Basis.from_euler(turn), Vector3(x, y, z))

	func block(x: float, y: float, z: float, size: Vector3, col: Color, yaw := 0.0, clip := 0.02) -> void:
		var turn := Basis(Vector3.UP, yaw)
		frame = Transform3D(turn, Vector3(x, y + size.y * 0.5, z) - turn.z * size.z * 0.5)
		_plate(Vector3.ZERO, size, col, clip, 0, true)

	func done(parent: Node, called: String) -> MeshInstance3D:
		var m := MeshInstance3D.new()
		m.name = called
		m.mesh = _finish()
		parent.add_child(m)
		return m

	func slab(tall: float, gaps: Array, felt: bool) -> void:
		var w := HALF.x * 2.0
		var d := HALF.y * 2.0
		for i in 7 if felt else 0:   # felt in sheets, a little unlike one another
			for j in 5:
				_at((i - 3) * w / 7, -0.05, (j - 2) * d / 5, Vector3(-PI / 2, 0, 0))
				_plate(Vector3.ZERO, Vector3(w / 7 + 0.02, d / 5 + 0.02, 0.05), TAR.lightened(0.05 * float((i * 3 + j * 5) % 4)))
		for s: float in [-1, 1]:
			var from := -d * 0.5 - 0.4
			for g: Array in gaps + [[s, d + 0.8, d]]:
				if g[0] == s:
					var to: float = minf(g[1] - g[2] * 0.5, d * 0.5 + 0.4)
					block(s * (HALF.x + 0.2), -0.3, (from + to) * 0.5, Vector3(0.45, 1.3, to - from), STONE)
					block(s * (HALF.x + 0.2), 1.0, (from + to) * 0.5, Vector3(0.6, 0.12, to - from + 0.2), PALE)
					from = g[1] + g[2] * 0.5
			block(0, -0.3, s * (HALF.y + 0.2), Vector3(w + 0.8, 1.3, 0.45), STONE)
			block(0, 1.0, s * (HALF.y + 0.2), Vector3(w + 1.0, 0.12, 0.6), PALE)
		# the tower under it
		block(0, -tall, 0, Vector3(w + 0.4, tall - 0.3, d + 0.4), STONE.darkened(0.3))

	## The landing mark, painted by hand.
	func pad(x: float, z: float) -> void:
		for i in 28:
			var a := TAU * i / 28
			_at(x + cos(a) * 7.4, 0.004, z + sin(a) * 7.4, Vector3(-PI / 2, 0, 0))
			frame.basis = Basis(Vector3.UP, -a) * Basis(Vector3.RIGHT, -PI / 2)
			_plate(Vector3.ZERO, Vector3(0.28, 1.1, 0.006), PALE if i % 4 else SAFETY)
		for i in 14:
			_at(x + cos(TAU * i / 14) * 8.2, 0.03, z + sin(TAU * i / 14) * 8.2)
			_plate(Vector3.ZERO, Vector3(0.14, 0.12, 0.14), SAFETY, 0.02, 0, true)
			_plate(Vector3(0, 0.07, 0.03), Vector3(0.08, 0.04, 0.08), WARM, 0.01, 0, true)

	func plant() -> void:
		# stair hut with its door open and the light on
		block(-16.5, 0, -11.5, Vector3(5.0, 3.0, 4.2), STONE, 0.0, 0.05)
		block(-16.5, 3.0, -11.5, Vector3(5.5, 0.2, 4.7), PALE)
		_at(-16.5, 1.15, -9.38)
		_plate(Vector3.ZERO, Vector3(1.5, 2.3, 0.03), Color("1b1713"))
		_plate(Vector3(0, 0, 0.03), Vector3(1.2, 2.1, 0.01), WARM.darkened(0.35))
		_plate(Vector3(0, 1.35, 0.02), Vector3(0.5, 0.12, 0.1), WARM, 0.03)
		_at(-15.6, 1.1, -8.95, Vector3(0, 1.9, 0))
		_plate(Vector3.ZERO, Vector3(1.2, 2.15, 0.05), TIN, 0.02, 0, true)
		# air plant with fans, and ducts
		for k in 3:
			var x := 13.5 + (k % 2) * 3.6
			var z := -12.5 + k * 3.4
			block(x, 0.25, z, Vector3(2.8, 1.7, 2.2), TIN, 0.0, 0.06)
			block(x, 0, z, Vector3(2.4, 0.25, 1.8), RUST)
			for j in 9:
				_at(x, 0.55 + j * 0.14, z + 1.11)
				_plate(Vector3.ZERO, Vector3(2.4, 0.06, 0.04), SEAL)
			_at(x, 1.96, z, Vector3(-PI / 2, 0, 0))
			_plate(Vector3.ZERO, Vector3(1.6, 1.6, 0.12), STEEL, 0.5)
			_plate(Vector3(0, 0, 0.12), Vector3(1.35, 1.35, 0.01), SEAL, 0.42)
			for j in 4:
				_plate(Vector3(0, 0, 0.13), Vector3(1.3, 0.1, 0.02), EDGE, 0.0, j * PI / 4)
		block(17.0, 0.4, -2.5, Vector3(0.7, 0.7, 9.0), TIN)
		block(18.6, 0, 10.0, Vector3(1.6, 1.0, 1.6), TIN)
		# water tank on legs
		for a in 4:
			block(-15.0 + (1.3 if a % 2 else -1.3), 0, 11.0 + (1.3 if a < 2 else -1.3), Vector3(0.16, 3.0, 0.16), RUST)
		for i in 14:
			var a := TAU * i / 14
			_at(-15.0 + sin(a) * 2.0, 4.6, 11.0 + cos(a) * 2.0, Vector3(0, a, 0))
			_plate(Vector3.ZERO, Vector3(0.95, 3.2, 0.06), RUST.lightened(0.06 * (i % 3)), 0, 0, true)
			for h: float in [-1.2, 0.0, 1.2]:
				_plate(Vector3(0, h, 0.06), Vector3(0.95, 0.07, 0.02), SEAL)
		_at(-15.0, 6.2, 11.0, Vector3(-PI / 2, 0, 0))
		_plate(Vector3.ZERO, Vector3(4.3, 4.3, 0.12), RUST.darkened(0.2), 1.3, 0, true)
		# a mast
		block(19.0, 0, -15.0, Vector3(0.22, 11.0, 0.22), STEEL)
		for k in 6:
			block(19.0, 1.8 + k * 1.6, -15.0, Vector3(1.4 - 0.18 * k, 0.05, 0.05), EDGE, 0.6)

	func barrier(x: float, z: float, yaw: float) -> void:
		var b := Basis(Vector3.UP, yaw)
		for e: float in [-0.95, 0.95]:
			frame = Transform3D(b, Vector3(x, 0.52, z) + b.x * e)
			_plate(Vector3.ZERO, Vector3(0.05, 1.04, 0.05), EDGE, 0.01, 0, true)
			_plate(Vector3(0, -0.5, -0.25), Vector3(0.06, 0.05, 0.55), EDGE, 0.01, 0, true)
		for h: float in [0.35, 0.75, 1.02]:
			frame = Transform3D(b, Vector3(x, h, z))
			_plate(Vector3.ZERO, Vector3(1.95, 0.045, 0.04), EDGE, 0.01, 0, true)

	func bag(x: float, z: float, yaw: float, size: Vector3, col: Color) -> void:
		block(x, 0, z, size, col, yaw, size.x * 0.14)
		block(x, size.y, z, Vector3(size.x * 0.3, 0.05, 0.03), SEAL, yaw)
		block(x, size.y * 0.45, z, Vector3(size.x * 1.01, 0.03, size.z * 1.03), col.darkened(0.35), yaw)

	func sacks(x: float, z: float, yaw: float, long: int) -> void:
		for row in 3:
			for k in long - row % 2:
				var b := Basis(Vector3.UP, yaw)
				var p := Vector3(x, 0, z) + b.x * ((k - (long - 1) * 0.5 + 0.5 * (row % 2)) * 0.56)
				block(p.x, row * 0.2, p.z, Vector3(0.54, 0.21, 0.34), Color("847a63").darkened(0.08 * ((k + row) % 3)), yaw + 0.06 * sin(k * 3.0 + row), 0.09)


func _make() -> void:
	_rng.seed = 5
	var f := Fit.new()
	f.slab(position.y + 2.0, gaps, cover == null)
	if cover:
		var deck := MeshInstance3D.new()
		var top := BoxMesh.new()
		top.size = Vector3(HALF.x * 2.0, 0.3, HALF.y * 2.0)
		deck.mesh = top
		deck.material_override = cover
		deck.position.y = -0.15
		add_child(deck)
	f.pad(5.0, 0.0)
	f.plant()
	for b: Array in [[-6.6, 1.2, 1.35], [-6.9, 3.3, 1.4], [-7.2, 5.4, 1.45], [-4.4, 1.2, 1.35], [-4.7, 3.3, 1.42]]:
		f.barrier(b[0], b[1], b[2])
	for b: Array in [[-3.9, 6.4, 0.4, 0.62, 0.42, 0.24, "6b3f34"], [-3.3, 6.9, 1.1, 0.5, 0.34, 0.2, "3e4a58"], [-7.7, 7.9, 0.2, 0.7, 0.46, 0.26, "4f4a3a"], [-8.3, 6.6, 1.9, 0.44, 0.5, 0.22, "2d3530"], [-2.6, 7.6, 0.8, 0.66, 0.4, 0.26, "7a6a4c"], [-8.9, 2.0, 0.6, 0.4, 0.3, 0.2, "8a4a5a"]]:
		f.bag(b[0], b[1], b[2], Vector3(b[3], b[4], b[5]), Color(str(b[6])))
	f.sacks(-9.0, 14.6, 0.0, 6)
	f.sacks(4.0, 15.4, 0.1, 7)
	f.sacks(19.0, 4.0, 1.5, 6)
	f.done(self, "Shell")
	# lamps on stands, at the line and at the pad
	for l: Array in [[-10.5, 9.5, Vector3(-5.0, 0.6, 2.5), 7.0], [-1.0, 12.5, Vector3(4.0, 1.0, 2.0), 6.0], [14.5, 11.5, Vector3(6.0, 0.6, 0.0), 6.0]]:
		_stand(Vector3(l[0], 0, l[1]), l[2], l[3])
	var hut := OmniLight3D.new()
	hut.position = Vector3(-16.4, 1.9, -8.4)
	hut.light_color = Color(1.0, 0.78, 0.5)
	hut.light_energy = 1.6
	hut.omni_range = 7.0
	add_child(hut)


func _stand(at: Vector3, to: Vector3, energy: float) -> void:
	var f := Fit.new()
	for i in 3:
		var a := TAU * i / 3
		f.frame = Transform3D(Basis(Vector3.UP, a) * Basis(Vector3.RIGHT, 0.42), at + Vector3(0, 0.62, 0) + Vector3(sin(a), 0, cos(a)) * 0.28)
		f._plate(Vector3.ZERO, Vector3(0.05, 1.4, 0.05), f.EDGE, 0.01, 0, true)
	f.block(at.x, 1.1, at.z, Vector3(0.06, 1.8, 0.06), f.EDGE)
	var head := at + Vector3(0, 2.95, 0)
	f.frame = Transform3D(Basis.looking_at(to - head, Vector3.UP) * Basis(Vector3.UP, PI), head)
	for s: float in [-0.34, 0.34]:
		f._plate(Vector3(s, 0, -0.1), Vector3(0.6, 0.42, 0.16), f.SEAL, 0.04, 0, true)
		f._plate(Vector3(s, 0, 0.06), Vector3(0.52, 0.34, 0.01), f.LIGHT, 0.03)
	f.done(self, "Lamp")
	var l := SpotLight3D.new()
	l.light_color = Color(0.93, 0.96, 1.0)
	l.light_energy = energy
	l.spot_angle = 44.0
	l.spot_range = 26.0
	l.spot_attenuation = 0.8
	l.shadow_enabled = floods.size() < 2
	l.light_volumetric_fog_energy = 1.5
	add_child(l)
	l.look_at_from_position(global_position + head + (to - head).normalized() * 0.3, global_position + to)
	floods.append(l)
