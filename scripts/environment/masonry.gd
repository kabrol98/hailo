extends RefCounted
## Builds a large structure as a few merged meshes, one per material, over one
## body of box and prism colliders per part(). Work in metres in `frame`.
## Edges are bevelled so they catch the light. Materials are arena.gd's `mats`
## keys, whose shaders map in world space, so nothing here needs UVs.

var arena: Node
var frame := Transform3D.IDENTITY
var body: StaticBody3D
var _st := {}
## Paint for the lower wall indoors ("" for none), and for window frames.
var dado := ""
var frame_mat := "metal_dark"
## Every window made so far, for far_lights.gd: [middle and turn, width, height].
var windows: Array = []


func _init(a: Node, at: Transform3D, surface := &"metal") -> void:
	arena = a
	frame = at
	part(surface)


## Start another body, so a big thing is several colliders to the physics
## broadphase. Its first box is what the field map draws (campaign_map.gd).
## `surface` is what boots and bullets meet (contact/surfaces.gd).
func part(surface := &"metal") -> void:
	body = StaticBody3D.new()
	body.set_meta(&"surface", surface)
	body.transform = frame
	arena.nav_region.add_child(body)


func _tool(mat: String) -> SurfaceTool:
	if not _st.has(mat):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_st[mat] = st
	return _st[mat]


func tri(mat: String, a: Vector3, b: Vector3, c: Vector3, n: Vector3) -> void:
	var st := _tool(mat)
	st.set_normal((frame.basis * n).normalized())
	if (b - a).cross(c - a).dot(n) > 0.0:
		var t := b
		b = c
		c = t
	st.add_vertex(frame * a)
	st.add_vertex(frame * b)
	st.add_vertex(frame * c)


func quad(mat: String, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3) -> void:
	tri(mat, a, b, c, n)
	tri(mat, a, c, d, n)


func box(mat: String, c: Vector3, size: Vector3, rot := Basis.IDENTITY, solid := true, bevel := 0.035) -> void:
	if solid:
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = size
		cs.shape = sh
		cs.transform = Transform3D(rot, c)
		body.add_child(cs)
	var h := size * 0.5
	var v := minf(bevel, minf(h.x, minf(h.y, h.z)) * 0.45)
	for axis in 3:
		var u := (axis + 1) % 3
		var w := (axis + 2) % 3
		for s: float in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[axis] = s
			var q: Array[Vector3] = []
			for k: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				var p := Vector3.ZERO
				p[axis] = s * h[axis]
				p[u] = k.x * (h[u] - v)
				p[w] = k.y * (h[w] - v)
				q.append(c + rot * p)
			quad(mat, q[0], q[1], q[2], q[3], rot * n)
		if v <= 0.0:
			continue
		# the bevel along each edge running in `axis`
		for su: float in [-1.0, 1.0]:
			for sw: float in [-1.0, 1.0]:
				var a := Vector3.ZERO
				var b := Vector3.ZERO
				a[u] = su * h[u]
				a[w] = sw * (h[w] - v)
				b[u] = su * (h[u] - v)
				b[w] = sw * h[w]
				var along := Vector3.ZERO
				along[axis] = h[axis] - v
				var n := Vector3.ZERO
				n[u] = su
				n[w] = sw
				quad(mat, c + rot * (a - along), c + rot * (b - along), c + rot * (b + along), c + rot * (a + along), rot * n)


## An upright prism over `pts` (convex, xz) from y0 to y1.
func prism(mat: String, pts: PackedVector2Array, y0: float, y1: float, solid := true) -> void:
	var mid := Vector2.ZERO
	for p in pts:
		mid += p / pts.size()
	for i in pts.size():
		var a := pts[i]
		var b := pts[(i + 1) % pts.size()]
		var n := Vector2(b.y - a.y, a.x - b.x)
		if n.dot(a - mid) < 0.0:
			n = -n
		quad(mat, Vector3(a.x, y0, a.y), Vector3(b.x, y0, b.y), Vector3(b.x, y1, b.y), Vector3(a.x, y1, a.y), Vector3(n.x, 0, n.y))
		if i > 0 and i < pts.size() - 1:
			for y: float in [y0, y1]:
				tri(mat, Vector3(pts[0].x, y, pts[0].y), Vector3(a.x, y, a.y), Vector3(b.x, y, b.y), Vector3.UP if y == y1 else Vector3.DOWN)
	if solid:
		var hull := PackedVector3Array()
		for p in pts:
			hull.append(Vector3(p.x, y0, p.y))
			hull.append(Vector3(p.x, y1, p.y))
		var cs := CollisionShape3D.new()
		var sh := ConvexPolygonShape3D.new()
		sh.points = hull
		cs.shape = sh
		body.add_child(cs)


