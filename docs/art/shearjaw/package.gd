## Import without the project asset database. Keep all maps and clips inside the scene.
extends SceneTree

const BASE := "res://build/shearjaw/Shearjaw"
const GAME := "res://build/shearjaw/Game.scn"
const REVIEW_ONLY := ["Swipe", "Pounce", "Alert", "Ambush"]
var game := OS.get_cmdline_user_args().has("--game")
const FPS := 48.0
const FRAMES := {
	"Idle": 168, "Walk": 28, "Run": 18, "Gather": 18, "Shoot": 24, "Swipe": 24, "Hit": 16,
	"Leap": 30, "Land": 22, "Pounce": 96, "Alert": 72, "Death": 48,
	"Guard": 96, "Rake": 24, "Ambush": 130,
}
const LOOPS := ["Idle", "Walk", "Run", "Gather", "Guard"]


func _initialize() -> void:
	_build.call_deferred()


static func load_sounds() -> Dictionary:
	var samples := {}
	var folder := ProjectSettings.globalize_path("res://build/shearjaw/sfx")
	if not DirAccess.dir_exists_absolute(folder):
		return samples
	for key in ["alert", "snarl", "bite", "step", "ready", "launch", "landing", "shale", "slash", "clack", "fire"]:
		var clip := AudioStreamWAV.load_from_file(folder.path_join(key + ".wav"))
		assert(clip and not clip.stereo and clip.get_length() > 0.05)
		samples[key] = clip
	return samples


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
	_prepare_mesh(part, skeleton, model)
	model.set_meta("released_spitter", _released_mesh(part, skeleton))
	if game:
		var sounds := load_sounds()
		assert(sounds.size() == 11)
		model.set_meta("sounds", sounds)
		for name_ in REVIEW_ONLY:
			player.get_animation_library("").remove_animation(name_)
	_attach_muzzle(model, skeleton)
	for clip in LOOPS:
		player.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	player.play("Idle")
	player.seek(0.0, true)
	player.pause()
	var destination := GAME if game else BASE + ".scn"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(destination.get_base_dir()))
	var packed := PackedScene.new()
	err = packed.pack(model)
	if err == OK:
		if game:
			# The HUD and the player's hands can need the weapon before
			# the first Stalker spawns. Share the exact same mesh.
			packed.set_meta("released_spitter", model.get_meta("released_spitter"))
		err = ResourceSaver.save(packed, destination, ResourceSaver.FLAG_COMPRESS)
	model.free()
	if err != OK:
		push_error("Could not save scene. " + error_string(err))
		quit(1)
		return
	var saved: PackedScene = ResourceLoader.load(destination, "", ResourceLoader.CACHE_MODE_IGNORE_DEEP)
	model = saved.instantiate()
	if game:
		assert(saved.get_meta("released_spitter") == model.get_meta("released_spitter"))
	root.add_child(model)
	_verify(model)
	model.free()
	print("SHEARJAW OK")
	quit()


