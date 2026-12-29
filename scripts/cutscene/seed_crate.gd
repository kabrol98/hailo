extends Node3D
## One of our own supply crates, split open by what is growing in it. The
## Brood Mother sleeps with a hand on this one.

const SIZE := Vector3(1.4, 0.8, 0.92)


## The same crate before anything grew in it, for a hold or a stack of them.
static func whole(parent: Node, at: Vector3, yaw: float) -> Node3D:
	var c := Node3D.new()
	parent.add_child(c)
	c.position = at
	c.rotation.y = yaw
	if _sealed == null:
		Shell.new().fill(c, true)
		_sealed = (c.get_node("Shell") as MeshInstance3D).mesh
	else:
		var m := MeshInstance3D.new()
		m.name = "Shell"
		m.mesh = _sealed
		c.add_child(m)
	var badge := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	badge.mesh = q
	var mat := ShaderMaterial.new()
	mat.shader = load("res://scripts/cutscene/mark.gdshader")
	for i in 3:
		mat.set_shader_parameter("wipe%d" % i, 1.0)
	badge.material_override = mat
	badge.name = "Mark"
	badge.scale = Vector3.ONE * 0.8
	badge.position = Vector3(0, SIZE.y + 0.013, 0)
	badge.rotation.x = -PI / 2
	c.add_child(badge)
	return c


static var _sealed: Mesh


static func build(parent: Node, at: Vector3, yaw: float) -> Node3D:
	var c: Node3D = load("res://scripts/cutscene/seed_crate.gd").new()
	c.name = "SeedCrate"
	parent.add_child(c)
	c.position = at
	c.rotation.y = yaw
	c._make()
	return c


