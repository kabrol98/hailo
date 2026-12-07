extends "res://scripts/arena.gd"
## Level: Frost Array. A polar radar station on a windswept ice shelf ringed by
## ice cliffs: a red-clad station with a radome on the roof and a module on
## stilts, an icebreaker frozen into a lake to the south-west, a fuel depot with
## a Quonset hangar and snowcat wrecks to the east, a radio mast field to the
## north-east and, to the north-west, a Thorn seed frozen into glacial ice.
## The Thorn come in through eight gaps in the cliffs.

## Ground layers: powder snow, trodden snow, wind-scoured snow, cliff rock.
const ARCTIC_GROUND := {
	"hd_layers": {"grass": "snow_02", "dirt": "snow_01", "mud": "snow_field_aerial", "rock": "dark_rock_02"},
	"hd_params": {"grass_tint": Color(0.95, 0.97, 1.0), "grass_saturation": 1.0, "wet_amount": 0.0,
		"grass_tile": 0.14, "dirt_tile": 0.2, "mud_tile": 0.09, "rock_tile": 0.07},
	"proc_colors": {"grass": [Color(0.7, 0.74, 0.8), Color(0.86, 0.89, 0.93)],
		"dirt": [Color(0.55, 0.58, 0.64), Color(0.74, 0.77, 0.82)],
		"mud": [Color(0.42, 0.44, 0.48), Color(0.62, 0.64, 0.68)]},
	"proc_params": {"wet_amount": 0.0},
}

## Lake ice: deep blue-green under a pale skin, frost patches, two scales of cracks.
const ICE := """
shader_type spatial;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform vec3 deep : source_color = vec3(0.16, 0.3, 0.38);
uniform vec3 pale : source_color = vec3(0.55, 0.68, 0.76);
uniform vec3 frost : source_color = vec3(0.78, 0.83, 0.88);
varying vec3 wpos;
vec2 h2(vec2 p) {
	p = vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)));
	return fract(sin(p) * 43758.5453);
}
// distance to the nearest cell edge (Voronoi F2 - F1)
float cells(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	float d1 = 8.0;
	float d2 = 8.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 g = vec2(float(x), float(y));
			vec2 r = g + h2(i + g) - f;
			float d = dot(r, r);
			if (d < d1) { d2 = d1; d1 = d; } else if (d < d2) { d2 = d; }
		}
	}
	return sqrt(d2) - sqrt(d1);
}
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec2 p = wpos.xz;
	float n = texture(noise_tex, p * 0.025).r;
	float n2 = texture(noise_tex, p * 0.09 + 0.31).r;
	float big = cells(p * 0.22 + n * 1.2);
	float small = cells(p * 0.9 + 3.7);
	float crack = (1.0 - smoothstep(0.0, 0.04, big)) * 0.85 + (1.0 - smoothstep(0.0, 0.025, small)) * 0.3;
	float fr = smoothstep(0.52, 0.78, n2 * 0.65 + n * 0.55);
	vec3 col = mix(deep, pale, smoothstep(0.25, 0.8, n));
	col = mix(col, frost, clamp(crack, 0.0, 1.0) * 0.65);
	col = mix(col, frost, fr * 0.85);
	ALBEDO = col;
	ROUGHNESS = mix(0.04, 0.55, max(fr, crack * 0.4));
	SPECULAR = 0.6;
	// cracks read as faint grooves
	vec2 e = vec2(0.08, 0.0);
	float gx = cells((p + e.xy) * 0.22 + n * 1.2) - big;
	float gz = cells((p + e.yx) * 0.22 + n * 1.2) - big;
	vec3 nw = normalize(vec3(-gx * 2.0, 1.0, -gz * 2.0));
	NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);
}
"""

const STATION_Z := -3.0
const LAKE := Vector2(-28, 31)
const LAKE_R := Vector2(16, 10.5)
const SHIP := Vector3(-29, 0, 31)
const SHIP_YAW := 1.32
const SEED := Vector3(-33, 0, -32)
const DEPOT := Vector3(36, 0, 15)
const MASTS := Vector3(33, 0, -34)
const ICE_Y := -0.4

var drift_noise := FastNoiseLite.new()
var cliff_noise := FastNoiseLite.new()
var m_cone: CylinderMesh
var m_cap: CapsuleMesh
var snow: CPUParticles3D
## Jagged, flat-shaded ice chunks (a few variants).
var shards: Array = []


func _init() -> void:
	level_seed = 6151
	cover_color = Color(0.8, 0.84, 0.9)   # snow settles on top and drifts up the walls
	player_spawn = Vector3(0, 0.5, 9)


func _layout() -> void:
	_define_zones()
	_terrain()
	_bounds()
	_spawn_markers()
	_station()
	_towers()
	_yard()
	_lake()
	_ship()
	_depot()
	_mast_field()
	_seed()
	_barrels()
	_glacier()
	_rocks()
	_pines()
	_flag_lines()
	_tussocks()
	_snowfall()


func _terrain_material() -> Material:
	return Shaders.terrain_material(ARCTIC_GROUND)


# ---------------------------------------------------------------- materials

func _make_hd_materials() -> void:
	super()
	var c := cover_color
	mats["concrete"] = Shaders.hd_structure_material("concrete_wall_004", 0.33, Color(1.05, 1.06, 1.1), 0.85, 1.0, 0.0, 0.2, 1.0, c)
	mats["rock"] = Shaders.hd_structure_material("dark_rock_02", 0.22, Color(1.0, 1.02, 1.08), 0.95, 1.0, 0.0, 0.1, 1.0, c)
	mats["clad"] = Shaders.hd_structure_material("box_profile_metal_sheet", 0.42, Color(1.15, 1.0, 1.0), 0.45, 1.0, 0.8, 0.2, 1.0, c)
	mats["shed"] = Shaders.hd_structure_material("worn_corrugated_iron", 0.35, Color(1.05, 1.08, 1.12), 0.75, 1.0, 1.0, 0.2, 1.0, c)
	mats["metal"] = Shaders.hd_structure_material("metal_plate", 0.5, Color(0.8, 0.83, 0.88), 0.6, 1.0, 1.0, 0.2, 1.0, c)
	mats["hull"] = Shaders.hd_structure_material("green_metal_rust", 0.3, Color(2.7, 0.62, 0.5), 0.4, 1.0, 0.6, 0.2, 1.0, c)
	mats["orange"] = Shaders.hd_structure_material("green_metal_rust", 0.45, Color(2.3, 1.0, 0.42), 0.4, 1.0, 0.8, 0.2, 1.0, c)
	mats["blue"] = Shaders.hd_structure_material("green_metal_rust", 0.4, Color(0.62, 0.9, 1.6), 0.45, 1.0, 1.0, 0.2, 1.0, c)
	mats["crate"] = Shaders.hd_structure_material("weathered_planks", 0.9, Color(0.9, 0.82, 0.7), 0.8, 1.0, 0.0, 0.2, 1.0, c)
	mats["wood"] = Shaders.hd_structure_material("weathered_planks", 0.45, Color(0.95, 0.9, 0.85), 0.7, 1.0, 0.0, 0.3, 1.0, c)
	mats["sandbag"] = Shaders.structure_material(Color(0.55, 0.57, 0.56), Color(0.74, 0.76, 0.75), 0.6, 1.4, 1.0, 0.0, 0.1, 9.0, c)


func _make_procedural_materials() -> void:
	super()
	var c := cover_color
	mats["concrete"] = Shaders.structure_material(Color(0.5, 0.51, 0.52), Color(0.64, 0.65, 0.66), 0.65, 0.12, 0.88, 0.0, 0.05, 3.0, c)
	mats["rock"] = Shaders.structure_material(Color(0.16, 0.16, 0.17), Color(0.32, 0.32, 0.34), 0.85, 0.45, 1.0, 0.0, 0.07, 8.0, c)
	mats["clad"] = Shaders.structure_material(Color(0.42, 0.08, 0.06), Color(0.56, 0.13, 0.1), 0.45, 0.4, 0.5, 0.5, 0.1, 2.0, c)
	mats["shed"] = Shaders.structure_material(Color(0.36, 0.37, 0.38), Color(0.5, 0.51, 0.52), 0.55, 0.4, 0.55, 0.6, 0.1, 2.0, c)
	mats["metal"] = Shaders.structure_material(Color(0.24, 0.25, 0.27), Color(0.36, 0.37, 0.4), 0.4, 0.4, 0.5, 0.6, 0.1, 2.0, c)
	mats["hull"] = Shaders.structure_material(Color(0.34, 0.07, 0.05), Color(0.5, 0.14, 0.09), 0.4, 0.3, 0.7, 0.4, 0.08, 2.5, c)
	mats["orange"] = Shaders.structure_material(Color(0.6, 0.24, 0.05), Color(0.78, 0.36, 0.1), 0.4, 0.4, 0.6, 0.3, 0.08, 2.5, c)
	mats["blue"] = Shaders.structure_material(Color(0.1, 0.2, 0.34), Color(0.16, 0.28, 0.45), 0.45, 0.4, 0.6, 0.4, 0.08, 2.5, c)
	mats["crate"] = Shaders.structure_material(Color(0.33, 0.27, 0.19), Color(0.48, 0.4, 0.29), 0.5, 0.5, 0.85, 0.0, 0.08, 4.0, c)
	mats["wood"] = Shaders.structure_material(Color(0.3, 0.26, 0.21), Color(0.45, 0.4, 0.33), 0.5, 0.7, 0.9, 0.0, 0.12, 6.0, c)
	mats["sandbag"] = Shaders.structure_material(Color(0.55, 0.57, 0.56), Color(0.74, 0.76, 0.75), 0.6, 1.4, 1.0, 0.0, 0.1, 9.0, c)


