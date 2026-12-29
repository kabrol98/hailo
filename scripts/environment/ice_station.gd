extends RefCounted
## The Frost Array's station at the valley's head (campaign/zones/frost.gd):
## three storeys and a roof round an open shaft, for fighting across and
## between. In the frame's own metres (+z faces down the valley):
##
##   ground   garage doors all round, the holdout's beacon at the shaft's foot
##   first    laboratories; a balcony over the front door, a ramp up the back
##            wall outside, the north-west corner blown away
##   top      the command deck behind the big front window, stepped back on the
##            west side to leave a terrace
##   roof     the radome over the shaft, shattered: from the beacon you look
##            straight up through it
##
## Two stairwells (ramps 4.4 m wide, for the bulwark) stack in the east and west
## bays; only the east one goes on to the roof. Everything enemies walk on is
## registered with arena._deck(), at the heights the zone's FLOORS give.

const FarLights = preload("res://scripts/environment/far_lights.gd")
const Masonry = preload("res://scripts/environment/masonry.gd")
const PolarKit = preload("res://scripts/environment/polar_kit.gd")
const Shaders = preload("res://scripts/shaders.gd")

const HX := 18.0
const HZ := 14.0
const RISE := 5.2
const SLAB := 0.4
const F := [0.15, 5.35, 10.55, 15.75]
const SHAFT := Vector2(5.0, 4.0)
## Stairwells: x of the ramp's middle, its half width, and the wells' ends.
const WELL_X := 15.3
const WELL_W := 2.35
const WELL_Z := 5.2
## The west half of the top storey stops here, short of the front wall.
const STEP_X := 2.0
const STEP_Z := 9.0

var arena: Node
var m: Masonry
var at: Vector3
var rng := RandomNumberGenerator.new()


func build(a: Node, where: Vector3) -> void:
	arena = a
	at = where
	rng.seed = 4417
	_mats()
	m = Masonry.new(a, Transform3D(Basis.IDENTITY, where), &"stone")
	m.dado = "dado"
	m.frame_mat = "steel"
	_floors()
	m.part()
	_ground_walls()
	m.part()
	_first_walls()
	m.part()
	_top_walls()
	m.part()
	_ramps()
	m.part()
	_rails()
	_tower()
	m.part()
	_fittings()
	_outside()
	m.finish()
	_radome()
	_lights()
	_ruin()
	_stock()


func _mats() -> void:
	var mats: Dictionary = arena.mats
	# indoors nothing lies on the floors but what the drifts bring (_ruin())
	if Shaders.use_hd:
		mats["floor0"] = Shaders.hd_structure_material("concrete_pavement", 0.3, Color(0.62, 0.65, 0.68), 0.05, 0.8, 0.0, 0.25)
		mats["floor1"] = _panels(Color(0.5, 0.56, 0.57))
		mats["floor2"] = _panels(Color(0.36, 0.41, 0.46))
		mats["floor3"] = Shaders.hd_structure_material("concrete_pavement", 0.25, Color(0.8, 0.84, 0.9), 0.8, 1.0, 0.0, 0.2, 1.0, arena.cover_color)
		mats["lining"] = Shaders.hd_structure_material("painted_plaster_wall", 0.3, Color(0.8, 0.86, 0.86), 0.05, 0.9, 0.0, 0.3)
		mats["ceiling"] = Shaders.hd_structure_material("worn_corrugated_iron", 0.3, Color(1.0, 1.06, 1.1), 0.05, 0.7, 0.5, 0.25)
		mats["steel"] = Shaders.hd_structure_material("rusty_metal_04", 0.4, Color(0.42, 0.45, 0.5), 0.12, 0.8, 0.7, 0.2, 0.7, arena.cover_color)
		mats["tread"] = Shaders.hd_structure_material("metal_plate", 0.6, Color(0.62, 0.66, 0.7), 0.12, 0.7, 0.9, 0.2, 1.0, arena.cover_color)
	else:
		var plain := func(c: Color, metal: float) -> ShaderMaterial:
			return Shaders.structure_material(c * 0.85, c * 1.1, 0.05, 0.3, 0.7, metal, 0.05, 1.2)
		mats["floor0"] = plain.call(Color(0.36, 0.38, 0.4), 0.0)
		mats["floor1"] = plain.call(Color(0.44, 0.48, 0.5), 0.0)
		mats["floor2"] = plain.call(Color(0.32, 0.35, 0.38), 0.5)
		mats["floor3"] = mats.concrete
		mats["lining"] = plain.call(Color(0.58, 0.62, 0.62), 0.0)
		mats["ceiling"] = plain.call(Color(0.5, 0.54, 0.56), 0.3)
		mats["steel"] = plain.call(Color(0.16, 0.17, 0.19), 0.5)
		mats["tread"] = plain.call(Color(0.26, 0.28, 0.3), 0.6)
	for band: Array in [["dado", Color(0.16, 0.3, 0.4)], ["signal", Color(0.72, 0.3, 0.09)]]:
		mats[band[0]] = Shaders.structure_material(band[1] * 0.8, band[1] * 1.1, 0.05, 0.4, 0.55, 0.1, 0.05, 1.0)
	mats["screen"] = PolarKit.signal_face(Color("73d49e"))
	var strip := StandardMaterial3D.new()
	strip.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	strip.albedo_color = Color(1.5, 1.25, 0.9)
	mats["strip"] = strip
	var core := StandardMaterial3D.new()
	core.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	core.albedo_color = Color(0.7, 1.9, 2.4)
	mats["core"] = core


func _panels(enamel: Color) -> ShaderMaterial:
	var mat := Shaders.deck_material(true)
	mat.set_shader_parameter("enamel", enamel)
	return mat


# ---------------------------------------------------------------- floors

## One storey's floor, less the holes in it. Each piece is a deck.
func _slab(x0: float, x1: float, z0: float, z1: float, top: float) -> void:
	var skin := "floor%d" % F.find(top)
	if x1 - x0 < 0.05 or z1 - z0 < 0.05:
		return
	var c := Vector3((x0 + x1) * 0.5, top - SLAB * 0.5, (z0 + z1) * 0.5)
	m.box("ceiling", c - Vector3.UP * 0.02, Vector3(x1 - x0, SLAB - 0.04, z1 - z0), Basis.IDENTITY, true, 0.0)
	m.box(skin, Vector3(c.x, top - 0.02, c.z), Vector3(x1 - x0, 0.04, z1 - z0), Basis.IDENTITY, false, 0.0)
	arena._deck(at + Vector3(c.x, top, c.z), Vector2(x1 - x0, z1 - z0))