func _prepare_mesh(part: MeshInstance3D, skeleton: Skeleton3D, model: Node, order := [0, 1, 2]) -> void:
	var source := part.mesh
	var first: StandardMaterial3D = source.surface_get_material(order[0])
	var maps: Array[ImageTexture] = []
	# Desktop textures. The portable GLB keeps the lossless originals.
	for texture in [first.albedo_texture, first.normal_texture, first.roughness_texture]:
		var image: Image = texture.get_image()
		if game and image.get_width() > 2048:
			if texture == first.normal_texture:
				# Let Godot renormalize the averaged normals.
				image.generate_mipmaps(true)
				var pixels := image.get_data().slice(image.get_mipmap_offset(1), image.get_mipmap_offset(2))
				image = Image.create_from_data(2048, 2048, false, image.get_format(), pixels)
			else:
				image.resize(2048, 2048, Image.INTERPOLATE_LANCZOS)
		var err := image.generate_mipmaps(texture == first.normal_texture)
		if err == OK and not OS.get_cmdline_user_args().has("--uncompressed"):
			err = image.compress_from_channels(Image.COMPRESS_BPTC, Image.USED_CHANNELS_RGB)
		if err != OK:
			push_error("Could not prepare texture. " + error_string(err))
			return
		maps.append(ImageTexture.create_from_image(image))
		print("Map ", maps.size(), " size ", image.get_size(), " bytes ", image.get_data_size())
	var lod := ImporterMesh.new()
	for i in order:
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
		var counts := [int(source.surface_get_array_index_len(order[s]) / 3.0)]
		for level in lod.get_surface_lod_count(s):
			counts.append(int(lod.get_surface_lod_indices(s, level).size() / 3.0))
		if s == 0:
			assert(counts.size() >= 4 and counts.min() < 10000)
		print("LOD triangles ", s, " ", counts)
	if game:
		part.mesh = _game_mesh(lod, [1, 0, 0])
		model.set_meta("range_mesh", _game_mesh(lod, [4, 3, 1]))
		# Eyes and the charge cell are enclosed by the skull and gun.
		# A cascade needs only their outer silhouette and the skin weights.
		model.set_meta("shadow_mesh", _game_mesh(lod, [4], true))
	else:
		part.mesh = lod.get_mesh()


## LOD index buffers alone still skin the entire source vertex buffer.
## Compact all levels against the same bind indices, UV seams and tangents.
func _game_mesh(lod: ImporterMesh, first_level: Array, shadow := false) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var channels := [Mesh.ARRAY_VERTEX, Mesh.ARRAY_BONES, Mesh.ARRAY_WEIGHTS]
	if not shadow:
		channels.append_array([Mesh.ARRAY_NORMAL, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TANGENT])
	for surface in first_level.size():
		var source := lod.get_surface_arrays(surface)
		var material := lod.get_surface_material(surface)
		var levels := {}
		var indices: PackedInt32Array = source[Mesh.ARRAY_INDEX]
		var start: int = first_level[surface]
		for i in lod.get_surface_lod_count(surface):
			if i < start:
				indices = lod.get_surface_lod_indices(surface, i).duplicate()
			else:
				levels[lod.get_surface_lod_size(surface, i)] = lod.get_surface_lod_indices(surface, i).duplicate()
		var lookup := PackedInt32Array()
		lookup.resize(source[Mesh.ARRAY_VERTEX].size())
		lookup.fill(-1)
		var order := PackedInt32Array()
		for buffer: PackedInt32Array in [indices] + levels.values():
			for j in buffer.size():
				var old := buffer[j]
				if lookup[old] < 0:
					lookup[old] = order.size()
					order.append(old)
				buffer[j] = lookup[old]
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_INDEX] = indices
		for k in channels:
			var stride := 4 if k in [Mesh.ARRAY_TANGENT, Mesh.ARRAY_BONES, Mesh.ARRAY_WEIGHTS] else 1
			var channel: Variant = source[k]
			var data: Variant = channel.slice(0, 0)
			data.resize(order.size() * stride)
			for j in order.size():
				for c in stride:
					data[stride * j + c] = channel[stride * order[j] + c]
			arrays[k] = data
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], levels)
		if not shadow:
			mesh.surface_set_material(surface, material)
		print("Game ", material.resource_name, " vertices ", order.size(), " triangles ", int(indices.size() / 3.0))
	return mesh


## The dropped prop comes from the two rigid gun bones. Share the textures
## with the body and leave the living creature at one mesh and three surfaces.
func _released_mesh(part: MeshInstance3D, rig: Skeleton3D, center := Vector3(0.148, 1.151, 0),
		joints := [&"Barrel", &"Cradle"]) -> ArrayMesh:
	var binds := {}
	for i in part.skin.get_bind_count():
		var name_ := part.skin.get_bind_name(i)
		if name_.is_empty():
			name_ = rig.get_bone_name(part.skin.get_bind_bone(i))
		if name_ in joints:
			binds[i] = true
	assert(binds.size() == joints.size())
	var prop := ArrayMesh.new()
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
	# Collision support in any direction is attained on the convex hull.
	# Store it now so the first impact never reads a render buffer back.
	if &"Cradle" in joints:
		var hull := prop.create_convex_shape()
		prop.set_meta("support_points", hull.points)
	return prop