func _make_materials() -> void:
	m_cone = CylinderMesh.new()
	m_cone.top_radius = 0.0
	m_cone.bottom_radius = 1.0
	m_cone.height = 1.0
	m_cone.radial_segments = 8
	m_cap = CapsuleMesh.new()
	m_cap.radius = 0.5
	m_cap.height = 2.0
	m_cap.radial_segments = 10
	m_cap.rings = 4
	for i in 3:
		shards.append(_shard_mesh(400 + i))
	super()
	mats["bark"] = Shaders.bark_material(Color(0.17, 0.13, 0.1), Color(0.33, 0.27, 0.21))
	# white paint: no photoscan for it, the procedural surface reads fine
	mats["white"] = Shaders.structure_material(Color(0.74, 0.76, 0.78), Color(0.84, 0.85, 0.87), 0.85, 0.35, 0.55, 0.15, 0.07, 1.5, cover_color)
	_std("radome", Color(0.86, 0.88, 0.9), 0.45)
	_std("dish", Color(0.82, 0.83, 0.85), 0.35, 0.5).cull_mode = BaseMaterial3D.CULL_DISABLED
	_std("tread", Color(0.05, 0.05, 0.055), 0.9)
	_std("glass", Color(0.08, 0.1, 0.12), 0.08, 0.3)
	_std("pine", Color(0.07, 0.15, 0.1), 0.9)
	_std("snowcap", Color(0.8, 0.84, 0.9), 0.85)
	var flag := _std("flag", Color(0.85, 0.18, 0.08), 0.8)
	flag.cull_mode = BaseMaterial3D.CULL_DISABLED
	_std("window", Color(0.05, 0.065, 0.08), 0.1, 0.4)
	var lit := StandardMaterial3D.new()
	lit.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lit.albedo_color = Color(1.5, 1.05, 0.62)
	mats["lit"] = lit
	var glacier := _std("glacier", Color(0.36, 0.56, 0.7), 0.2)
	glacier.rim_enabled = true
	glacier.rim = 0.4
	var clear := _std("clear_ice", Color(0.55, 0.78, 0.92, 0.5), 0.05)
	clear.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	clear.cull_mode = BaseMaterial3D.CULL_DISABLED
	clear.rim_enabled = true
	clear.rim = 0.6
	var beacon := StandardMaterial3D.new()
	beacon.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beacon.albedo_color = Color(4.0, 0.4, 0.2)
	mats["beacon"] = beacon
	var ice := ShaderMaterial.new()
	ice.shader = Shader.new()
	ice.shader.code = ICE
	ice.set_shader_parameter("noise_tex", Shaders.noise_tex(Color.BLACK, Color.WHITE, 0.04, 256, 4, true))
	mats["ice"] = ice
	mats["thorn"] = Shaders.enemy_skin(Color(0.25, 0.08, 0.12), Color(1.0, 0.25, 0.5), 2.0)
	kit_mat_override = {"rock": mats.rock}
	# snow lies as an even white layer, not shaded by the surface under it
	for m in mats.values():
		if m is ShaderMaterial:
			(m as ShaderMaterial).set_shader_parameter("cover_flat", 1.0)


## A low-poly sphere with its corners pushed in and out at random, flat
## shaded so every facet catches the light like broken ice.
func _shard_mesh(seed_v: int) -> ArrayMesh:
	var r := RandomNumberGenerator.new()
	r.seed = seed_v
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sm.radial_segments = 7
	sm.rings = 4
	var arr := sm.get_mesh_arrays()
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	# move coincident vertices (the UV seam) together so the shell stays closed
	var moved := {}
	for i in v.size():
		var key := Vector3i((v[i] * 1000.0).round())
		if not moved.has(key):
			moved[key] = v[i] * r.randf_range(0.7, 1.15) + Vector3(r.randf_range(-0.15, 0.15), r.randf_range(-0.1, 0.1), r.randf_range(-0.15, 0.15))
		v[i] = moved[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for t in range(0, idx.size(), 3):
		var a := v[idx[t]]
		var b := v[idx[t + 1]]
		var c := v[idx[t + 2]]
		var n := (b - a).cross(c - a)
		if n.length_squared() < 1e-8:
			continue
		n = n.normalized()
		if n.dot(a + b + c) < 0.0:
			n = -n
		for q in [a, b, c]:
			st.set_normal(n)
			st.add_vertex(q)
	return st.commit()


## Pines a cold blue-green with a frosted cast; dead grass the colour of straw.
func _kit_cfg(cat: String) -> Array:
	var c: Array = KIT_CFG[cat].duplicate()
	match cat:
		"tree":
			c[2] = Color(0.5, 0.52, 1.0)
			c[0] = 0.25
		"grass":
			c[2] = Color(1.0, 0.82, 0.9)
			c[0] = 1.2
		"bush":
			c[2] = Color(0.8, 0.75, 1.0)
	return c


## Snow on the pack's needles and leaves: its foliage shader plus a white
## layer on whatever faces up.
func _kit_flush() -> void:
	super()
	var code: String = Shaders.FOLIAGE.replace("uniform float translucency = 0.6;", """uniform float translucency = 0.6;
uniform vec3 snow_col : source_color = vec3(0.8, 0.84, 0.9);
uniform float snow = 0.85;""").replace("	ALBEDO = t.rgb * tint * COLOR.rgb;", """	vec3 n0 = (INV_VIEW_MATRIX * vec4(FRONT_FACING ? NORMAL : -NORMAL, 0.0)).xyz;
	float s = smoothstep(-0.2, 0.3, n0.y + (t.g - 0.35) * 0.8) * snow;
	ALBEDO = mix(t.rgb * tint * COLOR.rgb, snow_col, s);""").replace("	BACKLIGHT = t.rgb * tint * translucency;", "	BACKLIGHT = t.rgb * tint * translucency * (1.0 - s);")
	var sh := Shader.new()
	sh.code = code
	var done := {}
	for c in deco.get_children():
		var mmi := c as MultiMeshInstance3D
		if mmi == null or mmi.material_override != null or mmi.multimesh.mesh.get_surface_count() != 1:
			continue
		var fm := mmi.multimesh.mesh.surface_get_material(0) as ShaderMaterial
		if fm == null or fm.get_shader_parameter("leaf_tex") == null:
			continue
		var path: String = (fm.get_shader_parameter("leaf_tex") as Texture2D).resource_path.to_lower()
		if path.contains("grass"):
			continue
		if not done.has(fm):
			var m := ShaderMaterial.new()
			m.shader = sh
			for k in ["leaf_tex", "tint", "sway", "translucency", "sway_height", "wind_strength"]:
				m.set_shader_parameter(k, fm.get_shader_parameter(k))
			m.set_shader_parameter("snow_col", cover_color)
			Shaders._wind_mats.append(m)
			done[fm] = m
		mmi.material_override = done[fm]


# ---------------------------------------------------------------- terrain

func _define_zones() -> void:
	flat_zones = [
		[Vector2(0, STATION_Z), 23.0], [Vector2(-22, -14), 8.0], [Vector2(20, -16), 8.0],
		[Vector2(DEPOT.x, DEPOT.z), 13.0], [Vector2(MASTS.x, MASTS.z), 11.0], [Vector2(SEED.x, SEED.z), 12.0],
		[LAKE, 17.0],
	]
	var pts := [Vector3(56, 0, -12), Vector3(56, 0, 30), Vector3(-56, 0, 8), Vector3(-56, 0, -14),
		Vector3(4, 0, -56), Vector3(-14, 0, 56), Vector3(24, 0, 56), Vector3(52, 0, -52)]
	for p in pts:
		spawn_points.append(p)
		flat_zones.append([Vector2(p.x, p.z), 6.0])
	drift_noise.seed = 23
	drift_noise.frequency = 0.03
	drift_noise.fractal_octaves = 3
	hnoise2.seed = 11
	hnoise2.frequency = 0.2
	cliff_noise.seed = 91
	cliff_noise.frequency = 0.04
	cliff_noise.fractal_octaves = 4


## 0 at the lake's centre, 1 on its shore.
func _lake_e(p: Vector2) -> float:
	return ((p - LAKE) / LAKE_R).length()


func _raw_height(x: float, z: float) -> Array:
	var p := Vector2(x, z)
	# wind drifts: long ridges across the prevailing wind, fine sastrugi on top
	var d := drift_noise.get_noise_2d(x * 1.4, z * 0.6) * 0.5 + 0.5
	var h := pow(d, 1.4) * 2.4 + hnoise2.get_noise_2d(x * 0.5, z * 2.0) * 0.08
	var mask := 1.0
	for fz in flat_zones:
		mask = minf(mask, smoothstep(fz[1], fz[1] + 9.0, p.distance_to(fz[0])))
	h *= mask
	var wet := 0.0
	# frozen lake: a flat sheet with a scoured shore
	var e := _lake_e(p)
	h = lerpf(h, ICE_Y - 0.05, 1.0 - smoothstep(0.9, 1.15, e))
	wet = maxf(wet, (1.0 - smoothstep(1.0, 1.35, e)) * 0.85)
	# the seed punched a shallow crater with a raised rim
	var ds := p.distance_to(Vector2(SEED.x, SEED.z))
	h += -1.3 * (1.0 - smoothstep(0.0, 8.0, ds)) + 0.9 * exp(-pow((ds - 9.0) / 2.5, 2.0))
	wet = maxf(wet, (1.0 - smoothstep(6.0, 11.0, ds)) * 0.7)
	# wind-scoured ground around the fuel depot
	wet = maxf(wet, (1.0 - smoothstep(7.0, 14.0, p.distance_to(Vector2(DEPOT.x, DEPOT.z)))) * 0.45)
	# ice cliffs all round, cut open behind each spawn point
	var edge := maxf(absf(x), absf(z))
	var cliff := smoothstep(HALF + 0.5, HALF + 7.0, edge)
	if cliff > 0.0:
		var gap := 0.0
		for sp in spawn_points:
			var dir := Vector2(sp.x, sp.z).normalized()
			if p.dot(dir) > 40.0:
				var across := absf(p.x * dir.y - p.y * dir.x)
				gap = maxf(gap, 1.0 - smoothstep(4.0, 9.0, across))
		var top := 16.0 + cliff_noise.get_noise_2d(x, z) * 7.0 + (edge - HALF) * 0.2
		h = lerpf(h, maxf(h, top * (1.0 - gap * 0.88)), cliff)
	# trodden tracks from each gap to the station, and the yard
	var path := 0.0
	if edge < HALF + 4.0:
		for sp in spawn_points:
			var d2 := _seg_dist(p, Vector2(sp.x, sp.z), Vector2(0, 8))
			path = maxf(path, (1.0 - smoothstep(1.2, 3.0, d2)) * 0.8)
		path = maxf(path, (1.0 - smoothstep(9.0, 17.0, p.distance_to(Vector2(0, 5)))) * 0.7)
		path *= 0.7 + 0.6 * (hnoise2.get_noise_2d(x * 2.0, z * 2.0) * 0.5 + 0.5)
		path *= smoothstep(0.85, 1.0, e)
	return [h, clampf(path, 0.0, 1.0), clampf(wet, 0.0, 1.0)]


## Thorn growths mark each gap: glowing spikes pushed up through the snow.
func _spawn_markers() -> void:
	for p in spawn_points:
		_occupy(Vector2(p.x, p.z), Vector2(5, 5))
		var inward: Vector3 = (-p).normalized()
		var side := Vector3(-inward.z, 0, inward.x)
		for s in [-1.0, 1.0]:
			var base: Vector3 = p + side * 3.4 * s + inward * 2.0
			base.y = height_at(base.x, base.z)
			for k in 3:
				var off: Vector3 = side * s * (k * 0.45) - inward * (k * 0.3)
				var hgt := 2.8 - k * 0.7
				_deco_mesh(m_cone, mats.thorn, base + off + Vector3.UP * hgt * 0.45, Vector3(0.28, hgt, 0.28),
					Vector3(rng.randf_range(-0.25, 0.25), 0, s * rng.randf_range(0.1, 0.3)), null, false)
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.3, 0.55)
		l.light_energy = 0.8
		l.omni_range = 7.0
		l.position = p + inward * 2.0 + Vector3.UP * (height_at(p.x, p.z) + 1.5)
		l.add_to_group("lamp")
		l.set_meta("base_energy", 0.8)
		deco.add_child(l)


