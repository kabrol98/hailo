extends SceneTree
## Offline film driver. Walk the real capsule and fire the player's gun.
## The seal study holds the guards still to isolate the gate. The membrane
## take uses the same inputs with the guards active.
const Factory = preload("res://scripts/enemy_factory.gd")
const Drops = preload("res://scripts/weapon_pickup.gd")
var main: Node
var player: CharacterBody3D
var take := "trail"
var tick := 0
var frames: Array[Transform3D] = []
var fields := PackedFloat32Array()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(210)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--take="):
			take = arg.get_slice("=", 1)
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	main.waves.process_mode = Node.PROCESS_MODE_DISABLED
	player = main.player
	player.autobot = false
	player.scripted = true
	player.godmode = true
	for i in 12:
		await physics_frame
	while NavigationServer3D.map_get_iteration_id(main.world.get_world_3d().navigation_map) == 0:
		await physics_frame
	if not main.campaign:
		main.waves.wave = 1
		main.waves.in_wave = true
		Drops.on_wave_started(self, 1)
	else:
		print("CLOCK ", main.campaign.clock.t, " ", main.campaign.clock.phase)
	seed(210)
	match take:
		"trail":
			_start(Vector2(-47, 11.68), Vector2(-33, 9.7))
			await _roll()
			await _walk(Vector2(-40.8, 10.36), Vector2(-36.45, 10.7), 0.64)
			await _walk(Vector2(-34.4, 9.50), Vector2(-29.0, 9.7), 0.68)
			await _walk(Vector2(-31.5, 9.25), Vector2(-37.1, 11.03), 0.38)
			await _look(Vector2(-37, 11.0), 46, 1.86)
			await _look(Vector2(-21.0, 8.3), 64, 2.0)
			await _walk(Vector2(-19.8, 8.3), Vector2(-8.3, 7.2), 1.0)
			await _walk(Vector2(-12.6, 7.35), Vector2(-2.5, 6.5), 0.95)
			await _walk(Vector2(-4, 6.9), Vector2(0, 4.4), 0.79)
			await _walk(Vector2(0, 8.35), Vector2(0, 4.15), 0.54)
			await _look(Vector2(0, 4.1), 47, 1.84)
		"resupply":
			_start(Vector2(0.28, 8.22), Vector2(-0.32, 3.04))
			await _roll()
			# Let the painted lane catch the light, then use the actual rack.
			await _walk(Vector2(-0.29, 4.63), Vector2(0.06, 2.76), 0.57)
			await _look(Vector2(0.11, 2.09), 37, 0.03)
			await _walk(Vector2(0.25, 1.62), Vector2(-0.26, -0.32), 0.46, 0.15)
			await _walk(Vector2(-0.91, -3.59), Vector2(-1.6, -7.67), 0.54)
			await _look(Vector2(0.51, -7.67), 34, 1.53)
			await _walk(Vector2(-1.55, -6.04), Vector2(-1.55, -7.67), 0.45)
			await _look(Vector2(-1.55, -7.67), 48, 1.37)
			if player.interact_target == null or player.interact_target.rack_id != "marksman":
				push_error("No marksman rifle at the second bay")
				main.finish()
				return
			print("PROMPT ", tick, " ", player.interact_target.rack_id)
			player.in_interact = true
			await _advance()
			player.in_interact = false
			await _look(Vector2(-1.55, -7.67), 39, 1.34)
			if player.weapons[player.current].id != "marksman":
				push_error("Could not take the marksman rifle")
			print("EQUIPPED ", tick, " ", player.weapons[player.current].id)
			await _look(Vector2(5.6, -0.8), 62, 0.88)
			await _walk(Vector2(1.52, -2.69), Vector2(0, 4.25), 0.7)
			await _look(Vector2(0, 4.25), 37, 1.44)
		"creek", "bank":
			_start(Vector2(-34.0, 44.6), Vector2(-20, 46.0))
			await _roll()
			await _walk(Vector2(-23.6, 46.1), Vector2(-17.2, 46.5), 0.65)
			await _walk(Vector2(-20.1, 45.95), Vector2(-15.3, 38.1), 0.48)
			if take == "bank":
				await _walk(Vector2(-21.1, 41.5), Vector2(-24.7, 18.0), 0.64)
				await _walk(Vector2(-21.8, 39.7), Vector2(-25.9, 16.0), 0.38)
				await _look(Vector2(-17.0, 9.0), 65, 3.33)
			else:
				await _look(Vector2(-16.0, 15.7), 60, 2.3)
		"overlook":
			_start(Vector2(5, -61), Vector2(0, 4))
			await _roll()
			await _walk(Vector2(3.21, -38.2), Vector2(0, 4), 0.94)
			await _walk(Vector2(5, -61), Vector2(0, 4), 0.93)
			await _look(Vector2(0, 4), 42, 4.0)
		"crossing":
			_start(Vector2(-30, 68.1), Vector2(-18.0, 69.5))
			await _roll()
			await _walk(Vector2(-15.5, 69.22), Vector2(-3, 70.8), 0.72)
			await _look(Vector2(-8, 57), 61, 4.2)
		"pass":
			_start(Vector2(-96, 26), Vector2(-30, 14))
			await _roll()
			await _walk(Vector2(-77, 21.7), Vector2(-63.0, 17.2), 0.89)
			await _walk(Vector2(-67, 20.4), Vector2(-58, 18.6), 0.76)
			await _look(Vector2(-30, 14), 44, 3.6)
		"spire":
			_start(Vector2(66, -120), Vector2(132, -140))
			await _roll()
			await _look(Vector2(132, -140), 44, 13.5)
			await _walk(Vector2(83, -126), Vector2(132, -140), 0.81)
			await _look(Vector2(132, -140), 55, 14.0)
		"convoy":
			_start(Vector2(10.4, 146.0), Vector2(15, 98))
			await _roll()
			await _walk(Vector2(11.8, 133.2), Vector2(12, 126), 0.88)
			await _look(Vector2(12, 130), 39, 0.12)
			await _walk(Vector2(14.7, 120.2), Vector2(17.1, 113.7), 0.89)
			await _look(Vector2(24, 69), 33, 2.75)
		"lake":
			_start(Vector2(-85.4, 121.6), Vector2(-137, 130))
			await _roll()
			await _walk(Vector2(-95.1, 123.4), Vector2(-116, 125), 0.77)
			await _look(Vector2(-98, 125.3), 42, 0.06)
			await _walk(Vector2(-105.7, 123.5), Vector2(-109.3, 124), 0.72)
			await _look(Vector2(-152, 128), 61, 3.6)
		"precinct":
			_start(Vector2(15.1, 23.1), Vector2(-1, 0))
			await _roll()
			await _walk(Vector2(9.4, 21.8), Vector2(4.2, 17.3), 0.83)
			await _walk(Vector2(2.7, 18.2), Vector2(-3.0, 12.4), 0.73)
			await _look(Vector2(0, 3), 34, 2.4)
			await _walk(Vector2(3.15, 13.4), Vector2(4, 9.7), 0.81)
			await _walk(Vector2(7.05, 10.1), Vector2(7.21, 5), 0.88)
			await _walk(Vector2(7.3, 6.65), Vector2(4.9, 3.2), 0.77)
			await _look(Vector2(0, 3), 35, 2.54)
			await _walk(Vector2(0, 5.6), Vector2(-2.1, 3.3), 0.74)
			await _look(Vector2(0, 2.6), 32, 2.34)
		"arcade":
			_start(Vector2(43.1, -63.96), Vector2(44, -74.1))
			await _roll()
			await _walk(Vector2(42, -67.7), Vector2(44, -73), 0.74)
			await _look(Vector2(44, -74), 30, 3.77)
			await _walk(Vector2(40.35, -75), Vector2(44, -82), 0.81)
			await _walk(Vector2(40.1, -85.9), Vector2(44, -93), 0.73)
			await _look(Vector2(44, -94), 38, 1.76)
		"square":
			_start(Vector2(17.5, -109), Vector2(-1, -125))
			await _roll()
			await _walk(Vector2(12.3, -114.8), Vector2(1, -124), 0.78)
			await _walk(Vector2(6.6, -117.5), Vector2(0, -127), 0.69)
			await _look(Vector2(0, -127), 47, 5.91)
		"airlock":
			_start(Vector2(-6.4,21.43), Vector2(-2.14,14.23))
			await _roll()
			await _walk(Vector2(0.46,20.87), Vector2(0.55,16.97), 0.76)
			await _walk(Vector2(0.43,13.61), Vector2(0.35,-2), 0.82)
			await _walk(Vector2(-2.3,5.26), Vector2(-3.9,-2), 0.89)
			await _look(Vector2(0,-2), 52, 2.81)
			await _walk(Vector2(0.19,-3.421), Vector2(1.01,-9), 0.69)
		"hatchery":
			_start(Vector2(-108.1,111.2), Vector2(-122,116.4))
			await _roll()
			await _walk(Vector2(-116.57,113.18), Vector2(-125,119), 0.74)
			await _walk(Vector2(-121.32,110.61), Vector2(-127.67,111.25), 0.62)
			await _walk(Vector2(-125.72,113.27), Vector2(-130.76,115.47), 0.63)
			await _look(Vector2(-123.5,120.6), 68, 4.86)
			await _walk(Vector2(-125.6,118.13), Vector2(-126,125.7), 0.72)
		"clutch":
			_start(Vector2(-125.65,113.31), Vector2(-130.76,115.47))
			await _roll()
			await _look(Vector2(-123.5,120.6), 45, 4.86)
			await _walk(Vector2(-125.6,118.13), Vector2(-126,125.7), 0.712)
			await _walk(Vector2(-124.8,123.83), Vector2(-122.74,125.3), 0.77)
			# Keep this paired take inside the first four seconds. The next
			# hit can launch the player and change the final camera poses.
			await _look(Vector2(-121.22,118.83), 26, 2.57)
		"heart":
			_start(Vector2(-10.73,-121.02),Vector2(-1.7,-142.08))
			await _roll()
			await _walk(Vector2(-9.41,-132.22),Vector2(0,-148.2),0.88)
			await _walk(Vector2(-4.64,-138.91),Vector2(0.6,-150),0.84)
			await _look(Vector2(0.0,-150),75,8.39)
			await _walk(Vector2(-0.2,-138.12),Vector2(4.2,-149),0.72)
			await _look(Vector2(0.0,-150),49,5.82)
		"membrane", "seal":
			if take == "seal":
				print("CONTROL guards paused during gate study")
				_hold_guards()
			_start(Vector2(-124.78,34.48), Vector2(-125.2,61.6))
			await _roll()
			await _breach()
		"stalker", "lancer":
			_start(Vector2(-48.3, 11.42), Vector2(-32, 9.5))
			await _roll()
			await _encounter()
		_:
			push_error("Unknown route " + take)
			quit(1)
			return
	print("END TICK ", tick, " at ", player.global_position)
	print("CAMERA ", tick, " ", var_to_bytes([frames, fields]).hex_encode().sha256_text())
	print("ROUTE DONE ", take)
	main.finish()


