extends RefCounted
## Desert Relay. Weather along the softer beds, leaving iron-rich caps
## and chunks of broken ledge. Keep every cover body in the level script.
const Drift = preload("res://scripts/environment/drift.gd")

# Height, width and exposure. The waist stays close to the 1.3 m collider.
# A sharp undercut is confined to the cap above the player's head.
const TOWER := [
	Vector3(-0.27,1.18,0.46), Vector3(0.0,1.14,0.61), Vector3(0.061,1.30,0.82),
	Vector3(0.09,1.22,0.95), Vector3(0.104,1.09,0.63), Vector3(0.21,1.04,0.8),
	Vector3(0.29,1.0,0.91), Vector3(0.345,0.967,0.78), Vector3(0.38,1.007,0.85),
	Vector3(0.417,0.99,0.86), Vector3(0.445,1.056,0.99), Vector3(0.493,1.012,0.94),
	Vector3(0.531,0.951,0.86), Vector3(0.59,0.977,0.89), Vector3(0.632,0.858,0.73), Vector3(0.707,0.813,0.75),
	Vector3(0.737,0.857,0.84), Vector3(0.771,0.895,0.92), Vector3(0.785,0.854,0.84),
	Vector3(0.818,0.79,0.61), Vector3(0.844,0.83,0.51), Vector3(0.866,1.12,0.68),
	Vector3(0.901,1.39,0.89), Vector3(0.923,1.46,0.99), Vector3(0.978,1.41,0.93),
	Vector3(1.009,1.30,1.0), Vector3(1.04,0.93,0.96), Vector3(1.053,0.33,0.91),
]
const BOULDER := [
	Vector3(-0.72,0.81,0.45), Vector3(-0.23,1.02,0.65), Vector3(0.02,1.0,0.84),
	Vector3(0.28,0.93,0.93), Vector3(0.35,0.86,0.69), Vector3(0.39,0.88,0.73),
	Vector3(0.52,0.87,0.95), Vector3(0.75,0.69,0.97), Vector3(0.855,0.41,0.86),
]
var ground: ShaderMaterial
var columns := [[], [], []]
var blocks := [[], [], []]
var fragments: Array = []
var roll := RandomNumberGenerator.new()


func _init() -> void:
	roll.seed = 78211


func stack(arena: Node, pos: Vector3, h: float, w: float, strike: Vector3) -> void:
	var form := posmod(roundi(strike.y * 2.37), columns.size())
	var sc := Vector3(1.32, h / 6.0, 1.25 + 0.07 * cos(strike.z))
	columns[form].append(Transform3D(Basis(Vector3.UP, strike.x).scaled(sc), pos))
	# Angular slabs split away from one side of the column. Sink their
	# inner halves in the base, leaving only low debris around the rim.
	for i in 8:
		var a := strike.z + i * 0.76 + roll.randf_range(-0.22, 0.22)
		var d := Vector2.from_angle(a)
		var p := Vector2(pos.x, pos.z) + d * roll.randf_range(1.05,1.36)
		var foothold := Drift.seat(arena, p, -a, 1.0)
		var size := roll.randf_range(0.29,0.63) * w / 1.82
		var tilt := Basis(Vector3.BACK, roll.randf_range(-0.65,-0.13))
		var scale_m := Vector3(size * 0.84, size * 1.27, size * 1.22)
		foothold.basis = (foothold.basis * tilt).scaled_local(scale_m)
		blocks[i % blocks.size()].append(foothold)
	_skirt(arena, pos, w, 24)


func boulder(arena: Node, pos: Vector3, r: float, yaw: float, form: int) -> void:
	var sc := Vector3(r * 0.92, r * 0.94, r)
	blocks[form].append(Transform3D(Basis(Vector3.UP, yaw).scaled(sc), pos))
	_skirt(arena, pos, r * 1.08, 6)


