extends "res://scripts/environment/weathered_kit.gd"
## The Basin pumping station, built up a canyon wall: a pump hall open to the
## floor, a first deck over it, a second level with the cliff path and joined
## to it by a gantry, a roof with the water tank, and a headframe over the lot.
## Ramps climb from each floor to the next, wide enough for a bulwark. Built
## facing -z with its back to the rock.

const RUST := Color("8a5230")
const PIPE := Color("5f7a74")
const DECK_T := 0.4
## Floors over the ground.
const L1 := 5.0
const L2 := 9.5
const L3 := 13.9

var arena: Node
## The building's own space: x along the wall, z out of it (0 at the back).
var at := Vector3.ZERO


func _init(on: Node = null) -> void:
	super()
	arena = on


## `back`: the ground at the middle of the building's back wall. `path`: how far
## behind that the cliff path starts, for the gantry.
func build(back: Vector3, path: float) -> void:
	at = back
	var m: Dictionary = arena.mats
	var concrete: Material = m.concrete
	var steel: Material = Shaders.deck_material(true)
	# ---- the hall: back wall, one side wall, columns
	_wall(Vector3(0, L2 * 0.5, -0.2), Vector3(36.0, L2, 0.6), concrete)
	_wall(Vector3(17.6, L1 * 0.5, -4.2), Vector3(0.6, L1, 7.6), concrete)
	for x in [-17.0, -9.0, -1.0, 7.0, 15.5]:
		_column(Vector3(x, 0, -12.6), L1 - DECK_T, concrete)
	for x in [-9.0, 7.0]:
		_column(Vector3(x, 0, -6.4), L1 - DECK_T, concrete)
	# ---- the first deck
	_deck(-18.0, 18.0, -13.4, -0.2, L1, concrete)
	for x in [-13.0, -4.0, 5.0, 14.0]:
		_column(Vector3(x, L1, -8.3), L2 - L1 - DECK_T, m.metal_dark, 0.36)
	# ---- the second, level with the cliff path
	_deck(-14.0, 14.0, -9.0, -0.2, L2, steel)
	_deck(-7.5, -0.5, -13.4, -9.0, L2, steel)
	for x in [-7.2, -0.8]:
		_column(Vector3(x, L1, -13.1), L2 - L1 - DECK_T, m.metal_dark, 0.3)
	_deck(-6.0, 2.0, -0.4, path, L2 + 0.03, steel)
	# ---- the roof and the tank on it
	_deck(1.0, 14.0, -9.0, -0.2, L3, steel)
	for x in [1.5, 13.5]:
		_column(Vector3(x, L2, -8.7), L3 - L2 - DECK_T, m.metal_dark, 0.3)
	_wall(Vector3(7.5, (L2 + L3) * 0.5, -0.4), Vector3(13.0, L3 - L2, 0.3), m.metal_dark)
	for s: float in [0.0, PI]:
		frame = Transform3D(Basis(Vector3.UP, s), at + Vector3(7.5, L2, -0.4))
		for i in 13:
			_plate(Vector3(i - 6.0, 2.1, 0.15), Vector3(0.94, 4.0, 0.03), PIPE if i % 4 else RUST, 0.03)
			_plate(Vector3(i - 6.0, 2.1, 0.18), Vector3(0.16, 3.8, 0.05), STEEL)
	# ---- the ways up
	_climb(Vector3(-33.0, 0, -6.6), Vector3.RIGHT, 15.0, L1, 4.2)
	_climb(Vector3(12.5, L1, -11.3), Vector3.LEFT, 13.0, L2 - L1, 4.0)
	_climb(Vector3(-12.0, L2, -2.0), Vector3.RIGHT, 13.0, L3 - L2, 3.4)
	# ---- shoulder walls along the drops: cover, and a way to jump off between
	_guard(Vector3(-18, L1, -13.2), Vector3(-10.5, L1, -13.2))
	_guard(Vector3(-0.2, L1, -13.2), Vector3(5.0, L1, -13.2))
	_guard(Vector3(-17.8, L1, -13.2), Vector3(-17.8, L1, -9.2))
	_guard(Vector3(17.8, L1, -13.2), Vector3(17.8, L1, -0.4))
	_guard(Vector3(-14, L2, -8.8), Vector3(-7.7, L2, -8.8))
	_guard(Vector3(-0.3, L2, -8.8), Vector3(6.0, L2, -8.8))
	_guard(Vector3(9.0, L2, -8.8), Vector3(14, L2, -8.8))
	_guard(Vector3(-7.5, L2, -13.2), Vector3(-0.5, L2, -13.2))
	_guard(Vector3(13.8, L2, -8.8), Vector3(13.8, L2, -0.4))
	_guard(Vector3(-13.8, L2, -8.8), Vector3(-13.8, L2, -4.6))
	_guard(Vector3(1.0, L3, -8.8), Vector3(14.0, L3, -8.8))
	_guard(Vector3(13.8, L3, -8.8), Vector3(13.8, L3, -0.4))
	_guard(Vector3(1.2, L3, -8.8), Vector3(1.2, L3, -4.4))
	_guard(Vector3(-6.0, L2, 0.2), Vector3(-6.0, L2, path - 1.2))
	_guard(Vector3(2.0, L2, 0.2), Vector3(2.0, L2, path - 1.2))
	_machines()
	_headframe(Vector3(-11.0, L2, -6.4))
	_fascia()
	# lamps under each floor
	for p in [Vector3(-13, L1 - 0.6, -7), Vector3(-1, L1 - 0.6, -7), Vector3(11, L1 - 0.6, -7)]:
		arena._light(at + p, Color(1.0, 0.8, 0.52), 1.7, 11.0, p.x == -1.0)
	for p in [Vector3(-9, L2 - 0.6, -4), Vector3(9, L2 - 0.6, -4)]:
		arena._light(at + p, Color(1.0, 0.76, 0.46), 1.2, 9.0)
	arena._light(at + Vector3(7.5, L3 - 0.6, -4), Color(1.0, 0.76, 0.46), 1.0, 8.0)
	_mount(arena.deco, "Pumpworks")
	arena._occupy(Vector2(at.x, at.z - 7.0), Vector2(20, 9))
	arena._occupy(Vector2(at.x - 26.0, at.z - 6.6), Vector2(9, 4))