## A round bar from a to b, no collider.
func rod(mat: String, a: Vector3, b: Vector3, r: float, sides := 6) -> void:
	var y := (b - a).normalized()
	var x := y.cross(Vector3.FORWARD if absf(y.z) < 0.9 else Vector3.RIGHT).normalized()
	var z := x.cross(y)
	var st := _tool(mat)
	for i in sides:
		var d0 := x * cos(TAU * i / sides) + z * sin(TAU * i / sides)
		var d1 := x * cos(TAU * (i + 1) / sides) + z * sin(TAU * (i + 1) / sides)
		for q in [[a, d0], [b, d1], [b, d0], [a, d0], [a, d1], [b, d1]]:
			st.set_normal((frame.basis * (q[1] as Vector3)).normalized())
			st.add_vertex(frame * (q[0] + q[1] * r))


## A ramp up from `foot` (the middle of its low edge) along `dir`.
func ramp(mat: String, foot: Vector3, dir: Vector3, run: float, rise: float, width: float, thick := 0.3) -> void:
	var angle := atan2(rise, run)
	var rot := Basis(Vector3.UP, atan2(-dir.x, -dir.z)) * Basis(Vector3.RIGHT, angle)
	var length := sqrt(run * run + rise * rise)
	box(mat, foot + dir * run * 0.5 + Vector3.UP * (rise * 0.5 - thick * 0.5 / cos(angle)), Vector3(width, thick, length), rot)


## A straight wall from a to b (xz), `h` tall on y0. Its outer leaf is `mat`,
## its inner one `lining`; `out` is +1 when outside lies to the left of a->b
## seen from above. Openings are [metres along to its middle, width, sill,
## head]; the ones with a sill over 0.4 m get a window frame.
func wall(a: Vector2, b: Vector2, y0: float, h: float, out: float, openings: Array = [], mat := "clad", lining := "white", t := 0.5) -> void:
	var along := (b - a).normalized()
	var length := a.distance_to(b)
	var side := Vector2(along.y, -along.x) * out
	var rot := Basis(Vector3.UP, atan2(-along.y, along.x))
	var put := func(s0: float, s1: float, lo: float, hi: float) -> void:
		if s1 - s0 < 0.02 or hi - lo < 0.02:
			return
		var m := a + along * (s0 + s1) * 0.5
		var c := Vector3(m.x, y0 + (lo + hi) * 0.5, m.y)
		var o := Vector3(side.x, 0, side.y)
		box(mat, c + o * t * 0.2, Vector3(s1 - s0, hi - lo, t * 0.6), rot)
		box(lining, c - o * t * 0.3, Vector3(s1 - s0, hi - lo, t * 0.4), rot, false, 0.0)
		# indoors: a painted dado, its stripe and a skirting, on whatever wall is there
		if dado != "" and lo < 1.0:
			var f := Vector3(m.x, y0, m.y) - o * (t * 0.5 + 0.012)
			var tall := minf(hi, 1.02) - lo
			box(dado, f + Vector3.UP * (lo + tall * 0.5), Vector3(s1 - s0, tall, 0.025), rot, false, 0.0)
			if hi >= 1.1:
				box("signal", f + Vector3.UP * 1.06, Vector3(s1 - s0, 0.07, 0.035), rot, false, 0.0)
			box(frame_mat, f + Vector3.UP * (lo + 0.07), Vector3(s1 - s0, 0.14, 0.05), rot, false, 0.0)
		if dado != "" and hi - lo > 2.0:
			var n := int((s1 - s0) / 2.4)
			for i in range(1, n + 1):
				var q := a + along * (s0 + (s1 - s0) * i / (n + 1.0))
				box(frame_mat, Vector3(q.x, y0 + (lo + hi) * 0.5, q.y) - o * (t * 0.5 + 0.01), Vector3(0.05, hi - lo, 0.03), rot, false, 0.0)
	var at := 0.0
	var list := openings.duplicate()
	list.sort_custom(func(p, q): return p[0] < q[0])
	for o: Array in list:
		var s0: float = o[0] - o[1] * 0.5
		var s1: float = o[0] + o[1] * 0.5
		put.call(at, s0, 0.0, h)
		put.call(s0, s1, 0.0, o[2])
		put.call(s0, s1, o[3], h)
		at = s1
		frame_opening(a + along * float(o[0]), rot, y0, o[1], o[2], o[3], t)
	put.call(at, length, 0.0, h)


