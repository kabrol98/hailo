shader_type spatial;
render_mode cull_disabled;
uniform sampler2D blade : filter_linear_mipmap, repeat_disable;
uniform float wind_strength = 1.0;
void vertex() {
	vec3 p = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
	float sway = sin(p.x * 0.71 + p.z + TIME * 1.93) + sin(TIME * 4.1 + p.z * 3.1) * 0.43;
	VERTEX.xz += vec2(0.023, 0.012) * UV.y * UV.y * wind_strength * sway;
}
void fragment() {
	vec4 rib = texture(blade,UV);
	float dry = smoothstep(0.61,0.92, COLOR.g + rib.a * 0.24);
	vec3 leaf = mix(vec3(0.082,0.115,0.044),vec3(0.206,0.301,0.219), COLOR.b + COLOR.g * 0.34);
	leaf = mix(leaf,vec3(0.43,0.239,0.063),dry);
	float rim = smoothstep(0.44,0.51,abs(UV.x - 0.5));
	ALBEDO = leaf * (0.46 + rib.b * 1.04 + rim * 0.58) * COLOR.r;
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
	ROUGHNESS = 0.49 + 0.37 * dry;
	BACKLIGHT = ALBEDO * 0.36;
}
