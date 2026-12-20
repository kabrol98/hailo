## Standalone entry for the character stage. No game state or waves are loaded.
extends SceneTree

const Viewer = preload("res://scripts/field_guide/viewer.gd")
const PATH := "res://build/shearjaw/"
var args := OS.get_cmdline_user_args()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var asset: PackedScene = load(PATH + "Shearjaw.scn")
	if not asset:
		push_error("Build the scene with reel.sh model.")
		quit(1)
		return
	root.title = "Shearjaw   /   Verdant Hold"
	root.content_scale_size = Vector2i(1600, 900)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	root.min_size = Vector2i(880, 540)
	root.msaa_3d = Viewport.MSAA_4X
	root.mesh_lod_threshold = 0.0
	var stage := Viewer.new()
	stage.model = asset.instantiate()
	root.add_child(stage)
	if args.has("--test") or args.has("--proof"):
		await _exercise(stage)
		print("SHEARJAW VIEWER OK")
		quit()


func _exercise(stage: Control) -> void:
	stage.running = false
	assert(stage.CLIPS.size() == stage.player.get_animation_list().size())
	var with_sound := DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(PATH + "audition"))
	for i in stage.CLIPS.size():
		stage.select_clip(i)
		stage.seek(stage.duration * 0.33)
		assert(absf(stage.playhead - stage.duration * 0.33) < 0.0001)
		assert(stage.player.assigned_animation == stage.CLIPS[i])
		assert(stage.camera.global_position.is_finite())
		if with_sound:
			var wav: AudioStreamWAV = stage.foley.stream
			var loop: bool = stage.player.get_animation(stage.CLIPS[i]).loop_mode == Animation.LOOP_LINEAR
			assert(wav and wav.stereo and wav.mix_rate == 44100)
			assert(absf(wav.get_length() - stage.duration - (0.0 if loop else 0.4)) < 0.0001)
			assert((wav.loop_mode == AudioStreamWAV.LOOP_FORWARD) == loop)
	for key in stage.PASSES:
		stage.set_finish(key)
		assert((stage.mesh.material_override == null) == (key == "Lit"))
	stage.set_finish("Lit")
	stage.select_clip(stage.CLIPS.find("Ambush"))
	var origin: Vector3 = stage.camera.global_position
	stage.seek(stage.duration)
	assert(absf(stage.camera.global_position.x - origin.x - 8.82625) < 0.001)
	stage.select_clip(stage.CLIPS.find("Pounce"))
	stage.seek(0.0)
	var start: Vector3 = stage.camera.global_position
	stage.seek(stage.duration)
	assert(absf(stage.camera.global_position.x - start.x - 4.0) < 0.001)
	stage.step(-1)
	assert(is_equal_approx(stage.playhead, 2.0 - 1.0 / 96.0))
	stage.step(1)
	assert(is_equal_approx(stage.playhead, 2.0))
	stage.change_view("Head")
	stage.change_view("Orbit")
	stage.toggle_turn()
	stage.toggle_turn()
	assert(not stage.turning)
	if not args.has("--proof"):
		return
	await RenderingServer.frame_post_draw
	# Send actual window events through the hit regions and keyboard paths.
	_click(stage.controls["Alert"].get_center())
	assert(stage.CLIPS[stage.index] == "Alert")
	_click(stage.controls["0.25"].get_center())
	assert(is_equal_approx(stage.rate, 0.25))
	_click(stage.controls["1.0"].get_center())
	_click(stage.controls["Seek"].get_center())
	assert(not stage.running and is_equal_approx(stage.playhead, 0.75))
	_key(KEY_RIGHT)
	assert(is_equal_approx(stage.playhead, 0.75 + 1.0 / 96.0))
	_key(KEY_H)
	assert(not stage.chrome)
	_key(KEY_H)
	_key(KEY_SPACE)
	assert(stage.chrome and stage.running)
	if with_sound:
		_click(stage.controls["Sound"].get_center())
		assert(stage.audible and stage.foley.playing)
		_click(stage.controls["0.5"].get_center())
		assert(stage.foley.pitch_scale == 0.5)
		_key(KEY_M)
		assert(not stage.audible and not stage.foley.playing)
		_click(stage.controls["1.0"].get_center())
	stage.running = false
	for key in stage.PASSES:
		_click(stage.controls[key].get_center())
		assert(stage.finish == key)
		for i in 5:
			await RenderingServer.frame_post_draw
		var capture := root.get_texture().get_image()
		assert(capture.save_png(ProjectSettings.globalize_path(PATH + "pass-" + key + ".png")) == OK)
	_key(KEY_D)
	assert(stage.finish == "Lit")
	for pose in [
		["Alert", 30, "Orbit", "viewer"],
		["Pounce", 43, "Profile", "viewer-leap"],
		["Idle", 14, "Head", "viewer-head"],
		["Alert", 30, "Head", "viewer-bite"],
		["Rake", 11, "Front", "viewer-rake"],
		["Ambush", 33, "Orbit", "viewer-sprint"],
		["Death", 47, "Orbit", "viewer-fall"],
		["Shoot", 7, "Back", "viewer-gun"],
		["Shoot", 5, "Orbit", "viewer-shot"],
		["Shoot", 6, "Head", "viewer-eject"]
	]:
		stage.select_clip(stage.CLIPS.find(pose[0]))
		stage.change_view(pose[2])
		stage.seek(float(pose[1]) / 48.0)
		for i in 8:
			await RenderingServer.frame_post_draw
		var pixels := root.get_texture().get_image()
		assert(pixels.save_png(ProjectSettings.globalize_path(PATH + pose[3] + ".png")) == OK)


func _click(at: Vector2) -> void:
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = at
		event.pressed = down
		root.push_input(event, true)


func _key(key: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.pressed = down
		root.push_input(event, true)
