extends RefCounted
## The drowned kings' temple in the Jungle: three sides of galleries round a
## court open to the south, a second storey on their roofs reached by the two
## front stairs, and the stump of a tower over its north-west corner, reached by
## a third. Strangler figs hold most of it up. The hive's heart is in the court.
##
## Local metres round the middle of the court's floor; storeys at STOREY and
## twice that. Stairs are 4.2 m wide and headers 3.6 m, so a bulwark uses all
## of it.

const Masonry = preload("res://scripts/environment/masonry.gd")

const STOREY := 5.0
const THICK := 0.7
## The wings, as [x0, x1, z0, z1]: west, east, north.
const WINGS := [[-21.0, -10.0, -20.0, 14.0], [10.0, 21.0, -20.0, 14.0], [-10.0, 10.0, -20.0, -11.0]]
const TOWER := [-21.0, -7.0, -20.0, -6.5]

var arena: Node
var at := Vector3.ZERO
var b: Masonry
var _r := RandomNumberGenerator.new()


func build(a: Node, where: Vector3) -> void:
	arena = a
	at = where
	_r.seed = 6207
	for i in 3:   # three shades of one quarry
		var shade: float = [0.86, 1.0, 1.16][i]
		a.mats["ashlar%d" % i] = a.Shaders.hd_structure_material("rock_boulder_cracked", 0.31, Color(0.5, 0.56, 0.5) * shade, 0.62, 1.0, 0.0, 0.34, 1.0, a.cover_color) if a.Shaders.use_hd else a.mats.stone
	b = Masonry.new(a, Transform3D(Basis.IDENTITY, where), &"stone")
	_base()
	_colonnades()
	_outer_walls()
	b.part(&"stone")
	_upper()
	_stairs()
	b.part(&"stone")
	_tower()
	_rubble()
	b.finish()
	_growth()
	for w: Array in WINGS:
		a._deck(at + Vector3((w[0] + w[1]) * 0.5, STOREY, (w[2] + w[3]) * 0.5), Vector2(w[1] - w[0], w[3] - w[2]))
	a._deck(at + Vector3((TOWER[0] + TOWER[1]) * 0.5, STOREY * 2.0, (TOWER[2] + TOWER[3]) * 0.5), Vector2(TOWER[1] - TOWER[0], TOWER[3] - TOWER[2]))
	a._occupy(Vector2(at.x, at.z - 1.0), Vector2(24.0, 23.0))
	a._occupy(Vector2(at.x - 15.5, at.z + 19.0), Vector2(4.0, 8.0))
	a._occupy(Vector2(at.x + 15.5, at.z + 19.0), Vector2(4.0, 8.0))


## Stone at `c`, `size` across, laid as squared blocks where it is bigger than
## one. A solid one is a single collider.
func _lay(c: Vector3, size: Vector3, rot := Basis.IDENTITY, solid := true, bevel := 0.05) -> void:
	if solid:
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = size
		cs.shape = sh
		cs.transform = Transform3D(rot, c)
		b.body.add_child(cs)
	var rows := maxi(roundi(size.y / 0.66), 1)
	var long := 0 if size.x >= size.z else 2
	var deep := 2 - long
	var across := maxi(roundi(size[deep] / 1.55), 1)
	var tall := size.y / rows
	for r in rows:
		for k in across:
			# uneven lengths, no joint over a joint
			var from := -size[long] * 0.5
			var first := true
			while from < size[long] * 0.5 - 0.01:
				var piece := _r.randf_range(1.05, 1.95)
				if first and (r + k) % 2 == 1:
					piece *= 0.55
				first = false
				var left := size[long] * 0.5 - from
				if left - piece < 0.55:
					piece = left
				var o := Vector3.ZERO
				var s := Vector3.ZERO
				o[long] = from + piece * 0.5
				o[deep] = (k + 0.5) * size[deep] / across - size[deep] * 0.5
				o.y = (r + 0.5) * tall - size.y * 0.5
				s[long] = piece - 0.02
				s[deep] = size[deep] / across - 0.02
				s.y = tall - 0.015
				if size.y > 1.0:   # a wall's face: some stand proud, some have sunk
					s[deep] += _r.randf_range(-0.09, 0.04)
				from += piece
				b.box("ashlar%d" % [1, 0, 1, 2, 1, 0][_r.randi() % 6], c + rot * o, s, rot, false, bevel * 0.8)


