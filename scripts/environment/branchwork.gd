extends RefCounted
## A tapered sweep shared by the floodplain figs and the wind-cut snags.
## Rings store a position in XYZ and a radius in W. UVs follow the grain.

var timber := SurfaceTool.new()


static func _commit(st: SurfaceTool, material: Material, mesh: ArrayMesh = null) -> ArrayMesh:
	st.set_material(material)
	st.index()
	return st.commit(mesh)


static func _ring(at: Vector3, r: float) -> Vector4:
	return Vector4(at.x, at.y, at.z, r)


static func _pos(r: Vector4) -> Vector3:
	return Vector3(r.x, r.y, r.z)


# Parallel transport keeps the bark running along a limb, even at a bent
# elbow. Use a whole number of wraps so the seam has matching derivatives.
func _limb(rings: Array, sides: int, repeats := 1.0, trunk := false, root := false, embed := 0.0) -> void:
	var last: Array = []
	var offset := 0.0
	var grain := 0.51 if trunk else 0.82
	var ref := Vector3.RIGHT
	for j in rings.size():
		var p := _pos(rings[j])
		var radius: float = rings[j].w
		var prev := _pos(rings[maxi(0, j - 1)])
		var next := _pos(rings[mini(rings.size() - 1, j + 1)])
		var axis := prev.direction_to(next)
		if absf(ref.dot(axis)) > 0.98:
			ref = Vector3.FORWARD
		ref = ref.slide(axis).normalized()
		var side := ref.cross(axis)
		offset += prev.distance_to(p) * grain
		# Carry the bottom rim through the downhill face. Extend its bark
		# coordinates too, leaving every ring above it in the same place.
		var depth := embed if j == 0 else 0.0
		var ring: Array = []
		for i in sides + 1:
			var u := float(i) / sides
			var a := u * TAU
			var rad := ref * cos(a) + side * sin(a)
			var tangent := -ref * sin(a) + side * cos(a)
			var phase := 7.0 * a + p.y * 0.59
			var ridge := 0.079 * cos(phase) + 0.046 * sin(3.0 * a - p.y)
			if trunk:
				ridge += 0.15 * cos(phase) * (1.0 - smoothstep(0.0, 1.39, p.y))
			var v := p + rad * radius * (1.0 + ridge)
			var n := (rad + tangent * 0.31 * sin(phase) + axis * 0.08).normalized()
			var shade := clampf(0.53 + smoothstep(-0.1, 1.12, v.y) * 0.38 + ridge, 0.28, 1.0)
			var moss := 0.95 - smoothstep(0.0, 2.3, v.y) * 0.82
			var conform := 1.0 - smoothstep(0.16, 0.68, p.y) if root else 0.0
			v.y -= depth
			var uv := Vector2(u * repeats, offset - depth * grain)
			ring.append([v, n, Plane(tangent.slide(n).normalized(), -1), uv, Color(shade, moss, conform)])
			if i > 0 and j > 0:
				for pt in [last[i-1], last[i], ring[i-1], ring[i-1], last[i], ring[i]]:
					timber.set_normal(pt[1])
					timber.set_tangent(pt[2])
					timber.set_uv(pt[3])
					timber.set_color(pt[4])
					timber.add_vertex(pt[0])
		last = ring
