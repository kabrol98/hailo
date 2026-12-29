## Packs build/vk9/ (mesh.json + mesh.bin, rig.json, maps/*.png) into one
## self-contained scene, then reopens it from disk and checks it.
##   godot --headless --script docs/art/vk9/package.gd -- [--install]
## Writes build/vk9/VK9.scn, or assets/vk9/VK9.scn with --install.
extends SceneTree

const IN := "res://build/vk9/"
const DIGITS := ["index", "middle", "ring", "pinky", "thumb"]
const SIZE := {"gun_color": 2048, "gun_normal": 2048, "gun_orm": 1024, "glove_color": 1024, "glove_normal": 1024, "glove_orm": 1024, "glove_emit": 512}
const FLAT := {"Body": Color(0.13, 0.135, 0.13), "Magazine": Color(0.2, 0.17, 0.12), "Handle": Color(0.5, 0.5, 0.48),
	"Gloves": Color(0.2, 0.21, 0.17), "Round": Color(0.7, 0.45, 0.2), "Dots": Color(0.6, 1.0, 0.45)}


func _initialize() -> void:
	_build.call_deferred()


func _quat(a: Array) -> Quaternion:
	return Quaternion(a[0], a[1], a[2], a[3]).normalized()


func _vec(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])


func _build() -> void:
	var needs := ["rig.json", "mesh.json", "mesh.bin"]
	if OS.get_cmdline_user_args().has("--install"):
		needs += SIZE.keys().map(func(map: String): return "maps/%s.png" % map)
	var missing := needs.filter(func(f: String): return not FileAccess.file_exists(IN + f))
	if not missing.is_empty():
		printerr("missing from build/vk9: ", ", ".join(missing), ". Run the full rebuild once (docs/art/vk9/README.md).")
		quit(1)
		return
	var rig: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(IN + "rig.json"))
	var index: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(IN + "mesh.json"))
	var blob := FileAccess.get_file_as_bytes(IN + "mesh.bin")
	var root_node := Node3D.new()
	root_node.name = "VK9"
	var gun := Node3D.new()
	gun.name = "Gun"
	root_node.add_child(gun)
	gun.owner = root_node
	var arms := Skeleton3D.new()
	arms.name = "Arms"
	root_node.add_child(arms)
	arms.owner = root_node
	for b: Dictionary in rig.bones:
		var i := arms.add_bone(b.name)
		if b.parent != "":
			arms.set_bone_parent(i, arms.find_bone(b.parent))
		arms.set_bone_rest(i, Transform3D(Basis(_quat(b.rest)), _vec(b.at)))
	arms.reset_bone_poses()
	var materials := _materials()
	var tris := {}
	for name: String in index:
		var part := MeshInstance3D.new()
		part.name = name
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var skinned: bool = index[name].has("bones")
		part.mesh = _mesh(blob, index[name], materials[name])
		tris[name] = int(part.mesh.surface_get_array_index_len(0) / 3.0)
		var parent: Node3D = arms if skinned else gun
		if name == "Round":
			parent = gun.get_node("Magazine")
		parent.add_child(part)
		part.owner = root_node
		if skinned:
			part.skin = arms.create_skin_from_rest_transforms()
			part.skeleton = NodePath("..")
	var poses := {}
	for name: String in rig.poses:
		var src: Dictionary = rig.poses[name]
		var joints: Array[Quaternion] = []
		for d in DIGITS:
			for j in 3:
				joints.append(_quat(src.joints[d + str(j + 1)]))
		poses[name] = {"joints": joints}
		if src.has("at"):
			poses[name].hold = Transform3D(Basis(_quat(src.rotation)), _vec(src.at))
			poses[name].space = src.space
	root_node.set_meta("poses", poses)
	root_node.set_meta("muzzle", _vec(rig.muzzle))
	root_node.set_meta("sight_y", rig.sight_y)
	root_node.set_meta("travel", rig.travel)
	root_node.set_meta("mag", Transform3D(Basis(_quat(rig.mag.rotation)), _vec(rig.mag.at)))
	root_node.set_meta("mag_size", Vector3(rig.mag.half[0] * 2.0, rig.mag.length, rig.mag.half[1] * 2.0))
	var packed := PackedScene.new()
	var err := packed.pack(root_node)
	var out := "res://assets/vk9/VK9.scn" if OS.get_cmdline_user_args().has("--install") else IN + "VK9.scn"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out.get_base_dir()))
	if err == OK:
		err = ResourceSaver.save(packed, out, ResourceSaver.FLAG_COMPRESS)
	root_node.free()
	if err != OK:
		push_error(error_string(err))
		quit(1)
		return
	var saved: PackedScene = ResourceLoader.load(out, "", ResourceLoader.CACHE_MODE_IGNORE_DEEP)
	var copy := saved.instantiate()
	assert((copy.get_node("Arms") as Skeleton3D).get_bone_count() == rig.bones.size())
	assert(copy.get_node("Arms/Gloves").skin.get_bind_count() == rig.bones.size())
	assert(copy.get_meta("poses").has("mag"))
	copy.free()
	print("VK9 OK ", tris, " ", FileAccess.get_file_as_bytes(out).size(), " bytes ", out)
	quit()


