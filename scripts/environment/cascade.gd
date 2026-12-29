extends RefCounted
## The Jungle's water: the river's sheet at one height all round the rock, the
## stream above, and the fall between them with its spray and its sound.

const FALL := """
shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_never, specular_disabled;
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
uniform float speed = 1.0;
varying vec3 wp;
void vertex() {
	float loose = smoothstep(0.05, 0.9, UV.y);
	VERTEX += NORMAL * sin(TIME * 5.0 + UV.x * 23.0 + UV.y * 9.0) * 0.12 * loose;
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	// long strands, stretched as they fall; two speeds, so they slip past each other
	float fall = pow(UV.y, 0.72);
	float a = texture(grain, vec2(UV.x * 2.3 + COLOR.g, fall * 0.55 - TIME * 0.62 * speed)).r;
	float b = texture(grain, vec2(UV.x * 5.9 + 0.37, fall * 1.15 - TIME * 1.05 * speed)).r;
	float c = texture(grain, vec2(UV.x * 13.0, fall * 0.5 - TIME * 0.8 * speed)).r;
	float strand = a * 0.5 + b * 0.32 + c * 0.24;
	float rim = smoothstep(0.0, 0.16, UV.x) * smoothstep(0.0, 0.16, 1.0 - UV.x);
	float body = smoothstep(0.66 - 0.24 * rim, 0.9 - 0.12 * rim, strand + 0.06 + 0.16 * UV.y);
	float lip = 1.0 - smoothstep(0.0, 0.1, UV.y);
	vec3 deep = vec3(0.045, 0.105, 0.10);
	vec3 white = vec3(0.50, 0.57, 0.57);
	ALBEDO = mix(deep, white, clamp(body * (0.55 + 0.45 * UV.y) + 0.14 * UV.y - lip * 0.35, 0.0, 1.0));
	ALPHA = clamp(mix(0.5, 0.96, body) * smoothstep(0.02, 0.3, rim + body * 0.3) * (0.92 - 0.25 * smoothstep(0.75, 1.0, UV.y)), 0.0, 1.0);
	ROUGHNESS = 0.45;
	BACKLIGHT = vec3(0.25, 0.3, 0.3);
}
"""
const MIST := """
shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_never, shadows_disabled, specular_disabled;
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
varying float life;
void vertex() {
	float seed = INSTANCE_CUSTOM.x;
	life = fract(TIME * (0.09 + 0.05 * seed) + seed * 7.0);
	vec3 centre = MODEL_MATRIX[3].xyz + vec3(-0.9 + seed * 0.4, 1.6 + 2.2 * seed, (seed - 0.5) * 2.4) * life * 2.6;
	float size = length(MODEL_MATRIX[0].xyz) * (0.55 + 0.9 * life);
	vec3 right = INV_VIEW_MATRIX[0].xyz;
	vec3 up = INV_VIEW_MATRIX[1].xyz;
	vec3 w = centre + (right * VERTEX.x + up * VERTEX.y) * size;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(w, 1.0)).xyz;
	NORMAL = normalize((inverse(MODEL_MATRIX) * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
}
void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float disc = 1.0 - smoothstep(0.1, 1.0, length(q));
	float n = texture(grain, UV * 0.5 + vec2(life * 0.2, 0.0)).r;
	float d = texture(depth_tex, SCREEN_UV).r;
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, d, 1.0);
	float soft = clamp((VERTEX.z - v.z / v.w) * 0.6, 0.0, 1.0);
	ALBEDO = vec3(0.72, 0.8, 0.8);
	ALPHA = disc * smoothstep(0.25, 0.75, n + 0.2) * 0.2 * sin(3.1416 * life) * soft;
	ROUGHNESS = 1.0;
}
"""

const FORD := preload("res://scripts/environment/ford.gdshader")

var arena: Node
var _grain: Texture2D


func _init(a: Node) -> void:
	arena = a
	_grain = a.Shaders.noise_tex(Color.BLACK, Color.WHITE, 0.03)


