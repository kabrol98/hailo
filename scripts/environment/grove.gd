extends RefCounted
## The floodplain figs. Heights and radii are in metres, with a 0.65 m
## reference trunk. Each tree has its own branch plan. Distant stands follow
## the same plan with fewer sections per limb and straighter leaf sprays.

const Shaders = preload("res://scripts/shaders.gd")
const RADIUS := 0.65
const FORMS := 3
const BUTTRESSES := 7
const LEADERS := [
	# Wide, low fork with the crown carried out over one shoulder.
	[Vector4(0.05, 3.5, 0.04, 0.51), Vector4(0.48, 5.4, 0.1, 0.45),
		Vector4(1.12, 7.5, -0.33, 0.36), Vector4(1.17, 9.2, -0.8, 0.25), Vector4(2.0, 11.4, -1.1, 0.09)],
	# A taller, open crown with light between successive whorls.
	[Vector4(-0.16, 3.8, 0.01, 0.52), Vector4(-0.35, 6.2, 0.31, 0.47),
		Vector4(-0.24, 9.1, 0.46, 0.35), Vector4(0.28, 11.6, 0.9, 0.23), Vector4(0.1, 14.2, 0.33, 0.075)],
	# Old lightning break. A heavy bowed limb takes over as the leader.
	[Vector4(0.31, 3.45, 0.07, 0.55), Vector4(1.0, 5.1, 0.37, 0.44),
		Vector4(1.63, 6.5, 0.75, 0.32), Vector4(2.12, 8.4, 0.83, 0.21), Vector4(3.1, 9.7, 0.5, 0.08)],
]

var wood := ShaderMaterial.new()
var leaves := ShaderMaterial.new()
var timber := SurfaceTool.new()
var crown := SurfaceTool.new()
var rng := RandomNumberGenerator.new()
var distant := false
var skyline := false


func _init(arena: Node = null) -> void:
	wood.shader = preload("res://scripts/environment/bark.gdshader")
	wood.set_shader_parameter("bark", load("res://assets/environment/bark.png"))
	if arena:
		var size: int = arena.grid_half * 2 + 1
		var map := Image.create_from_data(size, size, false, Image.FORMAT_RF, arena.heights.to_byte_array())
		wood.set_shader_parameter("topography", ImageTexture.create_from_image(map))
		wood.set_shader_parameter("extent", arena.grid_half)
	leaves.shader = preload("res://scripts/environment/crown.gdshader")
	leaves.set_shader_parameter("leaves", load("res://assets/environment/spray.png"))
	Shaders.register_wind(leaves)


func tree(form: int, far := false, outer := false) -> ArrayMesh:
	distant = far
	skyline = outer
	timber.begin(Mesh.PRIMITIVE_TRIANGLES)
	crown.begin(Mesh.PRIMITIVE_TRIANGLES)
	rng.seed = 1250 + form * 141
	var bole := [Vector4(0, -0.86, 0, 0.92), Vector4(0, 0.0, 0, 0.81),
		Vector4(-0.04, 0.38, 0.01, 0.69), Vector4(-0.04, 0.95, 0.05, 0.63),
		Vector4(0.03, 1.8, 0.09, 0.585), Vector4(0, 2.5, 0.09, 0.54)]
	bole.append_array(LEADERS[form])
	_limb(bole, 9 if far else 32, 2.0, true)
	if not far:
		_buttresses(form)
	# Radiating scaffold branches split again before taking the leaves.
	var heads: Array[Vector3] = [_pos(bole.back())]
	for i in 8:
		var a := i * 2.399 + form * 0.76 + 2.76
		var dir := Vector3(cos(a), 0, sin(a))
		var side := dir.cross(Vector3.UP)
		var start := _pos(bole[6 + (i >> 1)]).lerp(_pos(bole[7 + (i >> 1)]), (i % 2) * 0.47)
		var reach := rng.randf_range(2.2, 3.8) * (0.75 if form == 1 else 1.0)
		var elbow := start + dir * (reach * 0.32) + Vector3.UP * rng.randf_range(0.7, 1.68)
		var wrist := elbow + dir * (reach * 0.53) + side * rng.randf_range(-0.64, 0.64) + Vector3.UP * 0.6
		var end := wrist + dir * (reach * 0.26) + Vector3.UP * rng.randf_range(0.39, 1.76)
		var fork := wrist - dir * 0.4 + side * rng.randf_range(1.14, 1.88) + Vector3.UP * 1.1
		var thick := 0.31 - i * 0.023
		_limb([_ring(start, thick * 1.3), _ring(elbow, thick * 0.84), _ring(wrist, thick * 0.53),
			_ring(end, 0.055)], 4 if far else 9)
		_limb([_ring(wrist.lerp(elbow, 0.28), thick * 0.57), _ring(fork.lerp(wrist, 0.33) - Vector3.UP * 0.43, 0.078),
			_ring(fork, 0.032)], 3 if far else 6)
		if not far and (i + form) % 3 == 1:
			_vine(wrist, dir, form)
		heads.append(end)
		heads.append(fork)
	for head in heads:
		_parasol(head, form)
	var mesh := _commit(timber, wood)
	_commit(crown, leaves, mesh)
	return mesh


