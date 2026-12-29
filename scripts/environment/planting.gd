extends "res://scripts/environment/weathered_kit.gd"
## What the Thorn plant, as the Jungle's recorders describe it: rows of small
## holes in turned ground, sprouts in some, a bed something heavy has lain on,
## and one of our own diggers left where it cut the last row.

const LOAM := Color("4a3524")
const CRUMB := Color("6b4e35")
const PIT := Color("120c08")
const STEM := Color("6d2440")
const BUD := Color(1.0, 0.36, 0.58, 0.55)
const ENAMEL := Color("a8742c")
const GLASS := Color("1c2a2e")

var _r := RandomNumberGenerator.new()


## Rows of holes round `c`, `along` holes in each of `rows`, turned by `yaw`.
## `grown`: how many in ten have a sprout. `lain`: [x, z, radius] flattened.
func bed(arena: Node, c: Vector3, yaw: float, along: int, rows: int, step: Vector2, grown: float, lain := Vector3.ZERO) -> void:
	_r.seed = 811 + along * rows
	var turn := Basis(Vector3.UP, yaw)
	for i in along:
		for j in rows:
			var local := Vector3((i - (along - 1) * 0.5) * step.x, 0, (j - (rows - 1) * 0.5) * step.y)
			var p := c + turn * (local + Vector3(_r.randf_range(-0.04, 0.04), 0, _r.randf_range(-0.04, 0.04)))
			if absf(arena.height_at(p.x + 0.5, p.z) - arena.height_at(p.x - 0.5, p.z)) + absf(arena.height_at(p.x, p.z + 0.5) - arena.height_at(p.x, p.z - 0.5)) > 0.55:
				continue   # the foot of the cliff
			var flat := lain.z > 0.0 and Vector2(local.x - lain.x, local.z - lain.y).length() < lain.z
			_hole(arena, p, 0.25 if flat else 1.0)
			if _r.randf() < grown:
				_sprout(Vector3(p.x, arena.height_at(p.x, p.z), p.z), flat)
	st.index()
	var mi := MeshInstance3D.new()
	mi.mesh = _finish()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	mi.visibility_range_end = 90.0
	arena.deco.add_child(mi)


## A ring of thrown-up soil round a dark hole, lying on the ground's slope.
func _hole(arena: Node, p: Vector3, tall: float) -> void:
	const N := 12
	const RINGS := [[0.5, -0.05], [0.4, 0.035], [0.27, 0.115], [0.19, 0.085], [0.13, 0.02], [0.0, 0.012]]
	var pts: Array[PackedVector3Array] = []
	var lump := PackedFloat32Array()
	for k in N:
		lump.append(_r.randf_range(0.82, 1.2))
	for ring: Array in RINGS:
		var row := PackedVector3Array()
		for k in N:
			var a := TAU * k / N
			var x: float = p.x + cos(a) * ring[0] * lump[k]
			var z: float = p.z + sin(a) * ring[0] * lump[k]
			row.append(Vector3(x, arena.height_at(x, z) + ring[1] * (tall if ring[1] > 0.03 else 1.0) * lump[k], z))
		pts.append(row)
	var cols := [LOAM, LOAM, CRUMB, LOAM, PIT, PIT]
	for ring in RINGS.size() - 1:
		for k in N:
			var m := (k + 1) % N
			var q := [[ring, k], [ring, m], [ring + 1, m], [ring, k], [ring + 1, m], [ring + 1, k]]
			for t in [0, 3]:
				var a: Vector3 = pts[q[t][0]][q[t][1]]
				var b: Vector3 = pts[q[t + 1][0]][q[t + 1][1]]
				var d: Vector3 = pts[q[t + 2][0]][q[t + 2][1]]
				var n := (d - a).cross(b - a)
				if n.length_squared() < 1e-12:
					continue
				n = n.normalized()
				var up := n.y > 0.0
				st.set_normal(n if up else -n)
				for u in ([0, 1, 2] if up else [0, 2, 1]):
					st.set_color(cols[q[t + u][0]])
					st.add_vertex(pts[q[t + u][0]][q[t + u][1]])