func _slice(blob: PackedByteArray, at: Array) -> PackedByteArray:
	return blob.slice(int(at[0]), int(at[0]) + int(at[1]))


func _mesh(blob: PackedByteArray, m: Dictionary, material: Material) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _slice(blob, m.vertex).to_vector3_array()
	arrays[Mesh.ARRAY_NORMAL] = _slice(blob, m.normal).to_vector3_array()
	arrays[Mesh.ARRAY_TEX_UV] = _slice(blob, m.uv).to_vector2_array()
	# Godot's front faces wind clockwise
	var index := _slice(blob, m.index).to_int32_array()
	for i in range(0, index.size(), 3):
		var k := index[i + 1]
		index[i + 1] = index[i + 2]
		index[i + 2] = k
	arrays[Mesh.ARRAY_INDEX] = index
	if m.has("bones"):
		arrays[Mesh.ARRAY_BONES] = _slice(blob, m.bones).to_int32_array()
		arrays[Mesh.ARRAY_WEIGHTS] = _slice(blob, m.weights).to_float32_array()
	var st := SurfaceTool.new()
	var plain := ArrayMesh.new()
	plain.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	st.create_from(plain, 0)
	if (material as BaseMaterial3D).normal_enabled:
		st.generate_tangents()
	st.set_material(material)
	return st.commit()


## Block-compressed with mipmaps, like the Thorn: no import step, no loose files.
func _map(name: String, normal := false) -> ImageTexture:
	var image := Image.load_from_file(ProjectSettings.globalize_path(IN + "maps/%s.png" % name))
	var limit: int = SIZE[name]
	while image.get_width() > limit:
		# halve through the mipmaps so averaged normals stay unit length
		image.generate_mipmaps(normal)
		var half := image.get_width() / 2
		image = Image.create_from_data(half, half, false, image.get_format(),
			image.get_data().slice(image.get_mipmap_offset(1), image.get_mipmap_offset(2)))
	var err := image.generate_mipmaps(normal)
	if err == OK:
		err = image.compress_from_channels(Image.COMPRESS_BPTC, Image.USED_CHANNELS_RGB)
	assert(err == OK)
	print("Map ", name, " ", image.get_size(), " ", image.get_data_size(), " bytes")
	return ImageTexture.create_from_image(image)


func _surface(name: String) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.resource_name = "VK9 " + name
	m.albedo_texture = _map(name + "_color")
	var orm := _map(name + "_orm")
	m.roughness_texture = orm
	m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	m.ao_enabled = true
	m.ao_texture = orm
	m.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	m.metallic = 1.0
	m.metallic_texture = orm
	m.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
	if name == "glove":
		m.metallic_specular = 0.35
		m.emission_enabled = true
		m.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
		m.emission = Color.WHITE
		m.emission_texture = _map("glove_emit")
		m.emission_energy_multiplier = 2.4
	m.normal_enabled = true
	m.normal_texture = _map(name + "_normal", true)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m


func _materials() -> Dictionary:
	var out := {}
	if FileAccess.file_exists(IN + "maps/gun_color.png") and not OS.get_cmdline_user_args().has("--flat"):
		var shared := _surface("gun")
		for name in ["Body", "Magazine", "Handle", "Round"]:
			out[name] = shared
		out.Gloves = _surface("glove")
	else:
		for name in FLAT:
			var m := StandardMaterial3D.new()
			m.resource_name = "VK9 " + name
			m.albedo_color = FLAT[name]
			m.roughness = 0.55
			out[name] = m
	# self-lit, dim enough by day and still readable in a night forest
	var glow := StandardMaterial3D.new()
	glow.resource_name = "VK9 tritium"
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = Color(0.55, 1.6, 0.42)
	out.Dots = glow
	return out
