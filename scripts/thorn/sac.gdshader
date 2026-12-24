shader_type spatial;
render_mode cull_front, blend_premul_alpha, depth_draw_never, shadows_disabled, fog_disabled;
// A living sac of liquid: a cluster of uneven bladders grown into each other,
// their walls showing through one another, dark where they meet, and one light
// deep inside with something curled in front of it. The mesh is only a loose hull,
// of which the far side is drawn so that the eye may be inside it. The sac is
// traced in its own radii, so it stays smooth at arm's length.
instance uniform vec3 tint = vec3(0.133, 1.0, 0.073);
// x: seed, y: how fast it tumbles, z: how brightly it glows
instance uniform vec3 form = vec3(0.0, 1.0, 1.0);
// xyz: the way up from what it has stuck to, in its own space, w: 1 once stuck
instance uniform vec4 rest;
// Where it was thrown from. It swells to its size over the first metre.
instance uniform vec3 origin;
uniform sampler2D cells : repeat_enable, filter_linear_mipmap;
uniform sampler2D vessels : repeat_enable, filter_linear_mipmap;
// 0: bladders in a tight skin. 1: a slack clot of acid, froth and all
uniform float slack = 0.0;
// 1: a single egg standing on its base
uniform float whole = 0.0;
// The sac never gets smaller on screen than this many pixels across.
uniform float least = 21.0;
// How much of its light shows in the air: a lot by day, little in the dark
uniform float haze = 1.0;

varying vec3 at;
varying flat vec3 eye;
varying flat float grain; // size of a pixel in radii of the sac
varying flat float swell;
varying flat float span;  // how far out the light in the air goes, in the same
varying flat mat3 turn;
// xyz: middle of a lobe, w: its radius
varying flat vec4 c0;
varying flat vec4 c1;
varying flat vec4 c2;
varying flat vec4 c3;
varying flat vec4 drawn;  // how far each is drawn out along its own axis (rounded())

mat3 tumbled(float a) {
	vec3 u = normalize(vec3(sin(form.x*17.0),0.62,cos(form.x*29.0)));
	float c = cos(a);
	float s = sin(a);
	vec3 v = u*(1.0-c);
	return mat3(vec3(c+u.x*v.x,u.y*v.x+u.z*s,u.z*v.x-u.y*s),
		vec3(u.x*v.y-u.z*s,c+u.y*v.y,u.z*v.y+u.x*s),
		vec3(u.x*v.z+u.y*s,u.y*v.z-u.x*s,c+u.z*v.z));
}

// Each is a good deal smaller than the last, and no two sacs share their sizes.
vec4 lobe(int i, float luck) {
	float k = float(i);
	float a = k*2.4+form.x*6.2832;
	float r = 0.60-0.105*k;
	if (slack < 0.5) { r = (0.55-0.082*k)*mix(0.80,1.14,luck); }
	vec3 c = vec3(cos(a),0.9-0.75*k+0.5*sin(form.x*31.0+k*2.0),sin(a));
	c = normalize(c)*(mix(0.88,0.86,slack)-r+0.02*k+0.05*slack);
	return vec4(c+(0.03+0.13*slack)*sin(TIME*vec3(5.3,6.1,4.7)*(1.0+0.21*k)+k*2.0+form.x*9.0),r+0.02*slack);
}

