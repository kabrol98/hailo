extends SceneTree
## Fixed physics input, independent of the number of frames we encode.
const Factory = preload("res://scripts/enemy_factory.gd")
const Levels = preload("res://scripts/levels.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var fight := args.has("--fight")
	for arg in args:
		if arg.begins_with("--level=") and not Levels.has(arg.get_slice("=", 1)):
			push_error("Unknown level " + arg)
			quit(1)
			return
	var size := OS.get_environment("FILM_SIZE")
	var dimensions := Vector2i(int(size.get_slice("x", 0)), int(size.get_slice("x", 1)))
	root.size = dimensions
	var main: Node = load("res://main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	main.waves.process_mode = Node.PROCESS_MODE_DISABLED
	var player: CharacterBody3D = main.player
	player.autobot = false
	player.scripted = true
	for i in 30:
		await physics_frame
	var map: RID = main.world.get_world_3d().navigation_map
	while NavigationServer3D.map_get_iteration_id(map) == 0:
		await physics_frame
	if fight:
		for x in [-2, 2]:
			var enemy := Factory.create("lancer", 1)
			enemy.player = player
			var ahead := player.global_transform * Vector3(x, 0, -12)
			enemy.position = NavigationServer3D.map_get_closest_point(map, ahead) + Vector3.UP * 0.2
			main.world.add_child(enemy)
			main.waves.alive_count += 1
			enemy.died.connect(main.waves._on_enemy_died)
		player.scripted = false
		player.autobot = true
	else:
		physics_frame.connect(_walk.bind(player, player.rotation.y, Engine.get_physics_frames()))

	var fps := int(OS.get_environment("FILM_FPS"))
	var frames := fps * int(OS.get_environment("FILM_SECONDS"))
	var encoder := OS.execute_with_pipe(OS.get_environment("FILM_FFMPEG"), [
		"-nostdin", "-loglevel", "error", "-f", "rawvideo", "-pixel_format", "rgba",
		"-video_size", size, "-framerate", str(fps), "-i", "pipe:0",
		"-c:v", "libx264", "-threads", "4", "-preset", "veryfast",
		"-crf", "17" if fps == 60 else "23", "-pix_fmt", "yuv420p",
		"-movflags", "+faststart", OS.get_environment("FILM_OUTPUT")], true)
	if encoder.is_empty():
		push_error("Cannot start ffmpeg")
		quit(1)
		return
	var pipe: FileAccess = encoder.stdio
	for i in frames:
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		if image.get_size() != dimensions:
			image.resize(dimensions.x, dimensions.y, Image.INTERPOLATE_BILINEAR)
		image.convert(Image.FORMAT_RGBA8)
		if not pipe.store_buffer(image.get_data()):
			push_error("ffmpeg pipe failed")
			quit(1)
			return
	pipe.close()
	while OS.is_process_running(encoder.pid):
		OS.delay_msec(10)
	print("FILM DONE ", frames, " frames at ", player.global_position, " kills ", main.waves.kills)
	main.finish()


func _walk(player: CharacterBody3D, yaw: float, start: int) -> void:
	var tick := Engine.get_physics_frames() - start
	# Look around while walking straight through spawn doors. Pause clear
	# of scenery, then sweep the view instead of pressing into a wall.
	var angle := 0.6 * sin(tick / 90.0)
	player.rotation.y = yaw + angle
	var eye := player.global_position + Vector3.UP * 1.4
	var ahead := eye + Vector3.FORWARD.rotated(Vector3.UP, yaw) * 2.5
	var ray := PhysicsRayQueryParameters3D.create(eye, ahead, 1, [player.get_rid()])
	var clear := player.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()
	player.in_move = Vector2(0, -0.45).rotated(angle) if clear and tick < 240 else Vector2.ZERO
