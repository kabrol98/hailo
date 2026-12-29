extends RefCounted
## Sculpted canyon walls. A height field can only lean back; these faces stand
## in front of it and carry what it can't: beds that jut and beds worn back
## under them, buttresses, cracks, an overhanging cap. trace() finds the lines
## where the ground breaks into a cliff, face() sweeps the rock along one, and
## arch() throws a natural bridge between two ledges. Every mesh is also its
## own collider, so the navmesh, shots and the player meet the rock they see.
##
## The beds lie at fixed heights for the whole level, so one ledge can be
## followed the length of the canyon.

const STEP := 1.25
## Columns of rock per mesh (about 55 m), so the camera culls the rest.
const RUN := 44
## Nothing juts out lower than this over the ground: the biggest enemy walks
## along the foot of a wall (arena.gd's navmesh for the bulwark).
const HEAD := 3.5

var arena: Node
var mat: ShaderMaterial
var broad := FastNoiseLite.new()
var fine := FastNoiseLite.new()
## The beds, bottom up: [foot, thickness, how far it stands out, tone, hard,
## length of the blocks it breaks into].
var strata: Array = []
## Triangles made so far.
var tris := 0
## Boxes behind the rock.
var cores_made := 0


func _init(on: Node, seed_id: int) -> void:
	arena = on
	broad.seed = seed_id
	broad.frequency = 0.05
	broad.fractal_octaves = 2
	fine.seed = seed_id + 1
	fine.frequency = 0.17
	fine.fractal_octaves = 2
	mat = ShaderMaterial.new()
	mat.shader = preload("res://scripts/environment/cliff.gdshader")
	mat.set_shader_parameter("strata", load("res://assets/environment/strata.png"))
	mat.set_shader_parameter("grit", load("res://assets/environment/silt.png"))
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_id
	var y := -6.0
	var hard := false
	while y < 50.0:
		# a thick soft bed worn back, then a hard one standing out over it
		var thick := rng.randf_range(0.9, 2.3) if hard else rng.randf_range(1.6, 4.2)
		var out := rng.randf_range(0.5, 1.5) if hard else rng.randf_range(-0.3, 0.35)
		var tone := rng.randf_range(0.0, 0.45) if hard else rng.randf_range(0.45, 1.0)
		strata.append([y, thick, out, tone, hard, rng.randf_range(3.5, 9.0)])
		y += thick
		hard = not hard


## 0..1, the same for the same block of the same bed.
static func _chance(a: int, b: int) -> float:
	return absf(fmod(sin(a * 127.1 + b * 311.7) * 43758.5453, 1.0))


## Lines where `v`, sampled every `step` m on an n x n grid centred on the
## origin, crosses `level`: [{pts: PackedVector2Array, closed: bool}].
static func trace(v: PackedFloat32Array, n: int, step: float, level: float) -> Array:
	var half := (n - 1) * step * 0.5
	var next := {}
	var at := {}
	for iz in n - 1:
		for ix in n - 1:
			var i := iz * n + ix
			var c := [v[i] - level, v[i + 1] - level, v[i + n + 1] - level, v[i + n] - level]
			var below := int(c[0] < 0.0) + int(c[1] < 0.0) + int(c[2] < 0.0) + int(c[3] < 0.0)
			if below == 0 or below == 4:
				continue
			var spots := [Vector2(ix, iz), Vector2(ix + 1, iz), Vector2(ix + 1, iz + 1), Vector2(ix, iz + 1)]
			var keys := [i * 2, (i + 1) * 2 + 1, (i + n) * 2, i * 2 + 1]
			for k in 4:
				# in over this side, out over the next one that leaves
				if c[k] < 0.0 or c[(k + 1) % 4] >= 0.0:
					continue
				var m := (k + 1) % 4
				while c[(m + 1) % 4] < 0.0:
					m = (m + 1) % 4
				next[keys[k]] = keys[m]
				for e in [k, m]:
					var a: float = c[e]
					var b: float = c[(e + 1) % 4]
					at[keys[e]] = ((spots[e] as Vector2).lerp(spots[(e + 1) % 4], a / (a - b))) * step - Vector2(half, half)
	var starts := {}
	for k in next:
		starts[k] = true
	for k in next:
		starts.erase(next[k])
	var lines: Array = []
	var order: Array = starts.keys()
	order.append_array(next.keys())
	for k0 in order:
		if not next.has(k0):
			continue
		var pts := PackedVector2Array([at[k0]])
		var k: int = k0
		while next.has(k):
			var to: int = next[k]
			next.erase(k)
			k = to
			pts.append(at[k])
		var closed: bool = k == k0
		if closed:
			pts.remove_at(pts.size() - 1)
		if pts.size() > 14:
			lines.append({"pts": _even(pts, closed), "closed": closed})
	return lines


