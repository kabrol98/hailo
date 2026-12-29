extends MeshInstance3D
## A limb long enough to take a ship out of the air: a horned, tapering cable of
## muscle that bends along a curve. The scene moves `root`, `reach` and `tip`.

const RINGS := 40
const SIDES := 12

var root := Vector3.ZERO
var knee := Vector3.ZERO
var tip := Vector3.ZERO
var girth := 0.9
## Turns it wraps round `tip` at the end, and how tightly.
var coil := 0.0
var axis := Vector3.RIGHT
var _mesh := ArrayMesh.new()


func _init() -> void:
	mesh = _mesh
	extra_cull_margin = 200.0
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.085, 0.05, 0.062)
	m.albedo_texture = load("res://assets/environment/cuticle.png")
	m.roughness = 0.34
	m.metallic_specular = 0.65
	m.uv1_scale = Vector3(1.5, 16.0, 1.0)
	m.rim_enabled = true
	m.rim = 0.6
	m.rim_tint = 0.4
	material_override = m


func _along(u: float) -> Vector3:
	# a quadratic to the target, then round it
	var reach := 1.0 if coil <= 0.0 else 0.72
	if u <= reach:
		var f := u / reach
		return root.lerp(knee, f).lerp(knee.lerp(tip, f), f)
	var f := (u - reach) / (1.0 - reach)
	var side := axis.cross(Vector3.UP).normalized()
	var a := f * TAU * coil
	var r := 3.0
	return tip + axis * (f * 3.4) + side * sin(a) * r + Vector3.UP * (cos(a) - 1.0) * r


func bend() -> void:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	var side := Vector3.ZERO
	for i in RINGS + 1:
		var u := float(i) / RINGS
		var at := _along(u)
		var ahead := (_along(minf(u + 0.01, 1.0)) - _along(maxf(u - 0.01, 0.0))).normalized()
		if side == Vector3.ZERO:
			side = ahead.cross(Vector3.UP if absf(ahead.y) < 0.95 else Vector3.RIGHT).normalized()
		side = (side - ahead * side.dot(ahead)).normalized()
		var up := side.cross(ahead)
		var r := girth * (1.0 - 0.9 * pow(u, 1.2)) * (1.0 + 0.16 * absf(sin(u * RINGS * 0.9)))
		for j in SIDES + 1:
			var a := TAU * j / SIDES
			var out := side * cos(a) + up * sin(a)
			# a keel of horn along its back
			var keel := 1.0 + 0.55 * pow(maxf(sin(a), 0.0), 8.0) * (0.4 + 0.6 * absf(sin(u * RINGS * 0.9)))
			v.append(at + out * r * keel)
			n.append(out)
			uv.append(Vector2(float(j) / SIDES, u))
	for i in RINGS:
		for j in SIDES:
			var a := i * (SIDES + 1) + j
			var b := a + SIDES + 1
			idx.append_array([a, a + 1, b, b, a + 1, b + 1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_NORMAL] = n
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_INDEX] = idx
	_mesh.clear_surfaces()
	_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
