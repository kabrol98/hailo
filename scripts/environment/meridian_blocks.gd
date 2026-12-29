extends RefCounted
## The buildings of campaign Meridian you fight through, from the roofs down to
## the metro (campaign/zones/meridian.gd says where they stand): the Galleria
## round its atrium, the parking garage, the broken offices and the tower that
## fell against them, the precinct, the unfinished frame, the galleries round
## Meridian Square, the elevated line and the metro hall. Built with
## high_rise.gd; every floor is a deck the campaign can put things on.

const HighRise = preload("res://scripts/environment/high_rise.gd")
const Masonry = preload("res://scripts/environment/masonry.gd")
const FieldKit = preload("res://scripts/field_kit.gd")
const S := HighRise.STOREY

var arena: Node


func _init(a: Node) -> void:
	arena = a


func _sign(at: Vector3, yaw: float, text: String, size: float) -> void:
	var k := FieldKit.new()
	k.frame = Transform3D(Basis(Vector3.UP, yaw), at)
	k._stencil(arena.deco, Vector3.ZERO, text, size)


## The two lanes a building's flights alternate between, as [foot, direction].
static func lanes(x: float, z: float) -> Array:
	return [[Vector2(-x, z), Vector2(0, -1)], [Vector2(x, -z), Vector2(0, 1)]]


# ---------------------------------------------------------------- furniture

func _planter(b: HighRise, p: Vector3, size: Vector3) -> void:
	b.m.box("stone", p + Vector3.UP * size.y * 0.5, size, Basis.IDENTITY, true, 0.05)
	b.m.box("earth", p + Vector3.UP * (size.y + 0.005), Vector3(size.x - 0.3, 0.03, size.z - 0.3), Basis.IDENTITY, false, 0.0)
	for i in int(size.x * size.z * 3.0):
		var q := p + Vector3((b.rng.randf() - 0.5) * (size.x - 0.5), size.y, (b.rng.randf() - 0.5) * (size.z - 0.5))
		b.m.rod("dead", q, q + Vector3(b.rng.randf_range(-0.3, 0.3), b.rng.randf_range(0.3, 1.0), b.rng.randf_range(-0.3, 0.3)), 0.015, 3)


func _seat(b: HighRise, p: Vector3, yaw: float) -> void:
	var r := Basis(Vector3.UP, yaw)
	b.m.box("wood", p + Vector3.UP * 0.45, Vector3(2.0, 0.08, 0.5), r, false, 0.02)
	for s: float in [-0.8, 0.8]:
		b.m.box("metal_dark", p + r * Vector3(s, 0.21, 0), Vector3(0.08, 0.42, 0.44), r, false, 0.0)


func _desk(b: HighRise, p: Vector3, yaw: float) -> void:
	var r := Basis(Vector3.UP, yaw)
	b.m.box("lining", p + Vector3.UP * 0.72, Vector3(1.7, 0.06, 0.8), r, false, 0.015)
	b.m.box("metal_dark", p + Vector3.UP * 0.36, Vector3(1.6, 0.7, 0.7), r, true, 0.02)
	if b.rng.randf() < 0.7:
		b.m.box("metal_dark", p + r * Vector3(0.2, 1.02, -0.15), Vector3(0.62, 0.4, 0.05), r * Basis(Vector3.UP, b.rng.randf_range(-0.4, 0.4)), false, 0.01)
	var c := p + r * Vector3(b.rng.randf_range(-0.5, 0.5), 0, 0.85)
	b.m.box("fabric_dark", c + Vector3.UP * 0.46, Vector3(0.5, 0.1, 0.5), r * Basis(Vector3.UP, b.rng.randf()), false, 0.03)
	b.m.box("fabric_dark", c + r * Vector3(0, 0.78, 0.24), Vector3(0.48, 0.55, 0.07), r, false, 0.03)
	b.m.rod("metal_dark", c, c + Vector3.UP * 0.45, 0.03, 4)


func _shelf(b: HighRise, p: Vector3, yaw: float, w := 2.8) -> void:
	var r := Basis(Vector3.UP, yaw)
	b.m.box("metal_dark", p + Vector3.UP * 0.95, Vector3(w, 1.9, 0.08), r, true, 0.0)
	for k in 4:
		b.m.box("lining", p + r * Vector3(0, 0.12 + k * 0.56, 0.26), Vector3(w, 0.05, 0.5), r, false, 0.0)
		for i in int(w / 0.5):
			if b.rng.randf() < 0.55:
				continue
			var s := b.rng.randf_range(0.14, 0.36)
			b.m.box(["crate", "lining", "signal", "brick"][b.rng.randi() % 4], p + r * Vector3(-w * 0.5 + 0.3 + i * 0.5, 0.15 + k * 0.56 + s * 0.5, 0.26), Vector3(0.34, s, 0.36), r, false, 0.02)


## A row of shop units with their backs to z = `back`, fronts facing `face`.
func _shops(b: HighRise, y: float, x0: float, x1: float, back: float, face: float, units: int) -> void:
	var w := (x1 - x0) / units
	var front := back + face * 5.4
	for i in units + 1:
		var x := x0 + w * i
		b.m.box("plaster_a", Vector3(x, y + 2.05, (back + front) * 0.5), Vector3(0.25, 4.1, 5.4), Basis.IDENTITY, true, 0.0)
		b.m.box("stone", Vector3(x, y + 2.3, front), Vector3(0.7, 4.6, 0.5), Basis.IDENTITY, true, 0.05)
	b.m.box("stone", Vector3((x0 + x1) * 0.5, y + 4.35, front), Vector3(x1 - x0, 1.1, 0.4), Basis.IDENTITY, true, 0.05)
	for i in units:
		var x := x0 + w * (i + 0.5)
		b.m.box(["signal", "shutter", "wood", "metal_dark"][b.rng.randi() % 4], Vector3(x, y + 4.25, front + face * 0.24), Vector3(w - 1.4, 0.62, 0.1), Basis.IDENTITY, false, 0.02)
		var kind := b.rng.randf()
		if kind < 0.35:   # shuttered
			b.m.box("shutter", Vector3(x, y + 1.9, front - face * 0.1), Vector3(w - 0.6, 3.8, 0.1), Basis.IDENTITY, true, 0.0)
			continue
		if kind < 0.7:   # a pane left on one side
			var gx := x + (w * 0.24) * (1.0 if b.rng.randf() < 0.5 else -1.0)
			b.m.box("glass", Vector3(gx, y + 1.9, front), Vector3(w * 0.42, 3.4, 0.04), Basis.IDENTITY, true, 0.0)
			b.m.box("metal_dark", Vector3(gx, y + 0.12, front), Vector3(w * 0.44, 0.24, 0.12), Basis.IDENTITY, false, 0.0)
		_shelf(b, Vector3(x + b.rng.randf_range(-1, 1), y, back + face * 0.5), 0.0 if face > 0 else PI, minf(w - 2.0, 3.6))
		if b.rng.randf() < 0.6:
			b.m.box("lining", Vector3(x + b.rng.randf_range(-1, 1), y + 0.5, back + face * 3.2), Vector3(2.2, 1.0, 0.7), Basis(Vector3.UP, b.rng.randf_range(-0.3, 0.3)), true, 0.04)
		b.rubble(Vector3(x, y, back + face * 3.0), 2.4, 7, 0.4)


# ---------------------------------------------------------------- the Galleria

