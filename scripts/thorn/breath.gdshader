shader_type spatial;
render_mode unshaded, blend_premul_alpha, fog_disabled, depth_draw_never, shadows_disabled, cull_disabled, skip_vertex_transform;
// The cold that pours off Rime's shell: a plume along the arc it has flown,
// torn into streaks, and a glow of cold air behind the ice itself.
// UV.x: across, UV.y: back along the plume. UV2.x: 1 on the glow.
instance uniform float seed;
instance uniform vec3 origin;
instance uniform vec4 aim;   // xyz: where it lands, w: height of the arc
instance uniform float spent; // 0..1 once the ice has burst and nothing feeds the plume
uniform sampler2D streaks : repeat_enable, filter_linear_mipmap;
uniform float haze = 1.0; // as in sac.gdshader
varying vec2 side;
varying float fade;
varying flat float puff;

vec3 path(float k) {
	vec3 p = mix(origin,aim.xyz,k);
	p.y += sin(k*PI)*aim.w;
	return p;
}

void vertex() {
	vec3 here = MODEL_MATRIX[3].xyz;
	vec3 look = here-CAMERA_POSITION_WORLD;
	float pixel = 2.0*length(look)/(abs(PROJECTION_MATRIX[1][1])*VIEWPORT_SIZE.y);
	side = UV;
	puff = UV2.x;
	vec3 view;
	if (UV2.x > 0.5) {
		view = (VIEW_MATRIX*vec4(here+normalize(look)*0.5,1.0)).xyz;
		view.xy += UV*max(1.35,pixel*30.0);
		fade = mix(0.22,1.0,smoothstep(0.006,0.019,pixel))*haze*max(1.0-4.0*spent,0.0);
	} else {
		vec2 span = aim.xz-origin.xz;
		float k = clamp(dot(here.xz-origin.xz,span)/max(dot(span,span),0.01),0.0,1.0);
		float back = min(k,0.17);
		float s = k-mix(0.55*spent,1.0,UV.y)*back;
		vec3 p = path(s);
		vec3 ahead = path(s+0.01)-path(s-0.01);
		vec3 across = normalize(cross(ahead,p-CAMERA_POSITION_WORLD)+vec3(0.0,1e-4,0.0));
		p += across*(UV.x*(0.26+0.74*sqrt(UV.y)+0.5*spent));
		// it is heavier than the air
		p.y -= UV.y*UV.y*0.9+0.8*spent;
		fade = smoothstep(0.0,0.05,back)*(1.0-spent)*(1.0-spent);
		view = (VIEW_MATRIX*vec4(p,1.0)).xyz;
	}
	VERTEX = view;
	NORMAL = vec3(0.0,0.0,1.0);
}

void fragment() {
	if (puff > 0.5) {
		// as round a sac (sac.gdshader)
		float ring = length(side)*3.6;
		ALBEDO = vec3(0.10,0.52,1.0)*0.40*exp(-0.95*max(ring-0.8,0.0))*(1.0-smoothstep(1.6,3.5,ring))*fade;
		ALPHA = 0.0;
	} else {
		float along = side.y;
		vec4 a = texture(streaks,vec2(along*0.62-TIME*0.85+seed,side.x*0.15+seed*3.0));
		vec4 b = texture(streaks,vec2(along*1.35-TIME*1.45,side.x*0.33+seed*5.0)+(a.rg-0.5)*0.10);
		float torn = a.a*0.55+b.a*0.35+(b.b-0.5)*0.9;
		float wisp = smoothstep(0.22+0.42*along+0.25*spent,0.95,torn);
		float round_off = 1.0-smoothstep(0.15,1.0,abs(side.x));
		ALPHA = wisp*round_off*pow(1.0-along,1.15)*fade*0.75;
		ALBEDO = mix(vec3(0.30,0.64,0.98),vec3(0.07,0.30,0.78),along)*(0.55+0.45*b.b)*ALPHA;
	}
}
