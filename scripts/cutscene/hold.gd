extends Node3D
## The inside of a Kestrel, for scenes that ride in one: two rows of webbing
## seats, the cockpit through a door at the front (-Z), a ramp at the back and
## whatever cargo the scene puts in between. `far` is what the pilots see.

const HALF := 1.55
const HIGH := 2.2
const FRONT := -3.6
const BACK := 3.6
## Hips of somebody on a bench, seen from the wall behind (marine.gd's Sit).
const SEAT := 1.08
const RIB := 1.2
const Dropship = preload("res://scripts/cutscene/dropship.gd")

var lamps: Array[OmniLight3D] = []
var sun: Array[OmniLight3D] = []
var alarm: OmniLight3D
## The radio over the aisle: its lamp and its switch.
var on_air: MeshInstance3D
var lever: Node3D
var radio_at := Vector3.ZERO
var glass: ShaderMaterial
var far: ShaderMaterial
var windscreen: MeshInstance3D
## The far wall, so that a scene can take it away.
var wall: Node3D
var ramp: Node3D
var _straps: Array[Node3D] = []


static func build(parent: Node, at: Vector3) -> Node3D:
	var h: Node3D = load("res://scripts/cutscene/hold.gd").new()
	h.name = "Hold"
	parent.add_child(h)
	h.position = at
	h._make()
	return h


