extends RefCounted
## Shaders, procedural textures and procedural meshes shared by the world.

static var _cache: Dictionary = {}
static var _wind_mats: Array[WeakRef] = []
static var wind_strength := 1.0


static func register_wind(material: ShaderMaterial) -> void:
	material.set_shader_parameter("wind_strength", wind_strength)
	_wind_mats.append(weakref(material))


static func set_wind(v: float) -> void:
	wind_strength = v
	# Campaign travel unloads the previous biome and its foliage textures.
	for i in range(_wind_mats.size() - 1, -1, -1):
		var m := _wind_mats[i].get_ref() as ShaderMaterial
		if m == null:
			_wind_mats.remove_at(i)
		else:
			m.set_shader_parameter("wind_strength", v)


static func _shader(key: String, code: String) -> Shader:
	if _cache.has(key):
		return _cache[key]
	var s := Shader.new()
	s.code = code
	_cache[key] = s
	return s


# ============================================================== shader code

const SKY := """
shader_type sky;
uniform vec3 top_color : source_color = vec3(0.25, 0.45, 0.7);
uniform vec3 horizon_color : source_color = vec3(0.75, 0.78, 0.7);
uniform vec3 ground_color : source_color = vec3(0.1, 0.12, 0.08);
uniform vec3 cloud_color : source_color = vec3(1.0);
uniform float cloud_cover = 0.45;
uniform float sun_size = 0.035;
uniform float sun_glow = 1.0;
uniform float disk_energy = 12.0;
uniform float stars = 0.0;
uniform float moon = 0.0;
uniform sampler2D weather : filter_linear_mipmap, repeat_enable;
uniform float planet = 0.0;
// aurora curtains (0 = off); set per level through the atmosphere overrides
uniform float aurora = 0.0;

float hash3(vec3 p) { return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453); }
float hash2(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash2(i), hash2(i + vec2(1, 0)), u.x), mix(hash2(i + vec2(0, 1)), hash2(i + vec2(1, 1)), u.x), u.y);
}
float fbm(vec2 p) {
	float v = 0.0; float a = 0.5;
	for (int i = 0; i < 5; i++) { v += a * vnoise(p); p *= 2.03; a *= 0.5; }
	return v;
}

void sky() {
	vec3 d = EYEDIR;
	float h = d.y;
	vec3 col = mix(horizon_color, top_color, pow(clamp(h * 1.55, 0.0, 1.0), 0.62));
	if (h < 0.0) {
		col = mix(horizon_color, ground_color, clamp(-h * 5.0, 0.0, 1.0));
	}
	if (LIGHT0_ENABLED) {
		float sd = dot(d, LIGHT0_DIRECTION);
		float halo = pow(max(sd, 0.0), 8.0) * 0.18 + pow(max(sd, 0.0), 120.0) * 0.68;
		halo *= mix(1.0, 0.08, moon);
		col += LIGHT0_COLOR * halo * sun_glow;
		if (!AT_CUBEMAP_PASS) {
			float disk = smoothstep(cos(sun_size), cos(sun_size * 0.8), sd);
			vec3 disk_col = LIGHT0_COLOR * disk_energy;
			if (moon > 0.5) {
				// cratered moon
				vec2 mp = (d - LIGHT0_DIRECTION * sd).xz * 60.0;
				disk_col *= 0.75 + 0.25 * vnoise(mp * 1.5);
			}
			col += disk_col * disk;
		}
	}
	if (h > 0.0) {
		// The breached hull opens onto a close, banded planet.
		if (planet > 0.0 && !AT_CUBEMAP_PASS) {
			vec3 center = normalize(vec3(0.42,0.53,-1.0));
			vec3 q = (d - center) / 0.26;
			float rr = dot(q,q);
			if (rr < 1.0) {
				float z = sqrt(1.0-rr);
				float storm = texture(weather, q.xy * vec2(0.18,0.64)).r;
				float belts = texture(weather, vec2(q.x*0.1, q.y + q.x*0.23 + storm*0.07)).r;
				vec3 gas = mix(vec3(0.14,0.09,0.23),vec3(1.1,0.65,0.49),belts);
				float light = smoothstep(-0.05,0.8,dot(q, LIGHT0_DIRECTION) + z*0.18);
				vec3 limb = vec3(0.29,0.66,0.87)*pow(1.0-z,2.0);
				col = mix(col, col*0.37 + gas*(light+0.06)+limb, smoothstep(0.0,0.018,1.0-rr));
			}
		}
		// Sample a seamless noise field at two cloud heights. Offset toward
		// the sun for shaded cloud bases and silver edges.
		vec2 uv = d.xz / (h + 0.18) * 0.15 + TIME * vec2(0.00062,0.00019);
		float billow = texture(weather, uv).r;
		float detail = texture(weather, uv*3.9 + billow*0.105).r;
		float density = billow * 0.76 + detail * 0.24;
		float edge = 0.69 - cloud_cover * 0.42;
		float c = smoothstep(edge - 0.07, edge + 0.105, density) * smoothstep(0.01,0.17,h);
		float shadow = texture(weather, uv + LIGHT0_DIRECTION.xz * 0.034).r;
		float silver = clamp((billow-shadow)*2.4,0.0,1.0);
		float forward = pow(max(dot(d,LIGHT0_DIRECTION),0.0),8.0);
		vec3 shade = mix(top_color*0.52,cloud_color,clamp(0.9-shadow*0.94+silver*0.68,0.0,1.0));
		shade += cloud_color * forward * (0.35 + silver*1.6);
		float haze = texture(weather, uv*vec2(0.76,2.55) + vec2(0.54,0.27)).r;
		col = mix(col,cloud_color,0.31*smoothstep(0.53,0.77,haze)*smoothstep(0.0,0.28,h));
		col = mix(col, shade, c*0.93);
		if (stars > 0.0 && !AT_CUBEMAP_PASS) {
			vec3 p = d * 240.0;
			vec3 i = floor(p);
			vec3 f = fract(p);
			float r = hash3(i);
			vec3 o = vec3(hash3(i + 1.3), hash3(i + 7.1), hash3(i + 3.7));
			float s = step(0.986, r) * smoothstep(0.12, 0.0, length(f - o));
			float tw = 0.6 + 0.4 * sin(TIME * (2.0 + r * 5.0) + r * 40.0);
			col += vec3(0.9, 0.95, 1.0) * s * tw * stars * (1.0 - c) * 3.0;
		}
		if (aurora > 0.0 && !AT_CUBEMAP_PASS) {
			// curtains: wavy vertical sheets 1 unit up, a few units away; find
			// where the view ray crosses each one and light it from the bottom
			// edge up, with vertical rays and brighter folds seen edge-on
			vec3 acc = vec3(0.0);
			for (int i = 0; i < 3; i++) {
				float fi = float(i);
				float side = i == 2 ? 1.0 : -1.0;     // two to the north, one south
				float dist = 2.3 + fi * 0.35;
				float along_d = d.z * side;
				if (along_d > 0.02) {
					float t = dist / along_d;
					float x = d.x * t;
					float wig = sin(x * 0.55 + fi * 2.1 + TIME * 0.04) * 0.7 + sin(x * 1.4 - TIME * 0.09 + fi) * 0.18;
					t = (dist + wig) / along_d;
					x = d.x * t;
					float y = h * t;
					float bottom = 1.0 + float(i == 1) * 0.3;
					float prof = smoothstep(bottom - 0.04, bottom + 0.1, y) * exp(-(y - bottom) * 1.5) * step(0.0, 3.2 - y);
					float slope = cos(x * 0.55 + fi * 2.1 + TIME * 0.04) * 0.385 + cos(x * 1.4 - TIME * 0.09 + fi) * 0.25;
					float edge = 1.0 / (abs(dot(normalize(vec2(-slope, 1.0)), normalize(vec2(d.x, along_d)))) + 0.35);
					float rays = 0.35 + 0.65 * vnoise(vec2(x * 9.0 + TIME * 0.3, fi * 5.0));
					float patch = smoothstep(0.35, 0.75, fbm(vec2(x * 0.25 + fi * 3.0 + TIME * 0.015, fi)));
					vec3 tint = mix(vec3(0.15, 1.0, 0.5), vec3(0.6, 0.25, 0.95), smoothstep(bottom + 0.2, bottom + 1.4, y));
					acc += tint * prof * rays * edge * patch * (1.0 - fi * 0.2);
				}
			}
			col += acc * aurora * 0.22 * smoothstep(0.02, 0.15, h) * (1.0 - c * 0.8);
		}
	}
	COLOR = col;
}
"""

