extends RefCounted
## What a big lit structure shows of itself down a dark valley. Room lights
## fade out with distance and the night's haze takes the rest, so from afar
## its windows are drawn as lit panes and its lamps as glows the haze doesn't
## hide. Dusk and night only (the "lamp_bulb" group, atmosphere.gd).

const GLOW := """shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, fog_disabled, shadows_disabled, cull_disabled;
instance uniform vec3 tint : source_color = vec3(1.0, 0.8, 0.5);
void vertex() {
	// face the camera, and never shrink under a few pixels
	vec3 at = (MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float r = length(MODEL_MATRIX[0].xyz) * clamp(-at.z / 40.0, 0.35, 3.0);
	POSITION = PROJECTION_MATRIX * vec4(at + vec3(VERTEX.xy * r, 0.25), 1.0);
}
void fragment() {
	float d = length(UV - 0.5) * 2.0;
	float core = smoothstep(0.16, 0.0, d) * 2.0;
	ALBEDO = tint * (core + pow(max(1.0 - d, 0.0), 3.0) * 0.55);
}
"""


## Lit panes, each [middle and turn, width, height], shown past `from` metres.
static func panes(arena: Node, list: Array, color: Color, from := 45.0) -> void:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.disable_fog = true
	mat.albedo_color = color
	var quad := QuadMesh.new()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = quad
	mm.instance_count = list.size()
	for i in list.size():
		var t: Transform3D = list[i][0]
		mm.set_instance_transform(i, Transform3D(t.basis * Basis.from_scale(Vector3(list[i][1], list[i][2], 1.0)), t.origin))
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visibility_range_begin = from
	node.visibility_range_begin_margin = 10.0
	node.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	node.add_to_group("lamp_bulb")
	arena.deco.add_child(node)


## A lamp's glow at `at`, `size` metres across at 40 m; not drawn close by.
static func glow(arena: Node, at: Vector3, color: Color, size: float) -> void:
	var sh := Shader.new()
	sh.code = GLOW
	var mat := ShaderMaterial.new()
	mat.shader = sh
	var node := MeshInstance3D.new()
	node.mesh = QuadMesh.new()
	node.material_override = mat
	node.position = at
	node.scale = Vector3.ONE * size
	node.custom_aabb = AABB(Vector3.ONE * -3.0, Vector3.ONE * 6.0)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.set_instance_shader_parameter("tint", color)
	node.visibility_range_begin = 28.0
	node.visibility_range_begin_margin = 6.0
	node.add_to_group("lamp_bulb")
	arena.deco.add_child(node)


## A floodlight up a wall, on at dusk and night.
static func wash(arena: Node, at: Vector3, to: Vector3, color: Color, energy: float, reach: float, angle := 38.0) -> void:
	var sl := SpotLight3D.new()
	sl.light_color = color
	sl.light_energy = energy
	sl.set_meta("base_energy", energy)
	sl.spot_range = reach
	sl.spot_angle = angle
	sl.spot_attenuation = 0.7
	sl.light_volumetric_fog_energy = 0.6
	sl.position = at
	sl.add_to_group("flood")
	arena.deco.add_child(sl)
	sl.look_at(to, Vector3.UP)
