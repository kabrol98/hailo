## Packs build/ordnance/<name> (guns.py) into assets/ordnance/<name>.res: one
## mesh with its levels of detail, three block-compressed maps and the shared
## shader. Reopens each from disk and checks it.
##   tools/godot.py --name=pack --expect='ORDNANCE OK' -- --headless --script docs/art/ordnance/package.gd -- [names]
extends SceneTree

const IN := "res://build/ordnance/"
const OUT := "res://assets/ordnance/"
## Metres from where the Thorn holds it to the mouth of the bore, the size the
## player holds it at (forms.py), and the light it runs on.
const GUNS := {
	"spitter": {"reach": 0.33, "held": 1.0, "tint": Color(1.0, 0.56, 0.12), "deep": Color(0.62, 0.17, 0.02)},
	"repeater": {"reach": 0.485, "held": 0.81, "tint": Color(1.0, 0.24, 0.72), "deep": Color(0.50, 0.04, 0.34)},
	"spore_launcher": {"reach": 0.642, "held": 0.49, "tint": Color(0.52, 1.0, 0.26), "deep": Color(0.08, 0.40, 0.05)},
	"lance": {"reach": 0.878, "held": 0.79, "tint": Color(1.0, 0.27, 0.17), "deep": Color(0.55, 0.03, 0.03)},
	"quillcaster": {"reach": 0.4235, "held": 0.85, "tint": Color(0.24, 1.0, 0.70), "deep": Color(0.02, 0.36, 0.24)},
	"maw": {"reach": 0.2933, "held": 0.75, "tint": Color(1.0, 0.74, 0.34), "deep": Color(0.62, 0.22, 0.04)},
	"gall_cannon": {"reach": 0.5806, "held": 0.62, "tint": Color(1.0, 0.36, 0.05), "deep": Color(0.60, 0.07, 0.0)},
}


func _initialize() -> void:
	_pack.call_deferred()


func _pack() -> void:
	var names := Array(OS.get_cmdline_user_args())
	if names.is_empty():
		names = GUNS.keys()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	for n: String in names:
		var made := _mesh(n)
		var err := ResourceSaver.save(made, OUT + n + ".res", ResourceSaver.FLAG_COMPRESS)
		assert(err == OK)
		var back: ArrayMesh = ResourceLoader.load(OUT + n + ".res", "", ResourceLoader.CACHE_MODE_IGNORE_DEEP)
		assert(back.get_surface_count() == 1 and back.surface_get_material(0).shader != null)
		assert(back.surface_get_format(0) & Mesh.ARRAY_FORMAT_CUSTOM0 and back.get_meta("reach") == GUNS[n].reach)
		assert(back.get_meta("rests").size() == 2 and back.get_meta("held") == GUNS[n].held)
		assert(back.get_meta("support_points") == made.get_meta("support_points"))
		print("PACKED ", n, " ", FileAccess.get_file_as_bytes(OUT + n + ".res").size(), " bytes, ", back.get_aabb(), ", lies on ", back.get_meta("rests"))
	print("ORDNANCE OK")
	quit()


