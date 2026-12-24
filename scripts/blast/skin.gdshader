shader_type spatial;
render_mode blend_premul_alpha, cull_disabled, depth_draw_never, skip_vertex_transform, shadows_disabled, unshaded, fog_disabled;
// The skin of a sac as it bursts: flung out, stretched thin, torn into holes
// that run together until only strands are left. The mesh is a unit ball.
//   origin: middle   x: the way off the surface   y: how far it gets, life, seed
//   z: floor, how much nearer to the eye it is drawn   colour: tint, opacity   custom: birth, how hot its heart is
#include "res://scripts/blast/keep.gdshaderinc"
uniform float now;
uniform sampler2D cells : filter_linear_mipmap, repeat_enable;
varying flat vec4 tint;
varying flat vec3 life;   // x: 0..1, y: seed, z: heat
varying vec3 way;
varying vec3 out_normal;
varying float height;
varying vec3 inside;       // from the middle of it, in the eye's space, 1 at its full size

void vertex() {
	vec3 form = MODEL_MATRIX[1].xyz;
	float t = (now-INSTANCE_CUSTOM.x)/form.y;
	float k = clamp(t,0.0,1.0);
	vec3 d = normalize(VERTEX);
	way = d;
	float s = form.z*6.2832;
	// thrown out further in some directions than in others: a crown, not a ball
	float far = 0.70+0.28*sin(d.x*4.1+s)*sin(d.z*4.7+s*3.0)+0.20*sin(d.y*5.0+d.x*3.0+s*5.0)+0.17*sin(d.z*9.0-d.x*7.0+s*2.0)
		+0.15*sin(d.x*15.0+d.y*11.0+s*4.0)*sin(d.z*13.0-d.y*9.0+s);
	// at the player's feet one long tatter would be all he sees
	far -= max(far-mix(0.70,1.8,smoothstep(1.8,5.0,distance(MODEL_MATRIX[3].xyz,CAMERA_POSITION_WORLD))),0.0)*0.85;
	float reach = form.x*(0.18+0.82*(1.0-exp(-3.4*k)))*max(far,0.25);
	vec3 off = MODEL_MATRIX[0].xyz;
	vec3 p = MODEL_MATRIX[3].xyz+d*reach+off*reach*0.35-vec3(0.0,1.2*k*k*form.x,0.0);
	height = p.y-MODEL_MATRIX[2].x;
	float on = step(0.0,t)*step(t,1.0);
	vec3 eye = (VIEW_MATRIX*vec4(p,1.0)).xyz;
	vec3 mid = (VIEW_MATRIX*vec4(MODEL_MATRIX[3].xyz,1.0)).xyz;
	VERTEX = mix(mid,eye,on);
	mid = (VIEW_MATRIX*vec4(MODEL_MATRIX[3].xyz+off*reach*0.30,1.0)).xyz;
	inside = (eye*(mid.z/min(eye.z,-0.05))-mid)/form.x;
	VERTEX *= 1.0-min(MODEL_MATRIX[2].y/max(length(mid),0.01),0.5);
	out_normal = (VIEW_MATRIX*vec4(d,0.0)).xyz;
	NORMAL = out_normal;
	tint = vec4(COLOR.rgb,COLOR.a*through(length(mid)));
	life = vec3(k,form.z,INSTANCE_CUSTOM.y);
}

void fragment() {
	float k = life.x;
	// round the ball twice, so that it has no poles to pinch at
	vec3 w = pow(abs(way),vec3(4.0));
	w /= w.x+w.y+w.z;
	float s = life.y*7.0;
	vec4 weave = texture(cells,way.yz*0.34+s)*w.x+texture(cells,way.xz*0.34+s*1.7)*w.y+texture(cells,way.xy*0.34+s*2.3)*w.z;
	float hole = weave.r;             // 0 on a strand, 1 in the middle of a cell
	float tear = 0.98-1.02*smoothstep(0.0,0.62,k);
	float film = 1.0-smoothstep(tear-0.05,tear,hole);
	// torn open, spent, under the ground, or so close to the eye that it is in the way
	float there = film*tint.a*(1.0-smoothstep(0.55,1.0,k))*smoothstep(-0.03,0.10,height)*smoothstep(0.35,1.1,-VERTEX.z);
	if (there < 0.004) { discard; }
	float lip = film*smoothstep(tear-0.26,tear-0.04,hole);
	float strand = 1.0-smoothstep(0.02,0.16,hole);
	float edge = 1.0-abs(normalize(out_normal).z);
	vec3 deep = tint.rgb*tint.rgb*0.78+tint.rgb*0.22;
	float hot = exp(-k*5.0);
	// thick here and thin there, darker where it is folded
	float fold = texture(cells,way.xz*0.9+way.y*0.5+s*0.6).r;
	// it is wet: the way the crumpled sheet really faces, creased by its own folds
	vec3 face = normalize(cross(dFdx(VERTEX),dFdy(VERTEX)));
	face *= sign(face.z);
	face = normalize(face+0.55*vec3(dFdx(fold),dFdy(fold),0.0)/max(length(fwidth(VERTEX))*3.0,1e-4)*0.12);
	vec3 sky = (VIEW_MATRIX*vec4(0.0,1.0,0.0,0.0)).xyz;
	float lit = 0.5+0.5*dot(face,sky);
	float gloss = pow(max(dot(face,normalize(sky+vec3(0.25,0.0,0.75))),0.0),26.0);
	vec3 light = deep*(0.08+0.30*fold*lit+0.62*lit*lit*edge+0.40*strand)+mix(tint.rgb,vec3(1.0),0.15)*(0.55*lip+0.35*hot*edge*fold);
	light += mix(tint.rgb,vec3(1.0),0.55)*gloss*0.55*(0.4+0.6*fold);
	// the heart of it, still alight, through the film
	float heart = exp(-dot(inside.xy,inside.xy)*mix(22.0,9.0,k))*exp(-k*5.5)*life.z;
	light = mix(light,vec3(0.0),min(heart,1.0)*0.6)+mix(tint.rgb,vec3(1.0,0.74,0.20),0.80*min(heart,1.0))*heart*(1.5+1.2*fold);
	ALPHA = there*clamp(0.14+0.30*fold+0.34*edge+0.55*lip+0.45*strand+0.5*gloss+0.7*heart,0.0,1.0);
	ALBEDO = kept(light)*ALPHA;
	if (ALPHA < 0.003) { discard; }
}
