shader_type spatial;

uniform sampler2D grit : filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 point;
varying vec3 plane;

void vertex() {
	point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	plane = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	vec3 axis = abs(plane);
	vec3 across = axis.y > 0.7 ? vec3(1,0,0) : normalize(cross(vec3(0,1,0), plane));
	vec3 along = cross(across, plane);
	vec2 p = vec2(dot(point, across), dot(point, along));
	vec4 relief = texture(grit, p * 0.55);
	vec4 patina = texture(grit, p * vec2(0.163, 0.032));
	float wash = smoothstep(0.26, 0.66, patina.b + patina.a * 0.21 + (relief.b-0.5) * 0.41);
	float mud = (1.0 - smoothstep(0.0,0.6,point.y)) * (1.0 - wash * 0.91);
	float chips = smoothstep(0.74, 0.90, relief.b + relief.a * 0.26 + (0.41 - wash) * 0.14);
	float varnish = clamp(0.62 + wash * 0.47 + (relief.b - 0.47) * 0.63, 0.31, 1.4);
	vec3 paint = pow(COLOR.rgb, vec3(2.2));
	vec3 metal = mix(paint * varnish, vec3(0.22,0.18,0.135), chips);
	ALBEDO = mix(metal, vec3(0.079,0.048,0.028), mud * 0.71);
	METALLIC = (0.32 + chips * 0.6) * (1.0 - mud);
	ROUGHNESS = 0.27 + wash * 0.21 + mud * 0.24 + relief.b * 0.14;
	EMISSION = paint * (1.0 - COLOR.a) * 3.2;
	vec2 d = (relief.rg-0.5) * (0.17 + mud * 0.39 + chips * 0.64);
	NORMAL = mat3(VIEW_MATRIX) * normalize(plane + d.x * across + d.y * along);
}
