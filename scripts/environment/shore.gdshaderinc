// Wind carries the same bands of snow across the frozen lake and up
// onto land. Match colour, normal and roughness through their intersection.
uniform sampler2D powder : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D brine : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 basin;
const vec2 WIND = vec2(0.8742,0.4856);
const vec2 ACROSS = vec2(-0.4856,0.8742);

vec2 spindrift(vec2 p) {
	return vec2(texture(mask_tex,p * 0.021).r, texture(mask_tex,p * 0.057 + 0.36).r) - 0.5;
}
vec4 wind_slab(vec2 p, vec2 d) {
	vec2 uv = vec2(dot(p,WIND),dot(p,ACROSS));
	return texture(powder,(uv + d * vec2(0.21,0.34)) * vec2(0.114,0.157));
}
void shore(vec2 d, vec4 drift, vec4 crystals, float weight, inout vec3 base, inout vec2 slope, inout float rough) {
	float grain = crystals.b - 0.5;
	float fleck = smoothstep(-0.28,0.25,d.x - 0.21 * d.y + (drift.b - 0.5) * 0.74);
	vec3 mantle = mix(vec3(0.291,0.466,0.581),vec3(0.72,0.826,0.895),fleck);
	base = mix(base,mantle * (0.701 + drift.b * 0.6 + grain * 0.38),weight);
	vec2 wave = WIND * (drift.r-0.5) + ACROSS * (drift.g-0.5);
	slope = mix(slope,wave * 1.16 + (crystals.rg - 0.5) * 0.43,weight);
	rough = mix(rough,0.63 + 0.27 * fleck,weight);
}
