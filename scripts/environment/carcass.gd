extends RefCounted
## The body of the Hulk round its rooms (scripts/campaign/zones/hulk.gd): the
## skin overhead, which sags between the ribs that carry it; the flank outside
## with the wound in it; and the plain it fell on. The skin and the flank stop
## shots and grenades. Their body hangs on the arena and not on the navmesh's
## region, so nothing is baked on top of them.

const Shaders = preload("res://scripts/shaders.gd")
const Cinders = preload("res://scripts/environment/cinders.gd")
## The ribs stand this far apart along the ship.
const BAY := 10.0
const CELL := 2.0
const CHUNK := 32
const X0 := -128
const X1 := 124
const Z0 := -206
const Z1 := 206

var arena: Node
var torn := FastNoiseLite.new()
var rng := RandomNumberGenerator.new()
var faces := PackedVector3Array()


static func flesh() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://scripts/environment/carcass.gdshader")
	m.set_shader_parameter("scutes", load("res://assets/environment/scutes.png"))
	m.set_shader_parameter("cuticle", load("res://assets/environment/cuticle.png"))
	m.set_shader_parameter("veins", Shaders.noise_tex(Color.BLACK, Color.WHITE, 0.03, 512, 4))
	return m


func build(a: Node) -> void:
	arena = a
	rng.seed = 4021
	torn.seed = 77
	torn.frequency = 0.16
	var torn_at := PackedVector3Array()
	for h in arena.holes:
		torn_at.append(Vector3(h[0], h[1], h[2]))
	torn_at.resize(6)
	arena.mats.flesh.set_shader_parameter("holes", torn_at)
	arena.mats.flesh.set_shader_parameter("wound", Vector4(arena.WOUND.x, arena.WOUND.y, arena.WOUND_R.x, arena.WOUND_R.y))
	arena.mats.flesh.set_shader_parameter("flank_x", arena.FLANK_X - 1.0)
	_skin()
	_ribs()
	_flank()
	_plain()
	var body := StaticBody3D.new()
	body.name = "Skin"
	body.set_meta(&"surface", &"deck")
	var cs := CollisionShape3D.new()
	var sh := ConcavePolygonShape3D.new()
	sh.backface_collision = true
	sh.set_faces(faces)
	cs.shape = sh
	body.add_child(cs)
	arena.add_child(body)


func _holed(x: float, z: float) -> bool:
	for h in arena.holes:
		if Vector2(x - h[0], z - h[1]).length() < float(h[2]) * (0.85 + 0.6 * torn.get_noise_2d(x, z)):
			return true
	return false


## The underside at (x, z): the lid, hanging down between the ribs.
func _under(x: float, z: float) -> float:
	var y: float = arena._lid(x, z)
	if y <= arena.SHUT or y >= arena.OPEN:
		return y
	var room: float = y - arena.height_at(x, z)
	return y - minf(absf(sin(z * PI / BAY)) * 1.3, maxf(room * 0.12, 0.0)) + torn.get_noise_2d(x * 0.7, z * 0.7) * 0.5


func _skin() -> void:
	for cz in range(Z0, Z1, CHUNK):
		for cx in range(X0, X1, CHUNK):
			_patch(cx, cz)


func _patch(cx: int, cz: int) -> void:
	var n := int(CHUNK / CELL)
	var pts := []
	var any := false
	for j in n + 1:
		for i in n + 1:
			var x := cx + i * CELL
			var z := cz + j * CELL
			var y := _under(x, z)
			any = any or (y > arena.SHUT and y < arena.OPEN)
			pts.append(Vector3(x, y, z))
	if not any:
		return
	var quads := []
	var torn_quads := []
	for j in n:
		for i in n:
			var k := j * (n + 1) + i
			var q := [pts[k], pts[k + 1], pts[k + n + 2], pts[k + n + 1]]
			var buried := true
			var bad := false
			for p: Vector3 in q:
				bad = bad or p.y <= arena.SHUT or p.y >= arena.OPEN
				buried = buried and p.y < arena.height_at(p.x, p.z) - 3.0
			if bad or buried:
				continue
			(torn_quads if _holed(q[0].x + CELL * 0.5, q[0].z + CELL * 0.5) else quads).append(q)
	_sheet(quads, arena.mats.flesh, torn_quads)


