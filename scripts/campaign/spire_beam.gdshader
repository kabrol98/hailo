shader_type spatial;
// The Spire's light down the canyon (spire_watch.gd): two crossed strips, a
// bright core in a soft edge. No fog: it has to read from the far end.
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform float heat = 0.0;
uniform float level = 0.5;

void fragment() {
	float across = abs(UV.x - 0.5) * 2.0;
	float core = smoothstep(0.35, 0.0, across);
	float soft = pow(1.0 - across, 2.5);
	vec3 red = vec3(1.0, 0.13, 0.04);
	vec3 hot = vec3(1.0, 0.72, 0.5);
	ALBEDO = (red * soft * 0.6 + mix(red, hot, clamp(heat - 1.0, 0.0, 1.0)) * core * 1.6) * level;
	// never a wall in the face of whoever it is pointing at
	ALPHA = smoothstep(1.5, 9.0, -VERTEX.z);
}
