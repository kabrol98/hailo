// Bedding planes follow the same slight dip through the cliff, pedestal
// and cap. Blend both vertical projections to hide the cardinal seams.
uniform sampler2D strata : filter_linear_mipmap_anisotropic, repeat_enable;

vec4 beds(vec3 p, vec3 n) {
	float dip = p.y - 0.031 * p.x + sin(p.z * 0.16) * 0.11;
	vec4 front = texture(strata, vec2(p.x, dip) * 0.137);
	vec4 side = texture(strata, vec2(p.z, dip) * 0.137 + vec2(0.31, 0.0));
	return mix(front, side, smoothstep(0.18, 0.83, abs(n.x)));
}

vec3 ironstone(vec4 layer) {
	vec3 rock = mix(vec3(0.131,0.049,0.032), vec3(0.59,0.337,0.17), layer.b);
	float oxide = smoothstep(0.33, 0.78, layer.a);
	return rock * mix(vec3(1.18,1.19,1.28), vec3(0.81,0.61,0.59), oxide);
}
