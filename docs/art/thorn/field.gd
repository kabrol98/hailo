## Look development on the actual Jungle trail. Uses the playable rigs, original
## maps and level lighting. Paused animation samples are labelled by action.
extends SceneTree

const Factory = preload("res://scripts/enemy_factory.gd")
const Weapons = preload("res://scripts/weapons.gd")
const UP := Vector3.UP
const POSTS := {
	"trooper": [1.88, "Guard", 0.36, "Fire", 0.053],
	"bulwark": [2.8, "Slam", 0.323, "Slam", 0.5],
	"lancer": [2.25, "Charge", 1.23, "Fire", 0.074],
	"howler": [1.88, "Run", 0.167, "Howl", 0.28],
	"sentry": [2.55, "Idle", 0.276, "Spit", 0.055],
}
var args := OS.get_cmdline_user_args()
var main: Node
var folder: String
var forward := (Vector3(0, 0, 6) - Vector3(8, 0, -55)).normalized()
var cam: Camera3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(4129)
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
	paused = true
	var tod: String = main.settings.get_v("time_of_day")
	folder = ProjectSettings.globalize_path("res://build/thorn/field").path_join(tod)
	DirAccess.make_dir_recursive_absolute(folder)
	await _lineup()
	if not args.has("--lineup"):
		for kind: String in POSTS:
			await _study(kind)
		await _weapons()
	print("FIELD DONE ", tod)
	main.finish()


func _save(label: String, wait := 12) -> void:
	for i in wait:
		await RenderingServer.frame_post_draw
	var pixels := root.get_texture().get_image()
	var err := pixels.save_png(folder.path_join(label + ".png"))
	assert(err == OK, error_string(err))
	print(label, " ", pixels.get_size())


func _ground(at: Vector3) -> Vector3:
	return Vector3(at.x, main.arena.height_at(at.x, at.z), at.z)


func _place(kind: String, spot: Vector3, turn: float) -> CharacterBody3D:
	var actor := Factory.create(kind, 9)
	actor.player = main.player
	main.world.add_child(actor)
	actor.look_at_from_position(spot, spot + forward.rotated(UP, turn))
	actor.process_mode = Node.PROCESS_MODE_DISABLED
	actor.posture.active = false
	return actor


func _lineup() -> void:
	var center := _ground(Vector3(8, 0, -55) + forward * 22.3)
	var eye := _ground(center + forward * 10.5) + UP * 1.32
	cam.fov = 34
	cam.look_at_from_position(eye, center + UP * 1.13)
	var right := cam.global_basis.x
	var subjects := []
	for row in [
		["sentry", -4.71, -0.87, 0.9, "Spit", 0.069],
		["howler", -2.93, 0.6, 0.72, "Howl", 0.24],
		["trooper", -1.51, 0.22, 0.57, "Guard", 0.346],
		["bulwark", 0.48, -0.62, 0.19, "Idle", 0.74],
		["stalker", 2.18, 1.32, -0.91, "Guard", 0.6],
		["lancer", 4.44, -0.15, -0.76, "Charge", 0.71],
	]:
		var mark := _ground(center + right * float(row[1]) + forward * float(row[2]))
		var a := _place(row[0], mark, row[3])
		a.anim.play(row[4], 0.0)
		a.anim.seek(row[5], true)
		a.anim.pause()
		a.update_mesh(eye.distance_squared_to(mark))
		subjects.append(a)
	await _save("colony", 24)
	for a in subjects:
		a.free()


func _study(kind: String) -> void:
	var spec: Array = POSTS[kind]
	var h: float = spec[0]
	var mark := _ground(Vector3(8, 0, -55) + forward * 22.0)
	var actor := _place(kind, mark, 0.0)
	for i in 4:
		var clip: String = spec[1] if i == 0 else spec[3] if i == 1 else "Idle"
		var sample: float = spec[2] if i == 0 else spec[4] if i == 1 else 0.62
		var turn: float = [-0.64, 0.68, -2.52, 0.03][i]
		var range_m := 14.0 if i == 3 else h * 1.98
		var eye := _ground(mark + forward * range_m) + UP * (1.61 if i == 3 else 0.53 * h)
		cam.fov = 65 if i == 3 else 36.5
		cam.look_at_from_position(eye, mark + UP * h * 0.51)
		actor.look_at(mark + forward.rotated(UP, turn))
		actor.anim.play(clip, 0.0)
		actor.anim.seek(sample, true)
		actor.anim.pause()
		actor.update_mesh(eye.distance_squared_to(mark))
		var shot := clip in ["Fire", "Spit"]
		if actor.discharge:
			actor.discharge.expose(1.0 if clip == "Charge" else 0.0, 0.025 if shot else -1.0)
		actor.charge.emission_energy_multiplier = 5.6 if clip == "Charge" else 1.8
		await _save(kind + "-" + str(i))
	actor.free()


func _weapons() -> void:
	var player: CharacterBody3D = main.player
	player.visible = true
	player.global_position = _ground(Vector3(8, 0, -55) + forward * 7.0)
	player.look_at(player.global_position - forward)
	player.camera.current = true
	for id in ["repeater", "spore_launcher", "lance"]:
		player.weapons = [Weapons.new_state(id)]
		player.current = 0
		player.viewmodel.refresh(player.weapons, 0)
		for ads in [false, true]:
			player.aiming = ads
			for tick in 90:
				player.viewmodel.animate(player, 1.0 / 60.0)
			player.camera.fov = Weapons.DEFS[id].zoom if ads else 75
			await _save(id + ("-aim" if ads else "-hip"))
