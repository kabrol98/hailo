// Red stores contact with roots and stone. Green stores pressure along
// the path segments, in the same coordinates in both Jungle layouts.
uniform sampler2D silt : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D site_mask : filter_linear, repeat_disable;
uniform float site_width;
// Impact centre and the Kestrel's local +Z direction in world XZ.
uniform vec4 impact;

void ground_finish(vec3 world, vec3 geom, vec2 paint, vec2 layers, inout vec3 base, inout vec3 relief, inout float rough) {
	vec2 p = world.xz;
	vec2 f = vec2(texture(mask_tex, p * 0.087).r, texture(mask_tex, p * 0.18 + 0.52).r);
	vec2 site = texture(site_mask, (p + (f - 0.5) * 0.27) / site_width + 0.5).rg;
	vec4 s = texture(silt, p * 0.302 + f * 0.098);
	float margin = 1.0 - smoothstep(0.37, 0.84, paint.r);
	float edge = smoothstep(0.0, 0.44, paint.r + (f.y - 0.5) * 0.43) * margin;
	float pressure = smoothstep(0.15, 0.82, site.g + (s.b - 0.5) * 0.42 + (f.x - 0.5) * 0.48);
	float pocket = 0.6 - f.x + f.y * 0.37 + (s.b - 0.5) * 0.2 + pressure * 0.22;
	float puddle = smoothstep(0.43, 0.61, pocket) * smoothstep(0.97, 1.0, geom.y);
	float soil = max(layers.x, max(site.r, edge * 0.93)) * (1.0 - layers.y) * smoothstep(0.78, 0.94, geom.y);
	float grain = smoothstep(0.14, 0.95, s.b);
	vec3 dust = mix(vec3(0.054,0.033,0.023), vec3(0.327,0.227,0.153), grain);
	vec3 damp = mix(vec3(0.026,0.018,0.017), vec3(0.092,0.062,0.044), grain);
	vec3 earth = mix(dust, damp, clamp(puddle * 0.84 + pressure * 0.52 + edge * 0.26,0.0,1.0));
	float leaf = smoothstep(0.17, 0.57, s.a) * clamp(site.r + edge * 1.4 + 0.09 * soil,0.0,1.0);
	vec3 fallen = mix(vec3(0.04,0.021,0.01), vec3(0.42,0.18,0.038),grain);
	base *= mix(vec3(0.52,0.78,0.86), vec3(1.13,1.04,0.91), smoothstep(0.21,0.77,f.x));
	base = mix(base, earth, soil * 0.62);
	base = mix(base, fallen, leaf * 0.93);
	base *= (1.0 - site.r * 0.67) * (1.0 - 0.26 * soil * pressure);
	float polished = puddle * (0.64 + 0.36 * pressure);
	relief.xy = relief.xy * (1.0 - soil * (0.26 + pressure * 0.31)) + (s.rg * 2.0 - 1.0) * (soil * 0.73 + leaf * 0.47);
	relief.xy *= 1.0 - polished * soil * 0.78;
	rough = mix(rough, 0.81 - polished * 0.62 + (s.b - 0.5) * 0.11, soil);
	// Litter under trees interrupts the long highlight on backlit grass.
	rough = mix(rough, 0.92, 0.93 * site.r * (1.0 - layers.y) * margin);
	// The cockpit dug into loam. The tail slid across the grass, leaving
	// two lighter scuffs separated by the belly of the cargo compartment.
	vec2 rel = p - impact.xy;
	vec2 scar = vec2(dot(rel,vec2(impact.w,-impact.z)),dot(rel,impact.zw));
	vec2 ditch = (scar + vec2(0.39,1.68)) * vec2(0.163,0.081);
	float fringe = (f.x-0.5)*0.56 + (s.b-0.5)*0.24;
	float charred = 1.0 - smoothstep(0.324,1.41,dot(ditch,ditch)+fringe);
	float gouge = abs(abs(scar.x)-1.983 + (f.y-0.5)*0.291);
	float drag = (1.0-smoothstep(0.13,0.643,gouge))*(1.0-smoothstep(0.71,5.83,abs(scar.y-7.74)));
	vec3 carbon = mix(vec3(0.013,0.011,0.009),vec3(0.074,0.048,0.034),grain);
	base = mix(base, carbon, charred*0.871);
	base = mix(base, earth*0.609, drag*0.878);
	relief.xy += (s.rg - 0.5)*(0.76*charred + 0.46*drag);
	rough = mix(rough, 0.728+0.119*grain, charred);
	rough = mix(rough, 0.27, drag*0.81);
}
