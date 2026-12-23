shader_type spatial;
render_mode unshaded, depth_draw_never;
varying vec3 p;
void vertex() {
	p = VERTEX;
}
void fragment() {
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW),0.0,1.0),2.513);
	float arc = 0.5+0.5*cos(p.y*13.12-TIME*1.561);
	float band = smoothstep(0.956,1.0,arc);
	float pulse = 0.5+0.5*cos(p.y*1.331-TIME*2.15);
	ALBEDO = mix(vec3(0.079,0.457,0.972),vec3(0.313,0.912,1.31),rim);
	ALPHA = 0.119+0.66*rim + band*(0.042+0.174*pulse);
}
