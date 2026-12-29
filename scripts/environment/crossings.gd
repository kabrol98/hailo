extends "res://scripts/environment/grove.gd"
## Ways over the Jungle gorge and up into its canopy: rope bridges, a fallen
## giant, and great trees with plank platforms built round them. Timber and rope
## are arena.gd materials through masonry.gd; bark and leaves are the grove's.

const Masonry = preload("res://scripts/environment/masonry.gd")

var land: Node
var _r := RandomNumberGenerator.new()


func _init(arena: Node) -> void:
	super(arena)
	land = arena
	_r.seed = 30211
	if not arena.mats.has("rope"):
		var rope := StandardMaterial3D.new()
		rope.albedo_color = Color(0.2, 0.155, 0.1)
		rope.roughness = 1.0
		arena.mats["rope"] = rope


# ---------------------------------------------------------------- rope bridges

## A plank bridge slung between `a` and `b` (its deck's two ends), hanging `sag`
## metres in the middle, on four ropes between timber posts.
func rope_bridge(a: Vector3, b: Vector3, width := 4.4, sag := 2.0) -> void:
	var flat := Vector3(b.x - a.x, 0, b.z - a.z)
	var length := flat.length()
	var dir := flat / length
	var side := Vector3(-dir.z, 0, dir.x)
	var yaw := atan2(-dir.z, dir.x)
	var m := Masonry.new(land, Transform3D.IDENTITY, &"wood")
	var at := func(t: float) -> Vector3:
		return a.lerp(b, t) + Vector3.DOWN * sag * 4.0 * t * (1.0 - t)
	# what you stand on and lean against
	var bays := maxi(int(length / 3.0), 6)
	for i in bays:
		var p0: Vector3 = at.call(float(i) / bays)
		var p1: Vector3 = at.call(float(i + 1) / bays)
		var run := p1 - p0
		var rot := Basis(run.normalized(), run.normalized().cross(-side).normalized(), side)
		if rot.y.y < 0.0:
			rot = Basis(run.normalized(), -rot.y, -side)
		var mid := (p0 + p1) * 0.5
		for w: Array in [[Vector3(run.length() + 0.12, 0.3, width), Vector3(0, -0.15, 0)], [Vector3(run.length(), 1.0, 0.12), Vector3(0, 0.5, width * 0.5)],
				[Vector3(run.length(), 1.0, 0.12), Vector3(0, 0.5, -width * 0.5)]]:
			var cs := CollisionShape3D.new()
			var sh := BoxShape3D.new()
			sh.size = w[0]
			cs.shape = sh
			cs.transform = Transform3D(rot, mid + rot * (w[1] as Vector3))
			m.body.add_child(cs)
		land._deck(mid, Vector2(run.length() + 0.1, width), yaw)
	land._occupy(Vector2(a.x, a.z), Vector2(3.4, 3.4))
	land._occupy(Vector2(b.x, b.z), Vector2(3.4, 3.4))
	# the planks: no two alike, a few split or slipped
	var n := int(length / 0.3)
	for i in n:
		var t := (i + 0.5) / n
		var p: Vector3 = at.call(t)
		var run: Vector3 = (at.call(minf(t + 0.01, 1.0)) - at.call(maxf(t - 0.01, 0.0))).normalized()
		var rot := Basis(run, run.cross(-side).normalized(), side)
		if rot.y.y < 0.0:
			rot = Basis(run, -rot.y, -side)
		rot = rot * Basis.from_euler(Vector3(_r.randf_range(-0.012, 0.012), _r.randf_range(-0.035, 0.035), _r.randf_range(-0.03, 0.03)))
		var short := _r.randf_range(0.0, 0.25) + (0.5 if _r.randf() < 0.05 else 0.0)
		m.box("wood", p + rot * Vector3(0, -0.035, _r.randf_range(-0.08, 0.08)), Vector3(length / n - _r.randf_range(0.025, 0.06), 0.07, width - 0.1 - short), rot, false, 0.008)
	# bearers and ropes
	var steps := bays * 2
	for s: float in [-1.0, 1.0]:
		var out := side * s * width * 0.5
		for i in steps:
			var t0 := float(i) / steps
			var t1 := float(i + 1) / steps
			var p0: Vector3 = at.call(t0)
			var p1: Vector3 = at.call(t1)
			m.rod("rope", p0 + out * 0.96 + Vector3.DOWN * 0.13, p1 + out * 0.96 + Vector3.DOWN * 0.13, 0.055, 6)
			m.rod("rope", p0 + out * 0.4 + Vector3.DOWN * 0.13, p1 + out * 0.4 + Vector3.DOWN * 0.13, 0.05, 5)
			# the hand ropes rise to the posts
			var up0 := Vector3.UP * (1.1 + 1.1 * pow(absf(t0 * 2.0 - 1.0), 5.0))
			var up1 := Vector3.UP * (1.1 + 1.1 * pow(absf(t1 * 2.0 - 1.0), 5.0))
			m.rod("rope", p0 + out + up0, p1 + out + up1, 0.045, 6)
			m.rod("rope", p0 + out + up0 * 0.5, p1 + out + up1 * 0.5, 0.022, 4)
			m.rod("rope", p0 + out * 0.96 + Vector3.DOWN * 0.13, p0 + out + up0, 0.022, 4)
			m.rod("rope", p0 + out * 0.96 + Vector3.DOWN * 0.13, p1 + out + up1, 0.016, 4)
	for i in range(1, steps):
		var p: Vector3 = at.call(float(i) / steps)
		m.rod("wood", p - side * width * 0.52 + Vector3.DOWN * 0.13, p + side * width * 0.52 + Vector3.DOWN * 0.13, 0.05, 5)
	# posts, their stays and a mat of planks to step on to
	for e: Array in [[a, -dir], [b, dir]]:
		var foot: Vector3 = e[0]
		var back: Vector3 = e[1]
		for s: float in [-1.0, 1.0]:
			var p := foot + side * s * (width * 0.5 + 0.12) + back * 0.25
			m.box("wood", p + Vector3.UP * 0.55, Vector3(0.36, 3.9, 0.36), Basis(Vector3.UP, yaw + 0.06 * s) * Basis(Vector3.RIGHT, 0.02 * s), true, 0.05)
			for k in 5:
				m.box("rope", p + Vector3.UP * (2.02 + k * 0.075), Vector3(0.42, 0.07, 0.42), Basis(Vector3.UP, yaw + 0.05 * k), false, 0.02)
			var peg := foot + side * s * (width * 0.5 + 0.7) + back * 4.2
			peg.y = land.height_at(peg.x, peg.z)
			m.rod("rope", p + Vector3.UP * 2.2, peg, 0.045, 6)
			m.box("wood", peg, Vector3(0.2, 1.2, 0.2), Basis(Vector3.UP, yaw) * Basis(side, 0.0), false, 0.03)
		for k in 6:
			var q := foot + back * (0.1 + k * 0.32)
			m.box("wood", q + Vector3.DOWN * 0.03, Vector3(0.3, 0.08, width - _r.randf_range(0.0, 0.3)), Basis(Vector3.UP, yaw), false, 0.01)
	m.finish()