void vertex() {
	vec3 centre = MODEL_MATRIX[3].xyz;
	float unit = length(MODEL_MATRIX[0].xyz);
	float pixel = 2.0*distance(centre,CAMERA_POSITION_WORLD)/(abs(PROJECTION_MATRIX[1][1])*VIEWPORT_SIZE.y);
	swell = clamp(0.5*least*pixel/unit,1.0,2.4);
	swell *= mix(0.25,1.0,max(smoothstep(-0.1,1.2,distance(centre,origin)),max(rest.w,whole)));
	grain = pixel/(unit*swell);
	span = mix(mix(1.75,3.8,smoothstep(0.018,0.055,grain)),1.5,whole);
	// in your face there is no air round it to see, and the hull fills the screen
	span *= mix(0.73,1.0,max(smoothstep(0.002,0.008,grain),whole));
	at = VERTEX*span;
	VERTEX = at*swell;
	eye = (inverse(MODEL_MATRIX)*vec4(CAMERA_POSITION_WORLD,1.0)).xyz/swell;
	turn = tumbled(form.x*6.2832+TIME*form.y);
	vec4 luck = fract(sin((form.x+0.1)*vec4(127.1,311.7,74.7,269.5))*4375.5);
	vec4 sunk = vec4(vec3(1.0-0.42*rest.w),1.0);
	c0 = lobe(0,luck.x)*sunk;
	c1 = lobe(1,luck.y)*sunk;
	c2 = lobe(2,luck.z)*sunk;
	c3 = lobe(3,luck.w)*sunk;
	vec4 along = mix(mix(vec4(0.86,0.72,0.74,0.62),vec4(1.26,1.24,1.30,0.95),luck.wxyz),vec4(1.0),slack);
	drawn = (along-1.0)/max(vec4(dot(c0.xyz,c0.xyz),dot(c1.xyz,c1.xyz),dot(c2.xyz,c2.xyz),dot(c3.xyz,c3.xyz)),vec4(1e-4));
}

float melt(float a, float b, float k) {
	float h = max(k-abs(a-b),0.0)/k;
	return min(a,b)-h*h*k*0.25;
}

// What has settled sits in a cup of husk, with ribs reaching up the sides: how
// far from the nearest of it.
float cup(vec3 p) {
	float h = dot(p,rest.xyz);
	vec3 flat_p = p-rest.xyz*h;
	vec3 side = normalize(cross(rest.xyz,vec3(0.31,0.2,0.93)));
	float a = atan(dot(flat_p,cross(rest.xyz,side)),dot(flat_p,side))+form.x*30.0;
	a += 0.25*sin(h*4.0+form.x*50.0);
	float rib = abs(sin(a*2.5))*length(flat_p)*0.40+0.22*max(h+0.10+0.25*sin(a+2.0),0.0);
	rib = mix(rib-0.035,rib,whole)+0.5*max(h-0.12-0.12*sin(a*2.0),0.0)*(1.0-whole);
	return melt(rib,h+0.34+0.10*sin(a*3.0),0.20)-0.02;
}

vec3 slumped(vec3 p) {
	// sagging onto the surface it has stuck to
	return turn*(p+rest.xyz*(dot(p,rest.xyz)+0.6)*0.34*rest.w*(1.0-whole));
}

// `v` from the middle of a lobe, in the space where the lobe is round.
vec3 rounded(vec3 v, vec3 c, float along) {
	return v+c*(dot(v,c)*along);
}

// How far `q` is from each of the lobes.
vec4 lobes(vec3 q) {
	return vec4(length(rounded(q-c0.xyz,c0.xyz,drawn.x)),length(rounded(q-c1.xyz,c1.xyz,drawn.y)),
		length(rounded(q-c2.xyz,c2.xyz,drawn.z)),length(rounded(q-c3.xyz,c3.xyz,drawn.w)))-vec4(c0.w,c1.w,c2.w,c3.w);
}

// Where a ray is within `pad` of a lobe. x: from, y: to, and x > y if it never is.
vec2 crossing(vec3 q, vec3 into, vec4 c, float along, float pad) {
	vec3 o = rounded(q-c.xyz,c.xyz,along);
	vec3 w = rounded(into,c.xyz,along);
	float a = dot(w,w);
	float b = dot(o,w)/a;
	float h = b*b-(dot(o,o)-(c.w+pad)*(c.w+pad))/a;
	return h < 0.0 ? vec2(1e3,-1e3) : vec2(-b-sqrt(h),-b+sqrt(h));
}

