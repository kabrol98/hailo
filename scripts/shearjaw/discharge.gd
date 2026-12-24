## A short, tapered pressure jet and fragments of hot metal. Evaluate from
## elapsed time, including when the user steps backwards through a shot.
extends Node3D

const JET := """shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
uniform float age;
uniform vec3 spark = vec3(7.9, 2.15, 0.16);
uniform vec3 core = vec3(12.0, 7.0, 1.1);
uniform vec3 fringe = vec3(4.0, 0.55, 0.06);
uniform float slim = 0.0; // 1: the plumes thin out for an eye that looks along them
varying vec3 heat;
void vertex() {
	if (UV.y > 0.0) {
		// The direction and speed of a spark are constant per facet.
		VERTEX += NORMAL * (age * UV.y);
		VERTEX.y -= 4.905 * age * age;
		heat = spark * exp(-age * 23.0) * UV.x;
	} else {
		VERTEX.xy *= exp(-18.0 * age);
		VERTEX.z *= exp(-13.0 * age);
		heat = mix(core, fringe, UV.x) * exp(-age * 30.0);
	}
}
void fragment() {
	ALBEDO = heat * (1.0 - slim * smoothstep(0.72, 0.90, abs(dot(NORMAL, VIEW))));
	ALPHA = 0.74 * (1.0-smoothstep(0.091,0.148,age));
}
"""

var lamp := OmniLight3D.new()
var jet: MeshInstance3D
var iris: MeshInstance3D
var hot := ShaderMaterial.new()
var pilot := StandardMaterial3D.new()
var _lamp_gain := 1.0
static var _bead: SphereMesh
static var _plumes: Mesh
static var _shader: Shader


func _ready() -> void:
	lamp.light_color = Color(1.0, 0.44, 0.075)
	lamp.light_energy = 0
	lamp.omni_range = 1.65
	lamp.light_size = 0.045
	lamp.shadow_enabled = true
	lamp.shadow_normal_bias = 0.64
	lamp.shadow_bias = 0.018
	lamp.position.z = -0.073
	add_child(lamp)
	if DisplayServer.get_name() == "headless":
		return
	jet = MeshInstance3D.new()
	iris = MeshInstance3D.new()
	if not _bead:
		_bead = SphereMesh.new()
		_bead.radius = 0.021
		_bead.height = 0.042
		_bead.radial_segments = 16
		_bead.rings = 8
		_plumes = _build()
		_shader = Shader.new()
		_shader.code = JET
	pilot.emission_enabled = true
	pilot.emission = Color(1.0, 0.38, 0.054)
	iris.mesh = _bead
	iris.material_override = pilot
	iris.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	iris.position.z = 0.029
	add_child(iris)
	jet.mesh = _plumes
	jet.custom_aabb = AABB(Vector3(-1, -1, -1.5), Vector3(2, 2, 1.6))
	jet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hot.shader = _shader
	jet.material_override = hot
	add_child(jet)
	expose(0.0, -1.0)


func tint(color: Color, size := 1.0) -> void:
	lamp.light_color = color
	lamp.shadow_enabled = false
	if jet:
		var light := Vector3(color.r, color.g, color.b)
		hot.set_shader_parameter("spark", light * 6.4)
		jet.scale = Vector3.ONE * size
		if iris:   # see bare()
			hot.set_shader_parameter("core", Vector3.ONE * 2.1 + light * 8.6)
			hot.set_shader_parameter("fringe", light * 3.2)
			pilot.emission = color
			iris.scale = jet.scale


## For a gun that glows by itself and that the player looks along: no bead behind
## the jet, a jet that keeps its colour and isn't a ball when seen from behind,
## and a lamp that doesn't bleach the lip of the bore.
func bare(color: Color) -> void:
	_lamp_gain = 0.35
	lamp.light_specular = 0.2
	if not jet:
		return
	iris.queue_free()
	iris = null
	var light := Vector3(color.r, color.g, color.b)
	hot.set_shader_parameter("slim", 1.0)
	hot.set_shader_parameter("core", light * light * 1.3)
	hot.set_shader_parameter("fringe", light * light * 0.6)


static func _build() -> Mesh:
	var shape := SurfaceTool.new()
	shape.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 422
	_plume(shape, Vector3.FORWARD, 0.233, 0.045, 0.0)
	for i in 7:
		var radial := Vector3.RIGHT.rotated(Vector3.FORWARD, TAU * i / 7.0)
		var d := Vector3.FORWARD + radial * rng.randf_range(0.21, 0.53)
		_plume(shape, d.normalized(), rng.randf_range(0.073, 0.167), 0.017, 0.0)
	for i in 19:
		var d := Vector3(rng.randf_range(-0.74, 0.74), rng.randf_range(-0.74, 0.74), -1)
		var speed := rng.randf_range(2.2, 9.2)
		_plume(shape, d.normalized(), 0.0045 * speed, rng.randf_range(0.001, 0.0028), speed)
	shape.index()
	return shape.commit()


static func _plume(shape: SurfaceTool, axis: Vector3, span: float, width: float, speed: float) -> void:
	var side := axis.cross(Vector3.UP).normalized()
	var sides := 7 if speed == 0 else 4
	var profile := [Vector2(0.0, 0.4), Vector2(0.31, 1.0), Vector2(0.73, 0.43), Vector2(1.0, 0.01)]
	shape.set_normal(axis)
	for i in sides:
		for j in profile.size() - 1:
			for corner in [0, 1, 3, 0, 3, 2]:
				var p: Vector2 = profile[j + (corner & 1)]
				var dir := side.rotated(axis, (i + (corner >> 1)) * TAU / sides)
				shape.set_uv(Vector2(p.x, speed))
				shape.add_vertex(axis * p.x * span + dir * p.y * width)


func expose(pressure: float, age: float) -> void:
	var firing := age >= 0.0 and age < 0.15
	if not visible and pressure <= 0.02 and not firing:
		return
	visible = pressure > 0.02 or firing
	var blast := exp(-48.0 * age) if firing else 0.0
	lamp.light_energy = (0.18 * pressure + 3.2 * blast) * _lamp_gain
	if not visible or not jet:
		return
	if iris:
		pilot.emission_energy_multiplier = 6.0 * maxf(pressure, blast)
		iris.visible = pilot.emission_energy_multiplier > 0.12
	jet.visible = firing
	if firing:
		hot.set_shader_parameter("age", age)