func _skirt(arena: Node, pos: Vector3, radius: float, count: int) -> void:
	for i in count:
		var a := i * 2.4 + roll.randf_range(-0.25, 0.25)
		var dist := radius * roll.randf_range(0.81,1.48)
		var p := Vector2(pos.x, pos.z) + Vector2.from_angle(a) * dist
		var size := (2.1 - dist / radius) * roll.randf_range(0.87, 3.32)
		fragments.append(Drift.seat(arena, p, a, size))


# Fragments from a vertical lip travel downslope. Index the existing
# height field at two-metre intervals so the wash follows both layouts.
func _scree(arena: Node) -> void:
	var h: PackedFloat32Array = arena.heights
	var edge := int(arena.half)
	var n: int = arena.grid_half * 2 + 1
	for z in range(-edge, edge, 2):
		for x in range(-edge, edge, 2):
			var k: int = (z + arena.grid_half) * n + x + arena.grid_half
			var fall := Vector2(h[k-1] - h[k+1], h[k-n] - h[k+n])
			if h[k] > 4.0 or fall.length_squared() < 1.7 or roll.randf() > 0.57:
				continue
			var slide := fall.normalized()
			for i in roll.randi_range(2, 6):
				var p := Vector2(x, z) + slide * roll.randf_range(0.45, 3.2) + slide.orthogonal() * roll.randf_range(-0.9, 0.9)
				var fragment := Drift.seat(arena, p, roll.randf() * TAU, roll.randf_range(1.0, 3.18))
				if fragment.basis.y.normalized().y > 0.74 and arena._mask_at(arena.path_mask, p.x, p.y) < 0.45:
					fragments.append(fragment)
	for i in arena.wadi_pts.size() - 1:
		var a: Vector2 = arena.wadi_pts[i]
		var b: Vector2 = arena.wadi_pts[i + 1]
		var bank := a.direction_to(b).orthogonal()
		for j in ceili(a.distance_to(b) * 1.6):
			var p := a.lerp(b, roll.randf()) + bank * roll.randf_range(1.8, 4.43) * (1 if j % 2 else -1)
			fragments.append(Drift.seat(arena, p, roll.randf() * TAU, roll.randf_range(0.65, 2.1)))


# Suppress ripples and collect the darker material shed by each outcrop.
# The stamp under the relay also anchors its wing walls and awning posts.
func contacts(arena: Node, vegetation: RefCounted) -> void:
	var size := int(arena.grid_half) * 2 * Drift.PIXELS_PER_M
	var site := Image.create(size, size, false, Image.FORMAT_R8)
	for group: Array in columns:
		for xf: Transform3D in group:
			Drift.stamp(site, Vector2(xf.origin.x, xf.origin.z), 2.77)
	for group: Array in blocks:
		for xf: Transform3D in group:
			Drift.stamp(site, Vector2(xf.origin.x, xf.origin.z), xf.basis.x.length() * 1.76)
	for p: Vector2 in arena.tree_spots:
		Drift.stamp(site, p, 1.43)
	for group: Array in vegetation.tufts:
		for xf: Transform3D in group:
			Drift.stamp(site, Vector2(xf.origin.x, xf.origin.z), xf.basis.x.length() * 0.89, 0.84)
	for xf: Transform3D in vegetation.canes:
		if xf.basis.y.length() > 1.5:
			Drift.stamp(site, Vector2(xf.origin.x, xf.origin.z), 0.94)
	for i in 34:
		var x := i * 0.5 - 8.25
		if absf(x) >= 1.5:
			Drift.stamp(site, Vector2(x, 2.75), 1.15)
		Drift.stamp(site, Vector2(x, -8.75), 1.15)
	for side: float in [-1,1]:
		Drift.stamp(site, Vector2(2.4 * side, 4.9), 0.76)
	ground.set_shader_parameter("site_mask", ImageTexture.create_from_image(site))
	ground.set_shader_parameter("site_width", float(size) / Drift.PIXELS_PER_M)