func _ground(p: Vector2) -> Vector3:
	return Vector3(p.x, main.arena.height_at(p.x, p.y) + 0.03, p.y)


func _start(at: Vector2, aim: Vector2) -> void:
	player.global_position = _ground(at)
	player.velocity = Vector3.ZERO
	player.rotation.y = atan2(at.x - aim.x, at.y - aim.y)
	player.head.rotation.x = -0.043


func _roll() -> void:
	for i in 32:
		await physics_frame
	print("FIRST FRAME ", Engine.get_frames_drawn())
	for i in 32:
		await _advance()


func _advance() -> void:
	if take == "seal":
		_hold_guards()
	tick += 1
	await physics_frame
	frames.append(player.camera.global_transform)
	fields.append(player.camera.fov)
	if tick % 30 == 0:
		print("ROUTE ", tick, " ", player.global_position, " ", player.rotation.y, " ", player.head.rotation.x)


func _hold_guards() -> void:
	# Reinforcements can enter the zone after recording starts.
	for enemy in get_nodes_in_group("enemy"):
		enemy.process_mode = Node.PROCESS_MODE_DISABLED


func _face(at: Vector3, response: float) -> void:
	var delta: Vector3 = at - player.camera.global_position
	var yaw := atan2(-delta.x, -delta.z)
	var pitch := atan2(delta.y, Vector2(delta.x, delta.z).length())
	var angle := wrapf(yaw - player.rotation.y, -PI, PI)
	player.rotation.y += clampf(angle * response, -0.060, 0.060)
	player.head.rotation.x = lerpf(player.head.rotation.x, pitch, response)