func _floors() -> void:
	# the ground floor covers it all, on a concrete plinth
	m.box("concrete", Vector3(0, F[0] - 0.35, 0), Vector3(HX * 2 + 0.9, 0.62, HZ * 2 + 0.9), Basis.IDENTITY, true, 0.05)
	m.box("floor0", Vector3(0, F[0] - 0.02, 0), Vector3(HX * 2, 0.04, HZ * 2), Basis.IDENTITY, false, 0.0)
	arena._deck(at + Vector3(0, F[0], 0), Vector2(HX * 2, HZ * 2))
	var wx0 := WELL_X - WELL_W
	var wx1 := WELL_X + WELL_W
	for level in [1, 2, 3]:
		m.part(&"deck")
		var y: float = F[level]
		var west: bool = level < 3   # the west well stops at the top storey
		var front := HZ
		# back strip, short of the blown corner
		_slab(-10.5, HX, -HZ, -WELL_Z, y)
		_slab(-HX, -10.5, -9.6, -WELL_Z, y)
		# the middle, round the shaft and the wells
		if west:
			_slab(-HX, -wx1, -WELL_Z, WELL_Z, y)
			_slab(-wx0, -SHAFT.x, -WELL_Z, WELL_Z, y)
		else:
			_slab(-HX, -SHAFT.x, -WELL_Z, WELL_Z, y)
		_slab(SHAFT.x, wx0, -WELL_Z, WELL_Z, y)
		_slab(wx1, HX, -WELL_Z, WELL_Z, y)
		_slab(-SHAFT.x, SHAFT.x, -WELL_Z, -SHAFT.y, y)
		_slab(-SHAFT.x, SHAFT.x, SHAFT.y, WELL_Z, y)
		# the front, with the south-east corner cut off at 45 degrees and, on
		# the roof, the west half stepped back
		if level == 3:
			_slab(-HX, STEP_X, WELL_Z, STEP_Z, y)
			_slab(STEP_X, 14.0, WELL_Z, front, y)
		else:
			_slab(-14.0, 14.0, WELL_Z, front, y)
			_slab(-HX, -14.0, WELL_Z, front - 4.0, y)
			_corner(-1.0, y)
		_slab(14.0, HX, WELL_Z, front - 4.0, y)
		_corner(1.0, y)
	# joists under every ceiling
	for level in [1, 2, 3]:
		var y: float = F[level] - SLAB - 0.14
		for i in 9:
			var x := -16.0 + i * 4.0
			for span: Array in [[-HZ + 0.4, -SHAFT.y - 0.4], [SHAFT.y + 0.4, (STEP_Z if level == 3 and x < STEP_X else HZ) - 0.6]]:
				if absf(x) > 11.0:
					span = [[-9.4 if x < 0.0 else -HZ + 0.4, -WELL_Z - 0.2], [WELL_Z + 0.2, 9.6 if level < 3 or x > 0.0 else STEP_Z - 0.4]][0 if span[0] < 0.0 else 1]
				var z: float = (span[0] + span[1]) * 0.5
				m.box("steel", Vector3(x, y, z), Vector3(0.22, 0.28, span[1] - span[0]), Basis.IDENTITY, false, 0.0)
	# the shaft: a steel collar at every storey
	for level in [1, 2, 3]:
		var y: float = F[level] - 0.25
		for s: float in [-1.0, 1.0]:
			m.box("signal", Vector3(0, y, s * (SHAFT.y + 0.04)), Vector3(SHAFT.x * 2 + 0.3, 0.55, 0.12), Basis.IDENTITY, false, 0.02)
			m.box("signal", Vector3(s * (SHAFT.x + 0.04), y, 0), Vector3(0.12, 0.55, SHAFT.y * 2 + 0.3), Basis.IDENTITY, false, 0.02)
	# columns at its corners, all the way up
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			for level in 3:
				m.box("steel", Vector3(sx * (SHAFT.x + 0.55), F[level] + (RISE - SLAB) * 0.5, sz * (SHAFT.y + 0.55)), Vector3(0.55, RISE - SLAB, 0.55), Basis.IDENTITY, true, 0.06)
				m.box("signal", Vector3(sx * (SHAFT.x + 0.55), F[level] + 0.5, sz * (SHAFT.y + 0.55)), Vector3(0.62, 0.9, 0.62), Basis.IDENTITY, false, 0.05)


## The cut corners at the front, s = -1 west, 1 east.
func _corner(s: float, y: float) -> void:
	m.prism("ceiling", PackedVector2Array([Vector2(s * 14.0, HZ - 4.0), Vector2(s * HX, HZ - 4.0), Vector2(s * 14.0, HZ)]), y - SLAB, y - 0.02)
	m.prism("floor%d" % F.find(y), PackedVector2Array([Vector2(s * 14.0, HZ - 4.0), Vector2(s * HX, HZ - 4.0), Vector2(s * 14.0, HZ)]), y - 0.03, y, false)
	arena._deck(at + Vector3(s * 15.2, y, HZ - 3.0), Vector2(2.4, 2.0))


# ---------------------------------------------------------------- walls

const DOOR := 3.4   # door heads: over the kit's DOOR_CLEAR


func _ground_walls() -> void:
	var y: float = F[0]
	var h := RISE - SLAB
	m.wall(Vector2(-14, HZ), Vector2(14, HZ), y, h, -1.0, [[5.0, 2.4, 1.3, 2.7], [14.0, 5.0, 0.0, DOOR + 0.3], [23.0, 2.4, 1.3, 2.7]], "clad", "lining")
	m.wall(Vector2(14, HZ), Vector2(HX, HZ - 4), y, h, -1.0, [[2.83, 2.2, 1.3, 2.7]], "clad", "lining")
	m.wall(Vector2(HX, HZ - 4), Vector2(HX, -HZ), y, h, -1.0, [[2.6, 4.2, 0.0, DOOR], [10.0, 2.4, 1.6, 2.6], [14.5, 2.4, 1.6, 2.6]], "clad", "lining")
	m.wall(Vector2(HX, -HZ), Vector2(-HX, -HZ), y, h, -1.0, [[6.0, 2.4, 1.6, 2.6], [23.0, 4.4, 0.0, DOOR], [31.0, 2.4, 1.6, 2.6]], "clad", "lining")
	m.wall(Vector2(-HX, -HZ), Vector2(-HX, HZ - 4), y, h, -1.0, [[5.6, 4.2, 0.0, DOOR], [12.0, 2.4, 1.6, 2.6], [17.0, 2.4, 1.6, 2.6]], "clad", "lining")
	m.wall(Vector2(-HX, HZ - 4), Vector2(-14, HZ), y, h, -1.0, [[2.83, 2.2, 1.3, 2.7]], "clad", "lining")
	# inside: the armoury's back wall and a screen wall by the front door
	m.wall(Vector2(5.4, -7.6), Vector2(12.2, -7.6), y, h, 1.0, [[3.4, 2.6, 1.0, 2.5]], "lining", "lining", 0.3)
	m.wall(Vector2(-9.0, 7.6), Vector2(-9.0, HZ - 0.3), y, h, 1.0, [], "lining", "lining", 0.3)


func _first_walls() -> void:
	var y: float = F[1]
	var h := RISE - SLAB
	m.wall(Vector2(-14, HZ), Vector2(14, HZ), y, h, -1.0, [[3.4, 3.8, 0.9, 2.9], [10.0, 4.2, 0.0, DOOR], [16.2, 3.8, 0.9, 2.9], [22.0, 4.2, 0.0, DOOR], [26.0, 1.6, 0.9, 2.9]], "white", "lining")
	m.wall(Vector2(14, HZ), Vector2(HX, HZ - 4), y, h, -1.0, [[2.83, 3.6, 0.9, 2.9]], "white", "lining")
	m.wall(Vector2(HX, HZ - 4), Vector2(HX, -HZ), y, h, -1.0, [[4.0, 3.8, 0.9, 2.9], [10.0, 3.8, 0.9, 2.9], [16.0, 3.8, 0.9, 2.9], [21.0, 2.6, 0.9, 2.9]], "white", "lining")
	# the outside ramp comes in at the back; the wall ends where the corner went
	m.wall(Vector2(HX, -HZ), Vector2(-9.4, -HZ), y, h, -1.0, [[4.0, 3.8, 0.9, 2.9], [10.0, 3.8, 0.9, 2.9], [19.6, 4.2, 0.0, DOOR]], "white", "lining")
	m.wall(Vector2(-HX, -8.6), Vector2(-HX, HZ - 4), y, h, -1.0, [[4.0, 3.8, 0.9, 2.9], [10.0, 3.8, 0.9, 2.9], [15.6, 3.8, 0.9, 2.9]], "white", "lining")
	m.wall(Vector2(-HX, HZ - 4), Vector2(-14, HZ), y, h, -1.0, [[2.83, 3.6, 0.9, 2.9]], "white", "lining")
	# laboratories: glazed partitions
	m.wall(Vector2(6.6, 8.6), Vector2(6.6, HZ - 0.3), y, h, 1.0, [[2.6, 2.4, 1.0, 2.6]], "lining", "lining", 0.25)
	m.wall(Vector2(-9.0, -9.2), Vector2(-3.0, -9.2), y, h, 1.0, [[3.0, 3.4, 1.0, 2.6]], "lining", "lining", 0.25)
	m.wall(Vector2(6.0, -9.0), Vector2(11.6, -9.0), y, h, 1.0, [[2.8, 3.2, 1.0, 2.6]], "lining", "lining", 0.25)


