shader_type spatial;
render_mode depth_draw_never, shadows_disabled;
// The acid a glob leaves, the same stuff as the Hulk's pools
// (environment/acid.gdshader). It bursts outward on landing, lies there with
// its rim on the burn radius, and at the end breaks up from the middle while
// the rim stays to show what still burns.
instance uniform vec4 state; // x: seconds since it landed, y: seconds left, z: seed, w: burn radius
uniform sampler2D froth : repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec3 tint = vec3(0.266, 1.0, 0.013);
varying vec2 pos;
#include "res://scripts/thorn/film.gdshaderinc"

void vertex() {
	pos = VERTEX.xz;
	VERTEX = pulled(VERTEX+MODEL_MATRIX[3].xyz,CAMERA_POSITION_WORLD)-MODEL_MATRIX[3].xyz;
}

void fragment() {
	float d = length(pos);
	float a = atan(pos.y,pos.x);
	float radius = state.w;
	vec2 away = vec2(state.z*7.0,state.z*13.0);
	float fingers = 0.5*sin(a*5.0+state.z*31.0)+0.3*sin(a*8.0-state.z*17.0)+0.2*sin(a*13.0+state.z*9.0);
	float burst = 1.0-pow(1.0-clamp(state.x/0.36,0.0,1.0),3.0);
	vec4 ragged = texture(froth,pos*0.19+away);
	// a round splat to begin with, whose edge runs ahead in lobes as it thins
	float reach = radius*burst*(1.0+0.55*fingers*burst*(1.0-burst))+(0.07*fingers+0.34*(ragged.b-0.5))*(0.25+0.75*burst);
	float boundary = reach-d;
	if (boundary < 0.0) { discard; }
	vec2 drift = vec2(-0.018,0.023)*TIME;
	vec2 p = pos*0.215+away;
	// still rushing outward just after it lands
	p -= normalize(pos+1e-4)*0.10*(1.0-burst);
	vec4 one = texture(froth,p+drift);
	vec4 two = texture(froth,mat2(vec2(1.112,1.92),vec2(-1.92,1.112))*p-drift*0.74+(one.rg-0.5)*0.029);
	vec4 micro = texture(froth,p*4.7+drift*1.21);
	float dry = 1.0-smoothstep(0.0,1.5,state.y);
	float depth = smoothstep(0.0,0.75,boundary)*(1.0-0.75*dry);
	float curl = clamp((one.b*0.65+two.b*0.44)+(one.a-0.4)*0.121,0.0,1.0);
	float cell = smoothstep(0.257,0.631,curl);
	float spume = smoothstep(0.216,0.52,two.a+micro.a*0.39);
	// the froth gathers in rafts and along the edge. Between them it lies clear,
	// dark and deep
	vec4 broad = texture(froth,pos*0.083-drift*0.6+away.yx);
	float raft = smoothstep(0.34,0.58,broad.b*0.7+broad.a*0.35+0.10*one.b+0.30*(1.0-smoothstep(0.15,0.9,boundary)));
	cell *= mix(0.10,1.0,raft);
	spume *= mix(0.04,1.0,raft);
	float rim = 1.0-smoothstep(0.05,0.20+0.34*cell+spume*0.15,boundary);
	float lip = smoothstep(0.0,0.05,boundary)*(1.0-smoothstep(0.08,0.19,boundary));
	float scum = max(rim,(1.0-depth)*spume*0.6);
	vec2 slope = (one.rg-0.5)*0.361+(two.rg-0.5)*0.211+(micro.rg-0.5)*0.166;
	slope += normalize(pos+1e-4)*(1.0-smoothstep(0.0,0.22,boundary))*0.55;
	NORMAL = normalize(mix(NORMAL,mat3(VIEW_MATRIX)*normalize(vec3(slope.x,1.0,slope.y)),0.45+0.5*depth));
	float fres = pow(1.0-clamp(dot(NORMAL,VIEW),0.0,1.0),3.0);
	ALBEDO = mix(vec3(0.030,0.085,0.004),vec3(0.110,0.190,0.014),cell*cell)+vec3(0.115,0.225,0.030)*scum;
	EMISSION = tint*(0.045+0.110*two.b*two.b+0.17*cell*cell+0.17*spume+0.02*fres+scum*(0.12+spume*0.30)+lip*0.50);
	EMISSION += tint*(0.10+0.75*cell*cell+0.5*spume)*exp(-state.x*8.0);
	// under open sky a mirror of it would be a puddle of water: the acid keeps its
	// own colour, and only the crests catch the light
	ROUGHNESS = 0.13+0.16*raft+scum*0.2;
	SPECULAR = 0.20;
	// it dries from the middle: holes open where the froth is thin
	float left = smoothstep(dry*0.95-0.16,dry*0.95+0.04,curl*0.9+0.25*smoothstep(0.0,radius,d));
	float body = mix(0.93,0.70,1.0-depth)*mix(1.0,left,smoothstep(0.0,0.1,dry));
	float held = max(body,max(rim*0.72,lip*0.92));
	ALPHA = held*smoothstep(0.0,0.05,boundary)*smoothstep(0.0,0.22,state.y);
}
