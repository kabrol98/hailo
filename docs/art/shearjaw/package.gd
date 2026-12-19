## Build and round-trip a standalone preview without touching game assets.
extends SceneTree

const BASE := "res://build/shearjaw/Shearjaw"


func _initialize() -> void:
    var doc := GLTFDocument.new()
    var state := GLTFState.new()
    var result := doc.append_from_file(ProjectSettings.globalize_path(BASE + ".glb"), state)
    if result != OK:
        quit(1)
        return
    var model := doc.generate_scene(state)
    root.add_child(model)
    var count := painted_surfaces(model, true)
    assert(count > 0)
    var packed := PackedScene.new()
    result = packed.pack(model)
    if result != OK or ResourceSaver.save(packed, BASE + ".scn", ResourceSaver.FLAG_COMPRESS) != OK:
        quit(1)
        return
    model.free()
    var saved: PackedScene = ResourceLoader.load(BASE + ".scn", "", ResourceLoader.CACHE_MODE_IGNORE_DEEP)
    model = saved.instantiate()
    root.add_child(model)
    assert(painted_surfaces(model, false) == count)
    var skel: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
    var player: AnimationPlayer = model.find_children("*", "AnimationPlayer", true, false)[0]
    assert(skel.get_bone_count() == 30)
    player.play(player.get_animation_list()[0])
    player.seek(0, true)
    var initial := {}
    for i in skel.get_bone_count():
        var bone := skel.get_bone_name(i)
        if bone.begins_with("Digit") or bone.begins_with("Tip"):
            initial[i] = skel.get_bone_pose_rotation(i)
    assert(initial.size() == 12)
    var jaw := skel.find_bone("Jaw")
    assert(jaw >= 0)
    var closed := skel.get_bone_pose_rotation(jaw)
    player.seek(20.0 / 24.0, true)
    assert(rad_to_deg(closed.angle_to(skel.get_bone_pose_rotation(jaw))) > 25)
    for i in initial:
        assert(initial[i].angle_to(skel.get_bone_pose_rotation(i)) > 0.15)
    print("SHEARJAW OK painted=", count, " finger joints=", initial.size())
    quit()


func painted_surfaces(model: Node, enable: bool) -> int:
    var count := 0
    for part in model.find_children("*", "MeshInstance3D", true, false):
        var mesh: Mesh = part.mesh
        for surface in mesh.get_surface_count():
            if mesh.surface_get_format(surface) & Mesh.ARRAY_FORMAT_COLOR:
                var mat: StandardMaterial3D = mesh.surface_get_material(surface)
                if enable:
                    mat.vertex_color_use_as_albedo = true
                if mat.vertex_color_use_as_albedo:
                    count += 1
    return count
