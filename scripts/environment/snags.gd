extends "res://scripts/environment/branchwork.gd"
## Three desert snags. Compact forks follow the sail-like twists in the
## trunk. Broken branches start above the taller navigation capsule.
const Shaders = preload("res://scripts/shaders.gd")
const AXES := [
	[Vector4(0.13, 2.96, -0.07, 0.22), Vector4(0.03, 3.79, -0.22, 0.21), Vector4(-0.56, 4.33, -0.16, 0.148),
		Vector4(-0.81, 5.22, 0.05, 0.099), Vector4(-0.64, 5.58, -0.27, 0.048), Vector4(-0.97, 6.14, -0.4, 0.021)],
	[Vector4(-0.09, 3.08, -0.08, 0.25), Vector4(0.11, 3.69, 0.0, 0.198), Vector4(0.25, 4.4, 0.38, 0.147),
		Vector4(0.04, 4.89, 0.43, 0.128), Vector4(-0.19, 5.12, 0.54, 0.105), Vector4(-0.19, 5.74, 0.78, 0.094)],
	[Vector4(-0.13, 3.13, 0.05, 0.234), Vector4(0.17, 3.96, 0.08, 0.19), Vector4(0.37, 4.51, -0.08, 0.152),
		Vector4(0.95, 5.16, -0.17, 0.12), Vector4(1.19, 6.24, -0.24, 0.06), Vector4(1.66, 6.44, -0.21, 0.014)],
]
var stems := [[], [], []]
var tufts := [[], [], []]
var canes: Array = []
var roll := RandomNumberGenerator.new()


func snag(form: int, xf: Transform3D) -> void:
	# Keep the trunk radius steady at cover height, varying crown height
	# by the scale drawn for the original tree at this site.
	var h := clampf(xf.basis.y.length(), 0.82, 1.07)
	xf.basis = xf.basis.orthonormalized().scaled(Vector3(1.0, h, 1.0))
	stems[form % stems.size()].append(xf)


func scrub(xf: Transform3D) -> void:
	var form := posmod(roundi(xf.origin.x * 13.0 + xf.origin.z * 41.0), tufts.size())
	tufts[form].append(xf)


func cane(body: Node3D, p: Vector3, angles: Vector3, radius: float, length_m: float) -> void:
	var basis := Basis.from_euler(angles).scaled_local(Vector3(radius, length_m, radius))
	canes.append(body.transform * Transform3D(basis, p))


func build(arena: Node) -> void:
	var wood := ShaderMaterial.new()
	wood.shader = preload("res://scripts/environment/driftwood.gdshader")
	wood.set_shader_parameter("bark", load("res://assets/environment/bark.png"))
	var foliage := ShaderMaterial.new()
	foliage.shader = preload("res://scripts/environment/sage.gdshader")
	foliage.set_shader_parameter("blade", load("res://assets/environment/blade.png"))
	Shaders.register_wind(foliage)
	for i in stems.size():
		if not stems[i].is_empty():
			arena._multimesh(_snag(i), wood, stems[i])
		if not tufts[i].is_empty():
			arena._multimesh(_yucca(i), foliage, tufts[i], [], true, 2)
	var skin := ShaderMaterial.new()
	skin.shader = preload("res://scripts/environment/cactus.gdshader")
	skin.set_shader_parameter("freckles", load("res://assets/environment/silt.png"))
	if not canes.is_empty():
		arena._multimesh(_ribbed(), skin, canes)


