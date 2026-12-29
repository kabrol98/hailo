extends RefCounted
## Render-only layers for both Jungle layouts. Keep the level RNG for the
## original site plan. All additional variation comes from the site itself.
const Drift = preload("res://scripts/environment/drift.gd")
const Grove = preload("res://scripts/environment/grove.gd")
const Sedge = preload("res://scripts/environment/sedge.gd")
const Shaders = preload("res://scripts/shaders.gd")
const PIXELS_PER_M := Drift.PIXELS_PER_M
const WATER_Y := -0.34
## Where the water stands, for a layout with it at another height.
var water_y := WATER_Y
var soil: ShaderMaterial
## What the ground's shader is finished with.
var finish: ShaderInclude = preload("res://scripts/environment/floodplain.gdshaderinc")
var trees := [[], [], []]
var border := [[], [], []]
## Border trees far enough back to cast no shadow that shows.
var backdrop := [[], [], []]
var stones: Array = []
var tufts: Array = []
var thickets: Array = []
var ferns: Array = []
var chips: Array = []
var palms: Array = []
var fronds: Array = []
var flowering: Array = []
var flowers: Array = []
var pads: Array = []


func terrain() -> ShaderMaterial:
	soil = Shaders.terrain_material({}, finish)
	if Shaders.use_hd:
		soil.set_shader_parameter("grass_tint", Color(0.64, 0.86, 0.67))
	soil.set_shader_parameter("silt", load("res://assets/environment/silt.png"))
	return soil


func contacts(arena: Node, trails: Array) -> void:
	# Paint after placement. The mask is visual only and never enters the
	# height field, path weights, AI cover cells or narrow-phase collision.
	var width := int(arena.grid_half) * 2
	# The outer forest outlasts the sun shadow distance. Lay in the
	# broad contacts at one pixel per metre before adding fine roots.
	var site := Image.create(width, width, false, Image.FORMAT_RG8)
	for stand: Array in border + backdrop:
		for xf: Transform3D in stand:
			var p := Vector2(xf.origin.x, xf.origin.z)
			var spread := xf.basis.x.length()
			Drift.stamp(site, p, 3.28 * spread, 0.98, 0, 1)
			var toe := xf * Vector3(1.52, 0.0, -1.13)
			Drift.stamp(site, Vector2(toe.x, toe.z), 2.35 * spread, 0.72, 0, 1)
	site.resize(width * PIXELS_PER_M, width * PIXELS_PER_M, Image.INTERPOLATE_BILINEAR)
	for pos: Vector2 in arena.tree_spots:
		Drift.stamp(site, pos, 2.24)
	for form in Grove.FORMS:
		for i in Grove.BUTTRESSES:
			var toe := Grove.foot_at(Grove.root_angle(i, form), form)
			for xf: Transform3D in trees[form]:
				var tip := xf * toe
				var joint := xf * (toe * 0.74)
				Drift.stamp(site, Vector2(joint.x, joint.z), 0.61, 0.83)
				Drift.stamp(site, Vector2(tip.x, tip.z), 0.43, 0.66)
	for rock: Vector3 in stones:
		Drift.stamp(site, Vector2(rock.x, rock.y), rock.z * 1.42)
	for i in 35:
		var x := i * 0.48 - 8.16
		if absf(x) > 1.55:
			Drift.stamp(site, Vector2(x, 4.29), 1.1)
		Drift.stamp(site, Vector2(x, -8.29), 1.0)
	for segment: Array in trails:
		_track(site, segment[0], segment[1])
	soil.set_shader_parameter("site_mask", ImageTexture.create_from_image(site))
	soil.set_shader_parameter("site_width", float(width))


