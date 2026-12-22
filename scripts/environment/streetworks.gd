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


static func paint() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://scripts/environment/road_paint.gdshader")
	mat.set_shader_parameter("binder", load("res://assets/environment/binder.png"))
	mat.set_shader_parameter("cracks", load("res://assets/environment/spall.png"))
	return mat