func _mount(parent: Node, title: String) -> void:
	var trim := MeshInstance3D.new()
	trim.mesh = _finish()
	trim.name = title
	parent.add_child(trim)


func _wall(p: Vector3, size: Vector3, mat: Material) -> void:
	arena._box(size, at + p, mat)


func _column(foot: Vector3, h: float, mat: Material, w := 0.6) -> void:
	arena._box(Vector3(w, h, w), at + foot + Vector3.UP * h * 0.5, mat)
	# base plate, collar and head
	for side in 4:
		var turn := Basis(Vector3.UP, side * PI / 2)
		frame = Transform3D(turn, at + foot + turn.z * w * 0.5)
		_plate(Vector3(0, 0.12, 0), Vector3(w + 0.3, 0.24, 0.13), STEEL)
		_plate(Vector3(0, 0.55, 0), Vector3(w + 0.02, 0.36, 0.02), SAFETY)
		_plate(Vector3(0, h - 0.16, 0), Vector3(w + 0.36, 0.32, 0.16), RUST)


## A floor between those edges, its walking surface at `y`, with an I-beam
## edge and joists below.
func _deck(x0: float, x1: float, z0: float, z1: float, y: float, mat: Material) -> void:
	var size := Vector3(x1 - x0, DECK_T, z1 - z0)
	var mid := at + Vector3((x0 + x1) * 0.5, y - DECK_T * 0.5, (z0 + z1) * 0.5)
	arena._deck(mid + Vector3.UP * DECK_T * 0.5, Vector2(size.x, size.z))
	arena._box(size, mid, mat)
	for side in 4:
		var turn := Basis(Vector3.UP, side * PI / 2)
		var w := size.x if side % 2 == 0 else size.z
		var d := size.z if side % 2 == 0 else size.x
		frame = Transform3D(turn, mid + turn.z * d * 0.5)
		_plate(Vector3(0, -0.06, 0), Vector3(w + 0.1, 0.5, 0.05), RUST)
		_plate(Vector3(0, 0.15, 0.05), Vector3(w + 0.16, 0.1, 0.09), STEEL)
		_plate(Vector3(0, -0.28, 0.05), Vector3(w + 0.16, 0.08, 0.09), STEEL)
		for i in int(w / 1.6):
			_plate(Vector3(-w * 0.5 + 0.8 + i * 1.6, -0.06, 0.05), Vector3(0.09, 0.36, 0.05), STEEL)
	# joists
	for i in int(size.x / 2.2):
		frame = Transform3D(Basis(Vector3.UP, PI / 2), mid + Vector3(-size.x * 0.5 + 1.1 + i * 2.2, -DECK_T * 0.5 - 0.09, 0))
		_plate(Vector3.ZERO, Vector3(size.z - 0.1, 0.18, 0.1), STEEL, 0.0, 0.0, true)


