extends RefCounted
## Repairs follow actual open streets. Small aggregate and fracture detail
## live in tiled reliefs, broad repairs and scorch marks in a level mask.
const Drift = preload("res://scripts/environment/drift.gd")
const Shaders = preload("res://scripts/shaders.gd")

var ground: ShaderMaterial
var field: Image
var rng := RandomNumberGenerator.new()


func asphalt(arena: Node, cfg: Dictionary) -> Material:
	var size: int = arena.grid_half * 2 * Drift.PIXELS_PER_M
	field = Image.create(size, size, false, Image.FORMAT_RGBA8)
	var roads: Array = arena.open_segments()
	for seg: Array in roads:
		var a: Vector2 = seg[0]
		var b: Vector2 = seg[1]
		var corner: Vector2 = a.min(b) - Vector2.ONE * arena.ROAD
		var end: Vector2 = a.max(b) + Vector2.ONE * arena.ROAD
		_rect(corner, end, Color(0,0,1,0))
	# Use local coordinates so a junction cannot acquire new patches
	# because another district was built in a different order.
	for seg: Array in roads:
		var a: Vector2 = seg[0]
		var b: Vector2 = seg[1]
		rng.seed = 40607 + roundi(a.x) * 701 + roundi(a.y) * 169 + int(a.y == b.y)
		var line := a.direction_to(b)
		var side := line.orthogonal()
		for i in rng.randi_range(2, 5):
			var p := a + line * rng.randf_range(8.1, 35.6) + side * rng.randf_range(-3.4, 3.4)
			var wide := side * rng.randf_range(0.421, 1.366)
			var reach := line * rng.randf_range(0.46, 2.92)
			_rect(p - wide - reach, p + wide + reach, Color(0,1,1,0))
	ground = Shaders.terrain_material(cfg, preload("res://scripts/environment/asphalt.gdshaderinc"))
	ground.set_shader_parameter("block", arena.RC * 2.0)
	ground.set_shader_parameter("gutter", arena.ROAD)
	ground.set_shader_parameter("binder", load("res://assets/environment/binder.png"))
	ground.set_shader_parameter("cracks", load("res://assets/environment/spall.png"))
	return ground


func _rect(a: Vector2, b: Vector2, color: Color) -> void:
	var mid := Vector2.ONE * field.get_width() * 0.5
	var lo := Vector2i((a.min(b) * Drift.PIXELS_PER_M + mid).round())
	var hi := Vector2i((a.max(b) * Drift.PIXELS_PER_M + mid).round())
	field.fill_rect(Rect2i(lo, hi - lo),color)


func scorch(pos: Vector3, radius: float) -> void:
	Drift.stamp(field, Vector2(pos.x, pos.z), radius)


func vehicle(xf: Transform3D, burnt: bool) -> void:
	for offset: float in [-1.37, 0.0, 1.37]:
		var p := xf * Vector3(0, 0, offset)
		Drift.stamp(field, Vector2(p.x, p.z), 2.31 if burnt else 1.7, 1.0 if burnt else 0.81)


func finish() -> void:
	ground.set_shader_parameter("road_mask", ImageTexture.create_from_image(field))
	ground.set_shader_parameter("city_width", float(field.get_width()) / Drift.PIXELS_PER_M)
	field = null


static func signboard() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://scripts/environment/signboard.gdshader")
	mat.set_shader_parameter("grit", load("res://assets/environment/silt.png"))
	mat.set_shader_parameter("names", load("res://assets/environment/signs.png"))
	return mat


static func paint() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://scripts/environment/road_paint.gdshader")
	mat.set_shader_parameter("binder", load("res://assets/environment/binder.png"))
	mat.set_shader_parameter("cracks", load("res://assets/environment/spall.png"))
	return mat


static func paving(kind: String) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://scripts/environment/paving.gdshader")
	mat.set_shader_parameter("binder", load("res://assets/environment/binder.png"))
	mat.set_shader_parameter("spall", load("res://assets/environment/spall.png"))
	mat.set_shader_parameter("curb", kind == "curb")
	mat.set_shader_parameter("plaza", kind == "plaza")
	if kind != "curb" and Shaders.use_hd:
		var maps := Shaders.hd_maps("herringbone_pavement" if kind == "plaza" else "concrete_pavement")
		mat.set_shader_parameter("scanned", true)
		mat.set_shader_parameter("base_tex", maps[0])
		mat.set_shader_parameter("normal_tex", maps[1])
		mat.set_shader_parameter("orm_tex", maps[2])
	return mat


func drains(arena: Node) -> void:
	var grate := preload("res://scripts/environment/drain.gd").new().build()
	grate.resource_name = "Curb inlet"
	var drains_xf: Array = []
	for segment: Array in arena.open_segments():
		var start: Vector2 = segment[0]
		var line := start.direction_to(segment[1])
		for side: float in [-1,1]:
			var inward := line.orthogonal() * side
			var normal := Vector3(inward.x, 0, inward.y)
			# Each inlet needs an existing curb, a level base and no
			# destructible floor or road marking in the way.
			for at: float in [14.0, 29.75]:
				var p: Vector2 = start + line * at + inward * (arena.ROAD - 0.233)
				if arena._on_weak(p, 0.9) or absf(arena.height_at(p.x, p.y)) > 0.016:
					continue
				# The visual slab has a vertical curb, while its heightmap
				# slopes over the first metre. Check the slab itself.
				var wall := p + inward * 0.31
				var supported := false
				for slab: Array in arena.slabs:
					var rect: Rect2 = slab[0]
					if rect.has_point(wall - line * 0.54) and rect.has_point(wall + line * 0.54) and not rect.has_point(p):
						supported = true
						break
				if not supported:
					continue
				var xf := Transform3D(Basis(Vector3.UP.cross(normal), Vector3.UP, normal), Vector3(p.x, 0, p.y))
				drains_xf.append(xf)
				Drift.stamp(field, p, 0.831, 0.57)
	if not drains_xf.is_empty():
		arena._multimesh(grate, null, drains_xf, [], false, 2)