func _walk(to: Vector2, toward: Vector2, pace: float, eye := 1.15) -> void:
	for i in 270:
		var step := (_ground(to) - player.global_position).slide(Vector3.UP)
		if step.length() < 0.19:
			return
		_face(_ground(toward) + Vector3.UP * eye, 0.08)
		var wish := player.basis.inverse() * step.normalized()
		player.in_move = Vector2(wish.x, wish.z) * pace
		await _advance()
	push_error("Blocked on approach to %s at %s" % [to, player.global_position])


func _look(at: Vector2, frames: int, h: float) -> void:
	player.in_move = Vector2.ZERO
	for j in frames:
		_face(_ground(at) + Vector3.UP * h, 0.098)
		await _advance()


func _encounter() -> void:
	var enemy := Factory.create(take, 1)
	enemy.player = player
	enemy.position = _ground(Vector2(-32.2, 9.42))
	enemy.rotation.y = atan2(enemy.position.x-player.position.x, enemy.position.z-player.position.z)
	main.world.add_child(enemy)
	main.waves.alive_count = 1
	enemy.died.connect(main.waves._on_enemy_died)
	var last := ""
	var shots := 0
	var landed := false
	var down := 0
	var target := enemy.global_position
	var drop: Node3D
	for i in 534:
		if not is_instance_valid(enemy) or not enemy.alive:
			player.in_fire = false
			player.in_fire_just = false
			down += 1
			if down == 2:
				for item in get_nodes_in_group("weapon_pickup"):
					if not item.rack:
						drop = item
						print("DROP ", tick, " ", item.state.id)
			if is_instance_valid(drop):
				target = target.lerp(drop.global_position, smoothstep(4, 43, down))
			if down > 110:
				break
		else:
			target = enemy.global_position + Vector3.UP * (0.82 if take == "stalker" else 1.08)
			var clip: String = enemy.anim.current_animation
			if clip != "" and clip != last:
				print("ACTION ", tick, " ", clip, " range ", snappedf(player.position.distance_to(enemy.position), 0.01))
				last = clip
			if take == "stalker" and enemy.landings > 0:
				landed = true
				target.y += 0.16
			shots = enemy.shots
			var trigger := i >= (216 if take == "stalker" else 194)
			player.in_fire_just = trigger and not player.in_fire
			player.in_fire = trigger
		_face(target, 0.23)
		await _advance()
	print("ATTACKS ", shots, " landed ", landed, " kills ", main.waves.kills, " pickup ", is_instance_valid(drop))
	if shots == 0 or (take == "stalker" and not landed) or main.waves.kills != 1 or not is_instance_valid(drop):
		push_error("Incomplete encounter " + take)
	elif OS.get_cmdline_user_args().has("--recover"):
		await _recover(drop)


