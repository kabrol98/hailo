// Everything soft: the balls of a blast's fire that burn out into soot, dust
// along the ground, smoke, the mist off a burst sac, the first flash, and the
// fire that swells inside something about to blow.
// One card each, lit at its corners. With SOFT it fades out where it meets the
// scene, which costs a copy of the depth buffer (0.4 ms at 3200x1800).
// The instance's transform is not a transform (see blast.gd):
//   origin: start   x: how far it goes in the end   y: first size, last size, spin
//   z: floor, seed, buoyancy   colour: tint, opacity   custom: birth, life, look, heat
//   (of smoke: how sooty it is while the blast it came out of is still bright)
#include "res://scripts/blast/keep.gdshaderinc"
uniform float now;
uniform sampler2D cloud : filter_linear_mipmap, repeat_enable;
#ifdef SOFT
uniform sampler2D scene_depth : hint_depth_texture, filter_nearest, repeat_disable;
#endif
varying flat vec4 tint;
varying flat vec4 kind;   // x: look, y: heat, z: age 0..1, w: seed
varying float height;     // over the floor, in its own widths
varying flat vec3 lean;   // xy: the card's own turn, for its light   z: how deep its edge is where it meets something

// 2 is mist, which is what is left when it is none of these
const float SMOKE = 0.0;
const float FIRE = 1.0;
const float FLASH = 3.0;
const float EMBER = 4.0;

bool is(float look, float which) { return abs(look-which) < 0.5; }

void vertex() {
	float age = (now-INSTANCE_CUSTOM.x)/INSTANCE_CUSTOM.y;
	float t = clamp(age,0.0,1.0);
	vec3 form = MODEL_MATRIX[1].xyz;
	vec3 more = MODEL_MATRIX[2].xyz;
	float look = INSTANCE_CUSTOM.z;
	// flung out hard, then hanging
	float fast = is(look,FIRE) ? 7.0 : 4.2;
	float gone = (1.0-exp(-fast*t))/(1.0-exp(-fast));
	vec3 at = MODEL_MATRIX[3].xyz+MODEL_MATRIX[0].xyz*gone+vec3(0.0,more.z*t*t,0.0);
	float size = mix(form.x,form.y,mix(gone,t,0.25));
	if (is(look,FLASH)) { size = mix(form.x,form.y,t); }
	// held in for most of its time, and then it can't be
	if (is(look,EMBER)) { size = mix(form.x,form.y,0.22*t+0.78*exp2(8.0*(t-1.0))); }
	size *= step(0.0,age)*step(age,1.0);
	vec3 centre = (VIEW_MATRIX*vec4(at,1.0)).xyz;
	// a card at the eye would be a wash over the whole picture: it is gone by then
	float away = length(centre);
	float room = smoothstep(0.30,0.95,away/max(size,0.01));
	size *= step(0.01,room);
	// and one of dust never fills much of it: they are what costs
	size = is(look,SMOKE) ? min(size,0.75*away) : size;
	float a = more.y*6.2832+form.z*t;
	lean = vec3(cos(a),sin(a),clamp(size*0.45,0.05,0.8));
	vec2 q = mat2(lean.xy,vec2(-lean.y,lean.x))*VERTEX.xy*size;
	vec3 eye = centre+vec3(q,0.0);
	height = ((INV_VIEW_MATRIX*vec4(eye,1.0)).y-more.x)/max(size,0.01);
	VERTEX = eye;
	NORMAL = vec3(0.0,0.0,1.0);
	// and a blast in front of him is thin once it has made its bang: he has to see
	// what comes through it
	float veil = is(look,FIRE) ? mix(1.0,mix(0.45,0.82,smoothstep(2.0,7.0,away)),smoothstep(0.12,0.32,t)) : 1.0;
	tint = vec4(COLOR.rgb,COLOR.a*room*veil*through(away));
	kind = vec4(look,INSTANCE_CUSTOM.w,t,more.y);
}

