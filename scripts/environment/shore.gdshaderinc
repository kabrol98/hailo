// Wind carries the same bands of snow across the frozen lake and up
// onto land. Match colour, normal and roughness through their intersection.
uniform sampler2D powder : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D brine : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 basin;
uniform sampler2D site_mask : filter_linear, repeat_disable;
uniform float site_width;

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

// A shadowed wind scour and its thin upwind lip, common to trees,
// stone and pressure ridges. Sample in metres on both sides of the bank.
void scour(vec2 p, vec2 d, vec4 drift, inout vec3 base, inout float rough) {
	vec2 uv = (p + d * 0.27) / site_width + 0.5;
	vec2 contact = texture(site_mask,uv).rg;
	float depth = contact.r;
	float upwind = texture(site_mask,uv + WIND * 0.29 / site_width).r;
	float rim = max(0.0,upwind - depth);
	float compact = clamp(depth * (1.18 + drift.b - 0.5),0.0,1.0);
	base *= mix(vec3(1.0),vec3(0.263,0.41,0.56),compact);
	base += vec3(0.414,0.451,0.501) * rim * (0.21 + 0.76 * drift.a);
	rough = mix(rough,0.49 + 0.19 * drift.a,compact * 0.78);
	// Charcoal settles into slush below the engine and disperses downwind.
	// Keep a patchy rim of refrozen melt around the blackened snow.
	float melt = smoothstep(0.027,0.689,contact.g*(1.04+0.54*d.y));
	float soot = smoothstep(0.18,0.85,contact.g*(0.842+0.526*drift.b+0.49*d.x));
	float band = melt*(1.0-soot);
	vec3 coal = mix(vec3(0.014,0.015,0.017),vec3(0.073,0.054,0.042),drift.b);
	base = mix(base,base*vec3(0.371,0.542,0.661),band);
	base = mix(base,coal,soot);
	rough = mix(mix(rough,0.142,band),0.34+0.424*drift.b,soot);
}