## A ramp up from `foot` with treads, side beams and shin-high kerbs.
func _climb(foot: Vector3, dir: Vector3, run: float, rise: float, wide: float) -> void:
	var from := at + foot
	arena._ramp(from, dir, run, rise, wide, Shaders.deck_material(true))
	var slope := (dir * run + Vector3.UP * rise)
	var long := slope.length()
	var along := slope.normalized()
	var side := along.cross(Vector3.UP).normalized()
	var up := side.cross(along)
	frame = Transform3D(Basis(side, along, up), from)
	for i in int(long / 0.55):
		_plate(Vector3(0, 0.3 + i * 0.55, 0), Vector3(wide - 0.5, 0.07, 0.025), STEEL)
	for s: float in [-1.0, 1.0]:
		_plate(Vector3(s * (wide * 0.5 - 0.09), long * 0.5, -0.42), Vector3(0.2, long, 0.58), RUST, 0.0, 0.0, true)
		# solid, so nobody (nor the navmesh) steps on from the side
		var kerb: Node3D = arena._box(Vector3(0.16, 0.5, long), from + slope * 0.5 + side * s * (wide * 0.5 - 0.08) + up * 0.2, arena.mats.metal_dark)
		kerb.basis = Basis(side, up, -along)
		_plate(Vector3(s * (wide * 0.5 - 0.08), long * 0.5, 0.45), Vector3(0.14, long, 0.02), SAFETY)
	# legs under the upper half
	if foot.y == 0.0:
		for t: float in [0.45, 0.75]:
			var p := from + dir * run * t
			var h := rise * t - 0.4
			for s: float in [-1.0, 1.0]:
				arena._box(Vector3(0.28, h, 0.28), p + side * s * (wide * 0.5 - 0.3) + Vector3.UP * h * 0.5, arena.mats.metal_dark)


## A 1 m steel breastwork from `a` to `b`: solid panels under a pipe rail.
func _guard(a: Vector3, b: Vector3) -> void:
	var run := b - a
	var long := run.length()
	var yaw := atan2(-run.z, run.x)
	arena._box(Vector3(long, 0.98, 0.12), at + (a + b) * 0.5 + Vector3.UP * 0.5, arena.mats.metal_dark, Vector3(0, yaw, 0))
	for s: float in [0.0, PI]:
		frame = Transform3D(Basis(Vector3.UP, yaw + s), at + (a + b) * 0.5)
		var bays := maxi(int(long / 1.5), 1)
		var w := long / bays
		for i in bays:
			var x := (i - (bays - 1) * 0.5) * w
			_plate(Vector3(x, 0.5, 0.06), Vector3(w - 0.1, 0.8, 0.03), PIPE if i % 3 else RUST, 0.08)
			_plate(Vector3(x, 0.3, 0.09), Vector3(w - 0.3, 0.05, 0.02), STEEL)
			_plate(Vector3(x, 0.7, 0.09), Vector3(w - 0.3, 0.05, 0.02), STEEL)
			_plate(Vector3(x - w * 0.5, 0.55, 0.06), Vector3(0.1, 1.1, 0.07), STEEL)
		_plate(Vector3(0, 1.06, -0.06), Vector3(long + 0.06, 0.09, 0.14), SAFETY)