## A course of blocks from p0 to p1 at y0, `tall`, worn and out of line.
func _course(p0: Vector3, p1: Vector3, tall: float, deep: float, block := 1.7) -> void:
	var run := p1 - p0
	var n := maxi(int(run.length() / block), 1)
	var yaw := Basis(Vector3.UP, atan2(-run.z, run.x))
	for i in n:
		var c := p0.lerp(p1, (i + 0.5) / n)
		var s := Vector3(run.length() / n - 0.03, tall - 0.02, deep + _r.randf_range(-0.05, 0.05))
		_lay(c + Vector3.UP * tall * 0.5 + yaw.z * _r.randf_range(-0.035, 0.035), s, yaw, false, 0.05)


func _base() -> void:
	# the court's paving, sunk and lifted; nothing to trip a big one
	for ix in range(-4, 4):
		for iz in range(-4, 6):
			if _r.randf() < 0.24:
				continue
			_lay(Vector3(ix * 2.5 + 1.25, -0.06 + _r.randf_range(-0.03, 0.03), iz * 2.7 + 1.35), Vector3(2.4, 0.16, 2.6), Basis.from_euler(Vector3(_r.randf_range(-0.012, 0.012), _r.randf_range(-0.03, 0.03), _r.randf_range(-0.012, 0.012))), false, 0.03)
	for w: Array in WINGS:
		_lay(Vector3((w[0] + w[1]) * 0.5, -0.75, (w[2] + w[3]) * 0.5), Vector3(w[1] - w[0] + 0.8, 1.6, w[3] - w[2] + 0.8), Basis.IDENTITY, true, 0.08)


## Piers and lintels round the court, holding the upper floor.
func _colonnades() -> void:
	var piers: Array = []
	for z: float in [-6.0, -1.0, 4.0, 9.0, 13.3]:
		piers.append(Vector2(-10.6, z))
		piers.append(Vector2(10.6, z))
	for x: float in [-5.4, 0.0, 5.4]:
		piers.append(Vector2(x, -11.6))
	for p: Vector2 in piers + [Vector2(-10.6, -11.6), Vector2(10.6, -11.6)]:
		var h := STOREY - THICK
		_lay(Vector3(p.x, h * 0.5, p.y), Vector3(1.05, h, 1.05), Basis(Vector3.UP, _r.randf_range(-0.03, 0.03)), true, 0.07)
		_lay(Vector3(p.x, 0.3, p.y), Vector3(1.4, 0.6, 1.4), Basis.IDENTITY, false, 0.08)
		for k in 3:
			_lay(Vector3(p.x, h - 0.18 - k * 0.24, p.y), Vector3(1.75 - k * 0.24, 0.22, 1.75 - k * 0.24), Basis.IDENTITY, false, 0.05)
		for k in 3:   # carved bands
			_lay(Vector3(p.x, 1.2 + k * 0.72, p.y), Vector3(1.14, 0.1, 1.14), Basis.IDENTITY, false, 0.03)
	for w: Array in WINGS:   # the floor above, on beams
		var c := Vector3((w[0] + w[1]) * 0.5, STOREY - THICK * 0.5, (w[2] + w[3]) * 0.5)
		_lay(c, Vector3(w[1] - w[0], THICK, w[3] - w[2]), Basis.IDENTITY, true, 0.06)
	# a cornice round the court and the front
	for s: float in [-1.0, 1.0]:
		_course(Vector3(s * 9.9, STOREY - 0.55, -11.0), Vector3(s * 9.9, STOREY - 0.55, 14.2), 0.5, 0.7)
		_course(Vector3(s * 21.2, STOREY - 0.55, -20.0), Vector3(s * 21.2, STOREY - 0.55, 14.2), 0.5, 0.7)
	_course(Vector3(-10.0, STOREY - 0.55, -10.9), Vector3(10.0, STOREY - 0.55, -10.9), 0.5, 0.7)
	_course(Vector3(-21.0, STOREY - 0.55, -20.2), Vector3(21.0, STOREY - 0.55, -20.2), 0.5, 0.7)


