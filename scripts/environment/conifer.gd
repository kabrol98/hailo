extends "res://scripts/environment/branchwork.gd"
## Three snow-loaded conifers. The leader and each projecting arm are
## identical in both distance meshes. Only the twig tips and small forks
## are omitted in the distance. The short shoots fold over both flanks.

const Shaders = preload("res://scripts/shaders.gd")
const TOPS := [9.48, 11.24, 8.68]
const REACH := [2.76, 2.02, 2.48]
const LEAN := [0.27, -0.23, 1.24]

var wood := ShaderMaterial.new()
var cap := ShaderMaterial.new()
var fir := ShaderMaterial.new()
var limbs := SurfaceTool.new()
var shoots := SurfaceTool.new()
var rng := RandomNumberGenerator.new()
var forms := [[], [], []]


func _init() -> void:
	wood.shader = preload("res://scripts/environment/bark.gdshader")
	wood.set_shader_parameter("frozen", true)
	wood.set_shader_parameter("bark", load("res://assets/environment/bark.png"))
	cap.shader = preload("res://scripts/environment/conifer.gdshader")
	cap.set_shader_parameter("powder", load("res://assets/environment/snow.png"))
	fir.shader = preload("res://scripts/environment/needles.gdshader")
	fir.set_shader_parameter("fir", load("res://assets/environment/fir.png"))
	Shaders.register_wind(cap)
	Shaders.register_wind(fir)


func plant(arena: Node) -> void:
	var previous: float = arena.chunk_size
	arena.chunk_size = 32.0
	for i in forms.size():
		if not forms[i].is_empty():
			var far := tree(i, true) if previous > 0 else null
			arena._multimesh(tree(i, false), null, forms[i], [], true, 1, far)
	arena.chunk_size = previous


func _leader(form: int, t: float) -> Vector3:
	return Vector3(LEAN[form] * t * t, TOPS[form] * t, sin(t * 5.0 + form) * 0.19 * t)


func tree(form: int, far: bool) -> ArrayMesh:
	timber.begin(Mesh.PRIMITIVE_TRIANGLES)
	limbs.begin(Mesh.PRIMITIVE_TRIANGLES)
	if not far:
		shoots.begin(Mesh.PRIMITIVE_TRIANGLES)
	rng.seed = 57081 + form * 357
	var stem := [Vector4(0, -0.81, 0, 0.497), Vector4(0, 0.23, 0, 0.392)]
	for i in range(1, 10):
		var t := i / 9.0
		stem.append(_ring(_leader(form, t), 0.356 * (1.0 - t) + 0.034))
	_limb(stem, 6 if far else 14, 2, true)
	# Bare stubs below the first live whorl. Keep long boughs well up
	# above the player and the tallest Thorn.
	if not far:
		for i in 9:
			var a := 2.399 * i + form
			var dir := Vector3(cos(a), 0.24 * sin(a * 2.0), sin(a))
			var root := _leader(form, (1.87 + i * 0.23) / TOPS[form])
			var end := root + dir * (0.47 + 0.226 * (i % 3))
			_limb([_ring(root, 0.094), _ring(root.lerp(end, 0.68) + Vector3.DOWN * 0.071, 0.053), _ring(end, 0.015)], 5)
	var rows := 9 if form == 1 else 8
	for j in rows:
		var t := float(j) / (rows - 1)
		var arms := 6 if j < 2 else (5 if j < 6 else 4)
		var azimuth := j * 1.679 + form * 2.1
		for i in arms:
			var a := azimuth + TAU * i / arms + rng.randf_range(-0.306, 0.306)
			var dir := Vector3(cos(a), 0, sin(a))
			var w: float = (4.48 + (TOPS[form] - 4.63) * t + rng.randf_range(-0.17, 0.152)) / TOPS[form]
			var root := _leader(form, w)
			var strike := 1.0 + (0.32 if form == 2 else 0.119) * cos(a)
			var reach: float = REACH[form] * (1.0 - 0.89 * t) * rng.randf_range(0.729, 1.048) * strike
			var bend := rng.randf_range(-0.35, 0.31) * reach
			var droop := minf(0.716, (0.19 + 0.47 * t) * reach * rng.randf_range(0.71, 1.05))
			var depth := rng.randf_range(0.71, 1.061) * (1.0 - 0.62 * t)
			var tilt := rng.randf_range(-0.083, 0.107) + 0.341 * t * t
			var weight := rng.randf_range(0.64, 1.0)
			_arm(root, dir, reach, bend, droop, depth, tilt, weight, far)
	var mesh := _commit(timber, wood)
	_commit(limbs, cap, mesh)
	if not far:
		_commit(shoots, fir, mesh)
	return mesh


