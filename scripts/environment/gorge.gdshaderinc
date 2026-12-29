// The Jungle gorge's ground: the floodplain's, and rock faces with their
// bedding, stains and moss, so sixteen metres of wall don't read as one tile.
#define ground_finish floodplain_finish
#include "res://scripts/environment/floodplain.gdshaderinc"
#undef ground_finish
uniform float river_y = -16.0;

float face_noise(vec3 w, vec2 scale, vec2 side) {
	return texture(mask_tex, vec2(w.z, w.y) * scale).r * side.x + texture(mask_tex, vec2(w.x, w.y) * scale + 0.31).r * side.y;
}

void ground_finish(vec3 world, vec3 geom, vec2 paint, vec2 layers, inout vec3 base, inout vec3 relief, inout float rough) {
	floodplain_finish(world, geom, paint, layers, base, relief, rough);
	float steep = smoothstep(0.14, 0.36, 1.0 - geom.y);
	if (steep < 0.002) {
		return;
	}
	vec2 side = pow(abs(geom.xz), vec2(3.0));
	side /= side.x + side.y + 0.0001;
	vec3 w = world;
	w.y += texture(mask_tex, world.xz * 0.008).r * 7.0 + texture(mask_tex, world.xz * 0.031 + 0.6).r * 0.5;
	float bed = face_noise(w, vec2(0.013, 0.105), side);
	float fine = face_noise(w, vec2(0.05, 0.44), side);
	float streak = face_noise(world, vec2(0.29, 0.014), side);
	float broad = face_noise(world, vec2(0.021, 0.027), side);
	// the scan again, four times the size, against its repeats
	vec3 far = texture(rock_alb, vec2(world.z, -world.y) * 0.067 + 0.2).rgb * side.x + texture(rock_alb, vec2(world.x, -world.y) * 0.067).rgb * side.y;
	vec3 rock = mix(base, far, 0.24 + 0.34 * broad);
	float grey = dot(rock, vec3(0.3, 0.55, 0.15));
	rock = mix(vec3(grey) * vec3(1.02, 0.98, 0.88), rock, 0.55);
	// hard courses stand pale, soft ones dark, a shadow under each
	rock *= mix(0.58, 1.22, smoothstep(0.34, 0.66, bed * 0.72 + fine * 0.28));
	rock *= 1.0 - 0.5 * (1.0 - smoothstep(0.0, 0.03, abs(bed - 0.47))) - 0.28 * (1.0 - smoothstep(0.0, 0.035, abs(fine - 0.5)));
	// where water comes down
	float run = smoothstep(0.52, 0.7, streak + (broad - 0.5) * 0.35);
	rock *= mix(vec3(1.0), vec3(0.37, 0.4, 0.38), run * 0.85);
	// moss on what faces up at all, and in the damp
	float moss = smoothstep(0.38, 0.68, fine * 0.35 + broad * 0.55 + geom.y * 0.42 + run * 0.1 - 0.1);
	rock = mix(rock, vec3(0.045, 0.082, 0.02) * (0.55 + 2.6 * grey), moss * 0.78);
	// the high-water mark
	float damp = 1.0 - smoothstep(0.35, 1.9, world.y - river_y + (streak - 0.5) * 1.6);
	rock *= 1.0 - 0.56 * damp;
	base = mix(base, rock, steep);
	rough = mix(rough, mix(0.94, 0.5, max(damp, run * 0.6)), steep);
	relief.xy += geom.xz * (fine - 0.5) * 0.9 * steep;
}
