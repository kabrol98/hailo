extends RefCounted
## The world beyond the playable boundary. Radial strips give the mountains
## real parallax without extending the height map, collision or nav bakes.
const Shaders = preload("res://scripts/shaders.gd")
const STEPS := 512
const ROWS := 24
const ROCK := """
shader_type spatial;
uniform sampler2D detail : filter_linear_mipmap, repeat_enable;
uniform vec3 stone : source_color;
uniform vec3 cap : source_color;
uniform float snowline;
uniform float strata;
varying vec3 wp;
varying vec3 norm;
void vertex() {
	wp = VERTEX;
	norm = NORMAL;
}
void fragment() {
	// Continuous projections keep texture gradients stable across creases.
	float tilt = wp.y + wp.z * 0.07;
	vec2 scale = vec2(0.012, 0.006);
	float crags = mix(texture(detail, vec2(wp.x, tilt) * scale).r,
		texture(detail, vec2(wp.z, tilt) * scale).r, smoothstep(0.2, 0.8, abs(norm.x)));
	float shale = texture(detail, vec2((wp.x + wp.z) * 0.003, tilt * 0.035)).r;
	float high = smoothstep(snowline - 0.32, snowline + 0.16,
		COLOR.r + norm.y * 0.53 + (crags - 0.5) * 0.62);
	vec3 albedo = mix(stone, cap, high);
	ALBEDO = albedo * (0.54 + crags * 0.81 + (shale - 0.5) * strata);
	ROUGHNESS = 0.92;
}
"""
const SPIRES := """
shader_type spatial;
uniform bool hull;
uniform vec3 cut = vec3(0.0);   // as in shaders.gd's windows
varying vec3 wp;
varying vec3 axis;
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	axis = abs(MODEL_NORMAL_MATRIX * NORMAL);
}
void fragment() {
	float x = axis.x > 0.7 ? wp.z : wp.x;
	vec2 p = vec2(x / 2.6, wp.y / 3.7);
	vec2 f = fract(p);
	float seed = fract(sin(dot(floor(p), vec2(49.71, 27.31))) * 1452.5);
	float glass = step(0.13, f.x) * step(0.41, f.y) * step(axis.y, 0.5);
	if (hull) {
		float seam = 1.0 - smoothstep(0.0, 0.13, abs(f.x - 0.5));
		ALBEDO = mix(vec3(0.035, 0.021, 0.045), vec3(0.1, 0.08, 0.13), glass);
		EMISSION = vec3(1.0, 0.05, 0.47) * seam * step(0.78, seed);
	} else {
		ALBEDO = mix(vec3(0.16, 0.17, 0.19), vec3(0.022, 0.054, 0.076), glass);
		EMISSION = vec3(0.92, 0.65, 0.34) * glass * step(0.93, seed);
		EMISSION *= step(cut.z, distance(floor(wp.xz / 22.0) * 22.0, cut.xy));
	}
	METALLIC = 0.55;
	ROUGHNESS = 0.38;
}
"""


