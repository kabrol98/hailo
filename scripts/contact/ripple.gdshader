shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_never, shadows_disabled;
// A ring running out over the ford, laid flat on the sheet. Crest and trough
// stand in for the water's own small waves, so what shows is the sky and the
// lamps bending over them. A hard splash also leaves a little foam, gone long
// before the ring is.
//   custom: birth, life, strength, seed
//   color: 0 for a ring. For a surge, the wave a boot shoves out ahead of it:
//   first radius, last radius, drift
uniform float now;
uniform sampler2D current : hint_normal, filter_linear_mipmap, repeat_enable;
varying vec4 data;
varying vec4 surge;
varying vec2 p;
varying float reach;

void vertex() {
	data = INSTANCE_CUSTOM;
	surge = COLOR;
	float age = now - data.x;
	reach = length(MODEL_MATRIX[0].xyz);
	VERTEX *= step(0.0, age) * step(age, data.y);
	VERTEX.xz += surge.zw * age / reach;
	p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

// Bubbles gather in soft clumps, not a net.
float clumps(vec2 at) {
	vec2 a = texture(current, at * 0.9).rg * 2.0 - 1.0;
	vec2 b = texture(current, at * 2.3 + 0.37).rg * 2.0 - 1.0;
	return smoothstep(-0.25, 0.55, a.x + 0.6 * b.y);
}

void fragment() {
	float age = now - data.x;
	float t = clamp(age / data.y, 0.0, 1.0);
	vec2 q = (UV - 0.5) * reach;
	float r = length(q);
	vec2 away = q / max(r, 1e-3);
	float crest;
	float trough;
	float tilt;
	float amp;
	float cover;
	float foam;
	vec2 chop;
	if (surge.y > 0.0) {
		// Out fast, then spent, and strongest the way the boot was going.
		float front = mix(surge.x, surge.y, 1.0 - (1.0 - t) * (1.0 - t));
		// What frays it rides along with the wave. Left on the stream it would boil.
		vec2 ride = away * (2.4 + r - front) + data.w * 7.0;
		vec2 lie = texture(current, ride * 0.13).rg * 2.0 - 1.0;
		chop = texture(current, ride * 0.43 + age * 0.06).rg * 2.0 - 1.0;
		float x = (r + lie.x * 0.16 + chop.x * 0.07 - front) / (0.13 + 0.09 * age);
		crest = exp(-x * x * 1.4);
		trough = exp(-(x + 1.7) * (x + 1.7) * 0.8);
		tilt = -1.6 * x * crest + 0.9 * (x + 1.7) * trough;
		float pace = length(surge.zw);
		float ahead = smoothstep(0.0, 0.9, dot(away, surge.zw) / max(pace, 0.01));
		amp = data.z * (1.0 - t * t) * smoothstep(0.0, 0.08, t) * mix(1.0, mix(0.08, 1.0, ahead), smoothstep(0.0, 1.5, pace));
		amp *= mix(0.18, 1.0, smoothstep(-0.3, 0.35, lie.y + chop.y * 0.7));
		cover = 1.35 * amp;
		foam = clumps(ride) * smoothstep(0.6, 1.0, data.z) * (1.0 - t) * smoothstep(0.35, 1.0, crest) * amp * 0.5;
		// A clean face would flash the sun back like a coin. Small chop breaks it up.
		chop = chop * 0.1 + (texture(current, ride * 2.1).rg * 2.0 - 1.0) * 0.3;
	} else {
		chop = texture(current, p * 0.43 + data.w).rg * 2.0 - 1.0;
		// Quick off the boot, then a steady walk outward.
		float front = 0.04 + 0.2 * (1.0 - exp(-7.0 * age)) + (0.25 * reach) * age;
		// The waves draw apart as they run.
		float x = (r + chop.x * 0.03 - front) / (0.07 + 0.035 * age);
		float pack = smoothstep(1.3, 0.3, x) * smoothstep(-5.2, -0.4, x);
		crest = max(cos(x * 3.1416), 0.0) * pack;
		trough = max(-cos(x * 3.1416), 0.0) * pack;
		tilt = sin(x * 3.1416) * pack;
		amp = data.z * exp(-0.75 * age) * smoothstep(1.0, 0.7, t);
		cover = amp;
		// White water only where the boot broke the surface, and only if it hit hard.
		float fresh = smoothstep(0.5, 0.0, age) * smoothstep(0.35, 1.0, data.z);
		foam = clumps(p + data.w * 3.0) * fresh * (0.55 * crest + 0.5 * smoothstep(0.03, -0.14, r - front));
		chop *= 0.1;
	}
	ALPHA = clamp(cover * (0.75 * crest + 0.62 * trough) + foam * 0.7, 0.0, 0.9) * smoothstep(0.5, 0.43, r / reach);
	// Most of a card is empty water. Don't light it.
	if (ALPHA < 0.004) {
		discard;
	}
	vec2 slope = away * tilt * 0.75 * amp + chop;
	NORMAL = normalize(mat3(VIEW_MATRIX) * vec3(slope.x, 1.0, slope.y));
	ALBEDO = vec3(0.011, 0.043, 0.044) + vec3(0.2, 0.24, 0.23) * crest * min(amp, 1.0) + vec3(1.35, 1.4, 1.36) * foam;
	METALLIC = min(foam * 1.4, 0.9);
	ROUGHNESS = 0.08 + foam * 0.5;
	SPECULAR = 0.5;
}
