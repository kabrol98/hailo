shader_type spatial;
uniform sampler2D cuticle : repeat_enable, filter_linear_mipmap_anisotropic;

uniform sampler2D lenses : repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec3 seam_color = vec3(0.86,0.025,0.527);
// By default one seam colour everywhere and the hide as painted.
#include "place.gdshaderinc"
uniform float hide_gain = 1.0;
uniform float hide_drain = 0.0;   // towards the grey of old bone
uniform vec2 pulse = vec2(1.72, 0.0);
varying float phase;
varying vec2 at;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	phase = dot(MODEL_MATRIX[3].xyz, vec3(0.512, 0.056, 0.128));
}

void fragment() {
	vec4 fine = texture(cuticle, UV);
	vec4 strata = texture(cuticle, UV * vec2(1.0, 0.322) + vec2(0.347,0.19));
	float film = smoothstep(0.235,0.712,strata.b + (fine.a-0.5)*0.271);
	float fresnel = pow(1.0 - clamp(dot(NORMAL,VIEW),0.0,1.0),2.3);
	float exposed = COLOR.g;
	float beating = 0.5 + 0.5*sin(TIME*pulse.x + pulse.y + phase + UV.y*3.15);
	vec4 cells = texture(lenses, UV*vec2(1.0,0.686)+vec2(phase*0.233,0.273));
	float depth = smoothstep(0.217,0.672,cells.b+0.18*cells.a);
	float ridge = 0.5+0.5*cos(64.124*UV.y+3.136*film+sin(UV.x*25.133));
	float glint = smoothstep(0.382,0.746,strata.b + 0.169*ridge);
	float wax = smoothstep(0.114,0.649,COLOR.a);
	float pigment = 0.617 + fine.b*0.796;
	vec3 shell = mix(vec3(0.026,0.009,0.032), vec3(0.164,0.063,0.097),film);
	shell = mix(shell, vec3(0.339,0.234,0.191), wax*(0.308+0.644*glint));
	shell += vec3(0.042,0.117,0.218)*fresnel*(0.47+film*0.5);
	vec3 sac = mix(vec3(0.096,0.018,0.082),vec3(0.457,0.083,0.186),0.869*depth+0.131*film);
	ALBEDO = mix(shell,sac,exposed)*pigment*COLOR.r*hide_gain;
	ALBEDO = mix(ALBEDO, dot(ALBEDO, vec3(0.3, 0.55, 0.15)) * vec3(1.06, 1.0, 0.92), hide_drain * (1.0 - 0.6 * exposed));
	METALLIC = (1.0-exposed)*(0.282+glint*0.196);
	ROUGHNESS = clamp(mix(0.367,0.224,exposed) + 0.245*(fine.a-0.53) + (0.45-film)*0.136,0.153,0.626);
	vec2 slope = (fine.rg-0.5)*1.153+(strata.rg-0.5)*0.449;
	slope = mix(slope+(cells.rg-0.5)*0.394,(cells.rg-0.5)*0.819 + slope*0.321,exposed);
	NORMAL_MAP = vec3(0.5+slope*0.5,1.0);
	NORMAL_MAP_DEPTH = 0.936-exposed*0.418;
	vec3 seam = seam_color;
	vec3 core = vec3(1.0,0.294,0.515);
	vec3 lit = vec3(0.883,0.438,0.231);
	if (place_count > 0) {
		seam = place_light(at, seam_color);
		core = seam * 1.3 + 0.08;
		lit = core * 0.8;
	}
	vec3 light = mix(seam,core,depth*exposed);
	EMISSION = light * COLOR.b * (0.264 + 0.223*beating + depth*0.844) * pigment + vec3(0.038,0.024,0.046)*wax*COLOR.r + lit*exposed*cells.a;
}