const GRASS := """
shader_type spatial;
render_mode cull_disabled;
uniform float wind_strength = 1.0;
uniform vec3 tip_tint : source_color = vec3(1.25, 1.2, 0.85);
varying float hgt;
void vertex() {
	float h = UV.y;
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float w = sin(TIME * 1.7 + wp.x * 0.35 + wp.z * 0.25) * 0.6 + sin(TIME * 3.3 + wp.x * 0.9 - wp.z * 0.4) * 0.25;
	vec3 disp = vec3(w, 0.0, w * 0.6) * wind_strength * h * h * 0.22;
	float s2 = max(dot(MODEL_MATRIX[0].xyz, MODEL_MATRIX[0].xyz), 0.0001);
	VERTEX += (disp * mat3(MODEL_MATRIX)) / s2;
	hgt = h;
}
void fragment() {
	float fold = abs(UV.x * 2.0 - 1.0);
	ALBEDO = pow(COLOR.rgb, vec3(1.58)) * mix(vec3(0.18,0.24,0.19), tip_tint, hgt) * (1.16 - fold * 0.36);
	NORMAL = normalize(mix(FRONT_FACING ? NORMAL : -NORMAL, VIEW_MATRIX[1].xyz, 0.64));
	ROUGHNESS = 0.76 - 0.17 * hgt;
	SPECULAR = 0.28;
	BACKLIGHT = ALBEDO * (0.22 + 0.4 * hgt);
}
"""

const FOLIAGE := """
shader_type spatial;
render_mode cull_disabled;
uniform float wind_strength = 1.0;
uniform float sway = 1.0;
uniform float sway_height = 0.0;
varying vec3 leaf_grade;
uniform sampler2D leaf_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform vec3 tint : source_color = vec3(1.0);
uniform float translucency = 0.6;
uniform float snow = 0.0;
uniform vec3 snow_color : source_color = vec3(0.8, 0.84, 0.9);
void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float w = sin(TIME * 1.3 + wp.x * 0.2 + wp.y * 0.3) * 0.5 + sin(TIME * 2.9 + wp.z * 0.5 + wp.x * 0.2) * 0.2;
	float grove = 0.5 + 0.5 * sin(wp.x * 0.39 + wp.z * 0.56);
	float scatter = sin(dot(wp, vec3(3.6,5.4,2.3)));
	leaf_grade = mix(vec3(0.54,0.67,0.85),vec3(1.04,0.92,0.65),grove) * (0.9+0.22*scatter);
	vec3 disp = vec3(w, w * 0.25, w * 0.7) * wind_strength * sway * 0.12;
	if (sway_height > 0.0) {
		disp *= clamp(VERTEX.y / sway_height, 0.0, 1.5);
	}
	float s2 = max(dot(MODEL_MATRIX[0].xyz, MODEL_MATRIX[0].xyz), 0.0001);
	VERTEX += (disp * mat3(MODEL_MATRIX)) / s2;
}
void fragment() {
	vec4 t = texture(leaf_tex, UV);
	float frost = 0.0;
	if (snow > 0.0) {
		vec3 up = (INV_VIEW_MATRIX * vec4(FRONT_FACING ? NORMAL : -NORMAL, 0.0)).xyz;
		frost = smoothstep(-0.12, 0.47, up.y + (t.g - 0.35) * 0.8) * snow;
	}
	ALBEDO = mix(t.rgb * tint * COLOR.rgb * leaf_grade, snow_color, frost);
	ALPHA = t.a;
	ALPHA_SCISSOR_THRESHOLD = 0.45;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL; // keep the soft spherical normals on both sides
	}
	ROUGHNESS = 0.7;
	SPECULAR = 0.25;
	BACKLIGHT = ALBEDO * translucency * (1.0 - frost);
}
"""

## Both terrain paths use the same small-scale thatch. The sculpted channels
## fade to neutral in the mip chain. Only lawns get the extra sample.
const TURF := """
uniform sampler2D thatch : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec2 lawn_layer = vec2(0.0);
vec3 turf_detail(vec2 world, float amount, inout vec3 color) {
	if (lawn_layer == vec2(0.0)) { return vec3(0.0); }
	vec3 relief = texture(thatch, world * 0.64).rgb;
	float blade = relief.b - 0.42;
	vec3 tint = mix(vec3(0.39, 0.81, 0.62), vec3(0.96, 1.24, 0.81), smoothstep(0.31, 0.74, relief.b));
	color *= mix(vec3(1.0), tint * (1.0 + blade * 1.55), amount);
	return vec3((relief.rg * 2.0 - 1.0) * amount * 0.85, blade * amount);
}
"""

const TERRAIN := """
shader_type spatial;
""" + TURF + """
uniform sampler2D grass_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D mud_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D mask_tex : filter_linear, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float tile = 0.22;
uniform float wet_amount = 1.0;   // 0: the mud layer is dry, cracked ground
uniform float macro_dirt = 0.8;   // how much trail dirt shows in big random patches
varying vec3 wpos;
varying vec3 wnorm;
/* ground_finish */
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	vec2 uv = wpos.xz * tile;
	vec3 g = texture(grass_tex, uv).rgb;
	vec3 g2 = texture(grass_tex, uv * 0.27 + 0.5).rgb;
	g = mix(g, g2, 0.17);
	vec3 d = texture(dirt_tex, uv * 0.8).rgb;
	vec3 m = texture(mud_tex, uv * 1.3).rgb;
	float n = texture(mask_tex, wpos.xz * 0.011).r;
	float dirt = smoothstep(0.55, 0.72, n) * macro_dirt;
	dirt = max(dirt, COLOR.r);
	dirt = max(dirt, smoothstep(0.1, 0.25, 1.0 - wnorm.y));
	float mud = COLOR.g;
	vec3 col = mix(g, d, clamp(dirt, 0.0, 1.0));
	col = mix(col, m, mud);
	float lawn = dot(lawn_layer, vec2((1.0 - clamp(dirt, 0.0, 1.0)) * (1.0 - mud), mud));
	vec3 detail = turf_detail(wpos.xz, lawn, col);
	ALBEDO = col;
	ROUGHNESS = mix(0.95, 0.3, mud * wet_amount);
	SPECULAR = mix(0.3, 0.6, mud * wet_amount);
#ifdef GROUND_FINISH
	vec3 tn = texture(normal_tex, uv * 1.7).xyz * 2.0 - 1.0;
	tn.xy = tn.xy * 0.62 + detail.xy;
	ground_finish(wpos, wnorm, COLOR.rg, vec2(dirt, mud), ALBEDO, tn, ROUGHNESS);
	vec3 nw = normalize(wnorm + vec3(tn.x, 0.0, tn.y));
	NORMAL = mat3(VIEW_MATRIX) * nw;
#else
	NORMAL_MAP = texture(normal_tex, uv * 1.7).rgb + vec3(detail.xy * 0.5, 0.0);
	NORMAL_MAP_DEPTH = mix(1.2, 0.4, mud * wet_amount);
#endif
}
"""