## Five floors of shops round an atrium open to the sky. In from the roof, from
## the elevated line on the second floor, and from the streets either side.
func galleria(c: Vector3, half: Vector2) -> void:
	var b := HighRise.new(arena, c, half, 5101)
	var hall := Rect2(-9, -10, 18, 20)
	var way := lanes(15.0, 5.5)
	var inner := Rect2(-half.x + 0.25, -half.y + 0.25, half.x * 2 - 0.5, half.y * 2 - 0.5)
	b.plate(0.05, inner, [], "concrete", "marble")
	for k in range(0, 5):
		var y := k * S
		b.m.part(&"stone")
		var foot: Vector2 = way[k % 2][0]
		var dir: Vector2 = way[k % 2][1]
		b.flight(Vector3(foot.x, y, foot.y), dir)
		b.plate(y + S, inner, [hall, HighRise.well(foot, dir)], "concrete", "marble" if k < 4 else "roofing")
		b.m.part(&"stone")
		var doors := {0: [], 1: [], 2: [], 3: []}
		if k == 0:
			doors[0] = [[0.0, 7.0, 4.2]]
			doors[2] = [[0.0, 7.0, 4.2]]
		if k == 2:
			doors[3] = [[0.0, 6.0, 4.2]]
		for side in 4:
			b.outer(side, y, S, doors[side], [], 5.6, "stone", "plaster_a", 0.95, 4.2)
		b.m.part(&"stone")
		# the balcony round the atrium, and columns up its corners
		if k > 0:
			for s: float in [-1.0, 1.0]:
				b.m.rail(Vector2(s * 9.1, -10), Vector2(s * 9.1, 10), y)
				if s < 0.0 and k == 2:   # where the walkway fell from
					b.m.rail(Vector2(-9, -10.1), Vector2(-2.6, -10.1), y)
					b.m.rail(Vector2(2.6, -10.1), Vector2(9, -10.1), y)
				else:
					b.m.rail(Vector2(-9, s * 10.1), Vector2(9, s * 10.1), y)
				b.m.box("stone", Vector3(s * 9.05, y - 0.25, 0), Vector3(0.3, 0.75, 20.4), Basis.IDENTITY, false, 0.04)
				b.m.box("stone", Vector3(0, y - 0.25, s * 10.05), Vector3(18.4, 0.75, 0.3), Basis.IDENTITY, false, 0.04)
		b.columns([Vector2(-9.6, -10.6), Vector2(9.6, -10.6), Vector2(9.6, 10.6), Vector2(-9.6, 10.6), Vector2(-9.6, 0), Vector2(9.6, 0)], y, S - 0.4, 0.75, "stone")
		if k in [0, 1, 3, 4]:
			_shops(b, y, -21.0, -4.6 if k == 0 else 0.0, -21.4, 1.0, 2)
			_shops(b, y, 4.6 if k == 0 else 0.0, 21.0, -21.4, 1.0, 2)
			_shops(b, y, -21.0, -4.6 if k == 0 else 0.0, 21.4, -1.0, 2)
			_shops(b, y, 4.6 if k == 0 else 0.0, 21.0, 21.4, -1.0, 2)
		else:
			_shops(b, y, -21.0, 21.0, -21.4, 1.0, 5)
			for i in 5:
				_seat(b, Vector3(-14 + i * 7.0, y, 17.0), 0.0)
				_planter(b, Vector3(-10.5 + i * 5.5, y, 13.6), Vector3(2.2, 0.8, 1.1))
		var life := k > 2
		for p: Vector2 in [Vector2(-15, -13), Vector2(15, 13), Vector2(-5, 13.5), Vector2(6, -13.5)]:
			if b.rng.randf() < (0.9 if life else 0.55):
				b.lamp(Vector3(p.x, y + S - 0.42, p.y), Color(1.0, 0.86, 0.66) if life else Color(0.82, 0.92, 1.0), 1.5, 12.0)
	b.m.part(&"stone")
	# the walkway that hung across the second floor, down in the hall
	b.m.ramp("concrete", Vector3(0, 0.02, 9.6), Vector3(0, 0, -1), 19.6, S * 2, 5.0, 0.5)
	for s: float in [-1.0, 1.0]:
		b.handrail(Vector3(s * 2.45, 0.6, 8.4), Vector3(s * 2.45, S * 2 - 1.2, -7.6))
		b.m.rod("rust", Vector3(s * 2.3, S * 2, -9.6), Vector3(s * 2.6, S * 3 + 0.4, -8.9), 0.05, 5)
	b.rubble(Vector3(0, 0.05, 8.5), 5.5, 46, 0.8)
	for s: float in [-1.0, 1.0]:
		_planter(b, Vector3(s * 6.3, 0.05, -4.0), Vector3(2.4, 0.9, 5.0))
	# the glass over it: ribs, a third of the panes, the rest on the floor
	var r := S * 5
	for i in 7:
		var z := -10.0 + i * 20.0 / 6.0
		var gone := i in [2, 3]
		for s: float in [-1.0, 1.0]:
			b.m.rod("metal_dark", Vector3(s * 9.2, r + 0.9, z), Vector3(s * (3.4 if gone else 0.0), r + (2.6 if gone else 3.6), z + (0.7 if gone else 0.0)), 0.09, 5)
	for s: float in [-1.0, 1.0]:
		for u: float in [0.33, 0.66]:
			b.m.rod("metal_dark", Vector3(s * 9.2 * (1 - u), r + 0.9 + 2.7 * u, -10), Vector3(s * 9.2 * (1 - u), r + 0.9 + 2.7 * u, -3.6), 0.05, 4)
			b.m.rod("metal_dark", Vector3(s * 9.2 * (1 - u), r + 0.9 + 2.7 * u, 3.4), Vector3(s * 9.2 * (1 - u), r + 0.9 + 2.7 * u, 10), 0.05, 4)
		b.m.rail(Vector2(s * 9.2, -10.2), Vector2(s * 9.2, 10.2), r)
		b.m.rail(Vector2(-9.2, s * 10.2), Vector2(9.2, s * 10.2), r)
		b.m.box("stone", Vector3(s * 9.2, r + 0.4, 0), Vector3(0.35, 0.8, 20.6), Basis.IDENTITY, false, 0.05)
		b.m.box("stone", Vector3(0, r + 0.4, s * 10.2), Vector3(18.8, 0.8, 0.35), Basis.IDENTITY, false, 0.05)
	_roof_edge(b, r, [[], [], [[-12.0, 5.6]], []])
	_plant(b, Vector3(14.5, r, -15.0), Vector3(5.0, 1.8, 3.0))
	_plant(b, Vector3(-14.5, r, 15.5), Vector3(4.0, 1.5, 2.6))
	_plant(b, Vector3(3.5, r, 16.0), Vector3(3.2, 1.3, 2.2))
	b.finish()
	_sign(c + Vector3(0, 5.2, -half.y - 0.32), PI, "GALLERIA", 1.5)
	_sign(c + Vector3(0, 5.2, half.y + 0.32), 0.0, "GALLERIA", 1.5)