# ---------------------------------------------------------------- the station

func _station() -> void:
	var c: Material = mats.clad
	var h := 3.4
	var t := 0.5
	# The bulwark (2.7 m tall, 1.7 m wide) paths on a navmesh baked for a
	# 2.75 m x 2 m agent (arena._bake_nav()), so the front door is 4 m wide and
	# every door header leaves 2.9 m clear. The 2.4 m side doors are too narrow
	# for it; the other enemies use them.
	var door := 4.0
	var header := 0.3
	var hx := 8.0
	var hz := 5.5
	var z0 := STATION_Z - hz
	var z1 := STATION_Z + hz
	_occupy(Vector2(0, STATION_Z), Vector2(10, 8))
	_box(Vector3(hx * 2 + t, h, t), Vector3(0, h / 2, z0), c)
	for s in [-1.0, 1.0]:
		# front wall either side of the doorway
		_box(Vector3(hx - door / 2, h, t), Vector3(s * (door / 2 + (hx - door / 2) / 2), h / 2, z1), c)
		# side walls either side of a 2.4 m doorway
		var seg := (hz * 2 - 2.4) / 2
		_box(Vector3(t, h, seg), Vector3(s * hx, h / 2, STATION_Z - 1.2 - seg / 2), c)
		_box(Vector3(t, h, seg), Vector3(s * hx, h / 2, STATION_Z + 1.2 + seg / 2), c)
		_box(Vector3(t, header, 2.4), Vector3(s * hx, h - header / 2, STATION_Z), c)
		# corner posts and a white trim band
		for zc in [z0, z1]:
			_box(Vector3(0.7, h + 0.1, 0.7), Vector3(s * hx, (h + 0.1) / 2, zc), mats.white, Vector3.ZERO, false)
	_box(Vector3(door, header, t), Vector3(0, h - header / 2, z1), c)
	_box(Vector3(hx * 2, 0.12, hz * 2), Vector3(0, 0.06, STATION_Z), mats.concrete, Vector3.ZERO, false)
	_box(Vector3(hx * 2 + t + 0.4, 0.4, hz * 2 + t + 0.4), Vector3(0, h + 0.2, STATION_Z), mats.white)
	# window bands on every outside face
	for s in [-1.0, 1.0]:
		for i in 2:
			var wx: float = s * (3.0 + i * 2.5)
			_window(Vector3(wx, 2.1, z1 + t / 2 + 0.01), Vector3(1.6, 0.8, 0.04), Vector3.ZERO)
			_window(Vector3(wx, 2.1, z0 - t / 2 - 0.01), Vector3(1.6, 0.8, 0.04), Vector3.ZERO)
		for zc in [STATION_Z - 3.4, STATION_Z + 3.4]:
			_window(Vector3(s * (hx + t / 2 + 0.01), 2.1, zc), Vector3(0.04, 0.8, 1.6), Vector3.ZERO)
	var top := h + 0.4
	var ex := hx + 0.45
	_box(Vector3(ex * 2, 0.9, 0.35), Vector3(0, top + 0.45, z1 + 0.2), c)
	for s in [-1.0, 1.0]:
		_box(Vector3(0.35, 0.9, hz * 2 + 0.9), Vector3(s * (hx + 0.2), top + 0.45, STATION_Z), c)
	# back parapet leaves a gap where the ramp arrives
	_box(Vector3(3.4 + ex, 0.9, 0.35), Vector3((3.4 - ex) / 2, top + 0.45, z0 - 0.2), c)
	_box(Vector3(ex - 6.6, 0.9, 0.35), Vector3((6.6 + ex) / 2, top + 0.45, z0 - 0.2), c)
	_ramp(Vector3(5.0, 0, z0 - 0.3 - 10.0), Vector3(0, 0, 1), 10.0, top, 3.0, mats.metal)
	for s in [-1.0, 1.0]:
		for k in 3:
			var rz := z0 - 0.3 - 10.0 + 2.0 + k * 3.5
			var ry := top * (2.0 + k * 3.5) / 10.0
			_cyl(0.04, 1.0, Vector3(5.0 + s * 1.45, ry + 0.5, rz), mats.metal_dark, false)
	_occupy(Vector2(5, z0 - 5.5), Vector2(2.5, 6))
	# inside: weapons rack, ammo cache, radar consoles, lockers
	_armory(z0 + t / 2)
	_ammo_cache("human", Vector3(6.4, 0.12, STATION_Z + 3.2), PI / 2)
	_box(Vector3(3.2, 0.85, 0.9), Vector3(-5.6, 0.43, STATION_Z + 3.4), mats.metal_dark)
	_box(Vector3(0.9, 0.85, 2.6), Vector3(-7.0, 0.43, STATION_Z - 3.8), mats.metal_dark)
	_box(Vector3(0.6, 2.0, 2.0), Vector3(7.3, 1.0, STATION_Z - 3.6), mats.blue)
	var screen := _std("screen", Color(0.02, 0.05, 0.04), 0.3)
	screen.emission_enabled = true
	screen.emission = Color(0.3, 0.75, 0.6)
	screen.emission_energy_multiplier = 0.6
	for i in 3:
		_deco_mesh(m_box, screen, Vector3(-6.6 + i * 1.0, 1.15, STATION_Z + 3.7), Vector3(0.8, 0.5, 0.05), Vector3(-0.2, 0, 0), null, false)
	_light(Vector3(0, h - 0.3, STATION_Z), Color(1.0, 0.88, 0.7), 1.6, 11.0, true)
	_light(Vector3(-5.6, h - 0.3, STATION_Z + 3.2), Color(0.5, 1.0, 0.7), 0.6, 5.0)
	# porch roof over the front door
	for s in [-1.0, 1.0]:
		_cyl(0.09, 2.7, Vector3(s * 2.3, 1.35, z1 + 2.3), mats.metal_dark, true)
	_box(Vector3(5.2, 0.2, 2.8), Vector3(0, 2.8, z1 + 1.3), mats.white, Vector3(-0.08, 0, 0), false)
	_light(Vector3(0, 2.55, z1 + 0.8), Color(1.0, 0.8, 0.55), 1.1, 9.0)
	# roof: radome, lattice mast and a small dish
	_radome(Vector3(-4.2, top, STATION_Z - 0.5))
	_mast(Vector3(5.8, top, STATION_Z + 3.4), 12.0)
	_dish(Vector3(1.8, top, STATION_Z + 2.8), 1.1)
	# living module on stilts off the west side, porch under it
	_stilt_module(Vector3(-13.6, 0, STATION_Z))