func _mesh(n: String) -> ArrayMesh:
	var index: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(IN + n + ".json"))
	var blob := FileAccess.get_file_as_bytes(IN + n + ".bin")
	var part := func(k: String) -> PackedByteArray: return blob.slice(int(index[k][0]), int(index[k][0]) + int(index[k][1]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	var at: PackedVector3Array = part.call("vertex").to_vector3_array()
	arrays[Mesh.ARRAY_VERTEX] = at
	arrays[Mesh.ARRAY_NORMAL] = part.call("normal").to_vector3_array()
	arrays[Mesh.ARRAY_TEX_UV] = part.call("uv").to_vector2_array()
	arrays[Mesh.ARRAY_CUSTOM0] = _half(part.call("stir").to_float32_array())
	arrays[Mesh.ARRAY_INDEX] = _wind(part.call("index").to_int32_array())
	var far := {}
	for i in index.error.size():
		far[float(index.error[i])] = _wind(part.call("lod%d" % i).to_int32_array())
	var mat := ShaderMaterial.new()
	mat.shader = load("res://scripts/thorn/ordnance.gdshader")
	mat.set_shader_parameter("form", _map(n + "_form", 2048, Image.COMPRESS_BPTC))
	mat.set_shader_parameter("skin", _map(n + "_skin", 2048, Image.COMPRESS_S3TC))
	mat.set_shader_parameter("matter", _map(n + "_matter", 1024, Image.COMPRESS_BPTC))
	mat.set_shader_parameter("grain", load("res://assets/environment/cuticle.png"))
	mat.set_shader_parameter("tint", GUNS[n].tint)
	mat.set_shader_parameter("deep", GUNS[n].deep)
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], far, Mesh.ARRAY_CUSTOM_RGBA_HALF << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	m.surface_set_material(0, mat)
	m.resource_name = n
	m.set_meta("reach", GUNS[n].reach)
	m.set_meta("held", GUNS[n].held)
	m.set_meta("support_points", _hull(at))
	m.set_meta("rests", _rests(m))
	return m


## The points that can touch the ground, however it lies (Ejection).
func _hull(at: PackedVector3Array) -> PackedVector3Array:
	var out := {}
	for i in 400:
		var y := 1.0 - 2.0 * (i + 0.5) / 400.0
		var d := Vector3(cos(i * 2.399963) * sqrt(1.0 - y * y), y, sin(i * 2.399963) * sqrt(1.0 - y * y))
		var best := at[0]
		for p in at:
			if p.dot(d) > best.dot(d):
				best = p
		out[best] = true
	return PackedVector3Array(out.keys())


## The two ways it lies still on a flank, left and right, as the direction that
## is then down: where its centre of mass can't get any lower.
func _rests(m: ArrayMesh) -> PackedVector3Array:
	var faces := m.get_faces()
	var middle := Vector3.ZERO
	var area := 0.0
	for i in range(0, faces.size(), 3):
		var a := (faces[i + 1] - faces[i]).cross(faces[i + 2] - faces[i]).length()
		middle += (faces[i] + faces[i + 1] + faces[i + 2]) * a / 3.0
		area += a
	middle /= area
	var out := PackedVector3Array()
	for side: float in [-1.0, 1.0]:
		var down := Vector3(0, -0.3, side).normalized()
		for step in 6000:
			var low := Vector3.ZERO
			for p in m.get_meta("support_points"):
				if (p - middle).dot(down) > low.dot(down):
					low = p - middle
			down = (down - low.slide(down) * 1.2 / (1.0 + 0.05 * step)).normalized()
		out.append(down)
	return out


## Godot's front faces wind clockwise.
func _wind(tris: PackedInt32Array) -> PackedInt32Array:
	for i in range(0, tris.size(), 3):
		var k := tris[i + 1]
		tris[i + 1] = tris[i + 2]
		tris[i + 2] = k
	return tris


func _half(a: PackedFloat32Array) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(a.size() * 2)
	for i in a.size():
		out.encode_half(i * 2, a[i])
	return out


## Block-compressed with mipmaps, like the Thorn: no import step, no loose files.
func _map(n: String, limit: int, mode: Image.CompressMode) -> ImageTexture:
	var image := Image.load_from_file(ProjectSettings.globalize_path(IN + n + ".png"))
	if image.get_width() > limit:
		image.resize(limit, limit, Image.INTERPOLATE_TRILINEAR)
	if mode == Image.COMPRESS_S3TC:
		image.convert(Image.FORMAT_RGB8)
	image.generate_mipmaps()
	var err := image.compress_from_channels(mode, Image.USED_CHANNELS_RGB if mode == Image.COMPRESS_S3TC else Image.USED_CHANNELS_RGBA)
	assert(err == OK)
	return ImageTexture.create_from_image(image)
