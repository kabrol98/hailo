shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, specular_disabled;
// A spore adrift in the blight: a seed the size of a lentil in a ball of down,
// a glimmer in the middle. Daylight finds the down, at night little more than
// the glimmer shows. It turns and bobs, and is gone before it reaches the eye.
// COLOR is the emitter's ramp over its life.
// the blight where the player stands, 0..1
uniform float strength = 1.0;
varying flat float number;
varying flat float near;

void vertex() {
	number = fract(float(INSTANCE_ID) * 0.618034 + 0.13);
	vec3 p = MODEL_MATRIX[3].xyz;
	float t = TIME * (0.4 + 0.4 * number) + number * 40.0;
	p += 0.06 * vec3(sin(t), 0.6 * sin(t * 1.7 + 2.0), cos(t * 0.8));
	near = smoothstep(1.2, 2.6, distance(CAMERA_POSITION_WORLD, p));
	float turn = number * 6.28 + 0.6 * sin(t * 0.7);
	vec3 x = INV_VIEW_MATRIX[0].xyz * cos(turn) + INV_VIEW_MATRIX[1].xyz * sin(turn);
	vec3 y = INV_VIEW_MATRIX[1].xyz * cos(turn) - INV_VIEW_MATRIX[0].xyz * sin(turn);
	float size = 0.6 + 0.6 * fract(number * 7.31);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(x * size, 0.0), vec4(y * size, 0.0), INV_VIEW_MATRIX[2], vec4(p, 1.0));
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float pixel = fwidth(p.x);
	float a = atan(p.y, p.x);
	float r = length(p);
	// threads of down, each its own length, and the clear skin round the seed
	float thread = cos(a * 13.0 + 1.3 * sin(r * 5.0 + number * 9.0) + number * 31.0);
	float reach = 0.74 + 0.15 * sin(a * 3.0 + number * 50.0) + 0.09 * sin(a * 7.0 + number * 20.0);
	float fine = smoothstep(0.10, 0.03, pixel);
	float down = mix(0.30, smoothstep(0.2, 1.0, thread) * 0.55 + 0.12, fine) * smoothstep(reach, reach * 0.35, r);
	float skin = smoothstep(0.34 + pixel, 0.12, r);
	float core = smoothstep(0.17 + pixel, 0.04, r);
	NORMAL = normalize(mix(VIEW, (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz, 0.5));
	ALBEDO = COLOR.rgb * 0.5;
	EMISSION = COLOR.rgb * (0.05 + 0.08 * skin + 0.34 * core);
	ALPHA = clamp(0.34 * down + 0.32 * skin + 0.40 * core, 0.0, 1.0) * COLOR.a * strength * near;
}