## The shell: pressed panels in a steel frame, in the same worn enamel as the
## expedition's other kit. The split side has torn open from inside.
class Shell extends "res://scripts/environment/weathered_kit.gd":
	const ENAMEL := Color("66705f")
	const DEEP := Color("4a5348")
	const AMBER := Color("b9762c")
	const PIT := Color("0c0a08")

	func _at(x: float, y: float, z: float, turn := Vector3.ZERO) -> void:
		frame = Transform3D(Basis.from_euler(turn), Vector3(x, y, z))

	func fill(parent: Node, shut := false) -> void:
		var h := SIZE * 0.5
		# frame: four posts, and rails top and bottom between them
		for x: float in [-1, 1]:
			for z: float in [-1, 1]:
				_at(x * (h.x - 0.055), h.y, z * (h.z - 0.055) - 0.055)
				_plate(Vector3.ZERO, Vector3(0.11, SIZE.y - 0.012, 0.11), STEEL, 0.022, 0, true)
				for y: float in [0.05, SIZE.y - 0.055]:   # cast corners
					_at(x * (h.x - 0.075), y, z * (h.z - 0.075) - 0.081)
					_plate(Vector3.ZERO, Vector3(0.162, 0.105, 0.162), EDGE, 0.03, 0, true)
		for z: float in [-1, 1]:
			for y: float in [0.045, SIZE.y - 0.045]:
				_at(0, y, z * (h.z - 0.05) - 0.042)
				_plate(Vector3.ZERO, Vector3(SIZE.x - 0.2, 0.075, 0.084), STEEL, 0.014, 0, true)
		for x: float in [-1, 1]:
			for y: float in [0.045, SIZE.y - 0.045]:
				_at(x * (h.x - 0.05), y, -h.z + 0.09)
				_plate(Vector3.ZERO, Vector3(0.084, 0.075, SIZE.z - 0.18), STEEL, 0.014, 0, true)
		# lid: a raised pan with a rolled rim, a hinge along one edge, two catches
		_at(0, SIZE.y - 0.085, 0, Vector3(-PI / 2, 0, 0))
		_plate(Vector3.ZERO, Vector3(SIZE.x - 0.12, SIZE.z - 0.12, 0.05), SEAL, 0.03)
		_plate(Vector3(0, 0, 0.05), Vector3(SIZE.x - 0.17, SIZE.z - 0.17, 0.022), ENAMEL, 0.05)
		_plate(Vector3(0, 0, 0.072), Vector3(SIZE.x - 0.27, SIZE.z - 0.27, 0.006), DEEP, 0.05)
		_plate(Vector3(0, 0, 0.078), Vector3(SIZE.x - 0.3, SIZE.z - 0.3, 0.007), Color("394238"), 0.045)
		for x: float in [-1, 1]:
			for y: float in [-1, 1]:
				_plate(Vector3(x * (h.x - 0.115), y * (h.z - 0.115), 0.072), Vector3(0.026, 0.026, 0.01), EDGE, 0.009)
		# a shut side: three ribbed bays, a stripe and two catches
		for turn: float in ([PI, 0.0] if shut else [PI]):
			_at(0, h.y, (-1.0 if turn > 0.0 else 1.0) * (h.z - 0.075), Vector3(0, turn, 0))
			_plate(Vector3.ZERO, Vector3(SIZE.x - 0.18, SIZE.y - 0.13, 0.02), DEEP, 0.02)
			for k in 3:
				_plate(Vector3((k - 1) * 0.395, -0.03, 0.02), Vector3(0.36, SIZE.y - 0.27, 0.018), ENAMEL, 0.035)
				for j in 3:
					_plate(Vector3((k - 1) * 0.395, -0.15 + j * 0.1, 0.038), Vector3(0.29, 0.035, 0.012), DEEP, 0.012)
			_plate(Vector3(0, h.y - 0.105, 0.02), Vector3(SIZE.x - 0.22, 0.045, 0.012), AMBER, 0.008)
		# the ends: a pan, a recessed handle and its shadow
		for s: float in [-1, 1]:
			_at(s * (h.x - 0.075), h.y, 0, Vector3(0, s * PI / 2, 0))
			_plate(Vector3.ZERO, Vector3(SIZE.z - 0.18, SIZE.y - 0.13, 0.02), DEEP, 0.02)
			_plate(Vector3(0, 0, 0.02), Vector3(SIZE.z - 0.24, SIZE.y - 0.2, 0.018), ENAMEL, 0.05)
			_plate(Vector3(0, 0.08, 0.038), Vector3(0.36, 0.17, 0.012), STEEL, 0.035)
			_plate(Vector3(0, 0.08, 0.05), Vector3(0.31, 0.12, 0.004), PIT, 0.03)
			_plate(Vector3(0, 0.12, 0.05), Vector3(0.25, 0.032, 0.03), EDGE, 0.014)
			for x: float in [-1, 1]:
				_plate(Vector3(x * 0.26, 0.24, 0.038), Vector3(0.07, 0.1, 0.03), STEEL, 0.014)
				_plate(Vector3(x * 0.26, 0.235, 0.068), Vector3(0.045, 0.06, 0.014), AMBER, 0.012)
		if shut:   # a floor, for when it is seen from under
			_at(0, 0.02, 0, Vector3(PI / 2, 0, 0))
			_plate(Vector3.ZERO, Vector3(SIZE.x - 0.1, SIZE.z - 0.1, 0.012), DEEP)
		else:
			_split(h)
		var m := MeshInstance3D.new()
		m.name = "Shell"
		m.mesh = _finish()
		parent.add_child(m)

	func _split(h: Vector3) -> void:
		# a dark well behind the split, a floor to it, and the two halves of the
		# panel pushed out from within, their lips bent
		_at(0, h.y, h.z - 0.42)
		_plate(Vector3.ZERO, Vector3(SIZE.x - 0.1, SIZE.y - 0.06, 0.012), PIT)
		for s: float in [-1, 1]:
			_at(s * (h.x - 0.085), h.y, h.z - 0.24, Vector3(0, -s * PI / 2, 0))
			_plate(Vector3.ZERO, Vector3(0.36, SIZE.y - 0.1, 0.01), PIT)
		_at(0, 0.07, h.z - 0.24, Vector3(-PI / 2, 0, 0))
		_plate(Vector3.ZERO, Vector3(SIZE.x - 0.2, 0.36, 0.05), Color("2a1d13"), 0.02)
		for half: Array in [[-0.415, 0.42, -0.30, 0.03, 1.0], [0.44, 0.37, 0.36, -0.05, -1.0]]:
			_at(half[0], h.y, h.z - 0.085, Vector3(0, half[2], half[3]))
			_plate(Vector3.ZERO, Vector3(half[1], SIZE.y - 0.17, 0.018), DEEP, 0.02)
			_plate(Vector3(0, -0.02, 0.018), Vector3(float(half[1]) - 0.06, SIZE.y - 0.27, 0.016), ENAMEL, 0.035)
			for j in 3:
				_plate(Vector3(0, -0.15 + j * 0.1, 0.034), Vector3(float(half[1]) - 0.13, 0.035, 0.012), DEEP, 0.012)
			_plate(Vector3(0, h.y - 0.115, 0.018), Vector3(float(half[1]) - 0.03, 0.045, 0.012), AMBER, 0.008)
			# torn teeth along the split, curling to the light
			for j in 7:
				var y := -0.26 + j * 0.088
				var out: float = [0.05, 0.085, 0.04, 0.1, 0.06, 0.09, 0.045][j]
				frame = Transform3D(Basis.from_euler(Vector3(0, float(half[2]) - float(half[4]) * (0.5 + out * 4.0), half[3])),
					Vector3(half[0], h.y, h.z - 0.085) + Basis.from_euler(Vector3(0, half[2], half[3])) * Vector3(float(half[4]) * (float(half[1]) * 0.5 + out * 0.25), y, 0.012 + out * 0.3))
				_plate(Vector3.ZERO, Vector3(out + 0.05, 0.085, 0.007), EDGE, 0.03, 0.3 * (j % 2) - 0.15)


