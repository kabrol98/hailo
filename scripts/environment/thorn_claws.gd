extends RefCounted
## Giant Thorn spines rooted in the rock round a boss's ground, bending in over
## it like the fingers of a hand: a landmark that shows over the walls from the
## far end of a zone. One mesh, nothing to collide with; root them where nobody
## walks.

const SIDES := 9
const RINGS := 30

var st: SurfaceTool
var rng := RandomNumberGenerator.new()


## Spines at each of `roots` ([foot, height]) leaning over `heart`, all in
## `mat`. Returns the mesh, in world space.
static func build(roots: Array, heart: Vector3, mat: Material, seed_id: int) -> MeshInstance3D:
	var me := new()
	me.rng.seed = seed_id
	me.st = SurfaceTool.new()
	me.st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for r in roots:
		me._spine(r[0], r[1], heart)
	me.st.index()
	me.st.generate_normals()
	me.st.generate_tangents()
	var mi := MeshInstance3D.new()
	mi.name = "ThornClaws"
	mi.mesh = me.st.commit()
	mi.material_override = mat
	return mi


## The Spire's own dark horn, with a wet edge to it against the sky.
static func hide() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.105, 0.075, 0.125)
	m.roughness = 0.42
	m.metallic_specular = 0.6
	m.rim_enabled = true
	m.rim = 0.5
	m.rim_tint = 0.3
	m.normal_enabled = true
	m.normal_scale = 1.4
	var n := FastNoiseLite.new()
	n.seed = 5
	n.frequency = 0.02
	n.domain_warp_enabled = true
	n.domain_warp_amplitude = 40.0
	var t := NoiseTexture2D.new()
	t.noise = n
	t.seamless = true
	t.as_normal_map = true
	t.bump_strength = 14.0
	m.normal_texture = t
	m.uv1_triplanar = true
	m.uv1_scale = Vector3.ONE * 0.12
	return m


## One spine: up and out from its foot, then curling in and down to a point,
## barbed along its back, with smaller ones round the root.
func _spine(foot: Vector3, tall: float, heart: Vector3) -> void:
	var inward := (heart - foot) * Vector3(1, 0, 1)
	var dist := inward.length()
	inward = inward.normalized()
	var side := inward.cross(Vector3.UP) * rng.randf_range(-0.22, 0.22) * dist
	var line := _curve(foot - Vector3.UP * 6.0, foot + Vector3.UP * tall * 0.55 - inward * dist * 0.22 + side,
		foot + Vector3.UP * tall * 1.12 + inward * dist * 0.1 + side, foot + Vector3.UP * tall * 0.86 + inward * dist * 0.62)
	var wide := tall * 0.062
	_tube(line, wide, true)
	for i in range(5, RINGS - 4, 3):
		var at: Vector3 = line[i]
		var along: Vector3 = (line[i + 1] - line[i - 1]).normalized()
		var out := (-inward - along * -inward.dot(along)).normalized()
		out = out.rotated(along, rng.randf_range(-0.7, 0.7))
		var size := wide * lerpf(2.6, 0.9, float(i) / RINGS) * rng.randf_range(0.7, 1.25)
		var b := at + out * wide * 0.3 * (1.0 - float(i) / RINGS)
		_tube(_curve(b, b + out * size * 0.7, b + out * size + along * size * 0.7, b + out * size * 1.05 + along * size * 1.6), size * 0.2, false)
	for k in 5:
		var a := TAU * k / 5.0 + rng.randf_range(-0.4, 0.4)
		var d := Vector3(cos(a), 0, sin(a))
		var h := tall * rng.randf_range(0.12, 0.3)
		var b := foot + d * wide * rng.randf_range(1.1, 2.0) - Vector3.UP * 4.0
		_tube(_curve(b, b + Vector3.UP * h * 0.6 + d * h * 0.35, b + Vector3.UP * h + d * h * 0.3, b + Vector3.UP * h * 1.25 - d * h * 0.1), h * 0.09, false)


func _curve(a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in RINGS + 1:
		out.append(a.bezier_interpolate(b, c, d, float(i) / RINGS))
	return out


## `line` as a tapering, ridged horn.
func _tube(line: PackedVector3Array, wide: float, big: bool) -> void:
	var step := 1 if big else 5
	var rings: Array = []
	var x := Vector3.RIGHT
	var n := line.size() - 1
	var twist := rng.randf_range(0.0, TAU)
	for i in range(0, n + 1, step):
		var t := float(i) / n
		var along := (line[mini(i + 1, n)] - line[maxi(i - 1, 0)]).normalized()
		x = (x - along * x.dot(along)).normalized()
		if x.length_squared() < 0.5:
			x = along.cross(Vector3.UP).normalized()
		var y := along.cross(x)
		# plates: each one flares and steps back in to the next
		var plate := fposmod(t * 11.0, 1.0)
		var r := wide * pow(1.0 - t, 0.72) * (1.0 + (0.2 * plate if big else 0.0)) + 0.02
		var ring := PackedVector3Array()
		var sides := SIDES if big else 5
		for k in sides + 1:
			var a := TAU * (k % sides) / sides + twist
			var ridge := 1.0 + (0.16 if k % 3 == 0 else -0.06) * float(big)
			ring.append(line[i] + (x * cos(a) + y * sin(a)) * r * ridge)
		rings.append(ring)
	for i in rings.size() - 1:
		var lo: PackedVector3Array = rings[i]
		var hi: PackedVector3Array = rings[i + 1]
		var m := lo.size() - 1
		for k in m:
			for c in [[lo, k, 0], [hi, k, 1], [hi, k + 1, 1], [lo, k, 0], [hi, k + 1, 1], [lo, k + 1, 0]]:
				st.set_uv(Vector2(float(c[1]) / m * 2.0, float(i + c[2]) * 0.5))
				st.add_vertex(c[0][c[1]])
