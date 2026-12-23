shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;

// Use the emitter's original drift and colour ramp. Taper the motes before
// they can obscure the sights. The luminous form also carries the ship spores.
uniform bool luminous = false;
varying float visibility;

void vertex() {
	vec3 p = MODEL_MATRIX[3].xyz;
	visibility = smoothstep(0.85, 3.15, distance(CAMERA_POSITION_WORLD, p));
	float angle = dot(p, vec3(0.63, 0.17, -0.4)) + 0.66*TIME;
	vec3 x = INV_VIEW_MATRIX[0].xyz;
	vec3 y = INV_VIEW_MATRIX[1].xyz;
	vec3 tangent = x*cos(angle) + y*sin(angle);
	vec3 normal = y*cos(angle) - x*sin(angle);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(tangent, 0.0), vec4(normal, 0.0),
		INV_VIEW_MATRIX[2], vec4(p, 1.0));
}

void fragment() {
	vec2 p = (UV-0.5)*2.0;
	if (!luminous) {
		p.x *= 1.38;
		p.y += 0.073*p.x*p.x;
	}
	float r = length(p);
	float width = clamp(0.5*fwidth(r), 0.06, 0.35);
	float weight;
	if (luminous) {
		float glow = 1.0-smoothstep(0.0, 1.0, r);
		float point = 1.0-smoothstep(0.21-width, 0.32+width, r);
		weight = 0.36*glow*glow + 0.76*point;
	} else {
		weight = 0.74*(1.0-smoothstep(0.19-width, 0.80+width, r));
	}
	ALBEDO = COLOR.rgb;
	ALPHA = COLOR.a * visibility * min(1.0, weight);
}