## A shoot, uncurling; one that has been lain on is pressed along the ground.
func _sprout(foot: Vector3, flat: bool) -> void:
	const SIDES := 6
	const JOINTS := 9
	var way := Basis(Vector3.UP, _r.randf() * TAU)
	var tall := _r.randf_range(0.22, 0.46)
	var p := foot
	var bend := 1.35 if flat else _r.randf_range(0.0, 0.25)
	var last := PackedVector3Array()
	for i in JOINTS + 1:
		var f := float(i) / JOINTS
		var dir := way * Vector3(sin(bend), cos(bend), 0)
		var side := way * Vector3(cos(bend), -sin(bend), 0)
		var r := lerpf(0.03, 0.012, f) + (0.022 * smoothstep(0.75, 0.92, f) if i < JOINTS else -0.011)
		var ring := PackedVector3Array()
		for k in SIDES:
			var a := TAU * k / SIDES
			ring.append(p + side * cos(a) * r + way.z * sin(a) * r)
		if i > 0:
			st.set_color(STEM if f < 0.7 else BUD)
			for k in SIDES:
				var m := (k + 1) % SIDES
				var n := (last[k] + last[m] - 2.0 * (p - dir * tall / JOINTS)).normalized()
				st.set_normal(n)
				var out := (last[m] - last[k]).cross(ring[k] - last[k]).dot(n) > 0.0
				for v in ([last[k], ring[k], last[m], last[m], ring[k], ring[m]] if out else [last[k], last[m], ring[k], last[m], ring[m], ring[k]]):
					st.add_vertex(v)
		last = ring
		p += dir * tall / JOINTS
		bend += (0.02 if flat else lerpf(0.05, 0.62, f * f))


