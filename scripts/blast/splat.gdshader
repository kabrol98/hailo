shader_type spatial;
render_mode blend_premul_alpha, cull_disabled, depth_draw_never, skip_vertex_transform, shadows_disabled, fog_disabled;
// What a burst sac leaves on the ground for a moment: a splash under it, and spots
// where its drops come down on the edge of the blast. Each is a flat card on the
// slope it hit.
//   colour: tint, opacity   custom: birth, life, seed, look (0 the splash, 1 a spot)
#include "res://scripts/thorn/film.gdshaderinc"
#include "res://scripts/blast/keep.gdshaderinc"
uniform float now;
uniform sampler2D cells : filter_linear_mipmap, repeat_enable;
varying flat vec4 tint;
varying flat vec4 life;   // x: seconds, y: 0..1, z: seed, w: look
varying vec2 quad;

void vertex() {
	float t = now-INSTANCE_CUSTOM.x;
	quad = VERTEX.xz*2.0;
	vec3 p = (MODEL_MATRIX*vec4(VERTEX*step(0.0,t)*step(t,INSTANCE_CUSTOM.y),1.0)).xyz;
	VERTEX = (VIEW_MATRIX*vec4(pulled(p,CAMERA_POSITION_WORLD),1.0)).xyz;
	NORMAL = normalize((VIEW_MATRIX*vec4(normalize(MODEL_MATRIX[1].xyz),0.0)).xyz);
	tint = vec4(COLOR.rgb,COLOR.a*through(-VERTEX.z));
	life = vec4(t,clamp(t/INSTANCE_CUSTOM.y,0.0,1.0),INSTANCE_CUSTOM.z,INSTANCE_CUSTOM.w);
}

void fragment() {
	float t = life.x;
	float s = life.z*6.2832;
	float r = length(quad);
	if (r > 0.98) { discard; }
	float a = atan(quad.y,quad.x)+s;
	// it sinks into the ground all over at once, and the edge goes first
	float dry = smoothstep(0.22,1.0,life.y);
	vec3 weave = texture(cells,quad*0.28+life.z*3.0).rgb;
	// blunt lobes, a few long runs between them, and beads where they pinch off
	float bent = a+0.5*sin(r*3.3+s*3.0)*r;
	float run = pow(0.5+0.5*sin(bent*8.0+2.6*sin(bent*2.0+s)+s),2.0);
	float ray = 0.36+0.13*sin(bent*2.0+s*2.0)+0.09*sin(bent*5.0+s*3.0)+(0.24+0.22*sin(bent+s*5.0))*run;
	ray += 0.07*run*sin(r*22.0+5.0*sin(bent*3.0))*smoothstep(0.45,0.75,r);
	ray *= (1.0-exp(-t*16.0))*0.92;
	ray = min(ray*(1.0+(texture(cells,quad*0.6+life.z*5.0).r-0.4)*0.4),0.96)*(1.0-0.22*dry);
	float body = 1.0-smoothstep(ray*mix(0.86,0.35,dry),ray,r);
	if (life.w > 0.5) {
		// a spot is a spatter: drops that ran together, and single ones round them
		float pool = 0.0;
		for (int i = 0; i < 8; i++) {
			float k = float(i);
			vec4 u = fract(sin(vec4(k,k+3.7,k+9.1,k+5.3)*12.9898+life.z*vec4(78.2,41.7,93.1,57.9))*43758.5453);
			float size = i < 3 ? mix(0.16,0.27,u.z) : mix(0.05,0.13,u.z*u.z);
			vec2 off = quad-vec2(cos(u.x*6.2832),sin(u.x*6.2832))*(i < 3 ? 0.26*u.y : mix(0.40,0.84,u.y));
			pool += size*size/dot(off,off);
		}
		body = smoothstep(0.80,1.05+0.5*dry,pool*(1.0-0.25*dry))*(1.0-smoothstep(0.90,0.97,r));
		ray = 1.4;
	}
	// thick where it was thrown together, for as long as it stands on the ground
	float lip = clamp(smoothstep(ray*0.60,ray*0.95,r)+0.6*smoothstep(0.35,0.1,weave.r),0.0,1.0)*(1.0-smoothstep(0.10,0.34,t));
	vec3 deep = tint.rgb*tint.rgb*0.78+tint.rgb*0.22;
	float hot = exp(-t*mix(8.0,14.0,life.w))*mix(1.0,0.35,life.w);
	ALPHA = clamp(body*mix(0.52,0.82,lip)*(1.0-dry)*tint.a,0.0,1.0)*smoothstep(0.4,1.0,-VERTEX.z);
	if (ALPHA < 0.003) { discard; }
	// alight as it lands, and only as bright as its surroundings after that
	ALBEDO = deep*mix(0.13,0.30,lip)*mix(1.0,0.30,dry)*ALPHA;
	EMISSION = kept((deep*(0.12+0.24*lip)+mix(tint.rgb,vec3(1.0),0.12)*0.8)*hot)*ALPHA;
	NORMAL = normalize(NORMAL+vec3(weave.r-0.5,fract(weave.r*3.0)*0.3-0.15,0.0)*0.8);
	SPECULAR = 0.12*ALPHA;
	ROUGHNESS = 0.34;
}
