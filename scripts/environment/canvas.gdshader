shader_type spatial;
render_mode cull_disabled;
uniform sampler2D dust : filter_linear_mipmap, repeat_enable;
varying vec3 wp;
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec4 wear = texture(dust, (wp.xz + vec2(0.41,0.65)*wp.y) * 0.38);
	vec2 weave = UV * vec2(4.0,1.0);
	float edge = min(min(UV.x,1.0-UV.x),min(UV.y,1.0-UV.y));
	float fold = sin((weave.x + wear.a * 0.05) * TAU * 3.0 + UV.y * 1.2);
	float seam = min(abs(fract(weave.x + 0.5) - 0.5),edge * 1.5);
	float line = 1.0 - smoothstep(0.009,0.024 + min(0.03,fwidth(weave.x)),seam);
	vec3 khaki = mix(vec3(0.168,0.102,0.05),vec3(0.415,0.29,0.159),wear.b);
	ALBEDO = khaki * (0.92 + fold * 0.074 - line * 0.32);
	NORMAL = normalize((FRONT_FACING ? NORMAL : -NORMAL) + TANGENT * fold * 0.16 + BINORMAL * (wear.g - 0.5) * 0.34);
	ROUGHNESS = 0.93;
}