const STRUCTURE := """
shader_type spatial;
// PBR is defined for the photoscanned (Poly Haven) variant: base_tex is an
// albedo map, normal_tex an OpenGL normal map and orm_tex AO/rough/metal.
uniform sampler2D base_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D moss_noise : filter_linear_mipmap, repeat_enable;
uniform vec3 tint : source_color = vec3(1.0);
uniform vec3 moss_color : source_color = vec3(0.13, 0.21, 0.07);
uniform float moss_amount = 0.5;
// 1: the cover is an even layer (snow) rather than taking on the surface's shading
uniform float cover_flat = 0.0;
uniform float grime = 0.35;
uniform float tex_scale = 0.3;
uniform float rough = 0.85;
uniform float metal = 0.0;
uniform float normal_strength = 1.0;
varying vec3 wpos;
varying vec3 wn;
vec3 tri_w(vec3 n) {
	vec3 b = pow(abs(n), vec3(4.0));
	return b / dot(b, vec3(1.0));
}
// triplanar sample (a macro: samplers with different hints can't share a function)
#define TRI(t, p, b) (texture(t, vec2((p).z, -(p).y)) * (b).x + texture(t, vec2((p).x, -(p).z)) * (b).y + texture(t, vec2((p).x, -(p).y)) * (b).z)
vec3 surface_n(vec2 rg) {
	vec2 xy = rg * 2.0 - 1.0;
	return vec3(xy, sqrt(max(0.0, 1.0 - dot(xy, xy))));
}
// Triplanar normal mapping with a whiteout blend, in world space.
vec3 tri_normal(sampler2D t, vec3 p, vec3 n, vec3 b, float k) {
	vec3 tx = surface_n(texture(t, vec2(p.z, -p.y)).rg);
	vec3 ty = surface_n(texture(t, vec2(p.x, -p.z)).rg);
	vec3 tz = surface_n(texture(t, vec2(p.x, -p.y)).rg);
	tx.xy *= k; ty.xy *= k; tz.xy *= k;
	tx = vec3(tx.xy + n.zy, abs(tx.z) * n.x);
	ty = vec3(ty.xy + n.xz, abs(ty.z) * n.y);
	tz = vec3(tz.xy + n.xy, abs(tz.z) * n.z);
	return normalize(tx.zyx * b.x + ty.xzy * b.y + tz.xyz * b.z);
}
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}
void fragment() {
	vec3 n = normalize(wn);
	vec3 bw = tri_w(n);
	vec3 p = wpos * tex_scale;
	vec3 col = TRI(base_tex, p, bw).rgb * tint;
	float mn = TRI(moss_noise, wpos * 0.17, bw).r;
	float up = smoothstep(0.35, 0.95, n.y);
	float low = 1.0 - smoothstep(0.0, 1.4, wpos.y);
	float moss = (up * 0.74 + low * (1.0 - up) * 0.82) * moss_amount + (mn - 0.5) * 0.68;
	moss = smoothstep(0.3, 0.75, moss);
	// rain streaks / grime darken toward the ground
	float streak = TRI(moss_noise, vec3(wpos.x * 2.0, wpos.y * 0.15, wpos.z * 2.0), bw).r;
	col *= 1.0 - grime * (low * 0.48 + streak * 0.46);
	col *= mix(0.74, 1.19, mn);
#ifdef PBR
	vec3 orm = TRI(orm_tex, p, bw).rgb;
	// moss keeps some of the surface detail underneath
	float lum = dot(col, vec3(0.3, 0.55, 0.15));
	vec3 moss_col = mix(moss_color * (0.55 + mn * 0.35 + lum * 1.1), moss_color * (0.88 + mn * 0.14), cover_flat);
	ALBEDO = mix(col, moss_col, moss);
	ROUGHNESS = mix(clamp(orm.g * rough * (0.78 + 0.33 * mn), 0.18, 1.0), 0.95, moss);
	METALLIC = orm.b * metal * (1.0 - moss);
	AO = orm.r;
	AO_LIGHT_AFFECT = 0.3;
	vec3 nw = tri_normal(normal_tex, p, n, bw, normal_strength * (1.0 - moss * 0.6));
	NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);
#else
	ALBEDO = mix(col, moss_color * mix(0.8 + mn * 0.4, 0.88 + mn * 0.14, cover_flat), moss);
	ROUGHNESS = mix(rough, 0.95, moss);
	METALLIC = metal * (1.0 - moss);
	NORMAL_MAP = TRI(normal_tex, p, bw).rgb;
	NORMAL_MAP_DEPTH = 1.0;
#endif
}
"""

