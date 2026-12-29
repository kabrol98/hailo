shader_type spatial;
render_mode blend_mix, depth_draw_never, specular_schlick_ggx;
// A worn painted badge under dried mud: an ear of wheat on a six-sided plate.
// Each wipe is a hand going across: 0 not yet, 1 done.
uniform float wipe0 = 0.0;
uniform float wipe1 = 0.0;
uniform float wipe2 = 0.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

float fbm(vec2 p) {
	return 0.5 * noise(p) + 0.3 * noise(p * 2.3 + 7.0) + 0.2 * noise(p * 5.1 + 3.0);
}

float seg(vec2 p, vec2 a, vec2 b) {
	vec2 d = b - a;
	return length(p - a - d * clamp(dot(p - a, d) / dot(d, d), 0.0, 1.0));
}

// A six-sided plate, and an ear of wheat that runs its whole height.
float badge(vec2 p) {
	vec2 q = abs(p.yx);
	float hex = max(q.x * 0.866 + q.y * 0.5, q.y);
	float rim = abs(hex - 0.158) - 0.010;
	p.x = abs(p.x);
	float ear = seg(p, vec2(0.0, -0.140), vec2(0.0, 0.060)) - 0.006;
	for (int i = 0; i < 4; i++) {
		float y = -0.050 + float(i) * 0.040;
		float w = 1.0 - 0.12 * float(i);
		float a = seg(p, vec2(0.012, y), vec2(0.046 * w + 0.004, y + 0.046));
		ear = min(ear, a - 0.0115 * w);
	}
	ear = min(ear, seg(p, vec2(0.0, 0.082), vec2(0.0, 0.114)) - 0.012);
	return min(rim, ear);
}

float stroke(float x, float done, float dir, float edge) {
	float front = mix(-0.40, 0.40, done);
	return smoothstep(0.05, -0.05, x * dir - front + edge);
}

void fragment() {
	// metres, with the badge upright to whoever stands at the split side
	vec2 p = (UV - 0.5) * vec2(0.62, 0.42);
	p.y = -p.y;
	float d = badge(p);
	float aa = fwidth(d) + 0.0008;
	float paint = smoothstep(aa, -aa, d) * smoothstep(0.22, 0.36, fbm(p * 34.0));
	float grain = fbm(p * 26.0);
	float rag = (grain - 0.5) * 0.14;
	float band = smoothstep(0.20, 0.13, abs(p.y + rag * 0.3));
	float off = stroke(p.x, wipe0, 1.0, rag) * 0.45 + stroke(p.x, wipe1, -1.0, rag) * 0.32 + stroke(p.x, wipe2, 1.0, rag) * 0.3;
	off *= band;
	float blob = length(p * vec2(0.72, 1.12)) + (fbm(p * 11.0 + 4.0) - 0.5) * 0.16;
	float edge = smoothstep(0.215, 0.150, blob) * smoothstep(0.0, 0.02, 0.31 - abs(p.x)) * smoothstep(0.0, 0.02, 0.21 - abs(p.y));
	float mud = clamp(edge * (0.80 + 0.5 * grain) * 1.4 - off * 1.3 + (grain - 0.55) * off * 0.6, 0.0, 1.0);
	vec3 earth = mix(vec3(0.050, 0.034, 0.022), vec3(0.115, 0.080, 0.050), grain);
	ALBEDO = mix(vec3(0.70, 0.62, 0.42), earth, mud);
	ALPHA = max(mud, paint * 0.88);
	ROUGHNESS = mix(0.6, 0.95, mud);
}
