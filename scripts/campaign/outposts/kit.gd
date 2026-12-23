extends "res://scripts/environment/kestrel.gd"
## Field equipment a garrison bolts on when it takes an outpost: a folding
## aerial, a work-light gantry for the beacon post, shutters for the screens
## and a service bay with a hatch that swings up. Built from the wreck's own
## plates and finish, one mesh per moving part, no colliders, no random draws.

const DUTY := Color("a9552b")
const SOOT := Color("17130f")
const BONE := Color("b9b8a4")
const LENS := Color("ffd59a")

## Lattice sections of the aerial (m) and its dish.
const LOWER := 4.9
const UPPER := 5.0
const PETALS := 8
const HUB := 0.24
const DISH := 2.25
## The service bay's opening and the hatch over it.
const BAY := Vector2(3.35, 1.72)
const ARM := 1.75
const GANTRY_Z := -0.56
## High enough that a lamp hanging from its hinge clears a bulwark.
const GANTRY := 4.95


func _box(center: Vector3, size: Vector3, col: Color, clip := 0.0) -> void:
	_plate(center - Vector3(0, 0, size.z * 0.5), size, col, clip, 0.0, true)


## A closed beam between two points of the part. `wide` is its first side.
func _beam(a: Vector3, b: Vector3, wide: float, deep: float, col: Color) -> void:
	var keep := frame
	var y := (b - a).normalized()
	var ref := Vector3.BACK if absf(y.z) < 0.9 else Vector3.RIGHT
	var x := y.cross(ref).normalized()
	frame = keep * Transform3D(Basis(x, y, x.cross(y)), (a + b) * 0.5)
	_box(Vector3.ZERO, Vector3(wide, a.distance_to(b), deep), col)
	frame = keep


func _part() -> ArrayMesh:
	var mesh := _finish()
	st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	frame = Transform3D.IDENTITY
	return mesh


# ---------------------------------------------------------------- aerial

## Stays on the roof in every state: a turntable, the winch and two cradles
## the folded sections lie in. +Y up, the sections fold toward -Z.
func aerial_foot() -> ArrayMesh:
	_box(Vector3(0, 0.03, 0.05), Vector3(1.55, 0.18, 1.5), STEEL, 0.05)
	frame = Transform3D(Basis(Vector3.RIGHT, -PI / 2), Vector3(0, 0.12, 0.05))
	_plate(Vector3.ZERO, Vector3(1.36, 1.36, 0.08), SEAL, 0.38)
	_plate(Vector3(0, 0, 0.08), Vector3(1.05, 1.05, 0.05), EDGE, 0.3)
	frame = Transform3D.IDENTITY
	for s: float in [-1, 1]:
		_box(Vector3(s * 0.33, 0.33, 0), Vector3(0.12, 0.52, 0.5), DUTY, 0.09)
		_box(Vector3(s * 0.41, 0.44, 0), Vector3(0.06, 0.2, 0.2), EDGE, 0.06)
		_box(Vector3(s * 0.62, 0.23, 0.5), Vector3(0.16, 0.24, 0.42), SEAL, 0.04)
	_box(Vector3(0, 0.3, 0.55), Vector3(0.62, 0.3, 0.32), STEEL, 0.08)
	for z: float in [-1.9, -3.7]:
		_box(Vector3(0, 0.09, z), Vector3(0.95, 0.12, 0.26), STEEL)
		for s: float in [-1, 1]:
			_box(Vector3(s * 0.33, 0.28, z), Vector3(0.08, 0.36, 0.16), DUTY)
	return _part()


