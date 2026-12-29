shader_type spatial;
// A Thorn root the size of a street (overgrowth.gd): a dark rind, ridged along
// its length, with light moving in the furrows only.
uniform sampler2D cuticle : repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec3 glow : source_color = vec3(1.0, 0.25, 0.5);
varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec4 rind = texture(cuticle, UV);
	vec4 broad = texture(cuticle, UV * 0.31 + 0.17);
	float tone = rind.b * 0.6 + broad.b * 0.4;
	// COLOR.r: 0 at the bottom of a furrow, 1 on a ridge
	ALBEDO = mix(vec3(0.012, 0.005, 0.011), vec3(0.062, 0.036, 0.046), smoothstep(0.2, 0.8, tone)) * (0.55 + 0.6 * COLOR.r);
	ALBEDO += vec3(0.05, 0.045, 0.04) * smoothstep(0.5, 1.0, (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y) * smoothstep(0.4, 0.7, broad.b) * 0.6;
	ROUGHNESS = 0.78 + (rind.a - 0.3) * 0.3;
	SPECULAR = 0.22;
	NORMAL_MAP = vec3(0.5 + (rind.rg - 0.5) * 1.5, 1.0);
	float along = 0.5 + 0.5 * sin(UV.y * 0.9 - TIME * 0.8 + world.x * 0.05);
	float deep = 1.0 - smoothstep(0.0, 0.3, COLOR.r);
	EMISSION = glow * deep * (0.01 + 0.3 * pow(along, 6.0)) * smoothstep(0.42, 0.62, broad.a + 0.2);
}
