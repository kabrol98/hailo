extends Node3D
## A crate of what Command calls soil additive, burst open by what is growing
## in it. The Brood Mother sleeps round this one.

const SIZE := Vector3(1.9, 1.0, 1.2)


static func build(parent: Node, at: Vector3, yaw: float) -> Node3D:
	var c: Node3D = load("res://scripts/cutscene/seed_crate.gd").new()
	c.name = "SeedCrate"
	parent.add_child(c)
	c.position = at
	c.rotation = Vector3(0.07, yaw, 0.09)
	c._make()
	return c


func _make() -> void:
	var shell := _mat(Color("56645a"), 0.5, 0.55)
	var trim := _mat(Color("23282a"), 0.6, 0.5)
	var stripe := _mat(Color("c98a35"), 0.1, 0.7)
	_box(Vector3(SIZE.x, SIZE.y - 0.12, SIZE.z), Vector3(0, SIZE.y * 0.5, 0), shell)
	for x in [-1.0, 1.0]:
		_box(Vector3(0.12, SIZE.y + 0.04, SIZE.z + 0.08), Vector3(x * (SIZE.x * 0.5 - 0.05), SIZE.y * 0.5, 0), trim)
		# the latches it burst
		_box(Vector3(0.16, 0.2, 0.05), Vector3(x * 0.62, SIZE.y - 0.16, SIZE.z * 0.5 + 0.03), trim)
	for z in [-1.0, 1.0]:
		_box(Vector3(SIZE.x + 0.02, 0.07, 0.03), Vector3(0, 0.2, z * SIZE.z * 0.5), stripe)
	# the lid in two pieces, forced up from inside
	_box(Vector3(SIZE.x * 0.52, 0.09, SIZE.z + 0.06), Vector3(-0.52, SIZE.y + 0.12, 0), shell, Vector3(0.0, 0.0, 0.34))
	_box(Vector3(SIZE.x * 0.44, 0.09, SIZE.z + 0.06), Vector3(0.66, SIZE.y + 0.05, 0.05), shell, Vector3(0.05, 0.12, -0.42))
	var soil := _mat(Color("1d140e"), 0.0, 1.0)
	_box(Vector3(SIZE.x - 0.2, 0.1, SIZE.z - 0.14), Vector3(0, SIZE.y - 0.03, 0), soil)
	_mark("SOIL ADDITIVE", 0.17, Vector3(0, 0.56, SIZE.z * 0.5 + 0.012))
	_mark("COLONY COMMAND   ·   LOT 17   ·   DO NOT OPEN", 0.062, Vector3(0, 0.38, SIZE.z * 0.5 + 0.012))
	_shoots()


func _box(size: Vector3, at: Vector3, mat: Material, rot := Vector3.ZERO) -> void:
	var m := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	m.mesh = b
	m.material_override = mat
	m.position = at
	m.rotation = rot
	add_child(m)


func _mat(c: Color, metal: float, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.metallic = metal
	m.roughness = rough
	return m


func _mark(text: String, height: float, at: Vector3) -> void:
	var l := Label3D.new()
	l.text = text
	l.font_size = 64
	l.pixel_size = height / 64.0
	l.outline_size = 0
	l.modulate = Color("d9d4b8")
	l.shaded = true
	l.double_sided = false
	l.position = at
	add_child(l)


## Bright, healthy seedlings: the first ordinary green thing in the nest.
func _shoots() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 17
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 34:
		var root := Vector3(rng.randf_range(-0.72, 0.72), SIZE.y, rng.randf_range(-0.42, 0.42))
		var h := rng.randf_range(0.22, 0.62)
		var lean := Vector3(rng.randf_range(-0.12, 0.12), h, rng.randf_range(-0.12, 0.12))
		var top := root + lean
		_blade(st, root, top, 0.012)
		var turn := rng.randf() * TAU
		for k in 6:
			# in pairs up the stem, smaller to the top
			var a := turn + PI * (k % 2) + 0.9 * floorf(k * 0.5)
			var reach := 0.17 - 0.018 * k
			var from := root.lerp(top, 0.45 + 0.27 * floorf(k * 0.5))
			_leaf(st, from, Vector3(cos(a), 0, sin(a)), reach)
	st.generate_normals()
	var m := MeshInstance3D.new()
	m.mesh = st.commit()
	var leaf := _mat(Color("5fae3a"), 0.0, 0.6)
	leaf.cull_mode = BaseMaterial3D.CULL_DISABLED
	leaf.backlight_enabled = true
	leaf.backlight = Color("3c6a1c")
	m.material_override = leaf
	add_child(m)


## A leaf that rises from the stem and droops at the tip, folded along its rib.
func _leaf(st: SurfaceTool, from: Vector3, out: Vector3, reach: float) -> void:
	var side := out.cross(Vector3.UP)
	var rows := []
	for i in 6:
		var f := i / 5.0
		var half := reach * 0.27 * sin(PI * pow(f, 0.7))
		var rib := from + out * reach * f + Vector3.UP * reach * (0.75 * f - 0.6 * f * f)
		rows.append([rib - side * half + Vector3.UP * half * 0.45, rib, rib + side * half + Vector3.UP * half * 0.45])
	for i in 5:
		for s in 2:
			var a: Vector3 = rows[i][s]
			var b: Vector3 = rows[i][s + 1]
			var c: Vector3 = rows[i + 1][s]
			var d: Vector3 = rows[i + 1][s + 1]
			for v in [a, b, c, b, d, c]:
				st.add_vertex(v)


## A stem: a thin diamond from `a` to `b`.
func _blade(st: SurfaceTool, a: Vector3, b: Vector3, half: float) -> void:
	var d := (b - a).normalized()
	var side := d.cross(Vector3.UP if absf(d.y) < 0.9 else Vector3.RIGHT).normalized() * half
	var mid := a.lerp(b, 0.45)
	for v in [a, mid + side, b, a, b, mid - side]:
		st.add_vertex(v)
