## Try a baked take inside a separate field guide. Resource replacement lives
## in this process only. No change to the installed enemy or the player's saves.
extends SceneTree

const Guide = preload("res://scripts/field_guide/inspect.gd")
var take: PackedScene


func _initialize() -> void:
	_open.call_deferred()


func _open() -> void:
	var args := OS.get_cmdline_user_args()
	var folder := ""
	for arg in args:
		if arg.begins_with("--take="):
			folder = arg.trim_prefix("--take=")
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("art.json")))
	take = load(folder.path_join("Game.scn"))
	if not take or not data.has("take"):
		push_error("Choose the output folder of forge.sh bake")
		quit(1)
		return
	take.take_over_path("res://assets/thorn/%s.scn" % data.kind)
	var guide := Guide.new()
	guide.args = PackedStringArray(["--subject=" + data.kind])
	root.add_child(guide)
	_select.call_deferred(guide, data, args.has("--test"))


func _select(guide: Guide, data: Dictionary, test: bool) -> void:
	var stage := guide.stage
	var index := stage.clips.find(data.take)
	if index < 0 or stage.kind != data.kind or stage.model.scene_file_path != take.resource_path:
		push_error("Couldn't select %s on the edited rig" % data.take)
		quit(1)
		return
	stage.select_clip(index)
	root.title = "%s   /   %s   /   Edited take" % [data.name, data.take]
	if test:
		stage.running = false
		stage.seek(stage.duration * 0.5)
		await process_frame
		assert(stage.player.assigned_animation == data.take)
		var probe := take.instantiate()
		assert(stage.mesh.mesh == probe.find_children("*", "MeshInstance3D", true, false)[0].mesh)
		probe.free()
		print("THORN PREVIEW OK ", data.kind, " ", data.take)
		quit()
