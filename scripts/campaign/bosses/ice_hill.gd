extends Node3D
## The hill of ice on the frozen lake that Rime sleeps in: snowed over, one
## more lump by the icebreaker, until it breathes (cutscene/rime_breathes.gd).
## apex.gd keeps the boss hidden under it and breaks it when the fight starts.
## It has no collider: nobody gets near it before then. Nothing here draws from
## the game's random numbers.

const SIZE := Vector3(6.2, 4.5, 5.4)
const PIECES := 54
const THICK := 0.55
const G := 14.0

const CODE := """
shader_type spatial;
render_mode cull_disabled;
instance uniform vec3 seat;
uniform float swell = 0.0;
uniform float heat = 0.0;
uniform float split = 0.0;
varying vec3 at;
varying vec3 up;
float hash(vec3 p) { return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453); }
vec3 hash3(vec3 p) { return vec3(hash(p), hash(p + 17.3), hash(p + 41.9)); }
float noise(vec3 p) {
	vec3 i = floor(p); vec3 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1,0,0)), f.x), mix(hash(i + vec3(0,1,0)), hash(i + vec3(1,1,0)), f.x), f.y),
		mix(mix(hash(i + vec3(0,0,1)), hash(i + vec3(1,0,1)), f.x), mix(hash(i + vec3(0,1,1)), hash(i + vec3(1,1,1)), f.x), f.y), f.z);
}
// distance to the nearest wall between cells
float cracks(vec3 p) {
	vec3 i = floor(p); vec3 f = fract(p);
	float a = 9.0; float b = 9.0;
	for (int x = -1; x <= 1; x++) for (int y = -1; y <= 1; y++) for (int z = -1; z <= 1; z++) {
		vec3 g = vec3(float(x), float(y), float(z));
		float d = length(g + hash3(i + g) * 0.9 - f);
		if (d < a) { b = a; a = d; } else if (d < b) { b = d; }
	}
	return b - a;
}
void vertex() {
	at = VERTEX + seat;
	VERTEX += normalize(at / vec3(25.0, 22.0, 20.0)) * swell * (0.35 + 0.65 * smoothstep(0.4, 3.0, at.y));
	up = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
}
void fragment() {
	float n = noise(at * 1.6) * 0.6 + noise(at * 5.3) * 0.4;
	float line = cracks(at * 0.62 + n * 0.35);
	float line_at = line;
	float snow = smoothstep(0.10, 0.34, normalize(up).y + (n - 0.5) * 0.9 - smoothstep(0.35, 0.0, abs(line_at)) * heat * 0.12) * (1.0 - split);
	if (!FRONT_FACING) { snow = 0.0; }
	float vein = smoothstep(0.075, 0.0, line);
	vec3 ice = mix(vec3(0.05, 0.15, 0.22), vec3(0.22, 0.42, 0.52), n);
	ice = mix(ice, vec3(0.62, 0.78, 0.86), smoothstep(0.03, 0.0, cracks(at * 1.7 + 3.0)) * 0.35);
	ALBEDO = mix(ice, vec3(0.80, 0.85, 0.92) * (0.86 + 0.2 * n), snow);
	ROUGHNESS = mix(0.16, 0.92, snow);
	SPECULAR = mix(0.7, 0.2, snow);
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4((vec3(noise(at * 9.0), noise(at * 9.0 + 5.0), noise(at * 9.0 + 9.0)) - 0.5) * mix(0.18, 0.4, snow), 0.0)).xyz);
	EMISSION = vec3(0.16, 0.62, 1.0) * vein * heat * (0.5 + 0.7 * n) * (1.0 - 0.75 * snow) + vec3(0.05, 0.22, 0.36) * heat * 0.12 * (1.0 - snow);
}
"""

var broken := false
var mat := ShaderMaterial.new()
var _whole := MeshInstance3D.new()
## [node, velocity, spin axis, spin, floor it lands on, down]
var _bits: Array = []
var _age := 0.0
var _faces: Array = []
static var _shader: Shader


func _ready() -> void:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = CODE
	mat.shader = _shader
	_faces = _dome()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for f: Array in _faces:
		# lumpy, with its edges still showing
		var flat := _facing(f)
		for v: Vector3 in f:
			st.set_normal((v / (SIZE * SIZE)).normalized().lerp(flat, 0.22).normalized())
			st.add_vertex(v)
	_whole.mesh = st.commit()
	_whole.material_override = mat
	add_child(_whole)
	set_process(false)


static func _facing(f: Array) -> Vector3:
	var n: Vector3 = (f[2] - f[0]).cross(f[1] - f[0]).normalized()
	return n if n.dot(f[0] + f[1] + f[2]) > 0.0 else -n


## Outward triangles of the hill, wound for Godot.
static func _dome() -> Array:
	var rough := FastNoiseLite.new()
	rough.seed = 23
	rough.frequency = 0.15
	var push := func(d: Vector3) -> Vector3:
		var p := d * SIZE
		p *= 1.0 + 0.30 * rough.get_noise_3dv(p) + 0.09 * rough.get_noise_3dv(p * 3.1 + Vector3.ONE * 9.0)
		return p
	var g := (1.0 + sqrt(5.0)) / 2.0
	var v := [Vector3(-1, g, 0), Vector3(1, g, 0), Vector3(-1, -g, 0), Vector3(1, -g, 0), Vector3(0, -1, g), Vector3(0, 1, g),
		Vector3(0, -1, -g), Vector3(0, 1, -g), Vector3(g, 0, -1), Vector3(g, 0, 1), Vector3(-g, 0, -1), Vector3(-g, 0, 1)]
	var tris: Array = []
	for t: Array in [[0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11], [1, 5, 9], [5, 11, 4], [11, 10, 2], [10, 7, 6], [7, 1, 8],
			[3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8], [3, 8, 9], [4, 9, 5], [2, 4, 11], [6, 2, 10], [8, 6, 7], [9, 8, 1]]:
		tris.append([(v[t[0]] as Vector3).normalized(), (v[t[1]] as Vector3).normalized(), (v[t[2]] as Vector3).normalized()])
	for i in 3:
		var finer: Array = []
		for t: Array in tris:
			var a: Vector3 = ((t[0] + t[1]) * 0.5).normalized()
			var b: Vector3 = ((t[1] + t[2]) * 0.5).normalized()
			var c: Vector3 = ((t[2] + t[0]) * 0.5).normalized()
			finer.append_array([[t[0], a, c], [a, t[1], b], [c, b, t[2]], [a, b, c]])
		tris = finer
	var out: Array = []
	for t: Array in tris:
		if maxf(t[0].y, maxf(t[1].y, t[2].y)) < -0.02:
			continue
		out.append([push.call(t[0]), push.call(t[2]), push.call(t[1])])
	return out


