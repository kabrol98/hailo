extends Node3D
## The four keys: spines a forearm long out of the things that carried them,
## each with its own light in it, laid in a foam tray. They answer one another.

const SIDES := 16
const TINTS := [Color(0.75, 0.25, 1.0), Color(1.0, 0.45, 0.12), Color(0.25, 0.75, 1.0), Color(0.35, 1.0, 0.45)]

var spines: Array[Node3D] = []
var _glow: Array[StandardMaterial3D] = []
var _light: OmniLight3D
var _rest: Array[Transform3D] = []


static func build(parent: Node, count := 4) -> Node3D:
	var k: Node3D = load("res://scripts/cutscene/keys.gd").new()
	k.name = "Keys"
	parent.add_child(k)
	k._make(count)
	return k


## The four strapped together at the root to be held up, points fanned out and
## the light in each one facing whoever holds them: no tray.
static func bundle(parent: Node) -> Node3D:
	var k: Node3D = load("res://scripts/cutscene/keys.gd").new()
	k.name = "Keys"
	parent.add_child(k)
	k._make(4, true)
	return k


class Tray extends "res://scripts/environment/weathered_kit.gd":
	func fill(parent: Node) -> void:
		frame = Transform3D(Basis(Vector3.RIGHT, -PI / 2), Vector3.ZERO)
		_plate(Vector3.ZERO, Vector3(0.62, 0.86, 0.05), STEEL, 0.05, 0, true)
		_plate(Vector3(0, 0, 0.05), Vector3(0.54, 0.78, 0.03), Color("15191a"), 0.03)
		for s: float in [-1, 1]:
			_plate(Vector3(s * 0.29, 0, 0.05), Vector3(0.035, 0.84, 0.05), EDGE, 0.012)
			_plate(Vector3(0, s * 0.41, 0.05), Vector3(0.6, 0.035, 0.05), EDGE, 0.012)
			_plate(Vector3(s * 0.29, 0, 0.10), Vector3(0.05, 0.14, 0.012), SAFETY, 0.01)
		var m := MeshInstance3D.new()
		m.mesh = _finish()
		parent.add_child(m)


func _make(count: int, tied := false) -> void:
	if not tied:
		Tray.new().fill(self)
	for i in count:
		var n := Node3D.new()
		add_child(n)
		n.position = Vector3(0.0, 0.115, (i - (count - 1) * 0.5) * 0.18)
		n.rotation = Vector3(0, [0.08, -0.05, 0.1, -0.1][i % 4] + (PI if i % 2 else 0.0), [0.4, 1.9, 3.3, 5.0][i % 4] * 0.0)
		if tied:
			var fan := (i - 1.5) * -0.30
			var up := Vector3(-sin(fan), cos(fan), 0)
			n.basis = Basis(Vector3.BACK, PI / 2 + fan) * Basis(Vector3.RIGHT, 1.25)
			n.position = Vector3(0.026 * (i - 1.5), -0.10, 0.012 * (i % 2)) + up * 0.23
		_spine(n, i)
		spines.append(n)
		_rest.append(n.transform)
	if tied:
		for y: float in [-0.055, -0.02]:
			var band := MeshInstance3D.new()
			var ring := TorusMesh.new()
			ring.inner_radius = 0.066
			ring.outer_radius = 0.08
			band.mesh = ring
			var web := StandardMaterial3D.new()
			web.albedo_color = Color(0.09, 0.085, 0.07)
			web.roughness = 0.9
			band.material_override = web
			band.position.y = y
			band.scale = Vector3(1, 1.6, 0.72)
			add_child(band)
	_light = OmniLight3D.new()
	_light.position = Vector3(0, 0.42, 0)
	_light.light_color = Color(0.8, 0.55, 1.0)
	_light.omni_range = 2.4
	_light.light_energy = 0.0
	_light.light_volumetric_fog_energy = 0.0
	add_child(_light)


## A curved horn with a groove down it, and the light in the groove.
func _spine(n: Node3D, which: int) -> void:
	var st := SurfaceTool.new()
	var lit := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	lit.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 40 + which
	var rows := 26
	var ring := func(u: float, j: int) -> Vector3:
		var a := TAU * j / SIDES
		var knot := 1.0 + 0.10 * sin(u * 34.0 + which) + (0.45 * exp(-pow((u - 0.06) / 0.05, 2.0)))
		var r := 0.036 * pow(1.0 - u, 0.7) * knot * (0.8 if j in [3, 4] else 1.0) + 0.002
		var bow := Vector3(0, 0.045 * sin(PI * u), 0.03 * sin(PI * u * 1.3 + which))
		return Vector3(-0.23 + 0.46 * u, 0, 0) + bow + Vector3(0, sin(a), cos(a)) * r
	for i in rows:
		for j in SIDES:
			var u := float(i) / rows
			var w := float(i + 1) / rows
			var q := [ring.call(u, j), ring.call(u, (j + 1) % SIDES), ring.call(w, (j + 1) % SIDES), ring.call(w, j)]
			var to := lit if j == 3 and i > 2 and i < rows - 4 else st
			for k: int in [0, 1, 2, 0, 2, 3]:
				to.set_uv(Vector2(float(j + (1 if k in [1, 2] else 0)) / SIDES, (w if k in [2, 3] else u) * 3.0))
				to.add_vertex(q[k])
	for j in SIDES:   # where it was torn out
		for v: Vector3 in [ring.call(0.0, j), Vector3(-0.215, 0, 0), ring.call(0.0, (j + 1) % SIDES)]:
			st.set_uv(Vector2(0.5, 0.5))
			st.add_vertex(v)
	for side: Array in [[st, null], [lit, null]]:
		(side[0] as SurfaceTool).generate_normals()
	var hide := StandardMaterial3D.new()
	hide.albedo_texture = load("res://assets/environment/cuticle.png")
	hide.albedo_color = [Color(0.44, 0.38, 0.42), Color(0.46, 0.41, 0.36), Color(0.38, 0.41, 0.45), Color(0.39, 0.42, 0.37)][which % 4]
	hide.roughness = 0.38
	hide.rim_enabled = true
	hide.rim = 0.4
	var m := MeshInstance3D.new()
	m.mesh = st.commit()
	m.material_override = hide
	n.add_child(m)
	var g := StandardMaterial3D.new()
	g.albedo_color = Color(0.02, 0.015, 0.02)
	g.emission_enabled = true
	g.emission = TINTS[which % 4]
	g.emission_energy_multiplier = 0.4
	_glow.append(g)
	var v := MeshInstance3D.new()
	v.mesh = lit.commit()
	v.material_override = g
	n.add_child(v)


## Moves them: `t` the scene's clock, `awake` how alive they are, `beat`
## seconds between the pulses they share.
func stir(t: float, awake: float, beat := 1.25) -> float:
	var f := fposmod(t, beat) / beat
	var pulse := exp(-f * 7.0) + 0.55 * exp(-absf(f - 0.24) * 16.0)
	for i in spines.size():
		var kick := pulse * awake
		spines[i].transform = _rest[i]
		spines[i].position.y += 0.012 * kick
		spines[i].rotation += Vector3(0.12 * sin(i * 2.1) * kick, 0.13 * sin(t * 23.0 + i) * kick, 0.07 * kick * (1.0 if i % 2 else -1.0))
		_glow[i].emission_energy_multiplier = 0.5 + (0.6 + 5.0 * pulse) * awake
	_light.light_energy = (0.35 + 1.3 * pulse) * awake
	return pulse
