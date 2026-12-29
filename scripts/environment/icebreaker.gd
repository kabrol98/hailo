extends RefCounted
## The Aurora, an icebreaker carried down the glacier and held at the lip of
## the icefall: her stern in the lake's ice, her bow out over the first stretch
## of the valley, listing. 56 m long (the wave map's ship is a third of that).
## A gangway on the port side leads up to a deck you can fight along. +z is
## the bow.

const FarLights = preload("res://scripts/environment/far_lights.gd")
const Masonry = preload("res://scripts/environment/masonry.gd")
const Shaders = preload("res://scripts/shaders.gd")

const LEN := 56.0
const BEAM := 13.0
## Height of the deck over the ice amidships.
const DECK := 5.6
const LIST := 0.075
const TRIM := -0.045

var arena: Node
var m: Masonry
var xf: Transform3D


## Half the beam at `z`, as a share of its widest, at the deck (h = 1) or the
## waterline (h = 0).
static func _breadth(z: float, h: float) -> float:
	var u := (z + LEN * 0.5) / LEN
	var fine := lerpf(0.5, 0.64, h)
	var f := 1.0 if u < fine else 1.0 - pow((u - fine) / (1.0 - fine), lerpf(1.7, 2.5, h))
	return maxf(f, 0.0) * lerpf(0.8, 1.0, smoothstep(0.0, 0.16, u))


## The deck's height along the ship: it sweeps up to the bow.
static func deck_y(z: float) -> float:
	return DECK + 2.3 * pow(clampf((z - 2.0) / (LEN * 0.5 - 2.0), 0.0, 1.0), 2.0) + 0.5 * pow(clampf((-z - 12.0) / 16.0, 0.0, 1.0), 2.0)


func build(a: Node, at: Vector3, yaw: float) -> void:
	arena = a
	if Shaders.use_hd:
		a.mats["planks"] = Shaders.hd_structure_material("weathered_planks", 0.42, Color(0.62, 0.6, 0.58), 0.5, 1.0, 0.0, 0.3, 1.0, a.cover_color)
	else:
		a.mats["planks"] = a.mats.wood
	xf = Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, LIST) * Basis(Vector3.RIGHT, TRIM), at)
	a._occupy(Vector2(at.x, at.z), Vector2(11, 30))
	_hull()
	m = Masonry.new(a, xf)
	_deck_gear()
	m.part()
	_superstructure()
	m.finish()
	_gangway(at, yaw)
	_ice()
	_lamps()
	# where things on deck stand, by its height there
	for p: Vector3 in [a.INTEL_SHIP, a.CACHE_SHIP]:
		var l: Vector3 = xf.affine_inverse() * p
		a._deck(Vector3(p.x, (xf * Vector3(l.x, deck_y(l.z), l.z)).y, p.z), Vector2(5, 5))