class Fit extends "res://scripts/field_kit.gd":
	const LINER := Color("6b7668")
	const QUILT := Color("4d5a55")
	const WEB := Color("5a4632")
	const PIT := Color("0d1113")
	const DECK := Color("3b4346")

	func _at(x: float, y: float, z: float, turn := Vector3.ZERO) -> void:
		frame = Transform3D(Basis.from_euler(turn), Vector3(x, y, z))

	## The same enamel, kept indoors: it has fewer chips.
	func _finish() -> ArrayMesh:
		var mesh := super()
		var mat: ShaderMaterial = mesh.surface_get_material(0)
		mat.shader = Shaders._shader("hold_finish", FINISH.replace("smoothstep(0.69, 0.82,", "smoothstep(0.86, 0.95,"))
		return mesh

	func done(parent: Node, called: String) -> MeshInstance3D:
		var m := MeshInstance3D.new()
		m.name = called
		m.mesh = _finish()
		parent.add_child(m)
		return m

	## Floor, ceiling and the two ends.
	func trunk() -> void:
		var long := BACK - FRONT
		var mid := (BACK + FRONT) * 0.5
		_at(0, -0.12, mid, Vector3(-PI / 2, 0, 0))
		_plate(Vector3.ZERO, Vector3(HALF * 2 + 0.3, long, 0.1), PIT)
		for k in 6:   # deck plates with a gap between, and two rails for cargo
			var z := FRONT + (k + 0.5) * long / 6
			_at(0, -0.02, z, Vector3(-PI / 2, 0, 0))
			_plate(Vector3.ZERO, Vector3(1.02, long / 6 - 0.012, 0.02), DECK, 0.02)
			for s: float in [-1, 1]:
				_plate(Vector3(s * 1.04, 0, 0), Vector3(0.94, long / 6 - 0.012, 0.018), DECK.darkened(0.2), 0.02)
			for i in 5:   # raised treads
				for j in 6:
					_plate(Vector3((i - 2) * 0.19 + 0.05 * (j % 2), (j - 2.5) * 0.185, 0.02), Vector3(0.085, 0.022, 0.004), EDGE.darkened(0.35), 0.008, 0.7 if (i + j) % 2 else -0.7)
		for s: float in [-1, 1]:
			_at(s * 0.54, -0.005, mid, Vector3(-PI / 2, 0, 0))
			_plate(Vector3.ZERO, Vector3(0.055, long, 0.014), STEEL)
			for k in 24:
				_plate(Vector3(0, (k - 11.5) * 0.29, 0.014), Vector3(0.026, 0.05, 0.003), PIT, 0.01)
		# overhead: a duct down the middle, cable trays either side
		_at(0, HIGH + 0.06, mid, Vector3(PI / 2, 0, 0))
		_plate(Vector3.ZERO, Vector3(HALF * 2, long, 0.03), QUILT)
		_plate(Vector3(0, 0, 0.03), Vector3(0.5, long, 0.12), STEEL, 0.06)
		for k in 12:
			_plate(Vector3(0, (k - 5.5) * 0.6, 0.15), Vector3(0.52, 0.045, 0.012), EDGE)
		for s: float in [-1, 1]:
			for j in 4:
				_plate(Vector3(s * (0.42 + 0.05 * j), 0, 0.03), Vector3(0.034, long, 0.03 + 0.012 * (j % 2)), [SEAL, Color("7c4a26"), SEAL, Color("3f5358")][j], 0.012)

	func ribs(z: float) -> void:
		for s: float in [-1, 1]:
			_at(s * (HALF + 0.06), HIGH * 0.42, z, Vector3(0, -s * PI / 2, 0))
			_plate(Vector3(0, 0, 0), Vector3(0.13, HIGH * 0.84, 0.12), STEEL, 0.02, 0, true)
			for k in 5:
				_plate(Vector3(0, -0.7 + k * 0.33, 0.12), Vector3(0.05, 0.1, 0.004), PIT, 0.02)
			_at(s * (HALF - 0.19), HIGH - 0.17, z, Vector3(0, -s * PI / 2, 0) + Vector3(0, 0, 0))
			frame = Transform3D(Basis(Vector3.UP, -s * PI / 2) * Basis(Vector3.RIGHT, 0.86), Vector3(s * (HALF - 0.13), HIGH - 0.21, z))
			_plate(Vector3(0, 0, -0.06), Vector3(0.13, 0.62, 0.12), STEEL, 0.02, 0, true)
		_at(0, HIGH + 0.06, z, Vector3(PI / 2, 0, 0))
		_plate(Vector3.ZERO, Vector3(HALF * 2 - 0.6, 0.13, 0.13), STEEL, 0.02, 0, true)

	## One side: quilted liner, a window in every other bay, and the bench.
	func side(s: float) -> void:
		var bays := roundi((BACK - FRONT) / RIB)
		_at(s * (HALF + 0.2), HIGH * 0.5, 0, Vector3(0, -s * PI / 2, 0))
		for e: Array in [[0.28, 1.14], [1.94, 1.0]]:   # behind the liner, below and above the windows
			_plate(Vector3(0, float(e[0]) - HIGH * 0.5 , 0), Vector3(BACK - FRONT, e[1], 0.02), PIT)
		for k in bays:
			if k % 2 == 0:
				_at(s * (HALF + 0.2), 1.28, FRONT + (k + 0.5) * RIB, Vector3(0, -s * PI / 2, 0))
				_plate(Vector3.ZERO, Vector3(RIB, 0.7, 0.02), PIT)
			else:
				for e: float in [-1, 1]:
					_at(s * (HALF + 0.2), 1.28, FRONT + (k + 0.5 + e * 0.4) * RIB, Vector3(0, -s * PI / 2, 0))
					_plate(Vector3.ZERO, Vector3(RIB * 0.24, 0.7, 0.02), PIT)
		for k in bays:
			var z := FRONT + (k + 0.5) * RIB
			_at(s * (HALF + 0.1), 0, z, Vector3(0, -s * PI / 2, 0))
			var window := k % 2 == 1
			for row in 5:
				var y := 0.2 + row * 0.36
				if window and row in [3]:
					continue
				for col in 2:
					_plate(Vector3((col - 0.5) * 0.52, y, 0.0), Vector3(0.5, 0.34, 0.035), QUILT if (row + col) % 2 else QUILT.lightened(0.06), 0.05)
					_plate(Vector3((col - 0.5) * 0.52, y, 0.035), Vector3(0.05, 0.05, 0.008), EDGE, 0.02)
			if window:
				_plate(Vector3(0, 1.28, 0.0), Vector3(1.04, 0.35, 0.02), QUILT, 0.04)
				for e: Array in [[0, 0.17, 0.62, 0.05], [0, -0.17, 0.62, 0.05], [0.31, 0, 0.05, 0.3], [-0.31, 0, 0.05, 0.3]]:
					_plate(Vector3(e[0], 1.28 + float(e[1]), 0.02), Vector3(e[2], e[3], 0.035), EDGE, 0.015)
			# upper corner, cut off, with a cable run
			frame = Transform3D(Basis(Vector3.UP, -s * PI / 2) * Basis(Vector3.RIGHT, 0.86), Vector3(s * (HALF - 0.06), HIGH - 0.14, z))
			_plate(Vector3(0, 0, -0.02), Vector3(RIB - 0.13, 0.62, 0.02), LINER, 0.03)
			for j in 3:
				_plate(Vector3(0, 0.12 - 0.09 * j, 0.0), Vector3(RIB, 0.028, 0.028), [SEAL, Color("7c4a26"), SEAL][j], 0.01)
			# bench: tube frame, sling seat, crossed webbing behind
			_at(s * (HALF - 0.23), 0.445, z, Vector3(-PI / 2, 0, 0))
			_plate(Vector3.ZERO, Vector3(0.44, RIB - 0.06, 0.018), WEB, 0.02)
			for j in 2:
				_plate(Vector3(0, (j - 0.5) * 0.56, 0.018), Vector3(0.42, 0.5, 0.012), WEB.darkened(0.25), 0.05)
			_at(s * (HALF - 0.46), 0.43, z, Vector3(0, -s * PI / 2, 0))
			_plate(Vector3.ZERO, Vector3(RIB, 0.04, 0.04), EDGE, 0.014, 0, true)
			for e: float in [-1, 1]:
				_plate(Vector3(e * 0.5, -0.22, 0.0), Vector3(0.03, 0.44, 0.03), EDGE, 0.01, 0, true)
			_at(s * (HALF + 0.02), 0, z, Vector3(0, -s * PI / 2, 0))
			for j in 2:   # two seats to a bay
				var x := (j - 0.5) * 0.56
				for e: float in [-1, 1]:
					_plate(Vector3(x + e * 0.15, 0.8, 0.045), Vector3(0.032, 0.74, 0.006), WEB)
					_plate(Vector3(x + e * 0.15, 0.93, 0.051), Vector3(0.06, 0.045, 0.012), EDGE, 0.01)
				for h: float in [0.6, 1.06]:
					_plate(Vector3(x, h, 0.041), Vector3(0.36, 0.03, 0.004), WEB.darkened(0.2))
				_plate(Vector3(x, 0.52, 0.03), Vector3(0.09, 0.06, 0.02), EDGE, 0.015)

	## The front bulkhead, a door in it, the cockpit's back and the ramp.
	func ends() -> void:
		_at(0, 0, FRONT + 0.02)
		for s: float in [-1, 1]:
			_plate(Vector3(s * 1.07, HIGH * 0.5, 0), Vector3(1.06, HIGH + 0.1, 0.05), LINER, 0.03)
			_plate(Vector3(s * 1.07, 0.55, 0.05), Vector3(0.86, 0.8, 0.02), QUILT, 0.06)
			_plate(Vector3(s * 0.52, HIGH * 0.5, 0.0), Vector3(0.09, HIGH, 0.12), STEEL, 0.02)
			for k in 6:
				_plate(Vector3(s * 0.52, 0.2 + k * 0.34, 0.12), Vector3(0.05, 0.12, 0.004), SAFETY if k % 2 else SEAL)
		_plate(Vector3(0, HIGH - 0.1, 0), Vector3(1.1, 0.34, 0.12), STEEL, 0.03)
		# a rack of boxes with their own small lights
		for k in 3:
			_plate(Vector3(1.05, 1.15 + 0.24 * k, 0.05), Vector3(0.62, 0.21, 0.12), STEEL, 0.02)
			_plate(Vector3(1.05, 1.15 + 0.24 * k, 0.17), Vector3(0.56, 0.16, 0.006), SEAL, 0.015)
			for j in 4:
				_plate(Vector3(0.86 + 0.05 * j, 1.19 + 0.24 * k, 0.176), Vector3(0.018, 0.018, 0.004), WARM if (j + k) % 3 else LIGHT)
			_plate(Vector3(1.22, 1.14 + 0.24 * k, 0.176), Vector3(0.12, 0.06, 0.012), EDGE, 0.02)
		_plate(Vector3(-1.05, 1.5, 0.05), Vector3(0.5, 0.62, 0.12), STEEL, 0.05)   # a locker
		_plate(Vector3(-1.05, 1.5, 0.17), Vector3(0.44, 0.56, 0.012), LINER, 0.04)
		_plate(Vector3(-0.88, 1.5, 0.182), Vector3(0.035, 0.13, 0.02), EDGE, 0.01)
		_plate(Vector3(-1.05, 1.72, 0.182), Vector3(0.3, 0.05, 0.004), SAFETY.darkened(0.3))
		# the cockpit: two seats, a sill of instruments, the frame of the windscreen
		var z := FRONT - 1.75
		for s: float in [-1, 1]:
			_at(s * 0.52, 0, FRONT - 0.85)
			_plate(Vector3(0, 0.82, 0), Vector3(0.5, 0.85, 0.14), SEAL, 0.09, 0, true)
			_plate(Vector3(0, 1.36, 0.0), Vector3(0.28, 0.2, 0.12), SEAL, 0.06, 0, true)
			_plate(Vector3(0, 0.3, -0.45), Vector3(0.5, 0.2, 0.55), SEAL, 0.05, 0, true)
			_at(s * 1.2, 1.1, FRONT - 0.9, Vector3(0, -s * PI / 2, 0))
			_plate(Vector3.ZERO, Vector3(1.9, 2.4, 0.05), QUILT.darkened(0.3))
		_at(0, 0.72, z + 0.35, Vector3(-0.75, 0, 0))
		_plate(Vector3.ZERO, Vector3(2.3, 0.5, 0.06), SEAL, 0.05, 0, true)
		for k in 9:
			_plate(Vector3((k - 4) * 0.235, 0.05, 0.06), Vector3(0.19, 0.15, 0.008), [LIGHT, WARM, EDGE][k % 3] if k != 4 else LIGHT, 0.02)
			for j in 3:
				_plate(Vector3((k - 4) * 0.235 + (j - 1) * 0.055, -0.13, 0.06), Vector3(0.024, 0.024, 0.014), WARM if (k * 3 + j) % 5 == 0 else EDGE, 0.006)
		_at(0, 0, z)
		_plate(Vector3(0, 0.35, -0.1), Vector3(2.5, 0.9, 0.2), SEAL)
		_plate(Vector3(0, 2.12, -0.05), Vector3(2.5, 0.4, 0.4), SEAL, 0.05)
		for x: float in [-1.12, 1.12]:
			_plate(Vector3(x, 1.4, 0), Vector3(0.09, 1.4, 0.1), STEEL, 0.02, 0, true)
		_at(0, HIGH + 0.05, FRONT - 0.9, Vector3(PI / 2, 0, 0))
		_plate(Vector3.ZERO, Vector3(2.5, 1.9, 0.04), QUILT.darkened(0.4))
		for j in 12:
			_plate(Vector3((j % 6 - 2.5) * 0.12, 0.25 - 0.15 * (j / 6), 0.04), Vector3(0.05, 0.05, 0.02), WARM if j in [2, 7] else EDGE, 0.01)
		_at(0, -0.12, FRONT - 0.9, Vector3(-PI / 2, 0, 0))
		_plate(Vector3.ZERO, Vector3(2.5, 1.9, 0.1), DECK)

	## The back of it: the last of the skin and the ramp, shut. It comes off.
	func ramp() -> void:
		frame = Transform3D(Basis(Vector3.UP, PI) * Basis(Vector3.RIGHT, -0.22), Vector3(0, HIGH * 0.5, BACK + 0.12))
		_plate(Vector3.ZERO, Vector3(HALF * 2 + 0.2, HIGH + 0.4, 0.05), LINER)
		for k in 6:
			_plate(Vector3(0, -0.95 + 0.38 * k, 0.05), Vector3(HALF * 2 - 0.5, 0.09, 0.05), STEEL, 0.02)
		for s: float in [-1, 1]:
			_plate(Vector3(s * 1.2, 0, 0.05), Vector3(0.1, HIGH, 0.09), STEEL, 0.02)
			for k in 4:
				_plate(Vector3(s * 1.38, -0.7 + 0.45 * k, 0.05), Vector3(0.09, 0.24, 0.01), SAFETY)

	## The set over the aisle: where Command's voice comes from.
	func set_radio(at: Vector3) -> void:
		# two arms from the roof, and a box with its face down and to the bench
		for s: float in [-1, 1]:
			_at(at.x, (HIGH + at.y) * 0.5 + 0.12, at.z + s * 0.17)
			_plate(Vector3(0, 0, -0.012), Vector3(0.03, HIGH - at.y - 0.14, 0.024), SEAL, 0.006, 0, true)
		_at(at.x, at.y + 0.13, at.z - 0.2)
		_plate(Vector3.ZERO, Vector3(0.24, 0.17, 0.4), STEEL, 0.03, 0, true)
		_at(at.x, at.y + 0.045, at.z, Vector3(PI / 2, 0, 0))
		_plate(Vector3.ZERO, Vector3(0.2, 0.36, 0.008), SEAL, 0.02)
		_plate(Vector3(0, 0, 0.008), Vector3(0.08, 0.07, 0.006), EDGE, 0.015)
		_at(at.x - 0.12, at.y + 0.13, at.z, Vector3(0, -PI / 2, 0))
		_plate(Vector3(0, 0, 0), Vector3(0.36, 0.14, 0.008), SEAL, 0.02)
		for k in 6:
			_plate(Vector3(-0.08, 0.05 - 0.02 * k, 0.008), Vector3(0.15, 0.009, 0.004), EDGE)
		_plate(Vector3(0.09, -0.02, 0.008), Vector3(0.12, 0.05, 0.004), LIGHT, 0.01)


