// The plate rows flow towards the bow. The exposed seam and the rough
// cuticle sit at different frequencies, both fixed to the wreck.
uniform sampler2D armor : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D cuticle : filter_linear_mipmap_anisotropic, repeat_enable;

vec2 plate_axis(vec2 p) {
	vec2 wave = vec2(sin(p.y*0.191+p.x*0.076),cos(p.x*0.183-p.y*0.121));
	vec2 warp = vec2(texture(mask_tex,p*0.031).r, texture(mask_tex,p*0.054+0.271).r)-0.5;
	return p + wave * vec2(1.063,1.184) + warp * 0.643 + vec2(0.0,length(vec2(p.x,4.53)) * 0.231);
}

vec2 plate_uv(vec2 axis) {
	return axis * vec2(0.139,0.083);
}

void ground_finish(vec3 world, vec3 geom, vec2 paint, vec2 layers, inout vec3 base, inout vec3 relief, inout float rough) {
	vec2 p = world.xz;
	vec2 axis = plate_axis(p);
	vec4 shield = texture(armor,plate_uv(axis));
	vec4 fine = texture(cuticle,axis * 0.614);
	vec4 accretion = texture(cuticle,axis.yx*vec2(0.021,0.055));
	float joint = smoothstep(0.092,0.89,shield.a);
	float pool = clamp(max(layers.y,paint.y),0.0,1.0);
	float traffic = clamp(paint.x * 0.818 + layers.x * 0.182,0.0,1.0);
	float dust = smoothstep(0.213,0.84,traffic+0.29*(fine.b-0.5)+0.29*(accretion.b-0.5));
	float wall = 1.0 - smoothstep(0.828,0.965,geom.y);
	float cell = smoothstep(0.228,0.776,shield.b + (fine.b-0.5)*0.34);
	float shell = (1.0 - 0.854*dust) * (1.0-pool);
	float patina = smoothstep(0.29,0.684,accretion.b+0.24*(accretion.a-0.5));
	vec3 rim = mix(vec3(0.138,0.083,0.168),vec3(0.141,0.187,0.236),patina);
	vec3 bone = mix(vec3(0.019,0.011,0.027),rim,cell);
	bone *= (0.739+fine.b*0.594) * (1.0-joint*0.756);
	vec3 crust = mix(base*vec3(0.918,0.871,0.911),bone,0.843*shell);
	crust = mix(crust,vec3(0.143,0.107,0.096)*(0.53+0.89*fine.b),0.42*dust);
	crust = mix(crust,vec3(0.079,0.01,0.066)*(0.631+fine.b*0.662),pool*0.692);
	base = mix(crust,base,wall);
	float wet = max(joint, smoothstep(0.531,0.714,accretion.b + fine.a*0.19));
	float polish = mix(0.493+(fine.b-0.47)*0.259,0.146,wet);
	polish = mix(mix(polish,0.787,dust),0.113,pool);
	rough = mix(polish,rough,wall);
	vec2 slope = (shield.rg-0.5)*vec2(1.184,0.946)*shell + (fine.rg-0.5)*(0.484-0.226*wet);
	slope += relief.xy*(0.221+0.421*dust+0.121*pool);
	relief.xy = mix(slope,relief.xy,wall);
}