## A solid parapet round a roof, with gaps [[middle, width] ...] per side.
func _roof_edge(b: HighRise, y: float, gaps: Array, mat := "stone", h := 1.05) -> void:
	var c: Array = [Vector2(-b.half.x, -b.half.y), Vector2(b.half.x, -b.half.y), Vector2(b.half.x, b.half.y), Vector2(-b.half.x, b.half.y)]
	for side in 4:
		var a: Vector2 = c[side]
		var e: Vector2 = c[(side + 1) % 4]
		var along := (e - a).normalized()
		var length := a.distance_to(e)
		var s := 1.0 if side < 2 else -1.0
		var cuts: Array = []
		for g: Array in gaps[side]:
			cuts.append([length * 0.5 + s * g[0] - g[1] * 0.5, length * 0.5 + s * g[0] + g[1] * 0.5])
		cuts.sort_custom(func(p: Array, q: Array) -> bool: return p[0] < q[0])
		cuts.append([length, length])
		var from := 0.0
		var rot := Basis(Vector3.UP, atan2(-along.y, along.x))
		for g: Array in cuts:
			if g[0] - from > 0.1:
				var m: Vector2 = a + along * (from + float(g[0])) * 0.5
				b.m.box(mat, Vector3(m.x, y + h * 0.5 - 0.2, m.y), Vector3(g[0] - from, h + 0.4, 0.4), rot, true, 0.04)
				b.m.box("concrete", Vector3(m.x, y + h + 0.04, m.y), Vector3(g[0] - from + 0.1, 0.14, 0.62), rot, false, 0.03)
			from = g[1]


## Air handling on a roof: a louvred unit on skids with its fan and duct.
func _plant(b: HighRise, p: Vector3, size: Vector3) -> void:
	var m := b.m
	m.box("metal_dark", p + Vector3.UP * 0.12, Vector3(size.x + 0.3, 0.24, size.z + 0.3), Basis.IDENTITY, false, 0.02)
	m.box("metal", p + Vector3.UP * size.y * 0.5, size, Basis.IDENTITY, true, 0.07)
	for s: float in [-1.0, 1.0]:
		for i in int((size.y - 0.5) / 0.19):
			m.box("metal_dark", p + Vector3(0, 0.38 + i * 0.19, s * (size.z * 0.5 + 0.03)), Vector3(size.x - 0.6, 0.05, 0.12), Basis(Vector3.RIGHT, s * 0.5), false, 0.0)
	for i in 2:
		var c := p + Vector3((i - 0.5) * size.x * 0.5, size.y, 0)
		m.rod("metal_dark", c, c + Vector3.UP * 0.3, minf(size.z, size.x * 0.5) * 0.38, 12)
	m.rod("metal", p + Vector3(size.x * 0.5, size.y * 0.5, 0), p + Vector3(size.x * 0.5 + 1.2, size.y * 0.5, 0), 0.24, 8)
	m.rod("metal", p + Vector3(size.x * 0.5 + 1.2, size.y * 0.5 + 0.2, 0), p + Vector3(size.x * 0.5 + 1.2, 0, 0), 0.24, 8)


# ---------------------------------------------------------------- the garage

## Six open decks on columns, a flight up one side and down the other.
func garage(c: Vector3, half: Vector2) -> void:
	var b := HighRise.new(arena, c, half, 5203)
	var way := lanes(half.x - 5.0, 5.5)
	var area := Rect2(-half.x, -half.y, half.x * 2, half.y * 2)
	var light := Rect2(-5, -6, 10, 12)
	b.plate(0.05, area, [], "concrete")
	var cols: Array = []
	for x: float in [-half.x + 0.6, -8.0, 8.0, half.x - 0.6]:
		for z: float in [-half.y + 0.6, -12.0, 0.0, 12.0, half.y - 0.6]:
			cols.append(Vector2(x, z))
	for k in range(0, 5):
		var y := k * S
		b.m.part(&"stone")
		var foot: Vector2 = way[k % 2][0]
		var dir: Vector2 = way[k % 2][1]
		b.flight(Vector3(foot.x, y, foot.y), dir)
		b.plate(y + S, area, [light, HighRise.well(foot, dir)], "concrete", "" if k < 4 else "roofing")
		b.m.part(&"stone")
		b.columns(cols, y, S - 0.4, 0.7)
		for x: float in [-8.0, 8.0]:   # beams
			b.m.box("concrete", Vector3(x, y + S - 0.62, 0), Vector3(0.5, 0.45, half.y * 2), Basis.IDENTITY, false, 0.03)
		if k > 0:
			for s: float in [-1.0, 1.0]:
				b.m.rail(Vector2(s * 5.1, -6), Vector2(s * 5.1, 6), y)
				b.m.rail(Vector2(-5, s * 6.1), Vector2(5, s * 6.1), y)
			_roof_edge(b, y, [[], [], [], []], "concrete")
		else:
			for side: int in [1, 2, 3]:
				b.outer(side, y, S, [], [], 7.0, "concrete", "concrete", 1.3, 3.6)
			for s: float in [-1.0, 1.0]:
				b.m.wall(Vector2(s * 9.0 - 4.5, -half.y), Vector2(s * 9.0 + 4.5, -half.y), y, S, 1.0, [], "concrete", "concrete")
				b.m.wall(Vector2(s * 18.0 - 4.0, -half.y), Vector2(s * 18.0 + 4.0, -half.y), y, S, 1.0, [], "concrete", "concrete")
			b.m.box("signal", Vector3(0, 4.5, -half.y - 0.1), Vector3(9.0, 0.9, 0.3), Basis.IDENTITY, false, 0.05)
		# bays, painted, and what was left in them
		for s: float in [-1.0, 1.0]:
			for i in 9:
				b.m.box("line", Vector3(-12.0 + i * 3.0, y + 0.02 + (0.05 if k == 0 else 0.0), s * (half.y - 3.2)), Vector3(0.12, 0.02, 5.0), Basis.IDENTITY, false, 0.0)
			for i in 8:
				if b.rng.randf() < 0.42:
					arena.car_on(b.world(Vector3(-10.5 + i * 3.0, y + (0.05 if k == 0 else 0.0), s * (half.y - 3.4))), (0.0 if s > 0.0 else PI) + b.rng.randf_range(-0.06, 0.06), b.rng)
		for p: Vector2 in [Vector2(0, -13), Vector2(0, 13), Vector2(-15, -13), Vector2(15, 13)]:
			if b.rng.randf() < 0.7:
				b.lamp(Vector3(p.x, y + S - 0.42, p.y), Color(1.0, 0.8, 0.52), 1.3, 12.0)
	b.m.part(&"stone")
	var r := S * 5
	for s: float in [-1.0, 1.0]:
		b.m.rail(Vector2(s * 5.1, -6), Vector2(s * 5.1, 6), r)
		b.m.rail(Vector2(-5, s * 6.1), Vector2(5, s * 6.1), r)
	_roof_edge(b, r, [[], [], [], [[arena.GARAGE_GAP, 6.0]]], "concrete")
	for s: float in [-1.0, 1.0]:   # bays, arrows, the lamps between them
		for i in 11:
			b.m.box("line", Vector3(-15.0 + i * 3.0, r + 0.02, s * (half.y - 3.2)), Vector3(0.12, 0.02, 5.0), Basis.IDENTITY, false, 0.0)
		for i in 5:
			b.m.box("line", Vector3(-10.0 + i * 5.0, r + 0.02, s * 13.4), Vector3(2.4, 0.02, 0.14), Basis.IDENTITY, false, 0.0)
	for p: Vector2 in [Vector2(-12.5, 0), Vector2(8.2, -10.5), Vector2(8.2, 10.5)]:
		b.m.rod("metal_dark", Vector3(p.x, r, p.y), Vector3(p.x, r + 5.2, p.y), 0.09, 8)
		b.m.box("metal_dark", Vector3(p.x, r + 5.2, p.y), Vector3(1.9, 0.14, 0.34), Basis.IDENTITY, false, 0.03)
		b.lamp(Vector3(p.x, r + 5.1, p.y), Color(1.0, 0.78, 0.5), 1.8, 13.0)
	b.rubble(Vector3(-16.0, r, 5.0), 3.0, 16, 0.5)
	for i in 5:
		arena.car_on(b.world(Vector3(-9.0 + i * 4.6, r, -half.y + 3.4 + (i % 2) * 0.4)), PI + b.rng.randf_range(-0.2, 0.2), b.rng)
	_plant(b, Vector3(12.5, r, 16.5), Vector3(4.4, 1.7, 2.8))
	b.m.box("concrete", Vector3(16.0, r + 1.7, -14.5), Vector3(5.0, 3.4, 4.6), Basis.IDENTITY, true, 0.06)
	b.m.box("metal_dark", Vector3(13.45, r + 1.15, -14.5), Vector3(0.08, 2.3, 1.4), Basis.IDENTITY, false, 0.02)
	# the roof under the bridge, where you land if you slide off it: ducts to
	# climb back over the fourth deck's parapet from (1.7 m is too high to jump)
	b.m.part(&"stone")
	for z: float in [14.2, 18.8]:
		b.m.box("metal", Vector3(-half.x - 1.1, 21.73, z), Vector3(1.7, 0.95, 4.4), Basis.IDENTITY, true, 0.07)
		for i in 3:
			b.m.box("metal_dark", Vector3(-half.x - 1.1, 21.73, z - 1.5 + i * 1.5), Vector3(1.76, 1.0, 0.09), Basis.IDENTITY, false, 0.02)
	b.finish()
	_sign(c + Vector3(0, 4.5, -half.y - 0.27), PI, "PARKING", 0.62)


