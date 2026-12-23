shader_type spatial;
// Blue glacial ice. Melt bands cross the fractured faces, air collects
// at the lip and wind packs snow into the steps between broken plates.
uniform sampler2D powder : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D brine : filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 wp;
varying vec3 wn;
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
	wn = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}
void fragment() {
	vec3 n = normalize(wn);
	vec3 weights = pow(abs(n),vec3(4.0));
	weights /= dot(weights,vec3(1.0));
	float incline = wp.y + 0.086 * wp.z - 0.14 * wp.x;
	vec4 band = texture(powder,vec2(wp.x + wp.z,incline) * vec2(0.073,0.261));
	vec4 g = texture(brine,wp.zy * 0.193) * weights.x
		+ texture(brine,wp.xz * 0.276) * weights.y
		+ texture(brine,wp.xy * 0.193) * weights.z;
	vec4 rime = texture(powder,wp.xz * vec2(0.23,0.36) + (band.rg - 0.5) * 0.04);
	float snow = smoothstep(0.43,0.89,n.y + 0.62 * (band.b - 0.5) + 0.21 * (g.b - 0.5));
	float scatter = clamp(COLOR.r * 0.67 + band.a * 0.21 + (band.b - 0.5) * 0.75,0.0,1.0);
	vec3 body = mix(vec3(0.013,0.074,0.147),vec3(0.254,0.587,0.698),scatter);
	body = mix(body,vec3(0.615,0.867,0.914),clamp(0.93 * g.a + 0.39 * COLOR.b,0.0,1.0));
	vec3 cap = vec3(0.731,0.842,0.933) * (0.71 + 0.58 * rime.b);
	ALBEDO = mix(body,cap,snow) * (0.634 + g.b * 0.63) * COLOR.g;
	ROUGHNESS = mix(0.16 + 0.29 * band.a + g.a * 0.24,0.846,snow);
	SPECULAR = 0.54;
	RIM = (1.0 - snow) * 0.22;
	RIM_TINT = 0.68;
	vec2 cuts = (g.rg - 0.5) * 0.56 + (band.rg - 0.5) * 0.29;
	vec3 rib = vec3(cuts.x * weights.z, cuts.y * (1.0 - weights.y),cuts.x * weights.x);
	rib.xz += weights.y * (cuts + (rime.rg - 0.5) * snow);
	NORMAL = mat3(VIEW_MATRIX) * normalize(n + rib);
}
