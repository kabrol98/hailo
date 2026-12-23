shader_type spatial;
render_mode blend_mix, cull_back, depth_draw_opaque;

uniform sampler2D current : hint_normal, filter_linear_mipmap, repeat_enable;
varying vec2 p;

void vertex() {
	p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	// Broad reflections carry across the bend. Short ripples move faster
	// down the channel than along the reed bed.
	vec2 uv = p * vec2(0.087, 0.22);
	vec2 a = texture(current, uv - TIME * vec2(0.031, 0.002)).rg * 2.0 - 1.0;
	vec2 b = texture(current, uv * 2.09 - TIME * vec2(0.094, 0.036)).rg * 2.0 - 1.0;
	vec2 slope = a * 0.16 + b * 0.075;
	vec3 n = normalize(vec3(slope.x, 1.0, slope.y));
	NORMAL = mat3(VIEW_MATRIX) * n;
	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.4);
	float depth = (COLOR.r - 0.5) * 2.0;
	float damper = smoothstep(0.01, 0.38, depth);
	float runup = slope.y * 0.115 + b.x * 0.02;
	float shoal = 1.0 - smoothstep(0.0, 0.052 + runup, depth);
	float bubbles = smoothstep(0.09, 0.48, b.r - 0.8*a.g) * shoal;
	vec3 river = mix(vec3(0.064,0.105,0.072), vec3(0.009,0.071,0.074), damper);
	float fleck = smoothstep(0.17, 0.65, a.r + b.g * 0.56);
	ALBEDO = river * (0.77 + slope.x) + vec3(0.24, 0.29, 0.21) * (0.57*bubbles + shoal*(0.12 + fleck));
	EMISSION = vec3(0.005,0.013,0.016) * (0.24 + fresnel + fleck * 0.4 + shoal);
	ALPHA = clamp(0.47 + damper * 0.24 + fresnel * 0.44 + shoal * 0.12, 0.0, 1.0);
	ALPHA *= mix(0.18,1.0,smoothstep(-0.006,0.026,depth+runup));
	ROUGHNESS = 0.105 + fleck * 0.058 + shoal * 0.26;
	SPECULAR = 0.48;
}
