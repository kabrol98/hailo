extends Node3D
## One of our own supply crates, split open by what is growing in it. The
## Brood Mother sleeps with a hand on this one.

const SIZE := Vector3(1.4, 0.8, 0.92)


static func build(parent: Node, at: Vector3, yaw: float) -> Node3D:
	var c: Node3D = load("res://scripts/cutscene/seed_crate.gd").new()
	c.name = "SeedCrate"
	parent.add_child(c)
	c.position = at
	c.rotation.y = yaw
	c._make()
	return c


func _make() -> void:
	var shell := _mat(Color("6b756c"), 0.55, 0.5)
	var trim := _mat(Color("23282a"), 0.6, 0.5)
	var stripe := _mat(Color("c98a35"), 0.1, 0.7)
	var dark := _mat(Color("120f0c"), 0.0, 1.0)
	var h := SIZE * 0.5
	# a closed lid, so that her hand can lie on it
	_box(Vector3(SIZE.x - 0.06, 0.1, SIZE.z - 0.04), Vector3(0, SIZE.y - 0.07, 0), shell)
	_box(Vector3(SIZE.x - 0.3, 0.03, SIZE.z - 0.26), Vector3(0, SIZE.y - 0.012, 0), trim)
	_box(Vector3(SIZE.x - 0.1, SIZE.y - 0.16, 0.05), Vector3(0, h.y - 0.02, -h.z + 0.05), shell)
	_box(Vector3(SIZE.x - 0.1, 0.08, SIZE.z - 0.08), Vector3(0, 0.06, 0), shell)
	for x in [-1.0, 1.0]:
		for z in [-0.28, 0.28]:
			_box(Vector3(0.05, SIZE.y - 0.2, 0.07), Vector3(x * (h.x - 0.045), h.y - 0.02, z), shell)
		_box(Vector3(0.05, SIZE.y - 0.16, SIZE.z - 0.08), Vector3(x * (h.x - 0.06), h.y - 0.02, 0), shell)
		_box(Vector3(0.09, 0.22, 0.2), Vector3(x * (h.x - 0.015), h.y + 0.05, 0), trim)
		for z in [-1.0, 1.0]:
			_box(Vector3(0.1, SIZE.y - 0.02, 0.1), Vector3(x * (h.x - 0.05), h.y - 0.01, z * (h.z - 0.05)), trim)
		for y in [0.05, SIZE.y - 0.05]:
			_box(Vector3(0.085, 0.085, SIZE.z), Vector3(x * (h.x - 0.045), y, 0), trim)
	for z in [-1.0, 1.0]:
		for y in [0.05, SIZE.y - 0.05]:
			_box(Vector3(SIZE.x, 0.085, 0.085), Vector3(0, y, z * (h.z - 0.045)), trim)
	_box(Vector3(SIZE.x - 0.2, 0.05, 0.012), Vector3(0, SIZE.y - 0.16, -h.z + 0.02), stripe)
	# the front has split from inside, and what is growing there comes out
	_box(Vector3(SIZE.x - 0.16, SIZE.y - 0.2, 0.02), Vector3(0, h.y - 0.02, h.z - 0.2), dark)
	_box(Vector3(0.5, SIZE.y - 0.2, 0.04), Vector3(-0.37, h.y - 0.02, h.z - 0.045), shell, Vector3(0.0, -0.16, 0.03))
	_box(Vector3(0.42, SIZE.y - 0.2, 0.04), Vector3(0.42, h.y - 0.02, h.z - 0.04), shell, Vector3(0.0, 0.2, -0.05))
	_box(Vector3(0.38, 0.05, 0.012), Vector3(-0.4, SIZE.y - 0.18, h.z - 0.015), stripe, Vector3(0.0, -0.16, 0.03))
	_shoots()
	# nobody walks through it
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = SIZE
	cs.shape = bs
	cs.position.y = h.y
	body.add_child(cs)
	body.set_meta(&"surface", &"metal")
	add_child(body)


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


## Bright, healthy seedlings: the first ordinary green thing in the nest.
func _shoots() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 17
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 11:
		# out through the split and up toward the light
		var root := Vector3(rng.randf_range(-0.1, 0.18), rng.randf_range(0.12, 0.52), SIZE.z * 0.5 - 0.12)
		var h := rng.randf_range(0.16, 0.42)
		var lean := Vector3(rng.randf_range(-0.2, 0.2), h, rng.randf_range(0.14, 0.32))
		var top := root + lean
		_blade(st, root, top, 0.012)
		var turn := rng.randf() * TAU
		for k in 6:
			# in pairs up the stem, smaller to the top
			var a := turn + PI * (k % 2) + 0.9 * floorf(k * 0.5)
			var reach := 0.27 - 0.03 * k
			var from := root.lerp(top, 0.45 + 0.27 * floorf(k * 0.5))
			_leaf(st, from, Vector3(cos(a), 0, sin(a)), reach)
	st.generate_normals()
	var m := MeshInstance3D.new()
	m.mesh = st.commit()
	var leaf := _mat(Color("3c5a26"), 0.0, 0.6)
	leaf.cull_mode = BaseMaterial3D.CULL_DISABLED
	leaf.backlight_enabled = true
	leaf.backlight = Color("1c300e")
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
