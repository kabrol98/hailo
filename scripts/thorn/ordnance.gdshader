shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// The Thorn's guns in the hand and on the ground (docs/art/ordnance). All of a
// kind share one material; what a gun is doing is in its instance uniforms.
// form: object-space normal, openness. skin: colour. matter: roughness, metal,
// the light behind a membrane, wet film.
uniform sampler2D form : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D skin : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D matter : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D grain : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 tint : source_color = vec3(1.0, 0.56, 0.12);
uniform vec3 deep : source_color = vec3(0.62, 0.17, 0.02);
// what its cell holds: 0.12 dead, 1.6 at rest, 9 about to fire
instance uniform float energy = 3.25;
// Only enemy mounts, never a pickup or the first-person gun.
instance uniform float carried = 0.0;
// 0..1, and how far the barrel is driven back, in metres of the mesh
instance uniform float heat = 0.0;
instance uniform float recoil = 0.0;
// seconds since the last shot
instance uniform float shot = 9.0;
varying vec3 rest;
varying vec3 eye;
varying vec3 plain;
varying float barrel;
varying flat float power;
varying flat mat3 to_view;

void vertex() {
	power = 2.1 * energy / (energy + 4.0);
	rest = VERTEX;
	plain = NORMAL;
	barrel = CUSTOM0.w;
	// it breathes, and swells as it is charged
	float breath = 0.5 + 0.5 * sin(TIME * 1.9 + VERTEX.x * 5.5);
	VERTEX += CUSTOM0.xyz * (0.0011 * breath * min(power * 2.0, 1.0) + 0.0030 * max(power - 0.5, 0.0) - 0.0030 * exp(-14.0 * shot));
	VERTEX.x -= barrel * recoil;
	eye = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
	to_view = mat3(VIEW_MATRIX * MODEL_MATRIX);
}

void fragment() {
	vec4 f = texture(form, UV);
	vec4 m = texture(matter, UV);
	vec3 n = normalize(f.rgb * 2.0 - 1.0);
	vec3 side = abs(n) * abs(n) * abs(n);
	side /= side.x + side.y + side.z;
	// grain finer than the maps, laid on from three sides so it crosses their seams
	vec4 gx = texture(grain, rest.yz * 5.5);
	vec4 gy = texture(grain, rest.zx * 5.5);
	vec4 gz = texture(grain, rest.xy * 5.5);
	vec4 g = gx * side.x + gy * side.y + gz * side.z;
	vec2 dx = (gx.rg - 0.5) * side.x;
	vec2 dy = (gy.rg - 0.5) * side.y;
	vec2 dz = (gz.rg - 0.5) * side.z;
	float lit = smoothstep(0.19, 0.27, m.b);
	float held = clamp((m.b - 0.22) / 0.78, 0.0, 1.0);
	// The flash of a shot is centimetres from the membranes by the bore. There
	// they only glow: matt, dark and smooth, or every rib of them turns white.
	float near = lit * smoothstep(0.5, 1.0, barrel);
	n = normalize(mix(n, normalize(plain), 0.6 * near));
	n += vec3(dy.y + dz.x, dx.x + dz.y, dx.y + dy.x) * mix(0.34, 0.12, max(m.g, lit));
	NORMAL = normalize(to_view * n);
	ALBEDO = texture(skin, UV).rgb * (0.80 + 0.40 * g.b) * mix(vec3(1.0), tint * 1.4, lit) * (1.0 - 0.7 * near);
	ROUGHNESS = clamp(m.r + 0.30 * (g.a - 0.5) * (1.0 - lit) + 0.4 * near, 0.12, 1.0);
	METALLIC = m.g;
	SPECULAR = mix(0.5, 0.22, lit) * (1.0 - 0.7 * near);
	AO = f.a;
	AO_LIGHT_AFFECT = 0.45;
	CLEARCOAT = 0.55 * m.a * f.a * (1.0 - m.g) * (1.0 - 0.8 * lit) * (1.0 - near);
	CLEARCOAT_ROUGHNESS = 0.18;
	float face = clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0);
	EMISSION = vec3(0.0);
	if (lit > 0.01) {
		// what glows floats some way in: clouds and motes at three depths, which
		// slide against the vessels of the membrane as the gun turns
		vec3 into = normalize(rest - eye);
		float drift = TIME * 0.012 * min(power * 2.0, 1.5);
		float cloud = 0.0;
		float mote = 0.0;
		for (int i = 0; i < 3; i++) {
			vec3 q = rest + into * (0.006 + 0.010 * float(i)) + vec3(drift * (1.0 + 0.6 * float(i)), 0.0, 0.0);
			float t = 5.0 - float(i);
			vec4 c = texture(grain, q.yz * t) * side.x + texture(grain, q.zx * t) * side.y + texture(grain, q.xy * t) * side.z;
			cloud += c.b * (0.45 - 0.10 * float(i));
			mote = max(mote, smoothstep(0.62, 0.80, c.b) * (1.0 - 0.25 * float(i)));
		}
		float through = mix(0.40, 1.0, face);
		// a shot empties it from the front, and it fills again
		float drained = 1.0 - 0.75 * exp(-9.0 * shot);
		float inner = held * through * (0.45 + 1.35 * cloud) * power * drained;
		inner += held * mote * through * power * 0.6;
		vec3 glow = mix(deep, tint, smoothstep(0.05, 0.55, inner));
		glow = mix(glow, mix(tint, vec3(1.0), 0.45), smoothstep(0.75, 1.5, inner));
		EMISSION = lit * glow * min(0.10 * power + inner * 1.8, 1.45);
		EMISSION += tint * 0.05 * power * pow(1.0 - face, 3.0) * lit;
	}
	// the light it holds leaks into the folds round it
	float fold = smoothstep(0.75, 0.25, f.a);
	float leak = clamp(m.b / 0.17, 0.0, 1.0) * (1.0 - lit);
	EMISSION += mix(deep, tint, 0.35 * leak) * leak * leak * (0.12 + 0.30 * g.b) * power;
	// and falls on the rest of the gun, so its outline holds in the dark
	EMISSION += mix(texture(skin, UV).rgb, vec3(0.16), 0.35) * mix(tint, vec3(1.0), 0.5) * f.a * (0.095 + 0.40 * pow(1.0 - face, 2.5)) * min(power, 1.4) * (1.0 - lit);
	// Seen down the bore, the cell shrinks to a few pixels. Carry its
	// colour onto the barrel ribs without bleaching the membrane.
	float reach = carried * smoothstep(2.0, 10.0, length(VERTEX));
	EMISSION += tint * reach * power * (1.0 - lit) * f.a
		* (0.35 * leak + 0.18 * (1.0 - face) + 0.68 * barrel);
	// iron too hot to fire: it smoulders from its grooves out
	float ember = smoothstep(0.55, 1.0, heat) * smoothstep(0.1, 0.4, m.g) * smoothstep(0.15, 0.95, barrel);
	EMISSION += mix(vec3(0.42, 0.025, 0.004), vec3(1.25, 0.30, 0.03), fold) * ember * (0.02 + fold + 0.55 * smoothstep(0.52, 0.78, g.b));
}
