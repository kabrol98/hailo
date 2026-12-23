shader_type spatial;
render_mode cull_disabled;

uniform sampler2D leaves : source_color, filter_linear_mipmap, repeat_disable;
uniform float wind_strength = 1.0;
varying float age;

void vertex() {
	vec3 p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	age = sin(dot(MODEL_MATRIX[3].xz, vec2(5.11, 2.5))) * 0.5 + 0.5;
	// The foot of each spray follows its parent, the outer twigs flutter.
	float sway = sin(dot(p.xz, vec2(0.46,0.33)) + TIME * 1.54);
	float ripple = sin(dot(p.xyz, vec3(1.54,0.91,0.44)) + TIME * 3.15);
	float wave = (sway * 0.086 + ripple * 0.034) * wind_strength * UV.y;
	VERTEX += vec3(wave, wave * 0.7, wave * 0.6);
}
void fragment() {
	vec4 leaf = texture(leaves, UV);
	ALPHA = leaf.a;
	ALPHA_SCISSOR_THRESHOLD = 0.42;
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
	ALBEDO = leaf.rgb * COLOR.rgb * mix(vec3(0.91,1.08,1.28), vec3(1.39,1.15,0.86), age);
	ROUGHNESS = 0.67;
	SPECULAR = 0.22;
	BACKLIGHT = ALBEDO * 0.6;
}
