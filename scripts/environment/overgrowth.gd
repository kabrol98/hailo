extends RefCounted
## The Spine's roots over the wound: great limbs out of its crown, sagging
## across the hole and in over the broken buildings, with feelers under them
## and a mat of runners where they grip. They keep well over head height
## wherever anyone walks. One mesh per limb, no colliders, and
## nothing drawn from the level's stream.

var rng := RandomNumberGenerator.new()


func build(arena: Node, spine: Vector3, wound: Array) -> void:
	rng.seed = 6203
	var skin := ShaderMaterial.new()
	skin.shader = preload("res://scripts/environment/root.gdshader")
	skin.set_shader_parameter("cuticle", load("res://assets/environment/cuticle.png"))
	var rim := PackedVector2Array(wound)
	var foot := Vector2(spine.x, spine.z)
	var n := 11
	for i in n:
		var a := TAU * i / n + rng.randf_range(-0.2, 0.2)
		var d := Vector2.from_angle(a)
		var far := _reach(foot, d, rim)
		var edge := foot + d * far
		if far <= 0.0 or arena._in_mouth(edge):   # not over the ways down
			continue
		var lot: int = arena.fabric.lot_at(edge + d * 5.5)
		var top := 5.0 if lot < 0 else float(arena.fabric.lots[lot].h) + 0.8
		var bow := d.orthogonal() * (1.0 if i % 2 == 0 else -1.0) * far * rng.randf_range(0.08, 0.2)
		var crown := spine.y + rng.randf_range(15.0, 21.0)
		var thick := rng.randf_range(0.8, 1.5)
		var pts: Array = [
			_v(foot + d * 3.0, crown - 2.0),
			_v(foot + d * 9.0 + bow * 0.3, crown + 1.5),
			_v(foot + d * far * 0.42 + bow, lerpf(crown, spine.y + 9.0, 0.7)),
			_v(foot + d * (far * 0.75) + bow * 0.8, lerpf(spine.y + 9.0, top, 0.35)),
			_v(edge - d * 1.0 + bow * 0.2, lerpf(spine.y + 9.0, top, 0.85)),
			_v(edge + d * 2.5, top + rng.randf_range(0.4, 1.6)),
			_v(edge + d * 9.0 - bow * 0.3, top + 0.1),
			_v(edge + d * rng.randf_range(15.0, 24.0) - bow, top - rng.randf_range(0.5, 6.0))]
		var span := _bundle(arena, pts, thick, skin)
		# feelers hanging off the span, well over anyone's head
		for k in 5:
			var u := rng.randf_range(0.3, 0.8)
			var from := span.sample_baked(span.get_baked_length() * u * 0.6)
			var drop := rng.randf_range(1.5, maxf(from.y - spine.y - 4.5, 1.6))
			var sway := Vector3(rng.randf_range(-1.2, 1.2), 0, rng.randf_range(-1.2, 1.2))
			_limb(arena, [from, from + sway * 0.6 + Vector3.DOWN * drop * 0.45, from + sway + Vector3.DOWN * drop], rng.randf_range(0.06, 0.16), skin, 5)
		# and a mat of runners down the wall where it goes over
		for k in 12:
			var o := d.orthogonal() * rng.randf_range(-8.0, 8.0)
			var at := edge + o
			if arena._in_mouth(at):
				continue
			var y0 := top - rng.randf_range(0.0, 3.0)
			_limb(arena, [_v(edge + d * 1.0 + o * 0.2, top + 0.4), _v(at - d * 0.4, y0), _v(at + o * 0.2 - d * 0.7, y0 - rng.randf_range(3.0, 7.0)), _v(at + o * 0.4 - d * 0.9, maxf(y0 - rng.randf_range(8.0, 18.0), spine.y + 0.5))], rng.randf_range(0.1, 0.34), skin, 6)


## Three strands wound round each other.
func _bundle(arena: Node, pts: Array, r: float, skin: Material) -> Curve3D:
	var span: Curve3D
	var turn := rng.randf() * TAU
	for s in 3:
		var own: Array = []
		for j in pts.size():
			var a: Vector3 = pts[maxi(j - 1, 0)]
			var b: Vector3 = pts[mini(j + 1, pts.size() - 1)]
			var y := (b - a).normalized()
			var x := y.cross(Vector3.UP).normalized()
			var w := turn + TAU * s / 3.0 + j * 1.25
			var off := r * (0.72 + 0.35 * rng.randf()) * (1.0 - 0.45 * j / pts.size())
			own.append(pts[j] + (x * cos(w) + x.cross(y) * sin(w)) * off)
		var strand := _limb(arena, own, r * [0.8, 0.62, 0.45][s], skin, 11)
		if s == 0:
			span = strand
	return span


static func _v(p: Vector2, y: float) -> Vector3:
	return Vector3(p.x, y, p.y)


## Metres from `from` along `d` to the outline.
static func _reach(from: Vector2, d: Vector2, rim: PackedVector2Array) -> float:
	var best := -1.0
	for i in rim.size():
		var hit: Variant = Geometry2D.segment_intersects_segment(from, from + d * 200.0, rim[i], rim[(i + 1) % rim.size()])
		if hit is Vector2:
			var u := from.distance_to(hit)
			if best < 0.0 or u < best:
				best = u
	return best


func _limb(arena: Node, pts: Array, r: float, skin: Material, sides := 9) -> Curve3D:
	var curve := Curve3D.new()
	for i in pts.size():
		var a: Vector3 = pts[maxi(i - 1, 0)]
		var b: Vector3 = pts[mini(i + 1, pts.size() - 1)]
		curve.add_point(pts[i], -(b - a) * 0.18, (b - a) * 0.18)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var length := curve.get_baked_length()
	var rows := maxi(int(length / (0.8 if r > 0.5 else 1.1)), 4)
	var ref := Vector3.UP
	var phase := rng.randf() * TAU
	for j in rows + 1:
		var t := float(j) / rows
		var p := curve.sample_baked(t * length)
		var q := curve.sample_baked(minf(t * length + 0.3, length))
		var o := curve.sample_baked(maxf(t * length - 0.3, 0.0))
		var y := (q - o).normalized()
		var x := y.cross(ref)
		x = (x if x.length() > 0.05 else y.cross(Vector3.RIGHT)).normalized()
		var z := x.cross(y)
		var thick := r * (1.0 - 0.8 * pow(t, 1.4)) * (1.0 + 0.16 * sin(t * length * 1.3 + phase))
		for i in sides + 1:
			var a := TAU * i / sides
			var crest := pow(absf(cos(a * 2.0 + t * 7.0 + phase)), 1.4)
			var ridge := 0.86 + 0.3 * crest
			var n := x * cos(a) + z * sin(a)
			st.set_normal(n)
			st.set_color(Color(crest, 0, 0))
			st.set_uv(Vector2(float(i) / sides * maxf(roundf(r * 3.0), 1.0), t * length * 0.3))
			st.add_vertex(p + n * thick * ridge)
			if j < rows and i < sides:
				var k := j * (sides + 1) + i
				for v: int in [k, k + sides + 1, k + 1, k + 1, k + sides + 1, k + sides + 2]:
					st.add_index(v)
	st.generate_tangents()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = skin
	if r < 0.5:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = 150.0
	arena.deco.add_child(mi)
	return curve