func build(arena: Node) -> void:
	_scree(arena)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://scripts/environment/sandstone.gdshader")
	mat.set_shader_parameter("strata", load("res://assets/environment/strata.png"))
	mat.set_shader_parameter("grit", load("res://assets/environment/silt.png"))
	for f in columns.size():
		if not columns[f].is_empty():
			arena._multimesh(_carve(f, true), mat, columns[f])
		if not blocks[f].is_empty():
			arena._multimesh(_carve(f, false), mat, blocks[f])
	arena._multimesh(Drift.shingle(20277, Color("704130"), Color("ca9465")), null, fragments, [], false, 2)


# Cut several flat faces out of each layer. A fault through the cap need
# not continue into the pedestal. Each form has a different fracture plane.
static func _carve(form: int, column: bool) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var profile := TOWER if column else BOULDER
	var count := 48 if column else 15
	var phase := 1.78 * form
	var rng := RandomNumberGenerator.new()
	rng.seed = 449 + form
	var ring := PackedVector3Array()
	var last_tone := Color.WHITE
	for row: Vector3 in profile:
		var y := row.x
		var cap := column and y >= 0.85
		var shift := maxf(y, 0.0) * (0.24 if column else 0.09)
		var offset := Vector3(sin(phase + y), 0.0, cos(phase)) * shift
		if cap:
			offset += Vector3(0.13, 0.004, -0.095) * (form - 1)
		var tone := Color(row.z, 0.24 if cap else 0.54 + 0.13 * form, 0.0)
		var next := PackedVector3Array()
		for i in count:
			var a := TAU * i / count
			var d := Vector3(cos(a), 0, sin(a))
			var cut := phase + (0.9 if cap else 0.0)
			var rib := 0.48 * sin(5.0 * a + phase) + 0.33 * cos(3.0 * a - phase) + 0.24 * sin(8.0 * a)
			var shape := 1.0 + rib * (0.22 if cap else 0.126)
			shape = minf(shape, 0.89 / maxf(0.1, absf(cos(a - cut))))
			var joint := absf(sin(a * 2.0 + cut - y * 0.44))
			var seam := 1.0 - smoothstep(0.0, 0.28 if cap else 0.14, joint)
			var face := (shape - seam * (0.31 if cap else 0.125) + rng.randf_range(-0.036, 0.04)) * row.y
			var tilt := sin(a - phase) * 0.032 + cos(3.0*a) * 0.013 + rng.randf_range(-0.005, 0.005)
			if column:
				var pedestal := smoothstep(0.0, 0.63, y)
				tilt += (sin(a - phase) * 0.051 - 0.04) * pedestal * (0.5 + 0.36 * form)
				# Cut coves on the lee side at different heights. A slab
				# narrows only where it lost its outside edge.
				var flank := smoothstep(-0.5, 0.98, sin(a + phase))
				if cap:
					face *= 0.89 + 0.3 * flank
					tilt += (flank - 0.5) * 0.021
				else:
					var eroded := smoothstep(0.22, 0.66, y + rib * 0.07)
					face += eroded * (sin(y * 17.0 + a * 2.0 + phase) * 0.113 - 0.129 * flank)
					face += 0.041 * sin(a * 10.0 + y * 3.3)
			else:
				tilt = tilt * 3.4 + 0.09 * cos(2.0 * a - phase)
				face *= 1.0 - 0.08 * form + 0.11 * cos(a - y * 2.6)
			var rise := (y + tilt) * (6.0 if column else 1.0)
			next.append(offset + d * face + Vector3.UP * rise)
		if not ring.is_empty():
			for i in count:
				for v: Vector3 in [ring[i-1], ring[i], next[i-1], next[i-1], ring[i], next[i]]:
					st.set_color(last_tone if v == ring[i-1] or v == ring[i] else tone)
					st.add_vertex(v)
		last_tone = tone
		ring = next
	var center := Vector3.ZERO
	for v in ring:
		center += v
	center /= count
	for i in count:
		for v: Vector3 in [ring[i-1], ring[i], center]:
			st.set_color(last_tone)
			st.add_vertex(v)
	st.generate_normals()
	st.index()
	return st.commit()
