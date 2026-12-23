shader_type spatial;
uniform sampler2D binder : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D cracks : filter_linear_mipmap_anisotropic, repeat_enable;
varying vec2 xy;
varying vec2 edge;
void vertex() {
	xy = (MODEL_MATRIX * vec4(VERTEX,1.0)).xz;
	edge = (vec2(0.5) - abs(VERTEX.xz)) * vec2(length(MODEL_MATRIX[0].xyz),length(MODEL_MATRIX[2].xyz));
}
void fragment() {
	vec4 stone = texture(binder,xy * 0.556);
	vec4 wear = texture(cracks,xy * 0.218);
	float coverage = smoothstep(0.061,0.43,wear.b + 0.51 * (stone.b - 0.4) - wear.a * 0.61 - 0.27 * (1.0 - smoothstep(0.001,0.024,min(edge.x,edge.y))));
	ALPHA = coverage;
	ALPHA_SCISSOR_THRESHOLD = 0.32;
	ALBEDO = mix(vec3(0.127,0.123,0.115),vec3(0.733,0.722,0.638),coverage * (0.72 + 0.49 * stone.b));
	ROUGHNESS = 0.56 + stone.a * 0.34;
}