static func build(arena: Node, level: String) -> void:
	if arena.has_method("scorch"):
		return   # the Hulk draws its own plain (carcass.gd)
	var radius := float(arena.half) * 1.48 + 14.0
	if level in ["city", "ship"]:
		_spires(arena, radius, level == "ship")
		return
	var noise := FastNoiseLite.new()
	noise.seed = arena.level_seed
	noise.frequency = 0.011
	noise.fractal_octaves = 5
	noise.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	var heights := {"desert": 0.42, "arctic": 0.68, "jungle": 0.49}
	var peak: float = radius * heights.get(level, 0.49)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row in ROWS + 1:
		var t := float(row) / ROWS
		var r := radius * (1.0 + t * 0.67)
		# Two broken ridgelines. A steep near face hides the ground's outer edge.
		var profile := smoothstep(0.0, 0.38, t) * (1.0 - smoothstep(0.4, 0.64, t) * 0.65) + 0.85 * smoothstep(0.57, 0.98, t)
		for i in STEPS:
			var p := Vector2.from_angle(i * TAU / STEPS) * r
			var n := noise.get_noise_2dv(p * 0.57) * 0.47 + 0.5
			var gain := 0.64 + noise.get_noise_2dv(p * 0.23) * 0.36
			var h := n * gain
			if level == "desert":
				h = smoothstep(0.16, 0.55, h) * 0.69 + h * 0.21
			elif level == "arctic":
				# Broad shoulders between the sharp tips, with a few
				# exposed cols instead of a sawtooth at every sample.
				var fold := noise.get_noise_2dv(p * (48.0 / radius))
				h = h * 0.47 + (0.29 + fold * 0.23) * 0.53
			# A slower envelope cuts saddles across both rows so the distant
			# peaks do not read as a continuous wall around the player.
			var saddle := smoothstep(-0.6, 0.57, noise.get_noise_2dv(p * 0.19 + Vector2(75, 41)))
			var y := h * profile * (0.24 + 0.76 * saddle)
			if level == "desert":
				# Resistant beds hold a lip. Keep the low saddles open.
				var bed := y * 4.0
				var tooth := noise.get_noise_2dv(p * 3.71) * 0.073
				y = (floorf(bed) + smoothstep(0.07, 0.72, fposmod(bed, 1.0))) * 0.173 + y * 0.308
				y += profile * tooth * (0.41 + 0.59 * saddle)
			st.set_color(Color(y, 0, 0))
			st.add_vertex(Vector3(p.x, peak * y - 6.0, p.y))
			if row > 0:
				var a := (row - 1) * STEPS + i
				var b := (row - 1) * STEPS + (i + 1) % STEPS
				for index in [a, a + STEPS, b, b, a + STEPS, b + STEPS]:
					st.add_index(index)
	st.generate_normals()
	var mat := ShaderMaterial.new()
	if level == "desert":
		mat.shader = load("res://scripts/environment/mesas.gdshader")
		mat.set_shader_parameter("strata", load("res://assets/environment/strata.png"))
		mat.set_shader_parameter("fault", Shaders.noise_tex(Color.BLACK, Color.WHITE, 0.045, 512, 5))
	elif level == "arctic":
		mat.shader = load("res://scripts/environment/divide.gdshader")
		mat.set_shader_parameter("detail", Shaders.noise_tex(Color.BLACK, Color.WHITE, 0.045, 512, 5))
		mat.set_shader_parameter("scale_m", 216.0 / radius)
	else:
		mat.shader = Shaders._shader("horizon", ROCK)
		mat.set_shader_parameter("detail", Shaders.noise_tex(Color.BLACK, Color.WHITE, 0.045, 512, 5))
		var palette: Array = {
			"jungle": [Color("39403e"), Color("38502b"), 0.6, 0.22],
		}.get(level, [Color("49413b"), Color("797369"), 0.78, 0.35])
		mat.set_shader_parameter("stone", palette[0])
		mat.set_shader_parameter("cap", palette[1])
		mat.set_shader_parameter("snowline", palette[2])
		mat.set_shader_parameter("strata", palette[3])
	var mi := MeshInstance3D.new()
	mi.name = "Watershed"
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	arena.deco.add_child(mi)


static func _spires(arena: Node, r: float, hull: bool) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = arena.level_seed
	var pieces: Array = []
	var count := 39 if hull else 55
	for i in count:
		var a := TAU * (i + rng.randf_range(-0.4, 0.4)) / count
		var dir := Vector3(cos(a), 0, sin(a))
		var foot := dir * (r + rng.randf_range(12, 80))
		var w := rng.randf_range(10, 26) if hull else rng.randf_range(14, 37)
		var h := r * rng.randf_range(0.17, 0.57) * (0.8 + 0.29 * sin(5.0 * a))
		var turn := Basis.IDENTITY
		if hull:
			turn = Basis(Vector3.UP, -a) * Basis(Vector3.BACK, rng.randf_range(-0.34, 0.08))
		for tier in (3 if hull else rng.randi_range(1, 3)):
			var size := Vector3(w, h, w * (0.42 if hull else 0.85))
			pieces.append(Transform3D(turn.scaled_local(size), foot + turn.y * (h * 0.5)))
			foot += turn.y * h * 0.98
			h *= rng.randf_range(0.08, 0.28)
			w *= rng.randf_range(0.37, 0.83)
	var mat := ShaderMaterial.new()
	mat.shader = Shaders._shader("skyline", SPIRES)
	mat.set_shader_parameter("hull", hull)
	arena._multimesh(arena.m_box, mat, pieces, [], false)