## Rounded off and cut into equal lengths.
static func _even(pts: PackedVector2Array, closed: bool) -> PackedVector2Array:
	for pass_i in 2:
		var soft := pts.duplicate()
		for i in pts.size():
			if closed or (i > 0 and i < pts.size() - 1):
				soft[i] = pts[i] * 0.5 + (pts[posmod(i - 1, pts.size())] + pts[(i + 1) % pts.size()]) * 0.25
		pts = soft
	var total := 0.0
	var count := pts.size() if closed else pts.size() - 1
	for i in count:
		total += pts[i].distance_to(pts[(i + 1) % pts.size()])
	var n := maxi(int(round(total / STEP)), 3)
	var gap := total / n
	var out := PackedVector2Array()
	var left := 0.0
	for i in count:
		var a := pts[i]
		var b := pts[(i + 1) % pts.size()]
		var l := a.distance_to(b)
		while left < l:
			out.append(a.lerp(b, left / l))
			left += gap
		left -= l
	if closed and out.size() > n:
		out.resize(n)
	return out


## Rock along a trace() line. `low`: +1 when the low ground is on the line's
## left, -1 when it is on the right. `back`: how far behind the line the upper
## ground starts. `lip`: how far the cap stands over that ground. `keep`: one
## byte a point, 0 where there is no face to make. `seek`: how many steps behind
## the line to look for the upper ground.
func face(line: Dictionary, low: float, back: float, lip: float, keep := PackedByteArray(), seek := 9) -> void:
	var pts: PackedVector2Array = line.pts
	var n := pts.size()
	var cols: Array = []
	var cores: Array = []
	cores.resize(n)
	for i in n:
		if not keep.is_empty() and keep[i] == 0:
			cols.append(null)
			continue
		var a := pts[posmod(i - 1, n)] if line.closed or i > 0 else pts[i]
		var b := pts[(i + 1) % n] if line.closed or i < n - 1 else pts[i]
		var d := (b - a).normalized()
		var out := Vector2(d.y, -d.x) * low
		var p := pts[i]
		var lo: float = minf(arena.height_at(p.x + out.x * 1.0, p.y + out.y * 1.0), arena.height_at(p.x + out.x * 2.4, p.y + out.y * 2.4))
		# the upper ground may only begin some way behind the line
		var hi := -1e9
		var deep := back
		for step in seek:
			var reach := back + step * 1.3
			var h: float = arena.height_at(p.x - out.x * reach, p.y - out.y * reach)
			if h < hi + 0.6:
				break
			hi = h
			deep = reach
		# (no kerb where a path comes down to the floor: that is a slope)
		cols.append(_column(p, i * STEP, out, lo, hi, deep, lip) if hi - lo > 0.9 else null)
		cores[i] = [p, out, lo, hi, deep]
	var i0 := 0
	var last := n if line.closed else n - 1
	while i0 < last:
		var i1 := mini(i0 + RUN, last)
		_mesh(cols, i0, i1, low)
		_core(cols, cores, i0, i1)
		i0 = i1


## The face is a sheet, hollow behind: whoever fell onto a ledge hard enough
## went through it and never got out. Boxes fill the hollow, each as far forward
## as the rock before it allows. (Not under the navmesh's source: nobody walks
## on them.)
func _core(cols: Array, cores: Array, i0: int, i1: int) -> void:
	const TALL := 2.0
	var body := StaticBody3D.new()
	body.name = "Core"
	body.set_meta(&"surface", &"stone")
	var n := cols.size()
	for i in range(i0, i1, 2):
		var span: Array = []
		for k in 3:
			var j := (i + k) % n
			if cols[j] == null or (i + k >= n and k > 0 and cols[n - 1] == null):
				break
			span.append(j)
		if span.size() < 2:
			continue
		var a: Array = cores[span[0]]
		var b: Array = cores[span[-1]]
		var along: Vector2 = b[0] - a[0]
		# (the end of an open line, not joined to its start)
		if along.length() > STEP * 3.0 or along.length() < 0.3:
			continue
		var out := Vector2(along.y, -along.x).normalized()
		if out.dot(a[1]) < 0.0:
			out = -out
		var mid: Vector2 = (a[0] + b[0]) * 0.5
		var top := 1e9
		var y := 1e9
		var deep := 1e9
		for j: int in span:
			top = minf(top, cores[j][3] - 0.1)
			y = minf(y, cores[j][2] - 1.0)
			deep = minf(deep, cores[j][4] - 0.4)
		while y < top - 0.2:
			var y1 := minf(y + TALL, top)
			var front := 1e9
			for j: int in span:
				var pts: PackedVector3Array = cols[j][0]
				# the last three are the cap
				for k in pts.size() - 3:
					if pts[mini(k + 1, pts.size() - 4)].y >= y and pts[maxi(k - 1, 0)].y <= y1:
						front = minf(front, (Vector2(pts[k].x, pts[k].z) - mid).dot(out))
			front -= 0.06
			if front < 1e8 and front + deep > 0.2:
				var box := BoxShape3D.new()
				box.size = Vector3(along.length(), y1 - y, front + deep)
				var c := mid + out * (front - deep) * 0.5
				var back := Vector3(-out.x, 0, -out.y)
				var shape := body.create_shape_owner(body)
				body.shape_owner_add_shape(shape, box)
				body.shape_owner_set_transform(shape, Transform3D(Basis(Vector3.UP.cross(back), Vector3.UP, back), Vector3(c.x, (y + y1) * 0.5, c.y)))
			y = y1
	if body.get_shape_owners().size() > 0:
		cores_made += body.get_shape_owners().size()
		arena.deco.add_child(body)
	else:
		body.free()