static func _commit(st: SurfaceTool, material: Material, mesh: ArrayMesh = null) -> ArrayMesh:
	st.set_material(material)
	st.index()
	return st.commit(mesh)


static func _ring(at: Vector3, r: float) -> Vector4:
	return Vector4(at.x, at.y, at.z, r)


static func _pos(r: Vector4) -> Vector3:
	return Vector3(r.x, r.y, r.z)


static func root_angle(i: int, form: int) -> float:
	return TAU * i / BUTTRESSES + 0.14 * sin(i * 13.0 + form)


static func foot_at(a: float, form: int) -> Vector3:
	var dir := Vector3(cos(a), 0, sin(a))
	return dir * (1.55 + 0.52 * sin(a * 3 + form)) + dir.cross(Vector3.UP) * (0.32 * cos(a * 2))


func _buttresses(form: int) -> void:
	for i in BUTTRESSES:
		var a := root_angle(i, form)
		var d := Vector3(cos(a), 0, sin(a))
		var s := d.cross(Vector3.UP)
		var bend := 0.32 * cos(a * 2)
		var foot := foot_at(a, form)
		_limb([_ring(d * 0.32 + Vector3.UP * (2.04 + 0.71 * cos(i)), 0.15),
			_ring(d * 0.5 + Vector3.UP * 1.18 - s * bend * 0.39, 0.21),
			_ring(d * 0.72 + Vector3.UP * 0.55, 0.237),
			_ring(d * 0.97 + Vector3.UP * 0.16 + s * bend * 0.4, 0.175),
			_ring(foot.lerp(d, 0.33) + Vector3.UP * 0.068 + s * bend * 0.52, 0.119),
			_ring(foot, 0.068), _ring(foot * 1.16 - Vector3.UP * 0.24, 0.031)], 9, 1.0, false, true)
		if i % 2 == 0:
			_limb([_ring(d * 0.68 + Vector3.UP * 0.54, 0.123),
				_ring(d * 0.86 - s * 0.22 + Vector3.UP * 0.18, 0.107),
				_ring(d * 1.01 - s * 0.45 + Vector3.UP * 0.047, 0.079),
				_ring(d * 1.25 - s * 0.75 - Vector3.UP * 0.17, 0.025)], 6, 1.0, false, true)


# Parallel transport keeps the bark running along a limb, even at a bent
# elbow. Use a whole number of wraps so the seam has matching derivatives.
func _limb(rings: Array, sides: int, repeats := 1.0, trunk := false, root := false) -> void:
	var last: Array = []
	var offset := 0.0
	var ref := Vector3.RIGHT
	for j in rings.size():
		var p := _pos(rings[j])
		var radius: float = rings[j].w
		var prev := _pos(rings[maxi(0, j - 1)])
		var next := _pos(rings[mini(rings.size() - 1, j + 1)])
		var axis := prev.direction_to(next)
		if absf(ref.dot(axis)) > 0.98:
			ref = Vector3.FORWARD
		ref = ref.slide(axis).normalized()
		var side := ref.cross(axis)
		offset += prev.distance_to(p) * (0.51 if trunk else 0.82)
		var ring: Array = []
		for i in sides + 1:
			var u := float(i) / sides
			var a := u * TAU
			var rad := ref * cos(a) + side * sin(a)
			var tangent := -ref * sin(a) + side * cos(a)
			var phase := 7.0 * a + p.y * 0.59
			var ridge := 0.079 * cos(phase) + 0.046 * sin(3.0 * a - p.y)
			if trunk:
				ridge += 0.15 * cos(phase) * (1.0 - smoothstep(0.0, 1.39, p.y))
			var v := p + rad * radius * (1.0 + ridge)
			var n := (rad + tangent * 0.31 * sin(phase) + axis * 0.08).normalized()
			var shade := clampf(0.53 + smoothstep(-0.1, 1.12, v.y) * 0.38 + ridge, 0.28, 1.0)
			var moss := 0.95 - smoothstep(0.0, 2.3, v.y) * 0.82
			var conform := 1.0 - smoothstep(0.16, 0.68, p.y) if root else 0.0
			ring.append([v, n, Plane(tangent.slide(n).normalized(), -1), Vector2(u * repeats, offset), Color(shade, moss, conform)])
			if i > 0 and j > 0:
				for pt in [last[i-1], last[i], ring[i-1], ring[i-1], last[i], ring[i]]:
					timber.set_normal(pt[1])
					timber.set_tangent(pt[2])
					timber.set_uv(pt[3])
					timber.set_color(pt[4])
					timber.add_vertex(pt[0])
		last = ring