# ---------------------------------------------------------------- the offices

## Four floors with the north face torn off over the wound: each stops short at
## a different line. The uplink stands on the roof; the fallen tower lies
## against the third floor.
func offices(c: Vector3, half: Vector2, lip: Array) -> void:
	var b := HighRise.new(arena, c, half, 5309)
	var way := [[Vector2(half.x - 4.6, 9.0), Vector2(0, -1)], [Vector2(-half.x + 4.6, -2.0), Vector2(0, 1)]]
	b.plate(0.05, Rect2(-half.x, lip[0], half.x * 2, half.y - lip[0]), [], "concrete", "carpet")
	for k in range(0, 4):
		var y := k * S
		b.m.part(&"stone")
		var foot: Vector2 = way[k % 2][0]
		var dir: Vector2 = way[k % 2][1]
		b.flight(Vector3(foot.x, y, foot.y), dir)
		var edge: float = lip[k + 1]
		b.plate(y + S, Rect2(-half.x + 0.25, edge, half.x * 2 - 0.5, half.y - 0.25 - edge), [HighRise.well(foot, dir)], "concrete", "carpet" if k < 3 else "roofing")
		b.torn(Vector2(-half.x + 0.3, edge), Vector2(half.x - 0.3, edge), y + S, Vector2(0, -1), 1.9)
		b.m.part(&"stone")
		var back: float = maxf(lip[k], lip[k + 1])
		var tear := [[-half.y - 1.0, back + b.rng.randf_range(0.2, 2.0)]]
		b.outer(1, y, S, [], tear, 5.2, "plaster_b", "lining")
		b.outer(2, y, S, [[0.0, 6.0, 4.0]] if k == 0 else [], [], 5.2, "plaster_b", "lining")
		b.outer(3, y, S, [[arena.OFFICE_DOOR, 9.0, 4.6]] if k == 3 else ([[-2.0, 5.0, 4.0]] if k == 0 else []), tear, 5.2, "plaster_b", "lining")
		b.m.part(&"stone")
		var cols: Array = []
		for x: float in [-6.5, 0.0, 6.5]:
			for z: float in [-12.0, -4.0, 4.0, 12.0]:
				if z > back + 0.8:
					cols.append(Vector2(x, z))
		b.columns(cols, y, S - 0.4, 0.6)
		# rows of desks, a glazed meeting room, cabinets
		for i in 3:
			for j in 3:
				var p := Vector3(-3.4 + i * 3.4, y, back + 4.5 + j * 5.2)
				if p.z < half.y - 3.0 and absf(p.x) < 6.0 and b.rng.randf() < 0.75:
					_desk(b, p + Vector3(b.rng.randf_range(-0.3, 0.3), 0, 0), (0.0 if j % 2 else PI) + b.rng.randf_range(-0.2, 0.2))
		b.m.wall(Vector2(-8.0, half.y - 5.6), Vector2(8.0, half.y - 5.6), y, 3.2, 1.0, [[3.0, 4.4, 0.0, 3.0], [11.5, 4.4, 0.0, 3.0]], "lining", "lining", 0.2) if k > 0 else null
		for i in 4:
			_shelf(b, Vector3(half.x - 0.8, y, half.y - 3.0 - i * 3.1), -PI / 2, 2.4)
		b.rubble(Vector3(0, y, back + 2.0), 6.0, 26, 0.7)
		for p: Vector2 in [Vector2(-3, 8), Vector2(6, 2), Vector2(-9, 15)]:
			if b.rng.randf() < 0.6:
				b.lamp(Vector3(p.x, y + S - 0.42, p.y), Color(0.82, 0.92, 1.0), 1.2, 10.0)
	b.m.part(&"stone")
	var r := S * 4
	_roof_edge(b, r, [[[0.0, half.x * 2]], [[-half.y + (lip[4] + half.y) * 0.5, lip[4] + half.y]], [], [[-half.y + (lip[4] + half.y) * 0.5, lip[4] + half.y]]], "plaster_b")
	_plant(b, Vector3(12.0, r, 15.0), Vector3(4.6, 1.7, 2.8))
	_plant(b, Vector3(-3.0, r, 17.0), Vector3(3.4, 1.4, 2.2))
	b.finish()


# ---------------------------------------------------------------- the tower that fell

