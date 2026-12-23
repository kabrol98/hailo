shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_never, skip_vertex_transform, shadows_disabled, diffuse_lambert_wrap;
// Clods, chips, sparks and drops. One quad each, thrown on a ballistic path
// worked out here, so a live fleck costs the CPU nothing. The instance's
// transform is not a transform (see spray.gd):
//   origin: start   x: velocity   y: size, streak, drag   z: floor height, seed, glow
//   custom: birth, life, gravity, wet
uniform float now;
varying vec4 tint;
varying float glow;
varying float seed;
varying float wet;

void vertex() {
	float age = now - INSTANCE_CUSTOM.x;
	float life = INSTANCE_CUSTOM.y;
	vec3 start = MODEL_MATRIX[3].xyz;
	vec3 vel = MODEL_MATRIX[0].xyz;
	vec3 form = MODEL_MATRIX[1].xyz;
	vec3 extra = MODEL_MATRIX[2].xyz;
	float slow = exp(-form.z * age);
	vec3 at = start + vel * (1.0 - slow) / max(form.z, 0.01) - vec3(0.0, 0.5 * INSTANCE_CUSTOM.z * age * age, 0.0);
	vec3 v = vel * slow - vec3(0.0, INSTANCE_CUSTOM.z * age, 0.0);
	float landed = step(at.y, extra.x);
	at.y = max(at.y, extra.x + form.x * 0.3);
	v *= 1.0 - landed;
	vec3 eye = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
	vec3 run = (VIEW_MATRIX * vec4(v, 0.0)).xyz;
	vec2 dir = length(run.xy) > 0.02 ? normalize(run.xy) : vec2(cos(extra.y * 6.283), sin(extra.y * 6.283));
	float on = step(0.0, age) * step(age, life);
	// Hold the size, then shrink out over the last third.
	float width = form.x * on * (1.0 - smoothstep(0.62, 1.0, age / life));
	float len = width * (1.0 + form.y * length(run.xy));
	// Never thinner than about a pixel: distant flecks fade instead of crawling.
	float px = -eye.z / (PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y * 0.5);
	float grow = max(1.0, 1.3 * px / max(width, 1e-5));
	eye.xy += dir * VERTEX.y * max(len, width * grow) + vec2(-dir.y, dir.x) * VERTEX.x * width * grow;
	VERTEX = eye;
	NORMAL = vec3(0.0, 0.0, 1.0);
	tint = vec4(COLOR.rgb, COLOR.a / grow);
	glow = extra.z;
	seed = extra.y;
	wet = INSTANCE_CUSTOM.w;
}

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	// Clods and chips are ragged; drops and sparks are round.
	float rag = 0.21 * sin(atan(q.y, q.x) * 3.0 + seed * 40.0) * (1.0 - wet) * step(glow, 0.01);
	float r = length(q) + rag;
	float body = 1.0 - smoothstep(mix(0.62, 0.1, wet), 0.98, r);
	NORMAL = normalize(vec3(q * 0.8, 0.75));
	ALBEDO = tint.rgb * step(glow, 0.01);
	EMISSION = tint.rgb * glow * (0.4 + 0.6 * smoothstep(0.7, 0.0, r));
	// A drop is mostly sky.
	METALLIC = wet * 0.85;
	ROUGHNESS = mix(0.93, 0.3, wet);
	SPECULAR = mix(0.2, 0.6, wet);
	ALPHA = body * tint.a;
}