## Dark glass by day; at dusk and night a lit pane shows (the "lamp_bulb" group).
func _window(pos: Vector3, size: Vector3, rot := Vector3.ZERO, parent: Node = null) -> void:
	_deco_mesh(m_box, mats.window, pos, size, rot, parent, false)
	# inset a little, and a hair proud of the glass on its thin axis
	var ps := Vector3(size.x * 0.9 if size.x > 0.1 else size.x + 0.01, size.y * 0.85, size.z * 0.9 if size.z > 0.1 else size.z + 0.01)
	_deco_mesh(m_box, mats.lit, pos, ps, rot, parent, false).add_to_group("lamp_bulb")


## A white radar dome on a drum. Both collide, so it's cover on the roof.
func _radome(base: Vector3) -> void:
	_cyl(2.0, 1.6, base + Vector3.UP * 0.8, mats.white)
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = 1.95
	cs.shape = sh
	body.add_child(cs)
	body.position = base + Vector3.UP * 1.6
	nav_region.add_child(body)
	_deco_mesh(m_sph, mats.radome, Vector3.ZERO, Vector3.ONE * 1.95, Vector3.ZERO, body)
	_deco_mesh(m_sph, mats.beacon, base + Vector3.UP * 3.6, Vector3.ONE * 0.1, Vector3.ZERO, null, false)


## Insulated module raised 3 m on steel legs; you can walk and fight under it.
func _stilt_module(c: Vector3) -> void:
	var lift := 3.1
	var size := Vector3(9.0, 2.9, 5.2)
	var body := _box(size, c + Vector3.UP * (lift + size.y / 2), mats.clad)
	_box(Vector3(size.x + 0.3, 0.25, size.z + 0.3), Vector3(0, size.y / 2 + 0.12, 0), mats.white, Vector3.ZERO, false, body)
	_box(Vector3(size.x + 0.3, 0.3, size.z + 0.3), Vector3(0, -size.y / 2 - 0.05, 0), mats.metal_dark, Vector3.ZERO, false, body)
	for i in 3:
		for s in [-1.0, 1.0]:
			_window(Vector3(-3.0 + i * 3.0, 0.2, s * (size.z / 2 + 0.02)), Vector3(1.3, 0.75, 0.04), Vector3.ZERO, body)
	for x in [-4.0, 0.0, 4.0]:
		for s in [-1.0, 1.0]:
			_cyl(0.18, lift, c + Vector3(x, lift / 2, s * 2.2), mats.metal_dark)
	# cross bracing between the legs
	for x in [-4.0, 0.0]:
		for s in [-1.0, 1.0]:
			_rod(c + Vector3(x, 0.4, s * 2.2), c + Vector3(x + 4.0, lift - 0.3, s * 2.2), 0.05, mats.metal_dark)
	_light(c + Vector3(0, lift - 0.3, 0), Color(1.0, 0.82, 0.6), 1.0, 7.0)
	# crates and a generator under the module
	_box(Vector3(1.3, 1.3, 1.3), c + Vector3(-3.2, 0.65, -1.0), mats.crate, Vector3(0, 0.3, 0))
	_box(Vector3(1.3, 1.3, 1.3), c + Vector3(-3.0, 1.95, -1.1), mats.crate, Vector3(0, 0.8, 0))
	_box(Vector3(2.0, 1.4, 1.2), c + Vector3(2.2, 0.7, 1.4), mats.orange)
	_occupy(Vector2(c.x, c.z), Vector2(5.0, 3.0))


## Lattice radio mast with a red beacon at the top.
func _mast(base: Vector3, hgt: float, guys := false) -> void:
	var r := 0.45
	var legs: Array = []
	for i in 3:
		var a := TAU * i / 3.0
		legs.append(Vector3(sin(a) * r, 0, cos(a) * r))
	for l in legs:
		_rod(base + l, base + l * 0.3 + Vector3.UP * hgt, 0.05, mats.metal_dark)
	var rungs := int(hgt / 2.0)
	for k in range(1, rungs):
		var y := k * hgt / rungs
		var f := 1.0 - 0.7 * y / hgt
		for i in 3:
			_rod(base + legs[i] * f + Vector3.UP * y, base + legs[(i + 1) % 3] * f + Vector3.UP * y, 0.025,
				mats.flag if k % 2 == 0 else mats.metal_dark)
	_box(Vector3(1.2, 0.5, 1.2), base + Vector3.UP * 0.25, mats.metal_dark)
	if guys:
		for i in 3:
			var a := TAU * i / 3.0 + 0.5
			var anchor := base + Vector3(sin(a), 0, cos(a)) * hgt * 0.55
			anchor.y = height_at(anchor.x, anchor.z)
			_rod(base + Vector3.UP * hgt * 0.8, anchor, 0.012, mats.metal_dark)
	var tip := base + Vector3.UP * (hgt + 0.15)
	_deco_mesh(m_sph, mats.beacon, tip, Vector3.ONE * 0.16, Vector3.ZERO, null, false)
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.2, 0.1)
	l.light_energy = 1.5
	l.omni_range = 7.0
	l.position = tip
	l.add_to_group("lamp")
	l.set_meta("base_energy", 1.5)
	deco.add_child(l)


## Satellite dish on a post, tipped towards the sky.
func _dish(base: Vector3, sc := 1.0) -> void:
	_box(Vector3(0.5, 1.4, 0.5) * sc, base + Vector3.UP * 0.7 * sc, mats.metal_dark)
	var dish := CylinderMesh.new()
	dish.top_radius = 1.7
	dish.bottom_radius = 0.25
	dish.height = 0.55
	dish.radial_segments = 24
	dish.cap_top = false
	var rot := Vector3(-0.85, 0.6, 0)
	var mi := _deco_mesh(dish, mats.dish, base + Vector3.UP * 1.9 * sc, Vector3.ONE * sc, rot)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
	_rod(base + Vector3.UP * 1.9 * sc, base + Vector3.UP * 1.9 * sc + Basis.from_euler(rot) * Vector3.UP * 1.4 * sc, 0.03 * sc, mats.metal_dark)