## A tower lying on its side from `foot` (street) up to `head` (a floor of the
## offices). You walk on its flank: window bays with the glass gone from some,
## and its floors standing on edge all along.
func fallen(foot: Vector3, head: Vector3, width: float) -> void:
	var run := Vector2(head.x - foot.x, head.z - foot.z)
	var dir := run.normalized()
	var turn := atan2(-dir.x, -dir.y)
	var b := HighRise.new(arena, foot, Vector2(width, run.length()) * 0.5, 5407, turn)
	var rise := head.y - foot.y
	var length := sqrt(run.length_squared() + rise * rise)
	# from here on, z runs back down the hull and y is off its flank
	var tilt := Basis(Vector3.RIGHT, atan2(rise, run.length()))
	b.m.frame = b.m.frame * Transform3D(tilt, Vector3.ZERO)
	b.m.part(&"stone")
	var thick := 5.2
	var w := width * 0.5
	b.m.box("plaster_c", Vector3(0, -0.25, -length * 0.5), Vector3(width, 0.5, length + 0.4), Basis.IDENTITY, true, 0.05)
	for s: float in [-1.0, 1.0]:
		b.m.box("brick", Vector3(s * (w - 0.2), 0.42, -length * 0.5 - 1.5), Vector3(0.4, 0.84, length - 5.0), Basis.IDENTITY, true, 0.08)
		b.m.box("brick", Vector3(s * (w - 0.5), -0.9, -length * 0.5), Vector3(0.6, 0.9, length), Basis.IDENTITY, false, 0.08)
	var n := int(length / 3.4)
	for i in n + 1:   # its floors, on edge
		var z := -minf(i * length / n, length - 0.2)
		b.m.box("concrete", Vector3(0, -thick * 0.5 - 0.3, z), Vector3(width - 0.8, thick - 0.5, 0.34), Basis.IDENTITY, i % 2 == 0, 0.0)
		b.m.box("concrete", Vector3(0, 0.05, z), Vector3(width - 0.9, 0.12, 0.42), Basis.IDENTITY, false, 0.03)
		if i == n:
			continue
		for j in 4:
			var x := (j - 1.5) * (width - 1.4) / 4.0
			var c := Vector3(x, 0.014, z - length / n * 0.5)
			var pane := Vector3((width - 1.4) / 4.0 - 0.75, 0.02, length / n - 1.2)
			b.m.box("hole" if b.rng.randf() < 0.55 else "glass", c, pane, Basis.IDENTITY, false, 0.0)
			for s: float in [-1.0, 1.0]:
				b.m.box("metal_dark", c + Vector3(s * pane.x * 0.5, 0.02, 0), Vector3(0.09, 0.07, pane.z + 0.1), Basis.IDENTITY, false, 0.0)
				b.m.box("metal_dark", c + Vector3(0, 0.02, s * pane.z * 0.5), Vector3(pane.x, 0.07, 0.09), Basis.IDENTITY, false, 0.0)
	# the far wall, where the hull still has one
	b.m.box("plaster_c", Vector3(0, -thick, -length * 0.2), Vector3(width - 0.6, 0.4, length * 0.4), Basis.IDENTITY, false, 0.05)
	for i in 5:   # the parapet and water tank it had on its roof, at the top end
		b.m.rod("rust", Vector3(-w + 1.5 + i * 2.2, -0.6, -length), Vector3(-w + 1.2 + i * 2.4, -1.1, -length - b.rng.randf_range(0.8, 2.6)), 0.05, 5)
	b.finish()
	# the campaign's floors on it, one step a bay
	for i in n:
		var t := (i + 0.5) / n
		var p := foot.lerp(head, t)
		arena._deck(Vector3(p.x, p.y, p.z), Vector2(width, run.length() / n), turn)


# ---------------------------------------------------------------- bridges and the line

## A covered footbridge from a to b (floor heights), a trussed box with most of
## its glass gone. `burst` leaves the roof off the middle.
func bridge(a: Vector3, e: Vector3, width: float, seed_id: int, burst := true) -> void:
	var run := Vector2(e.x - a.x, e.z - a.z)
	var dir := run.normalized()
	var turn := atan2(-dir.x, -dir.y)
	var b := HighRise.new(arena, a, Vector2(width, run.length()) * 0.5, seed_id, turn)
	var rise := e.y - a.y
	var length := sqrt(run.length_squared() + rise * rise)
	b.m.frame = b.m.frame * Transform3D(Basis(Vector3.RIGHT, atan2(rise, run.length())), Vector3.ZERO)
	b.m.part(&"metal")
	var w := width * 0.5
	var high := 3.7
	b.m.box("metal_dark", Vector3(0, -0.16, -length * 0.5), Vector3(width, 0.32, length + 0.7), Basis.IDENTITY, true, 0.02)
	var n := maxi(int(length / 2.9), 3)
	for i in n:
		b.m.box("grating", Vector3(0, 0.012, -length * (i + 0.5) / n), Vector3(width - 0.7, 0.02, length / n - 0.12), Basis.IDENTITY, false, 0.0)
	for s: float in [-1.0, 1.0]:
		var x := s * (w - 0.12)
		b.m.box("orange", Vector3(x, -0.25, -length * 0.5), Vector3(0.26, 0.62, length + 0.6), Basis.IDENTITY, false, 0.03)
		for i in n + 1:
			var z := -length * i / n
			var mid := burst and i > n * 0.3 and i < n * 0.75
			b.m.box("orange", Vector3(x, high * (0.29 if mid else 0.5), z), Vector3(0.18, high * (0.58 if mid else 1.0), 0.18), Basis.IDENTITY, false, 0.02)
			if i < n:
				b.m.rod("orange", Vector3(x, 0.1, z), Vector3(x, high * (0.55 if mid else 0.96), z - length / n), 0.05, 5)
				if not mid and b.rng.randf() < 0.45:
					b.m.box("glass", Vector3(x, 2.1, z - length / n * 0.5), Vector3(0.03, 2.4, length / n - 0.3), Basis.IDENTITY, false, 0.0)
		b.m.box("orange", Vector3(x, 1.05, -length * 0.5), Vector3(0.1, 0.1, length), Basis.IDENTITY, false, 0.0)
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = Vector3(0.16, 1.1, length)
		cs.shape = sh
		cs.position = Vector3(x, 0.55, -length * 0.5)
		b.m.body.add_child(cs)
		for g: Array in ([[0.0, 0.32], [0.75, 1.0]] if burst else [[0.0, 1.0]]):
			b.m.box("orange", Vector3(x, high, -length * (g[0] + g[1]) * 0.5), Vector3(0.24, 0.24, length * (g[1] - g[0])), Basis.IDENTITY, false, 0.03)
	for g: Array in ([[0.0, 0.3], [0.78, 1.0]] if burst else [[0.0, 1.0]]):
		b.m.box("metal_dark", Vector3(0, high + 0.14, -length * (g[0] + g[1]) * 0.5), Vector3(width + 0.3, 0.1, length * (g[1] - g[0])), Basis.IDENTITY, false, 0.02)
	b.finish()
	# level plates onto the roofs at either end
	var flat := Masonry.new(arena, Transform3D(Basis(Vector3.UP, turn), Vector3.ZERO), &"metal")
	for end: Array in [[a, 0.9], [e, -0.9]]:
		var p: Vector3 = flat.frame.affine_inverse() * (end[0] as Vector3)
		flat.box("metal_dark", p + Vector3(0, -0.12, end[1]), Vector3(width - 0.3, 0.3, 2.0), Basis.IDENTITY, true, 0.02)
	flat.finish()
	for i in 6:
		var t := (i + 0.5) / 6.0
		var p := a.lerp(e, t)
		arena._deck(p, Vector2(width, run.length() / 6.0), turn)


## The elevated line: a ballasted deck on piers along `pts` (all at height y).
func viaduct(pts: Array, y: float, width: float, piers := true) -> void:
	var m := Masonry.new(arena, Transform3D.IDENTITY, &"stone")
	for i in pts.size() - 1:
		var a: Vector2 = pts[i]
		var e: Vector2 = pts[i + 1]
		var d := (e - a).normalized()
		var length := a.distance_to(e)
		var rot := Basis(Vector3.UP, atan2(-d.x, -d.y))
		var c := (a + e) * 0.5
		var extra := 2.4 if pts.size() > 2 else 0.0
		m.part(&"stone")
		m.box("concrete", Vector3(c.x, y - 0.35, c.y), Vector3(width, 0.7, length + extra), rot, true, 0.04)
		arena._deck(Vector3(c.x, y, c.y), Vector2(width, length), atan2(-d.x, -d.y))
		var side := Vector2(d.y, -d.x)
		for s: float in [-1.0, 1.0]:
			var o := c + side * s * (width * 0.5 - 0.15)
			m.box("concrete", Vector3(o.x, y + 0.45, o.y), Vector3(0.3, 0.9, length - 0.8), rot, true, 0.04)
			m.box("metal_dark", Vector3(o.x, y - 1.0, o.y) - Vector3(side.x, 0, side.y) * s * 0.9, Vector3(0.35, 1.0, length), rot, false, 0.03)
			for r: float in [-0.72, 0.72]:
				var q := c + side * (s * 2.0 + r)
				m.box("rust", Vector3(q.x, y + 0.09, q.y), Vector3(0.08, 0.14, length), rot, false, 0.0)
			for k in int(length / 0.75):
				var q := a + d * (k + 0.5) * 0.75 + side * s * 2.0
				m.box("wood", Vector3(q.x, y + 0.02, q.y), Vector3(2.2, 0.05, 0.24), rot, false, 0.0)
		if piers:
			for k in range(0, int(length / 11.0) + 1):
				var q := a + d * minf(4.0 + k * 11.0, length - 2.0)
				m.box("concrete", Vector3(q.x, (y - 1.4) * 0.5 - 0.3, q.y), Vector3(1.6, y - 1.0, 1.3), rot, true, 0.1)
				m.box("concrete", Vector3(q.x, y - 1.35, q.y), Vector3(width - 1.4, 1.0, 1.5), rot, true, 0.12)
	m.finish()