# ---------------------------------------------------------------- the fallen tree

## A giant down across the gorge, root plate at `foot`, crown broken off beyond
## `tip`: the two are points on the walkway along its back. `r` is its radius at
## the roots.
func fallen_tree(foot: Vector3, tip: Vector3, r: float) -> void:
	timber.begin(Mesh.PRIMITIVE_TRIANGLES)
	crown.begin(Mesh.PRIMITIVE_TRIANGLES)
	rng.seed = 5531
	var axis := (tip - foot).normalized()
	var side := axis.cross(Vector3.UP).normalized()
	var up := side.cross(axis)
	var length := foot.distance_to(tip)
	var n := int(length / 1.4)
	var last: Array = []
	const SIDES := 28
	for j in range(-3, n + 5):
		var t := clampf(float(j) / n, -0.1, 1.2)
		var rad := lerpf(r, r * 0.66, clampf(t, 0.0, 1.0)) * (1.0 + 0.5 * pow(clampf(-t * 9.0, 0.0, 1.0), 2.0))
		if j > n + 1:
			rad *= 1.0 - 0.16 * (j - n - 1)
		var c := foot + axis * length * t - up * rad * 0.94
		var ring: Array = []
		for i in SIDES + 1:
			var a := TAU * i / SIDES
			var d := up * cos(a) + side * sin(a)
			var ridge := 0.055 * sin(a * 9.0 + t * 7.0) + 0.05 * sin(a * 4.0 - t * 19.0)
			var worn := smoothstep(0.55, 0.9, cos(a))      # its back is walked flat
			var v := c + d * rad * (1.0 + ridge * (1.0 - worn))
			var over := (v - c).dot(up) - rad * 0.94
			if over > 0.0 or worn > 0.0:
				v -= up * over * worn
			var nrm := (d + side * 0.3 * cos(a * 9.0 + t * 7.0) * (1.0 - worn)).normalized()
			var tan := axis.cross(nrm)
			ring.append([v, nrm, Plane(tan, -1), Vector2(6.0 * i / SIDES, t * length * 0.4), Color(lerpf(0.72, 1.0, worn * 0.5 + 0.5 * cos(a) + 0.2), 0.15 + 0.75 * smoothstep(0.1, 0.8, cos(a)) * (1.0 - worn * 0.55), 0)])
			if i > 0 and not last.is_empty():
				for pt in [last[i-1], ring[i-1], last[i], ring[i-1], ring[i], last[i]]:
					timber.set_normal(pt[1])
					timber.set_tangent(pt[2])
					timber.set_uv(pt[3])
					timber.set_color(pt[4])
					timber.add_vertex(pt[0])
		last = ring
	# the torn root plate, standing up at the foot
	var heart := foot - axis * r * 0.9 - up * r * 0.9
	for i in 17:
		var a := TAU * i / 17.0 + rng.randf_range(-0.12, 0.12)
		var d := up * cos(a) + side * sin(a)
		if absf(sin(a)) < 0.62 and cos(a) > 0.0:
			continue   # none across the way on
		var reach := rng.randf_range(2.6, 4.8) * (0.7 if cos(a) < -0.3 else 1.0)
		var p0 := heart + d * r * 0.75
		var p1 := heart + d * (r + reach * 0.35) - axis * rng.randf_range(0.2, 0.9)
		var p2 := heart + d * (r + reach * 0.75) - axis * rng.randf_range(-0.3, 1.5) + side * rng.randf_range(-0.5, 0.5)
		var p3 := heart + d * (r + reach) - axis * rng.randf_range(-1.0, 2.0) + side * rng.randf_range(-1.0, 1.0)
		var th := rng.randf_range(0.22, 0.46)
		_limb([_ring(p0, th * 1.5), _ring(p1, th), _ring(p2, th * 0.55), _ring(p3, 0.03)], 7)
		_limb([_ring(p1, th * 0.6), _ring(p1.lerp(p3, 0.6) + side * rng.randf_range(-0.9, 0.9), th * 0.3), _ring(p3 + d * 0.4 + side * rng.randf_range(-1.2, 1.2), 0.02)], 5)
	# snapped limbs down its flanks, one still in leaf
	for i in 8:
		var t := 0.24 + i * 0.1
		var s := 1.0 if i % 2 == 0 else -1.0
		var rad := lerpf(r, r * 0.66, t)
		var c := foot + axis * length * t - up * rad * 0.95
		var d := (side * s + up * rng.randf_range(-0.7, 0.05) + axis * rng.randf_range(0.2, 0.7)).normalized()
		var reach := rng.randf_range(1.8, 5.5)
		if i % 3 == 0:
			reach = maxf(reach, 3.8)   # its leaves clear of the way along the top
		_limb([_ring(c + d * rad * 0.7, 0.55), _ring(c + d * (rad + reach * 0.4), 0.36), _ring(c + d * (rad + reach) + up * (0.6 if i % 3 else -0.8), 0.12 if i % 3 else 0.2)], 8)
		if i % 3 == 0:
			_parasol(c + d * (rad + reach) - up * 0.9, 0, 0.7)
	for i in 5:
		var d := (axis + side * rng.randf_range(-0.8, 0.8) + up * rng.randf_range(-0.35, 0.2)).normalized()
		var c := tip + axis * 3.5 - up * r * 0.66
		_limb([_ring(c, 0.8), _ring(c + d * 3.0, 0.5), _ring(c + d * 6.5 + up * rng.randf_range(-0.6, 0.8), 0.15)], 7)
	var mesh := _commit(timber, wood)
	_commit(crown, leaves, mesh)
	var mi := MeshInstance3D.new()
	mi.name = "FallenTree"
	mi.mesh = mesh
	land.deco.add_child(mi)
	var body := StaticBody3D.new()
	body.set_meta(&"surface", &"wood")
	var frame := Basis(axis, up, -side)
	if frame.determinant() < 0.0:
		frame = Basis(axis, up, side)
	const PARTS := 6
	for i in PARTS:
		var t := (i + 0.5) / PARTS
		var rad := lerpf(r, r * 0.66, t)
		var c := foot + axis * length * t
		var long := length / PARTS + (2.0 if i == 0 or i == PARTS - 1 else 0.1)
		for s: Array in [[Vector3(long, rad * 0.5, rad * 1.36), -rad * 0.25], [Vector3(long, rad * 1.2, rad * 1.84), -rad * 0.94]]:
			var cs := CollisionShape3D.new()
			var sh := BoxShape3D.new()
			sh.size = s[0]
			cs.shape = sh
			cs.transform = Transform3D(frame, c + up * float(s[1]))
			body.add_child(cs)
	land.nav_region.add_child(body)
	# the garrison's way home: poles lashed along both edges of its back
	var m := Masonry.new(land, Transform3D.IDENTITY, &"wood")
	for s: float in [-1.0, 1.0]:
		_wood_rail(m, foot.lerp(tip, 0.06) + side * s * r * 0.64, foot.lerp(tip, 0.94) + side * s * r * 0.58)
	m.finish()
	for i in 12:
		var c := foot.lerp(tip, (i + 0.5) / 12.0)
		land._deck(c, Vector2(length / 12.0 + 0.2, r * 1.2), atan2(-axis.z, axis.x))
	land._occupy(Vector2(foot.x, foot.z), Vector2(4.5, 4.5))
	land._occupy(Vector2(tip.x, tip.z), Vector2(4.5, 4.5))