## A thin cylinder from `a` to `b` (decoration only).
func _rod(a: Vector3, b: Vector3, r: float, mat: Material) -> void:
	var y := b - a
	var length := y.length()
	y /= length
	var ref := Vector3.FORWARD if absf(y.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT
	var x := y.cross(ref).normalized()
	var z := x.cross(y)
	var mi := _deco_mesh(m_cyl, mat, (a + b) * 0.5, Vector3.ONE, Vector3.ZERO, null, false)
	mi.basis = Basis(x * r, y * length, z * r)


func _towers() -> void:
	_tower(Vector3(-22, 0, -14), Vector3(-1, 0, 0))
	_tower(Vector3(20, 0, -16), Vector3(0, 0, -1))


# ---------------------------------------------------------------- the yard

func _yard() -> void:
	_container(Vector3(-16, 0, 9), 0.35, mats.blue)
	_container(Vector3(13.5, 0, 9.5), -0.2, mats.orange)
	_container(Vector3(-14, 0, -23), 0.1, mats.orange)
	_container(Vector3(-14, 2.6, -23), 0.18, mats.blue)
	_container(Vector3(12, 0, -24), 1.35, mats.blue)
	_snowcat(Vector3(-13, 0, 19), 2.6, false)
	# concrete barriers on the approaches
	_barrier(Vector3(-9, 0, 21), Vector3(-3, 0, 23))
	_barrier(Vector3(5, 0, 23.5), Vector3(10, 0, 21))
	_barrier(Vector3(-21, 0, -3), Vector3(-21, 0, 3))
	_barrier(Vector3(22, 0, -5), Vector3(23, 0, 1))
	_barrier(Vector3(-5, 0, -19), Vector3(1, 0, -20))
	_sandbag_arc(Vector3(0, 0, 13), 6.5, -0.9, 0.9, 7)
	for p in [Vector3(-9, 0, 12), Vector3(9, 0, 3), Vector3(-7, 0, -25), Vector3(14, 0, -4), Vector3(-24, 0, 6), Vector3(24, 0, 28)]:
		_box(Vector3(1.3, 1.3, 1.3), p + Vector3.UP * 0.65, mats.crate, Vector3(0, rng.randf() * 1.5, 0))
		if rng.randf() < 0.6:
			_box(Vector3(1.3, 1.3, 1.3), p + Vector3(0.7, 0.65, 0.9), mats.crate, Vector3(0, rng.randf() * 1.5, 0))
		_occupy(Vector2(p.x, p.z), Vector2(2.5, 2.5))
	# helipad south-east of the station
	var hp := Vector3(17, 0, 20)
	_deco_mesh(m_cyl, mats.concrete, hp + Vector3.UP * 0.02, Vector3(6.0, 0.08, 6.0), Vector3.ZERO, null, false)
	var paint := _std("paint", Color(0.85, 0.2, 0.08), 0.8)
	for b in [[Vector3(-1.4, 0, 0), Vector3(0.5, 0.02, 3.4)], [Vector3(1.4, 0, 0), Vector3(0.5, 0.02, 3.4)], [Vector3.ZERO, Vector3(2.4, 0.02, 0.5)]]:
		_deco_mesh(m_box, paint, hp + b[0] + Vector3.UP * 0.07, b[1], Vector3.ZERO, null, false)
	var ring := TorusMesh.new()
	ring.inner_radius = 4.6
	ring.outer_radius = 5.0
	ring.rings = 32
	_deco_mesh(ring, paint, hp + Vector3.UP * 0.07, Vector3(1, 0.05, 1), Vector3.ZERO, null, false)
	_occupy(Vector2(hp.x, hp.z), Vector2(5, 5))
	for lp in [Vector3(-9, 0, 16), Vector3(10, 0, 14), Vector3(-9, 0, -19), Vector3(13, 0, -19)]:
		_cyl(0.08, 4.0, lp + Vector3.UP * 2.0, mats.metal_dark, true)
		_light(lp + Vector3(0, 4.05, 0), Color(1.0, 0.82, 0.6), 1.4, 12.0, true)


## 20-foot shipping container: one collider, corrugated sides and door bars.
func _container(pos: Vector3, yaw: float, mat: Material) -> void:
	var size := Vector3(6.1, 2.6, 2.45)
	var body := _box(size, pos + Vector3.UP * size.y * 0.5, mat, Vector3(0, yaw, 0))
	for i in 12:
		var x := -2.75 + i * 0.5
		for s in [-1.0, 1.0]:
			_box(Vector3(0.18, 2.3, 0.06), Vector3(x, 0, s * (size.z * 0.5 + 0.02)), mat, Vector3.ZERO, false, body)
	for k in 4:
		_box(Vector3(0.05, 2.2, 0.06), Vector3(size.x * 0.5 + 0.03, 0, -0.9 + k * 0.6), mats.metal_dark, Vector3.ZERO, false, body)
	_occupy(Vector2(pos.x, pos.z), Vector2(3.4, 3.4))


## Tracked snowcat: cab, cargo box, two tracks. `wrecked` tips it and burns it out.
func _snowcat(pos: Vector3, yaw: float, wrecked: bool, roll := 0.0) -> void:
	pos.y = height_at(pos.x, pos.z) + (1.1 if roll != 0.0 else 0.0)
	var root := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(3.0, 2.4, 5.4)
	cs.shape = sh
	cs.position.y = 1.2
	root.add_child(cs)
	root.position = pos
	root.rotation = Vector3(0, yaw, roll)
	nav_region.add_child(root)
	# burnt out: the cab and cargo box blackened, the paint scorched
	var cab_mat: Material = mats.metal_dark if wrecked else mats.orange
	_box(Vector3(2.4, 1.0, 5.0), Vector3(0, 1.2, 0), mats.orange, Vector3.ZERO, false, root)
	_box(Vector3(2.3, 1.2, 2.0), Vector3(0, 2.3, 1.2), cab_mat, Vector3.ZERO, false, root)
	_box(Vector3(2.35, 1.4, 2.4), Vector3(0, 2.4, -1.2), mats.metal_dark if wrecked else mats.white, Vector3.ZERO, false, root)
	_box(Vector3(2.0, 0.6, 0.05), Vector3(0, 2.5, 2.21), mats.glass, Vector3(-0.15, 0, 0), false, root)
	# dozer blade, tracks with their wheels, side windows
	_box(Vector3(3.2, 0.9, 0.15), Vector3(0, 0.6, 3.2), mats.metal_dark if wrecked else mats.orange, Vector3(-0.35, 0, 0), false, root)
	for s in [-1.0, 1.0]:
		_rod(root.transform * Vector3(s * 1.1, 0.9, 2.5), root.transform * Vector3(s * 0.9, 0.7, 3.1), 0.06, mats.metal_dark)
		_box(Vector3(0.75, 0.85, 5.6), Vector3(s * 1.15, 0.45, 0), mats.tread, Vector3.ZERO, false, root)
		for k in 4:
			_deco_mesh(m_cyl, mats.metal_dark, Vector3(s * 1.53, 0.45, -1.9 + k * 1.27), Vector3(0.3, 0.04, 0.3), Vector3(0, 0, PI / 2), root, false)
		_box(Vector3(0.05, 0.55, 1.5), Vector3(s * 1.16, 2.45, 1.2), mats.glass, Vector3.ZERO, false, root)
	if not wrecked:
		_box(Vector3(1.4, 0.15, 0.25), Vector3(0, 2.98, 1.6), mats.metal_dark, Vector3.ZERO, false, root)
		for s in [-1.0, 1.0]:
			_deco_mesh(m_sph, mats.lamp, Vector3(s * 0.5, 3.1, 1.6), Vector3.ONE * 0.1, Vector3.ZERO, root, false)
	_occupy(Vector2(pos.x, pos.z), Vector2(3.5, 3.5))


## Row of concrete barrier blocks from `a` to `b`.
func _barrier(a: Vector3, b: Vector3) -> void:
	var n := int(ceil(a.distance_to(b) / 1.6))
	var yaw := atan2(b.x - a.x, b.z - a.z)
	for i in n + 1:
		var p := a.lerp(b, float(i) / maxf(n, 1))
		p.y = height_at(p.x, p.z)
		var body := _box(Vector3(0.8, 1.1, 1.55), p + Vector3.UP * 0.55, mats.concrete, Vector3(0, yaw, 0))
		_box(Vector3(0.45, 0.25, 1.56), Vector3(0, 0.66, 0), mats.concrete, Vector3.ZERO, false, body)
	var mid := (a + b) * 0.5
	_occupy(Vector2(mid.x, mid.z), Vector2(absf(b.x - a.x) * 0.5 + 1.0, absf(b.z - a.z) * 0.5 + 1.0))


func _barrels() -> void:
	_barrels_at([Vector3(-10, 0, 7), Vector3(10.5, 0, 6), Vector3(9.5, 0, -11), Vector3(-19, 0, -9),
		Vector3(26.5, 0, 14), Vector3(27.2, 0, 14.7), Vector3(-12, 0, 26), Vector3(24, 0, -25), Vector3(-3, 0, -23)])


# ---------------------------------------------------------------- landmarks

## The frozen lake: one disc of cracked, glossy ice with snow on the shore.
func _lake() -> void:
	_deco_mesh(m_cyl, mats.ice, Vector3(LAKE.x, ICE_Y, LAKE.y), Vector3(LAKE_R.x * 1.08, 0.02, LAKE_R.y * 1.08), Vector3.ZERO, null, false)
	# pressure ridges: slabs of lake ice pushed up along a few cracks
	for k in 26:
		var a := rng.randf() * TAU
		var r := rng.randf_range(0.35, 0.9)
		var p := LAKE + Vector2(cos(a) * LAKE_R.x, sin(a) * LAKE_R.y) * r
		var sl := _ship_local(Vector3(p.x, 0, p.y))
		if absf(sl.x) < 6.5 and absf(sl.z) < 16.0:
			continue
		var s := Vector3(rng.randf_range(0.5, 1.2), rng.randf_range(0.2, 0.45), rng.randf_range(0.4, 0.9))
		_deco_mesh(shards[k % 3], mats.glacier, Vector3(p.x, ICE_Y + 0.05, p.y), s,
			Vector3(rng.randf_range(-0.5, 0.5), rng.randf() * TAU, rng.randf_range(-0.5, 0.5)))


func _ship_local(w: Vector3) -> Vector3:
	return Basis(Vector3.UP, SHIP_YAW).inverse() * (w - SHIP)


## An icebreaker frozen in at the lake's edge, bow towards the station. A
## gangway on the north side leads up to the deck.
func _ship() -> void:
	var b := Basis(Vector3.UP, SHIP_YAW)
	var yaw := Vector3(0, SHIP_YAW, 0)
	var base := Vector3(SHIP.x, ICE_Y, SHIP.z)
	var beam := 7.0
	var length := 20.0
	var hh := 4.9
	var deck := base.y - 1.0 + hh
	_occupy(Vector2(SHIP.x, SHIP.z), Vector2(13, 6))
	_box(Vector3(beam, hh, length), base + b * Vector3(0, hh / 2 - 1.0, 0), mats.hull, yaw)
	# raked bow and a rounded stern
	var bs := beam / sqrt(2.0)
	_box(Vector3(bs, hh + 0.6, bs), base + b * Vector3(0, (hh + 0.6) / 2 - 1.0, length / 2), mats.hull, yaw + Vector3(0, PI / 4, 0))
	_cyl(beam / 2, hh, base + b * Vector3(0, hh / 2 - 1.0, -length / 2), mats.hull)
	_box(Vector3(beam + 0.04, 0.4, length), base + b * Vector3(0, 0.45, 0), mats.metal_dark, yaw, false)
	_box(Vector3(beam + 0.04, 0.3, length), base + b * Vector3(0, deck - base.y - 0.55, 0), mats.white, yaw, false)
	# deck plating and bulwarks, open where the gangway lands
	_box(Vector3(beam - 0.2, 0.06, length + 2.0), base + b * Vector3(0, deck - base.y + 0.03, 0.5), mats.metal_dark, yaw, false)
	for s in [-1.0, 1.0]:
		if s > 0.0:
			_box(Vector3(0.25, 0.9, 7.0), base + b * Vector3(s * (beam / 2 - 0.12), deck - base.y + 0.45, -6.5), mats.hull, yaw)
			_box(Vector3(0.25, 0.9, 7.5), base + b * Vector3(s * (beam / 2 - 0.12), deck - base.y + 0.45, 6.0), mats.hull, yaw)
		else:
			_box(Vector3(0.25, 0.9, length), base + b * Vector3(s * (beam / 2 - 0.12), deck - base.y + 0.45, 0), mats.hull, yaw)
	var gw := base + b * Vector3(beam / 2 + 8.6, 0, -0.5)
	_ramp(Vector3(gw.x, height_at(gw.x, gw.z), gw.z), b * Vector3(-1, 0, 0), 8.8, deck - height_at(gw.x, gw.z), 2.4, mats.metal)
	var mid := base + b * Vector3(beam / 2 + 4.5, 0, -0.5)
	_occupy(Vector2(mid.x, mid.z), Vector2(5, 3))
	# superstructure aft: accommodation block, bridge with wings, funnel
	var sup := base + b * Vector3(0, deck - base.y, -5.0)
	_box(Vector3(beam - 1.6, 2.8, 6.0), sup + b * Vector3(0, 1.4, 0), mats.white, yaw)
	_box(Vector3(beam - 2.4, 2.6, 4.6), sup + b * Vector3(0, 4.1, 0.2), mats.white, yaw)
	_box(Vector3(beam + 1.4, 2.0, 2.6), sup + b * Vector3(0, 6.4, 1.0), mats.white, yaw)
	_box(Vector3(beam + 1.6, 0.15, 2.8), sup + b * Vector3(0, 7.45, 1.0), mats.metal_dark, yaw, false)
	for s in [-1.0, 1.0]:
		_window(sup + b * Vector3(s * (beam / 2 + 0.72), 6.55, 1.0), Vector3(0.04, 0.7, 2.2), yaw)
		for i in 3:
			_window(sup + b * Vector3(s * (beam / 2 - 0.78), 1.8, -2.0 + i * 1.9), Vector3(0.04, 0.5, 0.9), yaw)
			_window(sup + b * Vector3(s * (beam / 2 - 1.18), 4.3, -1.2 + i * 1.5), Vector3(0.04, 0.5, 0.8), yaw)
	_window(sup + b * Vector3(0, 6.6, 2.32), Vector3(beam + 1.0, 0.7, 0.04), yaw)
	_window(sup + b * Vector3(0, 4.3, 2.52), Vector3(beam - 3.0, 0.5, 0.04), yaw)
	_cyl(1.15, 4.0, sup + b * Vector3(0, 7.2, -1.6), mats.hull)
	_deco_mesh(m_cyl, mats.white, sup + b * Vector3(0, 8.0, -1.6), Vector3(1.18, 0.6, 1.18), Vector3.ZERO, null, false)
	_deco_mesh(m_cyl, mats.metal_dark, sup + b * Vector3(0, 9.22, -1.6), Vector3(1.05, 0.05, 1.05), Vector3.ZERO, null, false)
	_rod(sup + b * Vector3(0, 7.5, 1.0), sup + b * Vector3(0, 12.0, 1.0), 0.08, mats.metal_dark)
	_rod(sup + b * Vector3(-1.6, 11.0, 1.0), sup + b * Vector3(1.6, 11.0, 1.0), 0.05, mats.metal_dark)
	_deco_mesh(m_sph, mats.beacon, sup + b * Vector3(0, 12.1, 1.0), Vector3.ONE * 0.12, Vector3.ZERO, null, false)
	_light(sup + b * Vector3(0, 2.9, 3.4), Color(1.0, 0.8, 0.55), 1.2, 9.0)
	# foredeck: cargo hatches and a crane
	for z in [2.5, 6.5]:
		_box(Vector3(3.6, 0.8, 2.6), base + b * Vector3(0, deck - base.y + 0.4, z), mats.blue, yaw)
	var cb := base + b * Vector3(-1.6, deck - base.y, 9.0)
	_cyl(0.3, 2.6, cb + Vector3.UP * 1.3, mats.orange)
	_rod(cb + Vector3.UP * 2.4, cb + b * Vector3(2.5, 6.2, -4.5), 0.13, mats.orange)
	_rod(cb + b * Vector3(2.5, 6.2, -4.5), cb + b * Vector3(2.5, 3.0, -4.5), 0.015, mats.metal_dark)
	# ice heaped against the hull
	for k in 30:
		var side := -1.0 if k % 2 == 0 else 1.0
		var lz := rng.randf_range(-length / 2 - 2.0, length / 2 + 3.0)
		var lx := side * (beam / 2 + rng.randf_range(0.0, 1.4))
		if side > 0.0 and absf(lz + 0.5) < 2.4:
			continue
		var p := base + b * Vector3(lx, 0, lz)
		var s := Vector3(rng.randf_range(0.6, 1.3), rng.randf_range(0.3, 0.7), rng.randf_range(0.5, 1.2))
		_deco_mesh(shards[k % 3], mats.glacier, p + Vector3.UP * 0.1, s,
			Vector3(rng.randf_range(-0.6, 0.6), rng.randf() * TAU, rng.randf_range(-0.6, 0.6)))


## Fuel depot: a Quonset hangar, tanks on cradles, a burnt-out snowcat and
## one tipped on its side.
func _depot() -> void:
	var c := DEPOT
	_occupy(Vector2(c.x, c.z), Vector2(11, 11))
	# half-buried arched hangar
	var hut := c + Vector3(5.0, 0, -5.0)
	_cyl(4.4, 12.0, hut, mats.shed, true, Vector3(PI / 2, 0, 0))
	for s in [-1.0, 1.0]:
		_deco_mesh(m_cyl, mats.white, hut + Vector3(0, 0, s * 6.0), Vector3(4.3, 0.1, 4.3), Vector3(PI / 2, 0, 0), null, false)
	_box(Vector3(2.6, 2.8, 0.15), hut + Vector3(0, 1.4, 6.06), mats.blue, Vector3.ZERO, false)
	_light(hut + Vector3(0, 3.4, 6.4), Color(1.0, 0.82, 0.6), 1.2, 9.0)
	# horizontal tanks on cradles
	for i in 2:
		var tp := c + Vector3(-5.0, 0, 4.0 + i * 3.4)
		_cyl(1.2, 6.5, tp + Vector3.UP * 1.65, mats.white, true, Vector3(0, 0, PI / 2))
		for x in [-2.0, 2.0]:
			_box(Vector3(0.4, 0.6, 2.0), tp + Vector3(x, 0.3, 0), mats.metal_dark, Vector3.ZERO, false)
		_deco_mesh(m_cyl, mats.flag, tp + Vector3.UP * 1.65, Vector3(1.22, 0.4, 1.22), Vector3(0, 0, PI / 2), null, false)
	# big vertical tank with a ring
	var vt := c + Vector3(6.0, 0, 6.5)
	_cyl(2.8, 5.0, vt + Vector3.UP * 2.5, mats.white)
	_deco_mesh(m_cyl, mats.metal_dark, vt + Vector3.UP * 5.05, Vector3(2.85, 0.15, 2.85), Vector3.ZERO, null, false)
	_deco_mesh(m_cyl, mats.flag, vt + Vector3.UP * 3.6, Vector3(2.83, 0.45, 2.83), Vector3.ZERO, null, false)
	# pipeline running in towards the station
	for k in 6:
		var a := c + Vector3(-8.0 - k * 2.5, 0, 2.0 - k * 0.6)
		_cyl(0.05, 0.6, Vector3(a.x, height_at(a.x, a.z) + 0.3, a.z), mats.metal_dark, false)
	var p0 := c + Vector3(-8.0, 0.0, 2.0)
	var p1 := c + Vector3(-20.5, 0.0, -1.0)
	_rod(Vector3(p0.x, height_at(p0.x, p0.z) + 0.62, p0.z), Vector3(p1.x, height_at(p1.x, p1.z) + 0.62, p1.z), 0.12, mats.white)
	# snowcats: one burnt out and still smoking, one rolled on its side
	var w := c + Vector3(-6.5, 0, -4.5)
	_snowcat(w, 0.6, true)
	_wreck_fire(Vector3(w.x, height_at(w.x, w.z) + 2.2, w.z))
	_deco_mesh(m_cyl, mats.scorch, Vector3(w.x, height_at(w.x, w.z) + 0.03, w.z), Vector3(3.2, 0.02, 2.6), Vector3(0, 0.6, 0), null, false)
	_snowcat(c + Vector3(-1.0, 0, 9.5), 1.9, true, 1.4)
	# drums and fuel crates
	for p in [c + Vector3(1.5, 0, 0.5), c + Vector3(-1.0, 0, -8.0)]:
		for k in 4:
			var dp: Vector3 = p + Vector3((k % 2) * 0.75, 0, (k / 2) * 0.75)
			_cyl(0.32, 0.95, Vector3(dp.x, height_at(dp.x, dp.z) + 0.47, dp.z), mats.blue if k % 3 == 0 else mats.orange)
	_box(Vector3(1.3, 1.3, 1.3), c + Vector3(3.5, 0.65, 2.0), mats.crate, Vector3(0, 0.4, 0))


## Radio mast field: masts of several heights on guy wires, equipment huts
## and a big ground-station dish.
func _mast_field() -> void:
	var c := MASTS
	_occupy(Vector2(c.x, c.z), Vector2(11, 11))
	var spots := [Vector3(-6, 0, -5), Vector3(5, 0, -7), Vector3(-7, 0, 6), Vector3(7, 0, 4), Vector3(0, 0, -1)]
	var hs := [16.0, 20.0, 12.0, 14.0, 24.0]
	for i in spots.size():
		var p: Vector3 = c + spots[i]
		p.y = height_at(p.x, p.z)
		_mast(p, hs[i], true)
	# equipment huts with cable trays
	for hp in [[c + Vector3(-1.5, 0, 6.5), 0.1], [c + Vector3(8.5, 0, -2.0), 1.4]]:
		var p: Vector3 = hp[0]
		var body := _box(Vector3(3.6, 2.6, 2.6), p + Vector3.UP * 1.3, mats.clad, Vector3(0, hp[1], 0))
		_box(Vector3(3.9, 0.2, 2.9), Vector3(0, 1.4, 0), mats.white, Vector3.ZERO, false, body)
		_box(Vector3(0.9, 1.9, 0.06), Vector3(0.6, -0.3, 1.32), mats.metal_dark, Vector3.ZERO, false, body)
		_window(Vector3(-0.9, 0.3, 1.32), Vector3(0.8, 0.5, 0.04), Vector3.ZERO, body)
	_light(c + Vector3(-1.5, 2.9, 8.0), Color(1.0, 0.82, 0.6), 1.0, 8.0)
	# ground-station dish on a concrete plinth
	var dp := c + Vector3(-3.0, 0, -9.5)
	_box(Vector3(3.2, 1.2, 3.2), dp + Vector3.UP * 0.6, mats.concrete)
	_dish(dp + Vector3.UP * 1.2, 2.2)


## The Thorn seed: an alien pod that came down in the ice and froze in,
## still glowing through the shards around it. Its cache grows beside it.
func _seed() -> void:
	var c := SEED
	c.y = height_at(c.x, c.z)
	_occupy(Vector2(c.x, c.z), Vector2(9, 9))
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var sh := CapsuleShape3D.new()
	sh.radius = 2.2
	sh.height = 8.0
	cs.shape = sh
	body.add_child(cs)
	body.position = c + Vector3(0, 1.4, 0)
	body.rotation = Vector3(0.55, 0.7, 0.25)
	nav_region.add_child(body)
	_deco_mesh(m_cap, mats.thorn, Vector3.ZERO, Vector3(4.4, 4.0, 4.4), Vector3.ZERO, body)
	# thorny ribs along the pod
	for k in 8:
		var a := TAU * k / 8.0
		_deco_mesh(m_cone, mats.thorn, Vector3(cos(a) * 2.0, rng.randf_range(-2.0, 2.5), sin(a) * 2.0), Vector3(0.35, 2.2, 0.35),
			Vector3(sin(a) * 1.2, 0, -cos(a) * 1.2), body)
	# roots spreading out under the snow
	for k in 7:
		var a := TAU * k / 7.0 + rng.randf() * 0.4
		var r := rng.randf_range(6.0, 9.0)
		var e := c + Vector3(cos(a) * r, 0, sin(a) * r)
		e.y = height_at(e.x, e.z) + 0.05
		_rod(c + Vector3(cos(a) * 1.5, 0.2, sin(a) * 1.5), e, 0.18, mats.thorn)
	# glacial ice encasing it, clear enough to see the glow
	var ice := [[Vector3(-2.4, 0, 1.8), Vector3(2.0, 5.5, 1.6), Vector3(0.2, 0.3, -0.25)],
		[Vector3(2.6, 0, -1.2), Vector3(2.2, 4.2, 1.8), Vector3(-0.15, 1.1, 0.3)],
		[Vector3(0.4, 0, 3.0), Vector3(1.6, 3.4, 1.4), Vector3(-0.35, 0.4, 0.1)],
		[Vector3(-1.2, 0, -2.6), Vector3(2.4, 6.2, 1.6), Vector3(0.3, 2.2, 0.15)],
		[Vector3(3.2, 0, 2.0), Vector3(1.2, 2.6, 1.2), Vector3(0.1, 0.6, -0.45)],
		[Vector3(-3.4, 0, -0.6), Vector3(1.4, 3.0, 1.3), Vector3(-0.2, 0.2, 0.5)]]
	var shards_i := 0
	for sd in ice:
		var p: Vector3 = c + sd[0]
		var sz: Vector3 = sd[1]
		var col := StaticBody3D.new()
		var bs := CollisionShape3D.new()
		var bx := BoxShape3D.new()
		bx.size = Vector3(sz.x * 0.75, sz.y * 0.85, sz.z * 0.75)
		bs.shape = bx
		col.add_child(bs)
		col.position = Vector3(p.x, height_at(p.x, p.z) + sz.y * 0.35, p.z)
		col.rotation = sd[2]
		nav_region.add_child(col)
		_deco_mesh(shards[shards_i % 3], mats.clear_ice, Vector3.ZERO, sz * 0.5, Vector3.ZERO, col, false)
		shards_i += 1
	for k in 10:
		var a := rng.randf() * TAU
		var p := c + Vector3(cos(a), 0, sin(a)) * rng.randf_range(4.0, 7.5)
		var s := Vector3(rng.randf_range(0.4, 0.9), rng.randf_range(0.8, 2.0), rng.randf_range(0.4, 0.8))
		_deco_mesh(shards[k % 3], mats.glacier, Vector3(p.x, height_at(p.x, p.z) + s.y * 0.3, p.z), s,
			Vector3(rng.randf_range(-0.5, 0.5), rng.randf() * TAU, rng.randf_range(-0.5, 0.5)))
	for lp in [[Vector3(0, 2.5, 0), Color(1.0, 0.3, 0.6), 3.0, 14.0], [Vector3(0, 0.6, 3.5), Color(0.5, 0.9, 1.0), 1.2, 7.0]]:
		var l := OmniLight3D.new()
		l.light_color = lp[1]
		l.light_energy = lp[2]
		l.omni_range = lp[3]
		l.position = c + lp[0]
		l.add_to_group("lamp")
		l.set_meta("base_energy", lp[2])
		deco.add_child(l)
	var pod_pos := c + Vector3(5.0, 0, 4.2)
	_ammo_cache("alien", Vector3(pod_pos.x, height_at(pod_pos.x, pod_pos.z), pod_pos.z))


## Glacier ice between the gaps: clusters of faceted blue seracs set into the
## foot of the cliffs.
func _glacier() -> void:
	var chunks: Array = []
	var placed := 0
	var tries := 0
	while placed < 22 and tries < 400:
		tries += 1
		var t := rng.randf_range(-HALF + 3.0, HALF - 3.0)
		var side := rng.randi() % 4
		var d := HALF + rng.randf_range(2.0, 4.5)
		var p := [Vector2(t, d), Vector2(t, -d), Vector2(d, t), Vector2(-d, t)][side] as Vector2
		var near_gap := false
		for sp in spawn_points:
			if Vector2(sp.x, sp.z).distance_to(p) < 14.0:
				near_gap = true
		if near_gap:
			continue
		placed += 1
		var along := Vector2(1, 0) if side < 2 else Vector2(0, 1)
		for k in rng.randi_range(2, 4):
			var q := p + along * rng.randf_range(-4.0, 4.0)
			var s := Vector3(rng.randf_range(2.0, 3.6), rng.randf_range(4.5, 9.0), rng.randf_range(1.8, 3.0))
			var basis := Basis.from_euler(Vector3(rng.randf_range(-0.2, 0.2), rng.randf() * TAU, rng.randf_range(-0.2, 0.2)))
			chunks.append(Transform3D(basis * Basis.from_scale(s), Vector3(q.x, height_at(q.x, q.y) + s.y * 0.15, q.y)))
	for i in 3:
		var part: Array = []
		for j in range(i, chunks.size(), 3):
			part.append(chunks[j])
		_multimesh(shards[i], mats.glacier, part)


# ---------------------------------------------------------------- rocks & trees

func _rocks() -> void:
	for i in 34:
		var p := Vector2(rng.randf_range(-56, 56), rng.randf_range(-56, 56))
		if not _is_free(p, 2.0) or p.length() < 22.0 or _mask_at(path_mask, p.x, p.y) > 0.5 or _lake_e(p) < 1.2:
			continue
		var s := rng.randf_range(0.8, 2.4)
		var body := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var sh := SphereShape3D.new()
		sh.radius = s * 0.85
		cs.shape = sh
		body.add_child(cs)
		body.position = Vector3(p.x, height_at(p.x, p.y) + s * 0.2, p.y)
		nav_region.add_child(body)
		if use_kit:
			_kit_add("Rock_Medium_%d" % rng.randi_range(1, 3), Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * s * 0.75), body.position - Vector3.UP * s * 0.3), "rock")
		else:
			_deco_mesh(m_rock, mats.rock, Vector3.ZERO, Vector3(s * 1.2, s * 0.8, s), Vector3(rng.randf() * 0.3, rng.randf() * TAU, 0), body)
		_occupy(p, Vector2(s, s))
	# scree along the foot of the cliffs
	for i in 140:
		var t := rng.randf_range(-HALF, HALF)
		var d := HALF - rng.randf_range(0.5, 3.0)
		var p := [Vector2(t, d), Vector2(t, -d), Vector2(d, t), Vector2(-d, t)][i % 4] as Vector2
		var near_spawn := false
		for sp in spawn_points:
			if Vector2(sp.x, sp.z).distance_to(p) < 8.0:
				near_spawn = true
		if near_spawn:
			continue
		var s := rng.randf_range(0.4, 1.3)
		if use_kit:
			_kit_add("Rock_Medium_%d" % rng.randi_range(1, 3), _ground_xf(p, s * 0.6, s * 0.2), "rock")
		else:
			_deco_mesh(m_rock, mats.rock, Vector3(p.x, height_at(p.x, p.y), p.y), Vector3(s, s * 0.6, s), Vector3(0, rng.randf() * TAU, 0))


