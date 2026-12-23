shader_type spatial;
uniform sampler2D freckles : filter_linear_mipmap, repeat_enable;
varying vec3 wp;
varying vec3 face;
varying float along;
void vertex() {
	float radius = length(MODEL_MATRIX[0].xyz);
	float height = length(MODEL_MATRIX[1].xyz);
	float cap = min(radius, height * 0.41);
	along = sign(VERTEX.y) * (height * 0.5 - cap * (2.0 - abs(UV.y)));
	VERTEX.y = along / height;
	wp = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
	vec3 size = vec3(radius,height,radius);
	face = normalize(mat3(MODEL_MATRIX) * (NORMAL / size));
}
void fragment() {
	vec4 dots = texture(freckles, (wp.xz + vec2(-0.3,0.7) * wp.y) * 0.58);
	float rib = cos(UV.x * TAU);
	// Offset adjacent ranks and vary the spacing toward the young tip.
	vec2 q = vec2(UV.x, along * 10.81 + 0.34 * sin(UV.x * PI + 0.82) + 0.17 * sin(along * 7.1));
	float width = 0.5 * length(fwidth(q));
	vec2 local = (fract(q + 0.5) - 0.5) * vec2(1.8,1.0);
	local += (dots.rg - 0.5) * 0.09;
	float zone = length(local);
	float bud = 1.0 - smoothstep(0.027,0.091 + width,zone);
	float tuft = min(abs(local.y + local.x * 1.45),abs(local.y - local.x * 0.97));
	tuft = (1.0 - smoothstep(0.0,0.015 + width,tuft)) * (1.0 - smoothstep(0.1,0.32,zone));
	bud = max(tuft * 0.66, bud) * (1.0 - smoothstep(0.037, 0.28, width));
	float top = smoothstep(0.17, 1.92, UV.y);
	vec3 skin = mix(vec3(0.023,0.059,0.019), vec3(0.24,0.31,0.092), top * 0.37 + rib * 0.19 + 0.13 + dots.b * 0.29 + 0.091 * sin(wp.z + 3.51 * wp.y));
	ALBEDO = mix(skin * (0.56 + dots.b * 0.67), vec3(0.78,0.469,0.193), bud);
	NORMAL = mat3(VIEW_MATRIX) * normalize(face + vec3(dots.r - 0.5, dots.g - 0.5, 0.0) * 0.28);
	ROUGHNESS = 0.54 + 0.21 * dots.a;
}
