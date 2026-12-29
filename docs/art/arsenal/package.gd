## Packs build/arsenal/<name> (build.py) into assets/arsenal/<name>.scn: its parts
## where they rest, one material on three block-compressed maps, and levels of
## detail for the rack and the ground. Reopens each from disk and checks it.
##   tools/godot.py --name=pack --expect='ARSENAL OK' -- --headless --script docs/art/arsenal/package.gd -- [names]
extends SceneTree

const IN := "res://build/arsenal/"
const OUT := "res://assets/arsenal/"
const NAMES := ["sidearm", "rattler", "triad", "breacher", "marksman", "arc_caster", "incinerator", "railgun", "mauler", "shrike", "missile"]
const LIT := ["Glow", "Dot"]


func _initialize() -> void:
	_pack.call_deferred()


func _pack() -> void:
	var names := Array(OS.get_cmdline_user_args())
	if names.is_empty():
		names = NAMES
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	for n: String in names:
		var rig: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(IN + n + "_rig.json"))
		var gun := Node3D.new()
		gun.name = n
		var index: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(IN + n + ".json"))
		var blob := FileAccess.get_file_as_bytes(IN + n + ".bin")
		var skin := _surface(n)
		var tris := 0
		for key: String in index:
			var part := MeshInstance3D.new()
			part.name = key
			part.mesh = _mesh(blob, index[key], _lit(rig, key) if key in LIT else skin, key in LIT)
			tris += part.mesh.surface_get_array_index_len(0) / 3
			if rig.rest.has(key):
				var r: Array = rig.rest[key]
				part.transform = Transform3D(Basis(Quaternion(r[3], r[4], r[5], r[6]).normalized()), Vector3(r[0], r[1], r[2]))
			gun.add_child(part)
			part.owner = gun
		gun.set_meta("muzzle", Vector3(rig.muzzle[0], rig.muzzle[1], rig.muzzle[2]))
		gun.set_meta("sight", Vector3(rig.sight[0], rig.sight[1], rig.sight[2]))
		var packed := PackedScene.new()
		assert(packed.pack(gun) == OK)
		assert(ResourceSaver.save(packed, OUT + n + ".scn", ResourceSaver.FLAG_COMPRESS) == OK)
		gun.free()
		var back: Node3D = (ResourceLoader.load(OUT + n + ".scn", "", ResourceLoader.CACHE_MODE_IGNORE_DEEP) as PackedScene).instantiate()
		assert(back.has_node("Body") and (back.has_node("Action") or n == "missile") and back.has_meta("sight"))
		back.free()
		print("PACKED ", n, " ", tris, " triangles, ", FileAccess.get_file_as_bytes(OUT + n + ".scn").size(), " bytes")
	print("ARSENAL OK")
	quit()


func _mesh(blob: PackedByteArray, m: Dictionary, material: Material, plain: bool) -> ArrayMesh:
	var part := func(k: String) -> PackedByteArray: return blob.slice(int(m[k][0]), int(m[k][0]) + int(m[k][1]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = part.call("vertex").to_vector3_array()
	arrays[Mesh.ARRAY_NORMAL] = part.call("normal").to_vector3_array()
	arrays[Mesh.ARRAY_TEX_UV] = part.call("uv").to_vector2_array()
	# Godot's front faces wind clockwise
	var index: PackedInt32Array = part.call("index").to_int32_array()
	for i in range(0, index.size(), 3):
		var k := index[i + 1]
		index[i + 1] = index[i + 2]
		index[i + 2] = k
	arrays[Mesh.ARRAY_INDEX] = index
	var st := SurfaceTool.new()
	st.create_from_arrays(arrays)
	if not plain:
		st.generate_tangents()
	var made := ImporterMesh.new()
	made.add_surface(Mesh.PRIMITIVE_TRIANGLES, st.commit_to_arrays(), [], {}, material)
	if not plain:
		made.generate_lods(40.0, 25.0, [])
	return made.get_mesh()


func _lit(rig: Dictionary, key: String) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var c := Color(0.55, 1.0, 0.40) * 1.6
	if key == "Glow":
		c = Color(rig.glow[0], rig.glow[1], rig.glow[2]) * 2.2
	m.albedo_color = Color(c.r, c.g, c.b)
	return m


func _surface(n: String) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.resource_name = n
	m.albedo_texture = _map(n + "_color", 2048, Image.COMPRESS_S3TC)
	var orm := _map(n + "_orm", 1024, Image.COMPRESS_S3TC)
	m.roughness_texture = orm
	m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	m.ao_enabled = true
	m.ao_texture = orm
	m.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	m.metallic = 1.0
	m.metallic_texture = orm
	m.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
	m.normal_enabled = true
	m.normal_texture = _map(n + "_normal", 2048, Image.COMPRESS_BPTC, true)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m


## Block-compressed with mipmaps, like the VK-9: no import step, no loose files.
func _map(n: String, limit: int, mode: Image.CompressMode, normal := false) -> ImageTexture:
	var image := Image.load_from_file(ProjectSettings.globalize_path(IN + n + ".png"))
	while image.get_width() > limit:
		image.generate_mipmaps(normal)
		var half := image.get_width() / 2
		image = Image.create_from_data(half, half, false, image.get_format(),
			image.get_data().slice(image.get_mipmap_offset(1), image.get_mipmap_offset(2)))
	image.convert(Image.FORMAT_RGB8)
	image.generate_mipmaps(normal)
	assert(image.compress_from_channels(mode, Image.USED_CHANNELS_RGB) == OK)
	return ImageTexture.create_from_image(image)
