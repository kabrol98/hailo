shader_type spatial;
// The Hulk's heart: a muscle burnt black on the outside, alight inside. The
// mesh (reactor.gd) marks its chambers in COLOR.g and the vessels round them
// in COLOR.b. The light shows only down in the cracks. It beats about once in
// four seconds, hard, then a weaker second beat.
uniform sampler2D cuticle : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D cells : repeat_enable, filter_linear_mipmap_anisotropic;
uniform float energy = 1.0;
varying vec3 dir;
varying float beat;

void vertex() {
	float t = fract(TIME * 0.26);
	beat = exp(-pow((t - 0.12) * 14.0, 2.0)) + 0.55 * exp(-pow((t - 0.30) * 12.0, 2.0));
	vec3 d = normalize(VERTEX);
	dir = d;
	// lobes: a heavy lower chamber pulled to one side, and a cleft between two
	float cleft = 1.0 - smoothstep(0.0, 0.32, abs(d.x + 0.28 * d.y - 0.1));
	float swell = 0.13 * sin(d.x * 3.1 + 1.3) * cos(d.z * 2.7) + 0.09 * sin(d.y * 5.0 + d.x * 4.0);
	VERTEX *= 1.0 + swell - 0.14 * cleft * smoothstep(-0.9, 0.5, d.y) + 0.12 * smoothstep(0.2, -0.9, d.y);
	VERTEX.x += 0.16 * d.y * d.y * sign(d.y);
	VERTEX *= 1.0 + 0.045 * beat * (0.5 + 0.5 * COLOR.g);
}

vec4 wrap(sampler2D tex, vec3 p, vec3 w) {
	return texture(tex, p.zy) * w.x + texture(tex, p.xz) * w.y + texture(tex, p.xy) * w.z;
}

void fragment() {
	vec3 w = pow(abs(dir), vec3(4.0));
	w /= dot(w, vec3(1.0));
	vec4 fibre = wrap(cuticle, dir * vec3(1.6, 0.55, 1.6), w);
	vec4 fine = wrap(cuticle, dir * 3.7, w);
	vec4 cell = wrap(cells, dir * 0.75 + 0.02 * sin(TIME * 0.4 + dir.yzx * 3.0), w);
	float inside = COLOR.g;
	float vessel = COLOR.b;
	float char_ = smoothstep(0.25, 0.7, fibre.b + 0.35 * (fine.b - 0.5));
	vec3 crust = mix(vec3(0.016, 0.007, 0.007), vec3(0.120, 0.026, 0.021), char_);
	crust = mix(crust, vec3(0.170, 0.040, 0.030), vessel * 0.7);
	ALBEDO = mix(crust, vec3(0.060, 0.008, 0.006), inside) * (0.6 + 0.8 * fine.b);
	METALLIC = 0.0;
	ROUGHNESS = clamp(mix(0.5, 0.3, inside) + (fine.a - 0.5) * 0.35, 0.18, 0.85);
	SPECULAR = 0.6;
	NORMAL_MAP = vec3(0.5 + (fibre.rg - 0.5) * 0.9 + (fine.rg - 0.5) * 0.5, 1.0);
	// cracks: where two layers of tissue part, deep in the chambers most
	float gap = abs(cell.b - 0.5 + 0.35 * (fibre.b - 0.5));
	float crack = 1.0 - smoothstep(0.015, 0.11, gap);
	float hot = 1.0 - smoothstep(0.0, 0.035, gap);
	float depth = inside * (0.55 + 0.45 * cell.a) + 0.16 * (1.0 - inside);
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float push = 0.42 + 1.15 * beat;
	vec3 ember = mix(vec3(0.62, 0.018, 0.004), vec3(1.0, 0.27, 0.045), hot * (0.35 + 0.65 * beat));
	EMISSION = ember * crack * depth * push * 4.2 * energy;
	EMISSION += vec3(0.32, 0.012, 0.004) * inside * (0.10 + 0.22 * beat) * (0.3 + 0.7 * facing) * energy;
	EMISSION += vec3(0.5, 0.03, 0.01) * vessel * 0.12 * push * energy;
}