## A carriage standing (or not) on the line: one solid block with its windows.
func carriage(p: Vector3, yaw: float, tilt := 0.0) -> void:
	var m := Masonry.new(arena, Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, tilt), p), &"metal")
	var l := 13.0
	m.box("livery", Vector3(0, 1.05, 0), Vector3(2.7, 1.3, l), Basis.IDENTITY, false, 0.08)
	m.box("metal", Vector3(0, 2.9, 0), Vector3(2.7, 0.75, l), Basis.IDENTITY, false, 0.2)
	m.box("hole", Vector3(0, 2.1, 0), Vector3(2.56, 0.95, l - 0.2), Basis.IDENTITY, false, 0.0)
	m.box("metal_dark", Vector3(0, 0.3, 0), Vector3(2.3, 0.4, l - 1.6), Basis.IDENTITY, false, 0.0)
	for s: float in [-1.0, 1.0]:
		for i in 8:
			var z := -l * 0.5 + 0.9 + i * (l - 1.8) / 7.0
			m.box("metal", Vector3(s * 1.32, 2.1, z), Vector3(0.08, 1.0, 0.34 if i % 3 else 0.7), Basis.IDENTITY, false, 0.0)
			if i < 7 and i % 3 != 1:
				m.box("glass", Vector3(s * 1.33, 2.1, z + (l - 1.8) / 14.0), Vector3(0.03, 0.9, 1.2), Basis.IDENTITY, false, 0.0)
		for z: float in [-l * 0.33, l * 0.33]:
			m.box("metal_dark", Vector3(s * 1.36, 1.75, z), Vector3(0.05, 2.5, 1.5), Basis.IDENTITY, false, 0.02)
			for k: float in [-0.7, 0.7]:
				m.rod("rust", Vector3(s * 0.85, 0.3, z + k), Vector3(s * 0.65, 0.3, z + k), 0.4, 10)
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(2.7, 3.4, l)
	cs.shape = sh
	cs.position.y = 1.7
	m.body.add_child(cs)
	m.finish()


# ---------------------------------------------------------------- the precinct

## Three floors of police station in the middle of its yard.
func precinct(c: Vector3, half: Vector2) -> void:
	var b := HighRise.new(arena, c, half, 5503)
	var z := half.y - 3.4
	var way := [[Vector2(5.5, -z), Vector2(-1, 0)], [Vector2(-5.5, z), Vector2(1, 0)]]
	var inner := Rect2(-half.x + 0.25, -half.y + 0.25, half.x * 2 - 0.5, half.y * 2 - 0.5)
	b.plate(0.16, inner, [], "concrete", "tile")
	for k in range(0, 3):
		var y := k * S + (0.16 if k == 0 else 0.0)
		b.m.part(&"stone")
		var foot: Vector2 = way[k % 2][0]
		var dir: Vector2 = way[k % 2][1]
		b.flight(Vector3(foot.x, y, foot.y), dir, (k + 1) * S - y)
		b.plate((k + 1) * S, inner, [HighRise.well(foot, dir)], "concrete", "tile" if k < 2 else "roofing")
		b.m.part(&"stone")
		b.outer(0, k * S, S, [], [], 4.4, "concrete", "lining", 1.2, 3.4)
		b.outer(1, k * S, S, [[0.0, 4.6, 3.9]] if k == 0 else [], [], 4.4, "concrete", "lining", 1.2, 3.4)
		b.outer(2, k * S, S, [[-7.5, 5.0, 3.9]] if k == 0 else [], [], 4.4, "concrete", "lining", 1.2, 3.4)
		b.outer(3, k * S, S, [[0.0, 4.6, 3.9]] if k == 0 else [], [], 4.4, "concrete", "lining", 1.2, 3.4)
		b.columns([Vector2(-8.5, 0), Vector2(8.5, 0)], k * S, S - 0.4, 0.6)
		_desk(b, Vector3(-10.6, y, -5.0), PI / 2)
		_desk(b, Vector3(10.6, y, 5.0), -PI / 2)
		_shelf(b, Vector3(-11.9, y, 5.6), PI / 2, 2.6)
		_shelf(b, Vector3(11.9, y, -5.8), -PI / 2, 2.6)
		b.m.box("blue_band", Vector3(0, (k + 1) * S - 0.55, half.y + 0.27), Vector3(half.x * 2 + 0.5, 0.5, 0.06), Basis.IDENTITY, false, 0.0)
		b.m.box("blue_band", Vector3(0, (k + 1) * S - 0.55, -half.y - 0.27), Vector3(half.x * 2 + 0.5, 0.5, 0.06), Basis.IDENTITY, false, 0.0)
		for p: Vector2 in [Vector2(-9, -2), Vector2(9, 2)]:
			b.lamp(Vector3(p.x, (k + 1) * S - 0.42, p.y), Color(0.9, 0.94, 1.0), 1.5, 12.0)
	b.m.part(&"stone")
	var r := S * 3
	_roof_edge(b, r, [[], [], [], []], "concrete")
	_plant(b, Vector3(9.0, r, -4.0), Vector3(3.6, 1.5, 2.4))
	b.finish()
	arena._radio_mast(c + Vector3(-9.5, r, 3.5), 15.0, false)
	arena._dish(c + Vector3(-5.0, r, 5.0), 1.1)
	_sign(c + Vector3(-7.5, 4.55, half.y + 0.32), 0.0, "PRECINCT 14", 0.62)
	_sign(c + Vector3(0, 13.6, -half.y - 0.32), PI, "14", 2.4)


# ---------------------------------------------------------------- the frame