# Catenary and hanging roots at the older junctions, high enough to
# leave the capsule routes clear even on the smallest tree in the grove.
func _vine(start: Vector3, dir: Vector3, form: int) -> void:
	var length_m := minf(start.y - 4.64, 1.52 + form * 0.81)
	if length_m < 0.64:
		return
	var side := dir.cross(Vector3.UP)
	var line: Array = []
	for i in 9:
		var t := float(i) / 8
		var p := start + Vector3.DOWN * (t * length_m) + side * sin(6.1 * t) * 0.11 + dir * (t * 0.19)
		line.append(_ring(p, 0.041 - t * 0.033))
		if i % 2 == 0:
			continue
		var angle := dir.rotated(Vector3.UP, i * 1.9)
		var width := angle.cross(Vector3.UP) * (0.31 - t * 0.09)
		for uv: Vector2 in [Vector2.ZERO, Vector2.RIGHT, Vector2.DOWN, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN]:
			crown.set_uv(uv)
			crown.set_color(Color(0.66, 0.76, 0.48))
			crown.set_normal((Vector3.UP * 0.29 + angle).normalized())
			crown.add_vertex(p + width * (2 * uv.x - 1) + uv.y * (angle * 0.26 + Vector3.DOWN * 0.59))
	_limb(line, 4)
	var tail := _pos(line[6])
	_limb([_ring(start, 0.028), _ring(start + side * 0.28 + Vector3.DOWN * length_m * 0.45, 0.023), _ring(tail, 0.015)], 4)


func _parasol(head: Vector3, form: int) -> void:
	var phase := rng.randf() * TAU
	for i in 13:
		var dir := Vector3(cos(i * 2.4 + phase), 0, sin(i * 2.4 + phase))
		var reach := rng.randf_range(1.31, 2.73) * (0.94 if form == 1 else 1.11)
		var lift := rng.randf_range(1.35, 2.02) + i * 0.048
		var across := dir.cross(Vector3.UP).rotated(dir, rng.randf_range(-0.85, 0.85))
		var shade := rng.randf_range(0.57, 0.97) * (0.78 + 0.023 * i)
		var width := rng.randf_range(0.83, 1.35)
		# Heavy lower boughs fall over the twig. Shorter upright shoots
		# carry the light at the top of the crown.
		var drop := rng.randf_range(1.95, 2.68) - 0.062 * i
		reach *= 1.0 - 0.35 * smoothstep(7.0, 12.0, i)
		if skyline and i % 2 != 0:
			continue
		if skyline:
			width *= 1.16
		var segments := 2 if distant else 4
		for j in segments:
			for uv: Vector2 in [Vector2.ZERO, Vector2.RIGHT, Vector2.DOWN, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN]:
				var t: float = (j + uv.y) / segments
				var v := head + dir * reach * t + Vector3.UP * (t * lift - t * t * drop - 0.058)
				v.y -= 0.22 * absf(uv.x - 0.47) * t
				var side := across * (uv.x * 2 - 1) * width
				var normal := (dir * (0.35 + t * 0.7) + side * 0.42 + Vector3.UP * (1.27 - t * 0.5)).normalized()
				crown.set_normal(normal)
				crown.set_color(Color(0.72, 0.89, 0.91) * (shade * (0.64 + t * 0.54)))
				crown.set_uv(Vector2(uv.x, t))
				crown.add_vertex(v + side)


