extends Node3D
## A Kestrel cargo lifter, whole and flying: the wreck's own panels
## (scripts/environment/kestrel.gd) on level bodies, with running lights, a
## search light and burning engines. Nose along -Z.

const Kestrel = preload("res://scripts/environment/kestrel.gd")

const SEARCH := 15.0

var lamps: Array[Node3D] = []
var beam: SpotLight3D
## What the engines light round them.
var flare: OmniLight3D
var jets: Array[MeshInstance3D] = []
var _power := 1.0


static func build(parent: Node, search := true, open := false) -> Node3D:
	var d: Node3D = load("res://scripts/cutscene/dropship.gd").new()
	parent.add_child(d)
	d._make(search, open)
	return d


func _make(search: bool, open: bool) -> void:
	var hull := _body(Vector3(0, 1.4, 0))
	var cabin := _body(Vector3(0, 1.0, -8.2))
	var wing := _body(Vector3(5.5, 3.2, 0.5))
	var other := _body(Vector3(-5.5, 3.2, 0.5), Vector3(0, PI, 0))
	var engine := _body(Vector3(-8.0, 2.4, 0.8), Vector3(PI * 0.5, 0, 0))
	var k := Kestrel.new()
	k.open = open
	k.cargo(self, hull, cabin, wing, engine)
	k._wing(other.transform, 9.0, 3.2, 0.35, k.HIDE, k.RESCUE)
	k._engine(Transform3D(engine.basis, Vector3(8.0, 2.4, 0.8)))
	if open:
		_tail(k)
	k.mount(self)
	for l: Array in [[Vector3(0, -0.75, -10.4), Color(0.86, 0.93, 1.0), 10.0, 0.75],
			[Vector3(10.0, 3.4, 0.5), Color(0.2, 1.0, 0.4), 5.0, 0.8], [Vector3(-10.0, 3.4, 0.5), Color(1.0, 0.12, 0.08), 5.0, 0.8],
			[Vector3(0, -1.0, 2.0), Color(1.0, 0.12, 0.08), 5.0, 0.8]]:
		lamps.append(soft(self, l[0], l[1], l[2], l[3]))
	for x: float in [-8.0, 8.0]:
		jets.append(soft(self, Vector3(x, 2.4, 3.4), Color(0.45, 0.72, 1.0), 3.5, 2.6))
	flare = OmniLight3D.new()
	flare.position = Vector3(0, 0.5, 5.0)
	flare.light_color = Color(0.6, 0.78, 1.0)
	flare.light_energy = 9.0
	flare.omni_range = 26.0
	add_child(flare)
	if search:
		beam = SpotLight3D.new()
		beam.position = Vector3(0, -0.8, -10.5)
		beam.rotation.x = -0.42
		beam.light_color = Color(0.86, 0.93, 1.0)
		beam.light_energy = SEARCH
		beam.spot_range = 110.0
		beam.spot_angle = 11.0
		beam.spot_attenuation = 0.7
		beam.light_volumetric_fog_energy = 2.4
		beam.shadow_enabled = true
		add_child(beam)


## Its hold, and the ramp down to `drop` metres under it.
var inside: Node3D
const HOLD_AT := Vector3(0, -0.32, 2.75)


func _tail(k: Object) -> void:
	inside = load("res://scripts/cutscene/hold.gd").build(self, Vector3.ZERO)
	inside.position = HOLD_AT
	inside.ramp.visible = false
	for l: OmniLight3D in inside.sun:
		l.visible = false
	inside.windscreen.visible = false
	inside.glass.set_shader_parameter("high", Color(0.02, 0.025, 0.05))
	inside.glass.set_shader_parameter("low", Color(0.16, 0.07, 0.04))
	k.frame = Transform3D(Basis.IDENTITY, Vector3(0, 0, 6.36))
	for s: float in [-1, 1]:
		k._plate(Vector3(s * 2.2, 1.4, 0), Vector3(1.1, 4.0, 0.16), k.HIDE, 0.3)
		k._plate(Vector3(s * 1.72, 0.85, 0.05), Vector3(0.16, 2.6, 0.2), k.RESCUE, 0.03)
	k._plate(Vector3(0, 2.72, 0), Vector3(3.6, 1.35, 0.16), k.HIDE, 0.1)
	k._plate(Vector3(0, -0.47, 0), Vector3(3.6, 0.26, 0.16), k.STEEL)
	k._plate(Vector3(0, 2.05, 0.1), Vector3(3.2, 0.12, 0.16), k.RESCUE, 0.03)


