shader_type spatial;
render_mode cull_back;
// Rime's shell: a splinter of old ice, turning end over end. The breaks are
// real facets. COLOR.r: frost ground into the root of each splinter,
// COLOR.g: a value of its own for every facet.
instance uniform float seed;
// x: seconds since it burst, y: how long the pieces last, 0 for a whole one.
// COLOR.b then says which piece a corner is of, and each flies its own way.
instance uniform vec2 burst;
uniform sampler2D flaws : repeat_enable, filter_linear_mipmap;
uniform vec3 tint = vec3(0.17, 0.62, 1.0);
varying vec3 at;
varying flat float far_off;
varying flat float held; // 1 while the heart is still in it

void vertex() {
	float unit = length(MODEL_MATRIX[0].xyz);
	float pixel = 2.0*distance(MODEL_MATRIX[3].xyz,CAMERA_POSITION_WORLD)/(abs(PROJECTION_MATRIX[1][1])*VIEWPORT_SIZE.y);
	at = VERTEX;
	far_off = smoothstep(0.02,0.09,pixel/unit);
	float a = TIME*5.6+seed*6.2832;
	float b = TIME*2.1+seed*11.0;
	mat3 end = mat3(vec3(1.0,0.0,0.0),vec3(0.0,cos(a),sin(a)),vec3(0.0,-sin(a),cos(a)));
	mat3 yaw = mat3(vec3(cos(b),0.0,-sin(b)),vec3(0.0,1.0,0.0),vec3(sin(b),0.0,cos(b)));
	mat3 turn = yaw*end;
	held = 1.0;
	if (burst.y > 0.0) {
		held = 0.0;
		vec4 luck = fract(sin((COLOR.b*7.3+seed)*vec4(127.1,311.7,74.7,269.5))*4375.5);
		float up = mix(2.2,7.5,luck.x);
		float down = 2.0*up/16.0; // lands, slides a little and lies there
		float t = min(burst.x,down);
		float slid = 1.0-exp(-max(burst.x-down,0.0)*9.0);
		float out_at = mix(2.2,6.2,luck.y)*(t+0.05*slid);
		float way = (COLOR.b+0.06*luck.z)*6.2832*5.0;
		a = (t*mix(9.0,22.0,luck.z)+luck.w)*(luck.w > 0.5 ? 1.0 : -1.0);
		vec3 u = normalize(vec3(luck.x-0.5,0.4,luck.w-0.5));
		VERTEX = VERTEX*cos(a)+cross(u,VERTEX)*sin(a)+u*dot(u,VERTEX)*(1.0-cos(a));
		NORMAL = NORMAL*cos(a)+cross(u,NORMAL)*sin(a)+u*dot(u,NORMAL)*(1.0-cos(a));
		VERTEX *= 1.0-smoothstep(0.55,1.0,burst.x/burst.y);
		VERTEX += vec3(cos(way)*out_at,up*t-8.0*t*t+0.05,sin(way)*out_at)/unit;
	} else {
		VERTEX = turn*VERTEX*clamp(9.0*pixel/unit,1.0,2.4);
		NORMAL = turn*NORMAL;
	}
}

void fragment() {
	vec4 crack = texture(flaws,at.xy*0.62+at.z*0.31+seed);
	// flaws at two depths under the face, sliding as it turns
	vec4 near = texture(flaws,at.xy*0.43+at.z*0.23-VIEW.xy*0.09+seed);
	vec4 far = texture(flaws,at.yz*0.27+at.x*0.37-VIEW.xy*0.21-seed);
	float facing = clamp(dot(NORMAL,VIEW),0.0,1.0);
	float rim = pow(1.0-facing,2.4);
	vec3 out_line = vec3(UV,UV2.x)/max(fwidth(vec3(UV,UV2.x)),vec3(1e-4));
	float side = min(out_line.x,min(out_line.y,out_line.z));
	float inner = min(UV.x,min(UV.y,UV2.x));
	float chipped = 1.0-smoothstep(0.0,0.03+0.11*crack.b*crack.b,inner);
	// an edge catches the light only where it has chipped, and never all of it
	float edge = chipped*smoothstep(0.30,0.52,crack.b)+0.45*(1.0-smoothstep(0.4,1.3,side))*smoothstep(0.28,0.45,far.b);
	edge = clamp(edge,0.0,1.0);
	float frost = clamp(COLOR.r*1.15+(crack.b-0.42)*1.3,0.0,1.0);
	float vein = near.a+0.5*far.a;
	vec3 clear = mix(vec3(0.001,0.012,0.075),vec3(0.003,0.060,0.260),COLOR.g*0.6+0.5*far.b);
	ALBEDO = mix(clear,vec3(0.15,0.38,0.70),max(frost*0.40,edge*0.7));
	// the cold light it holds: deep in the thick of it, hard on a facet that
	// swings round to face you
	float flare = pow(clamp(facing*1.02,0.0,1.0),26.0)*COLOR.g;
	EMISSION = tint*(0.04+0.20*COLOR.g*COLOR.g+0.22*rim+0.36*vein)*(1.0-0.5*frost)+vec3(0.30,0.72,1.0)*(edge*0.45+flare*2.6);
	// and the heart Rime put in it, which is what you see coming
	vec3 dir = -VIEW;
	vec3 heart_at = (VIEW_MATRIX*vec4(MODEL_MATRIX[3].xyz,1.0)).xyz;
	vec3 miss = (heart_at-dir*dot(heart_at,dir))/length(MODEL_MATRIX[0].xyz);
	float heart = exp(-dot(miss,miss)*4.2)*held;
	EMISSION += mix(tint*vec3(0.3,0.7,1.0),vec3(0.40,0.85,1.0),heart*heart)*heart*(0.45+1.1*vein+0.8*facing*COLOR.g+0.9*far_off)*(1.0-0.4*frost);
	// the last of it hot enough to bloom, so that it is seen from across the valley
	EMISSION += vec3(0.22,0.66,1.0)*exp(-dot(miss,miss)*mix(26.0,13.0,far_off))*mix(3.0,7.0,far_off)*held;
	ROUGHNESS = mix(0.05,0.55,max(frost,edge*0.7));
	SPECULAR = 0.32;
}
