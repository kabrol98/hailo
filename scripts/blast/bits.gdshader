shader_type spatial;
render_mode blend_premul_alpha, cull_disabled, depth_draw_never, skip_vertex_transform, shadows_disabled, diffuse_lambert_wrap, fog_disabled;
// Sparks, drops, splinters, clods and tongues of fire. One instance is a whole
// handful of them: the mesh is 24 quads, each thrown on a path of its own that
// is worked out here from the instance's seed, so a live burst costs the CPU
// nothing. The instance's transform is not a transform (see blast.gd):
//   origin: start   x: axis   y: speed, size, gravity   z: spread, life, seed
//   colour: tint, how many of the 24 fly   custom: birth, look (a wet one's
//   fraction: how hot it starts), floor, pull
// A spread below 0 is a fan that hugs the surface instead of a cone. What a round
// knocks off an enemy starts on its collider, which is often inside the body that
// is drawn: `pull` brings the picture that much nearer to the eye, in depth only.
#include "res://scripts/blast/keep.gdshaderinc"
uniform float now;
varying flat vec4 tint;   // w: how far through its life
varying flat vec4 kind;   // x: look, y: how much of it there is to see, z: seed of the piece, w: how hard it glints
varying vec2 quad;
varying flat float drawn; // how many times longer than wide

const float SPARK = 0.0;
const float WET = 1.0;
const float ARC = 2.0;
const float ICE = 3.0;
const float DIRT = 4.0;
const float FLAME = 5.0;

vec4 luck(float n) {
	return fract(sin(vec4(n,n+3.1,n+7.7,n+13.3)*vec4(12.9898,78.233,37.719,53.117))*43758.5453);
}