func _make() -> void:
	Shell.new().fill(self)
	_shoots()
	# nobody walks through it
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = SIZE
	cs.shape = bs
	cs.position.y = SIZE.y * 0.5
	body.add_child(cs)
	body.set_meta(&"surface", &"metal")
	add_child(body)


## Healthy seedlings, more of them than a crate should hold: the first
## ordinary green thing in the nest.
func _shoots() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 17
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 26:
		var front := i < 15
		var root := Vector3(rng.randf_range(-0.17, 0.2), 0.12, SIZE.z * 0.5 - rng.randf_range(0.16, 0.3))
		var top := Vector3(root.x * 1.5 + rng.randf_range(-0.1, 0.1), rng.randf_range(0.26, 0.68), SIZE.z * 0.5 + (rng.randf_range(0.02, 0.2) if front else rng.randf_range(-0.12, 0.02)))
		var knee := Vector3(lerpf(root.x, top.x, 0.55), lerpf(root.y, top.y, 0.35), lerpf(root.z, top.z, 0.75))
		var way := func(f: float) -> Vector3: return root.lerp(knee, f).lerp(knee.lerp(top, f), f)
		_stem(st, way)
		var turn := rng.randf() * TAU
		var pairs := 3 if top.y > 0.42 else 2
		for k in pairs * 2 + 1:
			var pair := k / 2
			var f := 0.5 + 0.5 * float(pair) / pairs
			var a := turn + PI * (k % 2) + 1.45 * pair
			var reach := lerpf(0.125, 0.062, float(pair) / pairs) * rng.randf_range(0.85, 1.15)
			_leaf(st, way.call(minf(f, 1.0)), Vector3(cos(a), 0, sin(a)), reach, rng.randf_range(0.25, 0.8), rng.randf())
	st.index()
	st.generate_normals()
	st.generate_tangents()
	var m := MeshInstance3D.new()
	m.name = "Shoots"
	m.mesh = st.commit()
	var leaf := ShaderMaterial.new()
	leaf.shader = load("res://scripts/cutscene/seedling.gdshader")
	m.material_override = leaf
	add_child(m)


## A leaf that rises from the stem and droops at the tip, folded along its rib
## and quilted between the veins. UV: along it, across it. Colour: how old.
func _leaf(st: SurfaceTool, from: Vector3, out: Vector3, reach: float, lift: float, age: float) -> void:
	const ROWS := 9
	const ACROSS := 4
	var side := out.cross(Vector3.UP)
	var grid := []
	for i in ROWS + 1:
		var f := float(i) / ROWS
		var half := reach * 0.34 * pow(sin(PI * pow(f, 0.62)), 0.8) + 0.0015
		var rib := from + out * reach * f * (1.0 - 0.12 * f) + Vector3.UP * reach * (lift * f - (lift + 0.28) * f * f)
		var row := []
		for j in ACROSS + 1:
			var u := (float(j) / ACROSS - 0.5) * 2.0
			var wave := 0.05 * reach * sin(f * 21.0 + u * 2.0) * absf(u)
			row.append([rib + side * half * u + Vector3.UP * (half * 0.38 * absf(u) - half * 0.22 * u * u + wave), Vector2(f, u * 0.5 + 0.5)])
		grid.append(row)
	st.set_color(Color(age, 0, 0))
	for i in ROWS:
		for j in ACROSS:
			for q: Array in [grid[i][j], grid[i + 1][j], grid[i][j + 1], grid[i][j + 1], grid[i + 1][j], grid[i + 1][j + 1]]:
				st.set_uv(q[1])
				st.add_vertex(q[0])


## A round stem along `way`, thinner to the top.
func _stem(st: SurfaceTool, way: Callable) -> void:
	st.set_color(Color(0, 1, 0))
	for i in 6:
		for j in 5:
			var ring := []
			for q: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(0, 1), Vector2(1, 0), Vector2(1, 1)]:
				var f := (i + q.x) / 6.0
				var a := (j + q.y) * TAU / 5.0
				ring.append([(way.call(f) as Vector3) + Vector3(cos(a), 0, sin(a)) * lerpf(0.006, 0.0025, f), Vector2(f, (j + q.y) / 5.0)])
			for r: Array in ring:
				st.set_uv(r[1])
				st.add_vertex(r[0])
