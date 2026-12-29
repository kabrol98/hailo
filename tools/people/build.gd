extends SceneTree
## The people the cutscenes need besides soldiers, from Microsoft's Rocketbox
## avatars (MIT, assets/characters/people/LICENSE.md): smaller textures, one
## skeleton with plain bone names, one library of clips for everybody.
##
##   godot --headless --script res://tools/people/build.gd -- <folder> images
##   godot --headless --import
##   godot --headless --script res://tools/people/build.gd -- <folder> scenes
##
## <folder> holds the .fbx and .tga files of the avatars and clips below, from
## github.com/microsoft/Microsoft-Rocketbox.

const OUT := "res://assets/characters/people/"
## name: [avatar, prefix of its textures, body colour file]
const PEOPLE := {
	"jacket": ["Female_Adult_04", "f004"], "cardigan": ["Female_Adult_09", "f009"], "blazer": ["Female_Adult_14", "f017"],
	"sweater": ["Male_Adult_02", "m003"], "elder": ["Male_Adult_03", "m004"], "hoodie": ["Male_Adult_04", "m006"], "coat": ["Male_Adult_07", "m013"],
	"girl": ["Female_Child_02", "cf011"], "boy": ["Male_Child_01", "cm001"],
	"paramedic": ["Medical_Female_03", "f154"], "doctor": ["Medical_Male_03", "m153"],
}
## name: [file, from, seconds, how much of it, does it repeat]
const CLIPS := {
	"nervous_f": ["f_idle_nervous_01", 0.0, 12.0], "nervous_m": ["m_idle_nervous_01", 0.0, 12.0], "stand_f": ["f_idle_neutral_02", 0.0, 9.0], "stand_m": ["m_idle_neutral_01", 0.0, 9.0],
	"bag_f": ["f_hold_bag_idle_01", 0.0, 10.0], "bag_m": ["m_hold_bag_idle", 0.0, 10.0], "crouch": ["f_crouch_idle", 0.0, 6.0], "look_f": ["f_idle_look_around_01", 0.0, 9.0], "look_m": ["m_idle_look_around_01", 0.0, 9.0],
	"walk_f": ["f_walk_neutral_01", 0.0, 9.0], "walk_m": ["m_walk_neutral_01", 0.0, 9.0], "run_f": ["f_run_neutral_01", 0.0, 9.0], "run_m": ["m_run_neutral_01", 0.0, 9.0], "sit": ["f_sit_chair_idle_neutral_01", 0.0, 10.0],
}
## Hips of the skeleton the clips were made on.
const TALL := 0.96

var from := ""


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	from = args[0]
	if args[1] == "images":
		_images()
	else:
		_clips()
		for who: String in PEOPLE:
			_person(who)
	print("PEOPLE DONE")
	quit()


func _images() -> void:
	for who: String in PEOPLE:
		var p: String = PEOPLE[who][1]
		for part: Array in [["body_color", 1024], ["head_color", 512], ["opacity_color", 512], ["body_normal", 512], ["head_normal", 256]]:
			var file := ""
			for f in DirAccess.get_files_at(from):
				if f.begins_with("%s_%s" % [p, part[0]]) and f.ends_with(".tga") and not f.contains("- wr"):
					file = f
			if file == "":
				continue
			var img := Image.new()
			img.load_tga_from_buffer(FileAccess.get_file_as_bytes(from + "/" + file))
			img.resize(part[1], part[1], Image.INTERPOLATE_LANCZOS)
			var to := ProjectSettings.globalize_path("%s%s_%s" % [OUT, who, part[0]])
			if part[0] == "opacity_color":
				img.save_png(to + ".png")
			else:
				img.save_jpg(to + ".jpg", 0.86)


func _load(file: String) -> Node:
	var d := FBXDocument.new()
	var s := FBXState.new()
	d.append_from_file(from + "/" + file, s)
	return d.generate_scene(s, 30)


static func _plain(bone: String) -> String:
	return bone.replace("Bip01 ", "").replace("Bip02 ", "").replace("Bip01", "Root").replace("Bip02", "Root")


