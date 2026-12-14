extends RefCounted
## Loads optional third-party vegetation models (Quaternius Stylized Nature
## MegaKit, CC0; fetched by tools/fetch_assets.py) and prepares them for
## instancing. Leaf/grass materials are swapped for the wind foliage shader.
## When the pack isn't present, available() is false and the arena uses its
## procedural vegetation instead.

const Shaders = preload("res://scripts/shaders.gd")
const DIR := "res://assets/third_party/stylized_nature/glTF/"

const JUNGLE_GREEN := {
	"Leaves_NormalTree": Color(0.36, 0.6, 0.16),
	"Leaves_TwistedTree": Color(0.2, 0.47, 0.14),
}

var frost := false
var protos := {}
var _mat_cache := {}


static func available() -> bool:
	return ResourceLoader.exists(DIR + "CommonTree_1.gltf")


## Returns {"parts": [{"mesh": Mesh, "xform": Transform3D}], "aabb": AABB}
func proto(name: String, sway := 1.0, sway_height := 0.0, tint := Color(1, 1, 1)) -> Dictionary:
	var key := "%s|%s|%s|%s" % [name, sway, sway_height, tint]
	if protos.has(key):
		return protos[key]
	var ps: PackedScene = load(DIR + name + ".gltf")
	var inst := ps.instantiate()
	var parts: Array = []
	_collect(inst, Transform3D.IDENTITY, parts)
	inst.free()
	var aabb := AABB()
	for i in parts.size():
		var p: Dictionary = parts[i]
		var src: Mesh = p.mesh
		# duplicate so different sway settings don't fight over one mesh
		var mesh: Mesh = src.duplicate()
		for s in mesh.get_surface_count():
			mesh.surface_set_material(s, _convert(src.surface_get_material(s), sway, sway_height, tint))
		p.mesh = mesh
		var b: AABB = p.xform * mesh.get_aabb()
		aabb = b if i == 0 else aabb.merge(b)
	var d := {"parts": parts, "aabb": aabb}
	protos[key] = d
	return d


func _collect(n: Node, xf: Transform3D, out: Array) -> void:
	var t := xf
	if n is Node3D:
		t = xf * (n as Node3D).transform
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		out.append({"mesh": (n as MeshInstance3D).mesh, "xform": t})
	for c in n.get_children():
		_collect(c, t, out)


func _convert(m: Material, sway: float, sway_height: float, tint: Color) -> Material:
	if not (m is BaseMaterial3D):
		return m
	var bm := m as BaseMaterial3D
	var n := bm.resource_name.to_lower()
	var foliage := n.contains("leaf") or n.contains("leaves") or n.contains("grass") or n.contains("flower")
	if n.contains("bark"):
		return Shaders.bark_material(Color("231f1b"), Color("72604c"))
	if Shaders.use_hd and n == "rocks":
		# photoscanned rock surface, mapped in world space so every boulder differs
		return Shaders.hd_structure_material("rock_face", 0.45, Color(1.05, 1.05, 1.0), 0.7, 1.0, 0.0, 0.15)
	if not foliage or bm.albedo_texture == null:
		bm.roughness = maxf(bm.roughness, 0.85)
		return bm
	var tex: Texture2D = bm.albedo_texture
	var col := bm.albedo_color
	# Some leaf textures ship pre-coloured (the twisted tree's is autumn red).
	# Use the pack's white mask instead and tint it jungle green.
	var path := tex.resource_path
	if path.ends_with("_C.png") and ResourceLoader.exists(path.replace("_C.png", ".png")):
		tex = load(path.replace("_C.png", ".png"))
		col = JUNGLE_GREEN.get(path.get_file().replace("_C.png", ""), Color(0.3, 0.55, 0.16))
	var key := "%s|%s|%s|%s" % [tex.resource_path, sway, sway_height, tint]
	if _mat_cache.has(key):
		return _mat_cache[key]
	var fm := Shaders.foliage_material(tex, Color(col.r * tint.r, col.g * tint.g, col.b * tint.b), sway, 0.5, sway_height)
	if frost and not n.contains("grass"):
		fm.set_shader_parameter("snow", 0.84)
	_mat_cache[key] = fm
	return fm


