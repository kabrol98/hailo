shader_type spatial;
uniform sampler2D grit : filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 pos;
varying vec3 norm;
void vertex() {
	pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	norm = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}
void fragment() {
	vec2 p = pos.xz + pos.y * vec2(0.27,0.62);
	vec4 s = texture(grit, p * 1.6);
	vec4 fleck = texture(grit, p * 4.3);
	float vein = smoothstep(0.74, 0.89, s.b * 0.83 + fleck.b * 0.4);
	ALBEDO = COLOR.rgb * (0.47 + s.b * 0.71 + fleck.b * 0.43 + vein * 0.38);
	NORMAL = mat3(VIEW_MATRIX) * normalize(norm + vec3(s.r - 0.5, 0, s.g - 0.5) * 0.42);
	ROUGHNESS = 0.51 + fleck.b * 0.38;
	SPECULAR = 0.28;
}