## A small tracked digger on the ground at `at`, its bucket down in front (+Z).
## The hull is one collider.
func digger(arena: Node, at: Vector3, yaw: float) -> void:
	var turn := Basis(Vector3.UP, yaw)
	var fore: Vector3 = at + turn.z * 0.9
	var side: Vector3 = at + turn.x * 0.7
	var up := Vector3(0, 1, 0)
	var ahead := Vector3(turn.z.x * 0.9, arena.height_at(fore.x, fore.z) - at.y, turn.z.z * 0.9).normalized()
	var across := Vector3(turn.x.x * 0.7, arena.height_at(side.x, side.z) - at.y, turn.x.z * 0.7).normalized()
	up = ahead.cross(across).normalized()
	across = up.cross(ahead).normalized()
	var base := Transform3D(Basis(across, up, ahead), at)
	for s: float in [-1, 1]:   # tracks: a belt of pads round two sprockets
		var x := s * 0.62
		_block(base, Vector3(x, 0.24, 0), Vector3(0.24, 0.26, 1.5), SEAL, 0.05)
		for z: float in [-0.75, 0.75]:
			for k in 8:
				_block(base * Transform3D(Basis(Vector3.RIGHT, PI * k / 8.0), Vector3(x, 0.24, z)), Vector3.ZERO, Vector3(0.24, 0.42, 0.16), SEAL, 0.02)
			_block(base, Vector3(x + s * 0.125, 0.24, z), Vector3(0.03, 0.22, 0.22), STEEL, 0.05)
		for k in 13:
			for y: float in [0.03, 0.455]:
				_block(base, Vector3(x, y, (k - 6) * 0.128), Vector3(0.31, 0.04, 0.085), STEEL, 0.01)
		for k in 4:
			_block(base, Vector3(x + s * 0.125, 0.16, (k - 1.5) * 0.3), Vector3(0.03, 0.14, 0.14), EDGE, 0.04)
	_block(base, Vector3(0, 0.36, 0), Vector3(1.0, 0.2, 0.9), STEEL, 0.03)
	_block(base, Vector3(0, 0.53, 0), Vector3(0.62, 0.16, 0.62), SEAL, 0.1)
	# the blade, down
	_block(base, Vector3(0, 0.2, 1.1), Vector3(1.5, 0.36, 0.06), ENAMEL.darkened(0.2), 0.03)
	for s: float in [-1, 1]:
		_block(base, Vector3(s * 0.33, 0.24, 0.85), Vector3(0.08, 0.1, 0.5), STEEL, 0.02)
	# the house, slewed off the line of the tracks as it was left
	var house := base * Transform3D(Basis(Vector3.UP, 0.42), Vector3(0, 0.6, 0))
	_block(house, Vector3(0, 0.1, -0.12), Vector3(1.36, 0.18, 1.5), STEEL, 0.05)
	_block(house, Vector3(0.0, 0.46, -0.62), Vector3(1.32, 0.56, 0.62), ENAMEL, 0.07)
	_block(house, Vector3(0, 0.4, -0.96), Vector3(1.2, 0.44, 0.12), SEAL, 0.06)
	for k in 5:
		_block(house, Vector3(0, 0.27 + k * 0.075, -1.03), Vector3(0.86, 0.035, 0.03), STEEL)
	_block(house, Vector3(0.42, 0.84, -0.6), Vector3(0.07, 0.26, 0.07), SEAL, 0.02)
	_block(house, Vector3(-0.42, 0.42, -0.0), Vector3(0.46, 0.4, 0.66), ENAMEL, 0.06)
	_block(house, Vector3(0.3, 0.33, 0.0), Vector3(0.5, 0.12, 0.5), SEAL, 0.05)    # seat
	_block(house, Vector3(0.3, 0.6, -0.24), Vector3(0.46, 0.5, 0.1), SEAL, 0.06)
	for x: float in [0.0, 0.62]:   # canopy on four posts
		for z: float in [-0.36, 0.52]:
			_block(house, Vector3(x, 0.86, z), Vector3(0.055, 1.36, 0.055), STEEL, 0.01)
	_block(house, Vector3(0.31, 1.56, 0.08), Vector3(0.78, 0.07, 1.06), ENAMEL, 0.03)
	_block(house, Vector3(0.31, 1.2, 0.54), Vector3(0.58, 0.6, 0.015), GLASS)
	for x: float in [0.18, 0.42]:   # levers
		_block(house, Vector3(x, 0.52, 0.36), Vector3(0.025, 0.36, 0.025), STEEL)
		_block(house, Vector3(x, 0.71, 0.36), Vector3(0.05, 0.06, 0.05), SEAL, 0.02)
	# boom, stick and bucket
	var a := Vector3(-0.3, 0.32, 0.6)
	var b := Vector3(-0.3, 1.5, 1.45)
	var c := Vector3(-0.3, 1.32, 2.0)
	var d := Vector3(-0.3, 0.22, 2.28)
	_arm(house, a, b, 0.2)
	_arm(house, b, c, 0.18)
	_arm(house, c, d, 0.14)
	_arm(house, Vector3(-0.3, 0.3, 0.8), Vector3(-0.3, 1.12, 1.36), 0.07, EDGE)
	_arm(house, Vector3(-0.3, 1.66, 1.4), Vector3(-0.3, 1.46, 2.06), 0.07, EDGE)
	for p: Vector3 in [a, b, c, d]:
		_block(house, p, Vector3(0.3, 0.13, 0.13), STEEL, 0.03)
	var scoop := house * Transform3D(Basis(Vector3.RIGHT, 0.5), d)
	_block(scoop, Vector3(0, -0.22, 0.12), Vector3(0.34, 0.4, 0.05), STEEL, 0.02)
	_block(scoop, Vector3(0, -0.41, -0.03), Vector3(0.34, 0.05, 0.32), STEEL, 0.01)
	for x: float in [-0.165, 0.165]:
		_block(scoop, Vector3(x, -0.23, -0.02), Vector3(0.025, 0.38, 0.28), STEEL, 0.02)
	for k in 3:
		_block(scoop, Vector3((k - 1) * 0.12, -0.41, -0.23), Vector3(0.05, 0.045, 0.12), EDGE)
	var mi := MeshInstance3D.new()
	mi.mesh = _finish()
	mi.visibility_range_end = 140.0
	arena.deco.add_child(mi)
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(1.6, 2.2, 2.2)
	cs.shape = sh
	body.add_child(cs)
	body.transform = base.translated_local(Vector3(0, 1.0, -0.05))
	arena.nav_region.add_child(body)


## A solid block: `p` is its middle, `size` its three sides.
func _block(at: Transform3D, p: Vector3, size: Vector3, col: Color, clip := 0.0) -> void:
	frame = at
	_plate(p - Vector3(0, 0, size.z * 0.5), size, col, clip, 0.0, true)


func _arm(at: Transform3D, a: Vector3, b: Vector3, thick: float, col := ENAMEL) -> void:
	var y := (b - a).normalized()
	var z := Vector3.RIGHT.cross(y).normalized()
	_block(at * Transform3D(Basis(Vector3.RIGHT, y, z), (a + b) * 0.5), Vector3.ZERO, Vector3(thick, (b - a).length() + thick * 0.4, thick * 1.2), col, thick * 0.2)
