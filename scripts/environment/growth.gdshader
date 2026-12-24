shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// The Thorn's growths (docs/art/growths). Every growth of a kind shares one
// material: its colour, beat and flash are instance uniforms.
// form: object-space normal, openness. mask: tissue, light, wear, tone.
uniform sampler2D form : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D mask : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D grain : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 shell_dark : source_color = vec3(0.135, 0.085, 0.115);
uniform vec3 shell_light : source_color = vec3(0.40, 0.265, 0.27);
uniform vec3 horn : source_color = vec3(0.66, 0.56, 0.45);
uniform float wet = 0.35;
// repeats of the fine grain per unit of the model
uniform float grain_scale = 2.2;
// how much its slits and veins light up with distance, where they are too
// fine to carry its colour. Its hide keeps the look it has up close.
uniform float beacon = 1.0;
// how brightly its sac shines at any distance
uniform float lamp = 1.0;
instance uniform vec3 tint : source_color = vec3(0.5, 1.0, 0.3);
// how far into the beat, 0..1. `rate` above 0 beats by itself.
instance uniform float beat = 0.0;
instance uniform float rate = 0.0;
instance uniform float flash = 0.0;
instance uniform float power = 1.0;
// the ground it stands in, which lies on its foot (CUSTOM0.w)
instance uniform vec3 soil : source_color = vec3(0.31, 0.24, 0.18);
// the ground's slope under it: the foot follows, the body stands up straight
// (slope along x and z, and how far it lies above the model's own ground)
instance uniform vec3 lean = vec3(0.0);
uniform vec2 ankle = vec2(0.35, 1.05);
// height of the ground on the model
uniform float ground = 0.0;
// broken: 0 it stands, 1 it has slumped and gone into the ground
instance uniform float fall = 0.0;
varying vec3 at;
varying vec3 rest;
varying vec3 eye;
varying flat vec4 heart;
varying flat vec3 state;
varying float follow;
varying float dirt;
varying flat vec2 far;
varying flat mat3 to_view;

void vertex() {
	float phase = dot(MODEL_MATRIX[3].xyz, vec3(1.7, 0.3, 2.3));
	float pump = rate > 0.0 ? pow(max(sin(TIME * rate + phase), 0.0), 6.0) : beat;
	// a MultiMesh copy that is used up (ammo cells) stays where the beat ends
	float spent = INSTANCE_CUSTOM.x;
	state = vec3(max(pump, spent), phase, power * (1.0 - 0.96 * spent));
	rest = VERTEX;
	VERTEX += CUSTOM0.xyz * state.x;
	dirt = CUSTOM0.w;
	at = VERTEX;
	follow = 1.0 - smoothstep(ankle.x, ankle.y, VERTEX.y);
	VERTEX.y += (dot(lean.xy, VERTEX.xz) + lean.z) * follow;
	if (fall > 0.0) {
		// it bursts outwards, folds over and goes down where it stood
		float limp = smoothstep(0.0, 0.7, fall);
		float sink = smoothstep(0.4, 1.0, fall);
		float over = max(at.y - ground, 0.0);
		float crumple = 0.5 + 0.5 * sin(at.x * 5.3 + phase) * sin(at.z * 4.7 + at.y * 3.1);
		VERTEX.y -= over * (1.0 - (1.0 - limp * mix(0.72, 0.94, crumple)) * (1.0 - sink)) + 0.3 * sink;
		VERTEX.xz *= 1.0 + 0.30 * sin(min(fall * 2.2, 1.0) * 3.14159) * smoothstep(0.1, 0.8, over) + 0.16 * limp;
		VERTEX.xz += 0.42 * limp * over * vec2(cos(phase), sin(phase));
	}
	eye = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
	heart = CUSTOM1;
	far.y = smoothstep(4.0, 22.0, distance(CAMERA_POSITION_WORLD, MODEL_MATRIX[3].xyz));
	far.x = beacon * far.y;
	to_view = mat3(VIEW_MATRIX * MODEL_MATRIX);
}

// How much of a curled larva the line of sight passes, seen through the sac.
float curled(vec3 p, vec3 d, float t) {
	float roll = 0.35 * sin(t * 0.9) + 0.12 * sin(t * 3.7);
	float c = cos(roll);
	float s = sin(roll);
	float sum = 0.0;
	for (int i = 0; i < 7; i++) {
		vec3 q = p + d * (0.18 + 0.2 * float(i));
		q.xz = mat2(vec2(c, s), vec2(-s, c)) * q.xz;
		float a = atan(q.y, q.x);
		float along = a * 0.159 + 0.5;
		float thick = 0.1 + 0.2 * along + 0.022 * sin(a * 13.0);
		float ring = length(vec2(length(q.xy) - 0.42, q.z)) - thick;
		sum += 1.0 - smoothstep(-0.06, 0.07, ring);
	}
	return clamp(sum * 0.42, 0.0, 1.0);
}