# Folded lamina with one swept edge and a sunken vein. Narrow sedges grow
# in a tuft while the bird's-nest ferns arch all the way to the ground.
func rosette(sedge: bool, bloom := false) -> ArrayMesh:
	var plant := SurfaceTool.new()
	plant.begin(Mesh.PRIMITIVE_TRIANGLES)
	rng.seed = 841 if sedge else (409 if bloom else 621)
	var count := 16 if sedge else 22
	var segments := 3 if sedge else 8
	for i in count:
		var t := float(i) / count
		var a := i * 2.399 + rng.randf_range(-0.21, 0.21)
		var d := Vector3(cos(a), 0, sin(a))
		var side := d.cross(Vector3.UP)
		var height := rng.randf_range(0.78, 1.15) * (1.25 - t * 0.58)
		var reach := rng.randf_range(0.66, 1.05) * (0.18 + t * 0.97)
		var width := rng.randf_range(0.034, 0.062) if sedge else rng.randf_range(0.095, 0.19)
		var roll := rng.randf_range(-0.94, 0.94)
		var age := clampf(t * 0.61 + rng.randf_range(0.1, 0.5), 0, 1)
		if sedge:
			reach *= 0.57
			height *= 0.88
		var origin := d * (t * 0.13) + Vector3.DOWN * 0.048
		var sag := t * height * (0.82 if sedge else 1.14)
		var last: Array = []
		for j in segments + 1:
			var u := float(j) / segments
			var center := origin + d * reach * u + side * roll * sin(u * PI) * 0.12 + Vector3.UP * (height * u - sag * u * u * u)
			var along := (d * reach + Vector3.UP * (height - sag * 3.0 * u * u)).normalized()
			var tangent := side.rotated(along, roll * u)
			var up := tangent.cross(along).normalized()
			var w := width * (0.026 + (1.0 - u * u if sedge else pow(maxf(0, sin(PI * pow(u, 1.48))), 0.65)))
			var ring: Array = []
			for k in range(-1, 2):
				var p := center + tangent * (w * k) + up * (w * absf(k) * (0.27 + 0.15 * sin(u * 14 + i)))
				var n := (up - tangent * k * 0.32 + Vector3.UP * 0.38).normalized()
				var shade := clampf((0.21 + u * 0.93) * (0.84 + k * 0.12), 0.1, 1.0)
				ring.append([p, n, Vector2(k * 0.5 + 0.5, u), Color(shade, age, t)])
				if k < 0 or j == 0:
					continue
				for v in [last[k], ring[k], last[k+1], ring[k], ring[k+1], last[k+1]]:
					plant.set_uv(v[2])
					plant.set_color(v[3])
					plant.set_normal(v[1])
					plant.set_tangent(Plane(tangent, 1))
					plant.add_vertex(v[0])
			last = ring
	if bloom:
		_bracts(plant)
	return _commit(plant, _blade_material())


# Two curved spikes of overlapping waxy bracts. The narrow leaves emerge
# in opposite pairs and turn from red to yellow at the folded tips.
func _bracts(plant: SurfaceTool) -> void:
	for spike in 2:
		var d := Vector3(0.81, 0, 0.57) * (1 - spike * 2)
		var side := d.cross(Vector3.UP)
		var tip := d * 0.28 + Vector3.UP * (1.66 - spike * 0.36)
		for i in 9:
			var mid := tip * (0.67 + i * 0.035)
			var dir := d * (1 - (i % 2) * 2)
			var l := 0.22 - i * 0.012
			var w := side * 0.044
			var lip := mid + dir * l * 0.58 + Vector3.UP * 0.072
			var crest := mid + dir * l + Vector3.UP * (0.16 + 0.007 * i)
			var fold := lip - Vector3.UP * 0.067
			plant.set_tangent(Plane(side, 1))
			for point: Vector3 in [mid, lip + w, fold, mid, fold, lip - w, fold, lip + w, crest, fold, crest, lip - w]:
				plant.set_normal((point - lip + Vector3.UP * 0.02).normalized())
				plant.set_uv(Vector2(0.45, point.y / 1.98))
				plant.set_color(Color(0.68 if point == fold else 1.0, 0.16 if point == crest else 0.92, i * 0.086, 0))
				plant.add_vertex(point)
		for j in 3:
			var n := d.rotated(Vector3.UP, j * TAU / 3)
			var m := d.rotated(Vector3.UP, (j + 1) * TAU / 3)
			plant.set_normal(n)
			plant.set_color(Color(0.67, 0.6, 0.36))
			var a := tip + n * 0.014
			var b := tip + m * 0.014
			for pt: Vector3 in [n * 0.019, m * 0.019, a, a, m * 0.019, b]:
				plant.set_uv(Vector2(0.47, 0.8 if pt.y > 0.5 else 0.0))
				plant.add_vertex(pt)