# ---------------------------------------------------------------- great trees

const GREAT_R := 1.7

## One of the old giants: a flanged bole near two metres through, a crown
## that closes thirty metres up.
func great_tree(at: Vector3, tall: float, seed_v: int, solid := true) -> void:
	timber.begin(Mesh.PRIMITIVE_TRIANGLES)
	crown.begin(Mesh.PRIMITIVE_TRIANGLES)
	rng.seed = seed_v
	var lean := Vector3(rng.randf_range(-1.0, 1.0), 0, rng.randf_range(-1.0, 1.0))
	var bole: Array = []
	for i in 12:
		var t := i / 11.0
		var swell := 1.0 + 1.15 * pow(1.0 - t, 9.0)
		bole.append(_ring(Vector3(0, -2.5 + t * (tall + 2.5), 0) + lean * t * t + Vector3(sin(t * 5.0 + seed_v), 0, cos(t * 4.0 + seed_v)) * 0.35 * t, GREAT_R * swell * lerpf(1.0, 0.45, t)))
	_limb(bole, 26, 4.0)
	# plank buttresses, running out along the ground
	for i in 9:
		var a := TAU * i / 9.0 + rng.randf_range(-0.2, 0.2)
		var d := Vector3(cos(a), 0, sin(a))
		var s := d.cross(Vector3.UP)
		var reach := rng.randf_range(3.2, 5.6)
		var bend := rng.randf_range(-1.0, 1.0)
		var line: Array = [_ring(d * GREAT_R * 0.72 + Vector3.UP * rng.randf_range(4.2, 6.6), 0.26), _ring(d * GREAT_R * 1.15 + Vector3.UP * 2.3, 0.42)]
		for k: Array in [[0.45, 1.0, 0.4], [0.7, 0.35, 0.33], [1.0, 0.02, 0.22], [1.35, -0.6, 0.08]]:
			var p := d * (GREAT_R + reach * float(k[0]) * 0.8) + s * bend * float(k[0]) * float(k[0])
			p.y = land.height_at(at.x + p.x, at.z + p.z) - at.y + float(k[1])
			line.append(_ring(p, k[2]))
		_limb(line, 9)
	# the scaffold and its crown
	for i in 11:
		var a := i * 2.4 + seed_v
		var d := Vector3(cos(a), 0, sin(a))
		var t := 0.62 + 0.36 * i / 10.0
		var from := _pos(bole[int(t * 11.0)])
		var reach := rng.randf_range(6.0, 10.5) * (1.15 - 0.45 * i / 10.0)
		var elbow := from + d * reach * 0.45 + Vector3.UP * rng.randf_range(1.0, 2.6)
		var end := from + d * reach + Vector3.UP * rng.randf_range(2.0, 5.0)
		_limb([_ring(from, 0.62 - i * 0.03), _ring(elbow, 0.36), _ring(end, 0.09)], 8)
		var fork := elbow + d.rotated(Vector3.UP, 0.9 if i % 2 else -0.9) * reach * 0.45 + Vector3.UP * 1.8
		_limb([_ring(elbow, 0.26), _ring(elbow.lerp(fork, 0.6) + Vector3.DOWN * 0.3, 0.16), _ring(fork, 0.05)], 6)
		_parasol(end, i % 3, 1.75)
		_parasol(fork, (i + 1) % 3, 1.5)
		_parasol(elbow.lerp(end, 0.55) + Vector3.UP * 0.8, (i + 2) % 3, 1.3)
		if i % 2 == 0:   # lianas
			var p := elbow.lerp(end, 0.5)
			var drop := rng.randf_range(5.0, 11.0)
			var sway := Vector3(rng.randf_range(-0.8, 0.8), 0, rng.randf_range(-0.8, 0.8))
			_limb([_ring(p, 0.07), _ring(p + Vector3.DOWN * drop * 0.5 + sway, 0.05), _ring(p + Vector3.DOWN * drop, 0.03)], 4)
	var mesh := _commit(timber, wood)
	_commit(crown, leaves, mesh)
	var mi := MeshInstance3D.new()
	mi.name = "GreatTree"
	mi.mesh = mesh
	mi.position = at
	land.deco.add_child(mi)
	if solid:
		var body := StaticBody3D.new()
		body.set_meta(&"surface", &"wood")
		for part: Array in [[GREAT_R * 1.5, 3.0, 0.5], [GREAT_R * 1.02, tall * 0.7, tall * 0.35]]:
			var cs := CollisionShape3D.new()
			var sh := CylinderShape3D.new()
			sh.radius = part[0]
			sh.height = part[1]
			cs.shape = sh
			cs.position.y = part[2]
			body.add_child(cs)
		body.position = at
		land.nav_region.add_child(body)
	land._occupy(Vector2(at.x, at.z), Vector2(3.6, 3.6))
	land.great_trees.append(Vector2(at.x, at.z))


