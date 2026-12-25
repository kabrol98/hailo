shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// The charge jumping between the Hive Lance's tines. One ribbon per arc:
// UV: along it and across it. VERTEX and NORMAL: its two ends. UV2.x: which one.
uniform vec3 tint = vec3(0.52, 0.10, 1.0);
instance uniform float power = 0.0;
instance uniform float clock = 0.0;
varying float glow;

float roll(float x) { return fract(sin(x*91.7)*4375.5)*2.0-1.0; }

float jag(float x, float s) {
	float i = floor(x);
	return mix(roll(i+s), roll(i+1.0+s), fract(x));
}

void vertex() {
	float beat = floor(clock*26.0+UV2.x*0.37);
	float s = beat*7.13+UV2.x*31.0;
	float u = UV.x;
	vec3 a = VERTEX;
	vec3 b = NORMAL;
	float loose = sin(u*3.14159);
	vec3 p = mix(a, b, u);
	vec3 q = mix(a, b, u+0.05);
	vec3 off = vec3(0.35*jag(u*7.0, s), jag(u*6.0, s+3.0)+0.5*jag(u*15.0, s+5.0), 0.8*jag(u*6.0, s+9.0)+0.4*jag(u*15.0, s+11.0));
	p += off*loose*0.011;
	vec3 view_p = (MODELVIEW_MATRIX*vec4(p, 1.0)).xyz;
	vec3 dir = mat3(MODELVIEW_MATRIX)*(q-mix(a, b, u));
	vec3 wide = normalize(cross(dir, view_p));
	view_p += wide*(UV.y-0.5)*0.0075*(0.4+0.6*loose)*(0.6+0.4*power);
	POSITION = PROJECTION_MATRIX*vec4(view_p, 1.0);
	float on = step(0.30-0.75*power, roll(s+1.7)*0.5+0.5-0.35);
	glow = power*on*(0.6+0.4*roll(s+2.0));
}

void fragment() {
	float x = abs(UV.y-0.5)*2.0;
	float line = exp(-x*x*26.0);
	float halo = pow(1.0-x, 2.0)*0.32;
	ALBEDO = (mix(tint, vec3(1.0), 0.45*line)*line*1.5+tint*halo)*glow;
}