func _machines() -> void:
	var m: Dictionary = arena.mats
	# three pumps along the back of the hall, their risers up through the decks
	for x: float in [-13.0, -1.0, 11.0]:
		var p := at + Vector3(x, 0, -2.6)
		arena._cyl(1.25, 2.2, p + Vector3.UP * 1.1, m.olive)
		arena._cyl(0.8, 0.7, p + Vector3.UP * 2.5, m.metal_dark, false)
		arena._box(Vector3(3.4, 0.35, 3.2), p + Vector3.UP * 0.17, m.concrete)
		for i in 10:
			var turn := Basis(Vector3.UP, i * TAU / 10)
			frame = Transform3D(turn, p + turn.z * 1.2)
			_plate(Vector3(0, 1.1, 0), Vector3(0.18, 1.7, 0.14), PIPE)
			_plate(Vector3(0, 0.55, 0.02), Vector3(0.8, 0.12, 0.13), STEEL)
			_plate(Vector3(0, 1.75, 0.02), Vector3(0.8, 0.12, 0.13), STEEL)
		arena._cyl(0.34, 7.6, p + Vector3(0, 3.8, 1.75), m.olive, false)
		arena._deco_mesh(arena.m_sph, m.olive, p + Vector3(0, 7.6, 1.75), Vector3.ONE * 0.42)
		arena._cyl(0.34, 5.0, p + Vector3(0, 7.6, 4.2), m.olive, false, Vector3(PI / 2, 0, 0))
		for y in 4:
			arena._cyl(0.46, 0.22, p + Vector3(0, 1.0 + y * 1.9, 1.75), m.metal_dark, false)
		# header into the hall
		arena._cyl(0.3, 2.4, p + Vector3(1.9, 1.0, 0.3), m.metal, false, Vector3(0, 0, PI / 2))
	# the main along the hall's ceiling and away down the canyon
	arena._cyl(0.42, 35.0, at + Vector3(0, L1 - 1.0, -0.95), m.metal, false, Vector3(0, 0, PI / 2))
	for i in 8:
		arena._cyl(0.55, 0.24, at + Vector3(-16 + i * 4.6, L1 - 1.0, -0.95), m.metal_dark, false, Vector3(0, 0, PI / 2))
	# valve bank and lockers on the first deck
	for i in 4:
		_locker(at + Vector3(-15.0 + i * 1.0, L1 + 0.0, -1.0), 0, PIPE, Vector3(0.9, 1.9, 0.7))
	arena._box(Vector3(4.0, 1.9, 0.7), at + Vector3(-13.5, L1 + 0.95, -1.0), m.metal_dark)
	arena._crate_stacks([at + Vector3(3.5, L1, -2.2), at + Vector3(15.6, L1, -3.0)], false, false)
	arena._box(Vector3(2.6, 1.1, 1.0), at + Vector3(10.0, L1 + 0.55, -5.4), m.metal_dark)
	_locker(at + Vector3(10.0, L1, -5.4), 0, RUST)
	# spare pipe racked on the second
	for i in 5:
		arena._cyl(0.22, 6.0, at + Vector3(8.5, L2 + 0.24 + 0.38 * int(i > 2), -1.3 - 0.46 * (i % 3) - 0.23 * int(i > 2)), m.metal, i < 3, Vector3(0, 0, PI / 2))
	arena._box(Vector3(1.3, 1.3, 1.3), at + Vector3(11.8, L2 + 0.65, -6.4), m.crate, Vector3(0, 0.3, 0))
	# the tank on the roof: riveted, on a ring, with a ladder and a lid
	var t := at + Vector3(10.4, L3, -4.4)
	arena._cyl(2.5, 4.2, t + Vector3.UP * 2.5, m.olive)
	arena._cyl(2.7, 0.4, t + Vector3.UP * 0.2, m.concrete, false)
	arena._cyl(2.62, 0.3, t + Vector3.UP * 4.6, m.metal_dark, false)
	arena._deco_mesh(arena.m_cone, m.metal_dark, t + Vector3.UP * 5.25, Vector3(2.6, 1.0, 2.6))
	for ring in 4:
		for i in 20:
			var turn := Basis(Vector3.UP, i * TAU / 20)
			frame = Transform3D(turn, t + turn.z * 2.47)
			if ring == 0:
				_plate(Vector3(0, 2.5, 0), Vector3(0.79, 4.1, 0.03), PIPE if i % 7 else RUST)
			_plate(Vector3(0, 0.8 + ring * 1.15, 0), Vector3(0.82, 0.13, 0.07), RUST)
			if ring == 0:
				_plate(Vector3(0, 2.5, 0), Vector3(0.09, 3.9, 0.05), STEEL)
	frame = Transform3D(Basis(Vector3.UP, PI), t + Vector3(0, 0, -2.55))
	for i in 12:
		_plate(Vector3(0, 0.4 + i * 0.36, 0.1), Vector3(0.5, 0.05, 0.05), SAFETY)
	for s: float in [-0.27, 0.27]:
		_plate(Vector3(s, 2.4, 0.08), Vector3(0.05, 4.6, 0.08), SAFETY)


