shader_type spatial;
#include "res://scripts/environment/bedding.gdshaderinc"

uniform sampler2D grit : filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 wp;
varying vec3 plane;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// MultiMesh instances have independent scales along their three axes.
	// Undo the stretch before deciding which faces can hold loose sand.
	mat3 basis = mat3(MODEL_MATRIX);
	vec3 square = vec3(dot(basis[0],basis[0]), dot(basis[1],basis[1]), dot(basis[2],basis[2]));
	plane = normalize(basis * (NORMAL / square));
}

void fragment() {
	vec3 n = normalize(plane);
	vec4 layer = beds(wp, n);
	vec4 grains = texture(grit, (wp.xz + wp.y * vec2(0.46,-0.29)) * 0.41);
	float sand = smoothstep(0.67, 0.96, n.y + (grains.b - 0.5) * 0.42);
	vec3 rock = ironstone(layer) * mix(vec3(0.56,0.42,0.39), vec3(1.13,1.07,0.99), COLOR.g);
	ALBEDO = mix(rock,vec3(0.53,0.293,0.155),sand * 0.72) * (0.54 + grains.b * 0.75) * COLOR.r;
	AO = COLOR.r;
	AO_LIGHT_AFFECT = 0.4;
	ROUGHNESS = 0.73 + grains.b * 0.21;
	vec3 tangent = normalize(cross(vec3(0.0001,1.0,0.0), n) + vec3(0.001,0,0));
	vec3 relief = tangent * (layer.r - 0.5) + vec3(0,layer.g - 0.5,0);
	relief = mix(relief, vec3(grains.r - 0.5, 0.0, grains.g - 0.5), abs(n.y));
	NORMAL = mat3(VIEW_MATRIX) * normalize(n + relief * 0.92);
}
