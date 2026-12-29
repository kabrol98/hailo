shader_type spatial;
render_mode cull_disabled;
// The inside of the ship's skin: black hide in overlapping plates, wet in the
// folds, with a few veins still carrying something hot. Projected from three
// sides, so it runs unbroken over the vault and down the walls.
uniform sampler2D scutes : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D cuticle : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D veins : repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec3 ember : source_color = vec3(1.0, 0.13, 0.035);
uniform float glow = 0.55;
// where it is torn open: [x, z, radius] seen from above, and the wound in the
// flank (z, y, half sizes), out past `flank_x`
uniform vec3 holes[6];
uniform vec4 wound = vec4(0.0, 0.0, 1.0, 1.0);
uniform float flank_x = -1000.0;
varying vec3 wp;
varying vec3 wn;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

vec4 wrap(sampler2D tex, vec3 p, vec3 w) {
	return texture(tex, p.zy) * w.x + texture(tex, p.xz) * w.y + texture(tex, p.xy) * w.z;
}

void fragment() {
	float edge = 9.0;
	float rag = texture(cuticle, wp.xz * 0.043 + wp.y * 0.03).b * 0.7 + texture(cuticle, wp.zy * 0.16).b * 0.3 - 0.5;
	for (int i = 0; i < 6; i++) {
		if (holes[i].z > 0.0) {
			edge = min(edge, length(wp.xz - holes[i].xy) - holes[i].z * (0.95 + 0.75 * rag));
		}
	}
	if (wp.x < flank_x) {
		edge = min(edge, (length((wp.zy - wound.xy) / wound.zw) - 1.0 - 0.5 * rag) * wound.w);
	}
	if (edge < 0.0) {
		discard;
	}
	vec3 w = pow(abs(normalize(wn)), vec3(4.0));
	w /= dot(w, vec3(1.0));
	vec3 q = wp + 1.7 * sin(wp.yzx * vec3(0.13, 0.17, 0.11));
	vec4 plate = wrap(scutes, q * vec3(0.047, 0.047, 0.031), w);
	vec4 fine = wrap(cuticle, wp * 0.21, w);
	vec4 broad = wrap(cuticle, wp.zxy * 0.031 + 0.3, w);
	float seam = smoothstep(0.1, 0.85, plate.a);
	float worn = smoothstep(0.25, 0.75, broad.b + 0.3 * (fine.b - 0.5));
	vec3 hide = mix(vec3(0.070, 0.046, 0.050), vec3(0.300, 0.205, 0.185), smoothstep(0.2, 0.8, plate.b) * 0.7 + worn * 0.3);
	hide = mix(hide, vec3(0.230, 0.070, 0.060), smoothstep(0.55, 0.8, broad.a) * 0.6);
	ALBEDO = hide * (0.55 + 0.9 * fine.b) * (1.0 - 0.7 * seam);
	// charred where it tore, still glowing right at the lip
	float char_ = 1.0 - smoothstep(0.1, 1.6, edge);
	ALBEDO *= 1.0 - 0.8 * char_;
	METALLIC = 0.1;
	ROUGHNESS = clamp(mix(0.62, 0.24, seam) + (fine.a - 0.5) * 0.3, 0.15, 0.9);
	vec2 slope = (plate.rg - 0.5) * 1.2 + (fine.rg - 0.5) * 0.7;
	vec3 t = normalize(cross(NORMAL, abs(NORMAL.y) < 0.9 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0)));
	NORMAL = normalize(NORMAL + (t * slope.x + cross(NORMAL, t) * slope.y) * 0.8);
	// thin lines where the noise crosses its middle, only in some places
	float line = wrap(veins, wp * 0.0062 + 0.13, w).r;
	float width = fwidth(line);
	float vein = 1.0 - smoothstep(width * 0.5, width * 1.3 + 0.003, abs(line - 0.5));
	// and the bruised flesh either side of them, lit from under
	float under = 1.0 - smoothstep(0.0, 0.05, abs(line - 0.5));
	float alive = smoothstep(0.52, 0.66, wrap(veins, wp.zxy * 0.0075, w).r);
	float beat = 0.45 + 0.55 * pow(0.5 + 0.5 * sin(TIME * 1.1 + wp.z * 0.06), 3.0);
	float near = 1.0 - smoothstep(60.0, 130.0, length(VERTEX));
	EMISSION = ember * (vein + under * under * 0.07) * alive * beat * glow * mix(0.3, 1.0, near) * (0.4 + fine.b)
		+ vec3(1.0, 0.24, 0.05) * pow(1.0 - smoothstep(0.0, 0.35, edge), 2.0) * fine.b * 1.6;
}