## A plank floor round a great tree's bole, `size` across, its top at `at`.
## `open` names the sides without a rail: 0 east, 1 south, 2 west, 3 north.
func tree_platform(at: Vector3, size: float, open: Array) -> void:
	var m := Masonry.new(land, Transform3D(Basis.IDENTITY, at), &"wood")
	var h := size * 0.5
	var hole := GREAT_R * 0.98
	for q: Array in [[Vector3(0, -0.12, (h + hole) * 0.5), Vector3(size, 0.24, h - hole)], [Vector3(0, -0.12, -(h + hole) * 0.5), Vector3(size, 0.24, h - hole)],
			[Vector3((h + hole) * 0.5, -0.12, 0), Vector3(h - hole, 0.24, hole * 2.0)], [Vector3(-(h + hole) * 0.5, -0.12, 0), Vector3(h - hole, 0.24, hole * 2.0)]]:
		m.box("wood", q[0], q[1], Basis.IDENTITY, true, 0.02)
	for i in int(size / 0.42):   # boards over the bearers
		var x := -h + (i + 0.5) * 0.42
		for s: float in [-1.0, 1.0]:
			var z0 := sqrt(maxf(hole * hole - x * x, 0.0)) if absf(x) < hole else 0.0
			m.box("wood", Vector3(x, 0.02, s * (z0 + (h - z0) * 0.5) + _r.randf_range(-0.03, 0.03)), Vector3(0.39, 0.06, h - z0 + _r.randf_range(0.0, 0.3)), Basis(Vector3.UP, _r.randf_range(-0.01, 0.01)), false, 0.01)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			# raking struts back to the bole, and corner posts
			m.rod("wood", Vector3(sx * (h - 0.5), -0.2, sz * (h - 0.5)), Vector3(sx * GREAT_R * 0.8, -4.4, sz * GREAT_R * 0.8), 0.15, 7)
			m.box("wood", Vector3(sx * (h - 0.12), 0.6, sz * (h - 0.12)), Vector3(0.2, 1.5, 0.2), Basis.IDENTITY, false, 0.02)
			for k in 3:
				m.box("rope", Vector3(sx * (h - 0.12), 1.0 + k * 0.07, sz * (h - 0.12)), Vector3(0.25, 0.06, 0.25), Basis.IDENTITY, false, 0.01)
	for s in 4:
		if s in open:
			continue
		var turn := Basis(Vector3.UP, -s * PI * 0.5)
		_wood_rail(m, turn * Vector3(h - 0.12, 0, -h + 0.12), turn * Vector3(h - 0.12, 0, h - 0.12))
	m.finish()
	land._deck(at, Vector2(size, size))


