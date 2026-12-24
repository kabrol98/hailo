shader_type spatial;
render_mode unshaded, cull_front, blend_premul_alpha, depth_draw_never, shadows_disabled, fog_disabled;
// A fired bolt: a hot heart in a wet film that the air tears off behind it in
// tongues.
instance uniform vec3 tint = vec3(1.0, 0.033, 0.522);
#include "res://scripts/thorn/bolt.gdshaderinc"

float melt(float a, float b, float k) {
	float h = max(k-abs(a-b),0.0)/k;
	return min(a,b)-h*h*k*0.25;
}

// Folds that spiral back over the head, and leave its nose smooth.
float folds(vec3 p, float turn) {
	float a = atan(p.y,p.x);
	float one = sin(1.5*a+p.z*1.3-TIME*14.5+turn);
	return mix(0.35,1.25-2.4*sqrt(one*one+0.012)+0.55*sin(5.0*a-p.z*4.1-TIME*43.0+turn*2.0),smoothstep(0.12,0.46,length(p.xy)));
}

float sheath(vec3 p, float turn) {
	float head = length(vec3(p.xy,p.z*(p.z < 0.0 ? 0.98 : 0.46)))-0.66;
	if (head < 0.5) {
		head -= 0.17*folds(p,turn)*smoothstep(-0.70,0.45,p.z)*min(length(p.xy)*2.0,1.0);
	}
	float drawn = 1e3;
	for (int i = 0; i < 3; i++) {
		float k = float(i);
		float far = reach.x*(1.0-0.21*k);
		float u = clamp(p.z/far,0.0,1.0);
		float b = 2.094*k+turn+p.z*(0.52-0.13*k)-TIME*(9.1+2.3*k);
		vec2 out_ward = vec2(cos(b),sin(b));
		// each opens out behind the head and is sucked in again, whipping
		float w = sqrt(u);
		float lean = 0.42+2.96*w*(1.0-w)+0.30*u*sin(p.z*1.05-TIME*27.0+turn*(2.0+k));
		float pull = sin(p.z*(1.55+0.37*k)-TIME*(39.0+6.0*k)+turn*(3.0+k))
			+0.7*sin(p.z*(3.7+0.6*k)-TIME*(67.0+9.0*k)+turn*(7.0+k));
		float girth = mix(0.50,0.045,mix(w,u,0.24))*(1.0+(0.10+0.72*u)*pull);
		vec2 off = p.xy-out_ward*lean;
		// a flap of film, not a rope: broad round the axis and thin away from it
		vec2 flat_off = vec2(dot(off,out_ward)*1.75,dot(off,vec2(-out_ward.y,out_ward.x))*0.80);
		float past = max(p.z-far,0.0)+max(-p.z,0.0);
		drawn = min(drawn,length(vec3(flat_off,past))-girth);
	}
	return melt(head,drawn,0.42);
}

