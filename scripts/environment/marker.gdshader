shader_type spatial;
render_mode cull_disabled;
uniform float wind_strength = 1.0;
void vertex() {
	// Length and pole edge stay fixed. Only the fly can snap in a gust.
	float u = UV.x;
	float phase = dot(MODEL_MATRIX[3].xz,vec2(0.73,1.25));
	float wave = phase - TIME * 6.2 + u * 7.3;
	float speed = 0.037 * wind_strength;
	VERTEX.z += speed * sin(wave) * u;
	VERTEX.y += 0.31 * speed * cos(1.48 * wave) * u * u;
	NORMAL.x -= 7.3 * speed * u * cos(wave);
	NORMAL = normalize(NORMAL);
}
void fragment() {
	vec2 edge = min(UV,1.0-UV);
	float px = max(fwidth(UV.x),0.001);
	float hem = 1.0 - smoothstep(0.009,0.036,min(edge.x,edge.y));
	float band = (1.0 - smoothstep(0.04,0.05 + px,abs(UV.x - 0.218)))
		+ (1.0 - smoothstep(0.012,0.02 + px,abs(UV.x - 0.324)));
	band = min(band,1.0) * (1.0 - smoothstep(0.033,0.17,px));
	float border = 1.0 - smoothstep(0.064,0.081,UV.x);
	float seam = sin(485.0 * UV.y) * (1.0 - smoothstep(0.003,0.011,fwidth(UV.y)));
	vec3 red = vec3(0.847,0.027,0.006) * (1.0 - 0.38 * hem + 0.051 * seam);
	ALBEDO = mix(mix(red,vec3(0.92,0.834,0.576),band),vec3(0.127,0.032,0.012),border);
	ROUGHNESS = 0.87 - band * 0.46;
	EMISSION = vec3(0.033,0.001,0.0) * (1.0 - border) + band * vec3(0.13,0.1,0.058);
	BACKLIGHT = ALBEDO * 0.24;
}