## Points up one bed: [share of its thickness, share of how far it stands out].
## A hard bed is a rounded lip, undercut below; a soft one leans back to it.
const LIP := [[0.0, 0.1], [0.22, 0.82], [0.62, 1.0], [0.9, 0.78]]
const SOFT := [[0.0, 1.0], [0.6, 0.2]]


## One column, foot to cap: [points, colours]. `s`: metres along the wall.
func _column(p: Vector2, s: float, out: Vector2, lo: float, hi: float, back: float, lip: float) -> Array:
	var tall := smoothstep(0.3, 4.5, hi - lo)
	var top := hi + lip * tall
	var swell := broad.get_noise_2dv(p) * 2.4
	var rough := fine.get_noise_2dv(p) * 0.55
	# a crack runs the height of the wall
	var crack := 1.0 - smoothstep(0.0, 0.1, absf(broad.get_noise_2dv(p * 1.7 + Vector2(311, 77))))
	var stain := clampf(broad.get_noise_2d(p.x * 0.8 - 90.0, p.y * 0.8) * 2.4 + 0.35, 0.0, 1.0)
	var at := PackedVector3Array()
	var col := PackedColorArray()
	var foot := lo - 1.3
	for k in strata.size():
		var bed: Array = strata[k]
		var hard: bool = bed[4]
		# the bed is broken across into blocks, some fallen away
		var along: float = s / bed[5] + k * 0.37
		var block := floori(along)
		var whole := _chance(block, k)
		var joint := 1.0 - smoothstep(0.0, 0.16, minf(along - block, 1.0 - along + block))
		# the bedding itself rolls gently along the canyon
		var roll := broad.get_noise_2d(p.x * 0.35, p.y * 0.35 + 500.0) * 1.6 * tall
		for row in (LIP if hard else SOFT):
			var y: float = clampf(bed[0] + bed[1] * row[0] + roll, foot, top)
			var up := y - lo
			var o: float = swell * smoothstep(0.0, 9.0, up) + rough - crack * 0.9 - 0.035 * up
			if hard:
				o += bed[2] * row[1] * (0.25 + 1.05 * whole) - joint * 0.45
			else:
				o += bed[2] * row[1] + (whole - 0.5) * 0.5 - joint * 0.2
			o = clampf(o, -0.75, 2.8)
			# nothing but a worn-back foot at head height
			var free := smoothstep(HEAD - 0.4, HEAD + 0.6, up)
			o = lerpf(minf(o, 0.1) - 0.25 * smoothstep(0.6, 2.2, up), o, free) * tall
			var x := p + out * o
			at.append(Vector3(x.x, y, x.y))
			var shade := (0.7 + 0.3 * smoothstep(-0.7, 1.2, o)) * lerpf(0.76, 1.0, smoothstep(0.0, 3.0, up))
			shade *= 1.0 - 0.3 * maxf(crack, joint * 0.7)
			# under a lip it is always in shadow
			if row[0] == 0.0 and hard:
				shade *= 0.7
			col.append(Color(shade, bed[3], stain * (1.0 if hard else smoothstep(0.0, 0.5, float(row[0]) + 0.1))))
	# the cap, back over the upper ground and down into it
	var rim := at[at.size() - 1]
	var lean := Vector3(out.x, 0, out.y)
	at.append(rim - lean * 0.5 + Vector3.UP * 0.22 * tall)
	col.append(Color(1.0, 0.7, 0.0))
	# (steeply, or where the two meet wanders with every dip in the sand)
	for tail in [[back - 0.5, 0.06], [back + 0.5, -0.6]]:
		at.append(Vector3(p.x - out.x * tail[0], hi + tail[1], p.y - out.y * tail[0]))
		col.append(Color(1.0, 0.8, 0.0))
	return [at, col]


