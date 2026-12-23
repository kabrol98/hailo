extends RefCounted
## Loose material washed up against a bank or at the lip of a trail.
## Sample the plane of the actual terrain triangle. A bilinear height can
## float a leaf several centimetres above the diagonal on rough ground.


const PIXELS_PER_M := 4


# Soft contact at a placed object. Red is contact, leaving the other
# channels free for surface markings. Clip at the terrain boundary.
static func stamp(site: Image, pos: Vector2, radius: float, weight := 1.0, channel := 0, density := PIXELS_PER_M) -> void:
	var center := pos * density + Vector2.ONE * (site.get_width() - 1) * 0.5
	var r := radius * density
	for y in range(maxi(0, floori(center.y - r)), mini(site.get_height(), ceili(center.y + r))):
		for x in range(maxi(0, floori(center.x - r)), mini(site.get_width(), ceili(center.x + r))):
			var d := Vector2(x, y).distance_to(center) / r
			var a := 1.0 - smoothstep(0.23, 1.0, d)
			var pixel := site.get_pixel(x, y)
			pixel[channel] = maxf(pixel[channel], a * weight)
			site.set_pixel(x, y, pixel)


static func seat(arena: Node, p: Vector2, yaw: float, size: float) -> Transform3D:
	var corner := p.floor()
	var uv := p - corner
	var sign_x := 1.0
	if uv.x + uv.y > 1.0:
		corner += Vector2.ONE
		uv -= Vector2.ONE
		sign_x = -1.0
	var h: float = arena.height_at(corner.x, corner.y)
	var dx: float = (arena.height_at(corner.x + sign_x, corner.y) - h) * sign_x
	var dz: float = (arena.height_at(corner.x, corner.y + sign_x) - h) * sign_x
	var up := Vector3(-dx, 1, -dz).normalized()
	var basis := Basis(Quaternion(Vector3.UP, up)) * Basis(Vector3.UP, yaw)
	return Transform3D(basis.scaled(Vector3.ONE * size), Vector3(p.x, h + uv.x * dx + uv.y * dz, p.y))


static func shingle(seed_id: int, dark: Color, pale: Color) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	st.set_smooth_group(-1)
	rng.seed = seed_id
	for j in 7:
		var r := 0.174 / (1.0 + j * 0.78)
		var foot := Vector3.ZERO if j == 0 else Vector3(rng.randf_range(-0.18, 0.31), 0, rng.randf_range(-0.21, 0.16))
		var shade := dark.lerp(pale, rng.randf()).srgb_to_linear()
		var ledge: Array[Vector3] = []
		var rim: Array[Vector3] = []
		var top := Vector3(rng.randf_range(-0.3, 0.34), rng.randf_range(0.25, 0.47), 0.1) * r
		var aspect := rng.randf_range(0.42, 0.85)
		var count := rng.randi_range(5, 8)
		for i in count:
			var a := TAU * i / count + rng.randf_range(-0.21, 0.21)
			var v := Vector3(cos(a), 0, sin(a) * aspect) * r * rng.randf_range(0.76, 1.22)
			rim.append(v * 1.22 + Vector3.DOWN * (0.068 + r * 0.29))
			ledge.append(v * rng.randf_range(0.55, 0.93) + top * (0.46 + 0.22 * sin(a) + rng.randf_range(-0.19, 0.21)))
		for i in count:
			for p: Vector3 in [rim[i-1], rim[i], ledge[i-1], ledge[i-1], rim[i], ledge[i], ledge[i-1], ledge[i], top]:
				st.set_color(shade * (0.31 + smoothstep(-0.012, top.y, p.y) * 0.73))
				st.add_vertex(foot + p)
	st.generate_normals()
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://scripts/environment/fracture.gdshader")
	mat.set_shader_parameter("grit", load("res://assets/environment/silt.png"))
	st.set_material(mat)
	st.index()
	return st.commit()


static func litter() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11431
	var colors := [Color("6d5b27"), Color("873f16"), Color("c28e3d"), Color("864e22"), Color("513e2d")]
	for i in 13:
		var a := rng.randf_range(-0.3, 0.4) + i * 2.4
		var v := Vector3(cos(a), 0, sin(a))
		var l := rng.randf_range(0.067, 0.23)
		var off := Vector3(rng.randf_range(-0.25, 0.29), 0.003 + 0.0004 * i, rng.randf_range(-0.19, 0.16))
		var col: Color = colors[i % colors.size()].srgb_to_linear()
		var base := off - v * (l * 0.47)
		var tip := off + v * (l * 0.53) + Vector3.UP * (l * rng.randf_range(0.02, 0.22))
		var w := v.cross(Vector3.UP) * (l * rng.randf_range(0.09, 0.22))
		for s: float in [-1, 1]:
			var side := off + w * s + Vector3.UP * l * rng.randf_range(0.018, 0.11)
			var n := (side - off).cross(v) * s
			st.set_normal(n.normalized())
			var edge := side.lerp(tip, 0.54) + w * s * 0.23
			var points := [base, side, off, side, edge, off, off, edge, tip]
			if s > 0:
				points.reverse()
			for p: Vector3 in points:
				st.set_color(col * (1.26 if p == off else 0.79 + s * 0.15))
				st.add_vertex(p)
	return _finish(st)


static func _finish(st: SurfaceTool) -> ArrayMesh:
	st.index()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.78
	st.set_material(mat)
	return st.commit()