func _top_walls() -> void:
	var y: float = F[2]
	var h := RISE - SLAB
	# west half: stepped back behind the terrace
	m.wall(Vector2(-HX, STEP_Z), Vector2(STEP_X, STEP_Z), y, h, -1.0, [[4.0, 3.8, 0.9, 2.9], [10.0, 4.2, 0.0, DOOR], [15.8, 3.8, 0.9, 2.9]], "clad", "lining")
	m.wall(Vector2(STEP_X, STEP_Z), Vector2(STEP_X, HZ), y, h, -1.0, [[2.5, 2.6, 0.0, 2.6]], "clad", "lining")
	# the command deck: glass from the knee to the ceiling
	m.wall(Vector2(STEP_X, HZ), Vector2(14, HZ), y, h, -1.0, [[6.0, 10.4, 0.7, 4.0]], "clad", "lining")
	m.wall(Vector2(14, HZ), Vector2(HX, HZ - 4), y, h, -1.0, [[2.83, 4.4, 0.7, 4.0]], "clad", "lining")
	m.wall(Vector2(HX, HZ - 4), Vector2(HX, -HZ), y, h, -1.0, [[3.4, 4.6, 0.7, 4.0], [11.0, 3.0, 1.2, 2.8], [17.0, 3.0, 1.2, 2.8]], "clad", "lining")
	m.wall(Vector2(HX, -HZ), Vector2(-9.0, -HZ), y, h, -1.0, [[5.0, 3.0, 1.2, 2.8], [12.0, 3.0, 1.2, 2.8], [19.0, 3.0, 1.2, 2.8]], "clad", "lining")
	m.wall(Vector2(-HX, -8.8), Vector2(-HX, STEP_Z), y, h, -1.0, [[4.6, 3.0, 1.2, 2.8], [11.0, 3.0, 1.2, 2.8], [15.6, 2.4, 1.2, 2.8]], "clad", "lining")
	m.wall(Vector2(-11.5, -8.4), Vector2(-5.8, -8.4), y, h, 1.0, [[2.8, 3.0, 1.0, 2.6]], "lining", "lining", 0.25)
	m.wall(Vector2(8.4, -HZ + 0.3), Vector2(8.4, -9.4), y, h, 1.0, [], "lining", "lining", 0.25)
	# parapets: the terrace, and the roof
	for p: Array in [[Vector2(-14, HZ), Vector2(STEP_X, HZ), 2], [Vector2(-HX, HZ - 4), Vector2(-14, HZ), 2], [Vector2(-HX, STEP_Z), Vector2(-HX, HZ - 4), 2],
			[Vector2(-HX, STEP_Z), Vector2(STEP_X, STEP_Z), 3], [Vector2(STEP_X, STEP_Z), Vector2(STEP_X, HZ), 3], [Vector2(STEP_X, HZ), Vector2(14, HZ), 3],
			[Vector2(14, HZ), Vector2(HX, HZ - 4), 3], [Vector2(HX, HZ - 4), Vector2(HX, -HZ), 3], [Vector2(HX, -HZ), Vector2(-9.4, -HZ), 3],
			[Vector2(-HX, -8.8), Vector2(-HX, STEP_Z), 3]]:
		_parapet(p[0], p[1], F[p[2]])


func _parapet(a: Vector2, b: Vector2, y: float) -> void:
	var along := (b - a).normalized()
	var rot := Basis(Vector3.UP, atan2(-along.y, along.x))
	var c := (a + b) * 0.5
	var length := a.distance_to(b)
	m.box("white", Vector3(c.x, y + 0.42, c.y), Vector3(length + 0.3, 1.1, 0.35), rot)
	m.box("steel", Vector3(c.x, y + 1.0, c.y), Vector3(length + 0.4, 0.1, 0.5), rot, false, 0.02)
	# scuppers and stanchions
	for i in int(length / 3.0):
		var p := a + along * (1.5 + i * 3.0)
		m.box("steel", Vector3(p.x, y + 0.3, p.y), Vector3(0.16, 1.3, 0.5), rot, false, 0.0)


# ---------------------------------------------------------------- ways up

func _ramps() -> void:
	var run := WELL_Z * 2.0
	for level in 3:
		m.ramp("tread", Vector3(WELL_X, F[level], -WELL_Z), Vector3(0, 0, 1), run, RISE, WELL_W * 2 - 0.1)
		_ramp_trim(Vector3(WELL_X, F[level], -WELL_Z), 1.0)
		if level < 2:
			m.ramp("tread", Vector3(-WELL_X, F[level], WELL_Z), Vector3(0, 0, -1), run, RISE, WELL_W * 2 - 0.1)
			_ramp_trim(Vector3(-WELL_X, F[level], WELL_Z), -1.0)
	# up the outside of the back wall to the first floor
	m.ramp("tread", Vector3(10.6, -0.05, -16.6), Vector3(-1, 0, 0), 10.6, F[1] + 0.05, 4.4)
	m.box("tread", Vector3(-3.1, F[1] - 0.15, -16.5), Vector3(6.2, 0.3, 4.6))
	arena._deck(at + Vector3(-3.1, F[1], -16.5), Vector2(6.2, 4.6))
	for x: float in [-5.9, -3.0, 0.0, 3.6]:
		var top: float = F[1] - 0.3 if x <= 0.0 else F[1] * (10.6 - x) / 10.6 - 0.4
		for z: float in [-18.5, -14.8]:
			m.box("steel", Vector3(x, top * 0.5, z), Vector3(0.24, top, 0.24), Basis.IDENTITY, z < -18.0, 0.0)
		m.rod("steel", Vector3(x, 0.2, -18.5), Vector3(x, top, -14.8), 0.05)
	m.rail(Vector2(-6.1, -18.7), Vector2(0.0, -18.7), F[1])
	m.rail(Vector2(-6.1, -18.7), Vector2(-6.1, -14.4), F[1])
	for i in 7:
		var x := 10.0 - i * 1.6
		var y: float = F[1] * (10.6 - x) / 10.6
		m.rod("orange", Vector3(x, y, -18.7), Vector3(x, y + 1.05, -18.7), 0.035, 5)
	m.rod("orange", Vector3(10.0, F[1] * 0.057 + 1.05, -18.7), Vector3(0.0, F[1] + 1.05, -18.7), 0.035, 5)
	# the balcony over the front door
	m.box("tread", Vector3(1.0, F[1] - 0.15, HZ + 1.9), Vector3(19.0, 0.3, 3.4))
	arena._deck(at + Vector3(1.0, F[1], HZ + 1.9), Vector2(19.0, 3.4))
	m.rail(Vector2(-8.4, HZ + 3.5), Vector2(10.4, HZ + 3.5), F[1])
	m.rail(Vector2(-8.4, HZ + 0.3), Vector2(-8.4, HZ + 3.5), F[1])
	m.rail(Vector2(10.4, HZ + 0.3), Vector2(10.4, HZ + 3.5), F[1])
	for x: float in [-7.6, -3.8, 3.8, 6.4, 9.6]:
		m.rod("steel", Vector3(x, F[1] - 0.3, HZ + 3.3), Vector3(x, F[1] - 2.4, HZ + 0.25), 0.09)
		m.box("steel", Vector3(x, F[1] - 0.42, HZ + 1.9), Vector3(0.16, 0.26, 3.4), Basis.IDENTITY, false, 0.0)


## Tread strips and a handrail on a stairwell ramp climbing along s * z.
func _ramp_trim(foot: Vector3, s: float) -> void:
	var run := WELL_Z * 2.0
	var inner := foot.x - signf(foot.x) * (WELL_W - 0.12)
	for i in 14:
		var t := (i + 0.5) / 14.0
		m.box("steel", foot + Vector3(0, RISE * t + 0.02, s * run * t), Vector3(WELL_W * 2 - 0.5, 0.03, 0.1), Basis(Vector3.RIGHT, -s * atan2(RISE, run)), false, 0.0)
	for i in 5:
		var t := i / 4.0
		var p := Vector3(inner, foot.y + RISE * t, foot.z + s * run * t)
		m.rod("orange", p, p + Vector3.UP * 1.0, 0.035, 5)
	m.rod("orange", Vector3(inner, foot.y + 1.0, foot.z), Vector3(inner, foot.y + RISE + 1.0, foot.z + s * run), 0.035, 5)