void fragment() {
	vec4 f = texture(form, UV);
	vec4 m = texture(mask, UV);
	float wide = min(far.x, 1.2);
	float tissue = smoothstep(0.30 - 0.16 * wide, 0.70 - 0.30 * wide, m.r);
	vec3 n = f.rgb * 2.0 - 1.0;
	// the grain is laid on from three sides, so it runs on across the unwrap's seams
	vec3 side = abs(n) * abs(n) * abs(n);
	side /= side.x + side.y + side.z;
	vec4 gx = texture(grain, rest.yz * grain_scale);
	vec4 gy = texture(grain, rest.zx * grain_scale);
	vec4 gz = texture(grain, rest.xy * grain_scale);
	vec4 g = gx * side.x + gy * side.y + gz * side.z;
	vec2 dx = (gx.rg - 0.5) * side.x;
	vec2 dy = (gy.rg - 0.5) * side.y;
	vec2 dz = (gz.rg - 0.5) * side.z;
	// shaded where it goes into the ground, and soiled a hand's breadth up
	float above = at.y - ground;
	float contact = mix(0.45, 1.0, smoothstep(-0.03, 0.15, above));
	float splash = 0.75 * smoothstep(0.0, 0.1, dirt) * smoothstep(0.16, 0.0, above);
	float buried = smoothstep(0.25, 0.75, max(dirt, splash) + 0.7 * (g.b - 0.5) - 0.25 * m.b);
	n += vec3(dy.y + dz.x, dx.x + dz.y, dx.y + dy.x) * mix(mix(0.62, 0.16, tissue), 1.3, buried);
	n.xz -= lean.xy * follow * n.y;
	NORMAL = normalize(to_view * n);
	float open = f.a * contact;
	// its own colour, pure and deep: squaring alone would turn cyan to green
	vec3 pure = tint - 0.6 * min(min(tint.r, tint.g), tint.b);
	pure *= max(max(tint.r, tint.g), tint.b) / max(max(max(pure.r, pure.g), pure.b), 0.01);
	vec3 deep = pure * mix(tint, vec3(0.45), 0.6);
	float pump = state.x;
	float face = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float rim = pow(1.0 - face, 3.0);
	float speck = 0.72 + 0.56 * g.b;
	vec3 shell = mix(shell_dark, shell_light, smoothstep(0.15, 1.0, m.a) * (0.35 + 0.65 * open)) * speck;
	shell = mix(shell, horn * speck, smoothstep(0.12, 0.85, m.b) * 0.85);
	shell = mix(shell, soil * (0.55 + 0.70 * m.a) * (0.5 + g.b), buried);
	// what is curled up in the sac
	float body = 0.0;
	if (tissue > 0.02 && heart.w > 0.0) {
		body = curled((at - heart.xyz) / heart.w, normalize(at - eye), TIME + heart.x * 9.0 + state.y + pump * 0.4);
	}
	vec3 sac = mix(deep * 0.12 + shell_dark * 0.3, pure * 0.20 + vec3(0.02, 0.012, 0.012), m.a) * (1.0 - 0.7 * body);
	shell = mix(shell, tint * (0.12 + 0.30 * m.a), 0.11 * far.x * (1.0 - buried));
	ALBEDO = mix(shell, sac, tissue) * mix(0.25, 1.0, open);
	float dry = clamp(mix(0.66, 0.40, m.a) + 0.22 * m.b - 0.20 * wet + 0.35 * (g.a - 0.5) * (1.0 - 0.5 * wet), 0.16, 0.95);
	ROUGHNESS = mix(mix(dry, 0.93, buried), 0.16 + 0.10 * g.a, tissue);
	SPECULAR = mix(0.45, 0.6, tissue) * contact;
	AO = open;
	AO_LIGHT_AFFECT = 0.4;
	// The light comes from inside: strongest through the thin middle of the
	// sac, darkened by its vessels and by what is curled up in it.
	float through = mix(0.22, 1.0, face * face);
	float inner = m.g * through * mix(0.16, 1.0, m.a * m.a) * (1.0 - 0.85 * body) * (1.0 + 1.5 * pump) * (1.0 + 3.6 * far.x);
	vec3 glow = mix(deep, mix(pure, tint, smoothstep(0.35, 0.9, inner)), smoothstep(0.02, 0.60, inner));
	glow = mix(glow, vec3(1.0), 0.14 * smoothstep(0.6, 1.3, inner));
	EMISSION = glow * inner * tissue * lamp;
	EMISSION += deep * m.g * (1.0 - tissue) * (0.55 + 1.0 * pump) * (1.0 + 3.6 * far.x);
	EMISSION += tint * rim * tissue * 0.07;
	// on the beat, light wells up between the plates; their backs stay dark
	float gaps = smoothstep(0.85, 0.35, f.a) * smoothstep(0.05, 0.5, above) * (1.0 - tissue);
	EMISSION += tint * far.x * (0.02 * m.a * open + 0.07 * rim + pump * (0.015 + 0.28 * gaps)) * (1.0 - buried);
	EMISSION *= state.z * contact * (1.0 - smoothstep(0.0, 0.35, fall));
	EMISSION += (0.6 * tint + vec3(0.4)) * flash * (mix(0.24, 0.68, far.y) + 1.1 * rim + 0.7 * tissue) * (1.0 - 0.7 * dirt);
}
