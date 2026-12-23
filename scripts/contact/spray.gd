extends Node3D
## The pooled visual side of a contact: flecks, puffs and ripples, each one
## MultiMesh and one draw. Instances are written once when something is struck
## and animated in the shaders, the oldest slot is reused, and nothing is drawn
## (or ticked) once the last one has died.
##
## Particles nodes are avoided on purpose. Every CPUParticles3D.new() seeds
## itself from the global random stream, which the enemies also draw from.

const Shaders = preload("res://scripts/shaders.gd")
const FLECKS := 256
const PUFFS := 48
const RIPPLES := 20

var _now := 0.0
var _warm := 3
var _sheets := {}


class Sheet:
	var node := MultiMeshInstance3D.new()
	var mm := MultiMesh.new()
	var mat := ShaderMaterial.new()
	var next := 0
	var until := 0.0
	var bounds := AABB()

	func _init(cap: int, mesh: Mesh, shader: Shader) -> void:
		mat.shader = shader
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.use_custom_data = true
		mm.mesh = mesh
		mm.instance_count = cap
		for i in cap:
			mm.set_instance_transform(i, Transform3D())
			mm.set_instance_custom_data(i, Color(-100.0, 0.1, 0.0, 0.0))
		node.multimesh = mm
		node.material_override = mat
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED

	func put(xf: Transform3D, color: Color, custom: Color, spread: float, dies: float, now: float) -> void:
		mm.set_instance_transform(next, xf)
		mm.set_instance_color(next, color)
		mm.set_instance_custom_data(next, custom)
		next = (next + 1) % mm.instance_count
		# Only as large as what is alive, so it is culled and lit like a thing
		# in one place.
		var box := AABB(xf.origin, Vector3.ZERO).grow(spread)
		bounds = box if now >= until else bounds.merge(box)
		until = maxf(until, dies)
		node.custom_aabb = bounds


func _ready() -> void:
	name = "ContactSpray"
	var card := QuadMesh.new()
	var flat := PlaneMesh.new()
	flat.size = Vector2.ONE
	_sheets = {"fleck": Sheet.new(FLECKS, card, preload("res://scripts/contact/fleck.gdshader")),
		"puff": Sheet.new(PUFFS, card, preload("res://scripts/contact/puff.gdshader")),
		"ripple": Sheet.new(RIPPLES, flat, preload("res://scripts/contact/ripple.gdshader"))}
	_sheets.puff.mat.set_shader_parameter("cloud", Shaders.noise_tex(Color.BLACK, Color.WHITE, 0.033, 256, 5))
	_sheets.ripple.mat.set_shader_parameter("current", Shaders.normal_tex(0.04, 256, 8.0))
	# Over the ford, under every other transparent thing: beams, bolts and smoke
	# stay in front of a ring.
	_sheets.ripple.mat.render_priority = -1
	for sheet: Sheet in _sheets.values():
		# The first few frames draw the empty pools, so the pipelines are built
		# while the level loads and not on the first shot.
		sheet.bounds = AABB(Vector3.ONE * -500.0, Vector3.ONE * 1000.0)
		sheet.node.custom_aabb = sheet.bounds
		add_child(sheet.node)


func _process(delta: float) -> void:
	if _warm > 0:
		_warm -= 1
		return
	_now += delta
	var live := false
	for sheet: Sheet in _sheets.values():
		sheet.node.visible = _now < sheet.until
		live = live or sheet.node.visible
		if sheet.node.visible:
			sheet.mat.set_shader_parameter("now", _now)
	set_process(live)


func fleck(at: Vector3, vel: Vector3, size: float, color: Color, life: float, form: Dictionary) -> void:
	var floor_y: float = form.get("floor", at.y - 50.0)
	var xf := Transform3D(vel, Vector3(size, form.get("streak", 0.0), form.get("drag", 0.8)),
		Vector3(floor_y, form.get("seed", 0.0), form.get("glow", 0.0)), at)
	_put("fleck", xf, color, Color(_now, life, form.get("gravity", 9.8), form.get("wet", 0.0)), 2.5, life)


func puff(at: Vector3, drift: Vector3, from: float, to: float, color: Color, life: float, floor_y: float, spin: float, start: float, glow := 0.0, stretch := 0.0) -> void:
	var xf := Transform3D(drift, Vector3(from, to, spin), Vector3(floor_y, start, glow), at)
	_put("puff", xf, color, Color(_now, life, stretch, 0.0), to * (1.0 + stretch) + 2.0, life)


func ripple(at: Vector3, width: float, strength: float, life: float, start: float) -> void:
	_put("ripple", Transform3D(Basis.from_scale(Vector3(width, 1.0, width)), at), Color(0.0, 0.0, 0.0, 0.0),
		Color(_now, life, strength, start), width, life)


## One low wave front running out from a boot to `reach`, and on with `drift`.
func surge(at: Vector3, drift: Vector3, reach: float, strength: float, life: float, start: float) -> void:
	var width := reach * 2.0 + 1.0
	_put("ripple", Transform3D(Basis.from_scale(Vector3(width, 1.0, width)), at), Color(0.6, reach, drift.x, drift.z),
		Color(_now, life, strength, start), width, life)


func _put(kind: String, xf: Transform3D, color: Color, custom: Color, spread: float, life: float) -> void:
	var sheet: Sheet = _sheets[kind]
	sheet.put(xf, color, custom, spread, _now + life, _now)
	sheet.node.visible = true
	sheet.mat.set_shader_parameter("now", _now)
	set_process(true)