## Distant broadleaf stands. Collapse the leaf cards into a small number of
## crossed cards in the same local coordinate system. Sample each quadrant
## separately so the lean and asymmetry of each source tree survive the swap.
func distant_tree(mesh: Mesh) -> ArrayMesh:
	var id := mesh.get_instance_id()
	if _mat_cache.has(id):
		return _mat_cache[id]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var groups := {}
	var bounds := mesh.get_aabb()
	var center := bounds.get_center()
	for s in mesh.get_surface_count():
		var mat := mesh.surface_get_material(s)
		if not mat is ShaderMaterial or mat.get_shader_parameter("leaf_tex") == null:
			continue
		var vertices: PackedVector3Array = mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
		for v in vertices:
			var k := Vector3i(int(v.x > center.x), int(v.y > center.y + bounds.size.y*0.22), int(v.z > center.z))
			var box: AABB = groups.get(k, AABB(v, Vector3.ZERO))
			groups[k] = box.expand(v)
	if groups.is_empty():
		_mat_cache[id] = null
		return null
	# A narrow, tapered trunk and one branch to each clump. Use the same
	# shader for bark and leaves so a whole stand stays one draw.
	var foot := Vector3.UP * bounds.position.y
	var fork := foot + Vector3.UP * bounds.size.y * 0.38
	_branch(st, foot, fork, bounds.size.y * 0.034)
	for k in groups:
		var box: AABB = groups[k]
		var c := box.get_center()
		_branch(st, fork, c, bounds.size.y * 0.013)
		var half := box.size * 0.65
		for i in 4:
			var angle := i * PI / 4 + c.x
			var x := Vector3(cos(angle), 0.0, sin(angle)) * half
			var up := Vector3.UP * half.y + x.cross(Vector3.UP) * (0.43 if i % 2 else -0.43)
			var offset := c + (i - 1.5) * 0.1 * x
			var shade := 0.86 if k.y else 0.56
			st.set_color(Color(shade, shade, shade))
			for uv in [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.ONE, Vector2.DOWN, Vector2.ZERO]:
				var d: Vector3 = x * (uv.x * 2.0 - 1.0) + up * (1.0 - uv.y * 2.0)
				st.set_uv(uv)
				st.set_normal((d + Vector3.UP * 0.4).normalized())
				st.add_vertex(offset + d)
	st.index()
	var proxy := st.commit()
	var mat := ShaderMaterial.new()
	mat.shader = Shaders._shader("distant_grove", GROVE)
	mat.set_shader_parameter("leaves", Shaders.leaf_cluster_texture(8453, Color("274321"), Color("88a549")))
	proxy.surface_set_material(0, mat)
	_mat_cache[id] = proxy
	return proxy


const GROVE := """
shader_type spatial;
render_mode cull_disabled;
uniform sampler2D leaves : source_color, filter_linear_mipmap, repeat_disable;
void fragment() {
	vec4 leaf = texture(leaves, UV);
	ALBEDO = mix(vec3(0.058, 0.039, 0.025), leaf.rgb * COLOR.rgb, COLOR.a);
	ALPHA = mix(1.0, leaf.a, COLOR.a);
	ALPHA_SCISSOR_THRESHOLD = 0.38;
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	ROUGHNESS = 0.94;
	BACKLIGHT = ALBEDO * 0.32 * COLOR.a;
}
"""


static func _branch(st: SurfaceTool, a: Vector3, b: Vector3, radius: float) -> void:
	var axis := a.direction_to(b)
	var radial := axis.cross(Vector3.FORWARD if absf(axis.z) < 0.9 else Vector3.RIGHT).normalized()
	st.set_color(Color.TRANSPARENT)
	st.set_uv(Vector2.ZERO)
	for i in 4:
		var n := radial.rotated(axis, i * PI/2)
		var m := radial.rotated(axis, (i + 1) * PI/2)
		st.set_normal((n + m).normalized())
		for v in [a + n * radius, b + n * radius * 0.51, a + m * radius,
				a + m * radius, b + n * radius * 0.51, b + m * radius * 0.51]:
			st.add_vertex(v)