func _hull() -> void:
	# strakes: [height share, material of the band up to the next]
	var rows := [[-0.62, "hull"], [-0.2, "hull"], [0.05, "metal_dark"], [0.16, "hull"], [0.55, "hull"], [0.86, "white"], [0.94, "hull"], [1.17, ""]]
	var n := 44
	var solid := PackedVector3Array()
	var point := func(i: int, row: int, s: float) -> Vector3:
		var z := -LEN * 0.5 + LEN * i / n
		var h: float = rows[row][0]
		var hc := clampf(h, 0.0, 1.0)
		# the stem rakes back under the waterline
		var zz := z if z < 8.0 else 8.0 + (z - 8.0) * lerpf(0.68, 1.0, smoothstep(-0.6, 1.0, h))
		var w := BEAM * 0.5 * _breadth(z, hc) * (1.0 if h > 0.0 else lerpf(1.0, 0.25, -h / 0.62))
		w *= 1.0 - 0.07 * (1.0 - hc) + 0.03 * maxf(h - 1.0, 0.0)
		return xf * Vector3(s * w, deck_y(z) * h, zz)
	for row in rows.size() - 1:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.set_smooth_group(0)
		for s: float in [-1.0, 1.0]:
			for i in n:
				var z := -LEN * 0.5 + LEN * (i + 0.5) / n
				# the bulwark is open where the gangway lands
				if row >= 5 and s < 0.0 and absf(z + 2.0) < 2.2:
					continue
				var a: Vector3 = point.call(i, row, s)
				var b: Vector3 = point.call(i + 1, row, s)
				var c: Vector3 = point.call(i + 1, row + 1, s)
				var d: Vector3 = point.call(i, row + 1, s)
				for t: Array in ([[a, b, c], [a, c, d]] if s > 0.0 else [[a, c, b], [a, d, c]]):
					for v: Vector3 in t:
						st.add_vertex(v)
						solid.append(v)
		# the transom
		var p0: Vector3 = point.call(0, row, -1.0)
		var p1: Vector3 = point.call(0, row, 1.0)
		var p2: Vector3 = point.call(0, row + 1, 1.0)
		var p3: Vector3 = point.call(0, row + 1, -1.0)
		for v: Vector3 in [p0, p1, p2, p0, p2, p3]:
			st.add_vertex(v)
			solid.append(v)
		st.index()
		st.generate_normals()
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = arena.mats[rows[row][1]]
		if row >= 5:   # the bulwark is seen from both sides
			var back: Material = mi.material_override.duplicate()
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
			_inside(mi.mesh, back)
		arena.deco.add_child(mi)
	# the deck
	var boards := PackedVector3Array()
	var deck := SurfaceTool.new()
	deck.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in n:
		var z0 := -LEN * 0.5 + LEN * i / n
		var z1 := -LEN * 0.5 + LEN * (i + 1) / n
		var w0 := BEAM * 0.5 * _breadth(z0, 1.0)
		var w1 := BEAM * 0.5 * _breadth(z1, 1.0)
		var q := [xf * Vector3(-w0, deck_y(z0), z0), xf * Vector3(w0, deck_y(z0), z0), xf * Vector3(w1, deck_y(z1), z1), xf * Vector3(-w1, deck_y(z1), z1)]
		for v: Vector3 in [q[0], q[1], q[2], q[0], q[2], q[3]]:
			deck.add_vertex(v)
			boards.append(v)
	deck.index()
	deck.generate_normals()
	var dm := MeshInstance3D.new()
	dm.mesh = deck.commit()
	dm.material_override = arena.mats.planks
	arena.deco.add_child(dm)
	for part: Array in [[solid, &"metal"], [boards, &"wood"]]:
		var body := StaticBody3D.new()
		body.set_meta(&"surface", part[1])
		var cs := CollisionShape3D.new()
		var sh := ConcavePolygonShape3D.new()
		sh.backface_collision = true
		sh.set_faces(part[0])
		cs.shape = sh
		body.add_child(cs)
		arena.nav_region.add_child(body)


## The same surface facing in.
func _inside(mesh: ArrayMesh, mat: Material) -> void:
	var arr := mesh.surface_get_arrays(0)
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	idx.reverse()
	arr[Mesh.ARRAY_INDEX] = idx
	var nrm: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	for i in nrm.size():
		nrm[i] = -nrm[i]
	arr[Mesh.ARRAY_NORMAL] = nrm
	var flip := ArrayMesh.new()
	flip.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mi := MeshInstance3D.new()
	mi.mesh = flip
	mi.material_override = mat
	arena.deco.add_child(mi)