func _blade_material() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://scripts/environment/blade.gdshader")
	mat.set_shader_parameter("blade", load("res://assets/environment/blade.png"))
	Shaders.register_wind(mat)
	return mat


# The procedural forest retains its own grouped canopies and hanging vines.
# These two meshes replace its straight poles and rectangular foot braces.
func palm() -> ArrayMesh:
	timber.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := [Vector4(0, -0.83, 0, 0.93), Vector4(0, 0, 0, 0.83)]
	for i in 29:
		var t := float(i) / 28
		var r := 0.60 + pow(1.0 - t, 4.0) * 0.33 - t * 0.11
		var p := Vector3(sin(t * PI) * 0.13, t * 9.42 + 0.28, -0.33 * sin(t * PI))
		rings.append(_ring(p, r))
		rings.append(_ring(p + Vector3.UP * 0.055, r + 0.056))
	rings.append(Vector4(0, 10.0, 0, 0.93))
	rings.append(Vector4(0, 10.26, 0, 0.08))
	_limb(rings, 12, 1.0, true)
	return _commit(timber, wood)


static func _arch(t: float) -> Vector3:
	return Vector3(0.31 * sin(t * PI), t * (3.6 - t * 4.57), -4.38 * t)


# A rachis with paired, folded leaflets. It stays volumetric when the
# camera passes directly under the tree or sees it against the sky.
func frond() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	rng.seed = 8371
	for i in 32:
		var t := float(i) / 32
		var root := _arch(t)
		var ahead := _arch(t + 1.0 / 32.0)
		var span := Vector3.RIGHT * (0.046 - t * 0.028)
		st.set_color(Color(0.48 + t * 0.35, 0.82, 0.25))
		st.set_normal(Vector3.UP)
		st.set_tangent(Plane(Vector3.RIGHT, 1))
		for point: Vector3 in [root-span, ahead-span, root+span, root+span, ahead-span, ahead+span]:
			st.set_uv(Vector2(0.5, t))
			st.add_vertex(point)
		if i < 2:
			continue
		for s: float in [-1.0, 1.0]:
			var l := (0.27 + 0.51 * sin(PI * pow(t, 0.71))) * rng.randf_range(0.8, 1.14)
			var dir := Vector3(s * l, 0.09 - 0.14 * t, -0.24 - t * 0.3)
			var elbow := root + dir * 0.53
			var tip := root + dir + Vector3.DOWN * rng.randf_range(0.14, 0.57)
			var across := (ahead - root) * 0.59
			var age := rng.randf_range(0.1, 0.73)
			var n := Vector3(s * 0.41, 0.98, -t * 0.83).normalized()
			var pts := [root, elbow-across, elbow, elbow, elbow-across, tip,
				root, elbow, elbow+across, elbow, tip, elbow+across]
			if s < 0:
				pts.reverse()
			for v: Vector3 in pts:
				var midrib := v == elbow
				var weight := 0.89 if midrib else (0.52 if v == root else 0.78)
				st.set_normal(n)
				st.set_color(Color(weight, age, t))
				st.set_uv(Vector2(0.5 + (v - elbow).dot(across.normalized()) * 2.3, t))
				st.add_vertex(v + Vector3.UP * (0.038 if midrib else 0.0))
	return _commit(st, _blade_material())


# A wet undergrowth site keeps its location but opens flat at water level.
# The shallow cup has a notch, overlapping lobes and a paler torn rim.
func pads() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	rng.seed = 92468
	for i in 6:
		var size := rng.randf_range(0.135, 0.296)
		var angle := 2.4 * i
		var mid := Vector3(cos(angle) * 0.12 * i, 0.006 + 0.004 * i, sin(angle) * 0.088 * i)
		var leaf := Color("335431").lerp(Color("829139"), rng.randf()).srgb_to_linear()
		var last := Vector3.ZERO
		for j in 25:
			var a := j / 24.0 * (TAU - 0.31) + angle
			var p := mid + Vector3(cos(a), 0, sin(a) * 0.87) * size * rng.randf_range(0.94, 1.04)
			p.y += 0.015 + 0.009 * cos(a * 4.0) + 0.004 * (j % 2)
			if j > 0:
				for v: Vector3 in [mid, last, p]:
					st.set_normal((Vector3.UP + (mid - v) * 0.66).normalized())
					st.set_color(leaf * (0.51 if v == mid else (1.0 + 0.26 * (j % 2))))
					st.add_vertex(v)
			last = p
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.39
	return _commit(st, mat)