## The hinged lattice section, from its hinge up.
func aerial_lower() -> ArrayMesh:
	var r := 0.2
	for x: float in [-r, r]:
		for z: float in [-r, r]:
			_beam(Vector3(x, -0.05, z), Vector3(x, LOWER, z), 0.075, 0.075, BONE)
	var bays := 6
	for k in bays + 1:
		var y := 0.12 + k * (LOWER - 0.24) / bays
		for turn in 4:
			frame = Transform3D(Basis(Vector3.UP, turn * PI / 2), Vector3.ZERO)
			_box(Vector3(0, y, r), Vector3(0.44, 0.1 if k % bays == 0 else 0.055, 0.06), DUTY if k % 2 == 0 else STEEL)
			if k < bays:
				var y1 := 0.12 + (k + 1) * (LOWER - 0.24) / bays
				var s := 1.0 if (k + turn) % 2 == 0 else -1.0
				_beam(Vector3(-r * s, y, r), Vector3(r * s, y1, r), 0.04, 0.04, STEEL)
	frame = Transform3D.IDENTITY
	_box(Vector3(0, 0.05, 0), Vector3(0.56, 0.24, 0.24), STEEL, 0.05)
	_box(Vector3(0, LOWER, 0), Vector3(0.54, 0.16, 0.54), SEAL, 0.06)
	_box(Vector3(0, LOWER - 0.42, 0.24), Vector3(0.36, 0.5, 0.12), STEEL, 0.04)
	return _part()


## The section that slides up out of it, with the yoke the dish turns in.
func aerial_upper() -> ArrayMesh:
	_beam(Vector3.ZERO, Vector3(0, UPPER, 0), 0.21, 0.21, BONE)
	for k in 6:
		var y := 0.5 + k * 0.82
		_box(Vector3(0, y, 0), Vector3(0.28, 0.1, 0.28), DUTY if k % 2 else STEEL)
	# Two pairs of stub elements on the way up. Bent or level, they show
	# which way the section points from any side.
	for y: float in [1.9, 3.1]:
		_box(Vector3(0, y, 0.13), Vector3(2.1 - 0.34 * (y - 1.9), 0.095, 0.095), EDGE)
		for s: float in [-1, 1]:
			_box(Vector3(s * (1.05 - 0.17 * (y - 1.9)), y, 0.13), Vector3(0.1, 0.62, 0.1), BONE)
	_box(Vector3(0, UPPER, 0), Vector3(0.4, 0.26, 0.34), SEAL, 0.06)
	for s: float in [-1, 1]:
		_box(Vector3(s * 0.25, UPPER + 0.27, 0), Vector3(0.09, 0.56, 0.22), DUTY, 0.04)
	return _part()


## Light tubes up the four sides of a section, `r` off its middle: at night
## they draw the mast, straight or broken.
func mast_tubes(spans: Array, r: float) -> ArrayMesh:
	for span: Vector2 in spans:
		for turn in 4:
			frame = Transform3D(Basis(Vector3.UP, turn * PI / 2), Vector3.ZERO)
			_plate(Vector3(0, (span.x + span.y) * 0.5, r), Vector3(0.1, span.y - span.x, 0.03), LENS, 0.0, 0.0, true)
	return _part()


## The dish's hub, back plate and feed horn. +Z is where it looks.
func dish_hub() -> ArrayMesh:
	_plate(Vector3(0, 0, -0.26), Vector3(0.62, 0.62, 0.24), STEEL, 0.17, 0.0, true)
	_plate(Vector3(0, 0, -0.02), Vector3(0.5, 0.5, 0.07), EDGE, 0.14)
	for k in 3:
		var a := TAU * k / 3.0 + 0.4
		_beam(Vector3(cos(a), sin(a), 0) * 0.2, Vector3(cos(a) * 0.07, sin(a) * 0.07, 1.32), 0.035, 0.035, STEEL)
	_plate(Vector3(0, 0, 1.23), Vector3(0.3, 0.3, 0.26), DUTY, 0.08, 0.0, true)
	return _part()


