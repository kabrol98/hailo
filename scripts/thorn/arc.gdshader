shader_type spatial;
render_mode unshaded, cull_front, blend_premul_alpha, depth_draw_never, shadows_disabled, fog_disabled;
// What the Arc Caster fires, the one bolt that nothing grew: a straight hard
// needle of light in a thin channel of blue air, with threads of current leaping
// along it. The threads run close to the axis, so where a ray passes the axis is
// also where it passes them, and nothing has to be marched.
instance uniform vec3 tint = vec3(0.073, 0.692, 1.0);
#include "res://scripts/thorn/bolt.gdshaderinc"

vec2 luck(vec3 p) {
	p = fract(p*vec3(0.1031,0.1130,0.0973));
	p += dot(p,p.yzx+33.33);
	return fract((p.xx+p.yz)*p.zy)*2.0-1.0;
}

// Where thread `i` is `z` head radii back: straight runs between sharp corners,
// all somewhere else thirty times a second.
vec2 thread(float z, float i, float turn) {
	float beat = floor(TIME*30.0+i*0.37+turn*7.0);
	float run = z*0.85+i*0.41+turn;
	vec2 at_z = mix(luck(vec3(floor(run),i+3.0,beat)),luck(vec3(floor(run)+1.0,i+3.0,beat)),fract(run));
	run *= 2.7;
	at_z += 0.45*mix(luck(vec3(floor(run),i+9.0,beat)),luck(vec3(floor(run)+1.0,i+9.0,beat)),fract(run));
	return at_z*(0.05+0.50*smoothstep(0.0,1.8,z)*(1.0-0.55*z/reach.x));
}

void fragment() {
	vec3 dir = normalize(at-eye);
	float turn = form.y*6.2832;
	float across = max(dot(dir.xy,dir.xy),1e-5);
	float mid = -dot(eye.xy,dir.xy)/across;
	vec2 clear = eye.xy+dir.xy*mid;
	float half_way = min(sqrt(max(0.30-dot(clear,clear),0.0)/across),4.0);
	float pixel = max(reach.y*0.8,0.030);
	// the channel of lit air, a thin cone from the nose back
	float z = clamp(eye.z+dir.z*mid,-0.25,reach.x);
	float gone = clamp(z/reach.x,0.0,1.0);
	float off = length(cross(vec3(0.0,0.0,z)-eye,dir));
	float wide = max(mix(0.40,0.05,sqrt(gone)),reach.y);
	float channel = exp(-off*off/(wide*wide))*(1.0-gone*gone);
	// threads of current: this ray passes them in front of the axis, at it and behind
	float lit = 0.0;
	float near_one = 0.0;
	for (int i = 0; i < 3; i++) {
		float close_by = 1e3;
		float sure = 1.0;
		for (int j = -1; j < 2; j++) {
			float zz = clamp(eye.z+dir.z*(mid+half_way*float(j)),0.0,reach.x);
			close_by = min(close_by,length(cross(vec3(thread(zz,float(i),turn),zz)-eye,dir)));
			if (across > 0.6) { break; }
		}
		// here and there one of them breaks off
		sure = smoothstep(-0.75,-0.45,luck(vec3(floor(z*1.4+turn),float(i),floor(TIME*30.0+turn*7.0))).x)*(1.0-gone*gone);
		lit += exp(-close_by*close_by/(pixel*pixel))*sure;
		near_one += exp(-close_by*close_by/(pixel*pixel*14.0+0.004))*sure;
	}
	// the needle: white hot, longer than it is wide
	float tip = clamp(eye.z+dir.z*mid,-0.35,1.9);
	float needle = length(cross(vec3(0.0,0.0,tip)-eye,dir));
	float core = max(mix(0.150,0.035,clamp((tip+0.1)/2.0,0.0,1.0)),reach.y*1.3);
	float beat = 0.88+0.12*sin(TIME*61.0+turn*5.0);
	float heart = exp(-needle*needle/(core*core))*beat;
	float glow = exp(-needle*needle/(core*core*7.0));
	vec3 deep = tint*mix(vec3(1.0),vec3(tint.r,tint.g,tint.b),0.8);
	vec3 white = mix(tint,vec3(1.0),0.55);
	ALBEDO = deep*channel*0.85+white*min(lit,1.4)*2.6+tint*near_one*0.42+tint*glow*2.0+white*heart*16.0;
	ALPHA = clamp(channel*0.55+min(lit,1.0)*0.75+0.35*near_one+glow*0.6+heart,0.0,1.0);
	// and the blue it throws into the air
	vec3 pass = at-dir*dot(at,dir);
	float bare = length(pass);
	float air = 0.42*exp(-1.1*max(bare-0.4,0.0))*(1.0-smoothstep(0.42*reach.z,0.92*reach.z,bare));
	ALBEDO += tint*air*mix(0.60,1.0,smoothstep(0.03,0.10,reach.y))*mix(0.6,1.0,haze)*(1.0-ALPHA);
	if (max(ALBEDO.b,ALPHA) < 0.002) { discard; }
	vec3 lies = channel+near_one > 0.05 ? eye+dir*mid : pass-dir*min(1.2,0.5*length(pass-eye));
	lies = mix(pass,lies,step(0.01,across));
	vec4 there = PROJECTION_MATRIX*VIEW_MATRIX*MODEL_MATRIX*vec4(lies*swell,1.0);
	DEPTH = there.z/there.w;
}
