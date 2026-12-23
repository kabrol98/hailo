shader_type spatial;
uniform sampler2D dust : filter_linear_mipmap, repeat_enable;
varying vec3 wp;
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
}
void fragment() {
	vec2 uv = UV;
	vec2 cells = uv * vec2(16.0,6.0);
	vec2 grid = 0.5 - abs(fract(cells) - 0.5);
	vec2 aa = max(fwidth(cells),vec2(0.00001));
	vec2 fill = smoothstep(vec2(0.0),aa+0.025,grid);
	float cell = min(fill.x,fill.y) * smoothstep(0.06,0.14 + aa.x,grid.x + grid.y);
	float rim = min(min(uv.x,1.0-uv.x) * 3.2, min(uv.y,1.0-uv.y) * 1.2);
	float stain = smoothstep(0.42, 0.88, texture(dust,wp.xz * 0.41).b + (1.0-uv.y)*0.21);
	vec3 plate = mix(vec3(0.22,0.28,0.31),vec3(0.008,0.026,0.069),cell);
	plate = mix(vec3(0.16,0.177,0.17),plate,smoothstep(0.024,0.036,rim));
	ALBEDO = mix(plate, vec3(0.33,0.178,0.086),stain * 0.51);
	ROUGHNESS = 0.17 + 0.52 * stain;
	METALLIC = 0.43;
}
