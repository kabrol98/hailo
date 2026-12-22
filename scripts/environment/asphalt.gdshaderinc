uniform sampler2D binder : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D cracks : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D road_mask : filter_linear, repeat_disable;
uniform float city_width;
uniform float block;
uniform float gutter;

void ground_finish(vec3 world, vec3 geom, vec2 paint, vec2 layers, inout vec3 base, inout vec3 relief, inout float rough) {
	vec2 p = world.xz;
	vec2 wear = vec2(texture(mask_tex,p * 0.021).r, texture(mask_tex,p * 0.058 + 0.13).r) - 0.5;
	vec4 stone = texture(binder,p * 0.556);
	vec4 fissure = texture(cracks,p * 0.162 + wear * 0.069);
	vec4 wash = texture(cracks,vec2(p.x + p.y,p.y - p.x) * 0.027);
	// Red is soot, green is a fresh seam, blue an actual road. Don't
	// extend road drainage up the garage ramps or into the park.
	vec3 map = texture(road_mask,(p + wear * 0.089 + (stone.rg - 0.5) * 0.047) / city_width + 0.5).rgb;
	vec2 lane = abs(mod(p,block) - 0.5 * block);
	float across = min(lane.x,lane.y);
	float street = map.b * (1.0 - smoothstep(0.07,0.57,abs(world.y)));
	float edge = 1.0 - smoothstep(0.0,1.38,abs(across-gutter));
	float wheel = abs(abs(across - 2.26) - 0.778);
	float wheelway = (1.0 - smoothstep(0.031,0.447,wheel + wear.y * 0.28)) * street;
	float lip = (1.0 - smoothstep(0.0,0.32,abs(map.g - 0.5))) * street;
	float patch = smoothstep(0.34,0.65,map.g + 0.28 * (stone.b-0.5)) * street;
	float sand = smoothstep(0.12,0.88,paint.x);
	float lawn = smoothstep(0.016,0.76,paint.y);
	float paved = (1.0 - max(lawn,sand)) * smoothstep(0.74,0.96,geom.y);
	float chip = smoothstep(0.167,0.61,stone.a);
	float line = smoothstep(0.12,0.53,fissure.a) * (1.0 - patch);
	float age = clamp(0.57 + wear.x + (wash.b - 0.5) * 1.34,0.0,1.0);
	float pool = 0.497 * edge * street + wear.x * 0.61 + wear.y * 0.43 + (wash.b - 0.476) * 1.31;
	float wet = smoothstep(0.069,0.37,pool + (fissure.b - 0.5) * 0.34 - chip * 0.14);
	float tar = max(0.84 * patch,lip);
	vec3 grey = mix(vec3(0.046,0.058,0.065),vec3(0.129,0.137,0.126),age);
	vec3 top = mix(base,grey,0.68);
	top = mix(top,vec3(0.045,0.055,0.06),tar * 0.87);
	top *= 0.93 + (stone.b-0.39) * 1.19 + chip * 0.11 + (fissure.b - 0.48) * 0.68;
	top *= 1.0 - wheelway * 0.21;
	top = mix(top,vec3(0.009,0.011,0.013),max(lip * 0.53,line * 0.76));
	top *= mix(vec3(1.0),vec3(0.37,0.47,0.55),wet * 0.93);
	vec3 black = vec3(0.019,0.015,0.011) * (0.39 + stone.b * 1.33);
	float soot = smoothstep(0.017,0.97,map.r * (1.035 + wear.y * 0.54));
	base = mix(base,max(top,vec3(0.004)),paved);
	base = mix(base,black,soot * (1.0-lawn) * 0.93);
	float smoothness = max(wet,0.47 * wheelway) * (1.0 - soot * 0.81);
	vec2 bumps = (stone.rg-0.5) * (0.48 + chip * 0.23) + (fissure.rg-0.5) * (0.428 - 0.25 * patch);
	bumps += relief.xy * (0.42 - patch * 0.185);
	relief.xy = mix(relief.xy,bumps * (1.0 - wet * 0.88),paved);
	rough = mix(rough,mix(0.863 - chip * 0.217,0.101 + chip * 0.061,smoothness),paved);
}