func _rails() -> void:
	var wx0 := WELL_X - WELL_W - 0.06
	for level in [1, 2]:
		var y: float = F[level]
		for s: float in [-1.0, 1.0]:
			m.rail(Vector2(-SHAFT.x, s * SHAFT.y), Vector2(SHAFT.x, s * SHAFT.y), y)
			m.rail(Vector2(s * SHAFT.x, -SHAFT.y), Vector2(s * SHAFT.x, SHAFT.y), y)
		# round the wells: open only where a ramp lands (and, going on up, starts)
		for s: float in [-1.0, 1.0]:
			m.rail(Vector2(s * wx0, -WELL_Z), Vector2(s * wx0, WELL_Z), y)
	# the roof's hole for the east stairs
	m.rail(Vector2(wx0, -WELL_Z), Vector2(wx0, WELL_Z), F[3])
	m.rail(Vector2(wx0, -WELL_Z), Vector2(HX, -WELL_Z), F[3])
	# the broken corner: a cable strung across it
	for level in [1, 2, 3]:
		for k: float in [0.55, 1.05]:
			m.rod("flag", Vector3(-HX + 0.3, F[level] + k, -9.4), Vector3(-10.7, F[level] + k - 0.12, -9.4), 0.02, 4)
			m.rod("flag", Vector3(-10.7, F[level] + k - 0.12, -9.4), Vector3(-10.6, F[level] + k, -HZ + 0.3), 0.02, 4)


## The lift tower against the east wall: the tallest thing in the valley, with
## the mast and its light on top.
func _tower() -> void:
	m.part()
	var c := Vector3(21.2, 0, -8.5)
	m.box("concrete", c + Vector3(0, 11.0, 0), Vector3(5.6, 22.0, 6.4), Basis.IDENTITY, true, 0.25)
	for s: float in [-1.0, 1.0]:
		m.box("clad", c + Vector3(s * 1.8, 11.0, 0), Vector3(1.2, 22.4, 6.7), Basis.IDENTITY, false, 0.05)
	for k in 7:
		m.box("lit" if k % 2 == 1 else "window", c + Vector3(2.83, 2.8 + k * 2.9, 0), Vector3(0.06, 1.6, 0.9), Basis.IDENTITY, false, 0.0)
		m.box("window" if k % 3 == 1 else "lit", c + Vector3(0, 2.8 + k * 2.9, 3.23), Vector3(0.9, 1.6, 0.06), Basis.IDENTITY, false, 0.0)
	# its head: a glazed cab, wider than the shaft
	m.box("steel", c + Vector3(0, 22.2, 0), Vector3(7.4, 0.5, 8.0), Basis.IDENTITY, true, 0.08)
	m.box("white", c + Vector3(0, 22.9, 0), Vector3(7.0, 0.9, 7.6), Basis.IDENTITY, false, 0.08)
	m.box("lit", c + Vector3(0, 24.1, 0), Vector3(6.7, 1.5, 7.3), Basis.IDENTITY, false, 0.0)
	for i in 9:
		var t := i / 8.0 - 0.5
		for s: float in [-1.0, 1.0]:
			m.box("steel", c + Vector3(t * 6.8, 24.1, s * 3.7), Vector3(0.12, 1.6, 0.12), Basis.IDENTITY, false, 0.0)
			m.box("steel", c + Vector3(s * 3.4, 24.1, t * 7.4), Vector3(0.12, 1.6, 0.12), Basis.IDENTITY, false, 0.0)
	m.box("white", c + Vector3(0, 25.2, 0), Vector3(7.8, 0.7, 8.4), Basis.IDENTITY, true, 0.2)
	m.box("clad", c + Vector3(0, 26.3, 0), Vector3(3.0, 1.6, 3.4), Basis.IDENTITY, true, 0.1)
	arena._radio_mast(at + c + Vector3(0, 27.0, 0), 13.0, false, arena.mats.flag)
	arena._dish(at + c + Vector3(-2.0, 25.5, -2.6), 1.0)
	# braces back to the roof
	for z: float in [-10.6, -6.4]:
		m.rod("steel", Vector3(18.0, F[3] + 0.8, z), Vector3(18.7, F[3] + 5.0, z), 0.12)


# ---------------------------------------------------------------- inside

func _rack(p: Vector3, yaw: float) -> void:
	var rot := Basis(Vector3.UP, yaw)
	m.box("steel", p + Vector3.UP * 1.05, Vector3(0.9, 2.1, 0.9), rot, true, 0.04)
	for i in 5:
		m.box("screen" if i % 2 == 0 else "metal", p + rot * Vector3(0, 0.45 + i * 0.35, 0.46), Vector3(0.72, 0.1 if i % 2 == 0 else 0.22, 0.03), rot, false, 0.0)


func _bench(p: Vector3, yaw: float, w := 3.2) -> void:
	var rot := Basis(Vector3.UP, yaw)
	m.box("steel", p + Vector3.UP * 0.46, Vector3(w, 0.92, 0.85), rot, true, 0.04)
	m.box("lining", p + Vector3.UP * 0.96, Vector3(w + 0.1, 0.08, 0.95), rot, false, 0.02)
	for i in int(w / 1.05):
		var x := -w * 0.5 + 0.6 + i * 1.05
		m.box("steel", p + rot * Vector3(x, 1.28, -0.12), Vector3(0.86, 0.56, 0.07), rot * Basis(Vector3.RIGHT, -0.16), false, 0.02)
		m.box("screen", p + rot * Vector3(x, 1.28, -0.07), Vector3(0.76, 0.46, 0.02), rot * Basis(Vector3.RIGHT, -0.16), false, 0.0)


func _shelf(p: Vector3, yaw: float) -> void:
	var rot := Basis(Vector3.UP, yaw)
	m.box("metal", p + Vector3.UP * 1.0, Vector3(2.6, 2.0, 0.12), rot, true, 0.0)
	for k in 4:
		m.box("metal", p + rot * Vector3(0, 0.1 + k * 0.62, 0.32), Vector3(2.6, 0.05, 0.62), rot, false, 0.0)
		for i in 4:
			if rng.randf() < 0.3:
				continue
			var s := rng.randf_range(0.22, 0.42)
			m.box(["crate", "blue", "orange", "white"][rng.randi() % 4], p + rot * Vector3(-0.95 + i * 0.62, 0.13 + k * 0.62 + s * 0.5, 0.32), Vector3(0.46, s, 0.42), rot, false, 0.02)


## A field equipment case: lidded, on skids, ribbed and strapped, its foot at p.
func _case(mat: String, p: Vector3, size: Vector3, rot := Basis.IDENTITY) -> void:
	var lid := size.y * 0.68
	m.box(mat, p + Vector3.UP * (0.12 + (lid - 0.12) * 0.5), Vector3(size.x, lid - 0.12, size.z), rot, false, 0.05)
	m.box(mat, p + Vector3.UP * (lid + (size.y - lid) * 0.5 + 0.02), Vector3(size.x + 0.05, size.y - lid - 0.02, size.z + 0.05), rot, false, 0.07)
	m.box("steel", p + Vector3.UP * lid, Vector3(size.x - 0.04, 0.06, size.z - 0.04), rot, false, 0.0)
	var n := maxi(int(size.x / 0.75), 2)
	for s: float in [-1.0, 1.0]:
		m.box("steel", p + rot * Vector3(0, 0.07, s * size.z * 0.32), Vector3(size.x, 0.14, 0.14), rot, false, 0.02)
		for i in n:
			var x := (float(i) / (n - 1) - 0.5) * (size.x - 0.3)
			m.box("steel", p + rot * Vector3(x, size.y * 0.5 + 0.05, s * (size.z * 0.5 + 0.02)), Vector3(0.09, size.y - 0.1, 0.05), rot, false, 0.01)
			if i > 0:
				m.box("signal", p + rot * Vector3(x - (size.x - 0.3) / (n - 1) * 0.5, lid, s * (size.z * 0.5 + 0.04)), Vector3(0.14, 0.2, 0.05), rot, false, 0.02)
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	cs.transform = Transform3D(rot, p + Vector3.UP * size.y * 0.5)
	m.body.add_child(cs)


