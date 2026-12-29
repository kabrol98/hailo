## Looks at the packed character in the running game's own light. Reads a list of
## shots (see look.py) and writes stills, or pipes them to ffmpeg as a film.
##   --plan=/abs/plan.json  [--scene=res://...]
extends SceneTree

const SPOT := Vector3(8, 0, -55)
var main: Node
var cam: Camera3D
var actor: Node3D
var forward := (Vector3(0, 0, 6) - Vector3(8, 0, -55)).normalized()


func _initialize() -> void:
	_run.call_deferred()


func _option(key: String, fallback := "") -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--" + key + "="):
			return arg.get_slice("=", 1)
	return fallback


func _run() -> void:
	seed(4129)
	var plan: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(_option("plan")))
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	main.waves.process_mode = Node.PROCESS_MODE_DISABLED
	main.player.autobot = false
	main.player.scripted = true
	if not main.game_started:
		main.start_game()
	for i in 12:
		await physics_frame
	main.hud.visible = false
	main.player.process_mode = Node.PROCESS_MODE_DISABLED
	main.player.visible = false
	cam = main.menu_cam
	cam.current = true
	actor = (load(_option("scene", "res://build/okafor/okafor.scn")) as PackedScene).instantiate()
	main.world.add_child(actor)
	var spot := SPOT + forward * 22.0
	spot.y = main.arena.height_at(spot.x, spot.z)
	# He faces the camera side of the clearing. Offsets below are in his space.
	forward = forward.rotated(Vector3.UP, deg_to_rad(float(plan.get("turn", 0))))
	actor.look_at_from_position(spot, spot + forward)
	if plan.has("over"):   # a clip that ends elsewhere: stand him where start and end are level
		var best := 9.0
		for i in 1600:
			var at := spot + Vector3((i % 40) * .5 - 10, 0, floorf(i / 40.0) * .5 - 10)
			var low := INF
			var high := -INF
			for k in 7:
				var q := at + actor.global_basis * Vector3(plan.over[0], 0, plan.over[2]) * (k / 6.0)
				var h: float = main.arena.height_at(q.x, q.z)
				low = minf(low, h)
				high = maxf(high, h)
			if high - low < best - .002:
				best = high - low
				actor.position = Vector3(at.x, main.arena.height_at(at.x, at.z), at.z)
		print("LOOK level within ", best, " at ", actor.position)
	var other: Node3D
	if plan.get("beside", "") != "":
		other = (load(plan.beside) as PackedScene).instantiate()
		main.world.add_child(other)
		var side := spot + actor.global_basis.x * 4.2 - forward * 1.5
		side.y = main.arena.height_at(side.x, side.z)
		other.look_at_from_position(side, side + forward.rotated(Vector3.UP, PI / 2.0))
	paused = true
	var player: AnimationPlayer = actor.get_node("AnimationPlayer")
	var pipe: FileAccess
	var encoder := {}
	var size := root.size
	if plan.has("film"):
		encoder = OS.execute_with_pipe(plan.ffmpeg, ["-nostdin", "-loglevel", "error", "-y", "-f", "rawvideo", "-pixel_format", "rgba",
			"-video_size", "%dx%d" % [size.x, size.y], "-framerate", str(int(plan.fps)), "-i", "pipe:0", "-c:v", "libx264",
			"-preset", "medium", "-crf", str(int(plan.get("crf", 20))), "-pix_fmt", "yuv420p", "-movflags", "+faststart", plan.film], true)
		pipe = encoder.stdio
	var label := Label.new()
	label.add_theme_font_size_override("font_size", 26)
	label.position = Vector2(24, 18)
	label.visible = plan.has("film")
	root.add_child(label)
	var first := true
	var home := actor.position
	if plan.has("wall"):   # something to lean on
		var wall := MeshInstance3D.new()
		var slab := BoxMesh.new()
		slab.size = Vector3(2.6, .82, .5)
		wall.mesh = slab
		var stone := StandardMaterial3D.new()
		stone.albedo_color = Color(.23, .22, .19)
		stone.roughness = .95
		wall.material_override = stone
		actor.add_child(wall)
		wall.position = Vector3(-.2, .36, float(plan.wall) + .25)
	for s: Dictionary in plan.shots:
		if s.has("along"):
			actor.position = home + forward * float(s.along)
			actor.position.y = main.arena.height_at(actor.position.x, actor.position.z)
		player.play(s.clip)
		player.seek(s.t, true)
		player.pause()
		label.text = s.get("label", "")
		cam.fov = s.fov
		var stand := Transform3D(actor.global_basis, home) if s.get("still", false) else actor.global_transform
		var eye := stand * Vector3(s.eye[0], s.eye[1], s.eye[2])
		eye.y = maxf(eye.y, main.arena.height_at(eye.x, eye.z) + 0.12)
		cam.look_at_from_position(eye, stand * Vector3(s.at[0], s.at[1], s.at[2]))
		for i in (40 if first else int(plan.get("settle", 6))):
			await RenderingServer.frame_post_draw
		first = false
		var image := root.get_texture().get_image()
		if pipe:
			image.convert(Image.FORMAT_RGBA8)
			pipe.store_buffer(image.get_data())
		else:
			image.save_png(s.out)
	if pipe:
		pipe.close()
		while OS.is_process_running(encoder.pid):
			OS.delay_msec(10)
	print("LOOK DONE ", plan.shots.size(), " ", size)
	main.finish()
