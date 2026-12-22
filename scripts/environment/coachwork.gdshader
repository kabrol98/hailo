shader_type spatial;

// All enamels, rubber, glass and lamps share a pass. The UV pairs store
// sRGB and finish. Negative red selects the individual vehicle's paint,
// negative roughness is the intensity of an illuminated lens.
uniform sampler2D grit : filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 pos;
varying vec3 face;
varying vec3 base;
varying float finish;
varying vec3 local;
void vertex() {
	pos = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
	face = MODEL_NORMAL_MATRIX * NORMAL;
	base = pow(UV.x < 0.0 ? COLOR.rgb : vec3(UV,UV2.x), vec3(2.2));
	finish = UV2.y;
	local = VERTEX;
}

void fragment() {
	vec3 n = normalize(face);
	vec3 t = abs(n.y) > 0.95 ? vec3(1,0,0) : normalize(cross(vec3(0,1,0),n));
	vec3 b = cross(t,n);
	vec2 p = vec2(dot(pos,t), dot(pos,b));
	vec4 scab = texture(grit, p * 0.85);
	vec4 runs = texture(grit, p * vec2(0.33,0.094));
	float dust = smoothstep(0.29,0.74,runs.b + (scab.b - 0.5) * 0.48);
	float grime = (1.0 - smoothstep(0.04,0.77,pos.y)) * (0.26 + dust * 0.74);
	float arch = abs(length(vec2(abs(local.z)-1.35, local.y+0.3)) - 0.47);
	float splatter = max(grime,(1.0 - smoothstep(0.003,0.12,arch)) * 0.94);
	float chips = smoothstep(0.843,0.924,scab.b + scab.a * 0.23 + splatter * 0.16);
	if (finish > 0.82) chips = scab.a * 0.67;
	bool glass = finish > 0.0 && finish < 0.15;
	bool lamp = finish < 0.0;
	float wear = glass || lamp ? 0.0 : chips;
	vec3 coat = mix(base * (1.14 - dust * 0.189 + (scab.b-0.54) * 0.25),vec3(0.115,0.089,0.055),wear);
	if (glass) {
		float shade = smoothstep(0.35,0.91,local.y);
		coat = coat * (0.25 + shade * 1.17) + vec3(0.009,0.022,0.027) * dust * 0.36;
	}
	ALBEDO = mix(coat,vec3(0.071,0.052,0.038),grime * 0.67);
	ROUGHNESS = clamp((lamp ? 0.22 : finish) + grime * 0.28 + dust * 0.103,0.074,0.95);
	METALLIC = mix(glass ? 0.43 : (1.0 - smoothstep(0.16,0.63,finish)) * 0.54,0.1,grime);
	EMISSION = base * max(-finish,0.0);
	vec2 bump = (scab.rg - 0.5) * (0.053 + 0.18 * grime + wear * 0.56);
	NORMAL = mat3(VIEW_MATRIX) * normalize(n + t * bump.x + b * bump.y);
}