## Roof plant: a louvred air handler on a curb with fans on top, its foot at p.
func _plant(p: Vector3, size: Vector3, fans := 2) -> void:
	m.box("steel", p + Vector3.UP * 0.1, Vector3(size.x + 0.3, 0.2, size.z + 0.3), Basis.IDENTITY, false, 0.02)
	m.box("metal", p + Vector3.UP * size.y * 0.5, size, Basis.IDENTITY, true, 0.08)
	for s: float in [-1.0, 1.0]:
		for i in int((size.y - 0.4) / 0.17):
			m.box("steel", p + Vector3(0, 0.34 + i * 0.17, s * (size.z * 0.5 + 0.03)), Vector3(size.x - 0.5, 0.05, 0.12), Basis(Vector3.RIGHT, s * 0.5), false, 0.0)
		m.box("signal", p + Vector3(s * (size.x * 0.5 + 0.02), size.y * 0.55, 0), Vector3(0.05, size.y * 0.6, 0.7), Basis.IDENTITY, false, 0.02)
	for i in fans:
		var x := (i - (fans - 1) * 0.5) * size.x / fans
		var c := p + Vector3(x, size.y, 0)
		m.rod("steel", c, c + Vector3.UP * 0.28, minf(size.z, size.x / fans) * 0.4, 14)
		for k in 3:
			m.box("metal", c + Vector3.UP * 0.31, Vector3(minf(size.z, size.x / fans) * 0.7, 0.03, 0.12), Basis(Vector3.UP, k * PI / 3.0), false, 0.0)
	m.rod("steel", p + Vector3(size.x * 0.5, 0.5, size.z * 0.25), p + Vector3(size.x * 0.5 + 1.1, 0.5, size.z * 0.25), 0.12, 8)
	m.rod("steel", p + Vector3(size.x * 0.5 + 1.1, 0.5, size.z * 0.25), p + Vector3(size.x * 0.5 + 1.1, 0.0, size.z * 0.25), 0.12, 8)


func _fittings() -> void:
	var g: float = F[0]
	var f: float = F[1]
	var t: float = F[2]
	# --- ground: generators and stores, cover at chest height round the shaft
	for s: float in [-1.0, 1.0]:
		m.box("orange", Vector3(s * 8.4, g + 0.75, -1.6), Vector3(2.0, 1.5, 3.4), Basis.IDENTITY, true, 0.1)
		m.box("steel", Vector3(s * 8.4, g + 1.62, -1.6), Vector3(1.3, 0.3, 2.6), Basis.IDENTITY, false, 0.08)
		m.rod("metal", Vector3(s * 8.4, g + 1.6, -2.7), Vector3(s * 8.4, F[1] - SLAB, -2.7), 0.16, 8)
		m.rod("metal", Vector3(s * 8.4, F[1] - 0.8, -2.7), Vector3(s * 8.4, F[1] - 0.8, -HZ + 0.4), 0.16, 8)
	_case("blue", Vector3(-3.4, g, 6.6), Vector3(3.0, 1.1, 0.9), Basis(Vector3.UP, 0.12))
	_case("orange", Vector3(4.6, g, -6.2), Vector3(2.8, 1.1, 0.9), Basis(Vector3.UP, -0.2))
	_shelf(Vector3(-11.2, g, 9.4), PI / 2)
	_shelf(Vector3(13.6, g, -13.2), 0.0)
	_rack(Vector3(-4.0, g, -13.0), 0.0)
	_rack(Vector3(-2.9, g, -13.0), 0.0)
	# the light at the bottom of the shaft: the array's core, still running
	for a in 8:
		var d := Vector3(cos(TAU * a / 8.0), 0, sin(TAU * a / 8.0))
		m.box("core", d * 2.5 + Vector3.UP * (g + 0.03), Vector3(0.7, 0.05, 0.14), Basis(Vector3.UP, -TAU * a / 8.0), false, 0.0)
	# --- first floor: laboratories
	_bench(Vector3(-9.2, f, 11.6), PI, 4.2)
	_bench(Vector3(-9.2, f, 7.6), 0.0, 3.2)
	_bench(Vector3(9.8, f, 11.8), PI, 4.2)
	_bench(Vector3(1.6, f, -12.8), 0.0, 4.2)
	for i in 3:
		_rack(Vector3(8.0 + i * 1.05, f, -13.0), 0.0)
	_shelf(Vector3(-5.8, f, -10.0), PI)
	_case("lining", Vector3(9.0, f, 1.6), Vector3(2.4, 1.1, 1.2), Basis(Vector3.UP, 0.1))
	_case("blue", Vector3(-9.0, f, -1.4), Vector3(2.6, 1.0, 1.3), Basis(Vector3.UP, PI / 2 - 0.14))
	# --- top: the command deck looking down the valley
	_bench(Vector3(5.6, t, 12.2), PI, 4.2)
	_bench(Vector3(11.0, t, 12.2), PI, 3.2)
	_bench(Vector3(8.0, t, 8.4), PI, 4.2)
	for i in 4:
		_rack(Vector3(-4.0 + i * 1.05, t, -13.0), 0.0)
	_rack(Vector3(10.2, t, -13.0), 0.0)
	_shelf(Vector3(-13.4, t, 8.2), PI)
	m.box("steel", Vector3(-8.6, t + 0.5, 0.0), Vector3(1.4, 1.0, 3.0), Basis.IDENTITY)
	m.box("screen", Vector3(-8.6, t + 1.02, 0.0), Vector3(1.2, 0.03, 2.7), Basis.IDENTITY, false, 0.0)
	# --- the roof: plant, vents, a dish
	var r: float = F[3]
	_plant(Vector3(-14.2, r, -3.0), Vector3(3.2, 1.6, 4.4), 1)
	_plant(Vector3(-13.0, r, 5.0), Vector3(4.0, 1.2, 1.8))
	_plant(Vector3(4.6, r, -12.0), Vector3(3.6, 1.1, 1.6))
	arena._dish(at + Vector3(6.4, r, 11.4), 1.7)
	# cable trays and pipes under the ceilings, and strip lights
	for level in 3:
		var y: float = F[level + 1] - SLAB - 0.34
		for s: float in [-1.0, 1.0]:
			m.box("metal", Vector3(s * 11.4, y, 0), Vector3(0.5, 0.07, 18.0), Basis.IDENTITY, false, 0.0)
			m.rod("orange", Vector3(s * 10.7, y, -8.8), Vector3(s * 10.7, y, 8.6), 0.07, 6)
			m.rod("metal", Vector3(s * 12.1, y - 0.05, -8.8), Vector3(s * 12.1, y - 0.05, 8.6), 0.1, 6)
			for x: float in [-8.0, 0.0, 8.0]:
				if rng.randf() < 0.75:
					m.box("strip", Vector3(x + 2.0, y - 0.02, s * 6.8), Vector3(1.8, 0.06, 0.16), Basis.IDENTITY, false, 0.0)


# ---------------------------------------------------------------- the skin

