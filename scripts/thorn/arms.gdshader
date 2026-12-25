shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// The Brood Launcher and the Hive Lance (docs/art/arms), in the hand and on the
// ground. Everything that moves in them is worked out here from `state` and
// `eggs`, so one mesh and one material serve every copy.
// form: object-space normal, openness. colour: what it is made of, light from
// inside. finish: roughness, metal, clearness, wetness.
uniform sampler2D form : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D colour : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D finish : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D grain : filter_linear_mipmap_anisotropic, repeat_enable;
// its colour where the light is faint, and where it is strong
uniform vec3 deep = vec3(0.20, 0.55, 0.005);
uniform vec3 hot = vec3(0.85, 1.15, 0.22);
// 0: the launcher, a sac of eggs. 1: the lance, a lit core and three lenses.
uniform float lance = 0.0;
// what hangs in the sac, or the lenses: middle and radius
uniform vec4 hearts[6];
// where an egg rests: still inside, the three places in the groove, swallowed
uniform vec4 slots[5];
// x: how far it is charged. y: seconds since it fired. z: how much is left in
// it, 0..1, more on the ground. w: its own clock, or below 0 to go by the world's
instance uniform vec4 state = vec4(0.0, 9.0, 1.0, -1.0);
// x: how far the eggs have moved up, 0..1. y: how many it holds
instance uniform vec2 eggs = vec2(0.0, 3.0);

varying vec3 at;
varying flat vec3 eye;
varying flat vec4 heart;   // of an egg: its middle and radius
varying flat float clock;
varying float along;       // of the lance: 0 at the tail, 1 at the muzzle
varying flat mat3 to_view;
varying vec3 smooth_n;

const float BORE = 0.010;

vec4 slot(float s) {
	int i = int(clamp(floor(s), 0.0, 3.0));
	float t = s-float(i);
	vec4 a = slots[max(i-1, 0)];
	vec4 b = slots[i];
	vec4 c = slots[i+1];
	vec4 d = slots[min(i+2, 4)];
	return 0.5*(2.0*b+t*((c-a)+t*((2.0*a-5.0*b+4.0*c-d)+t*(3.0*b-a-3.0*c+d))));
}

