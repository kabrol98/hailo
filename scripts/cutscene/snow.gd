extends MultiMeshInstance3D
## Driven snow round the camera of a cutscene: streaks that lie along the wind
## and wrap round whoever is walking through them. It runs on the scene's clock
## and takes no random number from the game.

const COUNT := 15000
const BOX := Vector3(15, 9, 15)

var _mat := ShaderMaterial.new()
## Metres the wind has carried it.
var _gone := Vector3.ZERO


func _init() -> void:
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = q
	multimesh.instance_count = COUNT
	var rng := RandomNumberGenerator.new()
	rng.seed = 41
	for i in COUNT:
		multimesh.set_instance_transform(i, Transform3D.IDENTITY)
		multimesh.set_instance_custom_data(i, Color(rng.randf(), rng.randf(), rng.randf(), rng.randf()))
	custom_aabb = AABB(-BOX, BOX * 2.0)
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec3 gone;
uniform vec3 wind = vec3(1.0, 0.0, 0.0);
uniform vec3 eye;
uniform vec3 box;
uniform vec4 tint : source_color = vec4(0.7, 0.78, 0.9, 1.0);
uniform float amount = 1.0;
uniform vec3 lamp_at;
uniform vec3 lamp = vec3(0.0);
varying float seen;
varying vec3 lit;
void vertex() {
	vec3 seat = INSTANCE_CUSTOM.xyz * box + gone * (0.75 + 0.5 * INSTANCE_CUSTOM.w);
	seat += 0.25 * sin(vec3(1.7, 2.3, 1.9) * dot(gone, vec3(0.13)) + INSTANCE_CUSTOM.wxy * 40.0);
	vec3 at = mod(seat - eye, box) - 0.5 * box;
	float d = length(at);
	float speed = length(wind);
	vec3 along = wind / max(speed, 0.01);
	vec3 across = normalize(cross(along, at / max(d, 0.01)) + vec3(0.0, 1e-4, 0.0));
	float fat = 0.008 + 0.012 * INSTANCE_CUSTOM.w;
	float tall = fat + speed * 0.022;
	vec3 p = eye + at + along * VERTEX.x * tall + across * VERTEX.y * fat;
	seen = smoothstep(0.35, 1.2, d) * (1.0 - smoothstep(4.0, 7.2, d)) * step(INSTANCE_CUSTOM.z, amount);
	float near = distance(eye + at, lamp_at);
	lit = lamp / (0.35 + near * near);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(p, 1.0);
}
void fragment() {
	vec2 u = UV * 2.0 - 1.0;
	float a = max(0.0, 1.0 - dot(u, u));
	ALBEDO = tint.rgb + lit;
	ALPHA = a * seen * tint.a;
}
"""
	_mat.shader = sh
	_mat.set_shader_parameter("box", BOX)
	material_override = _mat


## `wind` in metres a second, `amount` 0..1 of the flakes there are.
func blow(eye: Vector3, wind: Vector3, amount: float, dt: float, tint: Color) -> void:
	_gone += wind * dt
	global_position = eye
	_mat.set_shader_parameter("gone", _gone)
	_mat.set_shader_parameter("wind", wind)
	_mat.set_shader_parameter("eye", eye)
	_mat.set_shader_parameter("amount", amount)
	_mat.set_shader_parameter("tint", tint)


## Something that lights the flakes near it.
func shine(at: Vector3, c: Color, energy: float) -> void:
	_mat.set_shader_parameter("lamp_at", at)
	_mat.set_shader_parameter("lamp", Vector3(c.r, c.g, c.b) * energy)