## Close ground detail shared by the procedural and imported landscapes.
## One low-poly cluster per instance. Sample the cached height field and use
## a separate seed so placement never consumes the level's gameplay RNG.
static func ground_cover(arena: Node, biome: String) -> void:
	if biome not in ["desert", "jungle", "arctic"]:
		return
	var forest := biome == "jungle"
	var frozen := biome == "arctic"
	var rng := RandomNumberGenerator.new()
	rng.seed = arena.level_seed + 1741
	var patch := SurfaceTool.new()
	patch.begin(Mesh.PRIMITIVE_TRIANGLES)
	var stone := Color("62573d") if forest else (Color("637383") if frozen else Color("9e6e4c"))
	for i in 8:
		var r := 0.15 / (1.0 + i * 0.49)
		var center := Vector3(rng.randf_range(-0.4, 0.4), -0.014, rng.randf_range(-0.4, 0.4))
		var tint := stone.lerp(Color("e0ceb2"), rng.randf() * 0.31).srgb_to_linear()
		for j in 5:
			var a := Vector3(cos(j * TAU / 5), 0, sin(j * TAU / 5))
			var b := a.rotated(Vector3.UP, -TAU / 5)
			patch.set_color(tint.darkened(0.24))
			patch.add_vertex(center + a * r + Vector3.DOWN * 0.05)
			patch.add_vertex(center + a * r * 0.68 + Vector3.UP * r * 0.52)
			patch.add_vertex(center + b * r + Vector3.DOWN * 0.05)
			patch.add_vertex(center + b * r + Vector3.DOWN * 0.05)
			patch.add_vertex(center + a * r * 0.68 + Vector3.UP * r * 0.52)
			patch.add_vertex(center + b * r * 0.68 + Vector3.UP * r * 0.52)
			patch.set_color(tint)
			patch.add_vertex(center + a * r * 0.68 + Vector3.UP * r * 0.52)
			patch.add_vertex(center + Vector3(0.28, 0.78, 0.06) * r)
			patch.add_vertex(center + b * r * 0.68 + Vector3.UP * r * 0.52)
	if not frozen:
		for i in (17 if forest else 9):
			var d := Vector3.RIGHT.rotated(Vector3.UP, rng.randf() * TAU)
			var across := d.cross(Vector3.UP) * (0.045 if forest else 0.009)
			var root := d * rng.randf_range(0.01, 0.12) + Vector3.DOWN * 0.04
			var mid := root + d * 0.083 + Vector3.UP * rng.randf_range(0.14, 0.23)
			var tip := mid + d * rng.randf_range(0.07, 0.21) + Vector3.UP * rng.randf_range(-0.072, 0.065)
			var leaf := (Color("718337") if forest else Color("ce9d51")).srgb_to_linear()
			for v in [root, mid - across, mid + across, mid + across, mid - across, tip]:
				patch.set_color(leaf.darkened(0.8 if v == root else (0.0 if v == tip else 0.31)))
				patch.add_vertex(v)
	patch.generate_normals()
	patch.index()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.91
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var transforms: Array = []
	var colors: Array = []
	var extent: float = arena.half
	for i in arena._count(650 if frozen else 1650):
		var x := rng.randf_range(-extent, extent)
		var z := rng.randf_range(-extent, extent)
		if arena._mask_at(arena.wet_mask, x, z) > 0.4 or not arena._is_free(Vector2(x, z), 0.12):
			continue
		var s := rng.randf_range(0.47, 1.34)
		if arena._mask_at(arena.path_mask, x, z) > 0.5:
			s *= 0.48
		var pos := Vector3(x, arena.height_at(x, z), z)
		var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s, s * 0.71))
		transforms.append(Transform3D(basis, pos))
		colors.append(Color.WHITE.darkened(rng.randf() * 0.5))
	arena._multimesh(patch.commit(), mat, transforms, colors, false, 2)
	arena.density_mms.append_array(arena.last_mms)