void vertex() {
	smooth_n = NORMAL;
	clock = state.w < 0.0 ? TIME+dot(MODEL_MATRIX[3].xyz, vec3(1.7, 0.3, 2.3)) : state.w;
	along = CUSTOM0.w;
	heart = vec4(0.0);
	float shot = exp(-state.y*15.0);
	if (CUSTOM1.w > 0.5) {
		float s = CUSTOM1.w-1.0;
		float held = eggs.y+(eggs.x > 0.0 ? 1.0 : 0.0);
		vec4 c = slot(s+eggs.x);
		// squeezed as it is pushed along, and it trembles when the gun goes off
		float push = sin(eggs.x*3.14159);
		float beat = pow(max(sin(clock*2.1-s*0.9), 0.0), 8.0);
		vec3 v = CUSTOM0.xyz*c.w*vec3(1.0-0.10*push, 1.0-0.10*push, 1.0+0.14*push)*(1.0+0.018*beat);
		c.y += 0.0022*shot*sin(state.y*70.0+s*2.0);
		VERTEX = 3.0-s < held-0.01 ? c.xyz+v : c.xyz;
		heart = vec4(c.xyz, 0.026*c.w);
	} else if (lance < 0.5) {
		float breath = 0.5+0.5*sin(clock*1.7);
		VERTEX += CUSTOM0.xyz*(breath*state.z-1.6*shot);
		vec3 off = normalize(vec3(VERTEX.x, VERTEX.y-BORE, 1e-4));
		// the lips are thrown open and close again. Then the next egg goes down
		float lips = exp(-pow((VERTEX.z+0.445)/0.045, 2.0));
		float crop = exp(-pow((VERTEX.z+0.36)/0.05, 2.0));
		float down = smoothstep(0.35, 1.0, eggs.x);
		float gulp = exp(-pow((VERTEX.z+mix(0.17, 0.36, down))/0.030, 2.0))*smoothstep(0.30, 0.50, eggs.x)*step(0.5, eggs.y);
		float loaded = eggs.x > 0.0 || eggs.y < 0.5 ? 0.0 : 1.0;
		float swell = 0.0065*lips*shot*cos(state.y*22.0)-0.0050*crop*shot+0.0095*gulp+0.0014*crop*loaded*(0.6+0.4*breath);
		VERTEX += off*swell*CUSTOM0.w;
	} else {
		// the charge draws it tight from the tail to the end
		float drawn = smoothstep(along*0.55, along*0.55+0.45, state.x);
		VERTEX += CUSTOM0.xyz*(drawn+0.10*sin(clock*1.3)*(1.0-drawn)-0.35*shot*cos(state.y*40.0));
	}
	at = VERTEX;
	eye = (inverse(MODEL_MATRIX)*vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
	to_view = mat3(VIEW_MATRIX*MODEL_MATRIX);
}

// A larva curled up in `c`, against the light behind it, along the line of sight.
// x: the light, y: how much of the larva is in the way of it.
vec2 larva(vec3 p, vec3 d, vec4 c, float turn) {
	vec3 o = (p-c.xyz)/c.w;
	vec3 miss = o-d*dot(o, d);
	float lit = exp(-dot(miss, miss)*1.5);
	vec3 across = normalize(cross(d, vec3(0.36, 0.80, 0.48)));
	vec2 q = 1.55*vec2(dot(miss, across), dot(miss, cross(d, across)));
	q = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn)))*q;
	float a = atan(q.y, q.x);
	float u = a*0.1592+0.5;
	// a grub: drawn out to a tail that tucks in under the head, in soft rolls
	float rolls = abs(sin(a*5.5));
	float girth = mix(0.02, 0.20, smoothstep(0.08, 0.80, u))+0.016*rolls;
	float mid = 0.27+0.17*u;
	float side = length(q)-mid;
	float body = (1.0-smoothstep(-0.05, 0.05, abs(side)-girth))*smoothstep(0.08, 0.16, u)*(1.0-smoothstep(0.955, 0.965, u));
	// light gets through between its rolls, and along its thin belly
	body *= 0.80+0.20*smoothstep(0.0, 0.45, rolls)-0.25*smoothstep(0.02, -0.16, side);
	vec2 head = q-vec2(0.42, 0.06);
	body = max(body, 1.0-smoothstep(0.17, 0.26, length(head*vec2(1.0, 0.85))));
	// its eye takes the light
	body *= 1.0-0.85*exp(-dot(head-vec2(0.05, -0.07), head-vec2(0.05, -0.07))*900.0);
	return vec2(lit, body);
}

