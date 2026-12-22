shader_type spatial;
uniform sampler2D bark : filter_linear_mipmap_anisotropic, repeat_enable;
void fragment() {
	vec4 grain = texture(bark, UV);
	vec4 ridges = texture(bark, UV * vec2(3.0, 1.36));
	float sun = clamp(0.31 + grain.b * 0.69 - COLOR.g * 0.42 + (ridges.a - 0.5) * 0.39, 0.0,1.0);
	vec3 timber = mix(vec3(0.081,0.034,0.024), vec3(0.58,0.393,0.243), sun);
	ALBEDO = timber * COLOR.r * (0.31 + grain.b * 0.72 + ridges.b * 0.36);
	vec2 relief = (grain.rg - 0.5) * 1.32 + (ridges.rg - 0.5) * 0.68;
	NORMAL = normalize(NORMAL + TANGENT * relief.x + BINORMAL * relief.y);
	ROUGHNESS = 0.87;
}