const VIEW := """
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;
// Sky going by outside, far enough off that it hardly moves.
uniform vec3 high : source_color = vec3(0.16, 0.2, 0.3);
uniform vec3 low : source_color = vec3(0.75, 0.55, 0.4);
uniform sampler2D cloud : repeat_enable, filter_linear_mipmap;
uniform float speed = 0.05;
uniform float power = 1.0;
uniform float flash = 0.0;
void fragment() {
	vec2 p = UV;
	float a = texture(cloud, p * vec2(0.35, 0.8) + vec2(TIME * speed, 0.0)).r;
	float b = texture(cloud, p * vec2(0.9, 1.7) + vec2(TIME * speed * 2.3, 0.3)).r;
	float c = smoothstep(0.42, 0.75, a * 0.65 + b * 0.35 + (p.y - 0.5) * 0.35);
	vec3 sky = mix(high, low, smoothstep(0.1, 0.62, p.y));
	ALBEDO = mix(sky, mix(high, low, 0.35) * 0.55, c * 0.9) * power + vec3(1.0, 0.95, 0.88) * flash;
}
"""


func _make() -> void:
	var trunk := Fit.new()
	trunk.trunk()
	for k in roundi((BACK - FRONT) / RIB) + 1:
		trunk.ribs(FRONT + k * RIB)
	trunk.ends()
	trunk.side(1.0)
	trunk.done(self, "Trunk")
	var tail := Fit.new()
	tail.ramp()
	ramp = tail.done(self, "Ramp")
	var other := Fit.new()
	other.side(-1.0)
	wall = Node3D.new()
	add_child(wall)
	other.done(wall, "Wall")
	var sh := Shader.new()
	sh.code = VIEW
	glass = ShaderMaterial.new()
	glass.shader = sh
	var noise := NoiseTexture2D.new()
	var fast := FastNoiseLite.new()
	fast.seed = 4
	fast.frequency = 0.006
	fast.fractal_octaves = 5
	noise.noise = fast
	noise.seamless = true
	noise.width = 512
	noise.height = 512
	glass.set_shader_parameter("cloud", noise)
	for s: float in [-1.0, 1.0]:
		for k in [1, 3, 5]:
			var q := _pane(Vector2(0.6, 0.32), glass)
			q.position = Vector3(s * (HALF + 0.075), 1.28, FRONT + (k + 0.5) * RIB)
			q.rotation.y = -s * PI / 2
			if s < 0.0:
				q.reparent(wall)
	far = glass.duplicate()
	var screen := _pane(Vector2(2.4, 1.3), far)
	screen.position = Vector3(0, 1.45, FRONT - 1.95)
	windscreen = screen
	# light: a cold one from the cockpit, warm ones along the roof
	for z: float in [-2.2, 0.0, 2.2]:
		var l := _light(Vector3(0, HIGH - 0.24, z), Color(1.0, 0.8, 0.58), 1.0 if z == 0.0 else 0.4, 4.2)
		lamps.append(l)
		var bar := _pane(Vector2(0.1, 0.5), _lit(Color(1.0, 0.82, 0.6) * 2.2))
		bar.position = Vector3(0, HIGH - 0.115, z)
		bar.rotation.x = PI / 2
		l.shadow_enabled = z == 0.0
	_light(Vector3(0, 1.5, FRONT - 1.2), Color(0.55, 0.72, 1.0), 0.9, 4.0)
	# the day in at the windows on the far side
	for z: float in [-1.8, 0.6, 3.0]:
		sun.append(_light(Vector3(HALF - 0.1, 1.35, z), Color(1.0, 0.62, 0.42), 0.35, 2.0))
	alarm = _light(Vector3(0, HIGH - 0.3, 1.1), Color(1.0, 0.1, 0.06), 0.0, 7.0)


