shader_type spatial;
render_mode depth_draw_never, shadows_disabled, cull_disabled, skip_vertex_transform;
// The thread of slime behind a lobbed sac. It hangs along the arc the sac has
// already flown, worked out from how it was launched, so nothing has to be
// left behind or updated. UV.x: across, UV.y: back along the thread.
instance uniform vec3 tint = vec3(0.133, 1.0, 0.073);
instance uniform vec3 form;   // x: seed, y: radius of the sac, z: seconds of arc it spans
instance uniform vec3 origin;
instance uniform vec4 launch; // xyz: velocity it left with, w: gravity

varying vec2 side;
varying float wide; // half the strip, in radii of the sac
varying float thin; // half a pixel, in the same
varying float gap;  // from the middle of the sac, in its radii
varying flat float reach; // its length, in the same

// Half the thickness of the slime `s` sac radii behind it: drawn out of the sac
// to a string, with drops of all sizes strung on it and sliding back.
float girth(float back, float s) {
	float half_width = 0.52*exp(-back*15.0)+0.026+0.012*sin(s*3.1+form.x*9.0)+0.006*sin(s*7.7-form.x*31.0);
	for (int i = 0; i < 2; i++) {
		// big ones far apart, then small ones between them, all drawn out along the
		// thread, fat at the end that leads
		float each = i == 0 ? 2.3 : 0.91;
		float t = s/each-TIME*(i == 0 ? 0.9 : 1.4)+form.x*17.0;
		vec2 luck = fract(sin(floor(t)*vec2(12.99,78.23)+form.x*43.0+float(i)*9.0)*vec2(4375.5,2357.1));
		float r = (i == 0 ? 0.165 : 0.085)*mix(0.12,1.0,luck.x*luck.x);
		float x = (fract(t)-mix(0.32,0.68,luck.y))*each/r;
		x /= x < 0.0 ? 1.7 : 4.2;
		float drop = r*pow(max(1.0-x*x,0.0),0.75);
		float h = max(0.05-abs(half_width-drop),0.0)/0.05;
		half_width = max(half_width,drop*smoothstep(0.08,0.22,back))+h*h*0.0125;
	}
	return half_width*(1.0-smoothstep(0.80,1.0,back));
}

void vertex() {
	vec3 here = MODEL_MATRIX[3].xyz;
	vec2 pace = launch.xz;
	float flown = max(dot(here.xz-origin.xz,pace)/max(dot(pace,pace),0.04),0.0);
	vec3 v = launch.xyz-vec3(0.0,launch.w*flown,0.0);
	float s = UV.y*min(form.z,flown);
	reach = length(v)*min(form.z,flown)/form.y;
	vec3 p = here-v*s-vec3(0.0,0.5*launch.w*s*s,0.0);
	vec3 ahead = -(v+vec3(0.0,launch.w*s,0.0));
	// slime falls faster than the sac it came off, and swings as it goes
	p.y -= 6.0*s*s;
	p.x += 1.7*s*sin(s*31.0+form.x*40.0+TIME*3.0)*smoothstep(0.0,0.1,s);
	p.z += 1.7*s*cos(s*27.0+form.x*60.0+TIME*2.6)*smoothstep(0.0,0.1,s);
	vec3 look = p-CAMERA_POSITION_WORLD;
	vec3 across = normalize(cross(ahead,look)+vec3(0.0,1e-4,0.0));
	thin = length(look)/(abs(PROJECTION_MATRIX[1][1])*VIEWPORT_SIZE.y*form.y);
	wide = 0.55*exp(-UV.y*14.0)+0.30+2.0*thin;
	p += across*(UV.x*wide*form.y);
	side = UV;
	gap = length(p-here)/form.y;
	VERTEX = (VIEW_MATRIX*vec4(p,1.0)).xyz;
	NORMAL = normalize((VIEW_MATRIX*vec4(across,0.0)).xyz);
	TANGENT = NORMAL;
}

void fragment() {
	// the outline is worked out here, so the drops are round however few steps
	// the strip has. Never thinner than a pixel.
	float half_width = max(girth(side.y,side.y*reach),thin*1.1*(1.0-smoothstep(0.85,1.0,side.y)));
	float x = side.x*wide;
	float cover = clamp((half_width-abs(x))/(1.6*thin)+0.5,0.0,1.0);
	if (cover <= 0.0) { discard; }
	x = clamp(x/half_width,-1.0,1.0);
	float bulge = sqrt(1.0-x*x);
	NORMAL = normalize(normalize(TANGENT)*x+VIEW*bulge);
	// lit through the middle of a drop, dark at its edge
	vec3 deep = tint*mix(vec3(1.0),tint,0.75);
	float full = smoothstep(0.02,0.16,half_width);
	ALBEDO = deep*0.14+vec3(0.008,0.012,0.004);
	EMISSION = deep*(0.012+(0.13+0.40*full)*bulge*bulge*bulge*bulge*(1.0-0.45*side.y));
	EMISSION += mix(tint,vec3(1.0,1.0,0.2),0.3)*0.26*full*pow(bulge,14.0);
	// and one thin line of sky along its side
	EMISSION += mix(tint,vec3(1.0),0.5)*0.30*full*pow(max(1.0-abs(x+0.42)*4.5,0.0),2.0);
	ROUGHNESS = 0.13;
	SPECULAR = 0.55;
	ALPHA = cover*mix(0.94,0.72,side.y)*smoothstep(0.55,0.90,gap);
}