void vertex() {
	float piece = UV2.x;
	vec3 start = MODEL_MATRIX[3].xyz;
	vec3 axis = MODEL_MATRIX[0].xyz;
	vec3 push = MODEL_MATRIX[1].xyz;
	vec3 form = MODEL_MATRIX[2].xyz;
	float look = INSTANCE_CUSTOM.y;
	bool spark = abs(look-SPARK) < 0.5;
	bool wet = abs(look-WET) < 0.5;
	bool arc = abs(look-ARC) < 0.5;
	bool ice = abs(look-ICE) < 0.5;
	bool dirt = abs(look-DIRT) < 0.5;
	bool flame = abs(look-FLAME) < 0.5;
	vec4 r = luck(form.z*61.7+piece*1.37);
	vec4 s = luck(form.z*23.3+piece*2.71+5.0);
	float t = now-INSTANCE_CUSTOM.x;
	// some are gone long before the last
	float life = form.y*mix(0.5,1.0,r.w);
	float k = t/life;
	quad = VERTEX.xy;

	// which way: anywhere in the cone, evenly
	float turn = r.x*6.2832;
	float up = mix(1.0,cos(max(form.x,0.0)),r.y);
	if (form.x < 0.0) { up = sin(mix(0.10,-form.x,r.y)); }
	vec3 side = normalize(cross(axis,abs(axis.y) < 0.9 ? vec3(0.0,1.0,0.0) : vec3(1.0,0.0,0.0)));
	vec3 v = axis*up+(side*cos(turn)+cross(axis,side)*sin(turn))*sqrt(max(1.0-up*up,0.0));
	v *= push.x*mix(wet ? 0.12 : 0.35,1.0,s.x);
	float drag = spark ? 1.6 : arc ? 5.0 : wet ? 1.4 : flame ? 0.8 : 1.0;
	float slow = exp(-drag*t);
	vec3 p = start+v*0.02+v*(1.0-slow)/drag-vec3(0.0,0.5*push.z*t*t,0.0);
	// off a skin or out of a wound, not out of a point
	p += wet ? (s.zwx-0.5)*push.y*2.6 : vec3(0.0);
	vec3 run = v*slow-vec3(0.0,push.z*t,0.0);
	// what comes down lies where it fell
	float landed = step(p.y,INSTANCE_CUSTOM.z);
	p.y = max(p.y,INSTANCE_CUSTOM.z+0.01);
	run *= 1.0-landed;

	// many fine ones and a few fat ones
	float fat = s.y*s.y*s.y*(wet ? s.y*s.y : 1.0);
	float size = push.y*(spark ? mix(0.12,0.30,fat) : arc ? mix(0.14,0.34,fat) : wet ? mix(0.07,0.50,fat)
		: ice ? mix(0.10,0.50,fat) : flame ? mix(0.5,1.7,s.y) : mix(0.18,0.75,fat));
	// drops gather as they fly, and what is slow is spray
	size *= wet ? mix(0.22,1.0,smoothstep(0.0,0.16,t))*mix(0.45,1.0,s.x) : 1.0;
	size *= flame ? smoothstep(0.0,0.2,k)*(1.0-0.75*k*k) : 1.0-0.8*k*k*k;
	size *= step(0.0,t)*step(t,life)*step(piece*24.0+0.5,COLOR.a*24.0);
	vec3 seen = p-CAMERA_POSITION_WORLD;
	float away = length(seen);
	seen /= max(away,1e-3);
	// what flies past the eye stays a fleck and never a patch
	size = min(size,away*(flame ? 0.045 : spark || arc ? 0.0045 : wet ? mix(0.006,0.016,smoothstep(0.8,4.0,away)) : 0.016))*smoothstep(0.12,0.45,away);
	// a hit has to show across a fight, so none of it is finer than the eye can follow
	size *= spark || arc || wet ? max(1.0,min(away,24.0)*(wet ? 0.0015 : 0.0019)/max(size,1e-4)) : 1.0;
	// and never thinner than about a pixel, or it breaks up into dots
	float pixel = away/(abs(PROJECTION_MATRIX[1][1])*VIEWPORT_SIZE.y*0.5);
	float least = (arc ? 1.0 : 0.62)*pixel;
	float thin = size/max(size,least);
	float wide = size > 0.0 ? max(size,least) : 0.0;

	vec3 ahead = run-seen*dot(run,seen);
	float pace = length(ahead);
	ahead = pace > 0.05 ? ahead/pace : normalize(cross(seen,vec3(0.31,0.2,0.93)));
	float len = wide;
	if (spark) { len += min(pace*0.022*(1.0-0.5*k),min(0.5,away*0.08))*mix(0.5,1.0,s.z); }
	if (arc) { len += min(pace*0.045,min(0.9,away*0.07))*mix(0.35,1.0,s.z); }
	// some of it still hangs together in strings
	if (wet) { len += min(pace*mix(0.040,0.005,smoothstep(0.0,0.22,t)),min(0.12+push.y*2.0,away*0.10))*mix(0.2,1.0,s.z); }
	if (ice || dirt) {
		// tumbling
		float a = s.z*6.28+t*mix(-22.0,22.0,s.w)*(1.0-landed);
		vec3 across0 = normalize(cross(seen,ahead));
		ahead = ahead*cos(a)+across0*sin(a);
		len = wide*(ice ? mix(1.5,2.8,s.w) : mix(0.8,1.7,s.w));
		// it turns over as well, and is thin when it is seen from the edge
		if (dirt) { wide *= mix(0.40,1.0,abs(cos(s.y*9.0+t*mix(5.0,17.0,r.z)))); }
	}
	if (flame) {
		ahead = normalize(vec3(0.0,1.0,0.0)-seen*seen.y);
		len = wide*mix(1.7,3.0,s.w);
	}
	drawn = len/max(wide,1e-5);
	// room for a string to bend in
	wide *= wet ? 1.0+smoothstep(2.5,6.0,drawn) : 1.0;
	vec3 across = normalize(cross(seen,ahead));
	if (arc) {
		// it jumps as it goes, if it is wide enough to be seen to
		float jump = luck(floor(t*45.0)+piece*3.0+form.z*9.0).x-0.5;
		p += across*jump*0.003*pace*smoothstep(1.0,2.5,size/pixel);
	}
	p += across*(quad.x*wide)+ahead*(quad.y*len);
	p = mix(p,CAMERA_POSITION_WORLD,min(INSTANCE_CUSTOM.w/max(away,0.01),0.5));
	VERTEX = (VIEW_MATRIX*vec4(p,1.0)).xyz;
	NORMAL = normalize((VIEW_MATRIX*vec4(0.0,0.7,0.0,0.0)).xyz+vec3(0.0,0.0,0.7));
	// out of the heart of a sac it comes glowing
	float glow = wet ? max(look-WET,0.0)*2.5*exp(-t*13.0) : 0.0;
	tint = vec4(mix(COLOR.rgb,vec3(1.0,0.72,0.20),0.85*glow)*(1.0+0.9*glow),clamp(k,0.0,1.0));
	// hot metal is orange going on yellow, however red the light it is given
	tint.g = mix(tint.g,max(tint.g,0.46*tint.r),spark ? step(tint.g,tint.r)*smoothstep(0.0,0.12,tint.g-tint.b) : 0.0);
	float glint = pow(abs(sin(s.z*30.0+t*mix(14.0,34.0,s.w))),12.0);
	kind = vec4(look,thin*through(away),r.z,arc ? luck(floor(t*50.0)+piece*7.0).y : glint);
}

