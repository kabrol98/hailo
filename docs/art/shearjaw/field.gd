## Training encounter and pose checks. --game uses the shipping asset.
extends SceneTree

const Opponent = preload("res://scripts/shearjaw/stalker.gd")
const ContactAudit = preload("res://docs/art/shearjaw/contact_audit.gd")
const Drops = preload("res://scripts/weapon_pickup.gd")
const ASSET := "res://build/shearjaw/Shearjaw.scn"
const OUT := "res://build/shearjaw/field"
var main: Node
var asset: PackedScene
var sounds := {}
var folder: String
var args := OS.get_cmdline_user_args()
var start := Vector3(8, 0, -55)
var forward := (Vector3(0, 0, 6) - start).normalized()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	asset = load(Opponent.GAME_PATH if args.has("--game") else ASSET)
	if not asset:
		push_error("Build Shearjaw.scn with reel.sh first.")
		quit(1)
		return
	if not args.has("--game"):
		sounds = preload("res://docs/art/shearjaw/package.gd").load_sounds()
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	main.waves.process_mode = Node.PROCESS_MODE_DISABLED
	main.player.autobot = false
	main.player.scripted = not args.has("--duel")
	if not main.game_started:
		main.start_game()
	for i in 12:
		await physics_frame
	while NavigationServer3D.map_get_iteration_id(main.world.get_world_3d().navigation_map) == 0:
		await physics_frame
	var tod: String = main.settings.get_v("time_of_day")
	folder = ProjectSettings.globalize_path(OUT + ("-game" if args.has("--game") else "")).path_join(tod)
	DirAccess.make_dir_recursive_absolute(folder)
	if args.has("--contacts"):
		await _test_contacts()
	elif args.has("--duel") or args.has("--dueltest") or args.has("--smoke") or args.has("--record"):
		await _encounter()
	else:
		await _stills()
	if is_instance_valid(main):
		print("SHEARJAW FIELD OK ", tod)
		main.finish()


func _ground(p: Vector3) -> Vector3:
	return Vector3(p.x, main.arena.height_at(p.x, p.z), p.z)


func _save(frame_name: String) -> void:
	var pixels := root.get_texture().get_image()
	var err := pixels.save_png(folder.path_join(frame_name + ".png"))
	if err != OK:
		push_error(error_string(err))
		quit(1)


func _stills() -> void:
	main.player.process_mode = Node.PROCESS_MODE_DISABLED
	main.player.visible = false
	main.hud.visible = false
	paused = true
	var cam: Camera3D = main.menu_cam
	cam.current = true
	var model: Node3D
	var actor: Opponent
	var ap: AnimationPlayer
	var charge: StandardMaterial3D
	var discharge: Opponent.Discharge
	if args.has("--game"):
		actor = _spawn()
		model = actor
		ap = actor.anim
		charge = actor.charge
		discharge = actor.discharge
		actor.posture.active = false
	else:
		model = asset.instantiate()
		var part := Opponent.dress(model, main.settings.get_v("time_of_day"))
		charge = part.mesh.surface_get_material(2).duplicate()
		part.set_surface_override_material(2, charge)
		discharge = Opponent.Discharge.new()
		model.find_child("Muzzle", true, false).add_child(discharge)
		main.world.add_child(model)
		ap = model.find_child("AnimationPlayer", true, false)
	model.process_mode = Node.PROCESS_MODE_DISABLED
	var spot := _ground(start + forward * 2.4)
	for row in [
		["range", "Shoot", 4, 20.0, 1.62, 65.0, 0.0, 0.72],
		["sprint", "Run", 6, 6.0, 1.62, 65.0, 0.0, 0.72],
		["charge", "Shoot", 4, 6.0, 1.62, 65.0, 0.0, 0.72],
		["fire", "Shoot", 5.7, 6.0, 1.62, 65.0, 0.0, 0.72],
		["gather", "Gather", 6, 6.0, 1.62, 65.0, 0.0, 0.72],
		["leap", "Leap", 19, 3.51, 1.62, 65.0, 0.0, 1.3],
		["player", "Idle", 0, 2.24, 1.62, 65.0, 0.0, 0.7],
		["close", "Alert", 29, 3.06, 1.01, 31.5, -0.68, 0.625],
		["stalk", "Idle", 9, 3.04, 0.92, 32.0, -0.82, 0.63],
		["guard", "Guard", 20, 1.1, 1.62, 65.0, 0.0, 1.0],
		["swipe", "Swipe", 11, 3.0, 1.14, 34.0, 0.32, 0.64],
		["land", "Land", 6, 3.15, 0.74, 28.0, -0.81, 0.505]
	]:
		if not ap.has_animation(row[1]):
			assert(args.has("--game") and row[1] in ["Alert", "Swipe"])
			continue
		# Rotate the animal, keeping the camera on the open trail.
		var aim := forward.rotated(Vector3.UP, -float(row[6]))
		model.look_at_from_position(spot, spot + aim)
		if not actor:
			model.rotate_y(PI / 2)
		if row[1] == "Leap":
			var t := float(row[2]) / 48.0
			model.position.y += 5 * t - 8 * t * t
		ap.play(row[1])
		ap.seek(float(row[2]) / 48.0, true)
		ap.pause()
		var firing: bool = row[1] == "Shoot"
		charge.emission_energy_multiplier = 9.75 if firing else 3.25
		discharge.expose(1.0 if firing else 0.0, (float(row[2]) - 4.5) / 48.0 if firing else -1.0)
		var eye := _ground(spot + forward * float(row[3])) + Vector3.UP * float(row[4])
		cam.fov = row[5]
		cam.look_at_from_position(eye, spot + Vector3.UP * float(row[7]))
		if actor:
			actor.update_mesh(eye.distance_squared_to(spot))
		for i in 15:
			await RenderingServer.frame_post_draw
		_save(row[0])


