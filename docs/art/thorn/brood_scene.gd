## Pack brood_scene.py's tracks for the game, and check them on the real rig.
extends SceneTree

const IN := "res://build/brood/"
const OUT := "res://assets/cutscene/brood_wakes.res"


func _initialize() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(IN + "wakes.json"))
	var raw := FileAccess.get_file_as_bytes(IN + "wakes.bin").to_float32_array()
	var bones: Array = data.bones
	var frames := int(data.frames)
	assert(raw.size() == frames * bones.size() * 7)
	var model: Node3D = load("res://assets/thorn/brood_mother.scn").instantiate()
	var rig: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	var player: AnimationPlayer = model.find_child("AnimationPlayer", true, false)
	var path := String(player.get_animation("Idle").track_get_path(0)).get_slice(":", 0)
	var clip := Animation.new()
	clip.length = (frames - 1) / float(data.fps)
	var worst := 0.0
	for b in bones.size():
		var name: String = bones[b]
		var i := rig.find_bone(name)
		assert(i >= 0, name)
		var rest := rig.get_bone_rest(i).origin
		worst = maxf(worst, rest.distance_to(Vector3(data.rest[name][0], data.rest[name][1], data.rest[name][2])))
		var turn := clip.add_track(Animation.TYPE_ROTATION_3D)
		clip.track_set_path(turn, path + ":" + name)
		var moves := false
		for f in frames:
			var at := (f * bones.size() + b) * 7
			moves = moves or rest.distance_to(Vector3(raw[at], raw[at + 1], raw[at + 2])) > 0.0005
			clip.rotation_track_insert_key(turn, f / float(data.fps), Quaternion(raw[at + 3], raw[at + 4], raw[at + 5], raw[at + 6]).normalized())
		if moves:
			var slide := clip.add_track(Animation.TYPE_POSITION_3D)
			clip.track_set_path(slide, path + ":" + name)
			for f in frames:
				var at := (f * bones.size() + b) * 7
				clip.position_track_insert_key(slide, f / float(data.fps), Vector3(raw[at], raw[at + 1], raw[at + 2]))
	print("rest pose differs by at most %.5f m" % worst)
	assert(worst < 0.002)
	clip.optimize(0.002, 0.002, 4)
	clip.set_meta("beats", data.beats)
	clip.set_meta("mark", data.mark)
	clip.set_meta("floor", data.floor)
	clip.set_meta("crate", data.crate)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://assets/cutscene"))
	assert(ResourceSaver.save(clip, OUT, ResourceSaver.FLAG_COMPRESS) == OK)
	print("BROOD SCENE OK %.2f s, %d tracks, %d bytes" % [clip.length, clip.get_track_count(), FileAccess.get_file_as_bytes(OUT).size()])
	model.free()
	quit()
