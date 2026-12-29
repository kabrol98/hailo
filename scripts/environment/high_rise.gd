extends RefCounted
## A many-storeyed building you fight through, on masonry.gd: floor plates with
## holes, flights of ramp between them, walls with real windows, guard rails and
## broken edges. Work in metres in the building's own frame (y 0 its ground
## floor). Every plate is registered with arena._deck(), so the campaign can
## stand things on any storey.
##
## A flight is FLIGHT_RUN long and 4.6 m wide for a STOREY's rise, and the hole
## above it is as long, so the bulwark walks up with 3.1 m over its head.

const Masonry = preload("res://scripts/environment/masonry.gd")
const STOREY := 5.5
const FLIGHT_RUN := 11.0
const FLIGHT_W := 4.6
const SLAB := 0.4

var arena: Node
var m: Masonry
var at: Vector3
var yaw := 0.0
var half: Vector2
## Its own stream: nothing here may move the level's or the game's.
var rng := RandomNumberGenerator.new()


func _init(a: Node, centre: Vector3, half_size: Vector2, seed_id: int, turn := 0.0) -> void:
	arena = a
	at = centre
	yaw = turn
	half = half_size
	rng.seed = seed_id
	m = Masonry.new(a, Transform3D(Basis(Vector3.UP, turn), centre), &"stone")


func world(p: Vector3) -> Vector3:
	return at + Basis(Vector3.UP, yaw) * p


func deck(y: float, r: Rect2) -> void:
	var c := r.get_center()
	arena._deck(world(Vector3(c.x, y, c.y)), r.size, yaw)


## `area` less `holes`, as rectangles.
static func pieces(area: Rect2, holes: Array) -> Array:
	var xs := [area.position.x, area.end.x]
	var zs := [area.position.y, area.end.y]
	for h: Rect2 in holes:
		for x: float in [h.position.x, h.end.x]:
			if x > area.position.x and x < area.end.x and not xs.has(x):
				xs.append(x)
		for z: float in [h.position.y, h.end.y]:
			if z > area.position.y and z < area.end.y and not zs.has(z):
				zs.append(z)
	xs.sort()
	zs.sort()
	var out: Array = []
	for j in zs.size() - 1:
		var from := -1
		for i in xs.size():
			var solid := false
			if i < xs.size() - 1:
				var c := Vector2((xs[i] + xs[i + 1]) * 0.5, (zs[j] + zs[j + 1]) * 0.5)
				solid = not holes.any(func(h: Rect2) -> bool: return h.has_point(c))
			if solid and from < 0:
				from = i
			elif not solid and from >= 0:
				out.append(Rect2(xs[from], zs[j], xs[i] - xs[from], zs[j + 1] - zs[j]))
				from = -1
	return out


## A floor with its top at `y`, finished in `top_mat`.
func plate(y: float, area: Rect2, holes: Array = [], mat := "concrete", top_mat := "") -> void:
	for r: Rect2 in pieces(area, holes):
		var c := r.get_center()
		m.box(mat, Vector3(c.x, y - SLAB * 0.5, c.y), Vector3(r.size.x, SLAB, r.size.y), Basis.IDENTITY, true, 0.0)
		if top_mat != "":
			m.quad(top_mat, Vector3(r.position.x, y + 0.012, r.position.y), Vector3(r.end.x, y + 0.012, r.position.y),
				Vector3(r.end.x, y + 0.012, r.end.y), Vector3(r.position.x, y + 0.012, r.end.y), Vector3.UP)
		deck(y, r)
	for h: Rect2 in holes:   # a kerb of bare slab round the hole
		for s: float in [-1.0, 1.0]:
			m.box("concrete", Vector3(h.get_center().x, y - SLAB * 0.5 - 0.06, h.get_center().y + s * (h.size.y * 0.5 + 0.06)), Vector3(h.size.x + 0.24, SLAB + 0.16, 0.12), Basis.IDENTITY, false, 0.0)
			m.box("concrete", Vector3(h.get_center().x + s * (h.size.x * 0.5 + 0.06), y - SLAB * 0.5 - 0.06, h.get_center().y), Vector3(0.12, SLAB + 0.16, h.size.y), Basis.IDENTITY, false, 0.0)