// `q` is where slumped() takes p.
float skin(vec3 p, vec3 q) {
	float d;
	if (whole > 0.5) {
		float h = dot(p,rest.xyz);
		d = length(vec2(length(p-rest.xyz*h)*(1.24+0.30*h),h*0.90-0.06))-0.86;
		d *= 0.8;
	} else {
		float k = 0.32-0.04*slack;
		vec4 l = lobes(q);
		d = melt(melt(melt(l.x,l.y,k),l.z,k),l.w,k*0.8);
	}
	if (slack > 0.5) {
		d += 0.050*sin(q.x*5.0+TIME*6.3)*sin(q.y*4.4-TIME*7.1)+0.022*sin(q.z*9.5+TIME*8.2)*sin(q.x*8.0-q.y*5.0);
	} else if (rest.w > 0.5) {
		// pinched in along each rib of husk, and the rib standing out of the furrow
		float s = max(cup(p),0.0);
		d += 0.095*exp(-s*s*60.0)-0.040*exp(-s*s*350.0);
		float h = dot(p,rest.xyz);
		vec3 flat_p = p-rest.xyz*h;
		float a = atan(flat_p.x+flat_p.z,flat_p.y-flat_p.z);
		// it grips with a ring of toes
		float foot = length(vec2(length(flat_p)-0.50-0.16*sin(a*5.0+form.x*40.0)-0.07*sin(a*8.0),(h+0.6)*2.6))-0.36;
		d = max(melt(d,foot,0.26),-(h+0.6+0.2*whole));
	} else {
		// the stalk it hung by, still on it
		vec3 root = c3.xyz/max(length(c3.xyz),1e-3);
		float u = clamp(dot(q,root)*2.0-1.24,0.0,1.0);
		d = melt(d,length(q-root*(0.62+0.5*u))-mix(0.17,0.055,u),0.16);
		// and no bladder is quite round
		d += 0.034*sin(q.x*5.1+form.x*30.0+TIME*4.1)*sin(q.y*4.3-q.z*3.7+form.x*50.0);
	}
	return d;
}

vec4 wrapped(sampler2D map, vec3 q, vec3 w, float scale, float shift, float level) {
	return textureLod(map,q.yz*scale+form.x+shift,level)*w.x+textureLod(map,q.xz*scale+form.x*3.0-shift,level)*w.y
		+textureLod(map,q.xy*scale+form.x*5.0+shift,level)*w.z;
}

// What a ray sees of one lobe from inside the sac. x: how nearly it goes through
// the middle, y: how much of the wall it crosses there, z: where it leaves.
vec3 through(vec3 q, vec3 into, vec4 c, float along) {
	vec3 o = rounded(c.xyz-q,c.xyz,along);
	vec3 w = rounded(into,c.xyz,along);
	float ww = dot(w,w);
	float b = dot(o,w)/ww;
	float h = 1.0-(dot(o,o)-b*b*ww)/(c.w*c.w);
	float half_way = c.w*sqrt(max(h,0.0)/ww);
	float start = b-half_way;
	float wall = smoothstep(-0.10,0.02,h)*(1.0-smoothstep(0.02,0.34,h))*smoothstep(0.02,0.14,start)*exp(-1.6*max(start,0.0));
	return vec3(max(h,0.0)*step(0.0,b+half_way),wall,h > 0.0 ? b+half_way : 0.0);
}