func _ford() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = FORD
	mat.set_shader_parameter("current", arena.mats.water.get_shader_parameter("n1"))
	mat.render_priority = -2
	return mat


## A sheet at `y` over every cell of `area` whose ground is lower and which
## `wanted` accepts (`ground`: the height under it, if not height_at()). It matches the terrain's own triangles, so the shallows'
## colour comes from the true depth.
func sheet(area: Rect2i, y: float, wanted: Callable, ground := Callable()) -> void:
	if not ground.is_valid():
		ground = arena.height_at
	var verts := PackedVector3Array()
	var colors := PackedColorArray()
	var idx := PackedInt32Array()
	var at := {}
	var corner := func(x: int, z: int) -> int:
		var key := Vector2i(x, z)
		if at.has(key):
			return at[key]
		at[key] = verts.size()
		verts.append(Vector3(x, y, z))
		colors.append(Color(clampf(0.5 + (y - float(ground.call(x, z))) * 0.5, 0, 1), 0, 0))
		return at[key]
	for z in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			if not wanted.call(x, z):
				continue
			var low: float = minf(minf(ground.call(x, z), ground.call(x + 1, z)), minf(ground.call(x, z + 1), ground.call(x + 1, z + 1)))
			if low >= y:
				continue
			var a: int = corner.call(x, z)
			var b: int = corner.call(x + 1, z)
			var c: int = corner.call(x, z + 1)
			var d: int = corner.call(x + 1, z + 1)
			idx.append_array(PackedInt32Array([a, b, c, b, d, c]))
	if idx.is_empty():
		return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	arena._deco_mesh(mesh, _ford(), Vector3.ZERO, Vector3.ONE, Vector3.ZERO, null, false)


## The fall: over the lip from `a` to `b` (its two ends), out along `out`, down to `foot_y`.
func fall(a: Vector3, b: Vector3, out: Vector3, foot_y: float) -> void:
	var mat := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = FALL
	mat.shader = sh
	mat.set_shader_parameter("grain", _grain)
	var r := RandomNumberGenerator.new()
	r.seed = 77
	# three curtains, the back one widest, the front ones in broken strips
	for layer: Array in [[0.0, 1.0, 0.0, 1.0], [0.05, 0.42, 0.7, 1.25], [0.5, 0.93, 0.95, 1.1], [0.3, 0.66, 1.3, 1.4]]:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		const ROWS := 16
		const COLS := 14
		var pts: Array = []
		for j in ROWS + 1:
			var t := float(j) / ROWS
			for i in COLS + 1:
				var u := float(i) / COLS
				var p := a.lerp(b, lerpf(layer[0], layer[1], u))
				# thrown clear, then straight down, spreading a little
				var y := lerpf(0.0, a.y - foot_y, pow(t, 1.25))
				var fling := sqrt(maxf(y, 0.0)) * 0.9 + float(layer[2]) * smoothstep(0.0, 0.25, t) + 0.35 * sin(u * 9.0 + float(layer[2]) * 5.0) * t
				p += out * (fling - 0.8 * (1.0 - smoothstep(0.0, 0.12, t))) + Vector3.DOWN * y
				p += (b - a).normalized() * (u - 0.5) * t * 1.6
				pts.append([p, Vector2(u, t)])
		for j in ROWS:
			for i in COLS:
				var k := j * (COLS + 1) + i
				for q: int in [k, k + 1, k + COLS + 1, k + 1, k + COLS + 2, k + COLS + 1]:
					st.set_uv(pts[q][1])
					st.set_color(Color(1, float(layer[2]), 0))
					st.set_normal(out)
					st.add_vertex(pts[q][0])
		var mi := MeshInstance3D.new()
		mi.name = "Fall"
		mi.mesh = st.commit()
		var m: ShaderMaterial = mat.duplicate()
		m.set_shader_parameter("speed", layer[3])
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		arena.deco.add_child(mi)
	var foot := (a + b) * 0.5 + out * 4.8
	foot.y = foot_y
	_boil(foot, a.distance_to(b) * 0.62)
	_spray(foot, a.distance_to(b), (b - a).normalized(), r)
	_roar(foot + Vector3.UP * 5.0)


