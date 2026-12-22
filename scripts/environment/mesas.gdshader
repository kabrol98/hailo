shader_type spatial;
#include "res://scripts/environment/bedding.gdshaderinc"

uniform sampler2D fault : filter_linear_mipmap, repeat_enable;
varying vec3 wp;
varying vec3 face;
void vertex() {
	wp = VERTEX;
	face = NORMAL;
}
void fragment() {
	vec3 n = normalize(face);
	vec3 bend = wp * vec3(0.0068, 0.0017, 0.0068);
	float split = mix(texture(fault, bend.xy).r, texture(fault, bend.zy).r, smoothstep(0.14, 0.89, abs(n.x)));
	vec4 seam = beds((wp + vec3(0,split * 5.3,0)) * 0.22, n);
	vec4 cliff = beds(wp * 0.91, n);
	float dust = smoothstep(0.42,0.96,n.y + 0.21 * cliff.b);
	ALBEDO = mix(ironstone(seam) * (0.29 + cliff.b * 0.76), vec3(0.49,0.237,0.115), dust * 0.81);
	ALBEDO *= 0.44 + 0.82 * split;
	ROUGHNESS = 0.93;
}
