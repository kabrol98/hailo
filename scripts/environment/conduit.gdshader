shader_type spatial;
// Carry the pulse over cylinder joints in world space. Longitudinal
// reinforcing cords follow the local axis, including the hanging lengths.
uniform sampler2D skin : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float pulse_speed = 2.0;
uniform vec3 living = vec3(0.89,0.034,0.412);
varying vec3 pos;
void vertex() {
	pos = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
}
void fragment() {
	vec2 uv = vec2(UV.x, dot(pos,vec3(0.388,0.402,0.139)));
	vec4 pore = texture(skin,uv);
	float facet = 0.5 + 0.5*cos((UV.x+0.004*sin(uv.y*9.0))*37.69911);
	float strand = smoothstep(0.71,0.98,facet+0.12*(pore.a-0.44));
	float clarity = 1.0-smoothstep(0.016,0.091,fwidth(UV.x));
	float cord = mix(0.154,strand,clarity);
	float band = 0.5+0.5*sin(dot(pos,vec3(1.33,1.66,0.83))-TIME*pulse_speed);
	float heat = (0.256+pore.b*0.661)*(0.315+band);
	ALBEDO = mix(vec3(0.041,0.012,0.057),vec3(0.163,0.051,0.122),facet*pore.b);
	EMISSION = living*heat*(0.116+cord*0.756);
	METALLIC = 0.228;
	ROUGHNESS = 0.205+0.142*pore.a;
	NORMAL_MAP = vec3(0.5+(pore.rg-0.5)*0.533,1.0);
}
