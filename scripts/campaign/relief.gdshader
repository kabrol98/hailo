shader_type canvas_item;
render_mode unshaded;

// One sample per metre from the simulation. Trace the isolines, trail
// edges and banks in screen pixels so they stay sharp under magnification.
uniform sampler2D elevation : filter_linear, repeat_disable;
uniform sampler2D trail : filter_linear, repeat_disable;
uniform sampler2D water : filter_linear, repeat_disable;
uniform float span;
uniform float unit;
uniform vec3 low;
uniform vec3 high;
uniform vec3 basin;
uniform bool city;
uniform bool arid;
uniform vec2 rise = vec2(-0.9, 8.0);
uniform sampler2D beyond : filter_linear, repeat_disable, hint_default_black;

float band(float h) {
	float w = max(fwidth(h), 0.001);
	return (1.0 - smoothstep(0.0, w * unit, abs(fract(h + 0.5) - 0.5)))
		* smoothstep(0.001, 0.013, w * unit) * (1.0 - smoothstep(0.26, 0.7, w));
}

void fragment() {
	vec2 m = (UV - 0.5) * span;
	vec2 step_uv = 1.0 / vec2(textureSize(elevation, 0));
	vec2 q = 0.5 + m * step_uv;
	float h = texture(elevation, q).r;
	float path = texture(trail, q).r;
	float wet = texture(water, q).r;
	vec2 dx = vec2(step_uv.x, 0.0);
	vec2 dy = vec2(0.0, step_uv.y);
	float gx = texture(elevation, q + dx).r - texture(elevation, q - dx).r;
	float gy = texture(elevation, q + dy).r - texture(elevation, q - dy).r;
	vec3 n = normalize(vec3(gx, gy, 1.1));
	float sun = dot(n, normalize(vec3(0.6, 0.8, 0.83)));
	vec3 ink = mix(low, high, smoothstep(rise.x, rise.y, h));
	ink *= 0.74 + 0.56 * sun;
	if (city) {
		ink = mix(low, high, smoothstep(0.06, 0.19, h));
		ink = mix(ink, vec3(0.22, 0.5, 0.42), path);
		ink = mix(ink, vec3(0.55, 0.43, 0.34), wet * 0.7);
		ink += 0.17 * smoothstep(0.25, 2.0, h) + 0.2 * smoothstep(8.0, rise.y, h) * step(9.0, rise.y);
		ink = mix(ink, low * 0.42 + vec3(0.05, 0.0, 0.055), smoothstep(-1.0, -8.0, h));   // the wound
	} else {
		ink += vec3(0.35, 0.51, 0.48) * (band(h * 1.33 + 0.25) * 0.26 + band(h * 0.333 + 0.0625) * 0.25);
		ink = mix(ink, vec3(0.055, 0.10, 0.12), smoothstep(0.38, 0.61, path) * 0.48);
		ink = mix(ink, vec3(0.79, 0.72, 0.5), smoothstep(0.61, 0.8, path) * 0.86);
		float edge = 0.5 + 0.06 * sin(m.x * 0.73 + m.y);
		ink = mix(ink, basin * 1.64, smoothstep(edge - 0.15, edge, wet));
		ink = mix(ink, basin, smoothstep(edge, edge + 0.15, wet));
		if (arid) {
			ink *= 1.0 - wet * 0.12;
			// rock nobody walks on, dark, so the canyon stands out: the
			// plateau, and the two low tables inside it (not the 22 m mesa)
			float rock = max(smoothstep(23.0, 25.5, h), smoothstep(13.45, 13.75, h) * (1.0 - smoothstep(18.0, 20.0, h)));
			ink = mix(ink, vec3(dot(ink, vec3(0.3, 0.5, 0.2))) * vec3(0.44, 0.35, 0.29), rock * 0.9);
		}
	}
	// Metres past the foot of the walls. The way through reads as a shape.
	float past = texture(beyond, q).r;
	ink *= 1.0 - 0.66 * smoothstep(1.0, 9.0, past);
	ink += vec3(0.3, 0.37, 0.39) * (1.0 - smoothstep(0.6, 1.8, abs(past - 2.4) / max(fwidth(past), 0.05)));
	float grain = fract(52.982 * fract(dot(floor(m * 5.0), vec2(0.06711, 0.00583))));
	ink += (grain - 0.5) * 0.036;
	ink *= 1.0 - 0.32 * smoothstep(0.34, 0.71, length(UV - 0.5));
	ink += vec3(0.073, 0.1, 0.11) * max(band(m.x / 50.0), band(m.y / 50.0));
	COLOR = vec4(ink, 1.0);
}