## Snow-laden pines: a dense belt along the north and west cliffs, stands by
## the seed crater and the lake, and a few out in the open.
func _pines() -> void:
	var spots: Array = []
	var tries := 0
	while spots.size() < 95 and tries < 4000:
		tries += 1
		var p: Vector2
		var r := rng.randf()
		if r < 0.45:
			p = Vector2(rng.randf_range(-HALF + 2, HALF - 6), rng.randf_range(-HALF + 2, -HALF + 12))
		elif r < 0.75:
			p = Vector2(rng.randf_range(-HALF + 2, -HALF + 12), rng.randf_range(-HALF + 2, HALF - 2))
		else:
			p = Vector2(rng.randf_range(-HALF + 4, HALF - 4), rng.randf_range(-HALF + 4, HALF - 4))
			if p.length() < 26.0:
				continue
		if not _is_free(p, 2.5) or _mask_at(path_mask, p.x, p.y) > 0.3 or _lake_e(p) < 1.2:
			continue
		var near_spawn := false
		for sp in spawn_points:
			if Vector2(sp.x, sp.z).distance_to(p) < 11.0:
				near_spawn = true
		if near_spawn:
			continue
		var ok := true
		for t in spots:
			if (t as Vector2).distance_to(p) < 3.6:
				ok = false
				break
		if ok:
			spots.append(p)
	var trunks: Array = []
	var tiers: Array = []
	var caps: Array = []
	for p in spots:
		var sc := rng.randf_range(0.75, 1.2)
		var body := StaticBody3D.new()
		var col := CollisionShape3D.new()
		var cs := CylinderShape3D.new()
		cs.radius = 0.35 * sc
		cs.height = 5.0
		col.shape = cs
		col.position.y = 2.5
		body.add_child(col)
		body.position = Vector3(p.x, height_at(p.x, p.y), p.y)
		nav_region.add_child(body)
		_occupy(p, Vector2(1.2, 1.2))
		tree_spots.append(p)
		if use_kit:
			_kit_add("Pine_%d" % rng.randi_range(1, 5), _ground_xf(p, sc, 0.2), "tree")
			continue
		var base := body.position
		var hgt := 7.5 * sc
		trunks.append(Transform3D(Basis().scaled(Vector3(0.22 * sc, hgt * 0.5, 0.22 * sc)), base + Vector3.UP * hgt * 0.25))
		for k in 4:
			var f := float(k) / 4.0
			var w := (2.4 - f * 1.7) * sc
			var y := hgt * (0.22 + f * 0.2)
			var tb := Basis(Vector3.UP, rng.randf() * TAU)
			tiers.append(Transform3D(tb.scaled(Vector3(w, hgt * 0.32, w)), base + Vector3.UP * (y + hgt * 0.16)))
			caps.append(Transform3D(tb.scaled(Vector3(w * 0.82, hgt * 0.14, w * 0.82)), base + Vector3.UP * (y + hgt * 0.2)))
	if not trunks.is_empty():
		_multimesh(m_cyl, mats.bark, trunks)
		_multimesh(m_cone, mats.pine, tiers)
		_multimesh(m_cone, mats.snowcap, caps)