## The ramp, down to a floor `drop` metres under the ship's own origin.
func ramp(drop: float) -> void:
	var k := Kestrel.new()
	var high := drop + HOLD_AT.y
	var long := sqrt(high * high + 9.0)
	k.frame = Transform3D(Basis(Vector3.RIGHT, -PI / 2 + atan2(high, 3.0)), Vector3(0, HOLD_AT.y - high * 0.5, 6.5 + 1.5))
	k._plate(Vector3(0, 0, -0.1), Vector3(3.1, long, 0.1), k.STEEL, 0.05, 0, true)
	for i in 9:
		k._plate(Vector3(0, (i - 4) * long / 9.5, 0), Vector3(2.8, 0.07, 0.025), k.EDGE, 0.01)
	for s: float in [-1, 1]:
		k._plate(Vector3(s * 1.46, 0, 0), Vector3(0.1, long, 0.05), k.RESCUE, 0.02)
	k.mount(self)


## 1: engines and lights as they should be. 0: dead.
func power(v: float) -> void:
	_power = v
	for l in lamps:
		l.visible = v > 0.02
		l.transparency = 1.0 - clampf(v, 0.0, 1.0)
	for j in jets:
		j.visible = v > 0.02
		j.scale = Vector3.ONE * (0.5 + 0.5 * v)
	if flare != null:
		flare.light_energy = 9.0 * v
	if beam != null:
		beam.light_energy = SEARCH * v


## What Kestrel dresses: a transform with the collider and mesh it expects.
func _body(pos: Vector3, rot := Vector3.ZERO) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	n.rotation = rot
	n.add_child(Node3D.new())
	n.add_child(Node3D.new())
	add_child(n)
	return n


static var _halo: GradientTexture2D


## A light seen from far off: a hot middle in a wide faint bloom. It faces the
## camera and shows through fog.
static func soft(parent: Node, at: Vector3, c: Color, energy: float, size: float) -> MeshInstance3D:
	if _halo == null:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.06, 0.16, 0.3, 0.55, 1.0])
		g.colors = PackedColorArray([Color.WHITE, Color(0.6, 0.6, 0.6), Color(0.05, 0.05, 0.05), Color(0.012, 0.012, 0.012), Color(0.0025, 0.0025, 0.0025), Color.BLACK])
		_halo = GradientTexture2D.new()
		_halo.gradient = g
		_halo.use_hdr = true
		_halo.width = 256
		_halo.height = 256
		_halo.fill = GradientTexture2D.FILL_RADIAL
		_halo.fill_from = Vector2(0.5, 0.5)
		_halo.fill_to = Vector2(1.0, 0.5)
	var m := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2.ONE * size * 3.0
	m.mesh = q
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.billboard_keep_scale = true
	mat.albedo_texture = _halo
	mat.albedo_color = Color(c.r * energy, c.g * energy, c.b * energy)
	mat.disable_fog = true
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.position = at
	parent.add_child(m)
	return m


static var _wide: GradientTexture2D


## Light spread through cloud or smoke, `size` metres across, with no middle to it.
static func glow(parent: Node, at: Vector3, c: Color, energy: float, size: float) -> MeshInstance3D:
	if _wide == null:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array()
		g.colors = PackedColorArray()
		for i in 13:
			var r := i / 12.0
			var v := pow(1.0 - r * r, 2.5)
			g.add_point(r, Color(v, v, v))
		_wide = GradientTexture2D.new()
		_wide.gradient = g
		_wide.use_hdr = true
		_wide.width = 256
		_wide.height = 256
		_wide.fill = GradientTexture2D.FILL_RADIAL
		_wide.fill_from = Vector2(0.5, 0.5)
		_wide.fill_to = Vector2(1.0, 0.5)
	var m := soft(parent, at, c, energy, size / 3.0)
	(m.material_override as StandardMaterial3D).albedo_texture = _wide
	return m
