shader_type spatial;
// The Spire's eye from anywhere in the canyon: a glare that keeps a size on
// screen, so 400 m of haze don't hide what is up there. Rock does. Blended, not
// added: over a noon sky added red only goes white.
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform float level = 1.0;

void vertex() {
	vec3 at = (MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float size = clamp(-at.z * 0.12, 3.0, 52.0) * (0.85 + 0.25 * min(level, 3.0));
	// a little nearer than the crown it sits in, or the horns cut it up
	at *= 1.0 - 2.5 / max(length(at), 5.0);
	POSITION = PROJECTION_MATRIX * vec4(at + vec3(VERTEX.xy * size, 0.0), 1.0);
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float core = smoothstep(0.12, 0.03, r);
	float halo = pow(max(1.0 - r, 0.0), 3.0) * 0.75;
	float streak = smoothstep(0.04, 0.0, abs(p.y)) * pow(max(1.0 - abs(p.x), 0.0), 2.0) * 0.8;
	float spike = smoothstep(0.035, 0.0, abs(p.x)) * pow(max(1.0 - abs(p.y) * 1.8, 0.0), 2.5) * 0.5;
	float a = clamp((halo + streak + spike) * min(level, 1.4) + core, 0.0, 1.0);
	ALBEDO = mix(vec3(1.0, 0.09, 0.02) * (0.9 + level), vec3(4.0, 1.7, 0.9) * (0.6 + 0.5 * level), core);
	ALPHA = a;
}