## Bamboo route flags along the trodden tracks, as polar stations mark them.
func _flag_lines() -> void:
	var poles: Array = []
	var flags: Array = []
	for sp in spawn_points:
		var a := Vector2(sp.x, sp.z)
		var dir := (Vector2(0, 8) - a).normalized()
		var side := Vector2(-dir.y, dir.x)
		for k in range(2, 9):
			var p := a + dir * (k * 5.5) + side * 2.6 * (1.0 if k % 2 == 0 else -1.0)
			if p.distance_to(Vector2(0, 5)) < 18.0 or not _is_free(p, 0.6) or _lake_e(p) < 1.05:
				continue
			var y := height_at(p.x, p.y)
			var lean := Basis(Vector3(side.x, 0, side.y), rng.randf_range(-0.08, 0.08))
			poles.append(Transform3D(lean * Basis.from_scale(Vector3(0.025, 1.7, 0.025)), Vector3(p.x, y + 0.7, p.y)))
			var fb := lean * Basis(Vector3.UP, rng.randf_range(-0.4, 0.4) + atan2(dir.x, dir.y))
			flags.append(Transform3D(fb * Basis.from_scale(Vector3(0.4, 0.26, 0.01)), Vector3(p.x, y + 1.38, p.y) + fb * Vector3(0.2, 0, 0)))
	_multimesh(m_cyl, mats.wood, poles, [], false, 2)
	_multimesh(m_box, mats.flag, flags, [], false, 2)


