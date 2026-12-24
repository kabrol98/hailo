shader_type spatial;
// The lit organs on a Thorn weapon: liquid behind a thin skin, bright where
// you look straight in and dark at the edge.
uniform vec3 tint = vec3(0.522, 1.0, 0.051);
uniform sampler2D cells : repeat_enable, filter_linear_mipmap;
varying vec3 at;
varying vec3 out_ward;

void vertex() {
	at = VERTEX*vec3(length(MODEL_MATRIX[0].xyz),length(MODEL_MATRIX[1].xyz),length(MODEL_MATRIX[2].xyz));
	out_ward = NORMAL;
}

void fragment() {
	vec3 w = pow(abs(normalize(out_ward)),vec3(4.0));
	w /= w.x+w.y+w.z;
	vec2 slide = vec2(0.011,0.017)*TIME;
	vec4 weave = texture(cells,at.yz*3.1+slide)*w.x+texture(cells,at.xz*3.1-slide)*w.y+texture(cells,at.xy*3.1+slide)*w.z;
	float facing = clamp(dot(NORMAL,VIEW),0.0,1.0);
	float cell = smoothstep(0.24,0.70,weave.b);
	float beat = 0.88+0.12*sin(TIME*2.3+at.z*9.0);
	vec3 deep = tint*mix(vec3(1.0),vec3(tint.r,sqrt(tint.g),tint.b),0.6);
	ALBEDO = deep*0.14+vec3(0.012,0.010,0.012);
	EMISSION = mix(deep,mix(tint,vec3(1.0),0.12),facing*cell)*(0.10+0.78*facing*facing*(0.30+0.70*cell))*beat;
	EMISSION += tint*pow(1.0-facing,4.0)*0.22;
	ROUGHNESS = 0.18;
	SPECULAR = 0.6;
}
