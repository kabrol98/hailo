shader_type spatial;
render_mode cull_disabled;
uniform sampler2D fir : source_color, filter_linear_mipmap, repeat_disable;
uniform float wind_strength = 1.0;
void vertex() {
	vec3 p = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
	float push = sin(p.x * 0.36 + p.z * 0.27 + TIME * 1.39);
	float sway = sin(dot(p,vec3(1.2,1.4,0.8)) + TIME * 2.47);
	VERTEX += (vec3(0.051,-0.018,0.027) * push * COLOR.b + vec3(0.023,0.015,0.02) * UV.y * sway) * wind_strength;
}
void fragment() {
	vec4 twig = texture(fir, UV);
	ALPHA = twig.a;
	ALPHA_SCISSOR_THRESHOLD = 0.42;
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
	float rime = smoothstep(0.044,0.261,twig.g * COLOR.g);
	vec3 leaf = mix(twig.rgb,vec3(0.475,0.661,0.72),rime);
	ALBEDO = leaf * COLOR.r;
	BACKLIGHT = ALBEDO * 0.26;
	ROUGHNESS = 0.794;
	SPECULAR = 0.19;
}