## Dead grass poking through the snow in sheltered spots, by rocks and trees.
func _tussocks() -> void:
	var spots: Array = tree_spots.duplicate()
	var bushes: Array = []
	for t in spots:
		for k in 2:
			var p: Vector2 = t + Vector2(rng.randf_range(-3.0, 3.0), rng.randf_range(-3.0, 3.0))
			if not _is_free(p, 0.5) or _mask_at(path_mask, p.x, p.y) > 0.4 or absf(p.x) > HALF or absf(p.y) > HALF:
				continue
			if use_kit:
				if rng.randf() < 0.4:
					_kit_add("Bush_Common", _ground_xf(p, rng.randf_range(0.5, 0.9), 0.3), "bush")
				else:
					_kit_add("Grass_Wispy_Short", _ground_xf(p, rng.randf_range(0.35, 0.6), 0.1), "grass")
			else:
				var s := rng.randf_range(0.4, 0.8)
				bushes.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * 0.5, s)), Vector3(p.x, height_at(p.x, p.y) + s * 0.1, p.y)))
	if not bushes.is_empty():
		_multimesh(m_sph, mats.snowcap, bushes, [], true, 2)
	if not use_kit:
		return
	var placed := 0
	var tries := 0
	while placed < 150 and tries < 3000:
		tries += 1
		var p := Vector2(rng.randf_range(-HALF, HALF), rng.randf_range(-HALF, HALF))
		if not _is_free(p, 0.4) or _mask_at(path_mask, p.x, p.y) > 0.3 or _lake_e(p) < 1.15:
			continue
		# only in the hollows between drifts
		if height_at(p.x, p.y) > 0.6:
			continue
		placed += 1
		_kit_add("Grass_Wispy_Short" if rng.randf() < 0.7 else "Grass_Wispy_Tall", _ground_xf(p, rng.randf_range(0.3, 0.55), 0.08), "grass")


# ---------------------------------------------------------------- weather

## Wind-blown snow around the camera.
func _snowfall() -> void:
	snow = CPUParticles3D.new()
	snow.amount = 900
	snow.lifetime = 3.5
	snow.preprocess = 3.5
	snow.local_coords = false
	snow.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	snow.emission_box_extents = Vector3(22, 7, 22)
	snow.direction = Vector3(1, -0.25, 0.35)
	snow.spread = 18.0
	snow.initial_velocity_min = 3.0
	snow.initial_velocity_max = 6.0
	snow.gravity = Vector3(0.8, -1.2, 0.3)
	snow.angular_velocity_min = -90.0
	snow.angular_velocity_max = 90.0
	snow.scale_amount_min = 0.5
	snow.scale_amount_max = 1.3
	var q := QuadMesh.new()
	q.size = Vector2(0.045, 0.045)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.95, 0.97, 1.0)
	m.roughness = 1.0
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.emission_enabled = true
	m.emission = Color(0.2, 0.22, 0.26)
	q.material = m
	snow.mesh = q
	snow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(snow)


func _process(_delta: float) -> void:
	if snow == null:
		return
	var cam := get_viewport().get_camera_3d()
	if cam != null:
		var p := cam.global_position
		snow.global_position = Vector3(p.x - 6.0, p.y + 2.0, p.z - 2.0)
