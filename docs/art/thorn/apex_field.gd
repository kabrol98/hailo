## Phase studies on the actual five campaign maps. Freeze only the fight clock.
## Use --zone=<zone> --at=landing --tod=day and an empty campaign profile.
extends SceneTree

var main: Node
var boss: Node3D
var art: SkeletonModifier3D
var camera: Camera3D
var folder: String
var origin: Transform3D


func _initialize() -> void:
	_study.call_deferred()


func _study() -> void:
	seed(419)
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	main.player.autobot = false
	main.player.scripted = true
	if not main.game_started:
		main.start_game()
	for i in 12:
		await physics_frame
	for obj in main.campaign.by_id.values():
		if obj.kind == "apex":
			boss = obj.boss
	assert(boss != null and boss._art != null)
	art = boss._art
	boss.set_physics_process(false)
	main.hud.visible = false
	main.player.process_mode = Node.PROCESS_MODE_DISABLED
	main.player.visible = false
	camera = main.menu_cam
	camera.current = true
	var tod: String = main.settings.get_v("time_of_day")
	folder = ProjectSettings.globalize_path("res://build/thorn/apex").path_join(tod)
	DirAccess.make_dir_recursive_absolute(folder)
	origin = boss.global_transform
	print("FIELD ", art.kind, " ", origin)
	match art.kind:
		"brood_mother":
			await _brood()
		"rime":
			await _ice()
		"lancer_spire":
			await _desert()
		"colossus":
			await _hulk()
		"spine":
			await _city()
	print("APEX FIELD DONE ", art.kind)
	main.finish()


func _shot(label: String, eye: Vector3, target: Vector3, fov: float, clip := "Idle", seconds := 0.65) -> void:
	camera.fov = fov
	camera.look_at_from_position(origin * eye, origin * target)
	art.player.stop()
	art.player.play(clip, 0.0)
	art.player.seek(seconds, true)
	art.player.pause()
	for i in 12:
		await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var path := folder.path_join(art.kind + "-" + label + ".png")
	var err := image.save_png(path)
	assert(err == OK, error_string(err))
	print(label, " ", camera.global_position)


func _brood() -> void:
	await _shot("trail", Vector3(6, 1.65, -8.4), Vector3(0, 2.1, -0.35), 34)
	await _shot("flank", Vector3(-9, 1.75, -2.7), Vector3(0, 2.22, 0.11), 37, "Walk", 0.13)
	art.brood(1.0, 0, "stomp", 0.26, false, 0, 0.5)
	await _shot("stomp", Vector3(5.3, 1.7, -8.2), Vector3(0, 2.67, -1.9), 44, "Stomp", 0.51)
	for sac in boss.sacs:
		sac.visible = false
	art.brood(1.0, 0, "charge_windup", 0.2, true, 0, 0.7)
	await _shot("rush", Vector3(-3, 1.53, -7.7), Vector3(0, 1.97, -2.55), 40, "Run", 0.163)
	await _shot("face", Vector3(2.91, 2.14, -6.92), Vector3(0, 2.92, -3.41), 32, "Spit", 0.485)


func _ice() -> void:
	await _shot("trail", Vector3(4, 1.68, -9.3), Vector3(0, 2.28, 0), 32)
	boss.mode = "slam_windup"
	boss.mode_t = 0.35
	boss._animate(0.35, 0)
	await _shot("lift", Vector3(3.2, 1.74, -9.6), Vector3(0, 2.57, 0), 34, "Slam", 0.335)
	boss.mode = "slam_recover"
	boss._animate(0.44, 0)
	await _shot("slam", Vector3(-6.15, 1.64, -7.96), Vector3(0, 2.236, -0.31), 34, "Slam", 0.51)
	boss.mode = "walk"
	boss._animate(0.4, 0)
	for i in 4:
		boss.plates[i].visible = false
		boss.weak_points[i].bare(true)
	await _shot("cores", Vector3(0.23, 1.65, -8.73), Vector3(0, 2.28, 0), 34)
	await _shot("face", Vector3(-2.03, 2.95, -4.85), Vector3(0, 3.59, -0.84), 29)


func _desert() -> void:
	await _shot("shield", Vector3(10, 1.65, -22), Vector3(0, 7.91, 0), 46)
	var py: Node3D = boss.pylons[0]
	var pos := origin.affine_inverse() * py.global_position
	await _shot("pylon", pos + Vector3(4, 1.68, -6.7), pos + Vector3.UP * 2.31, 42)
	boss._shield.visible = false
	for link in boss._links:
		link.visible = false
	art.spire(1.0, 0, false, 0, 2.0, 0.0)
	await _shot("closed", Vector3(5, 1.72, -12), Vector3(0, 6.68, 0), 32)
	art.spire(1.0, 1, true, 0, 6.4, 0.8)
	await _shot("open", Vector3(5, 1.72, -12), Vector3(0, 6.68, 0), 32)
	await _shot("trail", Vector3(9, 1.73, -23.7), Vector3(0, 7.71, 0), 44)
	await _shot("face", Vector3(6, 11.0, -7.1), Vector3(0, 13.8, 0), 33)


func _city() -> void:
	origin = Transform3D(Basis.IDENTITY, boss.base())
	await _shot("trail", Vector3(29, 11, -24), Vector3(8, 13.3, 0), 49)
	await _shot("root", Vector3(-0.51, 6.638, -1.443), Vector3(6, 6.65, 0), 39)
	await _shot("crown", Vector3(-6.1, 21.69, -4.2), Vector3(5.141, 23.48, 3), 37)
	for i in 3:
		boss.roots[i].visible = false
		art.cut_root(i)
	boss.core.expose(true)
	art.spine(1.0, true, 0.0)
	await _shot("lash", Vector3(-4.8, 21.688, 0.3), Vector3(4.81, 23.51, 3), 46, "Lash", 1.026)
	await _shot("face", Vector3(-1, 21.9, 2.5), Vector3(4.1, 21.971, 3), 55)


func _hulk() -> void:
	await _shot("trail", Vector3(-6.9, 1.69, -23.5), Vector3(0, 7.11, 0), 47)
	await _shot("walk", Vector3(-14.2, 9.34, -23.35), Vector3(0, 7.52, 0), 44)
	await _shot("face", Vector3(4.1, 8.6, -13), Vector3(0.0, 10.1, -6.32), 38, "Spit", 0.17)
	await _shot("belly", Vector3(3.7, 1.65, -11), Vector3(0, 9, -2.51), 56)
	for i in 4:
		boss._broken[i] = true
		boss.knees[i].visible = false
	boss.mode = "exposed"
	boss._body_y = boss.DOWN_Y
	boss._animate(1.0)
	await _shot("fallen", Vector3(7.3, 1.71, -18.4), Vector3(0, 3.84, -1.75), 36)
