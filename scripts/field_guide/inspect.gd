## Standalone entry point. Reads no campaign, achievement or preference data.
extends Node

const Gallery = preload("res://scripts/field_guide/gallery.gd")
var stage: Gallery
@onready var root := get_window()
var args := OS.get_cmdline_user_args()
var captures := ""


func _ready() -> void:
	_start.call_deferred()


func _start() -> void:
	root.title = "The Thorn    /    Verdant Hold"
	root.content_scale_size = Vector2i(1600, 900)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	root.min_size = Vector2i(880, 540)
	root.msaa_3d = Viewport.MSAA_4X
	root.mesh_lod_threshold = 0.0
	stage = Gallery.new()
	add_child(stage)
	for arg in args:
		if arg.begins_with("--subject="):
			for i in Gallery.CAST.size():
				if Gallery.CAST[i].kind == arg.get_slice("=", 1):
					stage.select_species(i)
		elif arg.begins_with("--proof="):
			captures = arg.trim_prefix("--proof=")
			DirAccess.make_dir_recursive_absolute(captures)
	if not captures.is_empty() or args.has("--test"):
		await _exercise()
		get_tree().quit()


func _exercise() -> void:
	var count := 0
	var components := 0
	stage.running = false
	for i in Gallery.CAST.size():
		stage.select_species(i)
		await get_tree().process_frame
		assert(stage.clips.size() == stage.player.get_animation_list().size())
		assert(stage.kind == Gallery.CAST[i].kind)
		assert(stage.clips.front() == "Idle")
		for j in stage.clips.size():
			stage.select_clip(j)
			var clip: String = stage.clips[j]
			assert(stage.player.assigned_animation == clip)
			assert(not stage.foley_events.is_empty())
			for cue: Array in stage.foley_events:
				assert(cue[0] < stage.duration and cue[1] is AudioStream)
			for fraction: float in [0.0, 0.333, 0.80, 1.0]:
				stage.seek(stage.duration * fraction)
				assert(is_equal_approx(stage.playhead, stage.duration * fraction))
				assert(stage.camera.global_transform.is_finite())
			stage.step(-1)
			assert(stage.playhead < stage.duration)
			stage.step(1)
			assert(is_equal_approx(stage.playhead, stage.duration))
			count += 1
		for key in Gallery.PASSES:
			stage.set_finish(key)
			assert((stage.mesh.material_override == null) == (key == "Lit"))
			for part in stage.pieces.values():
				assert(part.material_override == stage.mesh.material_override)
		stage.set_finish("Lit")
		stage.select_clip(0)
		stage.seek(0.41)
		components += stage.pieces.size()
		for key: String in stage.pieces:
			var part: MeshInstance3D = stage.pieces[key]
			assert(part.get_parent().get_bone_idx() >= 0)
			assert(part.global_transform.is_finite())
			assert(part.visible != key.begins_with("Core"))
		if not captures.is_empty():
			await _capture("full")
			stage.change_view("Head")
			await _capture("detail")
			stage.change_view("Orbit")
		if not stage.pieces.is_empty():
			_key(KEY_B)
			assert(stage.exposed)
			for key: String in stage.pieces:
				assert(stage.pieces[key].visible == (key == "Pearl" or key.begins_with("Core")))
			_key(KEY_B)
			assert(not stage.exposed)
		print("FIELD GUIDE %s   %d clips   %d parts" % [stage.kind, stage.clips.size(), stage.pieces.size()])
	_key(KEY_BRACKETRIGHT)
	assert(stage.number == 0)
	_key(KEY_DOWN)
	assert(stage.index == 1)
	_key(KEY_LEFT)
	_key(KEY_RIGHT)
	assert(is_equal_approx(stage.playhead, 1 / 60.0))
	_key(KEY_SPACE)
	_key(KEY_M)
	assert(stage.running and stage.audible)
	_key(KEY_H)
	assert(not stage.chrome)
	_key(KEY_H)
	_key(KEY_M)
	assert(stage.chrome and not stage.audible)
	if not captures.is_empty():
		await RenderingServer.frame_post_draw
		_click("lancer")
		await RenderingServer.frame_post_draw
		assert(stage.kind == "lancer")
		_click("Charge")
		_click("Seek")
		assert(not stage.running and stage.clips[stage.index] == "Charge")
		assert(is_equal_approx(stage.playhead, stage.duration * 0.5))
		_click("0.25")
		assert(is_equal_approx(stage.rate, 0.25))
		_click("Clay")
		assert(stage.finish == "Clay")
		await _capture("clay")
		_click("Hide")
		assert(not stage.chrome)
	print("FIELD GUIDE OK   %d specimens   %d clips   %d attachments" % [stage.CAST.size(), count, components])


func _capture(label: String) -> void:
	for _frame in 5:
		await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	var path := captures.path_join(stage.kind + "-" + label + ".png")
	if frame.save_png(path) != OK:
		push_error("Could not write " + path)


func _key(code: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.pressed = down
		root.push_input(event, true)


func _click(key: String) -> void:
	var point: Vector2 = stage.controls[key].get_center()
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = point
		event.pressed = down
		root.push_input(event, true)