## Quads as one smooth surface, and as collision. `open` are drawn too, for the
## shader to tear (carcass.gdshader), but shots go through them.
func _sheet(quads: Array, mat: Material, open: Array = []) -> void:
	if quads.is_empty() and open.is_empty():
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for q: Array in quads:
		for k: int in [0, 1, 2, 0, 2, 3]:
			st.add_vertex(q[k])
			faces.append(q[k])
	for q: Array in open:
		for k: int in [0, 1, 2, 0, 2, 3]:
			st.add_vertex(q[k])
	st.index()
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	arena.deco.add_child(mi)


## Ribs from wall to wall under the skin, one plane every BAY metres.
func _ribs() -> void:
	for i in range(ceili(Z0 / BAY), floori(Z1 / BAY) + 1):
		var z := i * BAY
		var run: Array = []
		var x := float(X0)
		while x <= X1:
			var y: float = arena._lid(x, z)
			var g: float = arena.height_at(x, z)
			if y > arena.SHUT and y < arena.OPEN and y > g + 1.0:
				run.append([x, y, g])
			elif not run.is_empty():
				_rib(run, z)
				run = []
			x += 2.0
		if not run.is_empty():
			_rib(run, z)


func _rib(run: Array, z: float) -> void:
	if run.size() < 3:
		return
	var wide: float = run[-1][0] - run[0][0]
	var w := clampf(1.0 + wide * 0.018, 1.1, 2.6)
	# a leg down the wall at each end, but not across the wound
	var pts: Array = []
	if arena._outdoors(run[0][0] - 2.5, z):
		pts.append(Vector3(run[0][0] - 1.0, run[0][1] - 0.6, z))
	else:
		pts = _leg(run[0][0], 1.0, z, w)
	var last := -INF
	for k in run.size():
		var p := Vector3(run[k][0], run[k][1] - 0.35, z)
		if absf(p.y - pts[-1].y) > 2.5 or p.x - last >= 5.0:
			pts.append(p)
			last = p.x
	var leg := _leg(run[-1][0], -1.0, z, w)
	leg.reverse()
	pts.append_array(leg)
	for k in pts.size() - 1:
		if pts[k].distance_to(pts[k + 1]) > 0.3:
			arena._batch(arena.m_rib, arena.mats.brood, arena._beam_xf(pts[k], pts[k + 1], Vector3.BACK, w, w * 0.85), false)


## Points up the wall from the floor to where the skin meets it at `x`: `into`
## is the way the room lies. Two thirds of the rib is sunk in the wall.
func _leg(x: float, into: float, z: float, w: float) -> Array:
	var out: Array = []
	var g: float = arena.height_at(x - into, z)
	for k in 24:
		var at := x + into * (k * 0.5 - 1.0)
		var h: float = arena.height_at(at, z)
		if k > 3 and g - h < 0.35:
			break
		if out.is_empty() or out[0].y - h > 2.2:
			out.push_front(Vector3(at - into * w * 0.3, h, z))
		g = h
	out.push_front(out[0] + Vector3(into * 0.3, -2.5, 0))
	return out


# ---------------------------------------------------------------- outside

## How far out the flank stands at height `y`: a hull's belly, falling back
## towards its spine.
static func _side(y: float) -> float:
	return -118.0 + (pow((y - 50.0) / 42.0, 2.0) * 24.0 if y > 50.0 else pow((50.0 - y) / 22.0, 2.0) * 4.0)


func _in_wound(z: float, y: float) -> bool:
	var k := Vector2((z - arena.WOUND.x) / arena.WOUND_R.x, (y - arena.WOUND.y) / arena.WOUND_R.y).length()
	return k < 1.0 + 0.24 * torn.get_noise_2d(z * 1.3, y * 1.3)