## One leaf of the dish. Its hinge is the origin, +Y runs outward along the
## bowl and +Z faces the way the dish looks. Closed on both sides.
func dish_petal() -> ArrayMesh:
	var steps := 5
	var reach := DISH - HUB
	for face: float in [1, -1]:
		for j in steps:
			var quad := []
			for t: float in [float(j) / steps, float(j + 1) / steps]:
				var r := HUB + reach * t
				# 5 cm short of its neighbours, so the leaves read as leaves
				var w := r * tan(PI / PETALS) - 0.03
				var p := Vector3(0, reach * t, 0.56 * t * t + 0.02 * face)
				quad.append([p - Vector3(w, 0, 0), p + Vector3(w, 0, 0)])
			var a: Vector3 = quad[0][0]
			var b: Vector3 = quad[0][1]
			var c: Vector3 = quad[1][1]
			var d: Vector3 = quad[1][0]
			var n := (d - a).cross(b - a).normalized() * -face
			st.set_color(BONE if j < steps - 1 else DUTY)
			st.set_normal(n)
			for v: Vector3 in ([a, d, b, b, d, c] if face > 0 else [a, b, d, b, c, d]):
				st.add_vertex(v)
	# rim and spine on the back, which is the side the ground sees
	var tip := Vector3(0, reach, 0.54)
	_beam(Vector3(0, 0, -0.05), Vector3(0, reach * 0.55, 0.12), 0.05, 0.05, STEEL)
	_beam(Vector3(0, reach * 0.55, 0.12), tip, 0.05, 0.05, STEEL)
	var rim := DISH * tan(PI / PETALS) - 0.03
	_beam(tip - Vector3(rim, 0, 0), tip + Vector3(rim, 0, 0), 0.06, 0.06, SEAL)
	return _part()


# ---------------------------------------------------------------- gantry

## Clamped to the north face of the 0.6 m beacon post.
func gantry_post() -> ArrayMesh:
	_box(Vector3(0, GANTRY * 0.5, GANTRY_Z), Vector3(0.15, GANTRY, 0.13), STEEL, 0.03)
	for y: float in [0.55, 1.05, 2.3]:
		_box(Vector3(0, y, GANTRY_Z + 0.14), Vector3(0.36, 0.13, 0.32), DUTY, 0.03)
		for s: float in [-1, 1]:
			_box(Vector3(s * 0.33, y, -0.1), Vector3(0.05, 0.11, 0.62), STEEL)
	_box(Vector3(0, GANTRY, GANTRY_Z), Vector3(0.5, 0.26, 0.24), SEAL, 0.06)
	_box(Vector3(0, GANTRY, GANTRY_Z + 0.13), Vector3(0.3, 0.12, 0.03), DUTY, 0.03)
	return _part()


## One folding arm, along +X from its hinge, lamp head at the end tipped to
## the ground under and beyond it.
func gantry_arm() -> ArrayMesh:
	_beam(Vector3(0, 0, 0), Vector3(ARM, 0.12, 0), 0.1, 0.12, BONE)
	_beam(Vector3(0.12, -0.2, 0), Vector3(ARM * 0.62, 0.05, 0), 0.05, 0.05, STEEL)
	_box(Vector3(0.05, 0, 0), Vector3(0.22, 0.28, 0.2), DUTY, 0.06)
	frame = _lamp_pose()
	_plate(Vector3(0, 0, -0.17), Vector3(0.74, 0.44, 0.2), SEAL, 0.07, 0.0, true)
	_plate(Vector3(0, 0.23, -0.12), Vector3(0.8, 0.045, 0.34), DUTY, 0.0, 0.0, true)
	for s: float in [-1, 1]:
		_plate(Vector3(s * 0.38, 0, -0.12), Vector3(0.045, 0.44, 0.27), DUTY, 0.0, 0.0, true)
	for i in 4:
		_plate(Vector3(-0.24 + i * 0.16, 0, -0.27), Vector3(0.05, 0.38, 0.1), STEEL, 0.0, 0.0, true)
	return _part()


## The lamp's face in the arm's space: +Z shines out and down.
static func _lamp_pose() -> Transform3D:
	var out := Vector3(0.5, -1.0, 0.1).normalized()
	var side := Vector3.BACK.cross(out).normalized() * -1.0
	var b := Basis(Vector3.UP.cross(out).normalized(), Vector3.ZERO, out)
	b.y = out.cross(b.x)
	side = b.x
	return Transform3D(Basis(side, b.y, out), Vector3(ARM + 0.08, 0.02, 0))


## Its lens, a mesh of its own so it can go out.
func gantry_lens() -> ArrayMesh:
	frame = _lamp_pose()
	for s: float in [-1, 1]:
		_plate(Vector3(s * 0.17, 0, 0.03), Vector3(0.3, 0.34, 0.012), LENS, 0.05)
	return _part()


# ---------------------------------------------------------------- shutters