void fragment() {
	vec4 f = texture(form, UV);
	vec4 c = texture(colour, UV);
	vec4 m = texture(finish, UV);
	vec3 n = normalize(f.rgb*2.0-1.0);
	vec3 side = abs(n)*abs(n)*abs(n);
	side /= side.x+side.y+side.z;
	vec4 gx = texture(grain, at.yz*9.0);
	vec4 gy = texture(grain, at.zx*9.0);
	vec4 gz = texture(grain, at.xy*9.0);
	vec4 g = gx*side.x+gy*side.y+gz*side.z;
	vec2 dx = (gx.rg-0.5)*side.x;
	vec2 dy = (gy.rg-0.5)*side.y;
	vec2 dz = (gz.rg-0.5)*side.z;
	// and the finer grain that shows when it is held to the eye
	vec4 kx = texture(grain, at.yz*37.0);
	vec4 ky = texture(grain, at.zx*37.0);
	vec4 kz = texture(grain, at.xy*37.0);
	vec4 k = kx*side.x+ky*side.y+kz*side.z;
	float fine = mix(0.6, 0.3, lance);
	dx += fine*(kx.rg-0.5)*side.x;
	dy += fine*(ky.rg-0.5)*side.y;
	dz += fine*(kz.rg-0.5)*side.z;
	float clear = m.b;
	// the shell of the lance is like a beetle's: polished, its shine has its own
	// colour, and the sky does not turn it grey where one looks along it
	float beetle = lance*(1.0-clear)*(1.0-m.g);
	n = normalize(mix(n, normalize(smooth_n), 0.20*beetle));
	n = normalize(n+vec3(dy.y+dz.x, dx.x+dz.y, dx.y+dy.x)*mix(mix(0.42, 0.22, beetle), 0.10, clear));
	float open = f.a;
	// the eggs and the lenses are round, whatever their triangles and texels say
	vec4 ball = heart;
	vec3 round_it = vec3(0.92, 0.88, 1.15);
	float nth = 0.0;
	if (lance > 0.5 && clear > 0.02) {
		for (int i = 0; i < 3; i++) {
			if (distance(at, hearts[i].xyz) < hearts[i].w*1.35) { ball = hearts[i]; nth = float(i); }
		}
		round_it = vec3(0.90, 0.92, 1.18);
	}
	vec3 on = at;
	// light bends at the form of a thing, not at every vein on it
	vec3 glass = normalize(mix(n, normalize(smooth_n), 0.75));
	if (ball.w > 0.0) {
		vec3 v = normalize((at-ball.xyz)/round_it);
		on = ball.xyz+v*round_it*ball.w;
		glass = normalize(v/round_it);
		if (lance > 0.5) { clear = smoothstep(0.90, 0.96, length((at-ball.xyz)/round_it)/ball.w)*(1.0-smoothstep(1.03, 1.07, length((at-ball.xyz)/round_it)/ball.w)); }
		n = normalize(mix(n, glass, clear*mix(0.55, 1.0, lance)));
	}
	NORMAL = normalize(to_view*n);
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float rim = pow(1.0-facing, 3.0);
	float life = state.z;
	float shot = exp(-state.y*7.0);
	vec3 ray = normalize(at-eye);
	vec3 into = refract(ray, glass, 0.80);
	float light = 0.0;     // through the clear parts
	float dark = 0.0;
	float power = 0.0;     // of what shines through the rest
	if (lance < 0.5) {
		float breath = 0.5+0.5*sin(clock*1.7);
		power = life*(0.65+0.35*breath)+0.9*shot;
		if (heart.w > 0.0) {
			vec2 one = larva(on, into, heart, 0.35*sin(clock*0.8+heart.z*40.0)+heart.z*30.0);
			light = 0.03+0.98*one.x;
			dark = 0.985*one.y;
			power = (0.80+0.20*breath)*max(life, 1.0);
		} else if (clear > 0.02) {
			light = 0.02;
			for (int i = 0; i < 6; i++) {
				vec2 one = larva(at, into, hearts[i], 0.6*sin(clock*0.6+float(i)*2.0)+float(i)*1.7);
				light += 0.95*one.x*one.x;
				dark = max(dark, one.y*0.98);
			}
		}
	} else {
		float reach = state.x*1.25;
		float drawn = smoothstep(along-0.22, along+0.02, reach)*step(0.001, state.x);
		float front = exp(-pow((along-reach)*9.0, 2.0))*step(0.001, state.x);
		float idle = 0.75+0.25*sin(clock*1.6-along*9.0);
		power = life*(0.55*idle+0.85*drawn)+1.1*front+1.1*shot;
		if (clear > 0.02) {
			if (ball.w > 0.0) {
				vec3 o = (on-ball.xyz)/ball.w;
				c = vec4(0.016, 0.010, 0.030, mix(c.a, 1.0, clear));
				m.r = mix(m.r, 0.12, clear);
				vec3 miss = o-into*dot(o, into);
				vec3 across = normalize(cross(into, vec3(0.0, 1.0, 0.02)));
				vec2 q = vec2(dot(miss, across), dot(miss, cross(into, across)));
				float r = length(q);
				float turn = atan(q.x, q.y);
				float full = smoothstep(nth*0.30, nth*0.30+0.30, state.x);
				// an iris of fibres round a slit, which opens on the charge
				float fibres = 0.5+0.5*sin(turn*23.0+4.0*sin(turn*5.0+nth*2.0)+r*5.0);
				float iris = smoothstep(0.62, 0.36, r)*(0.35+0.65*smoothstep(0.10, 0.34, r));
				light = 0.07+iris*mix(1.35, 0.55, fibres)+0.35*exp(-pow((r-0.60)*12.0, 2.0));
				float slit = abs(q.x)/mix(0.075, 0.20, full)/max(1.0-pow(abs(q.y)/0.46, 2.0), 0.02);
				dark = 0.95*(1.0-smoothstep(0.7, 1.25, slit))*(1.0-full);
				light += 1.2*full*(1.0-smoothstep(0.5, 1.3, slit));
				light *= mix(0.75, 1.5, full);
				power = life*(0.8+0.2*idle)+0.5*shot;
			} else {
				// a filament down the middle, never quite still
				vec2 d2 = into.xy;
				float t = clamp(-dot(at.xy, d2)/max(dot(d2, d2), 1e-4), 0.0, 0.08);
				vec3 p = at+into*t;
				vec2 sway = 0.0035*vec2(sin(p.z*70.0+clock*5.0), cos(p.z*53.0-clock*4.0));
				float miss = length(p.xy-sway);
				float knots = 0.65+0.35*sin(p.z*110.0+3.0*sin(p.z*31.0)+clock*3.0);
				light = 0.05+2.2*exp(-pow(miss/0.0030, 2.0))*knots+0.75*exp(-pow(miss/0.0080, 2.0))*(0.7+0.5*knots);
			}
		}
	}
	float inner = c.a*light*(1.0-dark)*mix(0.22, 1.0, facing)*power;
	inner = 1.3*(1.0-exp(-inner/1.3*1.25));    // bright, but never white
	vec3 shell = c.rgb*(0.80+0.40*g.b)*(0.75+0.50*k.b);
	// two lamps at the muzzle light the lance along its whole length. It takes less
	// of them the nearer it lies, or its shell would turn white
	float blaze = lance*0.85*clamp(1.0-state.y/0.15, 0.0, 1.0)*smoothstep(0.05, 0.60, along);
	ALBEDO = shell*mix(1.0, 0.35, clear)*mix(0.35, 1.0, open)*mix(1.0, 0.8, m.a*(1.0-m.g))*(1.0-blaze);
	ROUGHNESS = clamp(m.r*(1.0-0.30*beetle)+0.28*(g.a-0.5)*(1.0-clear)*(1.0-0.5*beetle), 0.08, 0.95);
	float square = smoothstep(0.25, 0.75, facing);
	METALLIC = max(m.g, 0.55*beetle*square);
	SPECULAR = mix(0.45, 0.35, clear)*mix(1.0, 0.36+0.34*square, beetle)*(1.0-blaze);
	CLEARCOAT = 0.55*m.a*open*(1.0-0.6*clear)*(1.0-blaze)*mix(1.0, 0.08+0.92*square, beetle);
	CLEARCOAT_ROUGHNESS = 0.12+0.25*g.a;
	AO = open;
	AO_LIGHT_AFFECT = 0.45;
	vec3 glow = mix(deep, hot, smoothstep(0.55, 1.25, inner));
	EMISSION = glow*inner*clear*(1.15+0.5*max(life-1.0, 0.0));
	EMISSION += mix(deep, hot, smoothstep(0.7, 1.4, c.a*power))*c.a*power*(1.0-clear)*0.95;
	EMISSION += deep*rim*clear*0.06*life;
	// a sheen of its own light along the shell, which keeps its form in the dark.
	// On the ground it is what one sees of it from across a clearing
	float sheen = (1.0-facing)*(1.0-facing)*open*(1.0-clear);
	EMISSION += (0.012*min(life, 1.0)+mix(1.8, 0.9, lance)*max(life-1.0, 0.0)*mix(0.3, 1.0, smoothstep(1.0, 4.5, distance(at, eye))))*sheen*(deep+0.25*hot);
	EMISSION += 0.20*min(life, 1.0)*shell*(deep+0.25*hot)*open*(1.0-clear)*(1.0-blaze);
	// what lies round the eggs and the lenses takes some of their light
	float spill = 0.0;
	for (int i = 0; i < 3; i++) {
		vec4 s = lance > 0.5 ? hearts[i] : vec4(slots[i+1].xyz, 0.026*slots[i+1].w*step(2.0-float(i)+0.01, eggs.y));
		vec3 to = s.xyz-at;
		float r2 = dot(to, to);
		spill += max(0.25+0.75*dot(n, to)/sqrt(r2+1e-6), 0.0)*s.w*s.w/(r2+0.3*s.w*s.w);
	}
	EMISSION += (shell+0.015)*(deep+0.25*hot)*spill*open*(1.0-clear)*max(power, 0.0)*0.8;
}
