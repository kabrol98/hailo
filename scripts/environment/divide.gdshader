shader_type spatial;
// Tilted rock beds visible between hanging snowfields on the far divide.
// Ridged noise cuts branching gullies downhill from the cornice.
uniform sampler2D detail : filter_linear_mipmap, repeat_enable;
uniform float scale_m;
varying vec3 p;
varying vec3 wn;
void vertex() {
	p = VERTEX * scale_m;
	wn = NORMAL;
}
void fragment() {
	vec3 n = normalize(wn);
	vec2 along = vec2(p.x * 0.83 - p.z * 0.55,p.z * 0.83 + p.x * 0.55);
	float fold = p.y - 0.19 * along.y + 0.41 * along.x;
	vec2 q = along + p.y * vec2(0.21,-0.37);
	float roll = texture(detail,q * 0.0014).r;
	float ridge = texture(detail,q * 0.0047 + roll * 0.069).r;
	float gully = abs(ridge - 0.48);
	vec2 scale = vec2(0.0069,0.0026);
	float rock = mix(texture(detail,vec2(p.x,fold) * scale).r,
		texture(detail,vec2(p.z,fold) * scale).r,smoothstep(0.21,0.75,abs(n.x)));
	float dip = texture(detail,vec2(along.x * 0.0043,fold * 0.023)).r;
	float cut = smoothstep(0.031,0.311,gully - 0.09 * rock);
	float line = COLOR.r + n.y * 0.51 + 0.21 * (roll - 0.5) + 0.26 * (rock - 0.5) - cut * 0.29;
	float snow = smoothstep(0.475,0.823,line + (dip - 0.5) * 0.14);
	vec3 wall = mix(vec3(0.038,0.057,0.095),vec3(0.217,0.259,0.302),rock);
	vec3 cap = mix(vec3(0.42,0.555,0.71),vec3(0.968,0.987,1.0),0.36 + 0.58 * ridge);
	ALBEDO = mix(wall,cap,snow) * (0.71 + 0.36 * roll + 0.28 * dip - cut * 0.18);
	ROUGHNESS = 0.91;
}