## The outside: thick walls with a way through on each side and slits between.
func _outer_walls() -> void:
	var h := STOREY - THICK
	var runs := [
		[Vector2(-20.4, 14.0), Vector2(-20.4, -20.0), [[9.0, 4.4], [20.0, 1.2], [27.0, 1.2]]],
		[Vector2(20.4, -20.0), Vector2(20.4, 14.0), [[7.0, 1.2], [15.0, 4.4], [27.0, 1.2]]],
		[Vector2(-20.4, -19.4), Vector2(20.4, -19.4), [[8.0, 1.2], [20.4, 4.4], [33.0, 1.2]]],
	]
	for run: Array in runs:
		var a: Vector2 = run[0]
		var z: Vector2 = run[1]
		var along := (z - a).normalized()
		var length := a.distance_to(z)
		var rot := Basis(Vector3.UP, atan2(-along.y, along.x))
		var from := 0.0
		var put := func(s0: float, s1: float, lo: float, hi: float) -> void:
			var m := a + along * (s0 + s1) * 0.5
			_lay(Vector3(m.x, (lo + hi) * 0.5, m.y), Vector3(s1 - s0, hi - lo, 1.0), rot, true, 0.08)
		for o: Array in run[2] + [[length + 0.5, 1.0]]:
			var s0: float = o[0] - o[1] * 0.5
			put.call(from, minf(s0, length), 0.0, h)
			if s0 < length:
				var door: bool = o[1] > 2.0
				put.call(s0, s0 + float(o[1]), 3.6 if door else 3.1, h)
				if not door:
					put.call(s0, s0 + float(o[1]), 0.0, 1.3)
				else:   # a carved frame, and a threshold down to the ground
					var m := a + along * float(o[0])
					var out := Vector3(-along.y, 0, along.x)
					if out.dot(Vector3(m.x, 0, m.y)) < 0.0:
						out = -out
					for s: float in [-1.0, 1.0]:
						var p := m + along * s * (float(o[1]) * 0.5 + 0.3)
						_lay(Vector3(p.x, 1.95, p.y) + out * 0.45, Vector3(0.62, 3.9, 0.5), rot, false, 0.08)
					_lay(Vector3(m.x, 4.05, m.y) + out * 0.5, Vector3(float(o[1]) + 2.0, 0.62, 0.7), rot, false, 0.1)
					_lay(Vector3(m.x, 4.6, m.y) + out * 0.42, Vector3(float(o[1]) + 0.8, 0.5, 0.5), rot, false, 0.1)
			from = s0 + float(o[1])
		# plinth and a string course
		var o2 := Vector3(-along.y, 0, along.x)
		var mid := (a + z) * 0.5
		if o2.dot(Vector3(mid.x, 0, mid.y)) < 0.0:
			o2 = -o2
		var a3 := Vector3(a.x, 0, a.y) + o2 * 0.55
		var z3 := Vector3(z.x, 0, z.y) + o2 * 0.55
		_course(a3 + Vector3.UP * 2.6, z3 + Vector3.UP * 2.6, 0.24, 0.16, 2.4)


## The second storey: broken walls outside, a low parapet over the court.
func _upper() -> void:
	var y := STOREY
	var ragged := func(a: Vector2, z: Vector2, lo: float, hi: float, gaps: Array) -> void:
		var along := (z - a).normalized()
		var length := a.distance_to(z)
		var rot := Basis(Vector3.UP, atan2(-along.y, along.x))
		var n := int(length / 1.6)
		var tall := lerpf(lo, hi, 0.5)
		for i in n:
			var s := (i + 0.5) * length / n
			var skip := false
			for g: Vector2 in gaps:
				skip = skip or (s > g.x and s < g.y)
			tall = clampf(tall + _r.randf_range(-0.9, 0.9), lo, hi)
			if skip:
				continue
			var m := a + along * s
			_lay(Vector3(m.x, y + tall * 0.5, m.y), Vector3(length / n + 0.02, tall, 0.85), rot, true, 0.09)
			if tall > 2.2:
				_lay(Vector3(m.x, y + tall + 0.1, m.y), Vector3(length / n + 0.02, 0.26, 1.15), rot, false, 0.07)
	ragged.call(Vector2(-20.5, 14.0), Vector2(-20.5, -6.0), 0.9, 3.4, [])
	ragged.call(Vector2(20.5, 14.0), Vector2(20.5, -20.0), 0.8, 3.8, [Vector2(13.0, 19.0)])
	ragged.call(Vector2(-6.5, -19.5), Vector2(20.5, -19.5), 1.0, 3.6, [Vector2(15.0, 18.0)])
	# over the court: waist high, with breaks to shoot (and be shot) through
	for s: float in [-1.0, 1.0]:
		ragged.call(Vector2(s * 10.4, 14.0), Vector2(s * 10.4, -10.6), 0.75, 1.0, [Vector2(3.0, 5.0), Vector2(13.0, 16.5)])
	ragged.call(Vector2(-10.4, -11.4), Vector2(10.4, -11.4), 0.75, 1.0, [Vector2(8.6, 12.0)])
	# pillars that held a third floor
	for p: Vector2 in [Vector2(13.4, 8.0), Vector2(18.0, 3.0), Vector2(13.4, -3.0), Vector2(18.0, -9.0), Vector2(-13.2, 9.0), Vector2(-17.6, 3.0), Vector2(13.6, -15.4)]:
		var h := _r.randf_range(1.8, 4.6)
		_lay(Vector3(p.x, y + h * 0.5, p.y), Vector3(0.95, h, 0.95), Basis(Vector3.UP, _r.randf_range(-0.1, 0.1)), true, 0.08)
		_lay(Vector3(p.x, y + 0.25, p.y), Vector3(1.3, 0.5, 1.3), Basis.IDENTITY, false, 0.07)
		if h > 3.4:
			_lay(Vector3(p.x, y + h + 0.16, p.y), Vector3(1.5, 0.34, 1.5), Basis(Vector3.UP, 0.05), false, 0.08)


