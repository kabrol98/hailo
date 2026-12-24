shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, diffuse_burley, specular_schlick_ggx;
// The Thorn's roots, gone to ground: wet vessels lying half in the soil, with
// the hearts' light pumped out through them (scripts/environment/vessels.gd).
// The mesh lies on the ground, its middle row raised. The relief of the roots
// (docs/art/growths/vessel.py), the soil against them and their light are
// drawn on that.
// UV: across the strip (-1..1), metres along it from its thick end.
// UV2: half the width of the strip, spans from its end.
// CUSTOM0: metres to the hive's heart along the way the light takes, the
// trunk's radius, how far it lies out of the ground (0..1), its own number.
// CUSTOM1: how sharply its path turns (1/m), length of a span, radii along it,
// metres to a kerb (above 0 on the paving, below 0 beside it).
// CUSTOM2, CUSTOM3: another vessel that it runs over: which way it lies, over
// its radius; how far off it is, in radii; metres along it from where they meet.
// relief: slope across and along, height, how near the light lies.
uniform sampler2D relief : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grain : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D crumb : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 tint : source_color = vec3(0.95, 0.25, 0.8);
uniform vec3 soil : source_color = vec3(0.36, 0.29, 0.23);
uniform vec3 hide_dark : source_color = vec3(0.11, 0.03, 0.065);
uniform vec3 hide_light : source_color = vec3(0.33, 0.12, 0.16);
// 0: loose ground, heaped along it. 1: paving, which breaks.
uniform float brittle = 0.0;
// the pocket's blight, 0..1
uniform float strength = 1.0;
// the heart's own beat (hive_part.gd), and how far apart its waves run
const float BEAT = 1.963;
const float APART = 3.6;
// the size of the relief in radii, and how high it stands
const vec2 SHEET = vec2(6.4, 25.6);
const float HIGH = 0.80;
varying vec3 wp;
varying vec3 side;
varying vec3 up;
varying vec4 vein;
varying vec4 bend;
varying vec4 over_a;
varying vec4 over_b;
varying float across;
varying float tent;

