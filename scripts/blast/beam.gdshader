shader_type spatial;
render_mode unshaded, blend_premul_alpha, cull_disabled, shadows_disabled, depth_draw_never, fog_disabled;
// A shot too fast to see: a tracer or a lance's beam. One strip from UV.y = 0
// at the gun to 1 where it hit, turned about its own axis to face the camera.
// It thins to nothing at the gun, so it has no cut end to look into.
instance uniform vec3 tint = vec3(1.0, 0.85, 0.5);
instance uniform float wide = 0.012;      // metres, the lit core
instance uniform float reach = 10.0;      // metres
instance uniform float gone = 0.0;        // 0 fresh, 1 out
varying float along;

void vertex() {
	vec3 axis = normalize(MODEL_MATRIX[2].xyz);
	vec3 at = MODEL_MATRIX[3].xyz + axis*(UV.y*reach);
	vec3 away = at - CAMERA_POSITION_WORLD;
	vec3 side = cross(axis, away);
	side = dot(side,side) > 1e-8 ? normalize(side) : MODEL_MATRIX[0].xyz;
	along = UV.y*reach;
	// never thinner than about a pixel, or a far one breaks into dashes
	float half_wide = max(wide*1.5, length(away)*0.0011);
	VERTEX = (inverse(MODEL_MATRIX)*vec4(at + side*(UV.x - 0.5)*2.0*half_wide, 1.0)).xyz;
}

void fragment() {
	float d = abs(UV.x - 0.5)*2.0;
	float halo = pow(1.0 - d, 2.0);
	float core = 1.0 - smoothstep(0.12, 0.42, d);
	float start = smoothstep(0.0, clamp(wide*12.0, 0.4, 1.3), along);
	float near = smoothstep(0.25, 1.2, length(VERTEX));
	// It covers what is behind it as well as adding light: light alone turns
	// white over a sunlit wood. Deep in the halo, lighter in the core.
	vec3 deep = tint*mix(vec3(1.0), tint, 0.9);
	float cover = clamp(halo*0.60 + core*0.55, 0.0, 0.92);
	float show = start*near*(1.0 - gone);
	ALBEDO = (deep*halo*0.75 + mix(tint, vec3(1.0), 0.08)*core*0.80)*show;
	ALPHA = cover*show;
}
