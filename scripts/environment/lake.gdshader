shader_type spatial;
uniform sampler2D mask_tex : filter_linear_mipmap, repeat_enable;
#include "res://scripts/environment/shore.gdshaderinc"
varying vec3 wp;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
}
void fragment() {
	vec2 p = wp.xz;
	float edge = length((p - basin.xy) / basin.zw);
	vec2 noise = spindrift(p);
	vec4 snow = wind_slab(p,noise);
	vec4 crystals = texture(powder, p * 0.567 - noise * 0.086);
	vec2 q = p + 0.46 * noise;
	vec4 pressure = texture(brine,q * 0.076);
	// Air pockets and cracks are embedded at different depths below
	// the top fractures. Snell's law limits the shift at grazing angles.
	vec3 sight = normalize(wp - CAMERA_POSITION_WORLD);
	vec2 through = sight.xz / sqrt(0.7161 + sight.y * sight.y);
	vec2 lens = p + through * 0.167;
	vec4 deep = texture(brine,vec2(0.78 * lens.x - 0.625 * lens.y,0.625 * lens.x + 0.78 * lens.y) * 0.116);
	vec4 air = texture(brine,(p + through * 0.058 + noise * 0.041) * 0.419);
	float bank = smoothstep(0.69,0.887,edge + 0.26 * noise.y + (snow.b - 0.5) * 0.173);
	bank = max(bank,smoothstep(0.8,0.899,edge));
	float frost = smoothstep(0.09,0.37, 0.61 * noise.x + noise.y * 0.59 + 0.18 * snow.a - 0.07);
	float fracture = clamp(pressure.a + 0.51 * deep.a + air.a * 0.27,0.0,1.0);
	vec3 col = mix(vec3(0.016,0.064,0.103),vec3(0.117,0.283,0.337),0.36 + 0.77 * noise.x + deep.b * 0.42);
	col = mix(col, vec3(0.44,0.705,0.746), fracture * 0.91);
	vec3 powder_color = vec3(0.526,0.668,0.798) * (0.73 + snow.b * 0.51);
	ALBEDO = mix(col,powder_color,frost);
	ROUGHNESS = mix(0.099 + deep.b * 0.13 + pressure.a * 0.33, 0.79, frost);
	SPECULAR = 0.53;
	vec2 slope = (pressure.rg - 0.5) * 0.37 + (air.rg - 0.5) * 0.051;
	slope += (snow.rg - 0.5) * (0.024 + frost * 0.85);
	shore(noise,snow,crystals,bank,ALBEDO,slope,ROUGHNESS);
	scour(p,noise,snow,ALBEDO,ROUGHNESS);
	NORMAL = mat3(VIEW_MATRIX) * normalize(vec3(slope.x,1.0,slope.y));
}
