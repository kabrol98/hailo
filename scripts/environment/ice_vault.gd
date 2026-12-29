extends RefCounted
## A roof of glacier ice over one of Frost's cuts: a broken arch swept along a
## line, thick enough to read as a tunnel from outside, solid all round.

const RIBS := 13


static func _spread(v: Array, t: float) -> float:
	var f := t * (v.size() - 1)
	var i := mini(int(f), v.size() - 2)
	return lerpf(v[i], v[i + 1], f - i)


## `line` (xz), and the half width and height of the arch, each spread evenly
## over its length.
## `closed` walls off the far end (a cave).
func build(arena: Node, line: Array, wide: Array, tall: Array, seed_v: int, closed := false) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = seed_v
	# a ring every ~2.5 m
	var rings: Array = []
	var length := 0.0
	for i in line.size() - 1:
		length += (line[i] as Vector2).distance_to(line[i + 1])
	var n := maxi(int(length / 2.5), 2)
	var done := 0.0
	var i0 := 0
	for k in n + 1:
		var want := length * k / n
		while i0 < line.size() - 2 and done + (line[i0] as Vector2).distance_to(line[i0 + 1]) < want:
			done += (line[i0] as Vector2).distance_to(line[i0 + 1])
			i0 += 1
		var a: Vector2 = line[i0]
		var b: Vector2 = line[i0 + 1]
		rings.append([a.lerp(b, clampf((want - done) / a.distance_to(b), 0.0, 1.0)), _spread(wide, float(k) / n), _spread(tall, float(k) / n)])
	var inner: Array = []
	var outer: Array = []
	for i in rings.size():
		var here: Vector2 = rings[i][0]
		var dir: Vector2 = (rings[mini(i + 1, rings.size() - 1)][0] - rings[maxi(i - 1, 0)][0] as Vector2).normalized()
		var side := Vector2(-dir.y, dir.x)
		var y: float = arena.height_at(here.x, here.y)
		var w: float = rings[i][1]
		var h: float = rings[i][2]
		# the mouths flare open and break off ragged
		var mouth := 1.0 if i == 0 or (i == rings.size() - 1 and not closed) else 0.0
		var in_row := PackedVector3Array()
		var out_row := PackedVector3Array()
		for k in RIBS:
			var a := PI * k / (RIBS - 1)
			var c := cos(a)
			var s := pow(sin(a), 0.75)
			var j := r.randf_range(0.9, 1.1) + mouth * 0.08
			var slip := dir * r.randf_range(-0.5, 0.5) * (1.0 + mouth * 1.6)
			var p := here + side * c * w * j + slip
			in_row.append(Vector3(p.x, y - 1.2 + (h + 1.2) * s * j, p.y))
			var thick := r.randf_range(1.6, 3.2)
			var q := here + side * c * (w * j + thick) + slip * 0.6
			out_row.append(Vector3(q.x, y - 2.0 + (h + 2.0 + thick) * s * j, q.y))
		inner.append(in_row)
		outer.append(out_row)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var faces := PackedVector3Array()
	var tri := func(a: Vector3, b: Vector3, c: Vector3, toward: Vector3, tone: float) -> void:
		if (b - a).cross(c - a).dot(toward) > 0.0:
			var t := b
			b = c
			c = t
		st.set_color(Color(tone, 0.95, 0.12 + r.randf() * 0.2))
		for v: Vector3 in [a, b, c]:
			st.add_vertex(v)
			faces.append(v)
	for i in rings.size():
		var here: Vector2 = rings[i][0]
		var mid := Vector3(here.x, inner[i][0].y + 1.0, here.y)
		if i < rings.size() - 1:
			for k in RIBS - 1:
				for skin in 2:
					var a0: Vector3 = [inner, outer][skin][i][k]
					var a1: Vector3 = [inner, outer][skin][i][k + 1]
					var b0: Vector3 = [inner, outer][skin][i + 1][k]
					var b1: Vector3 = [inner, outer][skin][i + 1][k + 1]
					var toward := (mid - a0) * (1.0 if skin == 0 else -1.0)
					var tone := r.randf_range(0.5, 0.95)
					tri.call(a0, a1, b0, toward, tone)
					tri.call(b0, a1, b1, toward, tone * r.randf_range(0.85, 1.1))
		if i == 0 or i == rings.size() - 1:
			var out: Vector2 = rings[0][0] - rings[1][0] if i == 0 else rings[i][0] - rings[i - 1][0]
			var facing := Vector3(out.x, 0, out.y)
			for k in RIBS - 1:
				tri.call(inner[i][k], inner[i][k + 1], outer[i][k], facing, 0.9)
				tri.call(outer[i][k], inner[i][k + 1], outer[i][k + 1], facing, 0.8)
			if closed and i > 0:
				for k in RIBS - 1:
					tri.call(mid, inner[i][k], inner[i][k + 1], -facing, r.randf_range(0.5, 0.8))
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = arena.mats.glacier
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
	arena.deco.add_child(mi)
	var body := StaticBody3D.new()
	body.set_meta(&"surface", &"ice")
	var cs := CollisionShape3D.new()
	var sh := ConcavePolygonShape3D.new()
	sh.backface_collision = true
	sh.set_faces(faces)
	cs.shape = sh
	body.add_child(cs)
	arena.nav_region.add_child(body)
	# icicles along the inner crown, near the mouths
	var xfs: Array = [[], [], []]
	for i in rings.size():
		for k in 2:
			var p: Vector3 = inner[i][r.randi_range(3, RIBS - 4)]
			var len := r.randf_range(0.5, 1.7)
			xfs[(i + k) % 3].append(Transform3D(Basis.from_euler(Vector3(PI, r.randf() * TAU, 0)) * Basis.from_scale(Vector3(0.16, len, 0.16)), p + Vector3.UP * 0.2))
	for i in 3:
		arena._multimesh(arena.shards[i], arena.mats.glacier, xfs[i])