func _flank() -> void:
	var quads := []
	var torn_quads := []
	var far_quads := []
	for j in range(12, 58):
		for i in range(-100, 162):
			var y := j * 2.0
			var z := i * 1.5
			# over the west uplink it starts higher, and past the plain nobody
			# can shoot it
			if j < 16 and (i >= 40 or (z > 6.0 and z < 54.0)):
				continue
			var q := []
			for c: Vector2 in [Vector2(0, 0), Vector2(1.5, 0), Vector2(1.5, 2), Vector2(0, 2)]:
				var b := torn.get_noise_2d((z + c.x) * 0.3, (y + c.y) * 0.3)
				q.append(Vector3(_side(y + c.y) + b * 0.8, y + c.y, z + c.x))
			(far_quads if i < 40 else torn_quads if _in_wound(z + 0.75, y + 1.0) else quads).append(q)
	_sheet(quads, arena.mats.flesh, torn_quads)
	_sheet([], arena.mats.flesh, far_quads)
	# flesh from the wound's rim back to the hall's skin, so no sky shows between
	var lining := []
	for k in 28:
		var q := []
		for c: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
			var a := PI * (k + c.x) / 28.0
			var y: float = arena.WOUND.y + sin(a) * arena.WOUND_R.y * 1.4
			var out := Vector3(_side(y) + 0.3, y, arena.WOUND.x + cos(a) * arena.WOUND_R.x * 1.4)
			var z: float = arena.WOUND.x + cos(a) * 17.0
			q.append(out.lerp(Vector3(-109.0, arena._lid(-109.0, z) + 0.4, z), c.y))
		lining.append(q)
	_sheet(lining, arena.mats.flesh)
	# frames up the outside, broken off where the wound is
	for i in range(-14, 25):
		var z := i * BAY
		var y := 33.0
		while y < 108.0:
			if not _in_wound(z, y + 2.0):
				arena._batch(arena.m_rib, arena.mats.brood, arena._beam_xf(Vector3(_side(y) - 0.4, y, z), Vector3(_side(y + 4.0) - 0.4, y + 4.0, z), Vector3.BACK, 2.6, 2.4), false)
			y += 4.0
	# the lips of the wound, bent out by whatever made it
	for k in 34:
		var a := TAU * k / 34.0
		var z: float = arena.WOUND.x + cos(a) * arena.WOUND_R.x * 1.04
		var y: float = arena.WOUND.y + sin(a) * arena.WOUND_R.y * 1.04
		if y < 38.5:
			continue
		var root := Vector3(_side(y) + 0.5, y, z)
		var tip := root + Vector3(-rng.randf_range(1.5, 5.0), sin(a) * rng.randf_range(-1.5, 3.0) - 0.6, cos(a) * rng.randf_range(-1.0, 2.5))
		var along := Vector3(0, cos(a), -sin(a))
		arena._batch(arena.m_box, arena.mats.flesh, arena._beam_xf(root, tip, along, rng.randf_range(1.6, 3.4), 0.18), false)