func fig(pos: Vector3, r: float, scale_f: float, yaw: float) -> void:
	var f := posmod(floori(pos.x * 5.0 + pos.z * 7.0), Grove.FORMS)
	var width := r / Grove.RADIUS
	var xf := Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(width, scale_f, width)), pos)
	trees[f].append(xf)
	# Small bird's-nest ferns lodge in the branch axils, above the firing line.
	for i in 1 + f:
		var a := i * 2.4 + pos.x
		var p := Vector3(cos(a) * 0.47, 2.8 + 0.45 * i, sin(a) * 0.47)
		var tilt := Basis(Vector3.UP, -a) * Basis(Vector3.FORWARD, 0.83)
		ferns.append(xf * Transform3D(tilt.scaled(Vector3.ONE * (0.43 + 0.06 * i)), p))


func palm(pos: Vector3, lean: Vector3, h: float, r: float) -> void:
	var up := Vector3(-lean.z, 1, lean.x).normalized()
	var scale := Vector3(r / Grove.RADIUS, h / 10, r / Grove.RADIUS)
	var basis := Basis(Quaternion(Vector3.UP, up)) * Basis.from_scale(scale)
	palms.append(Transform3D(basis, pos))


func skyline(xf: Transform3D) -> void:
	var f := posmod(floori(xf.origin.x * 3 + xf.origin.z * 7), Grove.FORMS)
	border[f].append(xf)


func border_fig(pos: Vector3, h: float, r: float) -> void:
	var scale_m := Vector3(r / Grove.RADIUS, h / 13.0, r / Grove.RADIUS)
	skyline(Transform3D(Basis(Vector3.UP, pos.x + pos.z).scaled(scale_m), pos))


func plant(arena: Node, trails: Array) -> void:
	_debris(arena, trails)
	var grove := Grove.new(arena)
	if not thickets.is_empty():
		arena._multimesh(grove.thicket(), null, thickets, [], true, 2 if arena.use_kit else 1)
	if not palms.is_empty():
		arena._multimesh(grove.palm(), null, palms)
		arena._multimesh(grove.frond(), null, fronds)
	if not pads.is_empty():
		arena._multimesh(grove.pads(), null, pads, [], false, 2)
	if not ferns.is_empty():
		arena._multimesh(grove.rosette(false), null, ferns, [], false, 2)
	if not flowering.is_empty() or not flowers.is_empty():
		var bloom := grove.rosette(false, true)
		if not flowering.is_empty():
			arena._multimesh(bloom, null, flowering, [], false, 2)
		if not flowers.is_empty():
			arena._multimesh(bloom, null, flowers, [], false, 2)
			arena.density_mms.append_array(arena.last_mms)
	if not tufts.is_empty():
		arena._multimesh(grove.rosette(true), null, tufts, [], false, 2)
		arena.density_mms.append_array(arena.last_mms)
	for f in Grove.FORMS:
		if not border[f].is_empty():
			arena._multimesh(grove.tree(f, true, true), null, border[f], [], true)
		if not backdrop[f].is_empty():
			arena._multimesh(grove.tree(f, true, true), null, backdrop[f], [], false)
		if not trees[f].is_empty():
			var proxy := grove.tree(f, true) if arena.chunk_size > 0 else null
			arena._multimesh(grove.tree(f), null, trees[f], [], true, 1, proxy)


# Replace only the renderer's batch. The site's position, yaw, scale, cover
# classification and the following random draws all remain the originals.
func collect(model: String, xf: Transform3D, category: String) -> bool:
	if xf.origin.y < water_y - 0.09 and category in ["plant", "bush", "flower"]:
		xf.origin.y = water_y
		pads.append(xf.scaled_local(Vector3.ONE * 0.72))
		return true
	match model:
		"Grass_Common_Tall", "Grass_Wispy_Tall":
			tufts.append(xf)
		"Bush_Common":
			thickets.append(xf)
		"Bush_Common_Flowers":
			flowering.append(xf)
		"Flower_3_Group", "Flower_4_Group":
			flowers.append(xf.scaled_local(Vector3.ONE * 0.91))
		"Plant_1_Big", "Fern_1", "Plant_7_Big":
			if model == "Plant_7_Big":
				xf = xf.scaled_local(Vector3(0.64, 0.72, 0.64))
			ferns.append(xf)
		_:
			if model.begins_with("CommonTree_") or model.begins_with("TwistedTree_"):
				var scale_f := 0.47 if model.begins_with("CommonTree_") else 1.13
				skyline(xf.scaled_local(Vector3.ONE * scale_f))
			elif model.begins_with("Pebble_Round_"):
				var p := xf.origin
				var sc := 0.77 + 0.41 * sin(p.x * 7.0 - p.z * 4.0)
				chips.append(xf.scaled_local(Vector3.ONE * sc))
			else:
				return false
	return true