func _spawn() -> CharacterBody3D:
	main.waves.wave += 1
	main.waves.in_wave = true
	Drops.on_wave_started(self, main.waves.wave)
	var enemy: Opponent
	if args.has("--game"):
		enemy = preload("res://scripts/enemy_factory.gd").create("stalker", 1)
	else:
		enemy = Opponent.new()
		enemy.asset = asset
		enemy.sounds = sounds
		enemy.tod = main.settings.get_v("time_of_day")
		enemy.setup("stalker", 1)
	enemy.player = main.player
	enemy.position = _ground(start + forward * 2.4) + Vector3.UP * 0.03
	enemy.rotation.y = atan2(-forward.x, -forward.z)
	main.world.add_child(enemy)
	main.waves.alive_count += 1
	enemy.died.connect(main.waves._on_enemy_died)
	return enemy


func _test_kill(opponent: CharacterBody3D, origin: Vector3) -> void:
	# Catch the three specimens running, in flight and at arm's length.
	match main.waves.kills:
		0:
			await create_timer(1.0, false, true).timeout
		1:
			while not opponent.airborne:
				await physics_frame
			await create_timer(0.22, false, true).timeout
			assert(opponent.airborne and opponent.velocity.y > 0.0)
		2:
			while opponent.landings == 0:
				await physics_frame
			await create_timer(0.4, false, true).timeout
	opponent.take_damage(250.0, "ballistic", origin)


## Fire recovery slows the Stalker from a run to a walk for 450 ms. Sweep
## every possible tick of the first shot to catch slips during the crossfade.
func _test_contacts() -> void:
	var player: CharacterBody3D = main.player
	var audit := ContactAudit.new()
	player.godmode = true
	var origin := _ground(start + forward * 18.0) + Vector3.UP * 0.025
	var plants := 0
	var peak := 0.0
	for tick in range(27, 47):
		player.global_position = origin
		player.velocity = Vector3.ZERO
		var enemy = _spawn()
		enemy.fire_cd = (tick - 0.3) / 60.0
		audit.watch(enemy)
		for i in 240:
			await physics_frame
			if enemy.landings:
				break
		assert(enemy.shots == 1 and enemy.landings == 1)
		await create_timer(0.32, false, true).timeout
		var pose = enemy.posture
		assert(pose.plants >= 8 and pose.max_slip < 0.001, "Foot slipped on shot tick %d" % tick)
		assert(pose.palm_samples >= 8 and pose.palm_error < 0.001, "Brace missed on tick %d" % tick)
		assert(pose.max_error < 0.002 and pose.max_adjustment < 0.18)
		plants += pose.plants
		peak = maxf(peak, pose.max_slip)
		enemy.take_damage(250.0, "ballistic", origin)
	audit.verify()
	print("SHEARJAW CONTACTS OK 20 approaches, ", plants, " plants, peak slip ", peak * 1000.0, " mm")


