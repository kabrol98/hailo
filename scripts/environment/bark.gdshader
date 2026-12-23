shader_type spatial;

uniform sampler2D bark : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D topography : filter_nearest, repeat_disable;
uniform int extent = 0;
uniform bool frozen = false;
varying vec3 world;
varying float moss_side;
void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// Land the flexible ends of the buttress roots on the same diagonal
	// as the visual mesh. Rigid branches never need a height lookup.
	if (COLOR.b > 0.0 && extent > 0) {
		vec2 f = fract(world.xz);
		ivec2 cell = ivec2(floor(world.xz)) + ivec2(extent);
		bool flip = f.x + f.y > 1.0;
		if (flip) f = 1.0 - f;
		float h = texelFetch(topography, cell + ivec2(flip ? 1 : 0), 0).r;
		float hx = texelFetch(topography, cell + (flip ? ivec2(0,1) : ivec2(1,0)), 0).r;
		float hz = texelFetch(topography, cell + (flip ? ivec2(1,0) : ivec2(0,1)), 0).r;
		float ground = h + dot(vec2(hx - h, hz - h), f);
		float shift = (ground - MODEL_MATRIX[3].y) * COLOR.b;
		VERTEX.y += shift / MODEL_MATRIX[1].y;
		world.y += shift;
	}
	moss_side = dot(MODEL_NORMAL_MATRIX * NORMAL, vec3(-0.45, 0.74, 0.51));
}
void fragment() {
	vec4 relief = texture(bark, UV);
	vec4 stain = texture(bark, UV * 0.39 + 0.53);
	float tone = relief.b * 0.83 + stain.b * 0.37 - 0.12;
	float water = clamp(COLOR.g + moss_side * 0.22, 0.0, 1.0);
	float moss = smoothstep(0.62, 0.88, water * 0.63 + relief.a * 0.46 + stain.a * 0.58 + tone * 0.12);
	vec3 wood = mix(vec3(0.047,0.031,0.022),vec3(0.34,0.226,0.136),tone * tone);
	vec3 lichen = mix(vec3(0.055,0.083,0.033),vec3(0.26,0.32,0.106),tone * tone);
	if (frozen) {
		// Rime catches only the windward edges of the bark plates.
		float ice = smoothstep(0.22,0.77,moss_side + 0.56 * (tone - 0.5));
		wood *= vec3(0.68,0.77,0.89);
		lichen = mix(vec3(0.147,0.182,0.187),vec3(0.56,0.684,0.776),ice) * (0.46 + tone);
		moss = clamp(moss * 0.52 + ice * (0.097 + 0.57 * stain.a),0.0,1.0);
	}
	ALBEDO = mix(wood, lichen, moss) * COLOR.r * (0.93 + 0.14 * sin(world.y + world.z));
	AO = clamp(0.53 + tone * 0.62, 0.25, 1.0);
	AO_LIGHT_AFFECT = 0.28;
	ROUGHNESS = clamp(0.69 + tone * 0.24 - water * 0.20 + moss * 0.15,0.4,1.0);
	SPECULAR = 0.28;
	vec2 slope = (relief.rg - 0.5) * 1.36 + (stain.rg - 0.5) * 0.37;
	NORMAL = normalize(NORMAL + slope.x * TANGENT + slope.y * BINORMAL);
}
