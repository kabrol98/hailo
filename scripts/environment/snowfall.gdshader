shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_never;

// The station has the same world-space roof in the wave and escort maps.
// Suppress particles at their own centres so snow outside stays visible
// through the three doors, even when the camera is under cover.
uniform vec3 ceiling;
uniform vec2 radius;
varying float opacity;

void vertex() {
	vec3 p = MODEL_MATRIX[3].xyz;
	vec2 outside = abs(p.xz-ceiling.xz)-radius;
	opacity = smoothstep(-0.07,0.44,max(max(outside.x,outside.y),p.y-ceiling.y));
	opacity *= smoothstep(0.48,1.63,distance(CAMERA_POSITION_WORLD,p));
	float size = length(MODEL_MATRIX[0].xyz);
	float theta = INSTANCE_CUSTOM.x;
	vec3 right = INV_VIEW_MATRIX[0].xyz;
	vec3 up = INV_VIEW_MATRIX[1].xyz;
	vec3 x = right*cos(theta) + up*sin(theta);
	vec3 y = up*cos(theta) - right*sin(theta);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(x*size,0.0), vec4(y*size,0.0), INV_VIEW_MATRIX[2], vec4(p,1.0));
}

void fragment() {
	vec2 v = (UV-0.5)*vec2(2.0,2.27);
	float r = length(v);
	float edge = clamp(fwidth(r),0.12,0.48);
	float alpha = 1.0-smoothstep(0.64-edge,0.81+edge,r);
	ALPHA = alpha*opacity*0.90;
	NORMAL = vec3(0.0,0.0,1.0);
	ALBEDO = vec3(0.85,0.91,1.0);
	ROUGHNESS = 1.0;
	EMISSION = vec3(0.20,0.22,0.26);
}
