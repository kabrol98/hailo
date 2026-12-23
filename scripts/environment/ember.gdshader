shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never;

uniform sampler2D wisps : filter_linear_mipmap, repeat_enable;
varying vec3 phase;

void vertex() {
	// Anchor each jet at its own point on the heated pavement. A slight
	// lean toward the camera keeps the bed visible from an upper storey.
	phase = COLOR.rgb;
	vec3 world = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
	vec3 eye = normalize(CAMERA_POSITION_WORLD - world);
	vec3 right = normalize(cross(vec3(0,1,0),eye) + vec3(0.00001,0,0));
	vec3 up = mix(vec3(0,1,0), cross(eye,right), smoothstep(0.76,1.00,abs(eye.y)));
	VERTEX += right * (UV.x*2.0-1.0) * UV2.x + up * (UV.y-0.025) * UV2.y;
}

void fragment() {
	float y = UV.y;
	float t = TIME * (0.276 + 0.219*phase.r);
	vec2 p = vec2(phase.b + UV.x*0.364, y*0.192 - t + phase.g);
	float drift = texture(wisps,p*0.637).r - 0.5;
	float large = texture(wisps, p + vec2(drift*0.168,0)).r;
	float small = texture(wisps, p*2.318 + vec2(large*0.103,1.39*t)).r;
	float curl = 0.092*sin(18.5*t - y*7.012) + 0.671*drift;
	float lean = (UV.x - 0.5 - y*curl) * 2.0;
	float width = smoothstep(0.04,0.96,abs(UV.x * 2.0 - 1.0));
	float field = 0.833 - 0.938*y - 1.143*lean*lean + (large-0.5)*1.59 + (small-0.5)*0.805;
	float flame = smoothstep(0.04,0.574,field);
	float hot = smoothstep(0.34,1.124,field);
	float fade = (1.0 - smoothstep(0.81,1.0,y)) * (1.0-width) * smoothstep(0.014,0.098,y);
	vec3 tip = vec3(1.28,0.092,0.007);
	vec3 core = vec3(1.478,0.638,0.066);
	ALBEDO = mix(tip,core,hot) * (0.744 + hot * 1.34);
	ALPHA = (flame * 0.653 + max(field+0.29,0.0) * 0.134) * fade;
}