## White water where it lands: a ring of foam on the pool.
func _boil(at: Vector3, r: float) -> void:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode blend_mix, depth_draw_never, shadows_disabled, specular_disabled;
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float d = length(q);
	float a = atan(q.y, q.x);
	float n = texture(grain, vec2(a * 0.48, d * 0.7 - TIME * 0.16)).r;
	float m = texture(grain, UV * 1.9 + vec2(TIME * 0.05, -TIME * 0.07)).r;
	ALBEDO = vec3(0.72, 0.79, 0.78);
	ALPHA = smoothstep(0.34 + d * 0.34, 0.72 + d * 0.2, n * 0.6 + m * 0.55) * (1.0 - smoothstep(0.55, 1.0, d)) * 0.85;
	ROUGHNESS = 0.7;
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = sh
	mat.set_shader_parameter("grain", _grain)
	mat.render_priority = -1
	var pm := PlaneMesh.new()
	pm.size = Vector2(2, 2)
	arena._deco_mesh(pm, mat, at + Vector3.UP * 0.06, Vector3(r * 1.1, 1, r * 1.35), Vector3.ZERO, null, false)


## Spray standing off its foot: soft cards the shader lifts and fades.
func _spray(at: Vector3, wide: float, along: Vector3, r: RandomNumberGenerator) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	var quad := QuadMesh.new()
	quad.size = Vector2(2, 2)
	mm.mesh = quad
	mm.instance_count = 26
	for i in mm.instance_count:
		var p := at + along * r.randf_range(-0.55, 0.55) * wide + Vector3(r.randf_range(-2.4, 1.6), r.randf_range(-0.4, 1.8), 0)
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * r.randf_range(2.0, 4.4)), p))
		mm.set_instance_custom_data(i, Color(r.randf(), 0, 0))
	var sh := Shader.new()
	sh.code = MIST
	var mat := ShaderMaterial.new()
	mat.shader = sh
	mat.set_shader_parameter("grain", _grain)
	var mi := MultiMeshInstance3D.new()
	mi.name = "Spray"
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(at - Vector3(14, 3, 14), Vector3(28, 22, 28))
	arena.deco.add_child(mi)


## Falling water, heard from half the gorge: filtered noise on a loop.
func _roar(at: Vector3) -> void:
	const RATE := 22050
	const SECS := 3
	const JOIN := 4000
	var r := RandomNumberGenerator.new()
	r.seed = 9917
	var raw := PackedFloat32Array()
	raw.resize(RATE * SECS + JOIN)
	var low := 0.0
	var mid := 0.0
	for i in raw.size():
		var w := r.randf_range(-1.0, 1.0)
		low += (w - low) * 0.045
		mid += (w - mid) * 0.32
		raw[i] = low * 2.1 + mid * 0.34
	var data := PackedByteArray()
	data.resize(RATE * SECS * 2)
	for i in RATE * SECS:
		var v := raw[i]
		if i < JOIN:   # the loop's seam, folded into its start
			var t := float(i) / JOIN
			v = v * sqrt(t) + raw[RATE * SECS + i] * sqrt(1.0 - t)
		data.encode_s16(i * 2, int(clampf(v * 0.6, -1.0, 1.0) * 32000.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.data = data
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_end = RATE * SECS
	var p := AudioStreamPlayer3D.new()
	p.name = "FallRoar"
	p.stream = wav
	p.unit_size = 16.0
	p.max_distance = 130.0
	p.volume_db = -5.0
	p.attenuation_filter_cutoff_hz = 3200.0
	p.autoplay = true
	if AudioServer.get_bus_index(&"Effects") >= 0:
		p.bus = &"Effects"
	p.position = at
	arena.deco.add_child(p)