## Steep temple stairs: a ramp to walk on, dressed with treads.
func _flight(foot: Vector3, dir: Vector3, run: float, rise: float, width: float, cheeks := true) -> void:
	b.ramp("ashlar1", foot, dir, run, rise, width, 0.6)
	var n := int(rise / 0.31)
	var rot := Basis(Vector3.UP, atan2(-dir.x, -dir.z))
	for i in n:
		var t := (i + 0.5) / n
		var c := foot + dir * run * t + Vector3.UP * rise * t
		_lay(c + Vector3(0, -0.06, 0) + rot * Vector3(_r.randf_range(-0.03, 0.03), 0, 0), Vector3(width - 0.04, 0.34, run / n + 0.06), rot * Basis(Vector3.FORWARD, _r.randf_range(-0.008, 0.008)), false, 0.05)
	if not cheeks:
		return
	for s: float in [-1.0, 1.0]:
		var o := rot * Vector3(s * (width * 0.5 + 0.35), 0, 0)
		for k in 4:   # stepped cheek walls
			var t := (k + 0.5) / 4.0
			var top := rise * (k + 1) / 4.0 + 0.45
			_lay(foot + o + dir * run * t + Vector3.UP * (top * 0.5 - 0.3), Vector3(0.7, top + 0.6, run / 4.0 + 0.02), rot, true, 0.08)
		_lay(foot + o - dir * 0.7 + Vector3.UP * 0.5, Vector3(1.0, 1.5, 1.2), rot, true, 0.14)


func _stairs() -> void:
	for s: float in [-1.0, 1.0]:
		_flight(Vector3(s * 15.5, 0, 25.2), Vector3(0, 0, -1), 11.2, STOREY, 4.4)
	# up the back gallery to the tower
	_flight(Vector3(5.2, STOREY, -17.0), Vector3(-1, 0, 0), 12.2, STOREY, 4.2, false)