func _pane(size: Vector2, mat: Material) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = size
	m.mesh = q
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(m)
	return m


func _lit(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = c
	return m


func _light(at: Vector3, c: Color, energy: float, reach: float) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.position = at
	l.light_color = c
	l.light_energy = energy
	l.omni_range = reach
	l.light_volumetric_fog_energy = 0.0
	add_child(l)
	return l


## What the pilots see, pushed back so that there is room for a model in front of it.
func outside(back := 26.0) -> void:
	windscreen.position.z = FRONT - 1.9 - back
	windscreen.scale = Vector3(1.0 + back, 1.0 + back * 0.55, 1.0)


## The radio, its switch where a hand comes up to at `at`.
func radio(at: Vector3) -> void:
	radio_at = at
	var f := Fit.new()
	f.set_radio(at)
	f.done(self, "Radio")
	on_air = Dropship.soft(self, at + Vector3(-0.13, 0.17, 0.12), Color(1.0, 0.25, 0.08), 3.0, 0.05)
	lever = Node3D.new()
	add_child(lever)
	lever.position = at + Vector3(0, 0.035, 0)
	var arm := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.006
	cyl.bottom_radius = 0.009
	cyl.height = 0.045
	arm.mesh = cyl
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.7, 0.7, 0.68)
	steel.metallic = 0.8
	steel.roughness = 0.35
	arm.material_override = steel
	arm.position.y = -0.02
	lever.add_child(arm)
	lever.rotation.x = 0.45


func switch(on: bool) -> void:
	lever.rotation.x = 0.45 if on else -0.45
	on_air.visible = on


## Where somebody sits: feet, and what they face. `side` 1 or -1, `z` along it.
func seat(side: float, z: float) -> Array:
	return [global_position + Vector3(side * SEAT, 0, z), global_position + Vector3(0, 0, z)]
