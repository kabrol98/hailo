extends Node3D
## The Shrike's missile in flight: the model from its own tubes, a flame, and
## the smoke it leaves. It draws no random number: puffs go by their count.

const Arsenal = preload("res://scripts/arsenal/arsenal.gd")

const PUFFS := 34
const EVERY := 0.022
const TAIL := 0.17

var _smoke: MultiMeshInstance3D
var _born := PackedFloat32Array()
var _next := 0
var _t := 0.0
var _due := 0.0
static var _mesh: QuadMesh


func _init() -> void:
	if Arsenal.available("missile"):
		add_child(Arsenal.build("missile"))
	else:
		var plain := MeshInstance3D.new()
		var c := CylinderMesh.new()
		c.top_radius = 0.02
		c.bottom_radius = 0.03
		c.height = 0.34
		c.radial_segments = 12
		plain.mesh = c
		plain.rotation.x = -PI / 2
		add_child(plain)
	for n: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_smoke = MultiMeshInstance3D.new()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = _puff()
	mm.instance_count = PUFFS
	for i in PUFFS:
		mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * 0.001), Vector3.ZERO))
	_smoke.multimesh = mm
	_smoke.top_level = true
	_smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_smoke.custom_aabb = AABB(Vector3.ONE * -400.0, Vector3.ONE * 800.0)
	add_child(_smoke)
	_born.resize(PUFFS)
	_born.fill(-9.0)


func _physics_process(delta: float) -> void:
	_t += delta
	_due -= delta
	var mm := _smoke.multimesh
	if _due <= 0.0:
		_due += EVERY
		_born[_next] = _t
		mm.set_instance_transform(_next, Transform3D(Basis(), global_transform * Vector3(0, 0, TAIL)))
		_next = (_next + 1) % PUFFS
	for i in PUFFS:
		var age := (_t - _born[i]) / (EVERY * PUFFS)
		if age > 1.0:
			continue
		var x := mm.get_instance_transform(i)
		var wide := 0.10 + 0.42 * sqrt(age)
		x.basis = Basis().scaled(Vector3.ONE * wide)
		mm.set_instance_transform(i, x)
		# lit by the motor for its first moments
		var hot := clampf(1.0 - age * 9.0, 0.0, 1.0)
		var c := Color(0.62, 0.61, 0.60).lerp(Color(3.2, 1.5, 0.45), hot)
		c.a = (1.0 - age) * lerpf(0.34, 0.9, hot)
		mm.set_instance_color(i, c)


static func _puff() -> QuadMesh:
	if _mesh == null:
		_mesh = QuadMesh.new()
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.add_point(0.45, Color(1, 1, 1, 0.55))
		g.set_color(g.get_point_count() - 1, Color(1, 1, 1, 0))
		var t := GradientTexture2D.new()
		t.gradient = g
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(1.0, 0.5)
		t.width = 64
		t.height = 64
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		m.billboard_keep_scale = true
		m.vertex_color_use_as_albedo = true
		m.albedo_texture = t
		_mesh.material = m
	return _mesh