## A plank way up or across from `a` to `b`, railed, on posts to the ground.
func plank_way(a: Vector3, b: Vector3, width := 3.0, rails := true) -> void:
	var run := b - a
	var flat := Vector3(run.x, 0, run.z)
	var dir := flat.normalized()
	var side := Vector3(-dir.z, 0, dir.x)
	var x := run.normalized()
	var rot := Basis(x, side.cross(x).normalized(), side)
	if rot.y.y < 0.0:
		rot = Basis(x, -rot.y, -side)
	var m := Masonry.new(land, Transform3D.IDENTITY, &"wood")
	var length := run.length()
	m.box("wood", (a + b) * 0.5 - rot.y * 0.13, Vector3(length, 0.22, width), rot, true, 0.02)
	var n := int(length / 0.36)
	for i in n:
		var p := a.lerp(b, (i + 0.5) / n)
		m.box("wood", p + rot.y * 0.0, Vector3(length / n - 0.03, 0.07, width + _r.randf_range(0.0, 0.24)), rot * Basis(Vector3.UP, _r.randf_range(-0.015, 0.015)), false, 0.01)
	var posts := maxi(int(flat.length() / 4.5), 1)
	for i in posts + 1:
		var p := a.lerp(b, float(i) / posts)
		for s: float in [-1.0, 1.0]:
			var foot := p + side * s * (width * 0.5 - 0.15)
			var gy: float = land.height_at(foot.x, foot.z)
			if foot.y - gy > 0.8 and foot.y - gy < 14.0:
				m.rod("wood", Vector3(foot.x, gy - 0.4, foot.z) + side * s * 0.35, foot, 0.13, 7)
				if s > 0.0 and foot.y - gy > 2.6 and i < posts:
					var q := a.lerp(b, float(i + 1) / posts) + side * (width * 0.5 - 0.15)
					m.rod("wood", foot + Vector3.DOWN * 0.3, Vector3(q.x, maxf(land.height_at(q.x, q.z), q.y - 4.0), q.z), 0.07, 5)
	if rails:
		for s: float in [-1.0, 1.0]:
			_wood_rail(m, a + side * s * width * 0.5, b + side * s * width * 0.5)
	m.finish()
	for i in 4:
		land._deck(a.lerp(b, (i + 0.5) / 4.0), Vector2(flat.length() / 4.0 + 0.1, width), atan2(-dir.z, dir.x))


