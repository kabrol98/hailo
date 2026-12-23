shader_type spatial;
render_mode cull_disabled, skip_vertex_transform;

// One 128 x 128 grid for the whole zone. Wrap rows behind the viewer only
// after they have faded out. All variation is anchored to the world cell.
uniform sampler2D ground : filter_linear, repeat_disable;
uniform float wind_strength = 1.0;
uniform float clumping = 0.0;
varying vec3 shade;
void vertex() {
	const float step_m = 0.175;
	// Odd stride permutes the power-of-two grid. Lower density settings
	// can draw a prefix of the instances without leaving gaps in the field.
	int i = (INSTANCE_ID * 6277) & 16383;
	vec2 cell = vec2(float(i & 127), float(i >> 7));
	vec2 eye = CAMERA_POSITION_WORLD.xz / step_m;
	cell += floor((eye - cell) / 128.0 + 0.5) * 128.0;
	vec3 hash = fract(cell.xyx * vec3(0.1031,0.1030,0.0973));
	hash += dot(hash, hash.yxz + 33.33);
	hash = fract((hash.xxy + hash.yzz) * hash.zyx);
	vec2 xz = (cell + hash.xy - 0.5) * step_m;
	float range_m = length(xz - CAMERA_POSITION_WORLD.xz);
	vec2 land = textureLod(ground, xz / float(textureSize(ground, 0).x) + 0.5, 0.0).rg;
	float patch = sin(xz.x * 1.4 + xz.y) * sin(xz.y * 2.3 - xz.x * 0.77);
	float growth = smoothstep(0.13, 0.85, land.y + patch * 0.28 - hash.z * 0.25);
	growth *= 1.0 - smoothstep(6.0, 10.8, range_m);
	float angle = hash.x * 6.283185;
	vec2 dir = vec2(cos(angle), sin(angle));
	vec2 offset = mat2(dir, vec2(-dir.y,dir.x)) * VERTEX.xz;
	float sway = sin(TIME * 2.3 + xz.x * 1.6 + xz.y * 0.74);
	offset += vec2(0.034,0.021) * sway * UV.y * wind_strength;
	vec3 root = vec3(xz.x, land.x - 0.026, xz.y);
	vec3 blade = vec3(offset.x, VERTEX.y * (0.58 + hash.z * 0.97), offset.y);
	// Larger, cool clumps with short, straw-coloured blades between them.
	float stand = 0.5 + 0.5 * sin(xz.x * 0.86 + xz.y * 0.27 + patch) * sin(xz.y * 1.37 + hash.x * 0.39);
	blade.y *= 1.0 + (stand - 0.51) * clumping * 0.88;
	VERTEX = (VIEW_MATRIX * vec4(root + blade * growth, 1.0)).xyz;
	NORMAL = mat3(VIEW_MATRIX) * normalize(vec3(dir.x * 0.38, 1.0, dir.y * 0.38));
	vec3 leaf = mix(vec3(0.045,0.125,0.028), vec3(0.31,0.34,0.072), clamp(hash.y * 0.74 - patch * 0.32, 0.0, 1.0));
	leaf *= mix(vec3(1.0), mix(vec3(1.15,0.94,0.83), vec3(0.38,0.71,1.28), stand), clumping);
	shade = leaf * mix(0.39, 1.48, UV.y);
}
void fragment() {
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
	ALBEDO = shade;
	ROUGHNESS = 0.74;
	SPECULAR = 0.22;
	BACKLIGHT = shade * 0.42;
}
