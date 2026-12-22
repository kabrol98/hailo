shader_type spatial;
// Backlit relief print. UV up is north (-Z) as on the real ground grid.
uniform sampler2D elevation : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D paths : filter_linear_mipmap_anisotropic, repeat_disable;
uniform float span;
uniform float interval;

float isoline(float t) {
	float aa = max(fwidth(t),0.003);
	return (1.0 - smoothstep(0.0, aa, abs(fract(t+0.5)-0.5))) * (1.0 - smoothstep(0.17,0.49,aa));
}

void fragment() {
	vec2 metres = (UV-0.5) * vec2(0.461,1.0) * span;
	vec2 atlas = 0.5 + metres / vec2(textureSize(elevation, 0));
	float h = texture(elevation, atlas).r;
	float road = smoothstep(0.49, 0.76, texture(paths,atlas).r);
	vec2 grid = metres / (span / 14.0);
	float grade = texture(elevation, atlas + vec2(-0.012,-0.008)).r - h;
	vec3 ink = mix(vec3(0.013,0.065,0.074), vec3(0.19,0.44,0.34), smoothstep(-0.5, 1.6, h/interval*0.31));
	ink *= 1.0 + clamp(grade * 0.87,-0.57,0.58);
	float line = isoline(h/interval);
	ink += vec3(0.31,0.48,0.35) * line*smoothstep(0.02, 0.13, h);
	ink = mix(ink, vec3(0.04,0.395,0.616), 1.0-smoothstep(-0.47,-0.22,h));
	ink = mix(ink, vec3(1.0,0.69,0.28), road*0.71);
	ink += vec3(0.18,0.23,0.18)*max(isoline(grid.x),isoline(grid.y));
	vec2 base = abs(metres - vec2(0,-2.0)) - vec2(8.0,6.0);
	float dist = max(base.x,base.y);
	ink = mix(ink, vec3(1.0,0.27,0.048), 1.0 - smoothstep(0.42,1.44,abs(dist)));
	ALBEDO = ink * 0.31;
	EMISSION = ink * 0.82;
	ROUGHNESS = 0.24;
	SPECULAR = 0.33;
}
