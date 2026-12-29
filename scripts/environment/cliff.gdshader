shader_type spatial;
#include "res://scripts/environment/bedding.gdshaderinc"

// The canyon walls (canyon_walls.gd). COLOR.r: how open to the sky the rock
// is, COLOR.g: its bed's tone, COLOR.b: desert varnish, the dark skin that
// runs down from the ledges.
uniform sampler2D grit : filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 wp;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	// two sides' worth of grain, so it never smears down a wall
	vec2 side = abs(n.x) > abs(n.z) ? wp.zy : wp.xy;
	vec4 grain = texture(grit, mix(side, wp.xz, step(0.75, abs(n.y))) * 0.37);
	vec4 broad = texture(grit, side * 0.043 + 0.31);
	float level = smoothstep(0.5, 0.85, abs(n.y));
	vec4 layer = mix(beds(wp, n), vec4(0.5, 0.5, 0.42, 0.5), level);
	vec3 rock = ironstone(layer) * mix(vec3(0.95, 0.76, 0.7), vec3(1.5, 1.46, 1.36), COLOR.g);
	rock *= 0.82 + broad.b * 0.36;
	float skin = COLOR.b * smoothstep(0.3, 0.7, texture(grit, vec2(side.x * 0.21, side.y * 0.017)).b);
	rock = mix(rock, vec3(0.135, 0.072, 0.052), skin * 0.62 * (1.0 - level));
	float sand = smoothstep(0.62, 0.93, n.y + (grain.b - 0.5) * 0.5);
	vec3 dust = vec3(0.53, 0.293, 0.155);
	float shade = COLOR.r * mix(1.0, 0.68, smoothstep(0.1, 0.8, -n.y));
	ALBEDO = mix(rock, dust, sand * 0.8) * (0.58 + grain.b * 0.68) * shade;
	AO = shade;
	AO_LIGHT_AFFECT = 0.35;
	ROUGHNESS = 0.78 + grain.b * 0.18;
	SPECULAR = 0.25;
	vec3 tangent = normalize(cross(vec3(0.0001, 1.0, 0.0), n) + vec3(0.001, 0.0, 0.0));
	vec3 relief = tangent * (layer.r - 0.5) + vec3(0.0, layer.g - 0.5, 0.0);
	relief = mix(relief, vec3(grain.r - 0.5, 0.0, grain.g - 0.5), level);
	relief += (tangent * (grain.r - 0.5) + vec3(0.0, grain.g - 0.5, 0.0)) * 0.35;
	NORMAL = mat3(VIEW_MATRIX) * normalize(n + relief * 0.9);
}
