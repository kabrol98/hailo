## Packs build/okafor into a scene (body, maps, skeleton, gun) and an animation
## library it refers to, reopens them and checks them.
##   godot --headless --script docs/art/okafor/package.gd -- [--install] [--draft] [--clips]
## Writes okafor.scn and okafor_clips.res to build/okafor, or to assets/characters
## with --install. --clips rewrites only the library: any body on this skeleton
## can use it, and a new take doesn't touch 45 MB of maps.
extends SceneTree

const IN := "res://build/okafor/"
const GUN := "res://assets/vk9/VK9.scn"
## Longest side of each map in the scene.
const SIZE := {"color": 4096, "normal": 4096, "orm": 2048, "glow": 1024}


func _initialize() -> void:
	_build.call_deferred()


func _json(file: String) -> Variant:
	return JSON.parse_string(FileAccess.get_file_as_string(IN + file))


func _part(blob: PackedByteArray, at: Array) -> PackedByteArray:
	return blob.slice(int(at[0]), int(at[0]) + int(at[1]))


func _vec(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])


func _quat(a: Array) -> Quaternion:
	return Quaternion(a[0], a[1], a[2], a[3]).normalized()


func _build() -> void:
	var rig: Dictionary = _json("rig.json")
	var folder := "res://assets/characters/" if OS.get_cmdline_user_args().has("--install") else IN
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	var library := _clips(rig)
	var speeds := {}
	for clip: String in rig.clips:
		if rig.clips[clip].has("speed"):
			speeds[clip] = rig.clips[clip].speed
	## Metres per second the floor moves back under a clip that walks on the spot.
	library.set_meta("ground_speed", speeds)
	var planted := {}
	var held := {}
	var shots := {}
	for clip: String in rig.clips:
		planted[clip] = rig.clips[clip].planted
		held[clip] = rig.clips[clip].held
		if rig.clips[clip].has("shot"):
			shots[clip] = rig.clips[clip].shot
	## Per clip and foot, the [start, end] times it is on the ground; and the seconds between shots.
	library.set_meta("planted", planted)
	library.set_meta("shot_interval", shots)
	## The same for each hand on the gun, and where a hand on it is, in the gun's space.
	library.set_meta("held", held)
	library.set_meta("grip", rig.grip)
	var err := ResourceSaver.save(library, folder + "okafor_clips.res", ResourceSaver.FLAG_COMPRESS)
	if err != OK:
		push_error(error_string(err))
		quit(1)
		return
	if OS.get_cmdline_user_args().has("--clips"):
		print("OKAFOR OK clips ", library.get_animation_list())
		quit()
		return
	library = load(folder + "okafor_clips.res")
	var model := Node3D.new()
	model.name = "Okafor"
	root.add_child(model)
	var skeleton := Skeleton3D.new()
	skeleton.name = "Skeleton3D"
	model.add_child(skeleton)
	skeleton.owner = model
	for b: Dictionary in rig.bones:
		var i := skeleton.add_bone(b.name)
		if b.parent >= 0:
			skeleton.set_bone_parent(i, int(b.parent))
		skeleton.set_bone_rest(i, Transform3D(Basis(_quat(b.rest)), _vec(b.at)))
	skeleton.reset_bone_poses()
	var body := MeshInstance3D.new()
	body.name = "Body"
	skeleton.add_child(body)
	body.owner = model
	body.skeleton = NodePath("..")
	body.skin = skeleton.create_skin_from_rest_transforms()
	body.mesh = _mesh(skeleton, body.skin)
	_carry(model, skeleton)
	var player := AnimationPlayer.new()
	player.name = "AnimationPlayer"
	model.add_child(player)
	player.owner = model
	player.add_animation_library("", library)
	player.play("Idle")
	player.seek(0.0, true)
	player.stop(true)
	var out := folder + "okafor.scn"
	var packed := PackedScene.new()
	err = packed.pack(model)
	if err == OK:
		err = ResourceSaver.save(packed, out, ResourceSaver.FLAG_COMPRESS)
	model.free()
	if err != OK:
		push_error(error_string(err))
		quit(1)
		return
	var saved: PackedScene = ResourceLoader.load(out, "", ResourceLoader.CACHE_MODE_IGNORE_DEEP)
	var copy := saved.instantiate()
	root.add_child(copy)
	assert(copy.get_node("Skeleton3D").get_bone_count() == rig.bones.size())
	assert(copy.get_node("AnimationPlayer").get_animation_list().size() == rig.clips.size())
	assert(copy.get_node("Skeleton3D/Weapon/VK9/Gun/Body").mesh != null)
	copy.free()
	print("OKAFOR OK ", FileAccess.get_file_as_bytes(out).size(), " bytes ", out)
	quit()