## Steel surround, with mullions and the teeth of broken panes in a window.
func frame_opening(at: Vector2, rot: Basis, y0: float, w: float, sill: float, head: float, t: float) -> void:
	var c := Vector3(at.x, y0, at.y)
	var d := t + 0.14
	for s: float in [-1.0, 1.0]:
		box(frame_mat, c + rot * Vector3(s * (w * 0.5 - 0.06), (sill + head) * 0.5, 0), Vector3(0.12, head - sill, d), rot, false, 0.02)
	box(frame_mat, c + rot * Vector3(0, head - 0.06, 0), Vector3(w, 0.12, d), rot, false, 0.02)
	if sill < 0.4:
		return
	windows.append([frame * Transform3D(rot, c + Vector3.UP * (sill + head) * 0.5), w - 0.2, head - sill - 0.2])
	box(frame_mat, c + rot * Vector3(0, sill + 0.05, 0), Vector3(w + 0.16, 0.1, d + 0.1), rot, false, 0.02)
	var bays := maxi(int(w / 1.3), 1)
	for i in range(1, bays):
		box(frame_mat, c + rot * Vector3(-w * 0.5 + w * i / bays, (sill + head) * 0.5, 0), Vector3(0.07, head - sill, 0.1), rot, false, 0.0)
	# shards left in the corners, by a hash of the place, not the level's stream
	for i in bays:
		var k := absi(int(at.x * 7.3) * 31 + int(at.y * 5.1) * 17 + int(y0) * 7 + i * 13)
		var x0 := -w * 0.5 + w * i / bays + 0.08
		var x1 := -w * 0.5 + w * (i + 1) / bays - 0.08
		var tall := (head - sill) * (0.2 + 0.14 * (k % 5))
		var pts := [[Vector3(x0, sill + 0.1, 0), Vector3(x0, sill + 0.1 + tall, 0), Vector3(lerpf(x0, x1, 0.3 + 0.12 * (k % 4)), sill + 0.1, 0)],
			[Vector3(x1, head - 0.12, 0), Vector3(x1, head - 0.12 - tall * 0.8, 0), Vector3(lerpf(x1, x0, 0.25 + 0.15 * (k % 3)), head - 0.12, 0)]]
		for tr: Array in pts:
			for n: float in [-1.0, 1.0]:
				tri("glass", c + rot * tr[0], c + rot * tr[1], c + rot * tr[2], rot * Vector3(0, 0, n))


## A guard rail from a to b (xz) at y: posts, two bars and a kick plate, solid
## to waist height so nobody walks off, with a gap you can shoot through.
func rail(a: Vector2, b: Vector2, y: float, h := 1.05) -> void:
	var along := (b - a).normalized()
	var length := a.distance_to(b)
	var n := maxi(int(length / 1.7), 1)
	for i in n + 1:
		var p := a.lerp(b, float(i) / n)
		rod("orange", Vector3(p.x, y, p.y), Vector3(p.x, y + h, p.y), 0.035, 5)
	for k: float in [h, h * 0.55]:
		rod("orange", Vector3(a.x, y + k, a.y), Vector3(b.x, y + k, b.y), 0.03, 5)
	var m := (a + b) * 0.5
	var rot := Basis(Vector3.UP, atan2(-along.y, along.x))
	box(frame_mat, Vector3(m.x, y + 0.09, m.y), Vector3(length, 0.18, 0.05), rot, false, 0.0)
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(length, h * 0.8, 0.1)
	cs.shape = sh
	cs.transform = Transform3D(rot, Vector3(m.x, y + h * 0.4, m.y))
	body.add_child(cs)


func finish() -> void:
	for mat: String in _st:
		var st: SurfaceTool = _st[mat]
		st.index()
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = arena.mats[mat]
		arena.deco.add_child(mi)
	_st.clear()