func _debris(arena: Node, trails: Array) -> void:
	var litter: Array = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 103398
	# The original pebble sites include their own yaw and scaling.
	for i in chips.size():
		var xf: Transform3D = chips[i]
		chips[i] = Drift.seat(arena, Vector2(xf.origin.x, xf.origin.z), xf.basis.get_euler().y, xf.basis.get_scale().x)
	for segment: Array in trails:
		var a: Vector2 = segment[0]
		var b: Vector2 = segment[1]
		var side := a.direction_to(b).orthogonal()
		var length_m := a.distance_to(b)
		for i in ceili(length_m * 1.8):
			var distance_m := rng.randf_range(1.01, 2.37) * (-1.0 if i % 2 else 1.0)
			var p := a.lerp(b, rng.randf()) + side * distance_m
			if not arena._is_free(p, 0.23) or arena._mask_at(arena.wet_mask, p.x, p.y) > 0.5:
				continue
			var size := rng.randf_range(0.56, 1.28)
			var xf := Drift.seat(arena, p, rng.randf() * TAU, size)
			if rng.randf() < 0.19:
				chips.append(xf)
			else:
				litter.append(xf)
	for t: Vector2 in arena.tree_spots:
		for i in 4:
			var p := t + Vector2.from_angle(i * 2.4 + rng.randf()) * rng.randf_range(0.84, 1.85)
			litter.append(Drift.seat(arena, p, rng.randf() * TAU, rng.randf_range(0.7, 1.32)))
	_shoals(arena, rng)
	if not litter.is_empty():
		arena._multimesh(Drift.litter(), null, litter, [], false, 2)
	if not chips.is_empty():
		arena._multimesh(Drift.shingle(731, Color("554d47"), Color("928578")), null, chips, [], false, 2)


# Trace the actual waterline. In the campaign the creek meanders across
# a broad valley, so a fixed offset from the centre misses the shallows.
func _shoals(arena: Node, rng: RandomNumberGenerator) -> void:
	var fringe := []
	var tints := []
	var bank := RandomNumberGenerator.new()
	bank.seed = 77561
	for i in arena.creek_pts.size() - 1:
		var a: Vector2 = arena.creek_pts[i]
		var b: Vector2 = arena.creek_pts[i + 1]
		for x in range(int(a.x), int(b.x)):
			if abs(x) >= arena.half:
				continue
			var z := roundi(lerpf(a.y, b.y, inverse_lerp(a.x, b.x, x)))
			for side: int in [-1, 1]:
				var shore := _waterline(arena, x, z, side)
				if is_finite(shore):
					var p := Vector2(x, shore)
					_bank_group(arena, rng, p, side)
					# Patches of short growth hold fine gravel at the low water mark.
					var density := 0.39 * sin(x * 0.73 + side) + 0.37 * cos(x * 0.295 + side * 4.0)
					for j in maxi(0, roundi(3.5 + density * 6.4)):
						var q := p + Vector2(bank.randf_range(-0.51, 0.51), bank.randf_range(-0.21, 0.28))
						var size := bank.randf_range(0.21, 0.61)
						var xf := Drift.seat(arena, q, bank.randf() * TAU, size)
						if j % 2 == 0:
							chips.append(xf)
						if xf.origin.y >= water_y - 0.08:
							fringe.append(xf.translated_local(Vector3.UP * 0.249))
							tints.append(Color("455729").lerp(Color("899342"), bank.randf()))
	if not fringe.is_empty():
		arena._multimesh(Sedge.new().tuft(false), arena.mats.sedge, fringe, tints, false, 2)
		arena.density_mms.append_array(arena.last_mms)