## Bands at the storeys, pilasters, drains, vents, ladders and signs: what
## makes it an engineered thing and not four walls.
func _outside() -> void:
	var ring := [Vector2(-14, HZ), Vector2(14, HZ), Vector2(HX, HZ - 4), Vector2(HX, -HZ), Vector2(-9.6, -HZ)]
	var west := [Vector2(-HX, -8.8), Vector2(-HX, HZ - 4), Vector2(-14, HZ)]
	for level in [1, 2]:
		for path: Array in [ring, west]:
			for i in path.size() - 1:
				_band(path[i], path[i + 1], F[level] - 0.2, 0.62, 0.34)
	for path: Array in [ring, west]:
		for i in path.size() - 1:
			_band(path[i], path[i + 1], 0.5, 0.9, 0.2, "concrete")
	_band(Vector2(-HX, STEP_Z), Vector2(STEP_X, STEP_Z), F[3] - 0.2, 0.62, 0.34)
	_band(Vector2(STEP_X, HZ), Vector2(14, HZ), F[3] - 0.2, 0.62, 0.34)
	_band(Vector2(14, HZ), Vector2(HX, HZ - 4), F[3] - 0.2, 0.62, 0.34)
	_band(Vector2(HX, HZ - 4), Vector2(HX, -HZ), F[3] - 0.2, 0.62, 0.34)
	_band(Vector2(HX, -HZ), Vector2(-9.4, -HZ), F[3] - 0.2, 0.62, 0.34)
	_band(Vector2(-HX, -8.8), Vector2(-HX, STEP_Z), F[3] - 0.2, 0.62, 0.34)
	# raked buttresses, front and sides
	for p: Array in [[Vector2(-13.2, HZ), Vector2(0, 1)], [Vector2(13.2, HZ), Vector2(0, 1)], [Vector2(HX, 3.6), Vector2(1, 0)], [Vector2(-HX, 7.4), Vector2(-1, 0)],
			[Vector2(-HX, -1.6), Vector2(-1, 0)], [Vector2(12.0, -HZ), Vector2(0, -1)]]:
		var b: Vector2 = p[0]
		var o: Vector2 = p[1]
		var rot := Basis(Vector3.UP, atan2(o.x, o.y))
		m.box("white", Vector3(b.x + o.x * 0.5, F[1] * 0.5 + 0.2, b.y + o.y * 0.5), Vector3(0.6, F[1] + 0.4, 1.0), rot, true, 0.08)
		m.box("white", Vector3(b.x + o.x * 0.35, F[2] * 0.5 + 3.0, b.y + o.y * 0.35), Vector3(0.5, F[1] + 0.4, 0.7), rot, false, 0.08)
		m.rod("steel", Vector3(b.x + o.x * 2.6, 0.0, b.y + o.y * 2.6), Vector3(b.x + o.x * 0.7, F[1] - 0.4, b.y + o.y * 0.7), 0.13, 8)
	# ducts up the back and east faces
	for x: float in [14.6, 15.7]:
		m.rod("metal", Vector3(x, 0.4, -HZ - 0.55), Vector3(x, F[3] + 1.6, -HZ - 0.55), 0.38, 10)
		m.rod("metal", Vector3(x, F[3] + 1.6, -HZ - 0.55), Vector3(x, F[3] + 1.9, -HZ + 0.7), 0.38, 10)
		for level in [0, 1, 2]:
			m.box("steel", Vector3(x, F[level] + 2.6, -HZ - 0.5), Vector3(0.95, 0.12, 0.95), Basis.IDENTITY, false, 0.0)
	# a caged ladder to the roof
	for k in 34:
		m.rod("orange", Vector3(-HX - 0.35, 0.6 + k * 0.45, 3.0), Vector3(-HX - 0.35, 0.6 + k * 0.45, 3.6), 0.02, 4)
	for z: float in [3.0, 3.6]:
		m.rod("orange", Vector3(-HX - 0.35, 0.2, z), Vector3(-HX - 0.35, F[3] + 1.4, z), 0.03, 5)
	# air handlers hung on the first floor's walls
	for p: Array in [[Vector3(HX + 0.5, F[1] + 3.8, -2.0), 0.0], [Vector3(-HX - 0.5, F[1] + 3.8, 0.6), 0.0]]:
		m.box("metal", p[0], Vector3(1.0, 0.9, 2.2), Basis.IDENTITY, false, 0.08)
	# hoods over the ground doors
	for d: Array in [[Vector2(HX, HZ - 6.6), Vector2(1, 0), 5.0], [Vector2(-5.0, -HZ), Vector2(0, -1), 0.0], [Vector2(-HX, -8.4), Vector2(-1, 0), 5.0]]:
		if d[2] == 0.0:
			continue
		var o: Vector2 = d[1]
		var rot := Basis(Vector3.UP, atan2(o.x, o.y))
		m.box("orange", Vector3(d[0].x + o.x * 0.9, F[0] + DOOR + 0.35, d[0].y + o.y * 0.9), Vector3(d[2], 0.16, 1.7), rot * Basis(Vector3.RIGHT, 0.1), false, 0.04)
	var kit := PolarKit.new()
	kit._stencil(arena.deco, at + Vector3(-3.6, F[2] - 0.62, HZ + 0.42), "FROST ARRAY", 1.1)
	kit._stencil(arena.deco, at + Vector3(-11.2, 3.6, HZ + 0.3), "03", 1.5)


func _band(a: Vector2, b: Vector2, y: float, h: float, d: float, mat := "white") -> void:
	var along := (b - a).normalized()
	var rot := Basis(Vector3.UP, atan2(-along.y, along.x))
	var c := (a + b) * 0.5
	var o := Vector2(-along.y, along.x)
	if o.dot(c) < 0.0:
		o = -o
	if y < 1.0:
		_skirt(a, b, o, y, h, d, mat, rot)
		return
	m.box(mat, Vector3(c.x + o.x * (0.25 + d * 0.5), y, c.y + o.y * (0.25 + d * 0.5)), Vector3(a.distance_to(b) + d * 0.8, h, d), rot, false, 0.06)


func _skirt(a: Vector2, b: Vector2, o: Vector2, y: float, h: float, d: float, mat: String, rot: Basis) -> void:
	var length := a.distance_to(b)
	var n := maxi(int(length / 1.5), 1)
	var doors := [[Vector2(0, HZ), 3.4], [Vector2(HX, HZ - 6.6), 2.9], [Vector2(-5.0, -HZ), 3.0], [Vector2(-HX, -8.4), 3.0]]
	for i in n:
		var p := a.lerp(b, (i + 0.5) / n)
		if doors.any(func(q): return p.distance_to(q[0]) < q[1]):
			continue
		m.box(mat, Vector3(p.x + o.x * (0.25 + d * 0.5), y, p.y + o.y * (0.25 + d * 0.5)), Vector3(length / n - 0.04, h, d), rot, false, 0.04)


# ---------------------------------------------------------------- the radome

const DOME_R := 8.6

## Icosphere faces of depth `n` over the upper half.
static func _faces() -> Array:
	var ring: Array[Vector3] = []
	for i in 10:
		var a := i * PI / 5
		ring.append(Vector3(cos(a), 0.5 if i % 2 == 0 else -0.5, sin(a)).normalized())
	var out: Array = []
	for i in 10:
		var a := ring[i - 2]
		var b := ring[i - 1]
		var c := ring[i]
		out.append([a, b, c])
		out.append([a, c, Vector3.UP if i % 2 == 0 else Vector3.DOWN])
	for d in 2:
		var next: Array = []
		for f: Array in out:
			var ab: Vector3 = (f[0] + f[1] as Vector3).normalized()
			var ac: Vector3 = (f[0] + f[2] as Vector3).normalized()
			var bc: Vector3 = (f[1] + f[2] as Vector3).normalized()
			next.append_array([[f[0], ab, ac], [f[1], bc, ab], [f[2], ac, bc], [ab, bc, ac]])
		out = next
	return out


