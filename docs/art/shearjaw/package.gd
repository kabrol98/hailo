## Import without the project asset database. Keep all maps and clips inside the scene.
extends SceneTree

const BASE := "res://build/shearjaw/Shearjaw"
const FPS := 48.0
const FRAMES := {
	"Idle": 168, "Walk": 28, "Run": 18, "Gather": 18, "Shoot": 24, "Swipe": 24, "Hit": 16,
	"Leap": 30, "Land": 22, "Pounce": 96, "Alert": 72, "Death": 48,
	"Guard": 96, "Rake": 24, "Ambush": 130,
}
const LOOPS := ["Idle", "Walk", "Run", "Gather", "Guard"]


func _initialize() -> void:
	_build.call_deferred()


func _build() -> void:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err := doc.append_from_file(ProjectSettings.globalize_path(BASE + ".glb"), state)
	if err != OK:
		push_error(error_string(err))
		quit(1)
		return
	# A constant channel can still undo a previous action. In particular,
	# Idle releases the recoil slide and Land resets both sides of the ribs.
	# Stripping those tracks lets the last pose leak across a clip switch.
	var model := doc.generate_scene(state, 2.0 * FPS, true, false)
	model.name = "Shearjaw"
	root.add_child(model)
	var skeleton: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	var player: AnimationPlayer = model.find_children("*", "AnimationPlayer", true, false)[0]
	var part: MeshInstance3D = model.find_children("*", "MeshInstance3D", true, false)[0]
	_prepare_mesh(part, skeleton)
	model.set_meta("released_spitter", _released_mesh(part, skeleton))
	_attach_muzzle(model, skeleton)
	for clip in LOOPS:
		player.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	player.play("Idle")
	player.seek(0.0, true)
	player.pause()
	var packed := PackedScene.new()
	err = packed.pack(model)
	if err == OK:
		err = ResourceSaver.save(packed, BASE + ".scn", ResourceSaver.FLAG_COMPRESS)
	model.free()
	if err != OK:
		push_error("Could not save scene. " + error_string(err))
		quit(1)
		return
	var saved: PackedScene = ResourceLoader.load(BASE + ".scn", "", ResourceLoader.CACHE_MODE_IGNORE_DEEP)
	model = saved.instantiate()
	root.add_child(model)
	_verify(model)
	model.free()
	print("SHEARJAW OK")
	quit()


func _prepare_mesh(part: MeshInstance3D, skeleton: Skeleton3D) -> void:
	var source := part.mesh
	var first: StandardMaterial3D = source.surface_get_material(0)
	var maps: Array[ImageTexture] = []
	# BPTC is for the desktop preview. The portable GLB keeps lossless PNGs.
	for texture in [first.albedo_texture, first.normal_texture, first.roughness_texture]:
		var image: Image = texture.get_image()
		var err := image.generate_mipmaps(texture == first.normal_texture)
		if err == OK and not OS.get_cmdline_user_args().has("--uncompressed"):
			err = image.compress_from_channels(Image.COMPRESS_BPTC, Image.USED_CHANNELS_RGB)
		if err != OK:
			push_error("Could not prepare texture. " + error_string(err))
			return
		maps.append(ImageTexture.create_from_image(image))
		print("Map ", maps.size(), " size ", image.get_size(), " bytes ", image.get_data_size())
	var lod := ImporterMesh.new()
	for i in source.get_surface_count():
		var mat: StandardMaterial3D = source.surface_get_material(i)
		mat.albedo_texture = maps[0]
		mat.normal_texture = maps[1]
		mat.roughness_texture = maps[2]
		mat.metallic_texture = maps[2]
		mat.ao_texture = maps[2]
		mat.ao_enabled = true
		mat.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		if mat.emission_enabled:
			mat.emission_texture = maps[0]
		lod.add_surface(Mesh.PRIMITIVE_TRIANGLES, source.surface_get_arrays(i), [], {}, mat, mat.resource_name)
	# ImporterMesh expects the rest-to-bind transform of every skin entry.
	var poses: Array[Transform3D] = []
	for i in part.skin.get_bind_count():
		var bone := skeleton.find_bone(part.skin.get_bind_name(i))
		if bone < 0:
			bone = part.skin.get_bind_bone(i)
		assert(bone >= 0)
		poses.append(skeleton.get_bone_global_rest(bone) * part.skin.get_bind_pose(i))
	lod.generate_lods(25.0, 60.0, poses)
	for s in lod.get_surface_count():
		var counts := [int(source.surface_get_array_index_len(s) / 3.0)]
		for level in lod.get_surface_lod_count(s):
			counts.append(int(lod.get_surface_lod_indices(s, level).size() / 3.0))
		if s == 0:
			assert(counts.size() >= 4 and counts.min() < 10000)
		print("LOD triangles ", s, " ", counts)
	part.mesh = lod.get_mesh()


