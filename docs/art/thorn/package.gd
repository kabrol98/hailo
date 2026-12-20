## Same compact skin, range mesh and weapon extraction as the Stalker.
## Reopen the on-disk scene and check every joint against Blender before install.
extends "res://docs/art/shearjaw/package.gd"

const SAMPLE_RATE := 60.0


func _vector(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])


func _build() -> void:
	var args := OS.get_cmdline_user_args()
	var kind := ""
	var take := ""
	for arg in args:
		if arg.begins_with("--kind="):
			kind = arg.trim_prefix("--kind=")
		elif arg.begins_with("--take="):
			take = arg.trim_prefix("--take=")
	assert(kind in ["trooper", "bulwark", "howler", "lancer", "sentry", "brood_mother", "rime", "lancer_spire", "colossus", "spine"])
	var folder := "res://build/thorn/" + ("draft-" if args.has("--draft") else "") + kind + "/"
	if not take.is_empty():
		folder = take.trim_suffix("/") + "/"
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(folder + "art.json"))
	assert(data.kind == kind)
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var path: String = folder + data.name + ".glb"
	var err := doc.append_from_file(ProjectSettings.globalize_path(path), state)
	if err != OK:
		push_error(error_string(err))
		quit(1)
		return
	var model := doc.generate_scene(state, SAMPLE_RATE, true, false)
	model.name = data.name
	root.add_child(model)
	var skeleton: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	var player: AnimationPlayer = model.find_children("*", "AnimationPlayer", true, false)[0]
	var part: MeshInstance3D = model.find_children("*", "MeshInstance3D", true, false)[0]
	# glTF enumerates surfaces by first polygon, independent of slot number.
	var order := []
	for suffix in [" cuticle", " eyes", " signal"]:
		for i in part.mesh.get_surface_count():
			if part.mesh.surface_get_material(i).resource_name.ends_with(suffix):
				order.append(i)
	assert(order.size() == 3)
	var packed := PackedScene.new()
	var sockets: Dictionary = data.get("attachments", {})
	if not sockets.is_empty():
		packed.set_meta("parts", _separate(part, skeleton, sockets))
	_prepare_mesh(part, skeleton, model, order)
	if data.center != null:
		var center := _vector(data.center)
		var weapon := _released_mesh(part, skeleton, center)
		weapon.set_meta("reach", _vector(data.muzzle).x - center.x)
		packed.set_meta("weapon", weapon)
	if data.muzzle != null:
		_attach_muzzle(model, skeleton, _vector(data.muzzle), "Skull" if kind in ["sentry", "brood_mother"] else "Barrel")
	var frames := {}
	for clip: String in data.clips:
		frames[clip] = roundi(data.clips[clip] * SAMPLE_RATE)
		if clip in data.signals.loop:
			player.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	model.set_meta("motion", data.signals)
	player.play("Idle")
	player.seek(0.0, true)
	player.pause()
	var destination := folder + ("Game.scn" if game else "Studio.scn")
	err = packed.pack(model)
	if err == OK:
		err = ResourceSaver.save(packed, destination, ResourceSaver.FLAG_COMPRESS)
	model.free()
	if err != OK:
		push_error(error_string(err))
		quit(1)
		return
	var scene: PackedScene = ResourceLoader.load(destination, "", ResourceLoader.CACHE_MODE_IGNORE_DEEP)
	model = scene.instantiate()
	root.add_child(model)
	assert(model.find_children("*", "MeshInstance3D", true, false).size() == 1)
	skeleton = model.find_children("*", "Skeleton3D", true, false)[0]
	player = model.find_children("*", "AnimationPlayer", true, false)[0]
	part = model.find_children("*", "MeshInstance3D", true, false)[0]
	assert(skeleton.get_bone_count() == int(data.joints))
	assert(part.mesh.get_surface_count() == 3)
	assert(player.get_animation_list().size() == data.clips.size())
	assert(scene.has_meta("weapon") == (data.center != null))
	for joint in sockets:
		var piece: ArrayMesh = scene.get_meta("parts")[joint]
		assert(piece.get_surface_count() > 0 and piece.get_aabb().has_volume())
		for i in piece.get_surface_count():
			var mat: StandardMaterial3D = piece.surface_get_material(i)
			assert(mat.albedo_texture == part.mesh.surface_get_material(0).albedo_texture)

	if data.center != null:
		var prop: ArrayMesh = scene.get_meta("weapon")
		assert(prop.get_surface_count() >= 2 and prop.get_meta("support_points").size() > 6)
		assert(prop.get_meta("reach") > 0.4)
	if game:
		var near_mesh := part.mesh
		var far_mesh: ArrayMesh = model.get_meta("range_mesh")
		var shadow: ArrayMesh = model.get_meta("shadow_mesh")
		assert(near_mesh.surface_get_array_len(0) > far_mesh.surface_get_array_len(0))
		assert(far_mesh.get_surface_count() == 3 and shadow.get_surface_count() == 1)
		assert(far_mesh.surface_get_material(0) == near_mesh.surface_get_material(0))
	for clip: String in data.clips:
		assert(absf(player.get_animation(clip).length - data.clips[clip]) < 0.001)
	_compare(skeleton, player, folder + "poses.bin", frames, SAMPLE_RATE, 1)
	model.free()
	print("THORN OK ", kind, " ", data.name, " ", FileAccess.get_file_as_bytes(destination).size(), " bytes")
	quit()


## Extract breakable targets once, before simplifying. Their original colliders
## own visibility, pulse and breakage. An intact duplicate must never remain in
## a skinned LOD after the player destroys a part.
func _separate(part: MeshInstance3D, rig: Skeleton3D, sockets: Dictionary) -> Dictionary:
	var pieces := {}
	for joint: String in sockets:
		pieces[joint] = _released_mesh(part, rig, _vector(sockets[joint]), [StringName(joint)])
	var cut := {}
	for i in part.skin.get_bind_count():
		var joint := part.skin.get_bind_name(i)
		if joint.is_empty():
			joint = rig.get_bone_name(part.skin.get_bind_bone(i))
		if sockets.has(String(joint)):
			cut[i] = true
	assert(cut.size() == sockets.size())
	var body := ArrayMesh.new()
	var faces := 0
	for i in part.mesh.get_surface_count():
		var arrays := part.mesh.surface_get_arrays(i)
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var triangles: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var kept := PackedInt32Array()
		for k in range(0, triangles.size(), 3):
			if cut.has(bones[4 * triangles[k]]):
				faces += 3
				continue
			for j in 3:
				kept.append(triangles[k + j])
		assert(not kept.is_empty())
		arrays[Mesh.ARRAY_INDEX] = kept
		body.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		body.surface_set_material(i, part.mesh.surface_get_material(i))
	for piece: Mesh in pieces.values():
		for i in piece.get_surface_count():
			faces -= piece.surface_get_array_index_len(i)
	assert(faces == 0)
	part.mesh = body
	return pieces