func _encounter() -> void:
	var player: CharacterBody3D = main.player
	var testing := args.has("--dueltest")
	var interactive := args.has("--duel") or testing
	var origin := _ground(start + forward * 18.0) + Vector3.UP * 0.025
	player.global_position = origin
	player.rotation.y = atan2(forward.x, forward.z)
	player.head.rotation.x = -0.052
	player.godmode = interactive
	if interactive:
		main.hud.show_banner("SHEARJAW", "Training encounter   •   God mode   •   Esc to pause", 3.0)
		while true:
			var opponent := _spawn()
			if testing:
				assert(player.godmode and main.waves.remaining() == 1)
				assert(player.global_position.is_equal_approx(origin))
				assert(opponent.gun.is_visible_in_tree() and not opponent.released)
				_test_kill(opponent, origin)
			await opponent.died
			var respawn := create_timer(3.1, false)
			if testing:
				assert(opponent.released and not opponent.gun.visible)
				assert(main.waves.remaining() == 0)
				var height := opponent.global_position.y
				await create_timer(1.0, false).timeout
				assert(not opponent.airborne)
				if main.waves.kills == 2:
					var fall := height - opponent.global_position.y
					assert(fall > 0.38)
					print("Interrupted leap fell ", fall, " m to the trail")
			await respawn.timeout
			if not is_instance_valid(player):
				return
			if testing:
				assert(not is_instance_valid(opponent))
				if main.waves.kills == 3:
					print("SHEARJAW DUEL OK three consecutive encounters")
					return
			player.global_position = origin
			player.velocity = Vector3.ZERO
			player.restock_all()
			player.rotation.y = atan2(forward.x, forward.z)
			player.head.rotation.x = -0.052
		return
	print("DUEL START FRAME ", Engine.get_frames_drawn())
	var enemy = _spawn()
	var seen := {}
	var muzzle_checked := false
	var skeleton: Skeleton3D = enemy.gun.get_parent()
	var barrel := skeleton.find_bone("Barrel")
	var in_battery := skeleton.get_bone_pose_position(barrel)
	var recoil := 0.0
	var start_shield: float = player.shield
	var previous := ""
	var clock := 0
	var down := 0
	for i in 420:
		await physics_frame
		var aim_height := 0.78
		if enemy.landings > 0:
			aim_height = lerpf(0.78, 1.03, smoothstep(10, 29, clock))
		if down > 0:
			# Take a short step back from the falling shoulders.
			player.in_move = Vector2(-0.24, 0.39) * smoothstep(1, 6, down) * (1.0 - smoothstep(15, 23, down))
			aim_height = lerpf(aim_height, -0.43, smoothstep(7, 40, down))
		var view: Vector3 = enemy.global_position + Vector3.UP * aim_height - player.camera.global_position
		if down > 0:
			# Follow the loose weapon just enough to keep the collapse in frame.
			view += (enemy.spent.global_position - enemy.global_position).slide(Vector3.UP) * (0.29 * smoothstep(8, 43, down))
		player.rotation.y = lerp_angle(player.rotation.y, atan2(-view.x, -view.z), 0.25)
		player.head.rotation.x = lerpf(player.head.rotation.x, atan2(view.y, Vector2(view.x, view.z).length()), 0.19)
		var clip: String = enemy.anim.current_animation
		if clip != "" and clip != previous:
			print("Opponent ", i, " ", clip, " range ", snappedf(view.length(), 0.01))
			seen[clip] = true
			previous = clip
		if enemy.slide.is_playing():
			recoil = maxf(recoil, skeleton.get_bone_pose_position(barrel).distance_to(in_battery))
		if i == 12:
			var local: Vector3 = enemy.to_local(enemy.gun_muzzle.global_position)
			print("Shot origin ", local)
			assert(local.y > 0.87 and local.z < -0.3)
			muzzle_checked = true
		if enemy.landings > 0:
			clock += 1
		# Drive the player's actual carbine, including recoil and hit checks.
		player.in_fire = clock >= 82 and enemy.alive
		player.in_fire_just = clock == 82
		if not enemy.alive:
			down += 1
		if down == 55:
			# The pickup must release the weapon without hiding the body.
			assert(enemy.released and not enemy.gun.visible and enemy.model.root.is_visible_in_tree())
			var rig: Skeleton3D = enemy.gun.get_parent()
			var head := rig.get_bone_global_pose(rig.find_bone("Skull")).origin
			assert(head.y < 0.55, "The death clip did not reach the ground")
			print("Visible collapse. Skull height ", head.y)
		if down > 80:
			break
	assert(muzzle_checked and enemy.shots > 0 and enemy.landings > 0)
	print("Support events ", enemy.steps, " ground samples ", enemy.posture.ground_samples,
		" max correction ", enemy.posture.max_adjustment, " residual ", enemy.posture.max_error)
	print("Planted ", enemy.posture.plants, " times, max horizontal slip ", enemy.posture.max_slip, " m")
	assert(enemy.posture.plants >= 8 and enemy.posture.max_slip < 0.001)
	assert(enemy.steps >= 5 and enemy.posture.ground_samples > 100)
	assert(enemy.posture.max_adjustment > 0.001 and enemy.posture.max_adjustment < 0.18)
	assert(enemy.posture.max_error < 0.002)
	assert(enemy.posture.eyes.size() == 6 and enemy.posture.peak_convergence > 0.12)
	assert(enemy.posture.peak_convergence < 0.208)
	print("Palm samples ", enemy.posture.palm_samples, " residual ", enemy.posture.palm_error, " m")
	assert(enemy.posture.palm_samples >= 8 and enemy.posture.palm_error < 0.001)
	print("Hit response ", rad_to_deg(enemy.posture.peak_recoil), " degrees")
	assert(enemy.posture.peak_recoil > 0.002 and enemy.posture.peak_recoil < 0.2)
	assert(enemy.posture.recoil.is_zero_approx())
	print("Recoil travel ", recoil, " m. Player shield ", start_shield, " to ", player.shield)
	assert(recoil > 0.04 and recoil < 0.067 and player.shield < start_shield)
	if DisplayServer.get_name() != "headless" and not enemy.sounds.is_empty():
		print("Spatial audio ", enemy.emitted.keys())
		for key in ["fire", "ready", "step", "launch", "landing", "slash", "clack"]:
			assert(enemy.emitted.has(key), "Missing spatial effect " + key)
	assert(down > 80 and main.waves.remaining() == 0)
	var prop: Opponent.Ejection = enemy.spent
	var clearance: float = (prop.global_position - enemy.global_position).slide(Vector3.UP).length()
	print("Spent Spitter ", clearance, " m from body, ", prop.bounces, " rebounds")
	assert(prop.settled and prop.bounces == 2 and clearance > 0.95 and clearance < 1.5)
	assert(player.interact_target == prop.get_parent())
	if args.has("--smoke"):
		# Use the same input as the E key and check the real weapon slot.
		var id: String = prop.get_parent().state.id
		player.in_interact = true
		await physics_frame
		player.in_interact = false
		await physics_frame
		assert(not is_instance_valid(prop) and player.weapons[player.current].id == id)
		if args.has("--game") and DisplayServer.get_name() != "headless":
			for frame in 32:
				await RenderingServer.frame_post_draw
			_save("equipped")
		print("Equipped dropped ", id)
	for clip in ["Run", "Gather", "Leap", "Land", "Guard", "Rake", "Death"]:
		assert(seen.has(clip), "Missing combat playback " + clip)
	print("SHEARJAW ENCOUNTER OK shots=", enemy.shots, " landings=", enemy.landings)
