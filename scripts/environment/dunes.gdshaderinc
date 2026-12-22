#include "res://scripts/environment/bedding.gdshaderinc"
uniform sampler2D sand : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D gravel : filter_linear_mipmap_anisotropic, repeat_enable;

void ground_finish(vec3 world, vec3 geom, vec2 paint, vec2 layers, inout vec3 base, inout vec3 relief, inout float rough) {
	vec2 p = world.xz;
	vec2 drift = vec2(texture(mask_tex, p * 0.031).r, texture(mask_tex, p * 0.087 + 0.24).r) - 0.5;
	// Phase in wind coordinates, warped by elevation. Using the local
	// height gradient for the normal keeps it across the same sand crest.
	vec2 wind = vec2(0.56, 0.82849);
	vec2 ridge = vec2(wind.y, -wind.x);
	vec2 q = vec2(dot(p, ridge), dot(p, wind) + world.y * 0.71);
	vec4 dune = texture(sand, (q + drift * vec2(0.43, 0.14)) * vec2(0.184,0.279));
	vec4 scree = texture(gravel, p * 0.36 + drift * 0.29);
	vec4 rock = beds(world, geom);
	float wall = 1.0 - smoothstep(0.61, 0.88, geom.y);
	float slope = 1.0 - smoothstep(0.75, 0.972, geom.y);
	float track = smoothstep(0.16, 0.78, paint.x + drift.y * 0.42);
	float wash = smoothstep(0.06, 0.73, paint.y);
	float basin = smoothstep(-0.12, 0.24, drift.x + drift.y * 0.38 - geom.z * 0.62);
	float foot = clamp(slope * 1.31 + basin * 0.61 + 0.78 * track + 0.24 * wash, 0.0, 1.0);
	float sand_cover = (1.0 - wash) * (1.0 - foot * 0.91) * (1.0 - wall);
	float polish = smoothstep(0.08, 0.91, world.y + drift.x) * (1.0 - dune.a);
	float vein = clamp(1.0 - basin + drift.y * 0.32 - dune.a * 0.29, 0.0, 1.0);
	vec3 quartz = mix(vec3(0.3,0.121,0.058), vec3(0.56,0.318,0.163), vein);
	quartz *= 0.65 + 0.71 * dune.b;
	base = mix(base, quartz, sand_cover * 0.59);
	base *= 1.0 + (dune.b - 0.5) * sand_cover * 0.28;
	// Leave the green channel's dried mud exposed. Small chips gather in
	// hollows and on the track margins, thinning toward the packed centre.
	float shale = foot * (1.0 - layers.y * 0.95) * (1.0 - track * 0.52);
	vec3 ochre = mix(vec3(0.101,0.048,0.023),vec3(0.484,0.249,0.12),scree.b);
	base = mix(base, ochre, shale * (0.44 + 0.36 * basin));
	base *= (1.0 - 0.19 * basin * foot) * (1.0 - 0.235 * wash);
	base = mix(base, ironstone(rock), wall * 0.63);
	vec2 across = wind - 0.71 * geom.xz / max(0.43,geom.y);
	vec2 ripple = (ridge * (dune.r - 0.5) * 0.71 + across * (dune.g - 0.5)) * 1.24;
	relief.xy = relief.xy * (1.0 - 0.34 * sand_cover) + ripple * sand_cover + (scree.rg - 0.5) * shale;
	relief.xy += (rock.rg - 0.5) * 0.51 * wall;
	rough = mix(rough, 0.91 - 0.32 * polish + dune.a * 0.06, sand_cover);
	rough = mix(rough, 0.72 + rock.b * 0.18, wall);
}