## Photoscanned terrain: four PBR layers (grass, trail dirt, mud, rock on
## slopes) blended by the vertex colours the arena paints (r = trail,
## g = mud) using each layer's AO as a height map, so the dirt shows between
## the grass instead of cross-fading. A second, larger grass sample and a
## low-frequency tint break up visible tiling.
const TERRAIN_PBR := """
shader_type spatial;
""" + TURF + """
uniform sampler2D grass_alb : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_nrm : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_orm : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt_alb : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt_nrm : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt_orm : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D mud_alb : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D mud_nrm : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D mud_orm : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_alb : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_nrm : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_orm : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D mask_tex : filter_linear, repeat_enable;
uniform float grass_tile = 0.36;
uniform float dirt_tile = 0.42;
uniform float mud_tile = 0.33;
uniform float mud_drift = 1.0;
uniform float uv_drift = 1.0;
uniform float rock_tile = 0.25;
uniform vec3 grass_tint : source_color = vec3(0.75, 0.91, 0.63);
uniform float grass_saturation = 1.08;
uniform float wet_amount = 1.0;   // 0: the mud layer is dry, cracked ground
uniform float macro_dirt = 0.45;   // how much trail dirt shows in big random patches
varying vec3 wpos;
varying vec3 wnorm;
/* ground_finish */

// Imported normal maps can store only RG. Reconstruct the missing axis.
vec3 unpack_n(vec3 t) {
	vec2 xy = t.rg * 2.0 - 1.0;
	return vec3(xy, sqrt(max(0.0, 1.0 - dot(xy,xy))));
}
// Blend weight t (0 = a, 1 = b) nudged by the layers' heights.
float hblend(float ha, float hb, float t) {
	float k = clamp(t + (hb - ha) * t * (1.0 - t) * 4.0, 0.0, 1.0);
	return smoothstep(0.15, 0.85, k);
}
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	vec3 n = normalize(wnorm);
	vec2 p = vec2(wpos.x, -wpos.z);
	float macro = texture(mask_tex, wpos.xz * 0.011).r;
	float macro2 = texture(mask_tex, wpos.xz * 0.043 + 0.37).r;
	// grass: two scales to hide repetition
	// Break up the grid on broad expanses without swimming as the camera moves.
	vec2 drift = vec2(macro,macro2) * 0.41 * uv_drift;
	vec2 gu = p * grass_tile + drift;
	vec3 ga = texture(grass_alb, gu).rgb;
	vec3 ga2 = texture(grass_alb, gu * 0.23 + 0.5).rgb;
	// Keep the primary scan sharp. Use the broad sample as a tint.
	ga *= clamp(0.85 + ga2 * 0.84, vec3(0.87), vec3(1.14));
	// lusher than the scan: push the green and vary it in large patches
	ga = mix(vec3(dot(ga, vec3(0.3, 0.55, 0.15))), ga, grass_saturation) * grass_tint * mix(0.75, 1.05, macro2);
	vec3 gn = unpack_n(texture(grass_nrm, gu).xyz);
	vec3 go = texture(grass_orm, gu).rgb;
	// Skip unpainted layers. Compute gradients before the branches so the
	// mip choice is continuous across trail and pool edges.
	vec2 du = p * dirt_tile + drift.yx;
	vec2 mu = p * mud_tile + drift * mud_drift;
	vec2 dx = dFdx(du), dy = dFdy(du);
	vec2 mx = dFdx(mu), my = dFdy(mu);
	float dirt = max(smoothstep(0.6, 0.75, macro) * macro_dirt, COLOR.r);
	float tdirt = 0.0, tmud = 0.0;
	vec3 col = ga, tn = gn, orm = go;
	if (dirt > 0.0) {
		vec3 dor = textureGrad(dirt_orm, du, dx, dy).rgb;
		tdirt = hblend(go.r, dor.r, clamp(dirt, 0.0, 1.0));
		col = mix(col, textureGrad(dirt_alb, du, dx, dy).rgb, tdirt);
		tn = mix(tn, unpack_n(textureGrad(dirt_nrm, du, dx, dy).xyz), tdirt);
		orm = mix(orm, dor, tdirt);
	}
	if (COLOR.g > 0.0) {
		vec3 mo = textureGrad(mud_orm, mu, mx, my).rgb;
		tmud = hblend(orm.r, mo.r, COLOR.g);
		col = mix(col, textureGrad(mud_alb, mu, mx, my).rgb * 0.85, tmud);
		tn = mix(tn, unpack_n(textureGrad(mud_nrm, mu, mx, my).xyz), tmud);
		orm = mix(orm, mo, tmud);
	}
	float wet = tmud * wet_amount;
	// steep ground turns to mossy rock (triplanar on the two side planes)
	float slope = smoothstep(0.12, 0.32, 1.0 - n.y);
	if (slope > 0.001) {
		vec3 b = pow(abs(n), vec3(4.0));
		b /= dot(b, vec3(1.0));
		vec2 ux = vec2(wpos.z, -wpos.y) * rock_tile;
		vec2 uy = p * rock_tile;
		vec2 uz = vec2(wpos.x, -wpos.y) * rock_tile;
		vec3 ra = texture(rock_alb, ux).rgb * b.x + texture(rock_alb, uy).rgb * b.y + texture(rock_alb, uz).rgb * b.z;
		vec3 ro = texture(rock_orm, ux).rgb * b.x + texture(rock_orm, uy).rgb * b.y + texture(rock_orm, uz).rgb * b.z;
		float tr = hblend(orm.r, ro.r, slope);
		col = mix(col, ra, tr);
		orm = mix(orm, ro, tr);
		tn = mix(tn, unpack_n(texture(rock_nrm, uy).xyz), tr);
		wet *= 1.0 - tr;
	}
	float lawn = dot(lawn_layer, vec2((1.0 - tdirt) * (1.0 - tmud), tmud)) * (1.0 - slope);
	vec3 detail = turf_detail(wpos.xz, lawn, col);
	tn.xy = tn.xy * 1.12 + detail.xy;
	float patch = texture(mask_tex, wpos.xz*0.0031).r;
	col *= mix(vec3(0.69,0.73,0.78), vec3(1.2,1.14,1.06), smoothstep(0.2,0.77,patch));
	ALBEDO = col * mix(1.0, 0.65, wet);
	ROUGHNESS = clamp(orm.g * (0.94 - wet * 0.51) - detail.z * 0.22, 0.18, 1.0);
	SPECULAR = mix(0.4, 0.6, wet);
	AO = orm.r;
	AO_LIGHT_AFFECT = 0.25;
#ifdef GROUND_FINISH
	ground_finish(wpos, n, COLOR.rg, vec2(tdirt, tmud), ALBEDO, tn, ROUGHNESS);
#endif
	// tangent-space (top-down) normal to world, then view space
	vec3 nw = normalize(vec3(tn.x + n.x, max(0.35, abs(tn.z)) * n.y, tn.y + n.z));
	NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);
}
"""

const WATER := """
shader_type spatial;
render_mode blend_mix, cull_back, depth_draw_opaque;
uniform vec3 deep : source_color = vec3(0.04, 0.12, 0.1);
uniform vec3 shallow : source_color = vec3(0.16, 0.3, 0.2);
uniform sampler2D n1 : hint_normal, filter_linear_mipmap, repeat_enable;
void fragment() {
	vec3 wp = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec2 uv = wp.xz;
	vec3 a = texture(n1, uv * 0.11 + TIME * vec2(0.035, 0.012)).rgb;
	vec3 b = texture(n1, uv * 0.19 - TIME * vec2(0.012, 0.03)).rgb;
	NORMAL_MAP = mix(a, b, 0.5);
	NORMAL_MAP_DEPTH = 0.6;
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	float ripples = (a.r + b.g) - 1.0;
	ALBEDO = mix(deep, shallow, clamp(0.74 - fres + ripples*0.8,0.0,1.0));
	ALBEDO *= vec3(0.64,1.16,1.43);
	ALPHA = mix(0.54, 0.97, fres);
	ROUGHNESS = 0.04;
	SPECULAR = 0.7;
}
"""

const ENEMY_SKIN := """
shader_type spatial;
uniform vec3 albedo : source_color = vec3(0.2);
uniform vec3 glow : source_color = vec3(1.0, 0.2, 0.8);
uniform float glow_amount = 1.0;
uniform float flash = 0.0;
uniform float pulse_speed = 2.2;
uniform sampler2D cells : filter_linear_mipmap, repeat_enable;
varying vec3 wp;
void vertex() {
	// Object-locked coordinates keep the skin attached as limbs articulate.
	wp = VERTEX * vec3(length(MODEL_MATRIX[0].xyz),length(MODEL_MATRIX[1].xyz),length(MODEL_MATRIX[2].xyz));
}
void fragment() {
	vec2 membrane_uv = vec2(wp.x + wp.z*0.71, wp.y + wp.x*0.35);
	float cell = texture(cells, membrane_uv*0.27).r;
	float tissue = texture(cells, membrane_uv*1.38).r;
	vec3 p = wp * 3.0 + (cell-0.5)*1.9;
	float v = abs(sin(p.x * 2.1 + 1.6 * sin(p.y * 1.7)) * cos(p.z * 2.3 + 1.4 * sin(p.y * 1.3 + p.x)));
	float vein = 1.0 - smoothstep(0.0, 0.092 + min(fwidth(v),0.12), v);
	float pulse = 0.55 + 0.45 * sin(TIME * pulse_speed - wp.y * 5.0);
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	float bands = 0.82 + 0.18 * sin(wp.y * 26.0 + sin(wp.x * 9.0));
	float shell = smoothstep(0.35,0.71,cell);
	ALBEDO = albedo * bands * (0.56+tissue) + vec3(0.016,0.043,0.052)*shell*fres;
	ROUGHNESS = 0.16 + tissue*0.38;
	METALLIC = 0.25;
	SPECULAR = 0.6;
	EMISSION = glow * (vein * pulse * 1.6 + fres * 0.38 + shell * pulse * 0.32) * glow_amount + vec3(flash * 2.5);
}
"""