void fragment() {
	vec3 dir = normalize(at-eye);
	float nearest = 1e3;
	bool met = false;
	// the ray's closest pass, and where it comes within reach of the sac
	vec3 pass = at-dir*dot(at,dir);
	float room = 1.30+0.30*max(slack,rest.w);
	float inside = sqrt(max(room-dot(pass,pass),0.0));
	// the tumble carries the ray along with it, so it stays a straight line
	vec3 q0 = slumped(pass);
	vec3 dq = slumped(pass+dir)-q0;
	vec2 ends = vec2(-inside,inside);
	if (whole < 0.5 && rest.w < 0.5 && inside > 0.0) {
		// only the stretch near a lobe or the stalk can meet anything
		float pad = 0.10+0.06*slack;
		vec2 a = crossing(q0,dq,c0,drawn.x,pad);
		vec2 b = crossing(q0,dq,c1,drawn.y,pad);
		vec2 c = crossing(q0,dq,c2,drawn.z,pad);
		vec2 e = crossing(q0,dq,c3,drawn.w,pad);
		vec2 f = slack > 0.5 ? a : crossing(q0,dq,vec4(c3.xyz*0.87/max(length(c3.xyz),1e-3),0.34),0.0,0.0);
		ends = vec2(min(min(min(a.x,b.x),min(c.x,e.x)),f.x),max(max(max(a.y,b.y),max(c.y,e.y)),f.y));
	}
	float t = max(ends.x,dot(eye,dir));
	vec3 p = pass+dir*t;
	vec3 brush = p;
	for (int i = 0; i < 18 && t < ends.y; i++) {
		float d = skin(p,q0+dq*t);
		if (d < nearest) { nearest = d; brush = p; }
		if (d < 0.008) { met = true; break; }
		// past one lobe there may be another, so don't dawdle along its edge
		t += max(d*0.84,0.03+0.003*float(i));
		p = pass+dir*t;
	}
	float edge = met ? 1.0 : clamp(1.0-nearest/(grain*1.2),0.0,1.0);
	// the light it throws into the air round it, as a lamp does. It is most of
	// what gives a sac away from across a clearing, and close to it only a hint
	float ring = length(pass);
	float air = 0.36*exp(-0.95*max(ring-0.8,0.0))*(1.0-smoothstep(0.42*span,0.93*span,ring));
	air *= mix(0.26,1.0,smoothstep(0.018,0.055,grain))*haze*form.z*(1.0-whole)*(1.0-0.55*rest.w);
	if (edge <= 0.0 && air < 0.002) { discard; }
	ALBEDO = vec3(0.0);
	EMISSION = tint*air;
	SPECULAR = 0.0;
	ALPHA = 0.0;
	// the light lies over what is near the sac, too: ground it has stuck to does not
	// cut it in half
	vec3 lies = edge > 0.0 ? brush : pass-dir*min(0.9,0.5*length(pass-eye));
	vec4 there = PROJECTION_MATRIX*VIEW_MATRIX*MODEL_MATRIX*vec4(lies*swell,1.0);
	DEPTH = there.z/there.w;
	if (edge > 0.0) {
		p = brush;
		vec2 e = vec2(0.02,-0.02);
		vec3 n = normalize(e.xyy*skin(p+e.xyy,slumped(p+e.xyy))+e.yyx*skin(p+e.yyx,slumped(p+e.yyx))
			+e.yxy*skin(p+e.yxy,slumped(p+e.yxy))+e.xxx*skin(p+e.xxx,slumped(p+e.xxx)));
		// the skin's own pattern, carried round by the tumble
		vec3 q = slumped(p);
		vec3 m = turn*n;
		vec3 w = pow(abs(m),vec3(4.0));
		w /= w.x+w.y+w.z;
		float show = clamp(1.0-grain*7.0,0.0,1.0);
		vec4 weave = wrapped(cells,q,w,0.21+0.12*slack,TIME*0.05*slack,max(log2(grain*(0.21+0.12*slack)*1024.0),0.0));
		vec4 blood = wrapped(vessels,q,w,0.34,0.0,max(log2(grain*0.34*1024.0),0.0));
		vec3 bump = vec3(weave.r-0.5,weave.g-0.5,0.0)*0.9+vec3(blood.r-0.5,blood.g-0.5,0.0)*1.3*(1.0-slack);
		bump *= show;
		n = normalize(n+transpose(turn)*(bump.xyz*w.z+bump.zxy*w.x+bump.xzy*w.y));
		float facing = clamp(-dot(n,dir),0.0,1.0);
		vec3 into = turn*refract(dir,n,0.85);
		// saturated past the tint, or the tone mapper turns it to pastel
		vec3 deep = tint*mix(vec3(1.0),tint,0.75);
		vec3 warm = mix(tint,vec3(1.0,1.0,0.12),0.30);
		float mottle = 0.55+0.9*weave.b;
		float vein = smoothstep(0.10,0.55,blood.a)*show*(1.0-slack);
		float froth = smoothstep(0.42,0.72,weave.b+0.35*weave.a);
		// the light deep inside, by how close the bent ray goes to it, and what is
		// curled up in front of it
		vec3 o = mix(c0.xyz*0.55,turn*rest.xyz*0.12,rest.w)-q;
		vec3 miss = o-into*max(dot(o,into),0.0);
		float lit = exp(-dot(miss,miss)*mix(3.4,3.0,slack));
		vec3 curl = miss+0.07*sin(miss.yzx*13.0+form.x*20.0+TIME*1.7);
		float body = abs(length(curl.xy*vec2(1.0,1.2))-0.21)+0.35*max(curl.z*sign(curl.x+0.1),0.0);
		float dark = (1.0-smoothstep(0.045,0.13,body))*(1.0-slack)*show*0.85;
		vec3 glow;
		float sinew = 0.0;
		float solid;
		if (slack > 0.5) {
			// as in the pools: rafts of froth on dark, clear liquid
			float raft = smoothstep(-0.15,0.75,sin(q.x*2.9+form.x*20.0+TIME*0.9)*sin(q.y*3.3-TIME*0.7)+0.5*sin(q.z*4.1+form.x*7.0))*show;
			// and more of it drifting inside, that the light has to get past
			vec4 under = wrapped(cells,q+into*0.45,w,0.26,-TIME*0.06,max(log2(grain*0.26*1024.0),0.0));
			float murk = mix(1.0,0.25+1.6*smoothstep(0.30,0.70,under.b+0.3*(under.a-0.4)),show);
			lit *= murk;
			glow = deep*mix(0.30,0.012+0.15*facing*facing*weave.b,show)+mix(deep,warm,lit)*lit*mix(1.3,0.24,show)*facing;
			glow += mix(deep,warm,0.4*froth)*froth*raft*(0.30+0.42*lit)*(0.35+1.1*weave.a);
			glow += tint*0.07*pow(1.0-facing,3.0);
			froth *= raft;
			solid = mix(0.90,1.0,lit);
		} else if (whole > 0.5) {
			// an egg in its cup, on the gun
			float s = cup(p);
			sinew = 1.0-smoothstep(0.030,0.085,s+0.10*(weave.b-0.45));
			sinew *= mix(0.25,1.0,show);
			float thin = smoothstep(0.03,0.27,s);
			glow = deep*(0.04+0.34*mottle*thin*facing)*mix(0.40,1.0,facing);
			glow += mix(deep,warm,lit*lit)*lit*mix(1.5,0.16+0.85*thin,show)*mottle*facing;
			solid = mix(0.90,1.0,clamp(sinew+dark+lit,0.0,1.0));
		} else {
			// every bladder holds some of the light, most in the one the
			// heart is in, and each one's wall shows through the ones before it
			vec3 one = through(q,into,c0,drawn.x);
			vec3 two = through(q,into,c1,drawn.y);
			vec3 three = through(q,into,c2,drawn.z);
			vec3 four = through(q,into,c3,drawn.w);
			float deep_in = max(max(one.z,two.z),max(three.z,four.z));
			float wall = clamp(one.y+two.y+three.y+four.y,0.0,1.0)*show;
			float held = 0.60*one.x*one.x+0.50*two.x*two.x+0.42*three.x*three.x+0.22*four.x*four.x;
			held *= 0.35+0.65*exp(-1.1*length(o))/0.55;
			// where two of them meet the skins double and draw a dark seam
			vec4 far_from = lobes(q);
			float first = min(min(far_from.x,far_from.y),min(far_from.z,far_from.w));
			vec4 rest_of = far_from+step(far_from,vec4(first))*9.0;
			float seam = min(min(rest_of.x,rest_of.y),min(rest_of.z,rest_of.w))-first;
			sinew = 0.62*(1.0-smoothstep(0.0,0.17,seam+0.16*(weave.b-0.45)));
			// the stalk is husk, dry and ribbed, and it runs out along the skin it feeds
			vec3 root = c3.xyz/max(length(c3.xyz),1e-3);
			float stem = length(q-root*1.02)-0.40*(weave.b-0.45)+0.03*sin(7.0*atan(q.x,q.z));
			// on what it has stuck to, it sits in a cup of the same
			stem = mix(stem,0.13+3.4*cup(p)-0.35*(weave.b-0.45),rest.w);
			float husk = 1.0-smoothstep(0.20,0.40,stem);
			sinew = max(sinew,0.94*husk)*mix(0.35,1.0,show);
			float body_light = mix(held,lit,0.35)*mix(1.0,0.45+1.1*smoothstep(0.25,0.75,weave.b),show);
			glow = deep*(0.014+0.92*body_light)+mix(deep,warm,lit)*lit*lit*0.55;
			glow = mix(deep*0.9*mix(0.35,1.0,facing),glow,mix(0.25,1.0,show));
			glow *= (1.0-0.70*wall)*mix(smoothstep(0.26,0.62,stem),1.0,0.5*rest.w);
			// light caught in the skin itself where it is seen edge on
			glow += mix(deep,tint,0.4)*0.16*pow(1.0-facing,2.5);
			glow *= 1.0-0.55*vein*(0.4+0.6*facing);
			// thin at the rim, where the trees behind show through it
			float through_it = 0.42*deep_in+0.10/(facing+0.12);
			solid = clamp(1.0-exp(-2.3*through_it)+0.35*sinew+0.25*wall,0.0,1.0);
			// and all but opaque far off, or bright snow behind it washes it out
			solid = max(solid,max(husk*show*0.97,max(0.80*rest.w,0.95*(1.0-show))));
			vein *= 0.35;
		}
		// against sunlit leaves it has to burn harder than in the dark
		glow *= 1.0+mix(0.55,0.8,slack)*haze*(1.0-whole);
		// hot in the middle: what the sac is seen by from across a valley
		float centre = exp(-dot(miss,miss)*mix(24.0,16.0,slack)*mix(0.35,1.0,show));
		glow += mix(tint,vec3(1.0,1.0,0.35),0.25)*centre*(1.0-whole)*mix(9.0,1.9-1.2*slack,show)*mix(1.0,lit,slack*show);
		glow *= (1.0-0.90*dark)*(1.0-0.60*vein);
		glow = mix(glow,deep*0.02,sinew);
		glow *= form.z;
		vec3 dry = mix(vec3(0.004,0.005,0.003),vec3(0.034,0.030,0.018),weave.b)*mix(1.0,0.45,rest.w*(1.0-whole));
		ALBEDO = mix(mix(deep*0.10+vec3(0.008,0.012,0.004),deep*0.34+vec3(0.09,0.12,0.03),froth*slack),dry,sinew);
		ROUGHNESS = mix(0.16+0.14*weave.b,0.42,sinew)-0.09*slack*(1.0-froth);
		SPECULAR = 0.35+0.2*slack;
		// turned a little to the eye at the very edge, where the whole sky would
		// show in it as a grey outline
		n = normalize(n-dir*0.8*(1.0-facing)*(1.0-facing));
		NORMAL = normalize((VIEW_MATRIX*MODEL_MATRIX*vec4(n,0.0)).xyz);
		ALPHA = edge*solid;
		ALBEDO *= ALPHA;
		SPECULAR *= ALPHA;
		EMISSION = mix(EMISSION,glow,ALPHA);
	}
}
