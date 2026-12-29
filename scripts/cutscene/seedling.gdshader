shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
// A crop seedling's leaf: a pale rib, veins that sweep to the edge, light through
// it. UV.x runs from stem to tip, UV.y across. COLOR.r is its age, COLOR.g a stem.

void fragment() {
	float u = abs(UV.y - 0.5) * 2.0;
	float rib = smoothstep(0.09 * (1.1 - UV.x), 0.0, u);
	float line = fract((UV.x - u * 0.16) * 8.0) - 0.5;
	float vein = smoothstep(0.10, 0.0, abs(line)) * (1.0 - u * 0.6) * step(0.02, u);
	vec3 young = vec3(0.215, 0.360, 0.060);
	vec3 old = vec3(0.060, 0.175, 0.040);
	vec3 c = mix(young, old, smoothstep(0.0, 0.8, COLOR.r));
	c *= 0.86 + 0.28 * smoothstep(0.5, 0.0, abs(line));
	c = mix(c, vec3(0.42, 0.52, 0.20), max(rib * 0.75, vein * 0.35));
	c = mix(c, vec3(0.34, 0.42, 0.16), COLOR.g);
	if (!FRONT_FACING) {
		c = mix(c, vec3(0.30, 0.40, 0.20), 0.35);
	}
	ALBEDO = c;
	ROUGHNESS = mix(0.42, 0.6, vein);
	SPECULAR = 0.35;
	BACKLIGHT = c * vec3(0.9, 1.0, 0.4) * 0.9 * (1.0 - COLOR.g) * (1.0 - rib * 0.6);
}
