extends "res://scripts/environment/kestrel.gd"
## The Kestrel as the Jungle campaign finds her: broken off at the cockpit,
## her bay lying across a ravine, open at both ends. You climb through.
## Her own axis is local Z, the cargo door at +Z.

const LONG := 6.5
## Where your boots are, in her frame.
const FLOOR := -1.72

var _r := RandomNumberGenerator.new()


## `hull` is the bay's pose; `nose`, `sail` and `pod` are where the cockpit, a
## wing and an engine came to rest.
func across(arena: Node, hull: Transform3D, nose: Transform3D, sail: Transform3D, pod: Transform3D) -> void:
	_r.seed = 4127
	var body := _solid(arena, hull, [[Vector3(0, FLOOR - 0.14, 0), Vector3(5.5, 0.28, LONG * 2.0)], [Vector3(0, 1.88, 0), Vector3(5.5, 0.24, LONG * 2.0)],
		[Vector3(-2.62, 0, 0), Vector3(0.26, 3.6, LONG * 2.0)], [Vector3(2.62, 0, 0), Vector3(0.26, 3.6, LONG * 2.0)]])
	body.name = "KestrelBay"
	_solid(arena, nose, [[Vector3.ZERO, Vector3(4.5, 3.0, 4.5)]])
	_solid(arena, sail, [[Vector3.ZERO, Vector3(9.0, 0.35, 3.2)]])
	_solid(arena, pod, [[Vector3.ZERO, Vector3(2.4, 4.2, 2.4)]])
	_shell(hull)
	_inside(hull)
	_cab(arena.deco, nose)
	_wing(sail, 9, 3.2, 0.35, HIDE, RESCUE)
	_engine(pod)
	for s: float in [-1, 1]:
		frame = hull * Transform3D(Basis(Vector3.UP, s * PI / 2), Vector3(2.75 * s, 0, 0))
		_bays(arena.deco, s)
	frame = hull * Transform3D(Basis(Vector3.RIGHT, -PI / 2), Vector3(0, 2.0, 0))
	for k in 6:
		var y := (k - 2.5) * 2.14
		_plate(Vector3(0, y, 0), Vector3(4.12, 2.1, 0.041), SEAL, 0.106)
		_plate(Vector3(0, y, 0.041), Vector3(4, 2, 0.044), HIDE if k < 5 else STEEL, 0.099)
		for s: float in [-1, 1]:
			_plate(Vector3(s * 1.66, y, 0.085), Vector3(0.246, 1.86, 0.051), IVORY)
			_plate(Vector3(s * 1.66, y, 0.136), Vector3(0.177, 1.78, 0.02), RESCUE)
	mount(arena.deco)


func _solid(arena: Node, pose: Transform3D, boxes: Array) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.set_meta(&"surface", &"metal")
	for q: Array in boxes:
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = q[1]
		cs.shape = sh
		cs.position = q[0]
		body.add_child(cs)
	body.transform = pose
	arena.nav_region.add_child(body)
	return body


func _face(q: Array, n: Vector3, col: Color) -> void:
	st.set_color(col)
	st.set_normal(n.normalized())
	var flip: bool = (q[1] - q[0] as Vector3).cross(q[2] - q[0]).dot(n) > 0.0
	for k: int in ([0, 2, 1, 0, 3, 2] if flip else [0, 1, 2, 0, 2, 3]):
		st.add_vertex(q[k])


## The skin, two leaves of it, torn where the cockpit was.
func _shell(pose: Transform3D) -> void:
	var outer: Array = [Vector2(-2.19, 2.0), Vector2(2.19, 2.0), Vector2(2.75, 1.44), Vector2(2.75, -1.44), Vector2(2.19, -2.0), Vector2(-2.19, -2.0), Vector2(-2.75, -1.44), Vector2(-2.75, 1.44)]
	var rim: Array = []
	for i in outer.size():   # more points round, so the tear has teeth
		for k in 9:
			rim.append((outer[i] as Vector2).lerp(outer[(i + 1) % outer.size()], k / 9.0))
	var tear: Array = []
	for i in rim.size():
		var low: bool = rim[i].y < -1.6
		var bite := 0.45 * sin(i * 0.31) + 0.2 * sin(i * 0.83 + 1.0)
		tear.append(-LONG + (0.12 if low else bite + _r.randf_range(-0.13, 0.13) - (_r.randf_range(0.2, 0.5) if _r.randf() < 0.14 else 0.0)))
	for i in rim.size():
		var j := (i + 1) % rim.size()
		var a: Vector2 = rim[i]
		var b: Vector2 = rim[j]
		var out := Vector3(a.x + b.x, a.y + b.y, 0) * 0.5
		var n := Vector3(b.y - a.y, a.x - b.x, 0)
		if n.dot(out) < 0.0:
			n = -n
		var ia := a * Vector2(0.95, 0.935)
		var ib := b * Vector2(0.95, 0.935)
		var p := [Vector3(a.x, a.y, tear[i]), Vector3(b.x, b.y, tear[j]), Vector3(b.x, b.y, LONG), Vector3(a.x, a.y, LONG)]
		var q := [Vector3(ia.x, ia.y, tear[i] + 0.1), Vector3(ib.x, ib.y, tear[j] + 0.1), Vector3(ib.x, ib.y, LONG), Vector3(ia.x, ia.y, LONG)]
		var w := func(v: Vector3) -> Vector3: return pose * v
		_face(p.map(w), pose.basis * n, HIDE)
		_face(q.map(w), pose.basis * -n, STEEL.darkened(0.25))
		_face([p[2], p[3], q[3], q[2]].map(w), pose.basis.z, EDGE)
		_face([p[0], p[1], q[1], q[0]].map(w), -pose.basis.z, STEEL.darkened(0.35))