func _snag(form: int) -> ArrayMesh:
	roll.seed = 67734 + form
	timber.begin(Mesh.PRIMITIVE_TRIANGLES)
	var trunk := [Vector4(0, -0.56, 0, 0.49), Vector4(-0.035, 0.18, 0.04, 0.398),
		Vector4(0.07, 0.96, -0.075, 0.318), Vector4(-0.07, 1.76, -0.06, 0.267), Vector4(0, 2.44, 0.04, 0.257)]
	trunk.append_array(AXES[form])
	# A very short taper closes each exposed break.
	trunk.append(_ring(_pos(trunk.back()) + Vector3(0.025, 0.085, 0), 0.001))
	_limb(trunk, 18, 1.0, true)
	for i in 6:
		var a := i * 2.4 + form
		var d := Vector3(cos(a), 0, sin(a))
		_limb([_ring(d * 0.12 + Vector3.UP * 1.1, 0.094), _ring(d * 0.32 + Vector3.UP * 0.22, 0.152),
			_ring(d * 0.53 - Vector3.UP * 0.09, 0.094), _ring(d * 0.69 - Vector3.UP * 0.47, 0.043)], 6)
	for i in 6 - form:
		var a := 2.43 * i + form * 1.6
		var d := Vector3(cos(a), 0, sin(a))
		var side := d.cross(Vector3.UP)
		var p := _pos(trunk[6 + (i >> 1)])
		var radius := 0.119 - 0.012 * i
		var reach := roll.randf_range(0.59, 1.38)
		var elbow := p + d * reach * 0.47 + Vector3.UP * roll.randf_range(0.24, 0.87)
		var joint := elbow + d * reach * 0.46 + side * 0.31 + Vector3.UP * roll.randf_range(0.08, 0.56)
		var wrist := joint + (d * 0.25 + Vector3.UP * 0.69) * reach
		var end := wrist - side * 0.37 + d * 0.36 + Vector3.UP * 0.32
		_limb([_ring(p, radius * 1.24), _ring(elbow, radius), _ring(joint, radius * 0.71),
			_ring(wrist, radius * 0.54), _ring(end, 0.034), _ring(end + Vector3.UP * 0.25, 0.003)], 7)
		_limb([_ring(elbow, radius * 0.62), _ring(elbow - side * 0.14 + d * 0.41 + Vector3.UP * 0.32, 0.036),
			_ring(elbow + d * 0.47 + Vector3.UP * 0.78, 0.003)], 5)
		_limb([_ring(joint, 0.045), _ring(joint + d * 0.68, 0.031),
			_ring(joint + d * 0.87 + side * 0.17 + Vector3.UP * 0.19, 0.004)], 4)
		if i % 2 == 0:
			_limb([_ring(wrist, 0.033), _ring(wrist + side * 0.38 + Vector3.UP * 0.32, 0.017),
				_ring(wrist + side * 0.41 - d * 0.16 + Vector3.UP * 0.68, 0.003)], 4)
	return _commit(timber, null)


# Individual leaves, folded down the midrib and curled at the ends. Most
# of the outer growth dies to an ochre skirt around the silver-green core.
func _yucca(form: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	roll.seed = 7304 + form * 11
	for i in 43:
		var t := i / 43.0
		var a := 2.4 * i + roll.randf_range(-0.15, 0.15)
		var d := Vector3(cos(a), 0, sin(a))
		var side := d.cross(Vector3.UP)
		var start := d * (0.04 + 0.13 * t) - Vector3.UP * 0.12
		var reach := (0.12 + 0.84 * t) * roll.randf_range(0.73, 1.09)
		var h := (1.12 - t * 0.55) * roll.randf_range(0.78, 1.19) * (0.74 + form * 0.13)
		var w := roll.randf_range(0.034, 0.067) * (1.22 - form * 0.18)
		var age := t * 0.74 + roll.randf_range(-0.13, 0.35)
		var curl := roll.randf_range(-0.18, 0.18)
		var last: Array = []
		for j in 5:
			var u := j * 0.25
			var mid := start + d * u * reach + side * curl * u * u + Vector3.UP * (u * h - 0.49 * t * pow(u, 3.0))
			var axis := (d * reach + Vector3.UP * (h - 1.47 * t * u * u)).normalized()
			var edge := side.rotated(axis, u * curl * 4.0)
			var up := edge.cross(axis)
			var width := w * (0.015 + 0.81 * (1.0 - u * u) + 0.25 * sin(PI * u))
			var row: Array = []
			for k in 3:
				var pos := mid + edge * (k-1) * width + up * (0.0 if k == 1 else width * 0.41)
				var n := (up + edge * (1-k) * 0.41 + Vector3.UP * 0.26).normalized()
				row.append([pos, n, Vector2(k * 0.5, u), Color(0.32 + u * 0.68, age, 0.26 * form)])
				if k == 0 or j == 0:
					continue
				for v in [last[k-1], row[k-1], last[k], row[k-1], row[k], last[k]]:
					st.set_color(v[3])
					st.set_uv(v[2])
					st.set_normal(v[1])
					st.add_vertex(v[0])
			last = row
	return _commit(st, null)


# Ten ribs. The shader adjusts the length of each end cap to the actual
# thickness of the joint, so a long stem has the same rounded tip as a bud.
static func _ribbed() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var last: Array = []
	for j in 10:
		var end := j - 4 if j < 5 else j - 5
		var a := end * PI * 0.125
		var row: Array = []
		for i in 41:
			var phase := i * TAU / 40.0
			var d := Vector3(cos(phase), 0, sin(phase))
			var bump := cos(phase * 10.0)
			var r := 0.932 + 0.068 * bump
			var v := d * r * cos(a) + Vector3.UP * (sin(a) + (-1.0 if j < 5 else 1.0))
			var flank := Vector3(-d.z, 0, d.x)
			var n := ((d + flank * 0.6 * sin(phase * 10.0)) * cos(a) + Vector3.UP * sin(a)).normalized()
			row.append([Vector3(v.x, v.y * 0.25, v.z), n, Vector2(float(i) / 4.0, v.y)])
			if i == 0 or j == 0:
				continue
			for pt in [last[i-1], last[i], row[i-1], row[i-1], last[i], row[i]]:
				st.set_normal(pt[1])
				st.set_uv(pt[2])
				st.add_vertex(pt[0])
		last = row
	return _commit(st, null)
