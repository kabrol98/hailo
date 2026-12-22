shader_type spatial;
uniform sampler2D cuticle : repeat_enable, filter_linear_mipmap_anisotropic;

varying float phase;

void vertex() {
	phase = dot(MODEL_MATRIX[3].xyz, vec3(0.512, 0.056, 0.128));
}

void fragment() {
	vec4 fine = texture(cuticle, UV);
	vec4 strata = texture(cuticle, UV * vec2(1.0, 0.322) + vec2(0.347,0.19));
	float film = smoothstep(0.235,0.712,strata.b + (fine.a-0.5)*0.271);
	float fresnel = pow(1.0 - clamp(dot(NORMAL,VIEW),0.0,1.0),2.3);
	float exposed = COLOR.g;
	float beating = 0.5 + 0.5*sin(TIME*1.72 + phase + UV.y*3.15);
	float depth = 0.5 + 0.5*cos(UV.y*23.66 + film*5.3 + sin(UV.x*25.133+phase));
	float pigment = 0.617 + fine.b*0.796;
	vec3 shell = mix(vec3(0.026,0.009,0.032), vec3(0.164,0.063,0.097),film);
	shell = mix(shell, vec3(0.339,0.234,0.191), COLOR.a*(0.57+0.496*strata.b));
	shell += vec3(0.042,0.117,0.218)*fresnel*(0.47+film*0.5);
	vec3 sac = mix(vec3(0.096,0.018,0.082),vec3(0.457,0.083,0.186),0.73*depth+0.22*film);
	ALBEDO = mix(shell,sac,exposed)*pigment*COLOR.r;
	METALLIC = (1.0-exposed)*0.413;
	ROUGHNESS = clamp(mix(0.367,0.224,exposed) + 0.245*(fine.a-0.53) + (0.45-film)*0.136,0.153,0.626);
	vec2 slope = (fine.rg-0.5)*1.153+(strata.rg-0.5)*0.449;
	NORMAL_MAP = vec3(0.5+slope*0.5,1.0);
	NORMAL_MAP_DEPTH = 0.936-exposed*0.418;
	vec3 light = mix(vec3(0.86,0.025,0.527),vec3(1.0,0.294,0.515),depth*exposed);
	EMISSION = light * COLOR.b * (0.438 + 0.362*beating + depth*0.352) * pigment + vec3(0.033,0.017,0.071)*COLOR.a*COLOR.r;
}