## A concrete frame nobody finished: columns, bare floors round a shaft, plank
## guards, props under the last pour, reinforcement standing out of the top.
func skeleton(c: Vector3, half: Vector2, shaft: Rect2, rail_x: float) -> void:
	var b := HighRise.new(arena, c, half, 5601)
	var way := lanes(half.x - 3.1, 6.0)
	var cols: Array = []
	for i in 4:
		for j in 5:
			var p := Vector2(lerpf(-half.x + 0.4, half.x - 0.4, i / 3.0), lerpf(-half.y + 0.4, half.y - 0.4, j / 4.0))
			cols.append(p)
	for k in range(0, 3):
		var y := k * S
		b.m.part(&"stone")
		var foot: Vector2 = way[k % 2][0]
		var dir: Vector2 = way[k % 2][1]
		var full := Rect2(-half.x, -half.y, half.x * 2, half.y * 2)
		var area := full if k < 2 else Rect2(-half.x, -half.y, half.x * 2, half.y + 7.0)
		b.flight(Vector3(foot.x, y, foot.y), dir)
		b.plate(y + S, area, [shaft, HighRise.well(foot, dir)])
		b.m.part(&"stone")
		b.columns(cols, y, S - 0.4, 0.62)
		var g := y + S
		for s: float in [-1.0, 1.0]:
			b.m.rail(Vector2(s * (shaft.size.x * 0.5 + 0.1), shaft.position.y), Vector2(s * (shaft.size.x * 0.5 + 0.1), shaft.end.y), g)
			b.m.rail(Vector2(shaft.position.x, shaft.get_center().y + s * (shaft.size.y * 0.5 + 0.1)), Vector2(shaft.end.x, shaft.get_center().y + s * (shaft.size.y * 0.5 + 0.1)), g)
			b.m.rail(Vector2(s * (half.x - 0.1), area.position.y), Vector2(s * (half.x - 0.1), area.end.y), g)
		b.m.rail(Vector2(-half.x, -half.y + 0.1), Vector2(half.x, -half.y + 0.1), g)
		if k == 1:   # the line comes in here
			b.m.rail(Vector2(-half.x, half.y - 0.1), Vector2(rail_x - 4.6, half.y - 0.1), g)
			b.m.rail(Vector2(rail_x + 4.6, half.y - 0.1), Vector2(half.x, half.y - 0.1), g)
		elif k == 0:
			b.m.rail(Vector2(-half.x, half.y - 0.1), Vector2(half.x, half.y - 0.1), g)
		else:
			b.torn(Vector2(-half.x, area.end.y), Vector2(half.x, area.end.y), g, Vector2(0, 1), 0.8)
			b.m.rail(Vector2(-half.x, area.end.y - 0.3), Vector2(half.x, area.end.y - 0.3), g)
		for i in 9:   # props and stacked shuttering
			var p := Vector3(b.rng.randf_range(-half.x + 1, half.x - 1), y, b.rng.randf_range(-half.y + 1, half.y - 1))
			if absf(p.x) > 6.5 and absf(p.z) < 8.0 or shaft.grow(1.0).has_point(Vector2(p.x, p.z)):
				continue
			b.m.rod("rust", p, p + Vector3.UP * (S - 0.4), 0.05, 6)
		b.m.box("wood", Vector3(-2.0 + k * 2.0, y + 0.45, -half.y + 3.0), Vector3(3.6, 0.9, 1.3), Basis(Vector3.UP, 0.1 * k), true, 0.03)
		b.m.box("brick", Vector3(3.5 - k * 3.0, y + 0.5, half.y - 4.0 if k < 2 else 2.0), Vector3(1.5, 1.0, 1.2), Basis(Vector3.UP, 0.2), true, 0.03)
		b.lamp(Vector3(-4.0, y + S - 0.42, -half.y + 3.0), Color(1.0, 0.72, 0.4), 1.2, 11.0)
	for p: Vector2 in cols:
		if p.y > 7.2:
			continue
		var tall := b.rng.randf_range(0.5, 2.6)
		b.m.box("concrete", Vector3(p.x, S * 3 + tall * 0.5, p.y), Vector3(0.6, tall, 0.6), Basis.IDENTITY, true, 0.03)
		for q: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			var root := Vector3(p.x + q.x * 0.2, S * 3 + tall, p.y + q.y * 0.2)
			b.m.rod("rust", root, root + Vector3(b.rng.randf_range(-0.2, 0.2), b.rng.randf_range(0.8, 1.7), b.rng.randf_range(-0.2, 0.2)), 0.018, 4)
	for z: float in [-10.0, 0.0, 8.0]:   # debris netting down the west side
		b.m.box("netting", Vector3(-half.x - 0.35, S * 1.5, z), Vector3(0.03, S * 2.6, 7.0), Basis.IDENTITY, false, 0.0)
	b.finish()


# ---------------------------------------------------------------- Meridian Square

## Arcades under two storeys of galleries on three sides of the square.
func galleries(c: Vector3, half: Vector2, wing_w: float, wing_e: float) -> void:
	# the north range, with the stairs
	var b := HighRise.new(arena, c, half, 5701)
	var area := Rect2(-half.x, -half.y, half.x * 2, half.y * 2)
	var way := [[Vector2(-20.0, -5.0), Vector2(1, 0)], [Vector2(20.0, -5.0), Vector2(-1, 0)]]
	b.plate(0.15, area, [], "concrete", "tile")
	for k in range(0, 3):
		var y := k * S + (0.15 if k == 0 else 0.0)
		b.m.part(&"stone")
		if k < 2:
			var foot: Vector2 = way[k][0]
			b.flight(Vector3(foot.x, y, foot.y), way[k][1], (k + 1) * S - y)
			b.plate((k + 1) * S, area, [HighRise.well(foot, way[k][1])], "concrete", "tile")
		else:
			b.plate((k + 1) * S, area, [], "concrete", "roofing")
		b.m.part(&"stone")
		b.outer(0, k * S, S, [], [], 6.0, "stone", "plaster_a", 1.1, 3.8)
		if k > 0:
			b.outer(1, k * S, S, [], [], 6.0, "stone", "plaster_a", 1.1, 3.8)
			b.outer(3, k * S, S, [], [], 6.0, "stone", "plaster_a", 1.1, 3.8)
		var reach := half.x - (0.3 if k == 0 else 10.0)   # open to the wings upstairs
		_arcade(b, Vector2(-reach, half.y - 0.4), Vector2(reach, half.y - 0.4), k * S, k > 0, [])
		for i in 3:
			b.lamp(Vector3(-18 + i * 18.0, (k + 1) * S - 0.42, 3.0), Color(1.0, 0.8, 0.6), 1.1, 11.0)
		if k > 0:
			_shops(b, y, -27.0, -21.0, -8.7, 1.0, 1)
			if k == 2:
				_shops(b, y, 21.6, 27.4, -8.7, 1.0, 1)
	b.m.box("stone", Vector3(0, S * 3 + 0.6, half.y - 0.2), Vector3(half.x * 2 + 0.6, 1.4, 0.6), Basis.IDENTITY, false, 0.1)
	b.m.box("stone", Vector3(0, S * 3 + 0.05, half.y + 0.1), Vector3(half.x * 2 + 1.2, 0.4, 1.0), Basis.IDENTITY, false, 0.08)
	b.finish()
	# the wings: galleries only, open to the north range on each floor
	for wing: Array in [[-1.0, wing_w, 5711], [1.0, wing_e, 5717]]:
		var s: float = wing[0]
		var hz: float = wing[1] * 0.5
		var w := HighRise.new(arena, c + Vector3(s * (half.x - 5.0), 0, half.y + hz), Vector2(5.0, hz), wing[2])
		var plan := Rect2(-5.0, -hz, 10.0, hz * 2)
		w.plate(0.15, plan, [], "concrete", "tile")
		for k in range(0, 3):
			w.m.part(&"stone")
			w.plate((k + 1) * S, plan, [], "concrete", "tile" if k < 2 else "roofing")
			var out := 1 if s > 0.0 else 3
			w.outer(out, k * S, S, [], [], 6.0, "stone", "plaster_a", 1.1, 3.8)
			w.outer(2, k * S, S, [[0.0, 5.0, 4.2]] if k == 0 else [], [], 5.0, "stone", "plaster_a", 1.1, 3.8)
			_arcade(w, Vector2(-s * 4.6, -hz + 0.3), Vector2(-s * 4.6, hz - 0.3), k * S, k > 0, [])
			w.lamp(Vector3(0, (k + 1) * S - 0.42, 0), Color(1.0, 0.8, 0.6), 1.1, 11.0)
		w.m.box("stone", Vector3(-s * 4.8, S * 3 + 0.6, 0), Vector3(0.6, 1.4, hz * 2 + 0.6), Basis.IDENTITY, false, 0.1)
		w.finish()