void fragment() {
	vec2 q = UV*2.0-1.0;
	float r = length(q);
	float t = kind.z;
	ALBEDO = vec3(0.0);
	SPECULAR = 0.0;
	ROUGHNESS = 1.0;
	if (is(kind.x,FLASH)) {
		// the flash: a small hot heart in a ragged star, never a disc
		float a = atan(q.y,q.x);
		float ray = 0.35+0.65*pow(abs(sin(a*2.5+kind.w*20.0)*sin(a*3.5+kind.w*50.0)),1.5);
		float glow = exp(-r*r*48.0)*1.1+0.75*exp(-r*6.5/ray)*(1.0-r);
		vec3 light = mix(tint.rgb,vec3(1.0,0.96,0.88),0.75*exp(-r*r*40.0)*(1.0-t))*max(glow,0.0)*kind.y*(1.0-t*t);
		EMISSION = kept(light)*tint.a*(1.0-smoothstep(0.85,1.0,r));
		ALPHA = 0.0;
	} else {
		bool fire = is(kind.x,FIRE);
		bool ember = is(kind.x,EMBER);
		// billows: broad ones, finer ones carried by them that roll outward, and wisps
		vec2 shift = vec2(kind.w*3.7,kind.w*7.9);
		float swirl = fire ? 0.55 : ember ? 1.6 : 0.12;
		vec2 ball = q*(0.62+0.20*r*r);
		float a = texture(cloud,ball*0.17+shift-vec2(0.0,t*0.06)).r;
		vec2 warp = vec2(a-0.5,texture(cloud,ball*0.17+shift.yx).r-0.5);
		float b = texture(cloud,ball*0.42+shift.yx+warp*0.22-normalize(q+1e-4)*t*swirl*0.12).r;
		float c = texture(cloud,ball*1.05+shift+warp*0.30).r;
		float n = a*0.50+b*0.36+c*0.14;
		// fire has an edge, and loses it as it cools. Smoke has little of one, mist none
		float edge = fire ? mix(0.34,1.05,smoothstep(0.20,0.55,t)) : is(kind.x,SMOKE) ? 0.70 : ember ? 0.55 : 0.95;
		float loose = fire ? 0.9*t : ember ? 0.5 : 0.4+0.9*t;
		float body = smoothstep(0.0,edge,1.0-r+(n-0.54)*(1.0+loose)-0.10*t);
		body *= 1.0-smoothstep(0.76,1.0,r);
#ifdef SOFT
		// no straight line where the card cuts the ground, a rock or a wall
		vec4 hit = INV_PROJECTION_MATRIX*vec4(SCREEN_UV*2.0-1.0,textureLod(scene_depth,SCREEN_UV,0.0).r,1.0);
		float behind = VERTEX.z-hit.z/hit.w;
		body *= smoothstep(0.0,lean.z,behind);
		// from low down that is a straight line still: fire stands on the ground in
		// tongues, but not where the ground has dropped away
		body *= fire ? max(smoothstep(-0.02,0.15,height+(n-0.5)*0.8),smoothstep(1.5,4.0,behind)) : 1.0;
#else
		body *= smoothstep(0.0,0.35,height+(n-0.5)*0.9);
#endif
		// most of a card is empty: not worth lighting
		if (body*tint.a < 0.002) { discard; }
		// the light falls on it as on a heap of balls
		vec2 up = warp*1.6+(b-0.5)*vec2(0.5,0.9);
		vec3 bulge = normalize(vec3(q*0.85+up,0.55));
		bulge.xy = mat2(lean.xy,vec2(-lean.y,lean.x))*bulge.xy;
		float shade = 0.80+0.42*bulge.y;
		if (fire || ember) {
			float heat;
			float hot;
			float fade;
			if (fire) {
				// hot in the furrows, crusting over with soot from the top of each billow,
				// and out altogether by half its time
				heat = kind.y*exp(-t*4.2)*(1.0-smoothstep(0.30,0.52,t));
				hot = heat*(1.30-0.45*r)-(n-0.36)*(1.5+3.2*t);
				fade = 1.0-smoothstep(0.28,0.95,t);
			} else {
				// it beats faster and faster
				float beat = 0.5+0.5*sin(6.2832*(2.0*t+7.0*t*t*t)+kind.w*1.5);
				heat = kind.y*(0.50+0.50*t*t)*(0.72+0.28*beat);
				hot = heat*(1.42-0.85*r)-(n-0.36)*2.4;
				fade = smoothstep(0.0,0.08,t);
			}
			vec3 light = mix(vec3(0.34,0.018,0.002),vec3(1.10,0.20,0.016),smoothstep(0.10,0.55,hot));
			light = mix(light,vec3(1.75,0.66,0.10),smoothstep(0.62,1.25,hot))*smoothstep(0.0,0.30,hot)*smoothstep(0.0,0.12,heat);
			// only what burns is there to see of an ember. Fire leaves soot, which thins last
			ALPHA = clamp(body*fade*tint.a*(ember ? smoothstep(-0.05,0.45,hot) : 1.0),0.0,1.0);
			ALBEDO = tint.rgb*(0.5+0.9*n)*shade*ALPHA;
			EMISSION = kept(light)*ALPHA;
		} else if (is(kind.x,SMOKE)) {
			float fade = pow(1.0-t,1.5)*smoothstep(0.0,0.08,t);
			ALPHA = body*fade*tint.a;
			ALBEDO = tint.rgb*(0.55+0.9*n)*shade*mix(1.0,smoothstep(0.0,0.6,t),kind.y)*ALPHA;
		} else {
			// mist: thin, in the sac's own colour, lit from inside for as long as it is hot
			float fade = pow(1.0-t,1.7);
			ALPHA = body*fade*tint.a;
			float heat = kind.y*exp(-t*5.0);
			ALBEDO = tint.rgb*0.35*ALPHA;
			EMISSION = kept(tint.rgb*(tint.rgb*0.7+0.3)*(0.10+heat*(0.4+n)))*ALPHA;
		}
	}
	if (max(EMISSION.r+EMISSION.g+EMISSION.b,ALPHA) < 0.001) { discard; }
}