func _plain() -> void:
	# ribs torn out of the flank stand in the gap of the bank, too close to
	# pass and wide enough to see the plain through
	var c: Array = arena.OUTSIDE
	for k in 27:
		var a := PI + lerpf(-0.62, 0.62, k / 26.0)
		var foot := Vector3(c[0] + cos(a) * (c[2] + 0.4), 0, c[1] + sin(a) * (c[3] + 0.4))
		foot.y = arena.height_at(foot.x, foot.z) - 0.8
		var tall := 4.0 + 4.0 * absf(sin(k * 1.9)) + (3.0 if k % 5 == 2 else 0.0)
		var mid := foot + Vector3(cos(a) * 0.5, tall * 0.55, sin(a) * 0.5)
		var tip := mid + Vector3(-cos(a) * tall * 0.24, tall * 0.5, -sin(a) * tall * 0.24)
		var root: Node3D = arena._solid_beam(foot, mid, Vector3(-sin(a), 0, cos(a)), 0.62, 0.7, arena.mats.hull)
		root.get_child(1).visible = false
		arena._batch(arena.m_rib, arena.mats.brood, arena._beam_xf(foot, mid, Vector3(-sin(a), 0, cos(a)), 0.95, 1.0))
		arena._batch(arena.m_quill, arena.mats.brood, arena._beam_xf(mid - (tip - mid) * 0.1, tip, Vector3(-sin(a), 0, cos(a)), 0.42, 0.42))
	# past the height field's edge
	var far := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(1500, 1900)
	far.mesh = pm
	var dirt := StandardMaterial3D.new()
	dirt.albedo_color = Color(0.055, 0.036, 0.03)
	dirt.roughness = 1.0
	far.material_override = dirt
	far.position = Vector3(-985, arena.PLAIN_Y - 1.5, 0)
	far.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	arena.deco.add_child(far)
	# and north of it, up to the ship
	var north := MeshInstance3D.new()
	var nm := PlaneMesh.new()
	nm.size = Vector2(114, 900)
	north.mesh = nm
	north.material_override = dirt
	north.position = Vector3(-183, arena.PLAIN_Y - 1.5, -389)
	north.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	arena.deco.add_child(north)
	# what the ship shed on the way down
	for k in 46:
		var a := PI + rng.randf_range(-1.25, 1.25)
		var d := rng.randf_range(80.0, 520.0)
		var p := Vector3(c[0] + cos(a) * d, arena.PLAIN_Y - 3.0, c[1] + sin(a) * d)
		var tall := rng.randf_range(5.0, 16.0) * (1.0 + d / 260.0)
		var lean := Vector3(rng.randf_range(-0.7, 0.7), 1.0, rng.randf_range(-0.7, 0.7)).normalized()
		arena._batch(arena.m_quill if k % 3 else arena.m_box, arena.mats.hull, arena._beam_xf(p, p + lean * tall, Vector3.RIGHT, rng.randf_range(1.5, 4.0), rng.randf_range(0.6, 2.0)), false)
	# fires, near and far, and the smoke off them
	var had: int = arena.deco.get_child_count()
	var fires := [[Vector3(-198, 0, 150), 4.0], [Vector3(-206, 0, 178), 6.0], [Vector3(-222, 0, 140), 7.0], [Vector3(-226, 0, 196), 7.0], [Vector3(-192, 0, 186), 3.0]]
	for f in fires:
		f[0].y = arena.height_at(f[0].x, f[0].z)
	Cinders.new().scatter(arena, fires)
	for i in range(had, arena.deco.get_child_count()):
		(arena.deco.get_child(i) as GeometryInstance3D).visibility_range_end = 200.0
	for s in [[Vector3(-214, 28, 168), 7.0], [Vector3(-300, 28, 90), 16.0], [Vector3(-330, 28, 250), 18.0], [Vector3(-480, 28, 170), 30.0]]:
		_smoke(s[0], s[1])
	for f in [[Vector3(-206, 33, 176), 40.0], [Vector3(-222, 33, 142), 40.0]]:
		arena._glow_light(f[0], Color(1.0, 0.42, 0.14), 3.0, f[1])


func _smoke(at: Vector3, size: float) -> void:
	var p := CPUParticles3D.new()
	p.amount = 22
	p.lifetime = 16.0
	p.preprocess = 16.0
	Shaders.smoke_cards(p, size)
	p.direction = Vector3.UP
	p.spread = 7.0
	p.initial_velocity_min = size * 0.3
	p.initial_velocity_max = size * 0.42
	p.gravity = Vector3(size * 0.012, 0, size * 0.02)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.8
	p.color = Color(0.1, 0.075, 0.07)
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_range_end = 700.0
	p.position = at
	arena.deco.add_child(p)