## The winding tower: four raked legs, bracing, and the wheel at the top, seen
## from most of the canyon.
func _headframe(foot: Vector3) -> void:
	var m: Dictionary = arena.mats
	var base := at + foot
	var top := base + Vector3(0, 15.5, 0)
	var feet := [Vector3(-2.2, 0, -1.9), Vector3(2.2, 0, -1.9), Vector3(2.2, 0, 3.2), Vector3(-2.2, 0, 3.2)]
	for i in 4:
		var f: Vector3 = feet[i]
		var g: Vector3 = feet[(i + 1) % 4]
		arena._rod(base + f, top + f * 0.28, 0.17, m.metal_dark)
		arena._box(Vector3(0.7, 0.5, 0.7), base + f + Vector3.UP * 0.25, m.concrete)
		for k in 5:
			var a := k / 5.0
			var b := (k + 1) / 5.0
			var fa := base + f * (1.0 - 0.72 * a) + Vector3.UP * 15.5 * a
			var gb := base + g * (1.0 - 0.72 * b) + Vector3.UP * 15.5 * b
			var fb := base + f * (1.0 - 0.72 * b) + Vector3.UP * 15.5 * b
			var ga := base + g * (1.0 - 0.72 * a) + Vector3.UP * 15.5 * a
			# nobody walks into a brace: the lowest cross starts over their heads
			if k > 0:
				arena._rod(fa, gb, 0.06, m.metal_dark)
				arena._rod(ga, fb, 0.06, m.metal_dark)
			arena._rod(fb, gb, 0.09, m.metal)
	arena._box(Vector3(3.2, 0.3, 3.4), top + Vector3(0, 0, 0.2), m.metal_dark)
	var hub := top + Vector3(0, 2.6, 0.2)
	for i in 20:
		var a := i * TAU / 20
		var b := (i + 1) * TAU / 20
		arena._rod(hub + Vector3(cos(a), sin(a), 0) * 2.3, hub + Vector3(cos(b), sin(b), 0) * 2.3, 0.15, m.metal_dark)
		if i % 4 == 0:
			arena._rod(hub, hub + Vector3(cos(a), sin(a), 0) * 2.3, 0.07, m.metal_dark)
	arena._rod(hub - Vector3(0, 0, 0.9), hub + Vector3(0, 0, 0.9), 0.16, m.metal_dark)
	# the cable, down the shaft between the legs to the pump hall
	arena._rod(hub + Vector3(-2.3, 0, 0), base + Vector3(-1.2, 0, 0), 0.035, m.metal_dark)
	arena._deco_mesh(arena.m_sph, m.beacon, top + Vector3(0, 5.2, 0.2), Vector3.ONE * 0.2, Vector3.ZERO, null, false)


## Name boards on the front edges.
func _fascia() -> void:
	frame = Transform3D(Basis(Vector3.UP, PI), at + Vector3(9.5, L1 - 0.1, -13.5))
	_plate(Vector3(0, 0, 0.04), Vector3(7.6, 1.15, 0.1), SEAL, 0.12)
	_plate(Vector3(0, 0, 0.14), Vector3(7.3, 0.9, 0.03), RUST, 0.09)
	_stencil(arena.deco, Vector3(0, 0, 0.18), "BASIN   /   PUMPS", 0.62)
	frame = Transform3D(Basis(Vector3.UP, PI), at + Vector3(7.5, L3 - 0.2, -9.1))
	_plate(Vector3(0, 0, 0.04), Vector3(3.2, 1.2, 0.1), SEAL, 0.12)
	_stencil(arena.deco, Vector3(0, 0, 0.15), "P 2", 0.8)
