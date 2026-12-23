extends RefCounted
## One compact, broken sheet for the lake ridges. In the vertical scale
## of the glacier, the same cuts become splits between adjacent seracs.
## The separate transparent casing around the Seed keeps its own shape.

const PROFILE := [Vector3(-0.81, 0.55, 0.53), Vector3(-0.33, 0.93, 0.66),
	Vector3(0.03, 0.99, 0.78), Vector3(0.64, 0.82, 0.92), Vector3(0.86, 0.71, 0.98),
	Vector3(0.92, 0.59, 1.0)]


static func material() -> Material:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://scripts/environment/serac.gdshader")
	mat.set_shader_parameter("powder", load("res://assets/environment/snow.png"))
	mat.set_shader_parameter("brine", load("res://assets/environment/brine.png"))
	return mat


static func slab(form: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	# A pinched seam where the smaller splinter broke out. Rotate the
	# whole fault plane from one variant to another.
	var rot := Basis(Vector3.UP, form * 1.75)
	_block(st, rot, form, -0.22, 0.78, 0.93, 1.0)
	_block(st, rot, form + 3, 0.56, 0.37, 0.79, 0.38 + 0.18 * form)
	st.generate_normals()
	st.index()
	return st.commit()


static func _block(st: SurfaceTool, rot: Basis, form: int, x: float, half_span: float, depth: float, rise: float) -> void:
	const CUTS := 11
	var ring := PackedVector3Array()
	var tone := PackedColorArray()
	var phase := form * 1.21
	var rng := RandomNumberGenerator.new()
	rng.seed = form + 614
	for row: Vector3 in PROFILE:
		var verts := PackedVector3Array()
		var colors := PackedColorArray()
		for i in CUTS:
			var a := TAU * i / CUTS + phase
			var d := Vector2.from_angle(a)
			var r := row.y / maxf(0.88, maxf(absf(d.x), absf(d.y)))
			r *= 0.938 + 0.113 * sin(a * 4.0 + phase) + rng.randf_range(-0.038, 0.038)
			var y := maxf(0.0, row.x)
			var cut := (d.y * 0.217 - d.x * 0.147 + 0.065 * cos(3.0 * a)) * y
			var h := (row.x - 0.078 * y + cut + rng.randf_range(-0.026, 0.026)) * rise
			var dx := x + d.x * half_span * r + (0.106 if x > 0.0 else -0.121) * y
			var z := d.y * r * depth + 0.136 * y * sin(phase)
			verts.append(rot * Vector3(dx, h, z))
			var seam := smoothstep(0.45, 1.0, -signf(x) * d.x)
			colors.append(Color(0.3 + 0.68 * y, row.z * (1.0 - 0.28 * seam), smoothstep(0.61, 0.86, row.x)))
		if ring.is_empty():
			_cap(st, verts, false)
		else:
			for i in CUTS:
				for k: int in [0, 1, 2, 2, 1, 3]:
					var j := i - 1 + k % 2
					st.set_color(colors[j] if k >= 2 else tone[j])
					st.add_vertex(verts[j] if k >= 2 else ring[j])
		ring = verts
		tone = colors
	_cap(st, ring, true)


static func _cap(st: SurfaceTool, ring: PackedVector3Array, top: bool) -> void:
	var centre := Vector3.ZERO
	for v in ring:
		centre += v
	centre /= ring.size()
	st.set_color(Color(0.96, 1, 0.22) if top else Color(0.3, 0.53, 0.0))
	for i in ring.size():
		st.add_vertex(ring[i - 1] if top else ring[i])
		st.add_vertex(ring[i] if top else ring[i - 1])
		st.add_vertex(centre)