func _attach_muzzle(model: Node, skeleton: Skeleton3D, point := Vector3(0.478, 1.151, 0.0), bone := "Barrel") -> void:
	var mount := BoneAttachment3D.new()
	mount.name = "Slide"
	skeleton.add_child(mount)
	mount.owner = model
	mount.bone_name = bone
	var marker := Marker3D.new()
	marker.name = "Muzzle"
	mount.add_child(marker)
	marker.owner = model
	var bind := skeleton.get_bone_global_rest(skeleton.find_bone(mount.bone_name))
	# The authoring rig points down +X.
	marker.transform = bind.affine_inverse() * Transform3D(
		Basis(Vector3.UP, -PI / 2), point)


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
	var clips := ap.get_animation_list()
	assert(sk.get_bone_count() == 64 and clips.size() == FRAMES.size() - (REVIEW_ONLY.size() if game else 0))
	if game:
		assert(model.get_meta("sounds").size() == 11 and mesh.surface_get_array_len(0) < 80000)
		var distant: ArrayMesh = model.get_meta("range_mesh")
		assert(distant.get_surface_count() == 3 and distant.surface_get_array_len(0) < 16000)
		var silhouette: ArrayMesh = model.get_meta("shadow_mesh")
		assert(silhouette.get_surface_count() == 1 and silhouette.surface_get_array_index_len(0) <= 30000)
		assert(silhouette.surface_get_format(0) & Mesh.ARRAY_FORMAT_BONES)
		for i in mesh.get_surface_count():
			assert(distant.surface_get_material(i) == mesh.surface_get_material(i))
	for clip in FRAMES:
		if game and clip in REVIEW_ONLY:
			continue
		var anim := ap.get_animation(clip)
		assert(absf(anim.length * FPS - float(FRAMES[clip])) < 0.001)
		assert((anim.loop_mode == Animation.LOOP_LINEAR) == LOOPS.has(clip))
		assert(anim.get_track_count() == 3 * sk.get_bone_count(), "Incomplete pose in " + clip)
	var args := OS.get_cmdline_user_args()
	if not game and not args.has("--take"):
		_verify_performance(sk, ap)
	if args.has("--take") or args.has("--compare"):
		_compare(sk, ap)
	# Compare every joint after entering the same pose from opposite ends
	# of the range of motion, including the muscle and tongue translations.
	var previous := ["Guard", "Leap"] if game else ["Alert", "Ambush"]
	for clip in clips:
		var reference: Array[Transform3D] = []
		for prior in previous:
			ap.play(prior)
			ap.seek(minf((24.0 if prior == previous[0] else 77.0) / FPS, ap.current_animation_length), true)
			ap.play(clip)
			ap.seek(ap.current_animation_length * 0.37, true)
			for i in sk.get_bone_count():
				var pose := sk.get_bone_global_pose(i)
				if prior == previous[0]:
					reference.append(pose)
				else:
					assert(reference[i].is_equal_approx(pose), "%s depends on previous pose at %s" % [clip, sk.get_bone_name(i)])
	assert(model.find_child("Muzzle", true, false) != null)
	print("Reloaded ", clips.size(), " clips and ", sk.get_bone_count(), " bones")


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
func _compare(sk: Skeleton3D, ap: AnimationPlayer, path := "res://build/shearjaw/poses.bin",
		frames := FRAMES, fps := FPS, steps := 2) -> void:
	var file := FileAccess.open(path, FileAccess.READ)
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
	for _clip in frames.size():
		var clip := file.get_pascal_string()
		assert(frames.has(clip) and not checked.has(clip))
		checked[clip] = true
		ap.play(clip, 0.0)
		for f in 1 + steps * int(frames[clip]):
			var sample := file.get_buffer(stride).to_vector3_array()
			assert(sample.size() == bind.size())
			ap.seek(float(f) / (steps * fps), true)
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