func _deck_gear() -> void:
	# two cargo hatches, coamings waist high, with their covers askew
	for z: float in [4.0, 11.5]:
		var y := deck_y(z)
		m.box("metal_dark", Vector3(0.6, y + 0.35, z), Vector3(5.2, 0.9, 4.6), Basis.IDENTITY, true, 0.05)
		m.box("blue", Vector3(0.6, y + 0.9, z + 0.2), Vector3(5.0, 0.2, 4.3), Basis(Vector3.UP, 0.05), false, 0.05)
		for i in 5:
			m.box("metal_dark", Vector3(0.6, y + 1.02, z - 1.7 + i * 0.95), Vector3(4.8, 0.06, 0.12), Basis(Vector3.UP, 0.05), false, 0.0)
	# the crane between them, its jib over the side
	var c := Vector3(-2.9, deck_y(8.0), 7.8)
	m.box("metal_dark", c + Vector3.UP * 0.4, Vector3(1.6, 0.9, 1.6), Basis.IDENTITY, true, 0.08)
	m.rod("orange", c, c + Vector3.UP * 4.0, 0.42, 10)
	m.box("orange", c + Vector3(0.2, 4.3, 0), Vector3(1.8, 1.5, 1.7), Basis.IDENTITY, false, 0.1)
	var tip := c + Vector3(-5.2, 9.4, 6.0)
	for o: Vector3 in [Vector3(0.35, 0.3, 0.0), Vector3(-0.3, 0.3, 0.3), Vector3(0.0, -0.4, 0.0)]:
		m.rod("orange", c + Vector3.UP * 4.4 + o, tip, 0.08)
	for k in 7:
		var t := (k + 1) / 8.0
		var q := (c + Vector3.UP * 4.4).lerp(tip, t)
		m.rod("orange", q + Vector3(0.35, 0.3, 0.0) * (1.0 - t), q + Vector3(0.0, -0.4, 0.0) * (1.0 - t), 0.035, 4)
	m.rod("metal_dark", tip, tip + Vector3(0, -6.5, 0), 0.025, 4)
	m.box("metal_dark", tip + Vector3(0, -6.7, 0), Vector3(0.35, 0.5, 0.35), Basis.IDENTITY, false, 0.05)
	# windlass, bollards and the anchor's chain on the forecastle
	var f := deck_y(19.0)
	m.box("metal_dark", Vector3(0, f + 0.5, 18.6), Vector3(3.0, 1.0, 1.3), Basis.IDENTITY, true, 0.1)
	for s: float in [-1.0, 1.0]:
		m.rod("orange", Vector3(s * 0.4, f + 0.9, 18.6), Vector3(s * 1.4, f + 0.9, 18.6), 0.5, 12)
		for z: float in [-9.0, -2.0 + s * 4.0, 15.5]:
			var w := BEAM * 0.5 * _breadth(z, 1.0) - 0.8
			for k: float in [-0.35, 0.35]:
				m.rod("metal_dark", Vector3(s * w, deck_y(z), z + k), Vector3(s * w, deck_y(z) + 0.65, z + k), 0.16, 8)
		# anchors in their hawse pipes
		var a := BEAM * 0.5 * _breadth(20.0, 0.8)
		m.box("metal_dark", Vector3(s * (a + 0.1), DECK + 0.4, 20.0), Vector3(0.3, 1.7, 0.4), Basis(Vector3.BACK, s * 0.3), false, 0.05)
		m.box("metal_dark", Vector3(s * (a + 0.1), DECK - 0.4, 20.0), Vector3(0.35, 0.4, 1.7), Basis(Vector3.BACK, s * 0.3), false, 0.05)
	m.rod("metal_dark", Vector3(0, deck_y(25.5), 25.5), Vector3(0, deck_y(25.5) + 5.0, 25.0), 0.07)
	# cargo that slid to the low side
	for p: Array in [[Vector3(4.4, 0, 0.0), 0.3, "crate"], [Vector3(4.7, 0, 15.0), 0.9, "crate"], [Vector3(-4.6, 0, 17.8), 0.2, "blue"]]:
		var q: Vector3 = p[0]
		m.box(p[2], q + Vector3.UP * (deck_y(q.z) + 0.6), Vector3(1.3, 1.2, 1.5), Basis(Vector3.UP, p[1]))


## A row of dark ports, every other one lit at night.
func _ports(from: Vector3, step: Vector3, n: int, size: Vector3) -> void:
	for i in n:
		m.box("metal_dark", from + step * i, size + Vector3(0.0, 0.16, 0.16) if size.x < 0.2 else size + Vector3(0.16, 0.16, 0.0), Basis.IDENTITY, false, 0.02)
		m.box("lit" if i % 3 != 1 else "window", from + step * i, size + (Vector3(0.06, 0, 0) if size.x < 0.2 else Vector3(0, 0, 0.06)), Basis.IDENTITY, false, 0.0)