# Snow presses the central arc down, while the new growth turns up again.
func _arc(dir: Vector3, reach: float, bend: float, droop: float, tilt: float, t: float) -> Vector3:
	return dir * reach * t + dir.cross(Vector3.UP) * bend * t * t + Vector3.UP * (tilt * t * t - droop * sin(1.85 * t))


func _arm(root: Vector3, dir: Vector3, reach: float, bend: float, droop: float, depth: float, tilt: float, weight: float, far: bool) -> void:
	var side := dir.cross(Vector3.UP)
	var rows := 2 if far else 5
	var sides := 4 if far else 6
	var last: Array = []
	for j in rows + 1:
		var t := float(j) / rows
		var center := root + _arc(dir, reach, bend, droop, tilt, t)
		var size := depth * (0.417 * (1.0 - t) + 0.694 * sin(t * PI) + 0.029)
		var ring: Array = []
		for i in sides + 1:
			var angle := TAU * i / sides - PI * 0.5
			var lobe := 0.91 + 0.15 * cos(9.7 * t + weight * 4.8 + angle)
			var p := center + side * cos(angle) * size * 0.673 * lobe + Vector3.UP * size * sin(angle) * 0.384
			var n := (side * cos(angle) * 0.81 + Vector3.UP * sin(angle) + dir * (t - 0.21)).normalized()
			var col := Color(0.51 + t * 0.41 + 0.076 * weight, weight * (0.498 + 0.413 * sin(angle)), t)
			var uv := Vector2(t * reach, float(i) / sides)
			ring.append([p, n, col, uv])
			if i > 0 and j > 0:
				for v in [last[i-1], last[i], ring[i-1], ring[i-1], last[i], ring[i]]:
					limbs.set_normal(v[1])
					limbs.set_color(v[2])
					limbs.set_uv(v[3])
					limbs.add_vertex(v[0])
		last = ring
	if far:
		return
	var elbow := root + _arc(dir, reach, bend, droop, tilt, 0.52)
	var end := root + _arc(dir, reach, bend, droop, tilt, 0.956)
	_limb([_ring(root, 0.087 * depth), _ring(elbow, 0.056 * depth), _ring(end, 0.017)], 4)
	for k in (4 if reach > 1.28 else 2):
		var t := 0.218 + 0.207 * k
		for kside: float in [-1, 1]:
			var start := root + _arc(dir, reach, bend, droop, tilt, t)
			var width := (0.54 + sin(PI * t) * 0.37) * depth
			var axis := (dir * (0.76 + 0.38 * t) + side * kside * (1.12 - t * 0.45)).normalized()
			var slope := 0.43 + 0.357 * sin(k * 1.627 + kside)
			_spray(start + side * (0.227 * width * kside), axis, width, slope, t, weight)


func _spray(start: Vector3, axis: Vector3, size: float, slope: float, sway: float, weight: float) -> void:
	var side := axis.cross(Vector3.UP)
	for k: int in [0, 1, 3, 3, 1, 4, 1, 2, 4, 4, 2, 5]:
		var v := 0.0 if k < 3 else 1.0
		var u := float(k % 3) - 1.0
		var p := start + size * (axis * v + side * (0.372 * u) - Vector3.UP * (slope * v + 0.185 * absf(u)))
		shoots.set_normal((Vector3.UP + axis * slope + side * u * 0.6).normalized())
		shoots.set_color(Color(0.72 + v * 0.28, weight, sway))
		shoots.set_uv(Vector2(u * 0.5 + 0.5, v))
		shoots.add_vertex(p)
