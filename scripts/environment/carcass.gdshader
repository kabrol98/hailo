shader_type spatial;
render_mode cull_disabled;
// The inside of the ship's skin: hide in overlapping plates, wet in the folds
// or dried pale, torn off the hull in places, with a few veins still carrying
// something. Projected from three sides, so it runs unbroken over the vault
// and down the walls.
uniform sampler2D scutes : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D cuticle : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D veins : repeat_enable, filter_linear_mipmap_anisotropic;
#include "place.gdshaderinc"
// what the veins carry where nothing in PLACES (hulk.gd) says otherwise
uniform vec3 dull = vec3(0.30, 0.115, 0.08);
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
	// how the hide changes along the ship: small plates or broad ones, dry and
	// pale or running wet, whole or stripped to the hull under it
	float region = wrap(veins, wp.yzx * 0.0041 + 0.17, w).r;
	float weather = wrap(veins, wp.zxy * 0.0053 + 0.71, w).r;
	float gone = wrap(veins, wp * 0.0078 + 0.41, w).r;
	vec4 broad = wrap(cuticle, wp.zxy * 0.031 + 0.3, w);
	float big = smoothstep(0.44, 0.56, region);
	vec4 plate = mix(wrap(scutes, q * vec3(0.083, 0.083, 0.055), w), wrap(scutes, q.yzx * vec3(0.021, 0.026, 0.026), w.yzx), big);
	vec4 fine = wrap(cuticle, wp * 0.21, w);
	float seam = smoothstep(0.1, 0.85, plate.a);
	float worn = smoothstep(0.25, 0.75, broad.b + 0.3 * (fine.b - 0.5));
	float dry = smoothstep(0.42, 0.60, weather + 0.16 * (broad.a - 0.5));
	vec3 wet_hide = mix(vec3(0.110, 0.098, 0.104), vec3(0.300, 0.270, 0.270), smoothstep(0.2, 0.8, plate.b));
	vec3 dry_hide = mix(vec3(0.300, 0.275, 0.245), vec3(0.680, 0.630, 0.560), smoothstep(0.2, 0.8, plate.b) * 0.6 + worn * 0.4);
	vec3 hide = mix(wet_hide, dry_hide, dry);
	// bruises, few of them
	hide = mix(hide, vec3(0.230, 0.105, 0.095), smoothstep(0.62, 0.8, broad.a) * 0.45);
	ALBEDO = hide * (0.6 + 0.8 * fine.b) * (1.0 - 0.6 * seam);
	// where the hide is gone: the hull's own sheets in staggered courses, bare
	// metal scoured pale, the hide curling back dark along the edge
	gone += 0.05 * (plate.b - 0.5) + 0.035 * (fine.b - 0.5);
	float bare = smoothstep(0.605, 0.612, gone);
	float curl = smoothstep(0.572, 0.603, gone) * (1.0 - bare);
	vec2 sheet = w.y > 0.5 ? wp.xz : (w.x > 0.5 ? wp.zy : wp.xy);
	sheet *= vec2(0.105, 0.31);
	sheet.x += 0.37 * floor(sheet.y);
	vec2 cell = floor(sheet);
	vec2 in_cell = abs(fract(sheet) - 0.5);
	vec2 aa = fwidth(sheet) + 0.006;
	float joint = max(smoothstep(0.494 - aa.x, 0.498, in_cell.x), smoothstep(0.489 - aa.y, 0.495, in_cell.y));
	float shade = fract(sin(dot(cell, vec2(12.99, 78.23))) * 437.58);
	vec3 metal = vec3(0.420, 0.440, 0.455) * (0.74 + 0.28 * shade) * (0.7 + 0.6 * fine.b);
	metal = mix(metal, vec3(0.165, 0.115, 0.085), smoothstep(0.5, 0.75, broad.b) * 0.6);
	ALBEDO = mix(ALBEDO * (1.0 - 0.75 * curl), metal * (1.0 - 0.65 * joint), bare);
	// charred where it tore, still glowing right at the lip
	float char_ = 1.0 - smoothstep(0.1, 1.6, edge);
	ALBEDO *= 1.0 - 0.8 * char_;
	METALLIC = mix(0.05, 0.45, bare);
	ROUGHNESS = clamp(mix(mix(0.36, 0.20, seam), 0.86, dry) + (fine.a - 0.5) * 0.3, 0.15, 0.95);
	ROUGHNESS = mix(ROUGHNESS, 0.46 + 0.25 * fine.a, bare);
	vec2 slope = (plate.rg - 0.5) * mix(1.2, 1.7, big) * (1.0 - bare) + (fine.rg - 0.5) * mix(0.7, 0.35, bare);
	vec3 t = normalize(cross(NORMAL, abs(NORMAL.y) < 0.9 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0)));
	NORMAL = normalize(NORMAL + (t * slope.x + cross(NORMAL, t) * slope.y) * 0.8);
	// thin lines where the noise crosses its middle, only in some places
	float line = wrap(veins, wp * 0.0062 + 0.13, w).r;
	float width = fwidth(line);
	float vein = 1.0 - smoothstep(width * 0.5, width * 1.3 + 0.003, abs(line - 0.5));
	// and the bruised flesh either side of them, lit from under
	float under = 1.0 - smoothstep(0.0, 0.05, abs(line - 0.5));
	float alive = smoothstep(0.52, 0.66, wrap(veins, wp.zxy * 0.0075, w).r) * (1.0 - bare);
	float beat = 0.45 + 0.55 * pow(0.5 + 0.5 * sin(TIME * 1.1 + wp.z * 0.06), 3.0);
	float near = 1.0 - smoothstep(60.0, 130.0, length(VERTEX));
	EMISSION = place_light(wp.xz, dull) * (vein + under * under * 0.07) * alive * beat * glow * mix(0.3, 1.0, near) * (0.4 + fine.b)
		+ vec3(1.0, 0.32, 0.12) * pow(1.0 - smoothstep(0.0, 0.35, edge), 2.0) * fine.b * 0.7;
}