func _superstructure() -> void:
	var y := DECK
	# accommodation: three decks, each stepping in and forward
	m.box("white", Vector3(0, y + 1.5, -15.2), Vector3(9.0, 3.2, 17.0), Basis.IDENTITY, true, 0.22)
	m.box("metal_dark", Vector3(0, y + 3.15, -15.0), Vector3(10.4, 0.18, 18.2), Basis.IDENTITY, false, 0.04)
	m.box("white", Vector3(0, y + 4.6, -14.0), Vector3(8.2, 2.8, 12.6), Basis.IDENTITY, true, 0.22)
	m.box("metal_dark", Vector3(0, y + 6.05, -13.6), Vector3(9.4, 0.16, 13.6), Basis.IDENTITY, false, 0.04)
	m.box("white", Vector3(0, y + 7.3, -11.6), Vector3(7.6, 2.5, 7.4), Basis.IDENTITY, true, 0.2)
	# the bridge, out over both sides on its wings, windows raked
	m.box("metal_dark", Vector3(0, y + 8.65, -9.6), Vector3(BEAM + 1.6, 0.3, 5.0), Basis.IDENTITY, true, 0.08)
	m.box("white", Vector3(0, y + 9.3, -9.8), Vector3(BEAM + 1.0, 1.1, 4.2), Basis.IDENTITY, true, 0.12)
	m.box("window", Vector3(0, y + 10.35, -9.75), Vector3(BEAM + 0.7, 1.2, 4.1), Basis(Vector3.RIGHT, 0.0), true, 0.0)
	m.box("lit", Vector3(0, y + 10.3, -7.72), Vector3(BEAM * 0.6, 0.8, 0.06), Basis.IDENTITY, false, 0.0)
	for i in 12:
		var x := -BEAM * 0.5 - 0.3 + i * (BEAM + 0.6) / 11.0
		m.box("white", Vector3(x, y + 10.35, -7.68), Vector3(0.14, 1.3, 0.12), Basis(Vector3.RIGHT, -0.12), false, 0.02)
		m.box("white", Vector3(x, y + 10.35, -11.82), Vector3(0.14, 1.3, 0.12), Basis.IDENTITY, false, 0.02)
	m.box("white", Vector3(0, y + 11.15, -9.6), Vector3(BEAM + 1.8, 0.4, 5.4), Basis.IDENTITY, true, 0.12)
	m.box("hull", Vector3(0, y + 9.35, -7.66), Vector3(BEAM + 1.05, 0.3, 0.08), Basis.IDENTITY, false, 0.02)
	for s: float in [-1.0, 1.0]:
		_ports(Vector3(s * 4.52, y + 1.9, -21.6), Vector3(0, 0, 2.5), 6, Vector3(0.06, 0.7, 0.7))
		_ports(Vector3(s * 4.12, y + 4.9, -18.8), Vector3(0, 0, 2.3), 5, Vector3(0.06, 0.7, 0.9))
		# ladders between the decks and rails round them
		m.rail(Vector2(s * 5.1, -24.0), Vector2(s * 5.1, -6.0), y + 3.24)
		m.rail(Vector2(s * 4.6, -20.3), Vector2(s * 4.6, -7.0), y + 6.13)
		for k in 7:
			m.box("metal_dark", Vector3(s * 5.5, y + 0.4 + k * 0.45, -19.0 + k * 0.42), Vector3(0.9, 0.05, 0.3), Basis.IDENTITY, false, 0.0)
		m.rod("orange", Vector3(s * 5.95, y + 1.0, -19.2), Vector3(s * 5.95, y + 4.2, -16.0), 0.035, 5)
		# a lifeboat in its davits
		m.box("orange", Vector3(s * 5.7, y + 5.0, -13.6), Vector3(1.9, 1.3, 5.2), Basis.IDENTITY, false, 0.5)
		m.box("white", Vector3(s * 5.7, y + 5.75, -13.6), Vector3(1.5, 0.5, 4.2), Basis.IDENTITY, false, 0.2)
		for z: float in [-15.6, -11.6]:
			m.rod("metal_dark", Vector3(s * 4.6, y + 3.2, z), Vector3(s * 5.7, y + 6.9, z), 0.1)
			m.rod("metal_dark", Vector3(s * 5.7, y + 6.9, z), Vector3(s * 5.7, y + 5.7, z), 0.03, 4)
	_ports(Vector3(-3.0, y + 1.9, -6.68), Vector3(1.5, 0, 0), 5, Vector3(0.7, 0.7, 0.06))
	_ports(Vector3(-2.6, y + 4.9, -7.68), Vector3(1.3, 0, 0), 5, Vector3(0.7, 0.7, 0.06))
	m.box("metal_dark", Vector3(3.4, y + 1.15, -6.66), Vector3(1.0, 2.1, 0.08), Basis.IDENTITY, false, 0.03)
	# funnel, raked, with the line's band
	for k in 5:
		m.box(["hull", "hull", "white", "hull", "metal_dark"][k], Vector3(0, y + 6.9 + k * 1.05, -18.0 - k * 0.16), Vector3(2.9 - k * 0.1, 1.06, 3.8 - k * 0.16), Basis.IDENTITY, k < 4, 0.3)
	for x: float in [-0.7, 0.7]:
		m.rod("metal_dark", Vector3(x, y + 11.2, -18.6), Vector3(x, y + 12.6, -18.9), 0.28, 8)
	# lattice mast, radar and aerials over the bridge
	var b := Vector3(0, y + 11.3, -10.4)
	for o: Vector3 in [Vector3(-0.9, 0, -0.8), Vector3(0.9, 0, -0.8), Vector3(0, 0, 1.0)]:
		m.rod("white", b + o, b + o * 0.2 + Vector3.UP * 7.4, 0.08)
	for k in 5:
		var f := 1.0 - 0.16 * k
		var h := Vector3.UP * (0.8 + k * 1.35)
		m.rod("white", b + Vector3(-0.9, 0, -0.8) * f + h, b + Vector3(0.9, 0, -0.8) * f + h, 0.04, 4)
		m.rod("white", b + Vector3(0.9, 0, -0.8) * f + h, b + Vector3(0, 0, 1.0) * f + h, 0.04, 4)
		m.rod("white", b + Vector3(0, 0, 1.0) * f + h, b + Vector3(-0.9, 0, -0.8) * f + h, 0.04, 4)
	m.box("white", b + Vector3(0, 4.6, 1.0), Vector3(3.2, 0.3, 0.35), Basis(Vector3.UP, 0.5), false, 0.05)
	m.rod("white", b + Vector3(-2.4, 6.2, 0), b + Vector3(2.4, 6.2, 0), 0.05, 5)
	m.rod("metal_dark", b + Vector3(0, 7.4, 0), b + Vector3(0, 10.4, 0), 0.04, 5)
	m.box("beacon", b + Vector3(0, 7.6, 0), Vector3(0.28, 0.28, 0.28), Basis.IDENTITY, false, 0.05)
	# her name, both bows and the stern
	var kit := preload("res://scripts/field_kit.gd").new()
	for s: float in [-1.0, 1.0]:
		var z := 14.0
		var w := BEAM * 0.5 * _breadth(z, 0.7)
		kit.frame = xf * Transform3D(Basis(Vector3.UP, s * (PI * 0.5 - 0.24)), Vector3(s * (w + 0.12), DECK * 0.86, z))
		kit._stencil(arena.deco, Vector3.ZERO, "AURORA", 1.3)
	kit.frame = Transform3D.IDENTITY