void fragment() {
	float k = tint.w;
	float r = length(quad);
	vec3 deep = tint.rgb*tint.rgb*0.78+tint.rgb*0.22;
	float cover = 0.0;   // how much of what is behind it hides
	vec3 light = vec3(0.0);
	ALBEDO = vec3(0.0);
	SPECULAR = 0.0;
	ROUGHNESS = 1.0;
	if (kind.x < 0.5) {
		// a spark: a hot thread that cools from its colour to a dull red
		float x = exp(-quad.x*quad.x*5.0)*(1.0-quad.x*quad.x);
		float y = smoothstep(-1.0,0.75,quad.y)*(1.0-smoothstep(0.8,1.0,quad.y));
		float hot = pow(1.0-k,1.4);
		light = mix(deep*vec3(0.9,0.55,0.4),mix(tint.rgb,vec3(1.0,0.90,0.70),0.14*hot*x),hot)*mix(0.7,2.1,hot);
		light *= x*y*smoothstep(1.0,0.75,k);
		cover = x*y*0.35*(1.0-k);
	} else if (kind.x < 1.5) {
		// a drop: blunt ahead, drawn out behind, lit through the middle, wet on top
		float taper = mix(mix(1.0,0.30,smoothstep(1.8,4.0,drawn)),1.0,smoothstep(-1.0,0.55,quad.y));
		// a string bends and gathers into beads
		float thread = smoothstep(2.5,6.0,drawn);
		float bend = quad.x-thread*(0.30*sin(quad.y*2.7+kind.z*20.0)+0.14*sin(quad.y*6.3+kind.z*47.0));
		taper *= mix(1.0,0.36+0.17*sin(quad.y*8.0+kind.z*31.0),thread);
		float x = abs(bend)/taper;
		float d = length(vec2(x,quad.y));
		cover = (1.0-smoothstep(0.78,1.0,d))*smoothstep(1.0,0.7,k);
		float fresh = exp(-k*4.0);
		light = deep*(0.30+0.40*(1.0-d))+mix(tint.rgb,vec3(1.0),0.3)*(0.16+0.75*fresh)*(1.0-smoothstep(0.0,0.5,d));
		light *= cover;
		ALBEDO = deep*0.35*cover;
		SPECULAR = 0.6;
		ROUGHNESS = 0.22;
		NORMAL = normalize(vec3(bend/taper*0.9,-quad.y*0.7,0.55));
	} else if (kind.x < 2.5) {
		// a bit of a broken shield: a thread of light that stutters out
		float x = exp(-quad.x*quad.x*4.0)*(1.0-quad.x*quad.x);
		float y = (1.0-quad.y*quad.y);
		float on = step(k*0.8,kind.w)*(1.0-k);
		light = mix(deep,mix(tint.rgb,vec3(1.0),0.45*x*x),x)*x*y*on*3.0;
		cover = 0.0;
	} else if (kind.x < 3.5) {
		// a splinter: a kite with one bright face and an edge that catches the light
		float edge = 1.0-abs(quad.y)-abs(quad.x)*mix(1.0,1.9,step(0.0,quad.y));
		cover = smoothstep(0.0,0.10,edge)*smoothstep(1.0,0.8,k);
		float face = step(0.0,quad.x*0.7+quad.y*0.25+0.1);
		cover *= mix(0.55,0.85,face);
		ALBEDO = mix(vec3(0.16,0.26,0.34),vec3(0.55,0.68,0.78),face)*mix(vec3(1.0),tint.rgb,0.35)*cover;
		light = (deep*0.10+mix(tint.rgb,vec3(1.0),0.5)*(0.9*kind.w*face+0.18*(1.0-smoothstep(0.0,0.35,edge))))*cover;
		SPECULAR = 0.6;
		ROUGHNESS = 0.2;
		NORMAL = normalize(vec3(mix(-0.5,0.5,face),quad.y*0.4,0.8));
	} else if (kind.x < 4.5) {
		// a clod: broken straight in some places and crumbled in others, no two alike
		float a = atan(quad.y,quad.x);
		vec4 u = luck(kind.z*31.0+2.0);
		float cut = max(max(dot(quad,vec2(cos(u.x*6.28),sin(u.x*6.28)))*mix(1.0,1.7,u.y),
			dot(quad,vec2(cos(u.x*6.28+2.2+u.z),sin(u.x*6.28+2.2+u.z)))*mix(1.0,1.6,u.w)),
			dot(quad,vec2(cos(u.x*6.28-1.9-u.w),sin(u.x*6.28-1.9-u.w)))*mix(1.0,1.5,u.z));
		float rag = 0.07*sin(a*5.0+u.y*40.0)+0.06*sin(a*9.0+u.z*50.0)+0.04*sin(a*17.0+u.w*60.0);
		float d = max(cut,r*0.86)+rag;
		cover = (1.0-smoothstep(0.66,0.76,d))*smoothstep(1.0,0.8,k)*smoothstep(0.04,0.14,k);
		// two broken faces and the edge between them
		float face = step(0.0,dot(quad,vec2(cos(u.z*6.28),sin(u.z*6.28)))+0.25*(u.x-0.5)+rag);
		ALBEDO = tint.rgb*mix(0.55,1.35,kind.z)*mix(0.72,1.12,face)*cover;
		NORMAL = normalize(vec3(mix(vec2(-0.5,-0.3),vec2(0.35,0.6),face)+quad*0.35,0.7));
	} else {
		// a tongue of fire: yellow at the root, red where it lets go
		float x = quad.x*mix(1.0,2.6,smoothstep(-0.4,1.0,quad.y))+0.28*sin(quad.y*4.0+kind.z*30.0+k*9.0)*smoothstep(-0.6,0.8,quad.y);
		float d = length(vec2(x,min(quad.y+0.25,0.0)*1.33));
		float body = (1.0-smoothstep(0.15,0.95,d))*(1.0-smoothstep(0.4,1.0,quad.y));
		float hot = body*(1.25-k)-0.35*(quad.y+0.3);
		light = mix(vec3(0.34,0.018,0.002),mix(vec3(1.10,0.20,0.016),vec3(1.75,0.66,0.10),smoothstep(0.55,1.15,hot)),smoothstep(0.05,0.45,hot));
		light *= body*(1.0-k*k);
		cover = body*0.30*(1.0-k);
	}
	light *= kind.y;
	cover *= kind.y;
	ALBEDO *= kind.y;
	EMISSION = kept(light);
	ALPHA = clamp(cover,0.0,1.0);
	if (max(light.r+light.g+light.b,ALPHA) < 0.003) { discard; }
}
