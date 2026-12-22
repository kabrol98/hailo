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
	// On the sides, the armour plates turn up the torn hull. Use two
	// vertical projections and gradients from the undisturbed world
	// position to avoid stretching at corners and at the foot of a slope.
	vec3 dx = dFdx(world);
	vec3 dy = dFdy(world);
	if (wall>0.001) {
		// Bow the large plates around the broken sections of the hull.
		// Their scales change slowly while small ribs grow down each side.
		vec2 freq = vec2(0.041,-0.026);
		vec3 bend = vec3(axis.x,world.y,axis.y);
		bend += vec3(1.79,2.67,1.53) * sin(world.yzy*vec3(0.21,0.084,0.19)
			+ world.xxz*vec3(0.12,0.112,0.141));
		vec4 along = textureGrad(armor,bend.xy*freq,dx.xy*freq,dy.xy*freq);
		vec4 across = textureGrad(armor,bend.zy*freq,dx.zy*freq,dy.zy*freq);
		float side = smoothstep(0.216,0.737,abs(geom.x));
		vec4 casing = mix(along,across,side);
		vec2 scale = vec2(0.248,0.114);
		vec4 grit = mix(textureGrad(cuticle,bend.xy*scale,dx.xy*scale,dy.xy*scale),
			textureGrad(cuticle,bend.zy*scale,dx.zy*scale,dy.zy*scale),side);
		float rind = smoothstep(0.281,0.694,accretion.b+0.39*(grit.a-0.41));
		float growth = smoothstep(0.208,0.719,casing.b+0.29*(rind-0.5)+0.37*(grit.b-0.5));
		float pits = smoothstep(0.062,0.618,casing.a);
		vec3 slate = mix(vec3(0.024,0.014,0.029),mix(rim,vec3(0.139,0.076,0.086),rind),growth);
		base = mix(base*0.514,slate,0.759)*(1.0-pits*(0.34+0.47*rind))*(0.68+0.624*grit.b);
		rough = mix(0.554,0.27,pits+growth*0.251);
		relief.xy = relief.xy*0.294 + vec2(1.0-side,side)*((casing.r-0.5)*0.65+(grit.r-0.5)*0.388);
	}
	base = mix(crust,base,wall);
	float wet = max(joint, smoothstep(0.531,0.714,accretion.b + fine.a*0.19));
	float polish = mix(0.493+(fine.b-0.47)*0.259,0.146,wet);
	polish = mix(mix(polish,0.787,dust),0.113,pool);
	rough = mix(polish,rough,wall);
	vec2 slope = (shield.rg-0.5)*vec2(1.184,0.946)*shell + (fine.rg-0.5)*(0.484-0.226*wet);
	slope += relief.xy*(0.221+0.421*dust+0.121*pool);
	relief.xy = mix(slope,relief.xy,wall);
}

// Pink brood pools and green acid share a viscous flow. Keep the two
// signals separate even at night and use the map's original pool mask.
uniform sampler2D froth : filter_linear_mipmap_anisotropic, repeat_enable;

vec3 pool_light(vec2 p, float fill, float shimmer, vec3 tint, inout float rough, inout vec3 n, mat3 view) {
	vec2 dx = dFdx(p);
	vec2 dy = dFdy(p);
	if (fill <= 0.001) {
		return vec3(0.0);
	}
	vec2 flow = vec2(0.017,0.011) * TIME;
	vec4 swell = textureGrad(froth,p*0.134 + flow,dx*0.134,dy*0.134);
	vec4 spray = textureGrad(froth,p*0.377 - flow*0.86 + (swell.rg-0.5)*0.143,dx*0.377,dy*0.377);
	float lens = max(swell.a,spray.a);
	float frosted = smoothstep(0.289,0.643,swell.b*0.61+spray.b*0.43);
	float lip = 4.0*fill*(1.0-fill);
	vec2 slope = (swell.rg-0.5)*0.371 + (spray.rg-0.5)*0.141;
	n = normalize(mix(n,view*normalize(vec3(slope.x,1.0,slope.y)),fill*0.96));
	rough = mix(rough,0.086+0.185*lens,fill);
	vec3 spark = vec3(0.81,0.244,0.368) * lens * (0.34+0.612*lip);
	return (tint*(0.197+0.769*frosted+lip*0.536)+spark)*fill*shimmer;
}