func _mesh(skeleton: Skeleton3D, skin: Skin) -> ArrayMesh:
	var blob := FileAccess.get_file_as_bytes(IN + "mesh.bin")
	var maps := {}
	for key: String in SIZE:
		maps[key] = _map(key)
	var lod := ImporterMesh.new()
	for s: Dictionary in _json("mesh.json"):
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = _part(blob, s.vertex).to_vector3_array()
		arrays[Mesh.ARRAY_NORMAL] = _part(blob, s.normal).to_vector3_array()
		arrays[Mesh.ARRAY_TANGENT] = _part(blob, s.tangent).to_float32_array()
		arrays[Mesh.ARRAY_TEX_UV] = _part(blob, s.uv).to_vector2_array()
		arrays[Mesh.ARRAY_BONES] = _part(blob, s.bones).to_int32_array()
		arrays[Mesh.ARRAY_WEIGHTS] = _part(blob, s.weights).to_float32_array()
		arrays[Mesh.ARRAY_INDEX] = _part(blob, s.index).to_int32_array()
		lod.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, _surface(s.name, maps), s.name)
	var poses: Array[Transform3D] = []
	for i in skin.get_bind_count():
		poses.append(skeleton.get_bone_global_rest(skin.get_bind_bone(i)) * skin.get_bind_pose(i))
	lod.generate_lods(25.0, 60.0, poses)
	for i in lod.get_surface_count():
		var counts := [int(lod.get_surface_arrays(i)[Mesh.ARRAY_INDEX].size() / 3.0)]
		for level in lod.get_surface_lod_count(i):
			counts.append(int(lod.get_surface_lod_indices(i, level).size() / 3.0))
		print("LOD triangles ", lod.get_surface_name(i), " ", counts)
	return lod.get_mesh()


func _map(key: String) -> ImageTexture:
	var image := Image.load_from_file(ProjectSettings.globalize_path(IN + "maps/%s.png" % key))
	var normal := key == "normal"
	var draft := OS.get_cmdline_user_args().has("--draft")
	while image.get_width() > (1024 if draft else int(SIZE[key])):
		# through the mipmaps, so averaged normals stay unit length
		image.generate_mipmaps(normal)
		var half := image.get_width() / 2
		image = Image.create_from_data(half, half, false, image.get_format(),
			image.get_data().slice(image.get_mipmap_offset(1), image.get_mipmap_offset(2)))
	var err := image.generate_mipmaps(normal)
	if err == OK and not draft:
		err = image.compress_from_channels(Image.COMPRESS_BPTC, Image.USED_CHANNELS_RGB)
	assert(err == OK)
	print("Map ", key, " ", image.get_size(), " ", image.get_data_size(), " bytes")
	return ImageTexture.create_from_image(image)


func _surface(key: String, maps: Dictionary) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.resource_name = "Okafor " + key
	m.albedo_texture = maps.color
	m.metallic = 1.0
	m.metallic_texture = maps.orm
	m.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
	m.roughness_texture = maps.orm
	m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	m.ao_enabled = true
	m.ao_texture = maps.orm
	m.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	m.normal_enabled = true
	m.normal_texture = maps.normal
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if key == "suit":
		m.emission_enabled = true
		m.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
		m.emission = Color.WHITE
		m.emission_texture = maps.glow
		m.emission_energy_multiplier = 3.0
	else:
		# hard coat over the tint: a second, sharper highlight
		m.metallic_specular = 0.9
		m.clearcoat_enabled = true
		m.clearcoat = 0.8
		m.clearcoat_roughness = 0.03
	return m


## The game's own VK-9, by reference: a new gun model shows up here by itself.
func _carry(model: Node3D, skeleton: Skeleton3D) -> void:
	var mount := BoneAttachment3D.new()
	mount.name = "Weapon"
	skeleton.add_child(mount)
	mount.owner = model
	mount.bone_name = "Weapon"
	var gun: Node3D = (load(GUN) as PackedScene).instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE)
	mount.add_child(gun)
	gun.owner = model
	model.set_editable_instance(gun, true)
	gun.get_node("Arms").visible = false
	(gun.get_node("Gun/Magazine") as Node3D).transform = gun.get_meta("mag")
	for part: MeshInstance3D in gun.get_node("Gun").find_children("*", "MeshInstance3D", true, false):
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON


func _clips(rig: Dictionary) -> AnimationLibrary:
	var blob := FileAccess.get_file_as_bytes(IN + "clips.bin")
	var library := AnimationLibrary.new()
	for clip: String in rig.clips:
		var src: Dictionary = rig.clips[clip]
		var a := Animation.new()
		a.length = src.length
		a.step = 1.0 / rig.fps
		if src.loop:
			a.loop_mode = Animation.LOOP_LINEAR
		var q := _part(blob, src.q).to_float32_array()
		var bones: int = rig.bones.size()
		var frames := int(q.size() / 4.0 / bones)
		for i in bones:
			var path := NodePath("Skeleton3D:" + rig.bones[i].name)
			var t := a.add_track(Animation.TYPE_ROTATION_3D)
			a.track_set_path(t, path)
			for f in frames:
				var k := 4 * (f * bones + i)
				a.rotation_track_insert_key(t, a.length * f / (frames - 1), Quaternion(q[k], q[k + 1], q[k + 2], q[k + 3]).normalized())
			if rig.bones[i].name in ["Root", "Hips", "Weapon"]:
				var at := _part(blob, src[{"Root": "root", "Hips": "hips", "Weapon": "gun"}[rig.bones[i].name]]).to_vector3_array()
				t = a.add_track(Animation.TYPE_POSITION_3D)
				a.track_set_path(t, path)
				for f in frames:
					a.position_track_insert_key(t, a.length * f / (frames - 1), at[f])
		library.add_animation(clip, a)
	return library
