extends RefCounted
## Three growth forms along the river. Narrow trail grass shares the same
## folds as the bank plants. The tallest reeds carry a pair of copper seed heads.
## Keep local y = -0.27 at the foot for the existing grass transforms.

const Shaders = preload("res://scripts/shaders.gd")
var st := SurfaceTool.new()
var rng := RandomNumberGenerator.new()


static func material() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://scripts/environment/sedge.gdshader")
	mat.set_shader_parameter("blade", load("res://assets/environment/blade.png"))
	Shaders.register_wind(mat)
	return mat


func tuft(bank: bool, seed_heads := false) -> ArrayMesh:
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	rng.seed = 19571 if seed_heads else (71231 if bank else 14591)
	var count := 14 if bank else 13
	for i in count:
		var a := i * 2.39996 + rng.randf_range(-0.294, 0.294)
		var d := Vector3(cos(a), 0, sin(a))
		var t := float(i) / count
		var foot := d*(0.019+0.186*t) - Vector3.UP*(0.269+(0.03 if bank else 0.081)*t)
		var h := lerpf(0.587 if bank else 0.461, 0.276, t) * rng.randf_range(0.78, 1.17)
		var width := rng.randf_range(0.012, 0.022)*(1.14 if bank else 0.83)
		var lean := lerpf(0.073, 0.313, t) * rng.randf_range(0.85, 1.36)
		if bank:
			# Water and age bow the older, outer leaves down to the water.
			width *= 0.84
			lean *= rng.randf_range(0.93, 1.74)
			h *= rng.randf_range(0.67, 1.13)
		var joints := 5 if bank else (2 if i < 7 else 1)
		_leaf(foot, d, h, width, lean, joints, bank or i < 3)
	if seed_heads:
		_inflorescence(Vector3(0.067, -0.301, 0.056), Vector3.RIGHT, 0.688)
		_inflorescence(Vector3(-0.069, -0.302, 0.012), Vector3.FORWARD, 0.576)
	st.index()
	var mesh := st.commit()
	mesh.resource_name = "SeedHead" if seed_heads else ("Reed" if bank else "Meadow")
	return mesh


func _leaf(p: Vector3, out: Vector3, h: float, w: float, lean: float, joints: int, folded: bool) -> void:
	var side := out.cross(Vector3.UP)
	var turn := rng.randf_range(-1.37, 1.23)
	var hook := rng.randf_range(0.18, 0.87 if joints == 5 else 0.73) * lean
	var age := rng.randf_range(0.08, 0.96)
	var n := 2 if folded else 1
	var last := []
	for i in joints + 1:
		var f := i / float(joints)
		var extent := 0.24*f + 0.76*f*f
		var mid := p + out*(extent*lean) + Vector3.UP*(h*f - hook*f*f*f)
		var tangent := (out*(lean*(0.24+1.52*f))+Vector3.UP*(h-3.0*hook*f*f)).normalized()
		var crosswise := side.rotated(tangent, turn*f)
		var axis := crosswise.cross(tangent).normalized()
		var spread := w * (1.0 - 0.57*f*f)
		var row := []
		for k in n + 1:
			var x := k*2.0/n - 1.0
			if i == joints:
				x = 0.0
			var pt := mid + spread*(crosswise*x-axis*absf(x)*0.61)
			var normal := (axis+crosswise*(0.94*x)).normalized()
			row.append([pt, normal, Vector2(x*0.5+0.5, f), Vector2(age, 0)])
			if k > 0 and i > 0:
				_triangle(last[k-1], row[k-1], last[k])
				if i < joints:
					_triangle(row[k-1], row[k], last[k])
		last = row


# A pentagonal stalk with a tapered head. Bend the whole stalk
# in the vertex shader so its head cannot separate from the tip in a gust.
func _inflorescence(foot: Vector3, dir: Vector3, h: float) -> void:
	var axis := (Vector3.UP+dir*0.186).normalized()
	var right := dir.cross(Vector3.UP)
	var along := right.cross(axis)
	var last := []
	for v: Vector3 in [Vector3(0, 0.007, 0.0), Vector3(0.857, 0.004, 0.0), Vector3(0.875, 0.011, 0.71),
			Vector3(0.924, 0.013, 1.0), Vector3(0.979, 0.009, 0.804), Vector3(1, 0.001, 0.61)]:
		var row := []
		for k in 6:
			var u := k*0.2
			var radial := right*cos(u*TAU) + along*sin(u*TAU)
			var p := foot + axis*h*v.x + radial*v.y
			row.append([p, radial, Vector2(u, v.x), Vector2(0.633, v.z)])
			if not last.is_empty() and k > 0:
				_triangle(last[k-1], last[k], row[k-1])
				_triangle(row[k-1], last[k], row[k])
		last = row


func _triangle(a: Array, b: Array, c: Array) -> void:
	for v: Array in [a, b, c]:
		st.set_normal(v[1])
		st.set_uv(v[2])
		st.set_uv2(v[3])
		st.add_vertex(v[0])