## Material for the asset-pack robots: the model's own textures plus glowing
## Thorn veins crawling over the metal, a rim glow, and the white hit flash.
const THORN_ROBOT := """
shader_type spatial;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 albedo_mul : source_color = vec3(1.0);
uniform bool use_normal = false;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform bool use_orm = false;
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform float roughness = 0.75;
uniform float metallic = 0.15;
uniform vec3 glow : source_color = vec3(1.0, 0.2, 0.8);
uniform float glow_amount = 1.0;
uniform float flash = 0.0;
uniform float pulse_speed = 2.2;
uniform float unit_scale = 1.0;
uniform float coverage = 0.5;
varying vec3 lp;
void vertex() {
	lp = VERTEX * unit_scale;
}
void fragment() {
	vec4 c = texture(albedo_tex, UV);
	ALBEDO = c.rgb * albedo_mul * vec3(0.72,0.82,0.89);
	if (use_orm) {
		vec3 orm = texture(orm_tex, UV).rgb;
		AO = orm.r;
		ROUGHNESS = orm.g;
		METALLIC = orm.b;
	} else {
		ROUGHNESS = roughness;
		METALLIC = metallic;
	}
	if (use_normal) {
		NORMAL_MAP = texture(normal_tex, UV).rgb;
	}
	vec3 p = lp * 3.2;
	float v = abs(sin(p.x * 2.1 + 1.6 * sin(p.y * 1.7)) * cos(p.z * 2.3 + 1.4 * sin(p.y * 1.3 + p.x)));
	float vein = 1.0 - smoothstep(0.0, 0.07, v);
	float n = sin(lp.x * 4.7 + lp.z * 3.1) * sin(lp.y * 3.9 - lp.x * 2.3);
	vein *= smoothstep(0.9 - coverage, 1.1 - coverage, 0.5 + 0.5 * n);
	ROUGHNESS = clamp(ROUGHNESS*0.78 + n*0.095,0.2,0.84);
	METALLIC = mix(METALLIC,0.68,0.38);
	float pulse = 0.55 + 0.45 * sin(TIME * pulse_speed - lp.y * 5.0);
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	EMISSION = glow * (vein * pulse * 2.2 + fres * 0.25) * glow_amount + vec3(flash * 1.8);
}
"""


# ============================================================== materials

static func thorn_robot(base: BaseMaterial3D, glow: Color, unit_scale: float, coverage := 0.5) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _shader("thorn_robot", THORN_ROBOT)
	m.set_shader_parameter("albedo_tex", base.albedo_texture)
	m.set_shader_parameter("albedo_mul", base.albedo_color)
	if base.normal_enabled and base.normal_texture:
		m.set_shader_parameter("use_normal", true)
		m.set_shader_parameter("normal_tex", base.normal_texture)
	if base.roughness_texture:
		m.set_shader_parameter("use_orm", true)
		m.set_shader_parameter("orm_tex", base.roughness_texture)
	else:
		m.set_shader_parameter("roughness", base.roughness)
		m.set_shader_parameter("metallic", base.metallic)
	m.set_shader_parameter("glow", glow)
	m.set_shader_parameter("unit_scale", unit_scale)
	m.set_shader_parameter("coverage", coverage)
	m.set_shader_parameter("pulse_speed", randf_range(1.8, 2.8))
	return m


static func sky_material() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _shader("sky", SKY)
	m.set_shader_parameter("weather", noise_tex(Color.BLACK, Color.WHITE, 0.012, 1024, 6))
	return m