## A roller shutter over one face of a post, 1 m wide and long, hung from its
## top edge. Rolled up it's a lip along that edge.
func shutter() -> ArrayMesh:
	_plate(Vector3(0, -0.5, 0.05), Vector3(1.0, 1.0, 0.025), SEAL, 0.0, 0.0, true)
	for i in 7:
		_plate(Vector3(0, -0.075 - i * 0.137, 0.075), Vector3(0.96, 0.112, 0.022), STEEL if i % 3 else HIDE)
	_plate(Vector3(0, -0.965, 0.075), Vector3(1.0, 0.07, 0.034), SAFETY)
	return _part()


# ---------------------------------------------------------------- service bay

## The bay's frame and the stores in it, over the wreck's roll door. Origin
## at the middle of the opening, +Z out of the door.
func bay() -> ArrayMesh:
	var w := BAY.x
	var h := BAY.y
	_plate(Vector3(0, 0, -0.05), Vector3(w, h, 0.07), SOOT)
	for s: float in [-1, 1]:
		_box(Vector3(s * (w * 0.5 + 0.09), 0, 0.09), Vector3(0.18, h + 0.36, 0.3), DUTY, 0.05)
		_plate(Vector3(s * (w * 0.5 + 0.09), 0, 0.24), Vector3(0.09, h * 0.86, 0.012), STEEL)
		_box(Vector3(0, s * (h * 0.5 + 0.09), 0.09), Vector3(w, 0.18, 0.3), DUTY if s > 0 else STEEL, 0.03)
	# bench along the bottom, one shelf, three uprights
	_box(Vector3(0, -h * 0.5 + 0.02, 0.13), Vector3(w, 0.07, 0.3), EDGE)
	_box(Vector3(0, 0.1, 0.11), Vector3(w, 0.05, 0.26), STEEL)
	for x: float in [-0.56, 0.56]:
		_box(Vector3(x, 0, 0.1), Vector3(0.06, h, 0.24), STEEL)
	# stores: tins below, cells and a kit above, tools hung on the right
	for i in 3:
		_box(Vector3(-1.38 + i * 0.32, -h * 0.5 + 0.22, 0.12), Vector3(0.27, 0.34, 0.22), HIDE if i != 1 else SAFETY, 0.03)
		_plate(Vector3(-1.38 + i * 0.32, -h * 0.5 + 0.27, 0.23), Vector3(0.16, 0.09, 0.01), IVORY)
	for i in 4:
		_box(Vector3(-1.44 + i * 0.24, 0.34, 0.13), Vector3(0.17, 0.4, 0.2), IVORY if i % 2 else STEEL, 0.04)
	_box(Vector3(0, -h * 0.5 + 0.3, 0.12), Vector3(0.82, 0.48, 0.22), IVORY, 0.06)
	_plate(Vector3(0, -h * 0.5 + 0.3, 0.23), Vector3(0.32, 0.1, 0.014), RESCUE)
	_plate(Vector3(0, -h * 0.5 + 0.3, 0.23), Vector3(0.1, 0.32, 0.015), RESCUE)
	for i in 3:
		_box(Vector3(-0.3 + i * 0.3, 0.33, 0.12), Vector3(0.22, 0.36, 0.2), HIDE, 0.05)
	for i in 4:
		_box(Vector3(0.78 + i * 0.22, 0.42, 0.08), Vector3(0.06, 0.52 - 0.07 * (i % 2), 0.05), EDGE)
		_box(Vector3(0.78 + i * 0.22, 0.2, 0.08), Vector3(0.13, 0.13, 0.07), DUTY)
	_box(Vector3(1.1, -h * 0.5 + 0.27, 0.12), Vector3(0.86, 0.42, 0.22), SEAL, 0.05)
	for i in 3:
		_plate(Vector3(0.84 + i * 0.26, -h * 0.5 + 0.27, 0.23), Vector3(0.18, 0.26, 0.012), STEEL, 0.04)
	return _part()