float wave(float flow, float number, float time) {
	float f = fract(time / BEAT - flow / APART - 0.13 * number);
	return smoothstep(0.0, 0.06, f) * exp(-4.0 * f);
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void vertex() {
	vein = CUSTOM0;
	bend = CUSTOM1;
	over_a = CUSTOM2;
	over_b = CUSTOM3;
	across = UV.x * UV2.x;
	float swell = 1.0 + 0.15 * wave(vein.x, vein.w, TIME);
	tent = (1.0 - abs(UV.x)) * vein.y * mix(-0.2, 0.80, vein.z) * swell;
	VERTEX += NORMAL * (0.006 + tent);
	wp = VERTEX;
	up = NORMAL;
	side = TANGENT;
	// The ground bends between its corners: drawn as if a little nearer, the
	// strip shows where it lies a finger's breadth under a crease. No more
	// than that, and less where it stands out of the ground, or it shows
	// through the feet of whoever is on it.
	vec4 seen = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	float away = length(seen.xyz);
	float nudge = max(min(0.02 + 0.008 * away, 0.05) - 0.5 * max(tent, 0.0), 0.012);
	vec4 nearer = PROJECTION_MATRIX * vec4(seen.xyz * (1.0 - min(nudge / away, 0.5)), 1.0);
	POSITION = PROJECTION_MATRIX * seen;
	POSITION.z = nearer.z / nearer.w * POSITION.w;
}

// How far a vessel drawn before this one stands in the line of sight here:
// between where the sight meets the ground and where it was at that one's height.
float hidden(vec4 c, vec2 sight) {
	float top = c.z + dot(c.xy, sight) * 0.55 / max(length(c.xy), 0.001);
	float off = c.z * top < 0.0 ? 0.0 : min(abs(c.z), abs(top) + 0.4);
	return smoothstep(1.7, 1.1, off) * smoothstep(1.2, 0.8, abs(c.w));
}

// The piece of broken paving `p` lies in: its tilt, how far from its edge, its
// own number.
vec4 shards(vec2 p) {
	vec2 at = floor(p);
	vec2 mine = at;
	vec2 middle = vec2(9.0);
	vec2 next = vec2(9.0);
	for (float i = -1.0; i < 1.5; i += 1.0) {
		for (float k = -1.0; k < 1.5; k += 1.0) {
			vec2 id = at + vec2(i, k);
			vec2 to = id + vec2(hash(id), hash(id + 17.0)) - p;
			if (dot(to, to) < dot(middle, middle)) {
				next = middle;
				middle = to;
				mine = id;
			} else if (dot(to, to) < dot(next, next)) {
				next = to;
			}
		}
	}
	return vec4(hash(mine + 5.0) - 0.5, hash(mine + 9.0) - 0.5, dot(0.5 * (middle + next), normalize(next - middle)), hash(mine + 13.0));
}

void fragment() {
	float radius = vein.y;
	float beat = wave(vein.x, vein.w, TIME);
	float swell = 1.0 + 0.15 * beat;
	float span = fract(UV2.y);
	// in radii: how far from its middle, how far along
	float turned = vein.w > 0.5 ? -1.0 : 1.0;
	vec2 at = vec2((across + 0.5 * bend.x * bend.y * bend.y * span * (1.0 - span)) / radius * turned, bend.z + 43.0 * vein.w);
	vec2 sheet = at / SHEET + vec2(0.5, 0.0);
	vec2 dx = dFdx(sheet);
	vec2 dy = dFdy(sheet);
	float pixel = max(fwidth(across), 0.0001);
	// far off it is mostly light. Through a sight it is as near as it looks.
	float far = smoothstep(2.0, 9.5, -VERTEX.z * 1.235 / abs(PROJECTION_MATRIX[1][1]));
	vec3 a = normalize(side);
	vec3 rise = normalize(up);
	vec3 ahead = normalize(cross(rise, a));
	vec3 eye = (INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz;
	// it goes under a kerb, and comes up again behind it
	float risen = vein.z * (bend.w < 0.0 ? smoothstep(0.0, 0.05, -bend.w) : smoothstep(0.14, 0.42, bend.w));
	if (far < 1.0 && tent > 0.0) {
		// where the line of sight meets the round of it, not the raised strip
		vec2 slant = vec2(dot(eye, a) * turned, dot(eye, ahead)) / max(dot(eye, rise), 0.3) / SHEET;
		float lod = log2(max(min(length(dx * vec2(512.0, 2048.0)), length(dy * vec2(512.0, 2048.0))), 0.5));
		float top = tent / radius;
		float above = top;
		vec2 to = sheet;
		for (float i = 1.0; i < 6.5; i += 1.0) {
			float level = top * (1.0 - i / 6.0);
			vec2 on = sheet - slant * (top - level);
			float under = level - textureLod(relief, on, lod).b * 1.25 * HIGH * swell;
			if (under <= 0.0) {
				to = mix(to, on, above / max(above - under, 0.0001));
				break;
			}
			above = under;
			to = on;
		}
		sheet = to;
		at = (sheet - vec2(0.5, 0.0)) * SHEET;
	}
	sheet.x = clamp(sheet.x, 0.004, 0.996);
	vec4 form = textureGrad(relief, sheet, dx, dy);
	float high = form.b * 1.25 * HIGH * swell;
	vec4 c = texture(crumb, wp.xz * 0.93);
	float clod = clamp((c.b - 0.5) * 2.4, -0.8, 0.8);
	// Soil reaches up its sides and over it here and there, but the light in it
	// always shows.
	float along = UV.y;
	float dip = smoothstep(0.25, 1.1, 0.7 * sin(along * 1.9 + vein.w * 70.0) + 0.5 * sin(along * 4.3 + vein.w * 33.0));
	dip *= mix(1.0, 0.35, smoothstep(0.35, 0.85, form.a));
	float level = mix(1.0, 0.07, risen) + 0.50 * dip + (0.05 + 0.30 * dip) * clod;
	float soft = (0.002 + 0.7 * pixel) / radius;
	float bare = smoothstep(-soft, soft, high - max(level, 0.03)) * smoothstep(0.08, 0.26, risen);
	// earth thrown up along it, dark where they meet
	float near = textureGrad(relief, sheet, dx + vec2(0.05, 0.0), dy + vec2(0.0, 0.0125)).b;
	float off = abs(at.x) / (0.5 * SHEET.x);
	float edge = smoothstep(1.0, 0.8, abs(UV.x));
	float heap = smoothstep(1.0, 0.25, off + 0.25 * clod) * smoothstep(0.05, 0.5, risen);
	float contact = max(exp(-max(level - high, 0.0) / (0.10 + pixel / radius)) * smoothstep(0.0, 0.1, high), 0.85 * smoothstep(0.0, 0.40, near)) * smoothstep(0.1, 0.7, risen);
	float covered = max(hidden(over_a, eye.xz / max(eye.y, 0.25)), hidden(over_b, eye.xz / max(eye.y, 0.25)));
	float cover = max(heap * mix(0.5, 0.8, dip), 0.85 * contact);
	vec3 earth = soil * (0.50 + 0.36 * clod) * (1.0 - 0.6 * contact);
	vec3 lie = rise + vec3(c.r - 0.5, 0.0, c.g - 0.5) * 1.6;
	float gap = 0.0;
	if (brittle > 0.0) {
		cover = 0.85 * contact;
		float reach = 0.85 * risen - off;
		if (bare < 1.0 && reach > -0.25) {
			vec4 piece = shards(wp.xz / 0.17);
			float broken = smoothstep(0.0, 0.25, reach + 0.5 * (piece.w - 0.5));
			gap = smoothstep(0.045 + 4.0 * pixel, 0.012, piece.z) * broken * broken * (0.35 + 0.65 * piece.w);
			lie = rise + vec3(piece.x, 0.0, piece.y) * 0.5;
			earth = soil * mix(0.30, 0.10, max(gap, contact));
			cover = max(broken * (0.10 + 0.34 * piece.w), max(gap, cover));
		}
	}
	// over another vessel, only its shadow
	cover = mix(cover, 0.75 * contact, covered) * edge;
	earth *= 1.0 - 0.9 * covered;
	float shown = max(bare, cover) * strength;
	if (shown < 0.004) {
		discard;
	}
	vec4 fib = texture(grain, vec2(at.x * radius * 3.1 + 0.05 * sin(along * 7.0) + vein.w * 0.37, along * 1.15 + vein.w * 0.71));
	vec3 hide = mix(hide_dark, hide_light, smoothstep(0.30, 0.70, fib.b) * (0.12 + 0.88 * smoothstep(0.1, 0.8, high)));
	ALBEDO = mix(earth, hide, bare);
	vec2 slope = (form.rg - 0.5) * 5.0 * HIGH * swell;
	slope.x *= turned;
	vec3 bulge = rise - a * slope.x - ahead * slope.y + (a * (fib.r - 0.5) * turned + ahead * (fib.g - 0.5)) * 0.9 * (1.0 - far);
	NORMAL = normalize((VIEW_MATRIX * vec4(mix(lie, bulge, bare), 0.0)).xyz);
	ROUGHNESS = mix(0.85, 0.26 + 0.34 * fib.a + 0.20 * far, bare);
	SPECULAR = mix(0.25, 0.36 - 0.12 * far, bare);
	// Light from inside: threads through the middle of it, dulled by the hide
	// over them, and faintly through the soil they lie under.
	vec3 deep = vec3(tint.r * tint.r, tint.g * tint.g * 0.3, tint.b * tint.b * 0.8);
	float dim = 1.0 - form.a;
	float thread = mix(exp(-20.0 * dim * dim), exp(-3.2 * dim * dim), far);
	// a wall it runs up shows it from far off: no line of light there
	float far_glow = far * smoothstep(0.35, 0.8, rise.y);
	float inner = thread * mix(0.45 + 0.9 * smoothstep(0.25, 0.70, fib.b), 1.0, far) * (0.26 + 0.74 * far_glow + (1.2 + 0.2 * far_glow) * beat) * mix(0.3, 1.0, vein.z);
	float through = 0.16 * smoothstep(0.3, 1.0, form.a) * (0.15 + beat) * (1.0 - 0.9 * clod);
	through *= mix(1.0, 2.5 * gap, brittle);
	EMISSION = mix(deep, tint, smoothstep(0.10, 0.80, inner)) * mix(through * (1.0 - covered), inner, bare) * smoothstep(0.0, 0.2, risen);
	ALPHA = shown;
}