void fragment() {
	vec3 dir = normalize(at-eye);
	float turn = form.y*6.2832;
	float nearest = 1e3;
	bool met = false;
	// only the stretch of the ray close to the axis, from nose to tail, can meet
	// anything
	float across = max(dot(dir.xy,dir.xy),1e-6);
	float mid = -dot(eye.xy,dir.xy)/across;
	vec2 clear = eye.xy+dir.xy*mid;
	float half_way = sqrt(max(2.4-dot(clear,clear),0.0)/across);
	vec2 ends = (vec2(-0.85,reach.x+0.3)-eye.z)/(abs(dir.z) > 1e-4 ? dir.z : 1e-4);
	float enter = max(max(mid-half_way,min(ends.x,ends.y)),0.0);
	float limit = min(mid+half_way,max(ends.x,ends.y))-enter;
	vec3 p = eye+dir*enter;
	vec3 brush = p;
	for (int i = 0; i < 28 && limit > 0.0; i++) {
		float d = sheath(p,turn);
		if (d < nearest) { nearest = d; brush = p; }
		if (d < 0.018) { met = true; break; }
		float s = max(d*0.56,0.04);
		p += dir*s;
		limit -= s;
	}
	float edge = met ? 1.0 : clamp(1.0-nearest/max(reach.y*1.2,0.02),0.0,1.0);
	// the light it throws into the air round its head
	vec3 past_head = at-dir*dot(at,dir);
	float bare = length(past_head);
	float air = 0.34*exp(-0.95*max(bare-0.8,0.0))*(1.0-smoothstep(0.42*reach.z,0.92*reach.z,bare));
	air *= mix(0.50,1.0,smoothstep(0.03,0.10,reach.y))*mix(0.55,1.0,haze);
	if (edge <= 0.0 && air < 0.002) { discard; }
	float gone = clamp(brush.z/reach.x,0.0,1.0);
	vec3 n = -dir;
	if (met) {
		vec2 e = vec2(0.04,-0.04);
		n = normalize(e.xyy*sheath(p+e.xyy,turn)+e.yyx*sheath(p+e.yyx,turn)+e.yxy*sheath(p+e.yxy,turn)+e.xxx*sheath(p+e.xxx,turn));
	}
	float facing = clamp(-dot(n,dir),0.0,1.0);
	// how much of the pattern a pixel can still hold
	float show = clamp(1.15-reach.y*7.0,0.0,1.0);
	float a = atan(brush.y,brush.x);
	// the lines all run to the point of the nose, and have to be gone before it
	float off_nose = smoothstep(0.26,0.72,length(brush.xy));
	float fold = smoothstep(-1.0,1.2,folds(brush,turn));
	// filaments run back along the film
	float thread = abs(sin(a*3.5+brush.z*0.75+1.3*sin(brush.z*1.9-TIME*31.0+turn)+turn*4.0-TIME*6.0));
	thread = pow(1.0-thread,3.0)*show*off_nose;
	float fine = 0.5+0.5*sin(a*9.0-brush.z*1.1+2.0*sin(brush.z*2.7+turn)+TIME*17.0);
	fine = mix(1.0,0.72+0.42*fine*fine,clamp(1.0-reach.y*20.0,0.0,1.0)*off_nose);
	float heat = exp(-max(brush.z,0.0)*0.42);
	// saturated past the tint, or the tone mapper turns it to pastel
	vec3 deep = tint*mix(vec3(1.0),vec3(tint.r,sqrt(tint.g),tint.b),0.7);
	vec3 light = deep*mix(0.10,0.52,mix(0.65,fold,show))*mix(0.45,1.0,facing)*mix(1.0,1.45,heat)*fine;
	light += mix(deep,mix(tint,vec3(1.0),0.16),heat)*thread*(0.30+0.95*heat);
	light += deep*0.50*pow(1.0-facing,2.0)*(1.0-0.6*gone);
	// the heart, a drop drawn out behind the nose: the ray's closest pass to it
	vec3 inner = met ? refract(dir,n,0.93) : dir;
	float run = clamp(-dot(brush.xy,inner.xy)/max(dot(inner.xy,inner.xy),0.003),0.0,4.5);
	vec3 q = brush+inner*run;
	float off = length(vec3(q.xy,min(q.z+0.10,0.0)+max(q.z-0.20,0.0)*0.33));
	off = min(off,length(cross(brush-vec3(0.0,0.0,0.05),inner)));
	// going away from you, it burns through the tail behind it
	off = mix(off,min(off,bare*1.1),smoothstep(0.75,0.97,-dir.z));
	float beat = 0.86+0.14*sin(TIME*47.0+turn*5.0);
	// never thinner than a pixel, so a bolt far off still has its spark
	float core = max(0.165,reach.y*1.5);
	float heart = exp(-off*off/(core*core))*beat;
	float glow = exp(-off*off/(core*core*mix(8.0,6.0,show)));
	light += tint*glow*1.9+mix(tint,vec3(1.0),0.30)*heart*mix(18.0,13.0,show);
	// it is wet: a hard glint of whatever light comes from above
	vec3 up = normalize(vec3(0.3,1.0,0.2)*mat3(MODEL_MATRIX));
	light += met ? mix(tint,vec3(1.0),0.6)*0.8*pow(max(dot(n,normalize(up-dir)),0.0),56.0)*(1.0-gone)*show : vec3(0.0);
	// the film is thin where it is stretched flat, and thick in its folds and rims
	float thick = max(max(1.0-facing*facing,thread),max(heat,0.7*(1.0-fold)));
	ALPHA = clamp(edge*mix(1.0,mix(0.42,0.92,thick),smoothstep(0.05,0.35,gone)*show),0.0,1.0);
	ALBEDO = light*ALPHA;
	// where the film is torn the heart shows through the hole
	float open = 1.0-ALPHA;
	float spark = exp(-bare*bare/(core*core*1.5))*beat;
	ALBEDO += (tint*1.3*exp(-bare*bare*6.5)+mix(tint,vec3(1.0),0.30)*spark*mix(18.0,13.0,show))*open;
	ALPHA = max(ALPHA,spark*open);
	ALBEDO += tint*air*(1.0-ALPHA);
	// its light lies over what is near it, so the ground it skims does not cut it off
	vec3 lies = edge > 0.0 ? brush : past_head-dir*min(1.2,0.5*length(past_head-eye));
	vec4 there = PROJECTION_MATRIX*VIEW_MATRIX*MODEL_MATRIX*vec4(lies*swell,1.0);
	DEPTH = there.z/there.w;
}
