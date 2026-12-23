shader_type spatial;
render_mode cull_disabled;
uniform sampler2D blade : filter_linear_mipmap_anisotropic, repeat_disable;
uniform float wind_strength = 1.0;
varying float patch;
void vertex() {
	vec3 p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	patch = sin(dot(MODEL_MATRIX[3].xz, vec2(3.17, 0.21)));
	float gust = sin(TIME * 1.8 + p.z + 0.9 * p.x) + sin(TIME * 3.2 + p.x * 1.7) * 0.34;
	VERTEX += vec3(0.032, 0.013, 0.021) * wind_strength * gust * UV.y * UV.y;
}
void fragment() {
	vec4 rib = texture(blade, UV);
	float wet = smoothstep(0.23, 0.93, UV.y);
	vec3 pigment = mix(vec3(0.011,0.117,0.078), vec3(0.23,0.41,0.076), COLOR.g * 0.7 + patch * 0.13);
	float brown = smoothstep(0.54, 1.0, rib.a + COLOR.b * 0.27);
	pigment = mix(pigment, vec3(0.43,0.178,0.032), brown * 0.85);
	if (COLOR.a < 0.5) {
		pigment = mix(vec3(0.94,0.57,0.047), vec3(0.66,0.052,0.014), COLOR.g);
	}
	vec3 col = pigment * (0.35 + rib.b * 1.16) * COLOR.r;
	ALBEDO = col;
	NORMAL = normalize((FRONT_FACING ? NORMAL : -NORMAL) + (rib.r - 0.5) * TANGENT + (rib.g - 0.5) * BINORMAL);
	ROUGHNESS = mix(0.69,0.42,wet) + brown * 0.24;
	SPECULAR = 0.24;
	BACKLIGHT = col * 0.41;
}
