shader_type spatial;
// UV stores liquid thickness and the elevation of the underlying deck
// relative to the damage volume's ceiling. Its edge never moves.
uniform sampler2D froth : repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec3 tint : source_color;
uniform float radius;
varying vec2 pos;

void vertex() {
	pos = VERTEX.xz;
}

void fragment() {
	float boundary = radius-length(pos);
	if (boundary < 0.0 || UV.y >= 0.0) { discard; }
	vec2 drift = vec2(-0.018,0.023)*TIME;
	vec2 p = pos * 0.108;
	vec4 a = texture(froth,p+drift);
	vec4 b = texture(froth,mat2(vec2(1.112,1.92),vec2(-1.92,1.112))*p-drift*0.74+(a.rg-0.5)*0.029);
	vec4 micro = texture(froth,p*5.51+drift*1.21);
	float depth = smoothstep(0.012,0.14,UV.x);
	float curl = clamp((a.b*0.65+b.b*0.44) + (a.a-0.4)*0.121,0.0,1.0);
	float cell = smoothstep(0.257,0.631,curl);
	float spume = smoothstep(0.216,0.52,b.a+micro.a*0.39);
	float rim = 1.0-smoothstep(0.031,0.181+0.638*cell+spume*0.172,boundary);
	float scum = max(rim,(1.0-depth)*spume*0.922);
	vec2 slope = (a.rg-0.5)*0.407 + (b.rg-0.5)*0.283 + (micro.rg-0.5)*0.122;
	NORMAL = normalize(mix(NORMAL,mat3(VIEW_MATRIX)*normalize(vec3(slope.x,1.0,slope.y)),0.55+0.391*depth));
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	ALBEDO = mix(vec3(0.019,0.058,0.003),vec3(0.163,0.231,0.026),cell) + vec3(0.22,0.41,0.054)*scum;
	EMISSION = tint * (0.086+0.261*cell+0.126*spume+0.047*fres+scum*(0.204+spume*0.351));
	ROUGHNESS = 0.123+scum*0.366;
	SPECULAR = 0.562;
	ALPHA = 0.74+0.13*depth+0.077*scum;
}