func _recover(drop: Node3D) -> void:
	var id: String = drop.state.id
	var location := drop.global_position
	var prompt := false
	for i in 300:
		var step := (location - player.global_position).slide(Vector3.UP)
		if player.interact_target == drop and not prompt:
			print("PROMPT ", tick, " ", id, " distance ", snappedf(step.length(), 0.01))
			prompt = true
		if step.length() < 1.5:
			break
		_face(location + Vector3.UP * smoothstep(2.0, 18.0, step.length()) * 0.58, 0.12)
		var wish := player.basis.inverse() * step.normalized()
		player.in_move = Vector2(wish.x, wish.z) * (0.58 if step.length() < 3.8 else 1.0)
		await _advance()
	player.in_move = Vector2.ZERO
	for i in 57:
		_face(location, 0.13)
		await _advance()
	if player.interact_target != drop:
		push_error("No prompt for %s at %s from %s" % [id, location, player.position])
		return
	player.in_interact = true
	await _advance()
	player.in_interact = false
	await _look(Vector2(0, 4.2), 90, 1.63)
	if player.weapons[player.current].id != id:
		push_error("Could not equip " + id)
	print("EQUIPPED ", tick, " ", player.weapons[player.current].id)


# Fire on the two unshielded pylons powering the optional western pass.
# Wait for a real gate opening. A walk through the membrane is not scripted
# until the game has accepted the damage and released the collision.
func _breach() -> void:
	var membranes: Node = main.campaign.hazards.membranes
	var id := "hatchery_pass"
	for pylon in membranes.live_pylons(id):
		var target: Vector3 = pylon.global_position + Vector3.UP * 2.55
		for j in 762:
			if not is_instance_valid(pylon) or not pylon.is_alive():
				print("ACTION ", tick, " pylon down ", target)
				break
			_face(target,0.271)
			var fire := j >= 31
			player.in_aim = j > 22
			player.in_fire_just = fire and not player.in_fire
			player.in_fire = fire
			await _advance()
		player.in_fire = false
		player.in_fire_just = false
		player.in_aim = false
	if not membranes.is_open(id):
		push_error("Pylons still feeding " + id)
		return
	print("ACTION ", tick, " opened ", id)
	await _look(Vector2(-125,60),58,5.13)
	await _walk(Vector2(-125.3,49),Vector2(-125,65),1.0)
	await _walk(Vector2(-125.1,65.23),Vector2(-123.7,92),1.0)
