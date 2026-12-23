shader_type spatial;
render_mode cull_disabled;
uniform sampler2D blade : filter_linear_mipmap_anisotropic, repeat_disable;
uniform float wind_strength = 1.0;
varying vec3 tint;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	vec2 place = root.xz;
	float uncut = max(VERTEX.y+0.27,0.0);
	float bend = uncut*uncut;
	float sway = sin(dot(place,vec2(0.46,0.33))+TIME*1.54);
	float ripple = sin(dot(place,vec2(1.54,0.44))+TIME*3.15);
	vec3 offset = vec3(0.34, -0.034, 0.195)*(0.64*sway+0.27*ripple)*bend*wind_strength;
	// Rotate the common world gust into this plant's frame.
	mat3 m = mat3(MODEL_MATRIX);
	VERTEX += (offset*m)/max(vec3(dot(m[0],m[0]),dot(m[1],m[1]),dot(m[2],m[2])),vec3(0.001));
	float patch = sin(dot(place,vec2(0.683,1.754)) + sin(place.x*0.83+place.y*0.46));
	tint = pow(COLOR.rgb,vec3(1.59))*mix(vec3(0.53,0.98,1.54),vec3(1.32,1.08,0.757),UV2.x*0.56+0.26+0.238*patch);
}

void fragment() {
	vec4 rib = texture(blade,UV);
	float t = UV.y;
	float r = abs(UV.x*2.0-1.0);
	float rachis = 1.0-smoothstep(0.03,0.154+fwidth(r),r);
	float weathered = smoothstep(0.65,1.19,rib.a*0.24+UV2.x*0.57+t*0.40);
	vec3 col = mix(tint,vec3(0.315,0.226,0.072),weathered*0.82);
	col *= (0.42+rib.b*0.968+0.163*rachis)*(0.18+smoothstep(0.02,0.89,t)*0.91);
	vec3 seed = mix(vec3(0.166,0.056,0.022),vec3(0.455,0.244,0.068),rib.b*0.8);
	ALBEDO = mix(col,seed,UV2.y);
	vec3 face = FRONT_FACING ? NORMAL : -NORMAL;
	NORMAL = normalize(face + VIEW_MATRIX[1].xyz*0.62);
	ROUGHNESS = 0.629 + UV2.y*0.18 + (rib.a-0.5)*0.118;
	SPECULAR = 0.234;
	BACKLIGHT = ALBEDO*(0.216 + t*0.408);
}
