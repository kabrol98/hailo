shader_type spatial;
render_mode unshaded, cull_front, blend_premul_alpha, depth_draw_never, shadows_disabled, fog_disabled;
// A seed pod coming down out of the sky: a husk of long black plates, split along
// their seams, in the front of the fire it makes. The fire has no surface. It is
// gathered along the ray, so it is thick in the middle and thins out to nothing.
instance uniform vec3 tint = vec3(0.522, 1.0, 0.073);
#include "res://scripts/thorn/bolt.gdshaderinc"

const vec3 HUSK = vec3(0.56, 0.56, 0.80);

// How much fire there is at `p`, 0..1.
float fire(vec3 p, float u, float turn) {
	// it runs back past the pod faster than anything else moves
	vec3 q = vec3(p.xy,p.z*0.5-TIME*12.0)*1.15+turn;
	q += 0.85*sin(q.yzx*1.6);
	q += 0.45*sin(q.zxy*3.3);
	float churn = dot(sin(q*2.1),vec3(0.40));
	vec2 whip = 0.75*u*sin(vec2(p.z*0.62-TIME*13.0,p.z*0.53-TIME*11.0+1.9)+turn);
	float room = p.z < 0.0 ? sqrt(max(1.0-p.z*p.z*1.05,0.0))*0.92 : mix(1.06,0.42,sqrt(u));
	float d = 1.0-length(p.xy+whip)/max(room,0.05)+churn*(0.42+0.7*u);
	return clamp(d*1.5,0.0,1.0)*(1.0-u)*sqrt(1.0-u);
}

void fragment() {
	vec3 dir = normalize(at-eye);
	float turn = form.y*6.2832;
	// where the ray is near the axis, from the nose to the end of the tail
	float across = max(dot(dir.xy,dir.xy),1e-6);
	float mid = -dot(eye.xy,dir.xy)/across;
	vec2 clear = eye.xy+dir.xy*mid;
	float half_way = sqrt(max(2.3-dot(clear,clear),0.0)/across);
	vec2 ends = (vec2(-1.0,reach.x)-eye.z)/(abs(dir.z) > 1e-4 ? dir.z : 1e-4);
	float enter = max(max(mid-half_way,min(ends.x,ends.y)),0.0);
	float leave = min(mid+half_way,max(ends.x,ends.y));
	// the husk: how near the ray comes to it, and where it meets it
	vec3 o = eye/HUSK;
	vec3 w = dir/HUSK;
	float near = -dot(o,w)/dot(w,w);
	float miss = length(o+w*near);
	float into = sqrt(max(1.0-miss*miss,0.0)/dot(w,w));
	float body = near > 0.0 ? 1.0-smoothstep(1.0-reach.y*2.4,1.0,miss) : 0.0;
	float husk_at = near-into;
	if (body > 0.0) { leave = min(leave,husk_at); }

	vec3 hot = mix(tint,vec3(1.0,0.78,0.12),0.60);
	vec3 deep = tint*mix(vec3(1.0),vec3(tint.r,sqrt(tint.g),tint.b),0.7);
	vec3 light = vec3(0.0);
	float open = 1.0; // what still comes through from behind
	float first = 1e3;
	float s = max(leave-enter,0.0)/20.0;
	for (int i = 0; i < 20 && s > 0.0; i++) {
		float t = enter+s*(float(i)+0.5);
		vec3 p = eye+dir*t;
		float u = clamp(p.z/reach.x,0.0,1.0);
		float f = fire(p,u,turn);
		// thin over the nose, or nothing would be seen of what is burning
		f *= mix(0.30,1.0,smoothstep(-0.5,0.5,p.z));
		if (f > 0.12) { first = min(first,t); }
		float heat = f*exp(-2.6*u);
		float hides = 1.0-exp(-f*s*1.9);
		light += open*hides*mix(deep*0.95,mix(hot,vec3(1.0,0.95,0.62),smoothstep(0.55,1.0,heat))*1.55,smoothstep(0.10,0.75,heat));
		open *= 1.0-hides;
	}
	if (body > 0.0) {
		vec3 h = (o+w*husk_at);
		vec3 n = normalize(h/HUSK);
		float bulge = clamp(-dot(n,dir),0.0,1.0);
		float show = clamp(1.2-reach.y*5.0,0.0,1.0);
		// long plates, split apart along crooked seams that never quite meet
		float round_it = atan(h.y,h.x)+TIME*1.3+0.30*sin(h.z*5.0+turn);
		float ribs = abs(sin(round_it*3.0+0.35*sin(h.z*9.0)));
		float seam = (1.0-smoothstep(0.04,0.30,ribs))*smoothstep(0.20,0.55,length(h.xy))*(0.62+0.38*sin(h.z*7.0+round_it*2.0));
		// the end that meets the air is hot, in patches
		float burnt = smoothstep(0.35,-0.95,h.z)*(0.55+0.45*sin(h.x*8.0+turn)*sin(h.y*7.0+h.z*5.0));
		vec3 husk = vec3(0.012,0.013,0.008)*(0.4+0.9*bulge)*(0.5+0.8*ribs);
		husk += hot*seam*mix(0.35,1.2,show)+vec3(1.0,0.40,0.04)*burnt*burnt*0.9;
		// and the fire behind it lights its edge
		husk += hot*1.3*pow(1.0-bulge,3.0);
		light += open*body*husk;
		open *= 1.0-body;
	}
	vec3 past = at-dir*dot(at,dir);
	float bare = length(past);
	float air = 0.42*exp(-0.95*max(bare-0.8,0.0))*(1.0-smoothstep(0.42*reach.z,0.92*reach.z,bare))*mix(0.6,1.0,haze);
	if (open > 0.995 && air < 0.002) { discard; }
	ALPHA = 1.0-open;
	ALBEDO = light+tint*air*open;
	vec3 lies = body > 0.5 ? eye+dir*husk_at : (first < 1e3 ? eye+dir*first : past);
	vec4 there = PROJECTION_MATRIX*VIEW_MATRIX*MODEL_MATRIX*vec4(lies*swell,1.0);
	DEPTH = there.z/there.w;
}
