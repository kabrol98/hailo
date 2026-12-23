shader_type spatial;
render_mode unshaded, depth_draw_never;
uniform sampler2D ash : filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 wp;
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec2 p = vec2(wp.x + wp.z,wp.y);
	vec4 stain = texture(ash, p * vec2(0.365,0.082));
	float grit = texture(ash, p * vec2(1.13,0.71)).b;
	float d = abs(UV.x - 0.5) + (stain.b-0.5)*0.38 + (grit-0.5)*0.057;
	float plume = 1.0-smoothstep(0.13,0.526,d+0.14*UV.y);
	float fade = smoothstep(0.0,0.396,UV.y) * (1.0-smoothstep(0.871,1.0,UV.y));
	ALBEDO = vec3(0.008,0.005,0.004) * (0.42+grit);
	ALPHA = plume * fade * (0.71+0.29*stain.b);
}