func _gangway(at: Vector3, yaw: float) -> void:
	var b := Basis(Vector3.UP, yaw)
	var edge := xf * Vector3(-BEAM * 0.5 + 0.1, deck_y(-2.0), -2.0)
	var run := 11.0
	var foot := edge - b * Vector3.RIGHT * run
	foot.y = arena.height_at(foot.x, foot.z) - 0.02
	arena._ramp(foot, b * Vector3.RIGHT, run, edge.y - foot.y, 3.4, arena.mats.planks)
	for s: float in [-1.0, 1.0]:
		var side := b * Vector3.BACK * s * 1.6
		arena._rod(foot + side + Vector3.UP, edge + side + Vector3.UP, 0.035, arena.mats.orange)
		for k in 7:
			var p := foot.lerp(edge, k / 6.0) + side
			arena._rod(p, p + Vector3.UP, 0.03, arena.mats.orange)
	var mid := (foot + edge) * 0.5
	arena._occupy(Vector2(mid.x, mid.z), Vector2(8, 4))


## Ice heaped along her sides where the lake closed on her.
func _ice() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 3307
	var xfs: Array = [[], [], []]
	for k in 120:
		var s := -1.0 if k % 2 == 0 else 1.0
		var z := r.randf_range(-LEN * 0.5 - 1.5, 22.0)
		if s < 0.0 and absf(z + 2.0) < 3.4:
			continue
		var p := xf * Vector3(s * (BEAM * 0.5 * _breadth(z, 0.1) + r.randf_range(-0.3, 2.2)), 0, z)
		p.y = arena.height_at(p.x, p.z) - 0.1
		var size := Vector3(r.randf_range(0.7, 1.9), r.randf_range(0.5, 1.9), r.randf_range(0.6, 1.5))
		xfs[k % 3].append(Transform3D(Basis.from_euler(Vector3(r.randf_range(-0.6, 0.6), r.randf() * TAU, r.randf_range(-0.6, 0.6))) * Basis.from_scale(size), p))
	# icicles off the rail
	for k in 60:
		var s := -1.0 if k % 2 == 0 else 1.0
		var z := r.randf_range(-24.0, 25.0)
		var p := xf * Vector3(s * (BEAM * 0.5 * _breadth(z, 1.0) + 0.02), deck_y(z) * 0.9, z)
		xfs[k % 3].append(Transform3D(Basis.from_euler(Vector3(PI, r.randf() * TAU, 0)) * Basis.from_scale(Vector3(0.12, r.randf_range(0.5, 2.2), 0.12)), p))
	for i in 3:
		arena._multimesh(arena.shards[i], arena.mats.glacier, xfs[i])