func _mesh(cols: Array, i0: int, i1: int, low: float) -> void:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var colors := PackedColorArray()
	for i in range(i0, i1):
		var a = cols[i]
		var b = cols[(i + 1) % cols.size()]
		if a == null or b == null:
			continue
		var ap: PackedVector3Array = a[0]
		var bp: PackedVector3Array = b[0]
		var ac: PackedColorArray = a[1]
		var bc: PackedColorArray = b[1]
		if low > 0.0:
			var sp := ap
			ap = bp
			bp = sp
			var sc := ac
			ac = bc
			bc = sc
		for k in ap.size() - 1:
			if ap[k].distance_squared_to(ap[k + 1]) < 0.0004 and bp[k].distance_squared_to(bp[k + 1]) < 0.0004:
				continue
			_quad(verts, norms, colors, ap[k], bp[k], bp[k + 1], ap[k + 1], ac[k], bc[k], bc[k + 1], ac[k + 1])
	_place(verts, norms, colors)


## a, b along the foot, c over b, d over a; faceted.
func _quad(verts: PackedVector3Array, norms: PackedVector3Array, colors: PackedColorArray,
		a: Vector3, b: Vector3, c: Vector3, d: Vector3, ca: Color, cb: Color, cc: Color, cd: Color) -> void:
	for t in [[a, c, b, ca, cc, cb], [a, d, c, ca, cd, cc]]:
		var n: Vector3 = (t[0] - t[2]).cross(t[0] - t[1])
		if n.length_squared() < 1e-8:
			continue
		n = n.normalized()
		for j in 3:
			verts.append(t[j])
			norms.append(n)
			colors.append(t[j + 3])


func _place(verts: PackedVector3Array, norms: PackedVector3Array, colors: PackedColorArray) -> void:
	if verts.is_empty():
		return
	@warning_ignore("integer_division")
	tris += verts.size() / 3
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var body := StaticBody3D.new()
	body.name = "Rock"
	body.set_meta(&"surface", &"stone")
	var cs := CollisionShape3D.new()
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(verts)
	shape.backface_collision = true
	cs.shape = shape
	body.add_child(cs)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	body.add_child(mi)
	arena.nav_region.add_child(body)


## A natural bridge from `a` to `b` (points on the two ledges' tops), `wide` m
## of walkable top, thin in the middle and spreading into both walls. `rise`
## humps the middle.
func arch(a: Vector3, b: Vector3, wide: float, rise: float, slim := 1.7) -> void:
	var run := b - a
	run.y = 0.0
	var dir := run.normalized()
	var side := dir.cross(Vector3.UP)
	var steps := maxi(int(run.length() / 1.4), 8)
	const RING := 16
	var rings: Array = []
	for i in steps + 1:
		var t := float(i) / steps
		var e := absf(t * 2.0 - 1.0)
		var at := a.lerp(b, t) + Vector3.UP * (rise * 4.0 * t * (1.0 - t) - 0.18 * smoothstep(0.9, 1.0, e))
		var hw := wide * 0.5 + 2.2 * pow(e, 3.0)
		var deep := slim + 8.5 * pow(e, 2.6)
		var ring := PackedVector3Array()
		for j in RING:
			var f := float(j) / RING
			var q: Vector2
			if f < 0.375:
				# the top: flat, with worn edges
				var x := lerpf(-1.0, 1.0, f / 0.375)
				q = Vector2(x * hw, -0.3 * pow(absf(x), 6.0))
			else:
				var ang := (f - 0.375) / 0.625 * PI
				var bulge := 1.0 + 0.16 * fine.get_noise_3d(at.x + j * 5.0, j * 9.0, at.z)
				q = Vector2(cos(ang) * (hw + 0.35 * sin(ang * 3.0)) * bulge, -0.35 - sin(ang) * deep * bulge)
				# beds show along the flank
				q.x += 0.35 * sin(q.y * 3.1) * cos(ang)
			ring.append(at + side * q.x + Vector3.UP * q.y)
		rings.append(ring)
		if i < steps:
			var m := (i + 0.5) / steps
			arena._deck(a.lerp(b, m) + Vector3.UP * rise * 4.0 * m * (1.0 - m), Vector2(wide, run.length() / steps + 0.1),
				PI / 2 - Vector2(dir.x, dir.z).angle())
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var colors := PackedColorArray()
	for i in steps:
		var r0: PackedVector3Array = rings[i]
		var r1: PackedVector3Array = rings[i + 1]
		for j in RING:
			var k := (j + 1) % RING
			var c0 := Color(1.0 if j < 6 else 0.72, 0.75 if j < 6 else 0.3 + 0.12 * (j % 4), 0.0)
			_quad(verts, norms, colors, r0[j], r0[k], r1[k], r1[j], c0, c0, c0, c0)
	_place(verts, norms, colors)
