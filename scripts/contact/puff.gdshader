shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_never, skip_vertex_transform, shadows_disabled, diffuse_lambert_wrap;
// Dust, spray mist and the flash of a spark: a soft card that opens and thins.
//   origin: start   x: drift velocity   y: first size, last size, spin
//   z: floor height, seed, glow (0 is dust, below 0 is spray)
//   custom: birth, life, stretch along the drift
uniform float now;
uniform sampler2D cloud : filter_linear_mipmap, repeat_enable;
varying vec4 tint;
varying vec3 world;
varying float age;
varying vec3 extra;

void vertex() {
	age = (now - INSTANCE_CUSTOM.x) / INSTANCE_CUSTOM.y;
	float t = clamp(age, 0.0, 1.0);
	vec3 form = MODEL_MATRIX[1].xyz;
	extra = MODEL_MATRIX[2].xyz;
	vec3 at = MODEL_MATRIX[3].xyz + MODEL_MATRIX[0].xyz * INSTANCE_CUSTOM.y * (1.0 - exp(-2.6 * t)) / 2.6;
	float size = mix(form.x, form.y, 1.0 - pow(1.0 - t, 2.4)) * step(0.0, age) * step(age, 1.0);
	float a = extra.y * 6.283 + form.z * t;
	vec2 q = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * VERTEX.xy * size;
	// A spurt is drawn out along its way instead of turning.
	vec2 run = (VIEW_MATRIX * vec4(MODEL_MATRIX[0].xyz, 0.0)).xy;
	if (INSTANCE_CUSTOM.z > 0.0 && length(run) > 0.05) {
		run = normalize(run);
		q = (run * VERTEX.y * (1.0 + INSTANCE_CUSTOM.z) + vec2(run.y, -run.x) * VERTEX.x) * size;
	}
	vec3 eye = (VIEW_MATRIX * vec4(at, 1.0)).xyz + vec3(q, 0.0);
	world = (INV_VIEW_MATRIX * vec4(eye, 1.0)).xyz;
	VERTEX = eye;
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 0.8, 0.0, 0.0)).xyz + vec3(0.0, 0.0, 0.6));
	tint = COLOR;
}

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float r = length(q);
	float n = texture(cloud, UV * 0.37 + extra.yy * vec2(3.7, 1.9)).r;
	float fade = pow(1.0 - clamp(age, 0.0, 1.0), 1.35);
	// The noise eats in from the edge as the card thins.
	float body = smoothstep(1.0, 0.15, r + (n - 0.42) * (0.55 + 0.7 * age));
	// Meet the ground softly, and get out of the way when right at the eye.
	body *= smoothstep(-0.01, 0.11, world.y - extra.x) * smoothstep(0.35, 1.1, -VERTEX.z);
	// Spray takes its light from the sky all round, like the water it left, so
	// it stays the brighter of the two at any hour.
	float wet = step(extra.z, -0.01);
	ALBEDO = tint.rgb * (0.8 + 0.4 * n) * step(extra.z, 0.01);
	EMISSION = tint.rgb * max(extra.z, 0.0);
	METALLIC = wet;
	ROUGHNESS = mix(1.0, 0.55, wet);
	SPECULAR = 0.0;
	ALPHA = clamp(body * fade * tint.a, 0.0, 1.0);
}