## Rough poles lashed to posts, solid to the waist.
func _wood_rail(m: Masonry, a: Vector3, b: Vector3) -> void:
	var length := a.distance_to(b)
	var n := maxi(int(length / 1.9), 1)
	for i in n + 1:
		var p := a.lerp(b, float(i) / n)
		m.rod("wood", p + Vector3.DOWN * 0.15, p + Vector3(_r.randf_range(-0.04, 0.04), 1.12, _r.randf_range(-0.04, 0.04)), 0.055, 6)
	for y: float in [1.05, 0.55]:
		m.rod("wood", a + Vector3.UP * (y + _r.randf_range(-0.04, 0.04)), b + Vector3.UP * (y + _r.randf_range(-0.04, 0.04)), 0.045, 6)
	var x := (b - a) / length
	var z := x.cross(Vector3.UP).normalized()
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(length, 0.95, 0.1)
	cs.shape = sh
	cs.transform = Transform3D(Basis(x, z.cross(x), z), (a + b) * 0.5 + Vector3.UP * 0.48)
	m.body.add_child(cs)


# ---------------------------------------------------------------- roots

## Heavy roots hanging and climbing along `path` (points in the world), a bundle
## of `count` strands `spread` metres wide.
func roots(paths: Array, seed_v: int, thick := 0.3) -> void:
	timber.begin(Mesh.PRIMITIVE_TRIANGLES)
	rng.seed = seed_v
	for path: Array in paths:
		var line: Array = []
		for i in path.size():
			var t := float(i) / (path.size() - 1)
			line.append(_ring((path[i] as Vector3) + Vector3(rng.randf_range(-0.15, 0.15), rng.randf_range(-0.1, 0.1), rng.randf_range(-0.15, 0.15)), thick * rng.randf_range(0.8, 1.2) * lerpf(1.0, 0.35, t)))
		_limb(line, 8)
	var mi := MeshInstance3D.new()
	mi.name = "Roots"
	mi.mesh = _commit(timber, wood)
	land.deco.add_child(mi)


