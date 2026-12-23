## Packs build/growths/<name> (sculpt.py) into assets/growths/<name>.res: one
## mesh with its levels of detail, two block-compressed maps and the shared
## shader. Reopens each from disk and checks it.
##   tools/godot.py --name=pack --expect='GROWTHS OK' -- --headless --script docs/art/growths/package.gd -- [names]
extends SceneTree

const IN := "res://build/growths/"
const OUT := "res://assets/growths/"
const Growth = preload("res://scripts/environment/growth.gd")

## Each growth's own hide; the colour that tells them apart is set per instance.
const SKIN := {
	"pod": {"beacon": 2.2, "lamp": 2.6},
	"alarm": {"beacon": 2.4, "lamp": 1.6},
	"heart": {"shell_dark": Color(0.14, 0.02, 0.07), "shell_light": Color(0.45, 0.09, 0.22), "horn": Color(0.68, 0.43, 0.39), "wet": 0.8, "beacon": 1.7, "lamp": 2.2},
	"seed": {"shell_dark": Color(0.17, 0.14, 0.125), "shell_light": Color(0.44, 0.37, 0.32), "horn": Color(0.60, 0.56, 0.50), "wet": -0.8, "beacon": 1.7, "lamp": 2.0},
	"hatchery": {"shell_dark": Color(0.13, 0.08, 0.095), "shell_light": Color(0.50, 0.34, 0.29), "horn": Color(0.72, 0.60, 0.45), "wet": 0.4, "beacon": 1.2, "lamp": 2.2},
	"conduit": {"beacon": 1.2, "lamp": 1.8},
	"frozen": {"shell_dark": Color(0.085, 0.06, 0.085), "shell_light": Color(0.33, 0.25, 0.30), "horn": Color(0.66, 0.64, 0.66), "wet": 0.3, "beacon": 0.5},
	"cache": {"ankle": Vector2(0.1, 0.42), "beacon": 0.8},
	"nest": {"shell_dark": Color(0.12, 0.035, 0.055), "shell_light": Color(0.44, 0.19, 0.20), "horn": Color(0.70, 0.50, 0.44), "wet": 0.6, "grain_scale": 1.1, "beacon": 0.0, "lamp": 0.6},
	"egg_whole": {"shell_dark": Color(0.16, 0.13, 0.08), "shell_light": Color(0.47, 0.42, 0.26), "horn": Color(0.66, 0.60, 0.42), "wet": 0.6},
}


func _initialize() -> void:
	_pack.call_deferred()


func _pack() -> void:
	var names := Array(OS.get_cmdline_user_args())
	if names.is_empty():
		for f in DirAccess.get_files_at(IN):
			if f.ends_with(".json"):
				names.append(f.get_basename())
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	for n: String in names:
		var err := ResourceSaver.save(_mesh(n), OUT + n + ".res", ResourceSaver.FLAG_COMPRESS)
		assert(err == OK)
		var back: ArrayMesh = ResourceLoader.load(OUT + n + ".res", "", ResourceLoader.CACHE_MODE_IGNORE_DEEP)
		assert(back.get_surface_count() == 1 and back.surface_get_material(0).shader != null)
		assert(back.surface_get_format(0) & Mesh.ARRAY_FORMAT_CUSTOM1)
		print("PACKED ", n, " ", FileAccess.get_file_as_bytes(OUT + n + ".res").size(), " bytes")
	print("GROWTHS OK")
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
	mat.shader = load("res://scripts/environment/growth.gdshader")
	mat.set_shader_parameter("form", _map(n + "_form"))
	mat.set_shader_parameter("mask", _map(n + "_mask"))
	mat.set_shader_parameter("grain", load("res://assets/environment/cuticle.png"))
	mat.set_shader_parameter("ground", float(Growth.GROUND.get(n, 0.0)))
	var skin: Dictionary = SKIN.get("egg_whole" if n.begins_with("egg_") else n, {})
	for k: String in skin:
		mat.set_shader_parameter(k, skin[k])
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
