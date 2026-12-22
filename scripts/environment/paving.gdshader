shader_type spatial;
// Concrete runs, bound stone at the curb and clay setts on the forecourt.
// Keep the regular paving coursed, but let moisture follow the entire slab.
uniform sampler2D base_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D binder : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D spall : filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool scanned;
uniform bool plaza;
uniform bool curb;
varying vec3 wp;
varying vec3 wn;
varying vec3 dimensions;
varying vec3 local;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
	wn = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	dimensions = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	local = dimensions * VERTEX;
}

float variation(vec2 c) {
	vec3 v = fract(c.xyx * vec3(0.1238,0.3328,0.0823));
	v += dot(v,v.zxy+35.47);
	return fract((v.x + v.y)*v.z);
}

void fragment() {
	vec2 p = wp.xz;
	vec2 gap = dimensions.xz * 0.5 - abs(local.xz);
	bool along = dimensions.x > dimensions.z;
	vec2 skew = (abs(wn.y) > 0.69) ? p : vec2(abs(wn.z) > 0.69 ? wp.x : wp.z,wp.y);
	vec4 salt = texture(spall,skew * (curb ? 0.227 : 0.093));
	vec4 mixin = texture(binder,skew * (curb ? 1.331 : 0.794));
	vec4 damp = texture(spall,skew * 0.0347);
	float groove = 0.0;
	float shade = 1.0;
	vec2 slope = vec2(0.0);
	float micro = 0.87;
	vec3 col;
	if (scanned) {
		vec2 uv = vec2(p.x,-p.y) * (plaza ? 0.5 : 0.547);
		vec3 orm = texture(orm_tex,uv).rgb;
		col = texture(base_tex,uv).rgb * mix(vec3(0.933,0.991,1.018),vec3(1.1,0.926,0.796),float(plaza));
		vec2 rg = texture(normal_tex,uv).rg * 2.0 - 1.0;
		slope = vec2(rg.x,rg.y) * 0.927;
		micro = orm.g;
		AO = orm.r;
	} else {
		vec2 coord;
		if (curb) {
			float distance_m = along ? wp.x : wp.z;
			coord = vec2(distance_m / 1.038,0.5);
		} else {
			coord = p / (plaza ? vec2(0.242,0.127) : vec2(0.832,0.587));
			coord.x += mod(floor(coord.y),2.0) * 0.5;
		}
		vec2 cell = fract(coord);
		vec2 margin = min(cell,1.0-cell);
		float joint = min(margin.x,margin.y);
		vec2 pixel = fwidth(p) / (plaza ? vec2(0.24,0.127) : vec2(0.86,0.586));
		float aa = min(0.16,0.41 * max(pixel.x,pixel.y));
		groove = (1.0 - smoothstep(0.0,(plaza ? 0.054 : 0.021)+aa,joint)) * (1.0-smoothstep(0.04,0.133,aa));
		shade = 0.749 + 0.361 * variation(floor(coord));
		col = (plaza ? vec3(0.319,0.172,0.095) : vec3(0.341,0.323,0.287)) * shade;
		col *= 1.0 - groove * 0.77;
		vec2 bevel = vec2(0.0);
		if (margin.x < margin.y) {
			bevel.x = sign(cell.x - 0.5);
		} else {
			bevel.y = sign(cell.y - 0.5);
		}
		slope = (curb && !along ? bevel.yx : bevel) * groove * 0.46;
	}
	float grit = clamp(mixin.b * 1.32,0.0,1.0);
	float chip = smoothstep(0.17,0.53,salt.a);
	float low = 1.0 - smoothstep(0.055,0.191,wp.y);
	float trim = curb ? 0.0 : 1.0 - smoothstep(0.2,0.537,min(gap.x,gap.y) + 0.27*(salt.b-0.472));
	float wash = (salt.b - 0.495) * 0.73 + (damp.b-0.47) * 2.65;
	float soak = smoothstep(0.031,0.25,0.129*trim + 0.18*low + wash + grit*0.044 - 0.046);
	float stain = max(0.38 * trim,0.51 * low);
	col *= max(0.251,0.70 + 0.419*grit + 0.93*(salt.b-0.45) + 0.34*wash - 0.38*chip);
	col = mix(col,vec3(0.056,0.061,0.044) * grit,stain);
	if (curb) {
		float chip_edge = smoothstep(0.38,0.68,grit) * (1.0 - smoothstep(0.001,0.031,min(gap.x,gap.y)));
		col *= 1.0 + 0.45 * chip_edge;
	}
	ALBEDO = col * mix(vec3(1.0),vec3(0.431,0.492,0.578),soak);
	ROUGHNESS = mix(micro,0.198 + 0.19 * grit,soak);
	vec2 relief = slope + 0.43 * (salt.rg - 0.5) + 0.228 * (mixin.rg - 0.5);
	NORMAL = mat3(VIEW_MATRIX) * normalize(wn + vec3(relief.x,0.0,relief.y) * (1.0 - soak * 0.583));
}
