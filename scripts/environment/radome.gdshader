shader_type spatial;
uniform sampler2D powder : filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 local;
void vertex() {
	local = VERTEX;
}
void fragment() {
	// Barycentrics belong to each triangular panel, so joints stay
	// continuous at the top and bottom and across the back of the sphere.
	vec3 bary = vec3(UV,1.0-UV.x-UV.y);
	float dist = min(bary.x,min(bary.y,bary.z));
	float corner = 1.0 - max(bary.x,max(bary.y,bary.z));
	vec3 footprint = fwidth(bary);
	float px = max(0.001,max(footprint.x,max(footprint.y,footprint.z)));
	float line = (1.0 - smoothstep(0.001,0.011 + px * 0.53,dist)) * (1.0 - smoothstep(0.022,0.14,px));
	float lip = (1.0 - smoothstep(0.0,0.01 + px * 0.46,abs(dist - 0.024))) * (1.0 - smoothstep(0.01,0.094,px));
	float hub = (1.0 - smoothstep(0.059,0.07 + px * 0.5,corner)) * (1.0 - smoothstep(0.034,0.176,px));
	float screw = 1.0 - smoothstep(0.0,0.031 + px * 0.43,corner);
	float seal = 1.0 - smoothstep(0.013,0.031,local.y);
	vec3 n = normalize(local);
	vec4 drift = texture(powder,local.xz * 0.81);
	vec4 stain = mix(texture(powder,local.xy * vec2(1.7,0.39)),texture(powder,local.zy * vec2(1.7,0.39)),n.x*n.x);
	float frost = smoothstep(0.54,0.87,n.y + (drift.b - 0.5) * 0.44);
	float chalk = COLOR.r * (0.813 + 0.287 * stain.b + 0.123 * drift.b);
	vec3 shell = vec3(0.817,0.856,0.873) * chalk;
	shell *= (1.0 - 0.75 * line + 0.19 * lip);
	shell = mix(shell,vec3(0.56,0.587,0.594) * (1.0 - 0.84 * screw),hub);
	shell = mix(shell,vec3(0.076,0.089,0.111),seal);
	ALBEDO = mix(shell,vec3(0.83,0.925,0.964) * (0.74 + drift.b * 0.5),frost);
	ROUGHNESS = mix(0.337 + stain.a * 0.25 - 0.094 * hub,0.83,frost);
	METALLIC = max(hub,seal) * (1.0 - frost) * 0.77;
}