## The dropped prop comes from the two rigid gun bones. Share the textures
## with the body and leave the living creature at one mesh and three surfaces.
func _released_mesh(part: MeshInstance3D, rig: Skeleton3D) -> ArrayMesh:
	var binds := {}
	for i in part.skin.get_bind_count():
		var name_ := part.skin.get_bind_name(i)
		if name_.is_empty():
			name_ = rig.get_bone_name(part.skin.get_bind_bone(i))
		if name_ in [&"Barrel", &"Cradle"]:
			binds[i] = true
	assert(binds.size() == 2)
	var prop := ArrayMesh.new()
	var center := Vector3(0.148, 1.151, 0)
	for surface in part.mesh.get_surface_count():
		var source := part.mesh.surface_get_arrays(surface)
		var bones: PackedInt32Array = source[Mesh.ARRAY_BONES]
		var positions: PackedVector3Array = source[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = source[Mesh.ARRAY_NORMAL]
		var tangents: PackedFloat32Array = source[Mesh.ARRAY_TANGENT]
		var uv: PackedVector2Array = source[Mesh.ARRAY_TEX_UV]
		var indices: PackedInt32Array = source[Mesh.ARRAY_INDEX]
		assert(bones.size() == positions.size() * 4)
		var verts := PackedVector3Array()
		var axes := PackedVector3Array()
		var basis_data := PackedFloat32Array()
		var coords := PackedVector2Array()
		var faces := PackedInt32Array()
		var used := {}
		for i in range(0, indices.size(), 3):
			if not binds.has(bones[4 * indices[i]]):
				continue
			for j in 3:
				var old := indices[i + j]
				assert(binds.has(bones[4 * old]))
				if not used.has(old):
					used[old] = verts.size()
					verts.append(positions[old] - center)
					axes.append(normals[old])
					coords.append(uv[old])
					for k in 4:
						basis_data.append(tangents[old * 4 + k])
				faces.append(used[old])
		if verts.is_empty():
			continue
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = axes
		arrays[Mesh.ARRAY_TANGENT] = basis_data
		arrays[Mesh.ARRAY_TEX_UV] = coords
		arrays[Mesh.ARRAY_INDEX] = faces
		prop.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		prop.surface_set_material(prop.get_surface_count()-1, part.mesh.surface_get_material(surface))
	return prop


func _attach_muzzle(model: Node, skeleton: Skeleton3D) -> void:
	var mount := BoneAttachment3D.new()
	mount.name = "Slide"
	skeleton.add_child(mount)
	mount.owner = model
	mount.bone_name = "Barrel"
	var marker := Marker3D.new()
	marker.name = "Muzzle"
	mount.add_child(marker)
	marker.owner = model
	var bind := skeleton.get_bone_global_rest(skeleton.find_bone(mount.bone_name))
	# The authoring rig points down +X. The mouth of the brake is at X = 0.475 m.
	marker.transform = bind.affine_inverse() * Transform3D(
		Basis(Vector3.UP, -PI / 2), Vector3(0.478, 1.151, 0.0))


func _verify(model: Node) -> void:
	var parts := model.find_children("*", "MeshInstance3D", true, false)
	assert(parts.size() == 1)
	var mesh: Mesh = parts[0].mesh
	var pickup: ArrayMesh = model.get_meta("released_spitter")
	assert(pickup.get_surface_count() == 2)
	assert(pickup.surface_get_material(0) == mesh.surface_get_material(0))
	assert(pickup.surface_get_material(1) == mesh.surface_get_material(2))
	var size := pickup.get_aabb().size
	print("Released Spitter dimensions ", size)
	assert(size.x > 0.63 and size.x < 0.68 and size.y < 0.2 and size.z < 0.2)
	assert(mesh.get_surface_count() == 3)
	var first: StandardMaterial3D = mesh.surface_get_material(0)
	for i in mesh.get_surface_count():
		var mat: StandardMaterial3D = mesh.surface_get_material(i)
		assert(mat.albedo_texture == first.albedo_texture and mat.normal_texture == first.normal_texture)
		assert(mat.normal_enabled and mat.ao_enabled and mat.ao_texture == first.metallic_texture)
		assert(mat.roughness_texture == mat.metallic_texture and mat.emission_enabled == (i != 0))
		assert(mat.metallic_texture_channel == BaseMaterial3D.TEXTURE_CHANNEL_BLUE)
		assert(mat.roughness_texture_channel == BaseMaterial3D.TEXTURE_CHANNEL_GREEN)
		assert(mesh.surface_get_format(i) & Mesh.ARRAY_FORMAT_TANGENT)
	for texture in [first.albedo_texture, first.normal_texture, first.metallic_texture]:
		var pixels: Image = texture.get_image()
		assert(pixels.has_mipmaps() and pixels.get_width() >= 2048)
		assert(pixels.is_compressed() != OS.get_cmdline_user_args().has("--uncompressed"))
	var sk: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	var ap: AnimationPlayer = model.find_children("*", "AnimationPlayer", true, false)[0]
	assert(sk.get_bone_count() == 64 and ap.get_animation_list().size() == FRAMES.size())
	for clip in FRAMES:
		var anim := ap.get_animation(clip)
		assert(absf(anim.length * FPS - float(FRAMES[clip])) < 0.001)
		assert((anim.loop_mode == Animation.LOOP_LINEAR) == LOOPS.has(clip))
		assert(anim.get_track_count() == 3 * sk.get_bone_count(), "Incomplete pose in " + clip)
	var args := OS.get_cmdline_user_args()
	if not args.has("--take"):
		_verify_performance(sk, ap)
	if args.has("--take") or args.has("--compare"):
		_compare(sk, ap)
	# Compare every joint after entering the same pose from opposite ends
	# of the range of motion, including the muscle and tongue translations.
	for clip in FRAMES:
		var reference: Array[Transform3D] = []
		for prior in ["Alert", "Ambush"]:
			ap.play(prior)
			ap.seek((24.0 if prior == "Alert" else 77.0) / FPS, true)
			ap.play(clip)
			ap.seek(ap.current_animation_length * 0.37, true)
			for i in sk.get_bone_count():
				var pose := sk.get_bone_global_pose(i)
				if prior == "Alert":
					reference.append(pose)
				else:
					assert(reference[i].is_equal_approx(pose), "%s depends on previous pose at %s" % [clip, sk.get_bone_name(i)])
	assert(model.find_child("Muzzle", true, false) != null)
	print("Reloaded ", FRAMES.size(), " clips and ", sk.get_bone_count(), " bones")


func _verify_performance(sk: Skeleton3D, ap: AnimationPlayer) -> void:
	var fingers := {}
	var lids := {}
	ap.play("Idle")
	ap.seek(0.0, true)
	for i in sk.get_bone_count():
		var bone := sk.get_bone_name(i)
		if bone.begins_with("Digit") or bone.begins_with("Tip"):
			fingers[i] = sk.get_bone_pose_rotation(i)
		elif bone.begins_with("Upper") or bone.begins_with("Lower"):
			lids[i] = sk.get_bone_pose_rotation(i)
	assert(fingers.size() == 12 and lids.size() == 12)
	var jaw := sk.find_bone("Jaw")
	var closed := sk.get_bone_pose_rotation(jaw)
	for i in lids:
		var delay := int(sk.get_bone_name(i).substr(5, 1))
		ap.seek((54.0 - delay) / FPS, true)
		assert(lids[i].angle_to(sk.get_bone_pose_rotation(i)) > 0.24)
	ap.play("Pounce")
	ap.seek(42.0 / FPS, true)
	assert(rad_to_deg(closed.angle_to(sk.get_bone_pose_rotation(jaw))) > 28.0)
	for i in fingers:
		assert(fingers[i].angle_to(sk.get_bone_pose_rotation(i)) > 0.12)
	# These small translations are the first detail lost if the exporter
	# strips ostensibly static tracks or remaps the bind order.
	ap.play("Alert")
	for row in [["Flank.R", 19, 0.015], ["Ala.L", 19, 0.003], ["Gular", 24, 0.019]]:
		var id := sk.find_bone(row[0])
		ap.seek(float(row[1]) / FPS, true)
		assert(sk.get_bone_pose_position(id).distance_to(sk.get_bone_rest(id).origin) > row[2])
	ap.seek(30.0 / FPS, true)
	for name_ in ["Tongue", "Curl"]:
		var id := sk.find_bone(name_)
		assert(sk.get_bone_pose_rotation(id).angle_to(sk.get_bone_rest(id).basis.get_rotation_quaternion()) > 0.03)
	var barrel := sk.find_bone("Barrel")
	ap.play("Shoot")
	ap.seek(0.0, true)
	var initial := sk.get_bone_pose_position(barrel)
	ap.seek(7.0 / FPS, true)
	assert(absf(initial.distance_to(sk.get_bone_pose_position(barrel)) - 0.065) < 0.0001)
	ap.play("Idle")
	ap.seek(0.0, true)
	assert(initial.distance_to(sk.get_bone_pose_position(barrel)) < 0.00001, "Recoil leaked into Idle")
	print(fingers.size(), " finger joints, ", lids.size(), " lids and 65 mm of recoil")


## Compare three points per joint in game space. Artist takes can deliberately
## change timing within the clip, recoil or blinks. Their own evaluated poses
## are the source of truth for those channels.
func _compare(sk: Skeleton3D, ap: AnimationPlayer) -> void:
	var file := FileAccess.open("res://build/shearjaw/poses.bin", FileAccess.READ)
	assert(file)
	var version := file.get_pascal_string()
	assert(version == "Shearjaw 1")
	var names := file.get_pascal_string().split("\n")
	assert(names.size() == sk.get_bone_count())
	var ids := PackedInt32Array()
	var inverse: Array[Transform3D] = []
	for key in names:
		var id := sk.find_bone(key)
		assert(id >= 0 and not ids.has(id))
		ids.append(id)
		inverse.append(sk.get_bone_global_rest(id).affine_inverse())
	var stride := 3 * names.size() * 12
	var bind := file.get_buffer(stride).to_vector3_array()
	var count := 0
	var peak := 0.0
	var checked := {}
	ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	for _clip in FRAMES.size():
		var clip := file.get_pascal_string()
		assert(FRAMES.has(clip) and not checked.has(clip))
		checked[clip] = true
		ap.play(clip, 0.0)
		for f in 1 + 2 * int(FRAMES[clip]):
			var sample := file.get_buffer(stride).to_vector3_array()
			assert(sample.size() == bind.size())
			ap.seek(float(f) / (2.0 * FPS), true)
			for j in ids.size():
				var skin := sk.global_transform * sk.get_bone_global_pose(ids[j]) * inverse[j]
				for k in 3:
					var i := 3 * j + k
					var error := (skin * bind[i]).distance_to(sample[i])
					assert(error < 0.0002, "%s frame %d at %s differs by %.5f mm" % [clip, f, names[j], error * 1000])
					peak = maxf(peak, error)
			count += 1
	assert(file.get_position() == file.get_length())
	file.close()
	print("Verified %d poses from Blender, max deviation %.5f mm" % [count, 1000 * peak])
