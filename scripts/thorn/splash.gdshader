shader_type spatial;
render_mode unshaded, depth_draw_never, shadows_disabled, cull_disabled, skip_vertex_transform;
// What a shot does when it lands: a crown of drops thrown off the surface and
// a wet star on it. +Y is the surface normal. UV: across the quad, UV2.x: which
// quad, UV2.y: 1 for the star. COLOR: random values fixed in the mesh.
instance uniform vec3 tint = vec3(1.0, 0.033, 0.522);
instance uniform vec4 form = vec4(5.0, 9.8, 0.05, 0.0); // speed, gravity, size of a drop, seed
instance uniform vec2 age; // x: seconds since it landed, y: how long it lasts
// 1: sparks off a shot of the Arc Caster's: thin, straight and gone at once
uniform float dry = 0.0;
varying vec2 quad;
varying flat vec4 wet; // x: life left, y: 1 for the star, z: heat, w: spin

void vertex() {
	float t = age.x;
	float k = clamp(t/max(age.y,0.01),0.0,1.0);
	mat3 frame = mat3(normalize(MODEL_MATRIX[0].xyz),normalize(MODEL_MATRIX[1].xyz),normalize(MODEL_MATRIX[2].xyz));
	vec3 here = MODEL_MATRIX[3].xyz;
	quad = UV;
	float turn = form.w*6.2832;
	if (UV2.y > 0.5) {
		float r = form.z*(2.0+5.5*(1.0-exp(-t*34.0)));
		vec2 c = vec2(UV.x*cos(turn)-UV.y*sin(turn),UV.x*sin(turn)+UV.y*cos(turn));
		VERTEX = (VIEW_MATRIX*vec4(here+frame*vec3(c.x*r,0.012,c.y*r),1.0)).xyz;
		if (dry > 0.5) {
			// nothing wet, only the flash, and that faces you
			VERTEX = (VIEW_MATRIX*vec4(here+frame*vec3(0.0,0.05,0.0),1.0)).xyz*0.98+vec3(UV*form.z*5.5*(0.35+0.65*exp(-t*22.0)),0.0);
		}
		wet = vec4(1.0-k,1.0,exp(-t*30.0),turn);
		wet.x *= smoothstep(0.5,1.2,distance(here,CAMERA_POSITION_WORLD));
	} else {
		float a = UV2.x*2.39996+turn;
		float up = mix(0.16,0.95,COLOR.r*COLOR.r);
		float flat_out = sqrt(1.0-up*up);
		float speed = form.x*mix(1.9,0.55,COLOR.b*COLOR.b)*mix(0.45,1.0,COLOR.g)*(1.0+1.8*dry);
		vec3 v = frame*(vec3(cos(a)*flat_out,up,sin(a)*flat_out)*speed);
		float drag = (1.0-exp(-t*3.2))/3.2;
		vec3 p = here+v*drag+vec3(0.0,-0.5*form.y*t*t,0.0)*(1.0-dry);
		vec3 now = v*exp(-t*3.2)-vec3(0.0,form.y*t,0.0)*(1.0-dry);
		// a few fat drops and a spray of fine ones
		float size = form.z*mix(0.16,1.0,COLOR.b*COLOR.b*COLOR.b)*(1.0-k*k*0.85);
		vec3 look = p-CAMERA_POSITION_WORLD;
		float away = length(look);
		look /= away;
		// a shot that hits the player bursts in their face: keep the drops small
		size = min(size,away*0.011)*mix(1.0,0.30,dry);
		// a spark is a line, and must not break up into dots
		size = max(size,1.6*dry*away/(abs(PROJECTION_MATRIX[1][1])*VIEWPORT_SIZE.y));
		now *= min(1.0,away*0.5);
		vec3 ahead = normalize(now-look*dot(now,look)+vec3(0.0,1e-4,0.0));
		vec3 across = normalize(cross(look,ahead));
		// nor may one be drawn out into a petal across the view
		float run = length(now)*mix(0.011,0.014*(1.0-k),dry);
		p += across*(UV.x*size)+ahead*(UV.y*(size+mix(min(run,away*0.03),run,dry)));
		VERTEX = (VIEW_MATRIX*vec4(p,1.0)).xyz;
		wet = vec4((1.0-k)*smoothstep(0.2,0.7,away),0.0,exp(-t*14.0),turn);
	}
	NORMAL = vec3(0.0,0.0,1.0);
}

void fragment() {
	vec3 deep = tint*tint*0.78+tint*0.22;
	float r = length(quad);
	if (wet.y > 0.5 && dry > 0.5) {
		ALBEDO = mix(tint,vec3(1.0),0.65*exp(-r*r*20.0))*mix(1.2,6.0,exp(-r*r*16.0));
		ALPHA = clamp((exp(-r*r*5.0)-0.01)*1.3,0.0,1.0)*(1.0-r*r)*sqrt(wet.z)*smoothstep(0.45,0.85,wet.x);
	} else if (wet.y > 0.5) {
		float a = atan(quad.y,quad.x)+wet.w;
		// a splat thrown to one side, blunt lobes with a few long runs between them,
		// each run bent a little and none like the next
		float bent = a+0.5*sin(r*5.0+wet.w*3.0)*r;
		float run = pow(0.5+0.5*sin(bent*7.0+2.6*sin(bent*2.0+wet.w)+wet.w),2.0);
		float ray = 0.36+0.12*sin(bent*2.0+wet.w*2.0)+0.07*sin(bent*5.0+wet.w*3.0)
			+(0.20+0.20*sin(bent+wet.w*5.0))*run*(0.6+0.4*sin(bent*3.0-wet.w));
		// and its end pinched off into beads
		ray += 0.09*run*sin(r*30.0+5.0*sin(bent*3.0))*smoothstep(0.38,0.6,r);
		float body = 1.0-smoothstep(ray*0.86,ray,r);
		float lip = smoothstep(ray*0.45,ray*0.85,r);
		ALBEDO = deep*(0.16+0.42*lip*lip)+mix(tint,vec3(1.0),0.12)*1.1*wet.z;
		ALPHA = body*mix(0.45,0.85,lip)*smoothstep(0.0,0.6,wet.x);
	} else {
		// a drop: blunt ahead, drawn out behind, lit through the middle
		float taper = mix(mix(0.35,1.0,dry),1.0,smoothstep(-1.0,0.55,quad.y));
		float x = abs(quad.x)/taper;
		float d = length(vec2(x,quad.y));
		ALBEDO = deep*(0.4+0.6*(1.0-d))+mix(tint,vec3(1.0),0.4)*(0.25+1.2*wet.z)*(1.0-smoothstep(0.0,0.45,d));
		ALBEDO = mix(ALBEDO,mix(tint,vec3(1.0),0.15+0.55*wet.x)*mix(0.9,2.6,wet.x),dry);
		ALPHA = (1.0-smoothstep(0.8,1.0,d))*smoothstep(0.0,0.35,wet.x);
	}
}