## The tower's stump: its floor on four corners and the walls between, and a
## broken crown of wall above, open to the court.
func _tower() -> void:
	var y := STOREY
	var x0: float = TOWER[0]
	var x1: float = TOWER[1]
	var z0: float = TOWER[2]
	var z1: float = TOWER[3]
	var h := STOREY - THICK
	_lay(Vector3((x0 + x1) * 0.5, y * 2.0 - THICK * 0.5, (z0 + z1) * 0.5), Vector3(x1 - x0, THICK, z1 - z0), Basis.IDENTITY, true, 0.06)
	for c: Vector2 in [Vector2(x0 + 1.0, z0 + 1.0), Vector2(x0 + 1.0, z1 - 1.0), Vector2(x1 - 0.8, z1 - 0.8)]:
		_lay(Vector3(c.x, y + h * 0.5, c.y), Vector3(1.9, h, 1.9), Basis.IDENTITY, true, 0.12)
		for k in 3:
			_lay(Vector3(c.x, y + 0.6 + k * 1.5, c.y), Vector3(2.1, 0.22, 2.1), Basis.IDENTITY, false, 0.05)
	_lay(Vector3(x0 + 0.5, y + h * 0.5, (z0 + z1) * 0.5), Vector3(0.9, h, z1 - z0 - 3.4), Basis.IDENTITY, true, 0.08)
	_lay(Vector3((x0 + x1) * 0.5 - 1.0, y + h * 0.5, z0 + 0.5), Vector3(x1 - x0 - 4.0, h, 0.9), Basis.IDENTITY, true, 0.08)
	_course(Vector3(x0, y * 2.0 - 0.5, z1 + 0.2), Vector3(x1, y * 2.0 - 0.5, z1 + 0.2), 0.5, 0.6)
	_course(Vector3(x1 + 0.1, y * 2.0 - 0.5, z1), Vector3(x1 + 0.1, y * 2.0 - 0.5, -14.6), 0.5, 0.6)
	_course(Vector3(x0 - 0.2, y * 2.0 - 0.5, z0), Vector3(x0 - 0.2, y * 2.0 - 0.5, z1), 0.5, 0.6)
	y *= 2.0
	for q: Array in [[Vector3(x0 + 0.5, 0, -17.0), Vector3(1.0, 6.2, 5.6)], [Vector3(x0 + 0.5, 0, -11.4), Vector3(1.0, 3.4, 5.4)], [Vector3(x0 + 0.5, 0, -7.8), Vector3(1.0, 1.4, 2.2)],
			[Vector3(-17.4, 0, z0 + 0.5), Vector3(6.4, 4.8, 1.0)], [Vector3(-11.6, 0, z0 + 0.5), Vector3(5.0, 2.0, 1.0)],
			[Vector3(-18.6, 0, z1 - 0.4), Vector3(3.6, 1.1, 0.8)], [Vector3(-12.0, 0, z1 - 0.4), Vector3(4.2, 0.9, 0.8)]]:
		var p: Vector3 = q[0]
		var s: Vector3 = q[1]
		_lay(Vector3(p.x, y + s.y * 0.5, p.z), s, Basis.IDENTITY, true, 0.12)
		_lay(Vector3(p.x, y + s.y + 0.14, p.z), Vector3(s.x + 0.3, 0.3, s.z + 0.3), Basis(Vector3.UP, 0.01), false, 0.09)
	# what is left of its corbelled crown
	for k in 4:
		_lay(Vector3(x0 + 0.9 + k * 0.4, y + 6.5 + k * 0.55, -18.0 + k * 0.3), Vector3(1.8, 0.55, 3.4 - k * 0.5), Basis(Vector3.UP, 0.03 * k), false, 0.1)


## What came down: on the galleries, in the court's corners, before the front.
func _rubble() -> void:
	for q: Array in [[Vector3(8.2, 0, 7.5), 1.0], [Vector3(-8.0, 0, -8.6), 1.1], [Vector3(7.4, 0, -8.4), 1.3], [Vector3(-6.0, 0, 18.5), 1.2], [Vector3(8.4, 0, 20.5), 0.9],
			[Vector3(-22.8, 0, 12.0), 1.2], [Vector3(23.0, 0, -6.0), 1.2], [Vector3(17.6, STOREY, -13.6), 0.8], [Vector3(-13.6, STOREY, -2.4), 0.7]]:
		var c: Vector3 = q[0]
		var big: float = q[1]
		for i in 5:
			var s := Vector3(_r.randf_range(0.6, 1.5), _r.randf_range(0.45, 0.95), _r.randf_range(0.6, 1.3)) * big
			var p := c + Vector3(_r.randf_range(-1.1, 1.1), 0, _r.randf_range(-1.1, 1.1)) * big
			_lay(p + Vector3.UP * s.y * (0.36 if i > 1 else 0.85), s, Basis.from_euler(Vector3(_r.randf_range(-0.35, 0.35), _r.randf() * TAU, _r.randf_range(-0.35, 0.35))), i < 3, 0.09)