## A row of piers with shallow arches between them, and a balustrade if `up`.
func _arcade(b: HighRise, a: Vector2, e: Vector2, y: float, up: bool, _gaps: Array) -> void:
	var length := a.distance_to(e)
	var d := (e - a) / length
	var rot := Basis(Vector3.UP, atan2(-d.y, d.x))
	var n := maxi(roundi(length / 5.6), 1)
	var top := S - 0.4
	for i in n + 1:
		var p := a + d * length * i / n
		b.m.box("stone", Vector3(p.x, y + top * 0.5, p.y), Vector3(0.8, top, 0.8), rot, true, 0.06)
		b.m.box("stone", Vector3(p.x, y + 3.6, p.y), Vector3(1.05, 0.3, 1.05), rot, false, 0.05)
		if i == n:
			continue
		var bay := length / n
		for k in 7:   # the arch, in voussoirs
			var u := (k + 0.5) / 7.0
			var h := 3.75 + 0.85 * sin(PI * u)
			var q := p + d * bay * u
			b.m.box("stone", Vector3(q.x, y + (h + top) * 0.5, q.y), Vector3(bay / 7.0 + 0.02, top - h, 0.5), rot, false, 0.0)
	if not up:
		return
	b.m.rail(a, e, y, 1.05)
	var m := (a + e) * 0.5
	b.m.box("stone", Vector3(m.x, y + 1.0, m.y), Vector3(length, 0.16, 0.42), rot, false, 0.04)
	b.m.box("stone", Vector3(m.x, y + 0.12, m.y), Vector3(length, 0.24, 0.36), rot, false, 0.03)
	for i in int(length / 0.62):
		var q := a + d * (i + 0.5) * 0.62
		b.m.box("stone", Vector3(q.x, y + 0.56, q.y), Vector3(0.17, 0.72, 0.17), rot, false, 0.03)


# ---------------------------------------------------------------- under the street

## The metro hall: `r` (x, z) with its floor at y0 and a street on its roof.
## Open where the terrain runs in: the underpass, the station stairs, the wound.
func metro(r: Rect2, y0: float, mouths: Array) -> void:
	var c := r.get_center()
	var b := HighRise.new(arena, Vector3(c.x, y0, c.y), r.size * 0.5, 5801)
	var hx := r.size.x * 0.5
	var hz := r.size.y * 0.5
	var top := -y0 - 0.9
	b.m.box("concrete", Vector3(0, top + 0.44, 0), Vector3(hx * 2, 0.86, hz * 2), Basis.IDENTITY, true, 0.0)
	b.deck(-y0 - 0.03, Rect2(-hx, -hz, hx * 2, hz * 2))
	# tiled walls, with the mouths [side, from, to] left open
	var c4: Array = [Vector2(-hx, -hz), Vector2(hx, -hz), Vector2(hx, hz), Vector2(-hx, hz)]
	for side in 4:
		var a: Vector2 = c4[side]
		var e: Vector2 = c4[(side + 1) % 4]
		var length := a.distance_to(e)
		var d := (e - a) / length
		var inward := Vector2(-d.y, d.x)
		var rot := Basis(Vector3.UP, atan2(-d.y, d.x))
		var cuts: Array = []
		for mo: Array in mouths:
			if mo[0] == side:
				var u0: float = (Vector2(mo[1] - c.x, 0) - Vector2(a.x, 0)).dot(Vector2(d.x, 0)) if side % 2 == 0 else (mo[1] - c.y - a.y) * d.y
				var u1: float = (Vector2(mo[2] - c.x, 0) - Vector2(a.x, 0)).dot(Vector2(d.x, 0)) if side % 2 == 0 else (mo[2] - c.y - a.y) * d.y
				cuts.append([minf(u0, u1), maxf(u0, u1)])
		cuts.sort_custom(func(p: Array, q: Array) -> bool: return p[0] < q[0])
		cuts.append([length, length])
		var from := 0.0
		for g: Array in cuts:
			if g[0] - from > 0.4:
				var m: Vector2 = a + d * (from + float(g[0])) * 0.5 + inward * 0.6
				b.m.box("glaze", Vector3(m.x, top * 0.5, m.y), Vector3(g[0] - from, top, 1.4), rot, true, 0.0)
				b.m.box("livery", Vector3(m.x, 2.6, m.y) + Vector3(inward.x, 0, inward.y) * 0.72, Vector3(g[0] - from, 0.5, 0.05), rot, false, 0.0)
				b.m.box("metal_dark", Vector3(m.x, 0.2, m.y) + Vector3(inward.x, 0, inward.y) * 0.72, Vector3(g[0] - from, 0.4, 0.06), rot, false, 0.0)
			if g[1] > g[0]:
				var m: Vector2 = a + d * (float(g[0]) + float(g[1])) * 0.5
				b.m.box("glaze", Vector3(m.x, top - 0.55, m.y) + Vector3(inward.x, 0, inward.y) * 0.4, Vector3(g[1] - g[0], 1.1, 1.0), rot, true, 0.03)
			from = g[1]
	b.m.part(&"stone")
	# ribs and rows of columns down the hall
	var n := int(hx * 2 / 7.0)
	for i in n:
		var x := -hx + (i + 0.5) * hx * 2 / n
		b.m.box("concrete", Vector3(x, top - 0.3, 0), Vector3(0.7, 0.6, hz * 2), Basis.IDENTITY, false, 0.08)
		for z: float in [-3.4, 3.8]:
			if mouths.any(func(mo: Array) -> bool: return mo[0] == 0 and x + c.x > mo[1] - 1.0 and x + c.x < mo[2] + 1.0) and z < 0.0:
				continue
			b.m.box("glaze", Vector3(x, top * 0.5, z), Vector3(0.95, top, 0.95), Basis.IDENTITY, true, 0.1)
			b.m.box("livery", Vector3(x, 1.5, z), Vector3(1.0, 0.18, 1.0), Basis.IDENTITY, false, 0.0)
		if i % 2 == 0:
			b.lamp(Vector3(x + 3.0, top - 0.1, 0.2), Color(0.72, 0.92, 1.0), 1.5, 13.0, i == 2)
	for i in 5:
		_seat(b, Vector3(-hx + 9.0 + i * 11.0, 0, 5.4), 0.0)
	b.rubble(Vector3(hx - 5.0, 0, 0), 6.0, 40, 0.9)
	b.finish()
	# the tiles mirror the hall, not the sky over the city
	var probe := ReflectionProbe.new()
	probe.position = Vector3(c.x, y0 + top * 0.5, c.y)
	probe.size = Vector3(hx * 2, top + 0.4, hz * 2)
	probe.interior = true
	probe.box_projection = true
	probe.max_distance = 60.0
	probe.ambient_mode = ReflectionProbe.AMBIENT_COLOR
	probe.ambient_color = Color(0.5, 0.58, 0.62)
	probe.ambient_color_energy = 0.42
	arena.add_child(probe)
	# two trains that never left, along the south wall
	carriage(Vector3(c.x - 17.0, y0, r.end.y - 3.0), PI / 2)
	carriage(Vector3(c.x - 3.4, y0, r.end.y - 3.0), PI / 2)
	carriage(Vector3(c.x + 11.5, y0, r.end.y - 3.6), PI / 2 - 0.09, 0.07)
	_sign(Vector3(c.x - 5.0, y0 + 4.2, r.position.y + 1.42), 0.0, "MERIDIAN SQUARE", 0.8)