## A geodesic dome over the shaft, burst from inside: the frame still stands
## most of the way round, half its panels are gone, and the crown is open.
func _radome() -> void:
	var c := at + Vector3(0, F[3] - 0.6, 0)
	var shell := SurfaceTool.new()
	shell.begin(Mesh.PRIMITIVE_TRIANGLES)
	var solid := PackedVector3Array()
	var edges := {}
	var r := RandomNumberGenerator.new()
	r.seed = 90
	for f: Array in _faces():
		var mid: Vector3 = (f[0] + f[1] + f[2]) / 3.0
		if mid.y < 0.06:
			continue
		# the hole: up through the crown and down the south side
		var burst := mid.normalized().dot(Vector3(0.12, 0.86, 0.5).normalized()) + r.randf_range(-0.07, 0.07)
		if burst > 0.93:
			continue
		for k in 3:
			var p: Vector3 = f[k]
			var q: Vector3 = f[(k + 1) % 3]
			if minf(p.y, q.y) > 0.02:
				var key := str((p + q).snapped(Vector3.ONE * 0.001))
				edges[key] = [p, q, burst]
		# ways in at the foot, one toward each side of the roof
		var az := atan2(mid.z, mid.x)
		var door := mid.y < 0.36 and [0.55, 2.5, -2.2, -0.75].any(func(d): return absf(angle_difference(az, d)) < 0.27)
		if door or burst > 0.8 or r.randf() < 0.16 + maxf(burst, 0.0) * 0.4:
			continue
		var n := mid.normalized()
		var bend := n * r.randf_range(-0.01, 0.01)
		for face in 2:
			var pts: Array = [f[0], f[1], f[2]]
			if ((pts[1] - pts[0]) as Vector3).cross(pts[2] - pts[0]).dot(n) > 0.0:
				pts = [f[0], f[2], f[1]]
			if face == 1:
				pts.reverse()
			var tint := 0.9 + 0.08 * sin(n.dot(Vector3(82, 37, 119)))
			shell.set_color(Color(tint, tint, tint))
			for i in 3:
				shell.set_uv([Vector2.ZERO, Vector2.RIGHT, Vector2.DOWN][i])
				shell.set_normal(((pts[i] as Vector3).lerp(n, 0.36).normalized()) * (1.0 if face == 0 else -1.0))
				shell.add_vertex(pts[i] + bend)
				if face == 0:
					solid.append(pts[i] * DOME_R)
	var mi: MeshInstance3D = arena._deco_mesh(shell.commit(), arena.mats.radome, c, Vector3.ONE * DOME_R)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
	mi.visibility_range_end = 0.0
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var sh := ConcavePolygonShape3D.new()
	sh.backface_collision = true
	sh.set_faces(solid)
	cs.shape = sh
	body.add_child(cs)
	body.position = c
	arena.nav_region.add_child(body)
	var bars := Masonry.new(arena, Transform3D(Basis.IDENTITY, c))
	for key: String in edges:
		var e: Array = edges[key]
		var a: Vector3 = e[0] * DOME_R
		var b: Vector3 = e[1] * DOME_R
		if e[2] > 0.84:   # round the hole the bars are bent out
			a += (a.normalized() + Vector3.UP * 0.4) * r.randf_range(0.0, 0.5)
			b += (b.normalized() + Vector3.UP * 0.4) * r.randf_range(0.0, 0.5)
		bars.rod("steel", a, b, 0.055, 5)
	bars.finish()


# ---------------------------------------------------------------- light, ruin, stores

func _lights() -> void:
	var warm := Color(1.0, 0.86, 0.66)
	var cool := Color(0.62, 0.86, 1.0)
	for level in 3:
		var y: float = F[level] + 4.0
		var col := warm if level != 1 else Color(0.86, 0.93, 1.0)
		for p: Vector2 in [Vector2(-9, 9), Vector2(9, 9 if level < 2 else 10), Vector2(9, -9), Vector2(-7, -8)]:
			arena._light(at + Vector3(p.x, y, p.y if not (level == 2 and p.x < 0.0 and p.y > 0.0) else 6.4), col, 2.1, 13.0, p.x > 0.0 and p.y > 0.0)
		for s: float in [-1.0, 1.0]:
			arena._light(at + Vector3(s * 11.4, y, 0), col, 1.5, 11.0)
	# the shaft glows from below, and shows in the hole in the roof at night
	for q: Array in [[0.9, 3.2, 12.0], [6.6, 2.4, 11.0], [12.2, 2.0, 10.0], [17.6, 1.8, 11.0]]:
		var l := OmniLight3D.new()
		l.light_color = cool
		l.light_energy = q[1]
		l.omni_range = q[2]
		l.position = at + Vector3(0, q[0], 0)
		l.add_to_group("lamp")
		l.set_meta("base_energy", q[1])
		arena.deco.add_child(l)
	# outside: over the front door, the balcony, the terrace, the back ramp
	for p: Vector3 in [Vector3(-4.4, 4.2, HZ + 1.2), Vector3(4.4, 4.2, HZ + 1.2), Vector3(-6.0, F[1] + 3.8, HZ + 0.8), Vector3(8.0, F[1] + 3.8, HZ + 0.8), Vector3(-8.0, F[2] + 3.8, STEP_Z + 0.8),
			Vector3(-1.4, F[1] + 3.9, -HZ - 0.8), Vector3(HX + 0.9, 4.2, 7.4), Vector3(-HX - 0.9, 4.2, -8.4)]:
		arena._light(at + p, warm, 1.7, 11.0)
	# floodlights on the parapets, down the front and over the yard
	for p: Array in [[Vector3(-13.0, F[2] + 1.6, HZ), Vector3(-20, 0, 34)], [Vector3(12.0, F[3] + 1.6, HZ), Vector3(16, 0, 40)], [Vector3(-9.0, F[3] + 1.6, STEP_Z), Vector3(-4, 0, 60)]]:
		var sl := SpotLight3D.new()
		sl.light_color = Color(1.0, 0.93, 0.8)
		sl.light_energy = 4.0
		sl.set_meta("base_energy", 4.0)
		sl.spot_range = 55.0
		sl.spot_angle = 30.0
		sl.light_volumetric_fog_energy = 2.0
		sl.position = at + p[0]
		sl.add_to_group("flood")
		arena.deco.add_child(sl)
		sl.look_at(at + p[1], Vector3.UP)
		arena._deco_mesh(arena.m_sph, arena.mats.lamp, sl.position, Vector3.ONE * 0.2, Vector3.ZERO, null, false)
		FarLights.glow(arena, sl.position, Color(1.0, 0.86, 0.62), 2.4)
	# from down the valley: its windows, the cab on the tower, the mast's light
	# and the shaft's glow in the broken dome
	var lit: Array = []
	for i in m.windows.size():
		if i % 5 != 2:
			lit.append(m.windows[i])
	for k: float in [-1.0, 1.0]:
		lit.append([Transform3D(Basis.IDENTITY, at + Vector3(21.2, 24.1, -8.5 + k * 3.68)), 6.4, 1.2])
		lit.append([Transform3D(Basis(Vector3.UP, PI / 2), at + Vector3(21.2 + k * 3.38, 24.1, -8.5)), 7.0, 1.2])
	FarLights.panes(arena, lit, Color(1.5, 1.05, 0.55))
	FarLights.glow(arena, at + Vector3(21.2, 41.0, -8.5), Color(1.0, 0.12, 0.06), 4.5)
	FarLights.glow(arena, at + Vector3(0, F[3] + 3.0, 0), Color(0.3, 0.75, 1.0), 9.0)
	FarLights.wash(arena, at + Vector3(-9.0, 0.6, HZ + 13.0), at + Vector3(-7.0, 9.0, HZ), Color(1.0, 0.84, 0.62), 5.0, 34.0, 44.0)
	FarLights.wash(arena, at + Vector3(11.0, 0.6, HZ + 13.0), at + Vector3(9.0, 10.0, HZ), Color(1.0, 0.84, 0.62), 5.0, 34.0, 44.0)
	FarLights.wash(arena, at + Vector3(24.0, F[3], HZ - 4.0), at + Vector3(21.0, 23.0, -6.0), Color(1.0, 0.84, 0.62), 4.0, 26.0, 40.0)