## Frames, deck plates, dead cable runs, webbing, cargo gone everywhere.
func _inside(pose: Transform3D) -> void:
	var on := func(p: Vector3, turn: Vector3) -> void: frame = pose * Transform3D(Basis.from_euler(turn), p)
	for k in 7:   # deck
		var z := (k - 3) * 1.84
		on.call(Vector3(0, FLOOR - 0.03, z), Vector3(-PI / 2, 0, _r.randf_range(-0.01, 0.01)))
		_plate(Vector3(0, 0, 0), Vector3(4.72, 1.82, 0.03), STEEL if k % 3 else DARK, 0.03)
		for s: float in [-1, 1]:
			_plate(Vector3(s * 1.1, 0, 0.03), Vector3(0.09, 1.8, 0.016), EDGE)
			_plate(Vector3(s * 2.0, 0, 0.03), Vector3(0.12, 1.8, 0.012), RESCUE)
	for k in 7:   # frames
		var z := (k - 3) * 2.05
		for s: float in [-1, 1]:
			on.call(Vector3(s * 2.36, -0.1, z), Vector3(0, -s * PI / 2, 0))
			_plate(Vector3(0, 0, 0), Vector3(0.17, 3.1, 0.17), STEEL, 0.02, 0, true)
			for j in 5:
				_plate(Vector3(0, -1.1 + j * 0.55, 0.17), Vector3(0.07, 0.14, 0.006), DARK, 0.02)
			frame = pose * Transform3D(Basis(Vector3.UP, -s * PI / 2) * Basis(Vector3.RIGHT, 0.8), Vector3(s * 2.16, 1.48, z))
			_plate(Vector3(0, 0, -0.06), Vector3(0.17, 0.8, 0.16), STEEL, 0.02, 0, true)
		on.call(Vector3(0, 1.72, z), Vector3(PI / 2, 0, 0))
		_plate(Vector3.ZERO, Vector3(4.3, 0.17, 0.16), STEEL, 0.02, 0, true)
	for k in 6:   # liner panels between them, some hanging, some gone
		var z := (k - 2.5) * 2.05
		for s: float in [-1, 1]:
			for row in 3:
				if _r.randf() < 0.22:
					continue
				var loose := _r.randf_range(0.2, 0.5) if _r.randf() < 0.14 else 0.0
				on.call(Vector3(s * 2.41, -1.05 + row * 0.85, z), Vector3(0, -s * PI / 2, 0))
				_plate(Vector3(0, 0, loose * 0.2), Vector3(1.78, 0.8, 0.03), Color("57645d").lightened(0.06 * (row % 2)), 0.05, loose * 0.5)
	for s: float in [-1, 1]:   # cable trays, one of them down
		for j in 4:
			on.call(Vector3(s * (1.2 + 0.09 * j), 1.62, 0), Vector3.ZERO)
			_plate(Vector3(0, 0, -LONG), Vector3(0.05, 0.05, LONG * 2.0), [SEAL, RESCUE.darkened(0.4), SEAL, Color("3f5358")][j])
	for i in 9:
		var z := _r.randf_range(-5.6, 5.6)
		var drop := _r.randf_range(0.5, 1.5)
		on.call(Vector3(_r.randf_range(-1.9, 1.9), 1.6, z), Vector3(_r.randf_range(-0.2, 0.2), 0, _r.randf_range(-0.2, 0.2)))
		_plate(Vector3(0, -drop * 0.5, 0), Vector3(0.03, drop, 0.03), SEAL)
	for q: Array in [[Vector3(-1.85, 0.42, 3.9), 0.1, 0.9], [Vector3(-1.75, 0.36, 2.7), 0.5, 0.75], [Vector3(1.9, 0.45, -1.2), -0.12, 0.95], [Vector3(1.85, 1.2, -1.1), 0.3, 0.6], [Vector3(-1.95, 0.3, -4.4), 0.8, 0.6]]:
		var s: float = q[2]
		on.call((q[0] as Vector3) + Vector3(0, FLOOR, -s * 0.5), Vector3(0, q[1], 0))
		_plate(Vector3.ZERO, Vector3(s, s * 0.9, s), Color("5b6247"), 0.04, 0, true)
		_plate(Vector3(0, 0, s), Vector3(s * 0.8, s * 0.12, 0.012), IVORY)
