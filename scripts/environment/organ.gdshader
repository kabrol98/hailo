shader_type spatial;
// The pylon drives energy per hit. The chamber beats on its own, leaving
// a dark edge around the bright chambers even under the reactor light.
uniform sampler2D lenses : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D cuticle : repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec3 glow : source_color;
uniform float energy;
uniform bool pylon;
uniform float pulse_speed = 2.2;
varying vec3 pos;

void vertex() {
	float beat = pow(0.5+0.5*sin(TIME*pulse_speed),3.0);
	if (!pylon) {
		VERTEX *= 1.0-0.024*beat*COLOR.g;
	}
	pos = normalize(VERTEX);
}

void fragment() {
	vec3 dir = normalize(pos);
	vec3 weights = pow(abs(dir),vec3(4.0));
	weights /= dot(weights,vec3(1.0));
	vec2 slide = vec2(0.014,0.027)*TIME;
	vec2 drift = vec2(0.097*sin(dir.z*5.0+TIME*0.816),0.046*sin(dir.x*6.0-TIME*0.726));
	vec4 liquid = texture(lenses,dir.yz*0.53+slide+drift)*weights.x;
	liquid += texture(lenses,dir.xz*0.53-slide+drift)*weights.y;
	liquid += texture(lenses,dir.xy*0.53+slide-drift)*weights.z;
	vec4 rind = texture(cuticle,UV*vec2(3.0,2.0));
	float beat = pow(0.5+0.5*sin(TIME*pulse_speed),3.0);
	float edge = 1.0-clamp(dot(NORMAL,VIEW),0.0,1.0);
	float lobe = smoothstep(0.174,0.712,liquid.b+liquid.a*0.28);
	float plasma = 0.5+0.5*sin(10.0*dir.x+5.0*dir.y+2.75*sin(dir.y*4.0+dir.z*5.0-TIME)+TIME*(pulse_speed-1.0)+2.68*lobe);
	float exposed = pylon ? 1.0 : COLOR.g;
	float vein = pylon ? 0.0 : COLOR.b;
	vec3 shell = mix(vec3(0.019,0.006,0.023),vec3(0.147,0.064,0.136),rind.b);
	ALBEDO = mix(shell,vec3(0.194,0.011,0.049)*lobe,exposed);
	ROUGHNESS = mix(0.337,0.192,exposed)+(rind.a-0.31)*0.113;
	METALLIC = 0.466-0.298*exposed;
	NORMAL_MAP = vec3(0.5 + mix(rind.rg-0.5,liquid.rg-0.5,exposed)*0.382,1.0);
	vec3 heat = mix(glow*vec3(0.823,0.55,0.43),vec3(1.0,0.264,0.569),plasma*lobe);
	float cycle = pylon ? 1.0 : 0.808+beat*0.719;
	float emission = (0.095+0.327*plasma+0.329*lobe+0.132*liquid.a)*(1.0-0.71*edge*edge);
	EMISSION = heat*energy*cycle*(exposed*emission+vein*0.37);
	EMISSION += glow*(0.11+0.38*edge)*exposed+vec3(0.051,0.013,0.092)*edge;
}
