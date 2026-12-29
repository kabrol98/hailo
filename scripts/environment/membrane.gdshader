shader_type spatial;
// The feed lines terminate at a single gland two metres below the lintel.
// Everything from here down retracts with the gate's existing tear animation.
uniform sampler2D cuticle : repeat_enable, filter_linear_mipmap_anisotropic;
uniform float socket;
uniform float pulse_speed = 1.91;
uniform vec3 living = vec3(0.873,0.014,0.289);
uniform vec3 node = vec3(1.0,0.096,0.591);
varying vec2 tissue;

float strands(vec2 q) {
	float span = sqrt(q.x*q.x+0.266);
	return (q.y + 0.562*span + 0.173*sin(q.y*1.33+q.x*0.376))/(1.0+0.078*span);
}

void vertex() {
	tissue = vec2(VERTEX.x,VERTEX.y-socket);
	float seam = abs(tissue.x + 0.274*sin(tissue.y*1.216));
	float rib = 0.5 + 0.5*cos(4.616*strands(tissue));
	float bow = 0.096*pow(rib,3.0) + 0.118*(1.0-smoothstep(0.11,0.616,abs(seam-0.438)));
	float centre = 1.0-smoothstep(0.0,1.224,length(tissue));
	VERTEX.z += sign(VERTEX.z)*(bow + centre*0.246);
}

void fragment() {
	float d = length(tissue);
	float line = strands(tissue);
	vec4 skin = texture(cuticle,vec2(line*0.209,tissue.x*0.178));
	vec4 fine = texture(cuticle,vec2(line*1.17,tissue.x*0.898)+0.037*(skin.rg-0.5));
	float seam = abs(tissue.x+0.274*sin(tissue.y*1.216)+(skin.b-0.46)*0.31);
	float clasp = 1.0-smoothstep(0.048,0.473,abs(seam-0.399));
	float join = 1.0-smoothstep(0.067,0.221,seam);
	float lock = 1.0-smoothstep(0.665,1.018,d);
	float gland = 1.0-smoothstep(0.266,0.522,d);
	float vein = 0.5+0.5*cos(4.616*line+0.643*(skin.b-0.46));
	float rib = smoothstep(0.702,1.0,vein);
	float thread = 0.5+0.5*cos(4.616*line*6.0 + 3.773*skin.b);
	float glow = smoothstep(0.876,1.0,thread)*smoothstep(0.292,0.642,skin.b);
	float pulse = 0.659+0.234*sin(TIME*pulse_speed-0.951*d);
	float spark = 1.0-smoothstep(0.032,0.118,abs(seam-0.24));
	float shade = 0.446 + 0.842*fine.b + 0.318*skin.b + 0.071*thread;
	vec3 bone = mix(vec3(0.025,0.002,0.019),vec3(0.173,0.024,0.084),vein);
	bone = mix(bone,vec3(0.061,0.029,0.102),rib*0.61+clasp*0.368);
	ALBEDO = bone*shade*(1.0-join*0.84);
	ROUGHNESS = clamp(0.263+(skin.a-0.41)*0.335+rib*0.077,0.111,0.641);
	METALLIC = 0.181*clasp+0.181*rib;
	vec3 face = normalize(cross(dFdx(VERTEX),dFdy(VERTEX)));
	NORMAL = normalize(NORMAL+(dot(face,NORMAL)>0.0 ? face : -face)*0.928);
	NORMAL_MAP = vec3(0.5+0.439*(skin.gr-0.5)+0.178*(fine.gr-0.5),1.0);
	float exposed = (0.047+0.17*(1.0-rib)+0.285*glow+0.386*spark)*shade;
	float shine = mix(exposed,0.026+0.207*clasp,smoothstep(0.1,0.918,join));
	EMISSION = living*shine*pulse + node*(0.398*lock+gland*1.98)*pulse;
}
