shader_type spatial;

// Painted steel and a flammable-liquid mark. Leave the two bright warning
// hoops and the playable cylinder at their original positions.
uniform sampler2D grit : filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 local;
varying vec3 axis;
void vertex() {
	local = VERTEX;
	axis = NORMAL;
}

float ink(float d, float aa) {
	return 1.0 - smoothstep(-aa, aa, d);
}

void fragment() {
	vec2 uv = local.xz * 0.78 + local.y * vec2(0.47, -0.85) + MODEL_MATRIX[3].xz * 0.44;
	vec4 wear = texture(grit, uv);
	float chips = smoothstep(0.69,0.85,wear.b + wear.a * 0.21);
	float h = abs(local.y);
	float side = 1.0 - abs(axis.y);
	float aa = max(0.0016, length(fwidth(local)) * 0.56);
	float rim = mix(length(local.xz) - 0.379, h - 0.584, side);
	float collar = max(ink(-rim, aa), ink(abs(h - 0.325) - 0.063, aa) * side);
	float recess = ink(abs(h - 0.50) - 0.009, aa) * side;
	// Four marks printed tangent to the cylinder. No longitudinal UV seam.
	vec2 p = vec2(min(abs(local.x), abs(local.z)), local.y);
	float d = p.x + abs(p.y);
	float diamond = ink(d - 0.204, aa);
	float border = ink(abs(d - 0.181) - 0.009, aa);
	float drop = ink(length(vec2(p.x, p.y + 0.024)) - 0.071, aa);
	drop = max(drop, ink(max(p.x + p.y * 0.54 - 0.059, -p.y), aa));
	float print_ink = (diamond - border) * (1.0 - drop) * side;
	float cap = ink(length(local.xz - vec2(-0.23, 0.0)) - 0.066, aa) * (1.0 - side);
	vec3 red = mix(vec3(0.29,0.012,0.004), vec3(0.48,0.038,0.014), wear.b);
	vec3 steel = mix(vec3(0.063,0.076,0.071), vec3(0.31,0.32,0.28), wear.b);
	vec3 paint = mix(red, vec3(0.046,0.017,0.009), diamond * 0.95);
	paint = mix(paint, vec3(0.96,0.72,0.36), print_ink * 0.92);
	float bare = max(max(collar, cap), chips);
	ALBEDO = mix(paint, steel, bare) * (1.0 - recess * 0.73);
	ROUGHNESS = 0.42 + 0.33 * wear.b - 0.22 * bare;
	METALLIC = 0.25 + 0.62 * bare;
	NORMAL = normalize(NORMAL + mat3(VIEW_MATRIX) * vec3(wear.r-0.5,wear.g-0.5,wear.r-0.5) * 0.19);
}
