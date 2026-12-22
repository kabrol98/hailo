shader_type spatial;
// A thick wind-packed cap over the dark, drooping underside of each bough.
uniform sampler2D powder : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float wind_strength = 1.0;
varying float aspect;

void vertex() {
	vec3 p = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
	aspect = sin(MODEL_MATRIX[3].x * 1.46 + MODEL_MATRIX[3].z * 0.68);
	float push = sin(p.x * 0.36 + p.z * 0.27 + TIME * 1.39);
	VERTEX += vec3(0.051,-0.018,0.027) * push * COLOR.b * wind_strength;
}
void fragment() {
	vec4 drift = texture(powder, UV * vec2(0.76,1.2));
	vec4 rind = texture(powder, UV.yx * 1.97);
	float needle = smoothstep(0.14,0.36,COLOR.g + (drift.b - 0.5) * 0.67 + (rind.b - 0.5) * 0.36 + 0.092 * aspect);
	vec3 pine = mix(vec3(0.016,0.043,0.037),vec3(0.106,0.213,0.179),rind.b);
	vec3 cap = vec3(0.764,0.849,0.912) * (0.756 + 0.506 * drift.b);
	ALBEDO = mix(pine,cap,needle) * COLOR.r;
	ROUGHNESS = 0.84;
	SPECULAR = 0.24;
	AO = 0.64 + COLOR.r * 0.36;
}