## A crown of arched leaves and short satellite blades, all opaque. Store
## relative height in UV so the wind pins both short grass and reeds at the root.
static func grass_clump(height: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 14:
		var dir := Vector3(cos(i * 2.4), 0, sin(i * 2.4))
		var tall := i < 4
		var radius := 0.035 + 0.019 * i
		var axis := dir.cross(Vector3.UP)
		var across := axis * (0.021 if tall else 0.015)
		var root := dir * radius - Vector3.UP * (height * 0.5 + radius * 0.22)
		var h := height * ((0.85 if tall else 0.52) + 0.16 * sin(i * 1.8 + 0.6))
		var tip := root + Vector3.UP * h + dir * (0.16 + 0.07 * sin(i * 2.8))
		var bend := root.lerp(tip, 0.56) + Vector3.UP * 0.06 - dir * 0.045
		st.set_normal((Vector3.UP * 0.67 - dir + axis * 0.4).normalized())
		var verts := [root - across, root + across, bend - across * 0.67, bend + across * 0.67, tip]
		var uv := [Vector2.ZERO, Vector2.RIGHT, Vector2(0, 0.52), Vector2(1, 0.52), Vector2(0.5, 1)]
		for j in ([0, 1, 2, 2, 1, 3, 2, 3, 4] if tall else [0, 1, 4]):
			st.set_uv(uv[j] * Vector2(1.0, h / height))
			st.add_vertex(verts[j])
	st.index()
	return st.commit()


## Short blades in the near field. Each texel stores terrain elevation and
## growth at the corresponding one-metre terrain vertex. No CPU updates,
## per-chunk nodes or shadow passes as the player crosses the map.
static func understory(arena: Node, park: bool) -> void:
	var offset: Vector2i = Vector2i.ONE * arena.grid_half
	var size: int = arena.grid_half * 2 + 1
	var data := PackedFloat32Array()
	data.resize(size * size * 2)
	var heights: PackedFloat32Array = arena.heights
	var path: PackedFloat32Array = arena.path_mask
	var wet: PackedFloat32Array = arena.wet_mask
	for i in heights.size():
		data[i * 2] = heights[i]
		data[i * 2 + 1] = wet[i] if park else 1.0 - maxf(wet[i], path[i])
	# Keep structures clear, letting grass creep up to their edges.
	for rect: Rect2 in arena.occupied:
		var clear := rect.grow(-minf(1.65, minf(rect.size.x, rect.size.y) * 0.1))
		if not clear.has_area():
			continue
		var start := Vector2i(clear.position.ceil()) + offset
		var end := Vector2i(clear.end.floor()) + offset
		for z in range(maxi(start.y, 0), mini(end.y + 1, size)):
			for x in range(maxi(start.x, 0), mini(end.x + 1, size)):
				data[(z * size + x) * 2 + 1] = 0.0
	var image := Image.create_from_data(size, size, false, Image.FORMAT_RGF, data.to_byte_array())
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://scripts/understory.gdshader")
	mat.set_shader_parameter("ground", ImageTexture.create_from_image(image))
	mat.set_shader_parameter("clumping", arena.grass_clumping)
	register_wind(mat)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 6:
		var dir := Vector3.RIGHT.rotated(Vector3.UP, i * 2.4)
		var width := dir.cross(Vector3.UP) * 0.014
		var root := dir * (0.01 * i)
		st.set_uv(Vector2.ZERO)
		st.add_vertex(root - width)
		st.add_vertex(root + width)
		st.set_uv(Vector2.DOWN)
		st.add_vertex(root + dir * (0.038 + 0.012 * i) + Vector3.UP * (0.205 - 0.018 * i))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = st.commit()
	mm.instance_count = 128 * 128
	var field := MultiMeshInstance3D.new()
	field.name = "NearGrass"
	field.multimesh = mm
	field.material_override = mat
	field.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	field.custom_aabb = AABB(Vector3(-arena.half, minf(arena.nav_y.x, -4.0), -arena.half), Vector3(arena.half * 2, 40.0 - minf(arena.nav_y.x + 4.0, 0.0), arena.half * 2))
	arena.deco.add_child(field)
	arena.density_mms.append([mm, mm.instance_count])


static func grass_material() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _shader("grass", GRASS)
	register_wind(m)
	return m


static func foliage_material(tex: Texture2D, tint: Color, sway := 1.0, translucency := 0.6, sway_height := 0.0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.set_shader_parameter("sway_height", sway_height)
	m.shader = _shader("foliage", FOLIAGE)
	m.set_shader_parameter("leaf_tex", tex)
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("sway", sway)
	m.set_shader_parameter("translucency", translucency)
	register_wind(m)
	return m


## Photoscanned (Poly Haven, CC0) textures, fetched by tools/fetch_assets.py.
const HD_DIR := "res://assets/third_party/polyhaven/"
## Default structure cover colour (the shader's moss_color).
const MOSS := Color(0.13, 0.21, 0.07)
## Set by main.gd from the "materials" setting before the level is built.
static var use_hd := false


static func hd_available() -> bool:
	return ResourceLoader.exists(HD_DIR + "leafy_grass/leafy_grass_diff.jpg")


## [albedo, normal, orm] for one Poly Haven material.
static func hd_maps(name: String) -> Array:
	var base := HD_DIR + name + "/" + name
	return [load(base + "_diff.jpg"), load(base + "_nor_gl.jpg"), load(base + "_arm.jpg")]


## The jungle's ground. A level passes its own dictionary with the same keys
## (any it leaves out fall back to these) to terrain_material().
const JUNGLE_TERRAIN := {
	# Poly Haven material per layer: base ground, trails (vertex red),
	# mud (vertex green), steep slopes
	"hd_layers": {"grass": "leafy_grass", "dirt": "forest_ground_04", "mud": "mud_forest", "rock": "mossy_rock"},
	# extra shader parameters for the photoscanned shader (grass_tint, *_tile, wet_amount, macro_dirt ...)
	"hd_params": {},
	# [dark, light] noise colours per layer without the texture pack
	"proc_colors": {"grass": [Color(0.12, 0.2, 0.06), Color(0.3, 0.36, 0.12)],
		"dirt": [Color(0.2, 0.15, 0.09), Color(0.38, 0.3, 0.19)],
		"mud": [Color(0.08, 0.07, 0.05), Color(0.2, 0.17, 0.11)]},
	"proc_params": {},
}


static func terrain_material(cfg: Dictionary = {}, finish: ShaderInclude = null) -> ShaderMaterial:
	var c := JUNGLE_TERRAIN.duplicate()
	c.merge(cfg, true)
	var m := ShaderMaterial.new()
	var key := "terrain_pbr" if use_hd else "terrain"
	var code := TERRAIN_PBR if use_hd else TERRAIN
	if finish:
		key += "|" + finish.resource_path
		code = code.replace("/* ground_finish */", "#define GROUND_FINISH\n" + finish.code)
	m.shader = _shader(key, code)
	var lawn := Vector2(float(c.hd_layers.grass == "leafy_grass"), float(c.hd_layers.mud == "leafy_grass"))
	if lawn != Vector2.ZERO:
		m.set_shader_parameter("thatch", load("res://assets/surfaces/thatch.png"))
		m.set_shader_parameter("lawn_layer", lawn)
	if use_hd:
		for layer in ["grass", "dirt", "mud", "rock"]:
			var maps := hd_maps(c.hd_layers[layer])
			m.set_shader_parameter(layer + "_alb", maps[0])
			m.set_shader_parameter(layer + "_nrm", maps[1])
			m.set_shader_parameter(layer + "_orm", maps[2])
		m.set_shader_parameter("mask_tex", noise_tex(Color.BLACK, Color.WHITE, 0.03, 256, 3, true))
		for k in c.hd_params:
			m.set_shader_parameter(k, c.hd_params[k])
		return m
	var pc: Dictionary = c.proc_colors
	m.set_shader_parameter("grass_tex", noise_tex(pc.grass[0], pc.grass[1], 0.05, 512, 3, true))
	m.set_shader_parameter("dirt_tex", noise_tex(pc.dirt[0], pc.dirt[1], 0.08, 256, 4, true))
	m.set_shader_parameter("mud_tex", noise_tex(pc.mud[0], pc.mud[1], 0.06, 256, 4, true))
	m.set_shader_parameter("mask_tex", noise_tex(Color.BLACK, Color.WHITE, 0.03, 256, 3, true))
	m.set_shader_parameter("normal_tex", normal_tex(0.09, 512, 6.0))
	for k in c.proc_params:
		m.set_shader_parameter(k, c.proc_params[k])
	return m


## Structure material from a photoscanned texture set. scale_f is texture
## repeats per metre; tint multiplies the albedo; rough / metal scale the
## texture's own roughness and metalness.
## `cover` is what creeps up from the ground and settles on top: moss in the
## jungle, drifted sand in the desert.
static func hd_structure_material(name: String, scale_f := 0.5, tint := Color(1, 1, 1), moss := 0.5, rough := 1.0, metal := 1.0, grime := 0.35, normal_k := 1.0, cover := MOSS) -> ShaderMaterial:
	var key := "hdm|%s|%s|%s|%s|%s|%s|%s|%s|%s" % [name, scale_f, tint, moss, rough, metal, grime, normal_k, cover]
	if _cache.has(key):
		return _cache[key]
	var m := ShaderMaterial.new()
	m.shader = _shader("structure_pbr", STRUCTURE.replace("shader_type spatial;", "shader_type spatial;\n#define PBR"))
	var maps := hd_maps(name)
	m.set_shader_parameter("base_tex", maps[0])
	m.set_shader_parameter("normal_tex", maps[1])
	m.set_shader_parameter("orm_tex", maps[2])
	m.set_shader_parameter("moss_noise", noise_tex(Color.BLACK, Color.WHITE, 0.035, 256, 4, true))
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("moss_amount", moss)
	m.set_shader_parameter("tex_scale", scale_f)
	m.set_shader_parameter("rough", rough)
	m.set_shader_parameter("metal", metal)
	m.set_shader_parameter("grime", grime)
	m.set_shader_parameter("normal_strength", normal_k)
	m.set_shader_parameter("moss_color", cover)
	_cache[key] = m
	return m


static func structure_material(c0: Color, c1: Color, moss := 0.5, scale_f := 0.3, rough := 0.85, metal := 0.0, freq := 0.06, bump := 4.0, cover := MOSS) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _shader("structure", STRUCTURE)
	m.set_shader_parameter("base_tex", noise_tex(c0, c1, freq, 256, 4, true))
	m.set_shader_parameter("normal_tex", normal_tex(freq * 1.5, 256, bump))
	m.set_shader_parameter("moss_noise", noise_tex(Color.BLACK, Color.WHITE, 0.035, 256, 4, true))
	m.set_shader_parameter("moss_amount", moss)
	m.set_shader_parameter("tex_scale", scale_f)
	m.set_shader_parameter("rough", rough)
	m.set_shader_parameter("metal", metal)
	m.set_shader_parameter("moss_color", cover)
	return m


static func deck_material(exterior := false) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://scripts/deck.gdshader")
	mat.set_shader_parameter("plate", preload("res://assets/surfaces/deck.png"))
	mat.set_shader_parameter("patina", noise_tex(Color.BLACK, Color.WHITE, 0.065, 512, 5, true))
	mat.set_shader_parameter("exterior", exterior)
	if exterior:
		mat.set_shader_parameter("enamel", Color(0.51, 0.53, 0.52))
	return mat


static func water_material() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _shader("water", WATER)
	m.set_shader_parameter("n1", normal_tex(0.04, 256, 8.0))
	return m


static func enemy_skin(albedo: Color, glow: Color, glow_amount := 1.0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _shader("enemy_skin", ENEMY_SKIN)
	m.set_shader_parameter("cells", noise_tex(Color.BLACK, Color.WHITE, 0.06))
	m.set_shader_parameter("albedo", albedo)
	m.set_shader_parameter("glow", glow)
	m.set_shader_parameter("glow_amount", glow_amount)
	m.set_shader_parameter("pulse_speed", randf_range(1.8, 2.8))
	return m


# ============================================================== textures

static func noise_tex(c0: Color, c1: Color, freq := 0.05, sz := 256, octaves := 4, seamless := true) -> NoiseTexture2D:
	var key := "nt|%s|%s|%s|%s|%s" % [c0, c1, freq, sz, octaves]
	if _cache.has(key):
		return _cache[key]
	var n := FastNoiseLite.new()
	n.frequency = freq
	n.fractal_octaves = octaves
	n.seed = hash(key) % 10000
	var t := NoiseTexture2D.new()
	t.width = sz
	t.height = sz
	t.seamless = seamless
	t.generate_mipmaps = true
	t.noise = n
	var g := Gradient.new()
	g.set_color(0, c0)
	g.set_color(1, c1)
	t.color_ramp = g
	_cache[key] = t
	return t


static func normal_tex(freq := 0.08, sz := 256, bump := 5.0) -> NoiseTexture2D:
	var key := "nm|%s|%s|%s" % [freq, sz, bump]
	if _cache.has(key):
		return _cache[key]
	var n := FastNoiseLite.new()
	n.frequency = freq
	n.fractal_octaves = 5
	n.seed = hash(key) % 10000
	var t := NoiseTexture2D.new()
	t.width = sz
	t.height = sz
	t.seamless = true
	t.as_normal_map = true
	t.bump_strength = bump
	t.generate_mipmaps = true
	t.noise = n
	_cache[key] = t
	return t


## Bark: vertically elongated noise (wide texture squeezed into square UVs).
static func bark_material(c0: Color, c1: Color) -> StandardMaterial3D:
	var key := "bark|%s|%s" % [c0, c1]
	if _cache.has(key):
		return _cache[key]
	var n := FastNoiseLite.new()
	n.frequency = 0.03
	n.fractal_octaves = 4
	var t := NoiseTexture2D.new()
	t.width = 512
	t.height = 64
	t.seamless = true
	t.noise = n
	var g := Gradient.new()
	g.set_color(0, c0)
	g.set_color(1, c1)
	t.color_ramp = g
	var nt := NoiseTexture2D.new()
	nt.width = 512
	nt.height = 64
	nt.seamless = true
	nt.noise = n
	nt.as_normal_map = true
	nt.bump_strength = 10.0
	var m := StandardMaterial3D.new()
	m.albedo_texture = t
	m.normal_enabled = true
	m.normal_texture = nt
	m.normal_scale = 1.2
	m.roughness = 0.95
	m.uv1_scale = Vector3(2.0, 1.0, 1.0)
	_cache[key] = m
	return m


## A circular cluster of individually drawn leaves with alpha.
static func leaf_cluster_texture(seed_v: int, base: Color, light: Color) -> ImageTexture:
	var key := "leaf|%s" % seed_v
	if _cache.has(key):
		return _cache[key]
	var size := 160
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	img.fill(Color(base.r, base.g, base.b, 0.0))
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var half := size * 0.5
	for i in 85:
		var a := rng.randf() * TAU
		var r := sqrt(rng.randf()) * 0.42 * size
		var c := Vector2(half, half) + Vector2(cos(a), sin(a)) * r
		var ll := rng.randf_range(0.08, 0.14) * size
		var w := ll * rng.randf_range(0.32, 0.45)
		var ang := a + rng.randf_range(-0.9, 0.9)
		var dir := Vector2(cos(ang), sin(ang))
		var nrm := Vector2(-dir.y, dir.x)
		var col := base.lerp(light, rng.randf())
		col = col.darkened(0.25 * (1.0 - r / (0.42 * size)))  # inner leaves darker
		for y in range(maxi(0, int(c.y - ll)), mini(size, int(c.y + ll) + 1)):
			for x in range(maxi(0, int(c.x - ll)), mini(size, int(c.x + ll) + 1)):
				var p := Vector2(x, y) - c
				var u := p.dot(dir) / ll
				var v := p.dot(nrm) / w
				if absf(u) < 1.0 and absf(v) < 1.0 - u * u:
					var pc := col
					if absf(v) < 0.1:
						pc = pc.darkened(0.3)
					pc = pc.lightened((u + 1.0) * 0.06)
					img.set_pixel(x, y, Color(pc.r, pc.g, pc.b, 1.0))
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex


## A single fern / palm frond: stem with leaflets, tip at v=0.
static func frond_texture(base: Color, light: Color) -> ImageTexture:
	var key := "frond|%s" % base
	if _cache.has(key):
		return _cache[key]
	var wdt := 64
	var hgt := 256
	var img := Image.create(wdt, hgt, false, Image.FORMAT_RGBA8)
	img.fill(Color(base.r, base.g, base.b, 0.0))
	var cx := wdt / 2
	for y in hgt:
		for dx in [-1, 0, 1]:
			img.set_pixel(cx + dx, y, base.darkened(0.3))
	var y0 := 8
	while y0 < hgt - 4:
		var t := float(y0) / hgt
		var length := int(28.0 * sin(clampf(t * 1.15, 0.0, 1.0) * PI * 0.5 + 0.25) * (0.35 + 0.65 * t))
		for side in [-1, 1]:
			var col := base.lerp(light, randf())
			for k in length:
				var x: int = cx + side * (k + 2)
				var yy := y0 - int(k * 0.55)
				for th in range(-1, 2):
					var py := yy + th
					if x >= 0 and x < wdt and py >= 0 and py < hgt:
						img.set_pixel(x, py, Color(col.r, col.g, col.b, 1.0).lightened(float(k) / length * 0.12))
		y0 += 5
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex


static func decal_texture(kind: String) -> ImageTexture:
	var key := "decal|" + kind
	if _cache.has(key):
		return _cache[key]
	var size := 64 if kind == "hole" else 128
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var n := FastNoiseLite.new()
	n.frequency = 0.08 if kind == "hole" else 0.05
	var c := Vector2(size, size) * 0.5
	for y in size:
		for x in size:
			var d := Vector2(x, y).distance_to(c) / (size * 0.5)
			var nv := n.get_noise_2d(x, y) * 0.5 + 0.5
			var a := 0.0
			var col := Color(0.03, 0.03, 0.025)
			if kind == "hole":
				a = 1.0 - smoothstep(0.18, 0.24, d)
				var ring := (1.0 - smoothstep(0.25, 0.9 + nv * 0.2, d)) * 0.55
				a = maxf(a, ring)
				col = Color(0.02, 0.02, 0.02) if d < 0.24 else Color(0.12, 0.11, 0.09)
			else:
				a = (1.0 - smoothstep(0.2, 1.0, d + (nv - 0.5) * 0.5)) * 0.85
				col = Color(0.03, 0.025, 0.02).lerp(Color(0.12, 0.08, 0.05), nv)
			img.set_pixel(x, y, Color(col.r, col.g, col.b, clampf(a, 0.0, 1.0)))
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex


# ============================================================== meshes

## Cluster of crossed leaf cards with outward "spherical" normals.
static func canopy_mesh(seed_v: int, cards := 14) -> ArrayMesh:
	var key := "canopy|%s|%s" % [seed_v, cards]
	if _cache.has(key):
		return _cache[key]
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in cards:
		var c := Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.6, 0.6), rng.randf_range(-1, 1))
		if c.length() > 1.0:
			c = c.normalized() * rng.randf_range(0.3, 1.0)
		c.y *= 0.55
		var b := Basis.from_euler(Vector3(rng.randf_range(-0.7, 0.7), rng.randf() * TAU, rng.randf_range(-0.4, 0.4)))
		var s := rng.randf_range(0.9, 1.25)
		var right := b.x * s
		var up := b.z * s
		var ao := clampf(0.55 + 0.35 * (c.y + 0.4) + 0.2 * c.length(), 0.45, 1.0)
		var corners := [c - right - up, c + right - up, c + right + up, c - right + up]
		var uvs := [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]
		for idx in [0, 1, 2, 0, 2, 3]:
			var v: Vector3 = corners[idx]
			st.set_color(Color(ao, ao, ao))
			st.set_uv(uvs[idx])
			st.set_normal((v * Vector3(1.0, 1.6, 1.0)).normalized())
			st.add_vertex(v)
	var mesh := st.commit()
	_cache[key] = mesh
	return mesh


## One drooping frond strip along -Z, length 1, width 1 (scale per use).
static func _frond_into(st: SurfaceTool, xf: Transform3D, droop: float, segs := 5) -> void:
	for i in segs:
		var t0 := float(i) / segs
		var t1 := float(i + 1) / segs
		var p0 := Vector3(0, -droop * t0 * t0, -t0)
		var p1 := Vector3(0, -droop * t1 * t1, -t1)
		var hw0 := 0.5
		var hw1 := 0.5
		var quad := [p0 + Vector3(-hw0, 0, 0), p0 + Vector3(hw0, 0, 0), p1 + Vector3(hw1, 0, 0), p1 + Vector3(-hw1, 0, 0)]
		var uvq := [Vector2(0, 1.0 - t0), Vector2(1, 1.0 - t0), Vector2(1, 1.0 - t1), Vector2(0, 1.0 - t1)]
		for idx in [0, 1, 2, 0, 2, 3]:
			var v: Vector3 = quad[idx]
			st.set_color(Color(1, 1, 1))
			st.set_uv(uvq[idx])
			st.set_normal((xf.basis * Vector3(0, 1, 0)).normalized())
			st.add_vertex(xf * v)


static func frond_mesh(droop := 0.6) -> ArrayMesh:
	var key := "frond_mesh|%s" % droop
	if _cache.has(key):
		return _cache[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_frond_into(st, Transform3D.IDENTITY, droop)
	var mesh := st.commit()
	_cache[key] = mesh
	return mesh


## A fern clump: several fronds radiating from the centre, rising then drooping.
static func fern_mesh() -> ArrayMesh:
	if _cache.has("fern"):
		return _cache["fern"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 7
	for i in n:
		var a := TAU * i / n + 0.3 * sin(i * 3.7)
		var xf := Transform3D(Basis(Vector3.UP, a) * Basis(Vector3.RIGHT, 0.55) * Basis.from_scale(Vector3(0.35, 1.0, 1.0)), Vector3.ZERO)
		_frond_into(st, xf, 1.2)
	var mesh := st.commit()
	_cache["fern"] = mesh
	return mesh


## Opaque parallax behind a recessed pane. Use local box coordinates so
## panes batched into wall-length ribbons still have room-sized subdivisions.
const WINDOWS := """
shader_type spatial;
uniform vec3 room_light : source_color = vec3(0.0);
uniform bool burning = false;
// a power cut spreading from (x, y) and z metres out so far, block by block
uniform vec3 cut = vec3(0.0);
varying vec3 local;
varying vec3 dims;
varying vec3 world;
void vertex() {
	local = VERTEX;
	dims = vec3(length(MODEL_MATRIX[0].xyz),length(MODEL_MATRIX[1].xyz),length(MODEL_MATRIX[2].xyz));
	world = MODEL_MATRIX[3].xyz;
}
void fragment() {
	bool side = dims.x < dims.z;
	float width = side ? dims.z : dims.x;
	float panes = max(1.0, round(width / 1.5));
	vec2 uv = vec2(fract(((side ? local.z : local.x)+0.5)*panes),local.y+0.5);
	float seed = fract(sin(dot(floor(world),vec3(13.1,49.5,72.8))) * 751.45);
	vec2 ray = vec2(dot(VIEW,TANGENT),dot(VIEW,BINORMAL))/max(dot(VIEW,NORMAL),0.25);
	vec2 interior = uv - ray*0.28;
	float frame = min(min(uv.x,1.0-uv.x),min(uv.y,1.0-uv.y));
	float behind = step(0.0,interior.x)*step(interior.x,1.0)*step(0.0,interior.y)*step(interior.y,1.0);
	float blind = step(0.54+seed*0.51,uv.y) * (0.72 + 0.28*step(0.4,fract(uv.y*19.0)));
	vec3 room = mix(vec3(0.013,0.027,0.044),vec3(0.079,0.118,0.144),behind);
	room = mix(room,vec3(0.19,0.21,0.21),blind);
	float pane = smoothstep(0.018, 0.042, frame);
	float stile = smoothstep(0.009, 0.022, abs(uv.x - 0.5));
	float rail = smoothstep(0.012, 0.03, abs(uv.y - 0.7));
	pane *= min(stile, rail);
	float shade = 0.25 + 0.75 * behind * (1.0 - 0.67 * blind);
	EMISSION = room_light * COLOR.rgb * shade * pane * (0.45 + 1.25 * uv.y);
	EMISSION *= step(cut.z, distance(floor(world.xz / 22.0) * 22.0, cut.xy));
	if (burning) {
		float flicker = sin(uv.x * 17.0 + TIME * 5.0 + seed * 23.0) * 0.13;
		float heat = 1.0 - smoothstep(0.0, 0.94, uv.y + flicker + 0.09*sin(TIME * 13.0 + uv.x * 31.0));
		EMISSION = pane * vec3(3.6, 0.73 * heat, 0.055) * heat;
		room *= 0.14;
	}
	ALBEDO = mix(vec3(0.035),room,pane);
	ROUGHNESS = mix(0.55,0.11,pane);
	METALLIC = 0.34;
	SPECULAR = 0.83;
}
"""


static func windows(room_light := Color.BLACK, burning := false) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _shader("windows", WINDOWS)
	m.set_shader_parameter("room_light", room_light)
	m.set_shader_parameter("burning", burning)
	return m


## Soft smoke cards. Keep the emitter scale and offset while facing the
## camera. The noise drifts at two rates, and the particle ramp fades it out.
const PLUME := """
shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled;
uniform sampler2D cloud : filter_linear_mipmap, repeat_enable;
varying vec2 drift;
void vertex() {
	float size = length(MODEL_MATRIX[0].xyz);
	drift = MODEL_MATRIX[3].xz * 0.071;
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0]*size, INV_VIEW_MATRIX[1]*size,
		INV_VIEW_MATRIX[2]*size, MODEL_MATRIX[3]);
}
void fragment() {
	float a = texture(cloud,UV*0.38+drift+vec2(0.0,TIME*0.042)).r;
	float b = texture(cloud,UV*0.82-drift+vec2(TIME*0.021,TIME*0.064)).r;
	float density = smoothstep(0.31,0.71,a*0.68+b*0.32);
	float edge = 1.0-smoothstep(0.09,0.49,length(UV-0.5)+(b-0.5)*0.14);
	ALBEDO = mix(vec3(0.025,0.023,0.022),vec3(0.105,0.093,0.081),density);
	ALPHA = edge * density * COLOR.a * 0.78;
}
"""


static func smoke_cards(p: CPUParticles3D, size: float) -> void:
	var m := ShaderMaterial.new()
	m.shader = _shader("plume", PLUME)
	m.set_shader_parameter("cloud", noise_tex(Color.BLACK, Color.WHITE, 0.033, 256, 5))
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * size
	quad.material = m
	p.mesh = quad
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1, 1, 1, 0.42))
	ramp.add_point(0.18, Color.WHITE)
	ramp.set_color(2, Color(1, 1, 1, 0))
	p.color_ramp = ramp