## The forest's half of it: figs seated on the walls, their roots down over the
## stone, and ferns and creeper on every ledge.
func _growth() -> void:
	var g: RefCounted = arena.crossings
	var o := at
	g.great_tree(o + Vector3(18.6, STOREY * 0.96, -17.6), 21.0, 41, false)
	var paths: Array = []
	for q: Array in [[Vector3(20.4, 5.4, -14.0), Vector3(21.7, 3.8, -13.2), Vector3(21.9, 1.6, -12.6), Vector3(23.4, -0.3, -11.6)],
			[Vector3(20.8, 5.5, -17.0), Vector3(21.8, 3.4, -16.4), Vector3(22.0, 1.2, -16.8), Vector3(23.8, -0.4, -16.0)],
			[Vector3(20.6, 5.4, -19.6), Vector3(21.9, 3.0, -20.2), Vector3(22.4, 0.8, -21.0), Vector3(23.8, -0.4, -22.0)],
			[Vector3(17.6, 5.5, -19.8), Vector3(17.2, 3.6, -20.7), Vector3(16.4, 1.4, -20.9), Vector3(15.8, -0.3, -22.4)],
			[Vector3(14.4, 5.5, -19.6), Vector3(13.6, 3.2, -20.7), Vector3(12.4, 1.0, -20.9), Vector3(11.6, -0.3, -22.0)],
			[Vector3(15.6, 5.4, -14.6), Vector3(12.6, 5.35, -13.0), Vector3(10.2, 4.6, -11.0), Vector3(9.6, 2.2, -10.5), Vector3(8.2, -0.1, -9.4)],
			[Vector3(-20.6, 10.6, -7.6), Vector3(-21.6, 8.2, -7.0), Vector3(-21.7, 5.0, -6.4), Vector3(-21.8, 2.2, -5.4), Vector3(-23.0, -0.3, -4.4)],
			[Vector3(-20.8, 13.2, -14.6), Vector3(-21.7, 9.0, -13.6), Vector3(-21.8, 4.6, -13.0), Vector3(-22.0, 1.4, -11.8), Vector3(-23.6, -0.3, -11.0)],
			[Vector3(-8.2, 10.3, -6.8), Vector3(-7.6, 9.2, -6.1), Vector3(-8.6, 7.4, -6.1), Vector3(-9.4, 5.2, -6.9), Vector3(-9.6, 3.0, -7.0), Vector3(-9.0, -0.1, -6.2)],
			[Vector3(10.4, 5.9, 11.6), Vector3(9.7, 5.0, 11.8), Vector3(9.8, 2.6, 11.2), Vector3(9.0, -0.1, 10.6)]]:
		paths.append(q.map(func(p: Vector3) -> Vector3: return o + p))
	g.roots(paths, 88, 0.34)
	var fern: Array = []
	for i in 90:
		var w: Array = WINGS[i % 3]
		var on_edge := _r.randf() < 0.6
		var x := _r.randf_range(w[0], w[1])
		var z := _r.randf_range(w[2], w[3])
		if on_edge:
			x = (w[0] if _r.randf() < 0.5 else w[1]) + _r.randf_range(-0.5, 0.5)
		if absf(x) < 15.0 and z < -14.0 and x > -8.0:
			continue
		var y := STOREY if not (x < TOWER[1] and z < TOWER[3]) else STOREY * 2.0
		fern.append(Transform3D(Basis(Vector3.UP, _r.randf() * TAU).scaled(Vector3.ONE * _r.randf_range(0.7, 1.4)), o + Vector3(x, y + 0.02, z)))
	for xf: Transform3D in fern:
		arena.site.ferns.append(xf)
	# creeper hanging off the cornices
	for i in 60:
		var s := -1.0 if i % 2 == 0 else 1.0
		var hang := _r.randf_range(0.7, 2.6)
		var p := Vector3(s * (9.5 if i % 4 < 2 else 21.6), STOREY - 0.1 - hang * 0.5, _r.randf_range(-10.0, 13.5))
		arena._deco_mesh(arena.m_cyl, arena.mats.vine, o + p, Vector3(0.028, hang, 0.028), Vector3(_r.randf_range(-0.06, 0.06), 0, _r.randf_range(-0.06, 0.06)), null, false)
	# old light: glyphs still lit under the galleries, and the hive's own in the court
	for q: Array in [[Vector3(-15.5, 2.0, -18.8), 0.0], [Vector3(15.5, 2.0, -18.8), 0.0], [Vector3(-19.8, 2.0, -1.0), PI / 2], [Vector3(19.8, 2.0, 5.4), -PI / 2]]:
		for k in 3:
			arena._deco_mesh(arena.m_box, arena.mats.glyph, o + (q[0] as Vector3) + Basis(Vector3.UP, q[1]) * Vector3((k - 1) * 0.55, 0.12 * (k % 2), 0.0), Vector3(0.22, 0.36, 0.03), Vector3(0, q[1], 0), null, false)
		arena._light(o + (q[0] as Vector3) + Basis(Vector3.UP, q[1]) * Vector3(0, 0.6, 1.6), Color(0.35, 1.0, 0.8), 0.9, 9.0)