## How far it has risen on a breath, and how much shows through its cracks.
func breathe(swell: float, heat: float) -> void:
	mat.set_shader_parameter("swell", swell)
	mat.set_shader_parameter("heat", heat)


## It comes apart from the inside.
## Pieces go to either side of `front`, so that whoever stands there sees it.
func burst(front := Vector3.ZERO) -> void:
	if broken:
		return
	broken = true
	_whole.hide()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var seeds: Array[Vector3] = []
	for i in PIECES:
		var a := i * 2.39996
		var y := (i + 0.5) / PIECES
		var r := sqrt(1.0 - y * y)
		seeds.append(Vector3(cos(a) * r, y, sin(a) * r) * SIZE + Vector3(rng.randf_range(-0.4, 0.4), 0, rng.randf_range(-0.4, 0.4)))
	var piles: Array = []
	for i in PIECES:
		piles.append([])
	for f: Array in _faces:
		var mid: Vector3 = (f[0] + f[1] + f[2]) / 3.0
		var best := 0
		for i in PIECES:
			if seeds[i].distance_squared_to(mid) < seeds[best].distance_squared_to(mid):
				best = i
		piles[best].append(f)
	for pile: Array in piles:
		if not pile.is_empty():
			_bit(pile, rng, front)
	set_process(true)


func _bit(pile: Array, rng: RandomNumberGenerator, front: Vector3) -> void:
	var mid := Vector3.ZERO
	var edges := {}
	for f: Array in pile:
		mid += f[0] + f[1] + f[2]
		for k in 3:
			var a: Vector3 = f[k]
			var b: Vector3 = f[(k + 1) % 3]
			if edges.has([b, a]):
				edges.erase([b, a])
			else:
				edges[[a, b]] = true
	mid /= pile.size() * 3.0
	var inner := func(v: Vector3) -> Vector3: return v - v.normalized() * THICK
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tri := func(a: Vector3, b: Vector3, c: Vector3, n: Vector3) -> void:
		for v: Vector3 in [a, b, c]:
			st.set_normal(n)
			st.add_vertex(v - mid)
	for f: Array in pile:
		var n := _facing(f)
		tri.call(f[0], f[1], f[2], n)
		tri.call(inner.call(f[0]), inner.call(f[2]), inner.call(f[1]), -n)
	for e: Array in edges:
		var a: Vector3 = e[0]
		var b: Vector3 = e[1]
		var n: Vector3 = (b - a).cross(a).normalized()
		if n.dot((a + b) * 0.5 - mid) < 0.0:
			n = -n
		tri.call(a, inner.call(a), b, n)
		tri.call(b, inner.call(a), inner.call(b), n)
	var m := MeshInstance3D.new()
	m.mesh = st.commit()
	m.material_override = mat
	add_child(m)
	m.position = mid
	m.set_instance_shader_parameter("seat", mid)
	var out := Vector3(mid.x, 0, mid.z).normalized()
	var speed := rng.randf_range(4.0, 9.0) * (1.25 - 0.10 * mid.y)
	if front != Vector3.ZERO:
		var ahead := basis.inverse() * front
		var toward := out.dot(ahead)
		if toward > 0.55:
			var side := (out - ahead * toward)
			side = side.normalized() if side.length() > 0.05 else ahead.cross(Vector3.UP)
			out = (side + ahead * 0.35).normalized()
			speed = maxf(speed, 7.0)
	_bits.append([m, out * speed + Vector3.UP * (rng.randf_range(2.0, 4.5) + mid.y * 0.9), Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1)).normalized(),
		rng.randf_range(1.0, 4.5), rng.randf_range(0.12, 0.3), false])


## Pieces fall, skid a little and lie there; later the ice takes them back.
func _process(delta: float) -> void:
	_age += delta
	breathe(0.0, maxf(1.4 - _age * 0.7, 0.0))
	for b in _bits:
		var m: MeshInstance3D = b[0]
		var v: Vector3 = b[1]
		if not b[5]:
			v.y -= G * delta
		m.position += v * delta
		if float(b[3]) > 0.0:
			m.rotate(b[2], float(b[3]) * delta)
		if m.position.y < float(b[4]) and v.y <= 0.0:
			m.position.y = b[4]
			if v.y < -4.0:
				v = Vector3(v.x * 0.55, -v.y * 0.16, v.z * 0.55)
				b[3] = float(b[3]) * 0.4
			else:
				b[5] = true
				v.y = 0.0
		if b[5]:
			v = v.move_toward(Vector3.ZERO, delta * 5.0)
			b[3] = move_toward(float(b[3]), 0.0, delta * 6.0)
		b[1] = v
	if _age > 16.0:
		position.y -= delta * 0.35
	if _age > 21.0:
		queue_free()
