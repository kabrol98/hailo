## Stretch three small wet threads between the palate and lower lip.
## Coordinates match practicals.py after the glTF axis conversion. Build
## the tubes once. Only two skin matrices change on each evaluated pose.
extends MeshInstance3D

const MATERIAL := """shader_type spatial;
render_mode depth_draw_never;
uniform mat4 skull;
uniform mat4 jaw;
varying float opacity;
const vec3 roof[] = {vec3(0.589, 0.769, 0.105), vec3(0.553, 0.768, 0.114), vec3(0.622, 0.770, -0.090)};
const vec3 lip[] = {vec3(0.589, 0.732, 0.090), vec3(0.559, 0.731, 0.099), vec3(0.603, 0.734, -0.083)};
void vertex() {
	int i = int(UV.y);
	float t = UV.x;
	vec3 a = (skull * vec4(roof[i], 1.0)).xyz;
	vec3 b = (jaw * vec4(lip[i], 1.0)).xyz;
	float span = max(0.001, distance(a,b));
	opacity = smoothstep(0.048,0.079,span);
	vec3 slack = vec3(-0.006, -0.012, -0.002) * (1.0 - smoothstep(0.05,0.22,span));
	vec3 axis = normalize(b-a + slack * (PI * cos(PI * t)));
	vec3 side = normalize(cross(axis, vec3(0.,0.,1.)));
	vec3 normal = side * VERTEX.x + cross(axis, side) * VERTEX.y;
	float bulge = (t - 0.718) * 22.;
	float profile = 0.67 + 3.1 * pow(abs(2.*t - 1.),8.) + 0.64 * exp(-bulge*bulge);
	VERTEX = mix(a,b,t) + slack * sin(PI*t) + VERTEX.z * sqrt(0.141/span) * profile * normal;
	NORMAL = normal;
}
void fragment() {
	float fresnel = pow(1. - max(0.,dot(normalize(NORMAL), VIEW)),3.);
	ALBEDO = vec3(0.32,0.34,0.30);
	SPECULAR = 0.5;
	ROUGHNESS = 0.095;
	ALPHA = opacity * (0.21 + 0.35 * fresnel);
}
"""

var skull_id: int
var jaw_id: int
var rig: Skeleton3D
var shine := ShaderMaterial.new()
static var _threads: Mesh
static var _shader: Shader


func _ready() -> void:
	rig = get_parent()
	skull_id = rig.find_bone("Skull")
	jaw_id = rig.find_bone("Jaw")
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if not _threads:
		_threads = _build()
		_shader = Shader.new()
		_shader.code = MATERIAL
	mesh = _threads
	shine.shader = _shader
	material_override = shine
	# Only the viewer needs the full 8.83 m approach during Ambush.
	custom_aabb = AABB(Vector3(-9.5, 0.0, -0.7), Vector3(11.1, 2.6, 1.4)) if visibility_range_end == 0.0 \
		else AABB(Vector3(-0.8, -0.3, -0.7), Vector3(2.4, 2.0, 1.4))
	rig.skeleton_updated.connect(_sync)
	_sync()


static func _build() -> Mesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var radii := [0.00112, 0.00077, 0.00094]
	for i in radii.size():
		for u in 16:
			for v in 6:
				for offset in [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.ZERO, Vector2.ONE, Vector2.DOWN]:
					var angle: float = (v + offset.y) * TAU / 6.0
					surface.set_uv(Vector2((u + offset.x) / 16.0, float(i)))
					surface.set_normal(Vector3.UP)
					surface.add_vertex(Vector3(cos(angle), sin(angle), radii[i]))
	surface.index()
	return surface.commit()


func _sync() -> void:
	if visibility_range_end > 0.0:
		var camera := get_viewport().get_camera_3d()
		if not camera or camera.global_position.distance_squared_to(global_position) > 7.0 * 7.0:
			return
	shine.set_shader_parameter("skull", rig.get_bone_global_pose(skull_id) * rig.get_bone_global_rest(skull_id).affine_inverse())
	shine.set_shader_parameter("jaw", rig.get_bone_global_pose(jaw_id) * rig.get_bone_global_rest(jaw_id).affine_inverse())
