## Packs build/arms/<name> (build.py) into assets/arms/<name>.res: one mesh with
## its levels of detail, three block-compressed maps and arms.gdshader. Reopens
## each from disk and checks it.
##   tools/godot.py --name=pack --expect='ARMS OK' -- --headless --script docs/art/arms/package.gd -- [names]
extends SceneTree

const IN := "res://build/arms/"
const OUT := "res://assets/arms/"
## Each one's light, linear: faint and strong.
const LIGHT := {"brood_launcher": [Vector3(0.20, 0.52, 0.004), Vector3(0.85, 1.15, 0.20)], "hive_lance": [Vector3(0.30, 0.012, 0.72), Vector3(0.80, 0.36, 1.35)]}


func _initialize() -> void:
	_pack.call_deferred()


func _pack() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var names := Array(OS.get_cmdline_user_args())
	for n: String in names if not names.is_empty() else LIGHT.keys():
		var err := ResourceSaver.save(_mesh(n), OUT + n + ".res", ResourceSaver.FLAG_COMPRESS)
		assert(err == OK)
		var back: ArrayMesh = ResourceLoader.load(OUT + n + ".res", "", ResourceLoader.CACHE_MODE_IGNORE_DEEP)
		assert(back.get_surface_count() == 1 and back.surface_get_material(0).shader != null)
		print("PACKED ", n, " ", back.surface_get_array_index_len(0) / 3, " triangles, ", back.get_aabb(), ", ", FileAccess.get_file_as_bytes(OUT + n + ".res").size(), " bytes")
	print("ARMS OK")
	quit()


func _mesh(n: String) -> ArrayMesh:
	var index: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(IN + n + ".json"))
	var blob := FileAccess.get_file_as_bytes(IN + n + ".bin")
	var part := func(k: String) -> PackedByteArray: return blob.slice(int(index[k][0]), int(index[k][0]) + int(index[k][1]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = part.call("vertex").to_vector3_array()
	arrays[Mesh.ARRAY_NORMAL] = part.call("normal").to_vector3_array()
	arrays[Mesh.ARRAY_TEX_UV] = part.call("uv").to_vector2_array()
	arrays[Mesh.ARRAY_CUSTOM0] = _half(part.call("stir").to_float32_array())
	arrays[Mesh.ARRAY_CUSTOM1] = _half(part.call("heart").to_float32_array())
	arrays[Mesh.ARRAY_INDEX] = _wind(part.call("index").to_int32_array())
	var far := {}
	for i in index.error.size():
		far[float(index.error[i])] = _wind(part.call("lod%d" % i).to_int32_array())
	var format := (Mesh.ARRAY_CUSTOM_RGBA_HALF << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) | (Mesh.ARRAY_CUSTOM_RGBA_HALF << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://scripts/thorn/arms.gdshader")
	mat.set_shader_parameter("form", _map(n + "_form"))
	mat.set_shader_parameter("colour", _map(n + "_colour"))
	mat.set_shader_parameter("finish", _map(n + "_finish"))
	mat.set_shader_parameter("grain", load("res://assets/environment/cuticle.png"))
	mat.set_shader_parameter("deep", LIGHT[n][0])
	mat.set_shader_parameter("hot", LIGHT[n][1])
	mat.set_shader_parameter("lance", float(n == "hive_lance"))
	for k: String in ["hearts", "slots"]:
		if index.has(k):
			var rows := PackedVector4Array()
			for r: Array in index[k]:
				rows.append(Vector4(r[0], r[1], r[2], r[3]))
			mat.set_shader_parameter(k, rows)
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], far, format)
	m.surface_set_material(0, mat)
	m.resource_name = n
	return m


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
func _map(n: String) -> ImageTexture:
	var image := Image.load_from_file(ProjectSettings.globalize_path(IN + n + ".png"))
	image.generate_mipmaps()
	var err := image.compress_from_channels(Image.COMPRESS_BPTC, Image.USED_CHANNELS_RGBA)
	assert(err == OK)
	return ImageTexture.create_from_image(image)