## The hole a flight from `foot` along `dir` needs in the plate it climbs to.
static func well(foot: Vector2, dir: Vector2, run := FLIGHT_RUN, width := FLIGHT_W) -> Rect2:
	var a := foot + dir * 1.6
	var b := foot + dir * run
	var side := dir.orthogonal().abs() * (width * 0.5 + 0.12)
	return Rect2(a.min(b) - side, (a - b).abs() + side * 2.0)


## One flight: the ramp with its treads, a stringer and handrail each side, and
## the rails round the well on the floor above. `guard` = false leaves the well
## open (a broken floor).
func flight(foot: Vector3, dir: Vector2, rise := STOREY, run := FLIGHT_RUN, width := FLIGHT_W, guard := true) -> void:
	var d := Vector3(dir.x, 0, dir.y)
	m.ramp("concrete", foot, d, run, rise, width, 0.32)
	var side := Vector3(-dir.y, 0, dir.x)
	var rot := Basis(Vector3.UP, atan2(-d.x, -d.z))
	var n := int(run / 0.55)
	for i in n:
		var t := (i + 0.5) / n
		m.box("metal_dark", foot + d * run * t + Vector3.UP * (rise * t + 0.012), Vector3(width - 0.3, 0.03, 0.07), rot * Basis(Vector3.RIGHT, atan2(rise, run)), false, 0.0)
	for s: float in [-1.0, 1.0]:
		var o := side * s * (width * 0.5 - 0.06)
		handrail(foot + o, foot + o + d * run + Vector3.UP * rise)
		if arena.get("rail_ends") != null:
			for end: Vector3 in [foot + o, foot + o + d * run + Vector3.UP * rise]:
				arena.rail_ends.append(m.frame * end)
	if not guard:
		return
	var h := well(Vector2(foot.x, foot.z), dir, run, width)
	var y := foot.y + rise
	var a := Vector2(foot.x, foot.z) + dir * 1.6
	var b := Vector2(foot.x, foot.z) + dir * run
	var q := dir.orthogonal() * (width * 0.5 + 0.18)
	m.rail(a + q, b + q, y)
	m.rail(a - q, b - q, y)
	m.rail(a + q, a - q, y)
	assert(h.size.x > 0.0)


## A sloping rail from a to b (points on the floor), solid to waist height.
func handrail(a: Vector3, b: Vector3, h := 1.0) -> void:
	var length := a.distance_to(b)
	var n := maxi(int(length / 1.8), 1)
	for i in n + 1:
		var p := a.lerp(b, float(i) / n)
		m.rod("orange", p, p + Vector3.UP * h, 0.03, 4)
	for k: float in [h, h * 0.5]:
		m.rod("orange", a + Vector3.UP * k, b + Vector3.UP * k, 0.028, 4)
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(0.1, h * 0.85, length)
	cs.shape = sh
	cs.transform = Transform3D(Basis.looking_at(b - a, Vector3.UP), (a + b) * 0.5 + Vector3.UP * h * 0.44)
	m.body.add_child(cs)