func _clips() -> void:
	var lib := AnimationLibrary.new()
	for c: String in CLIPS:
		var scene := _load(CLIPS[c][0] + ".max.fbx")
		var player: AnimationPlayer = scene.find_children("*", "AnimationPlayer", true, false)[0]
		var a: Animation = player.get_animation(player.get_animation_list()[0])
		var out := Animation.new()
		out.length = minf(a.length, CLIPS[c][2])
		out.loop_mode = Animation.LOOP_LINEAR
		var fps := 15.0 if not c.begins_with("run") and not c.begins_with("walk") else 30.0
		var from_root := Vector3.ZERO
		for t in a.get_track_count():
			var path := a.track_get_path(t)
			if path.get_subname_count() == 0 or str(path).contains("Nub") or str(path).contains("Eye") or str(path).contains("outh") or str(path).contains("Cheek") or str(path).contains("ip ") and false:
				continue
			var bone := _plain(path.get_subname(0))
			var kind := a.track_get_type(t)
			if kind == Animation.TYPE_POSITION_3D and bone != "Root":
				continue
			if not kind in [Animation.TYPE_POSITION_3D, Animation.TYPE_ROTATION_3D]:
				continue
			var n := out.add_track(kind)
			out.track_set_path(n, "Skeleton3D:" + bone)
			var steps := ceili(out.length * fps)
			for k in steps + 1:
				var at := minf(k / fps, out.length)
				if kind == Animation.TYPE_POSITION_3D:
					var v := a.position_track_interpolate(t, at)
					if k == 0:
						from_root = v
						out.set_meta("start", v)
					# walks on the spot: the scene moves whoever walks
					var gone := a.position_track_interpolate(t, out.length) - from_root
					var pace := gone * (at / out.length) if (c.begins_with("walk") or c.begins_with("run")) else Vector3.ZERO
					out.position_track_insert_key(n, at, v - Vector3(from_root.x, 0, from_root.z) - Vector3(pace.x, 0, pace.z))
					out.set_meta("pace", Vector3(gone.x, 0, gone.z) / out.length)
				else:
					out.rotation_track_insert_key(n, at, a.rotation_track_interpolate(t, at))
		out.optimize()
		out.compress()
		lib.add_animation(c, out)
		print("clip %s %.2f s, pace %s, hips %s" % [c, out.length, out.get_meta("pace", ""), out.get_meta("start", "")])
		scene.free()
	ResourceSaver.save(lib, OUT + "clips.res", ResourceSaver.FLAG_COMPRESS)


func _person(who: String) -> void:
	var scene := _load(PEOPLE[who][0] + ".fbx")
	var root := Node3D.new()
	root.name = who.capitalize()
	var rig: Skeleton3D = scene.find_children("*", "Skeleton3D", true, false)[0]
	for i in rig.get_bone_count():
		rig.set_bone_name(i, _plain(rig.get_bone_name(i)))
	var meshes := scene.find_children("*", "MeshInstance3D", true, false)
	rig.get_parent().remove_child(rig)
	for c in rig.get_children():
		if not c is MeshInstance3D:
			rig.remove_child(c)
			c.free()
	rig.name = "Skeleton3D"
	rig.owner = null
	root.add_child(rig)
	rig.owner = root
	for m: MeshInstance3D in meshes:
		if m.get_parent() != rig:
			m.get_parent().remove_child(m)
			rig.add_child(m)
		m.owner = root
		m.skeleton = NodePath("..")
		if m.skin != null:
			for b in m.skin.get_bind_count():
				if m.skin.get_bind_name(b) != &"":
					m.skin.set_bind_name(b, _plain(m.skin.get_bind_name(b)))
		for s in m.mesh.get_surface_count():
			var was: Material = m.mesh.surface_get_material(s)
			var part := "opacity" if was.resource_name.contains("opacity") else ("head" if was.resource_name.contains("head") else "body")
			var mat := StandardMaterial3D.new()
			mat.resource_name = part
			var colour := "%s%s_%s_color.%s" % [OUT, who, part, "png" if part == "opacity" else "jpg"]
			if ResourceLoader.exists(colour):
				mat.albedo_texture = load(colour)
			mat.roughness = 0.55 if part == "head" else 0.86
			mat.metallic_specular = 0.35
			if part == "opacity":
				mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
				mat.alpha_scissor_threshold = 0.45
				mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			else:
				var bumps := "%s%s_%s_normal.jpg" % [OUT, who, part]
				if ResourceLoader.exists(bumps):
					mat.normal_enabled = true
					mat.normal_texture = load(bumps)
			m.mesh.surface_set_material(s, mat)
			print("  %s %s: %s" % [who, was.resource_name, part])
	var player := AnimationPlayer.new()
	player.name = "AnimationPlayer"
	root.add_child(player)
	player.owner = root
	player.add_animation_library("", load(OUT + "clips.res"))
	root.set_meta("hips", rig.get_bone_global_rest(rig.find_bone("Root")).origin.y)
	var pack := PackedScene.new()
	pack.pack(root)
	ResourceSaver.save(pack, OUT + who + ".scn", ResourceSaver.FLAG_COMPRESS)
	print("person %s hips %.3f, %d meshes" % [who, root.get_meta("hips"), meshes.size()])
	scene.free()
	root.free()
