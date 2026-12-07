extends Node
## Fixed-camera stills for comparing visual changes (before / after, presets,
## time of day). Needs a real renderer (not --headless):
##   godot -- --autotest --godmode --views --shots=<dir> [--tod=night] [--preset=ultra]
## Saves view_<name>.png for each camera below, then quits.
## --only=bunker,trail limits it to those views ("fps" is the first-person one).

var main: Node
var fails := 0

## [name, camera position, look target]
const VIEWS := [
	["overview", Vector3(26.4, 27.0, 44.9), Vector3(0, 2, -2)],
	["bunker", Vector3(9.0, 2.2, 16.0), Vector3(0.0, 2.5, 0.0)],
	["trail", Vector3(-47, 1.9, 12), Vector3(-30, 2.5, 9)],
	["ruins", Vector3(-43, 3.0, -21), Vector3(-31, 2.5, -29)],
	["creek", Vector3(-22, 1.1, 40), Vector3(-5, 0.6, 45)],
	["crash", Vector3(18, 2.0, 22), Vector3(30, 2.5, 27)],
]
const SETTLE_FRAMES := 8


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


func _run() -> void:
	var dir: String = main._shot_dir
	var only: Array = []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = Array(a.get_slice("=", 1).split(","))
	main._shot_dir = ""   # disable the timed screenshot helper
	# frame_post_draw never fires without a renderer, so this would hang
	var why := ""
	if DisplayServer.get_name() == "headless":
		why = "needs a renderer; run it without --headless"
	elif dir == "" or not DirAccess.dir_exists_absolute(dir):
		why = "--shots=<dir> must name an existing directory (got '%s')" % dir
	if why != "":
		print("FAIL  views  (%s)" % why)
		main.test_finished(1)
		return
	main.autotest_limit = 1e9
	for i in 30:
		await get_tree().process_frame
	# first-person shot with the HUD, before freezing the world
	if only.is_empty() or only.has("fps"):
		await _settle(SETTLE_FRAMES)
		_save(dir, "fps")
	get_tree().paused = true
	main.hud.visible = false
	var cam: Camera3D = main.menu_cam
	cam.current = true
	cam.fov = 62.0
	for v in VIEWS:
		if not only.is_empty() and not only.has(v[0]):
			continue
		cam.global_position = v[1]
		cam.look_at(v[2], Vector3.UP)
		await _settle(SETTLE_FRAMES)
		_save(dir, v[0])
	print("VIEWS DONE: %d failure(s)" % fails)
	main.test_finished(fails)


func _settle(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw


func _save(dir: String, name: String) -> void:
	var img := get_viewport().get_texture().get_image()
	if img == null or img.is_empty():
		print("FAIL  view %s  (no image; views needs a renderer, not --headless)" % name)
		fails += 1
		return
	var err := img.save_png("%s/view_%s.png" % [dir, name])
	if err != OK:
		print("FAIL  view %s  (save_png to %s: %s)" % [name, dir, error_string(err)])
		fails += 1
		return
	print("saved view ", name)