## One outer wall of a storey: 0 north, 1 east, 2 south, 3 west. Windows in
## bays of about `bay` metres; `doors` are [metres from the middle, width,
## head]; `gone` spans [from, to] (metres from the middle) are torn out.
func outer(side: int, y: float, h: float, doors: Array = [], gone: Array = [], bay := 5.4, mat := "concrete", lining := "lining", sill := 0.95, head := 3.7) -> void:
	var c: Array = [Vector2(-half.x, -half.y), Vector2(half.x, -half.y), Vector2(half.x, half.y), Vector2(-half.x, half.y)]
	var a: Vector2 = c[side]
	var b: Vector2 = c[(side + 1) % 4]
	var length := a.distance_to(b)
	var along := (b - a) / length
	# "metres from the middle" run along +x or +z whichever way the wall is walked
	var s := 1.0 if side < 2 else -1.0
	var cuts: Array = []
	for g: Array in gone:
		cuts.append([length * 0.5 + minf(s * g[0], s * g[1]), length * 0.5 + maxf(s * g[0], s * g[1])])
	cuts.sort_custom(func(p: Array, q: Array) -> bool: return p[0] < q[0])
	var spans: Array = []
	var from := 0.0
	for g: Array in cuts:
		if g[0] > from + 0.3:
			spans.append([from, g[0]])
		from = maxf(from, g[1])
	if length - from > 0.3:
		spans.append([from, length])
	var n := maxi(int(length / bay), 1)
	for sp: Array in spans:
		var open: Array = []
		for d: Array in doors:
			var u: float = length * 0.5 + s * float(d[0])
			if u > sp[0] and u < sp[1]:
				open.append([u - sp[0], d[1], 0.0, d[2]])
		for i in n:
			var u := length * (i + 0.5) / n
			var w := length / n - 1.7
			if u - w * 0.5 < sp[0] + 0.4 or u + w * 0.5 > sp[1] - 0.4:
				continue
			if open.any(func(o: Array) -> bool: return o[2] == 0.0 and absf(o[0] + sp[0] - u) < (o[1] + w) * 0.5 + 0.3):
				continue
			open.append([u - sp[0], w, sill, head])
		m.wall(a + along * sp[0], a + along * sp[1], y, h, 1.0, open, mat, lining, 0.5)


## The ragged lip of a broken floor along a -> b (xz) at y: lumps of slab
## hanging off it and bent bars. `out` points into the void.
func torn(a: Vector2, b: Vector2, y: float, out: Vector2, reach := 1.5) -> void:
	var along := (b - a).normalized()
	var length := a.distance_to(b)
	var u := 0.0
	while u < length - 0.2:
		var w := minf(rng.randf_range(0.5, 1.8), length - u)
		var d := rng.randf_range(0.15, reach)
		var p := a + along * (u + w * 0.5) + out * d * 0.5
		var turn := Basis(Vector3.UP, atan2(-along.y, along.x) + rng.randf_range(-0.12, 0.12)) * Basis(Vector3.RIGHT, rng.randf_range(0.0, 0.22))
		m.box("concrete", Vector3(p.x, y - SLAB * 0.55 - d * 0.05, p.y), Vector3(w, SLAB * rng.randf_range(0.6, 1.0), d), turn, false, 0.05)
		for i in rng.randi_range(1, 3):
			var q := a + along * (u + rng.randf() * w) + out * d
			var bend := Vector3(out.x, 0, out.y) * rng.randf_range(0.3, 1.1) + Vector3.DOWN * rng.randf_range(-0.2, 0.9)
			var root := Vector3(q.x, y - 0.2, q.y)
			m.rod("rust", root - Vector3(out.x, 0, out.y) * 0.2, root + bend * 0.5, 0.017, 4)
			m.rod("rust", root + bend * 0.5, root + bend + Vector3.DOWN * rng.randf_range(0.1, 0.5), 0.015, 4)
		u += w


## Square columns on a grid of points, floor to ceiling.
func columns(pts: Array, y: float, h: float, w := 0.6, mat := "concrete") -> void:
	for p: Vector2 in pts:
		m.box(mat, Vector3(p.x, y + h * 0.5, p.y), Vector3(w, h, w), Basis.IDENTITY, true, 0.05)


func rubble(p: Vector3, r: float, n: int, tall := 0.5) -> void:
	for i in n:
		var d := Vector2.from_angle(rng.randf() * TAU) * r * sqrt(rng.randf())
		var s := rng.randf_range(0.18, tall)
		var turn := Basis.from_euler(Vector3(rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU))
		m.box("rubble" if rng.randf() < 0.6 else "concrete", p + Vector3(d.x, s * 0.25, d.y), Vector3(s * rng.randf_range(0.8, 1.8), s * 0.6, s), turn, false, 0.03)


## A lamp under a ceiling: a strip that shows, and the light itself.
func lamp(p: Vector3, col := Color(1.0, 0.86, 0.66), energy := 1.5, reach := 11.0, shadow := false) -> void:
	m.box("strip", p + Vector3.DOWN * 0.05, Vector3(1.7, 0.06, 0.16), Basis.IDENTITY, false, 0.0)
	arena._glow(world(p + Vector3.DOWN * 0.5), col, energy, reach, shadow)


func finish() -> void:
	m.finish()