## Roots of the trees overhead in a passage: out of the arch, along it and down
## the wall to the floor, with finer ones hanging. `line` is the passage's floor
## ([x, z, y] samples), `half` its half width, `tall` its height.
func vault_roots(line: Array, half: float, tall: float, seed_v: int) -> void:
	timber.begin(Mesh.PRIMITIVE_TRIANGLES)
	rng.seed = seed_v
	for i in line.size() * 2:
		@warning_ignore("integer_division")
		var k := clampi(i / 2, 1, line.size() - 2)
		var s: Array = line[k]
		var ahead := Vector3(line[k + 1][0] - line[k - 1][0], line[k + 1][2] - line[k - 1][2], line[k + 1][1] - line[k - 1][1]).normalized()
		var out := ahead.cross(Vector3.UP).normalized() * (1.0 if i % 2 == 0 else -1.0)
		var foot := Vector3(s[0], s[2], s[1])
		var thick := rng.randf_range(0.09, 0.17) if rng.randf() < 0.6 else rng.randf_range(0.24, 0.4)
		var drift := rng.randf_range(-0.55, 0.55)
		var rings: Array = []
		var first := rng.randi_range(0, 2)
		# the section of the passage, crown to floor: [metres out, height]
		var arch := [[-0.12, 0.99], [0.3, 0.95], [0.62, 0.85], [0.9, 0.7], [1.1, 0.54], [1.17, 0.36], [1.09, 0.18], [0.99, 0.02], [0.84, -0.04], [0.6, -0.1]]
		var along := rng.randf_range(-1.2, 1.2)
		for j in range(first, arch.size()):
			var t := float(j) / (arch.size() - 1)
			along += drift + rng.randf_range(-0.4, 0.4)
			var p := foot + out * half * (float(arch[j][0]) + rng.randf_range(-0.05, 0.05)) + Vector3.UP * tall * (float(arch[j][1]) + rng.randf_range(-0.015, 0.015)) + ahead * along
			rings.append(_ring(p, thick * lerpf(1.0, 0.42, t) * rng.randf_range(0.85, 1.2)))
			# forks run off across the wall
			if j > first + 1 and j < 8 and thick > 0.2 and rng.randf() < 0.6:
				var way := ahead * (1.0 if rng.randf() < 0.5 else -1.0)
				var q := p
				var twig: Array = [_ring(q, thick * 0.55)]
				for m in 4:
					q += way * rng.randf_range(0.35, 0.7) + Vector3.DOWN * rng.randf_range(0.3, 0.75) + out * rng.randf_range(-0.04, 0.1)
					twig.append(_ring(q, thick * (0.42 - 0.1 * m)))
				_limb(twig, 6)
		_limb(rings, 9 if thick > 0.2 else 6)
		for h in 2:   # and the fine ones, loose in the air, over head height
			var p := foot + out * half * rng.randf_range(-0.7, 0.8) + ahead * rng.randf_range(-1.5, 1.5) + Vector3.UP * tall
			var drop := rng.randf_range(0.6, tall - 3.2)
			var hair: Array = []
			for m in 4:
				hair.append(_ring(p + Vector3(rng.randf_range(-0.12, 0.12), -drop * m / 3.0, rng.randf_range(-0.12, 0.12)), 0.035 - 0.009 * m))
			_limb(hair, 4)
	var mi := MeshInstance3D.new()
	mi.name = "Roots"
	mi.mesh = _commit(timber, wood)
	land.deco.add_child(mi)