func _waterline(arena: Node, x: int, z: int, side: int) -> float:
	var h: float = arena.height_at(x, z)
	if h >= water_y:
		return INF
	for i in 9:
		var next: float = arena.height_at(x, z + side)
		if next > water_y:
			return z + side * inverse_lerp(h, next, water_y)
		z += side
		h = next
	return INF


func _bank_group(arena: Node, rng: RandomNumberGenerator, p: Vector2, side: int) -> void:
	var group := sin(p.x * 0.72 + side * 4.0) + rng.randf_range(-0.68, 0.7)
	for i in (3 if group > 0.28 else 1):
		var q := p + Vector2(rng.randf_range(-0.46, 0.46), rng.randf_range(-0.3, 0.28))
		var size := rng.randf_range(0.86, 2.24) + group * 0.39
		chips.append(Drift.seat(arena, q, rng.randf() * TAU, size))
	if group < -0.18:
		var root := Vector3(p.x, water_y - 0.063, p.y)
		var sc := rng.randf_range(0.34, 0.84)
		tufts.append(Transform3D(Basis(Vector3.UP, p.x).scaled(Vector3.ONE * sc), root))


func _track(site: Image, a: Vector2, b: Vector2) -> void:
	var dist := a.distance_to(b)
	var along := a.direction_to(b)
	var side := along.orthogonal()
	var offset := (site.get_width() - 1) * 0.5
	var count := ceili(dist * PIXELS_PER_M * 1.6)
	for i in count:
		var t := float(i) / count
		var u := dist * t
		var mid := a.lerp(b, t) + side * (0.24 * sin(u * 0.43) + 0.18 * sin(u * 0.81))
		var fade := smoothstep(0.0, 4.0, minf(u, dist-u))
		for s: float in [-1.0, 1.0]:
			var p := mid + side * s * (0.73 + 0.065 * sin(u * 1.65))
			var center := p * PIXELS_PER_M + Vector2.ONE * offset
			var w := fade * (0.82 + 0.18 * sin(u * 1.6 + s))
			for y in range(ceili(center.y) - 2, ceili(center.y) + 2):
				for x in range(ceili(center.x) - 2, ceili(center.x) + 2):
					var v := w * (1.0 - smoothstep(0, 2.0, Vector2(x, y).distance_to(center)))
					if v > 0:
						var pixel := site.get_pixel(x, y)
						if pixel.g < v:
							pixel.g = v
							site.set_pixel(x, y, pixel)


# A continuous sheet at the existing water height. Match the exact terrain
# triangles so depth at the shoreline interpolates without a screen read.
func creek(arena: Node, points: Array) -> void:
	var min_z := INF
	var max_z := -INF
	for p: Vector2 in points:
		min_z = minf(min_z, p.y)
		max_z = maxf(max_z, p.y)
	var half: int = arena.grid_half
	var w := half * 2 + 1
	var verts := PackedVector3Array()
	var colors := PackedColorArray()
	var idx := PackedInt32Array()
	var bottom := ceili(max_z) + 6
	for z in range(floori(min_z) - 6, bottom + 1):
		for x in range(-half, half + 1):
			var i := verts.size()
			verts.append(Vector3(x, water_y, z))
			var h: float = arena.heights[(z + half) * w + x + half]
			colors.append(Color(clampf(0.5 + (water_y - h) * 0.5, 0, 1), 0, 0))
			if x > -half and i > w:
				var deep := maxf(colors[i].r, colors[i - 1].r)
				if maxf(deep, maxf(colors[i - w].r, colors[i - w - 1].r)) > 0.5:
					idx.append_array(PackedInt32Array([i-w-1, i-w, i-1, i-w, i, i-1]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://scripts/environment/ford.gdshader")
	mat.set_shader_parameter("current", arena.mats.water.get_shader_parameter("n1"))
	arena._deco_mesh(mesh, mat, Vector3.ZERO, Vector3.ONE, Vector3.ZERO, null, false)