## The strips that light the shelves (their own mesh: they go out).
func bay_strips() -> ArrayMesh:
	var w := BAY.x
	var h := BAY.y
	_plate(Vector3(0, h * 0.5 - 0.05, 0.2), Vector3(w - 0.3, 0.055, 0.03), LENS)
	_plate(Vector3(0, 0.05, 0.21), Vector3(w - 0.3, 0.035, 0.025), LENS)
	# the backs of the shelves catch it
	for x: float in [-1.12, 0, 1.12]:
		_plate(Vector3(x, 0.6, 0.022), Vector3(0.94, 0.3, 0.004), LENS)
	return _part()


## The hatch hangs from the top of the bay (origin on the hinge, -Y down,
## +Z out of the door) and swings up to make a canopy. `burnt`: the blast
## took a corner and folded the lower half.
func hatch(burnt: bool) -> ArrayMesh:
	var w := BAY.x + 0.3
	var h := BAY.y + 0.2
	var paint := HIDE if not burnt else SOOT
	var skin := func(y0: float, y1: float, x0: float, x1: float) -> void:
		var c := Vector3((x0 + x1) * 0.5, -(y0 + y1) * 0.5, 0)
		var s := Vector2(x1 - x0, y1 - y0)
		_plate(c, Vector3(s.x, s.y, 0.07), paint, 0.05, 0.0, true)
		_plate(c + Vector3(0, 0, 0.07), Vector3(s.x - 0.12, s.y - 0.1, 0.022), paint, 0.05)
		# ribs underneath: this side becomes the ceiling
		var keep := frame
		frame = frame * Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)
		_plate(Vector3(-c.x, c.y, 0), Vector3(s.x - 0.1, s.y - 0.08, 0.02), SOOT if burnt else IVORY, 0.04)
		frame = keep
	_box(Vector3(0, 0, 0.03), Vector3(w, 0.13, 0.15), STEEL, 0.03)
	if not burnt:
		skin.call(0.05, h, -w * 0.5, w * 0.5)
		_plate(Vector3(0, -h * 0.42, 0.092), Vector3(w - 0.14, 0.42, 0.012), DUTY)
		_plate(Vector3(0, -h * 0.42 + 0.27, 0.092), Vector3(w - 0.14, 0.05, 0.012), IVORY)
		for i in 5:
			_plate(Vector3(0, -h * 0.42 - 0.34 - i * 0.09, 0.092), Vector3(w - 0.5, 0.045, 0.016), STEEL)
		_plate(Vector3(0, -h + 0.16, 0.092), Vector3(w - 0.2, 0.16, 0.012), IVORY)
		for i in 11:
			_plate(Vector3((i - 5) * 0.31, -h + 0.16, 0.104), Vector3(0.12, 0.16, 0.006), SEAL, 0.0, -0.5)
		for x: float in [-1.15, 0, 1.15]:
			_box(Vector3(x, -h * 0.5, -0.05), Vector3(0.09, h - 0.15, 0.07), STEEL)
		for s: float in [-1, 1]:
			_plate(Vector3(s * (w * 0.5 - 0.03), -h * 0.5, -0.12), Vector3(0.05, h, 0.22), STEEL, 0.0, 0.0, true)
		return _part()
	skin.call(0.05, h * 0.52, -w * 0.5, w * 0.5)
	for x: float in [-1.15, 0]:
		_box(Vector3(x, -h * 0.26, -0.05), Vector3(0.09, h * 0.5, 0.07), STEEL)
	# the torn half: folded inward along the middle, a third of it gone
	frame = Transform3D(Basis.from_euler(Vector3(1.05, 0, 0.06)), Vector3(0, -h * 0.52, 0.02))
	skin.call(0.02, h * 0.46, -w * 0.5, w * 0.16)
	for i in 4:
		_beam(Vector3(w * 0.16 + i * 0.11, -0.03, 0.03), Vector3(w * 0.18 + i * 0.13, -0.36 + 0.07 * i, 0.06), 0.09, 0.03, STEEL)
	return _part()


## Strips under the canopy.
func hatch_strips() -> ArrayMesh:
	var h := BAY.y + 0.2
	frame = Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)
	for x: float in [-0.58, 0.58]:
		_plate(Vector3(x, -h * 0.62, 0.05), Vector3(0.78, 0.1, 0.02), LENS, 0.03)
	return _part()