func _lamps() -> void:
	for p: Array in [[Vector3(0, DECK + 3.0, -5.8), 1.6, 12.0], [Vector3(-3.0, DECK + 3.4, 8.0), 1.2, 10.0], [Vector3(0, deck_y(22.0) + 2.4, 22.0), 1.4, 12.0]]:
		arena._light(xf * p[0], Color(1.0, 0.8, 0.55), p[1], p[2])
	# what shows of her from the glacier's foot: the bridge's windows, the
	# masthead and bow lights, and lamps up the bow
	var lit: Array = [[xf * Transform3D(Basis.IDENTITY, Vector3(0, DECK + 10.3, -7.6)), BEAM * 0.95, 0.9]]
	for s: float in [-1.0, 1.0]:
		for i in 6:
			lit.append([xf * Transform3D(Basis(Vector3.UP, PI / 2), Vector3(s * 4.62, DECK + 1.9, -21.6 + i * 2.5)), 0.9, 0.8])
	FarLights.panes(arena, lit, Color(1.5, 1.05, 0.55), 35.0)
	FarLights.glow(arena, xf * Vector3(0, DECK + 19.0, -10.4), Color(1.0, 0.12, 0.06), 4.0)
	FarLights.glow(arena, xf * Vector3(0, deck_y(25.5) + 4.8, 25.0), Color(1.0, 0.8, 0.5), 3.6)
	FarLights.glow(arena, xf * Vector3(2.0, DECK + 11.9, -7.4), Color(0.75, 0.9, 1.0), 4.0)
	for s: float in [-1.0, 1.0]:
		FarLights.wash(arena, xf * Vector3(s * 11.0, 0.8, 33.0), xf * Vector3(s * 2.0, 4.6, 18.0), Color(1.0, 0.86, 0.68), 5.0, 32.0, 36.0)
	# her searchlight still burns, down the icefall
	var sl := SpotLight3D.new()
	sl.light_color = Color(0.85, 0.95, 1.0)
	sl.light_energy = 6.0
	sl.set_meta("base_energy", 6.0)
	sl.spot_range = 90.0
	sl.spot_angle = 16.0
	sl.light_volumetric_fog_energy = 4.0
	sl.position = xf * Vector3(2.0, DECK + 11.9, -7.4)
	sl.add_to_group("flood")
	arena.deco.add_child(sl)
	sl.look_at(xf * Vector3(-14.0, -30.0, 64.0), Vector3.UP)