## The blown corner: rubble on the ground, slabs hanging by their bars, ice
## and drifted snow where the weather gets in.
func _ruin() -> void:
	var w := Masonry.new(arena, Transform3D(Basis.IDENTITY, at))
	for i in 26:
		var p := Vector3(rng.randf_range(-20.5, -10.5), 0, rng.randf_range(-17.5, -9.8))
		if Vector2(p.x + HX, p.z + 8.4).length() < 3.6:
			continue
		var s := Vector3(rng.randf_range(0.5, 2.2), rng.randf_range(0.25, 0.7), rng.randf_range(0.5, 1.6))
		w.box(["concrete", "lining", "clad", "white"][rng.randi() % 4], p + Vector3.UP * (s.y * 0.4 + (F[0] if absf(p.x) < HX and absf(p.z) < HZ else 0.0)), s,
			Basis.from_euler(Vector3(rng.randf_range(-0.4, 0.4), rng.randf() * TAU, rng.randf_range(-0.4, 0.4))), s.x > 1.0, 0.04)
	for level in [1, 2, 3]:
		var y: float = F[level]
		# a slab hinged down off the edge, and the bars that held the rest
		w.box("lining", Vector3(-12.6, y - 1.1, -10.7), Vector3(3.0, 0.32, 2.4), Basis.from_euler(Vector3(0.75, 0.1 * level, -0.12)), false, 0.03)
		w.box("lining", Vector3(-9.9 - 0.4 * level, y - 0.7, -12.6), Vector3(2.0, 0.32, 1.8), Basis.from_euler(Vector3(-0.1, 0.2, 0.7)), false, 0.03)
		for i in 15:
			var a := Vector3(-HX + 0.5 + i * 0.5, y - 0.2, -9.6) if i < 14 else Vector3(-10.5, y - 0.2, -11.0)
			w.rod("steel", a, a + Vector3(rng.randf_range(-0.3, 0.3), rng.randf_range(-0.9, 0.2), -rng.randf_range(0.4, 1.5)), 0.022, 4)
		for i in 8:
			var a := Vector3(-10.5, y - 0.2, -10.2 - i * 0.45)
			w.rod("steel", a, a + Vector3(-rng.randf_range(0.4, 1.3), rng.randf_range(-0.8, 0.2), rng.randf_range(-0.3, 0.3)), 0.022, 4)
	# the torn stub of the west wall, stepping down
	for k in 7:
		w.box("clad" if k % 2 == 0 else "white", Vector3(-HX, F[0] + 5.6 + k * 1.4, -9.2 - rng.randf_range(0.0, 1.6)), Vector3(0.45, 1.4, rng.randf_range(0.8, 2.2)), Basis(Vector3.RIGHT, rng.randf_range(-0.12, 0.12)), false, 0.03)
		w.box("white", Vector3(-9.0 - rng.randf_range(0.0, 1.4), F[0] + 5.6 + k * 1.4, -HZ), Vector3(rng.randf_range(0.8, 2.0), 1.4, 0.45), Basis(Vector3.BACK, rng.randf_range(-0.12, 0.12)), false, 0.03)
	w.finish()
	var ice: Array = [[], [], []]
	for i in 34:
		var a := rng.randf() * TAU
		var level := i % 3
		var p := Vector3(cos(a) * (SHAFT.x + 0.4), F[level + 1] - 0.5, sin(a) * (SHAFT.y + 0.3)).clamp(Vector3(-SHAFT.x, 0, -SHAFT.y), Vector3(SHAFT.x, 99, SHAFT.y))
		# icicles off the shaft's collars
		ice[i % 3].append(Transform3D(Basis.from_euler(Vector3(PI, rng.randf() * TAU, 0)) * Basis.from_scale(Vector3(0.11, rng.randf_range(0.4, 1.5), 0.11)), at + p))
	for i in 3:
		arena._multimesh(arena.shards[i], arena.mats.glacier, ice[i])
	# snow that came in through the roof and the corner
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	# [middle, half length and half width, height, which way it trails]
	for q: Array in [[Vector3(-2.6, F[0], 2.2), Vector2(3.4, 2.2), 0.26, 0.5], [Vector3(2.9, F[0], -2.3), Vector2(2.6, 1.7), 0.2, 2.4],
			[Vector3(-14.5, F[0], -11.0), Vector2(5.0, 3.0), 0.6, 0.4], [Vector3(-15.0, F[1], -7.4), Vector2(3.4, 1.7), 0.32, 0.2],
			[Vector3(-12.0, F[2], -7.2), Vector2(4.2, 1.6), 0.34, -0.1], [Vector3(-10.0, F[2], 12.2), Vector2(5.6, 1.4), 0.4, 0.0],
			[Vector3(-7.0, F[3], 7.6), Vector2(5.0, 1.2), 0.4, 0.0], [Vector3(10.0, F[3], -12.4), Vector2(5.6, 1.4), 0.5, 0.0],
			[Vector3(16.6, F[3], 5.0), Vector2(4.6, 1.2), 0.45, PI / 2]]:
		_drift(st, q[0], q[1], q[2], q[3])
	st.index()
	st.generate_normals()
	arena._deco_mesh(st.commit(), arena.mats.snowcap, at, Vector3.ONE)


## A bank of blown snow: a sharp crest off to one side, lobed at the foot, and
## feathering out to nothing.
func _drift(st: SurfaceTool, c: Vector3, r: Vector2, tall: float, yaw: float) -> void:
	const RINGS := 9
	const SIDES := 30
	var turn := rng.randf() * TAU
	var point := func(i: int, k: int) -> Vector3:
		var a := TAU * k / SIDES
		var t := float(i) / RINGS
		var lobe := 1.0 + 0.16 * sin(a * 3.0 + turn) + 0.1 * sin(a * 5.0 - turn * 2.0) + 0.05 * sin(a * 11.0 + turn)
		var p := Vector2(cos(a), sin(a)) * t * lobe
		var crest := clampf(1.0 - Vector2(p.x, p.y - 0.25 * (1.0 - t)).length(), 0.0, 1.0)
		var y := tall * smoothstep(0.0, 1.0, crest) * (0.8 + 0.2 * sin(p.x * 6.0 + turn)) + 0.012 * (1.0 - t)
		return c + (Vector3(p.x * r.x, y, p.y * r.y)).rotated(Vector3.UP, yaw)
	for i in RINGS:
		for k in SIDES:
			var q := [point.call(i, k), point.call(i + 1, k), point.call(i + 1, k + 1), point.call(i, k + 1)]
			for v: int in ([0, 1, 2] if i == 0 else [0, 1, 2, 0, 2, 3]):
				st.add_vertex(q[v])


func _stock() -> void:
	# the rack on the armoury's back wall, facing the front
	arena._armory(at.z - HZ + 0.25, Vector3(at.x + 7.0, at.y + F[0], 0))
	arena._ammo_cache("human", at + Vector3(-12.0, F[0], 6.4), PI / 2)


## A trussed road deck `length` by `width` along x, its top at `top`.
func bridge(a: Node, top: Vector3, length: float, width: float) -> void:
	arena = a
	at = top
	var b := Masonry.new(a, Transform3D(Basis.IDENTITY, top), &"wood")
	b.box("steel", Vector3(0, -0.24, 0), Vector3(length, 0.44, width), Basis.IDENTITY, true, 0.03)
	# timber decking worn by tracks
	var n := int(length / 0.55)
	for i in n:
		var x := -length * 0.5 + (i + 0.5) * length / n
		b.box("wood", Vector3(x, -0.01, 0), Vector3(length / n - 0.05, 0.06, width - 0.5), Basis.IDENTITY, false, 0.0)
	for s: float in [-1.0, 1.0]:
		var z := s * (width * 0.5 - 0.1)
		b.box("orange", Vector3(0, -0.45, z), Vector3(length, 0.8, 0.22), Basis.IDENTITY, false, 0.03)
		b.box("orange", Vector3(0, 1.15, z), Vector3(length, 0.16, 0.2), Basis.IDENTITY, false, 0.03)
		var bays := int(length / 3.2)
		for i in bays + 1:
			var x := -length * 0.5 + i * length / bays
			b.box("orange", Vector3(x, 0.4, z), Vector3(0.18, 1.5, 0.18), Basis.IDENTITY, false, 0.02)
			if i < bays:
				b.rod("steel", Vector3(x, 0.05, z), Vector3(x + length / bays, 1.1, z), 0.05)
				# under it: a deep truss
				b.rod("steel", Vector3(x, -0.8, z), Vector3(x + length / bays * 0.5, -2.6, z), 0.08)
				b.rod("steel", Vector3(x + length / bays * 0.5, -2.6, z), Vector3(x + length / bays, -0.8, z), 0.08)
		b.rod("steel", Vector3(-length * 0.46, -2.6, z), Vector3(length * 0.46, -2.6, z), 0.1)
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = Vector3(length, 1.1, 0.24)
		cs.shape = sh
		cs.position = Vector3(0, 0.55, z)
		b.body.add_child(cs)
	for x: float in [-length * 0.34, length * 0.34]:
		b.rod("steel", Vector3(x, -2.6, -width * 0.5), Vector3(x, -2.6, width * 0.5), 0.08)
	# raking struts down into the gorge's walls
	for sx: float in [-1.0, 1.0]:
		for s: float in [-1.0, 1.0]:
			b.rod("orange", Vector3(sx * 4.5, -0.8, s * (width * 0.5 - 0.3)), Vector3(sx * 10.5, -9.0, s * (width * 0.5 - 0.3)), 0.2, 8)
	b.finish()
	for x: float in [-13.5, 13.5]:
		a._light(top + Vector3(x, 1.7, width * 0.5 - 0.2), Color(1.0, 0.8, 0.55), 1.4, 11.0)
