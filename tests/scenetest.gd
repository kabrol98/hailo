extends Node
## Cutscenes (scripts/cutscene/), each from where the game starts it: a zone's
## opening, its boss's, and on the Hulk the last three.
##   tools/test.sh --only='^scenetest'
## Checks: each plays when it should and once only; the world, her and the clock
## stand still meanwhile; the game gets back its camera, HUD, player, light,
## crate and boss; holding interact skips.
##
## To see them: SCENE_SHOTS=<dir> saves a still a second (needs --embedded, as
## in tools/shots.sh). SCENE_ONLY=<name> plays that one alone and stops.
## SCENE_GUNS=1 puts another gun in hand for each still, SCENE_GUNS=sidearm,maw those.

const Cutscene = preload("res://scripts/cutscene/scene.gd")
const Weapons = preload("res://scripts/weapons.gd")

var main: Node
var fails := 0
var camp: Node
var player: Node3D
var shots := OS.get_environment("SCENE_SHOTS")


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


func _check(label: String, ok: bool, detail := "") -> void:
	print("%s  %s%s" % ["PASS" if ok else "FAIL", label, "  (%s)" % detail if detail != "" else ""])
	if not ok:
		fails += 1


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _done() -> void:
	Cutscene.forced = false
	print("SCENETEST DONE: %d failure(s)" % fails)
	main.test_finished(fails)


func _playing() -> bool:
	return main.state == "cutscene"


## Wait for scene `id` to begin, then let it play, or skip it by hand.
func _watch(id: String, skip := false) -> void:
	for i in 600:
		if _playing():
			break
		await get_tree().process_frame
	_check(id + " begins", _playing() and camp.cutscene.get_script().resource_path.ends_with(id + ".gd"))
	if not _playing():
		return
	var scene: Node = camp.cutscene
	print("SCENE AT %d %.2f" % [Engine.get_process_frames(), scene.t])   # where to cut a film of it
	_saved = scene.get("saved") == true
	_moves = "lands" in scene and scene.lands != Vector3.INF or id == "brood_wakes"
	_check(id + ": the world waits", get_tree().paused and not main.hud.visible and not player.visible
		and get_viewport().get_camera_3d() == scene.cam)
	var lines: Array = scene.LINES
	for line in lines:
		_check(id + ": voiced", Cutscene.Radio.clip(line) != null, line)
	if shots != "":
		scene.voice.simulate = true   # frames come faster than sound
	var clock: float = camp.clock.t
	var at := player.global_position
	var hp: float = player.health
	var length: float = scene.length
	var seen := 0.0
	var every := float(OS.get_environment("SCENE_EVERY")) if OS.get_environment("SCENE_EVERY") != "" else 1.0
	var next := maxf(0.5, float(OS.get_environment("SCENE_FROM")))   # stills from there on
	var spoken := {}
	var slack := 0.0
	if skip:
		Input.action_press("interact")
	for i in 60 * 120:
		if not _playing():
			break
		seen = scene.t
		slack = maxf(slack, player.viewmodel.slack())
		if not scene.voice.lines.is_empty():
			spoken[scene.voice.lines[0]] = true
		if shots != "" and seen >= next:
			next += every
			if OS.get_environment("SCENE_GUNS") != "":   # another gun for each still
				var ids: Array = Weapons.DEFS.keys()
				if OS.get_environment("SCENE_GUNS") != "1":
					ids = Array(OS.get_environment("SCENE_GUNS").split(","))
				player.weapons = [Weapons.new_state(ids[_gun % ids.size()])]
				player.current = 0
				player.viewmodel.refresh(player.weapons, 0)
				_gun += 1
				await get_tree().process_frame
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("%s/%s_%05.1f.png" % [shots, id, seen])
		await get_tree().process_frame
	Input.action_release("interact")
	_check(id + ": both hands on the gun", slack < 0.02, "%.3f m off" % slack)
	if skip:
		_check(id + ": holding interact skips it", seen < 1.5, "%.1f s" % seen)
	else:
		_check(id + ": plays to its end", seen > length - 0.3, "%.1f of %.1f s" % [seen, length])
		_check(id + ": every line is heard", spoken.size() == lines.size(), str(spoken.size()))
	var on: bool = main.state == "ending" if id == "after" and only == "" and not _saved else main.state == "playing" and not get_tree().paused
	_check(id + ": the game comes back", on and main.hud.visible
		and player.visible and get_viewport().get_camera_3d() == player.camera)
	# some put the player down where they took them
	var stay := 0.05 if not _moves else 60.0
	_check(id + ": nothing moved", player.global_position.distance_to(at) < stay and player.health == hp
		and absf(camp.clock.t - clock) < 1e-6, "%s from %s, going %s" % [player.global_position, at, player.velocity])
	await _frames(2)
	_check(id + ": the stage is struck", main.world.get_node_or_null("Stage") == null and main.get_node_or_null("Cutscene") == null)


var _moves := false
var _gun := 0
var _saved := false
var only := OS.get_environment("SCENE_ONLY")


## Her charge at the crate goes past it, not through it.
func _steers_round(boss: Node3D) -> void:
	var was := boss.global_transform
	var crate: Vector3 = boss.guarded.global_position
	var ahead := -boss.global_transform.basis.z
	var nearest := 9.0
	boss.global_position = crate - ahead * 12.0 + boss.global_transform.basis.x * 0.4
	for i in 100:
		boss.global_position += ahead * boss.CHARGE_SPEED / 60.0
		boss._step_clear(1.0 / 60.0, boss.CHARGE_SPEED)
		var at: Vector3 = boss.global_transform.affine_inverse() * crate
		nearest = minf(nearest, Vector2(at.x / boss.BERTH.x, at.z / boss.BERTH.y).length())
	_check("she charges round the crate (%.2f of her berth)" % nearest, nearest > 0.75)
	boss.global_transform = was


## The first time in a zone, and only then.
func _opening() -> void:
	var id: String = camp.OPENINGS[main.Zones.current]
	await _watch(id)
	camp.play_opening()
	_check("the opening plays once", not _playing())
	camp.flags.erase("scene_" + id)
	camp.play_scene(id)
	await _watch(id, true)
	if main.Zones.current == "jungle":
		_guns()


## A scene can begin with any gun in hand and in any state: every one is held
## properly from its first frame, and gets its own state back.
func _guns() -> void:
	var had: Array = player.weapons
	var slot: int = player.current
	var vm: Node3D = player.viewmodel
	for id: String in Weapons.DEFS:
		var w := Weapons.new_state(id)
		player.weapons = [w]
		player.current = 0
		vm.refresh(player.weapons, 0)
		if w.has("overheat_time"):
			w.overheated = w.overheat_time * 0.5
		if w.has("charge_time"):
			w.charge = w.charge_time
		if w.has("reload"):
			player.reloading = w.reload * 0.5
		player.combat.grenade_cd = 0.7
		player.sprinting = true
		var before := [w.get("overheated"), w.get("charge"), player.reloading]
		var slack := 0.0
		for i in 30:
			vm.carry(player, Transform3D(Basis.from_euler(vm.LOW_TURN * 0.5), vm.HIP_POS + vm.LOW * 0.5), 1.0 / 60.0)
			slack = maxf(slack, vm.slack())
		_check(id + ": both hands on it", slack < 0.02, "%.3f m off" % slack)
		_check(id + ": as it was", before == [w.get("overheated"), w.get("charge"), player.reloading])
		player.reloading = 0.0
		player.combat.grenade_cd = 0.0
		player.sprinting = false
	player.weapons = had
	player.current = slot
	vm.refresh(had, slot)


func _desert() -> void:
	var wreck: Node = camp.by_id["desert.intel.wreck"]
	player.global_position = wreck.center + Vector3(0, 0.3, 0)
	await _frames(40)
	_check("nobody has heard of the Spire", not camp.by_id["desert.apex.spire"].revealed)
	camp.play_intel(wreck)
	wreck.complete()
	await _frames(30)
	_check("Hale waits for the recording to end", not _playing() and not camp.transmission.lines.is_empty())
	camp.transmission.clear()
	await _watch("other_voice")
	var apex: Node = camp.by_id["desert.apex.spire"]
	_check("then the Spire is on the map", apex.revealed)
	var at: Vector3 = apex.center + Vector3(9.0, 0, 21.0)
	player.global_position = Vector3(at.x, main.arena.height_at(at.x, at.z) + 0.2, at.z)
	await _frames(40)
	apex.complete()
	await _watch("sky_opens")


func _frost() -> void:
	var apex: Node = camp.by_id["frost.apex.rime"]
	_check("Rime is under its hill", not apex.boss.visible and not apex._den.broken)
	var at: Vector3 = apex.center + Vector3(-15.0, 0, -15.0)
	player.global_position = Vector3(at.x, main.arena.height_at(at.x, at.z) + 0.2, at.z)
	await _watch("rime_breathes")
	_check("Rime is out of it", apex.boss.visible and apex._den.broken and apex.fighting())
	# put it back, or the Array's scene would wait for the fight to end
	apex.reset()
	player.global_position = main.arena.STATION + Vector3(8.0, main.arena.FLOORS[2] - main.arena.STATION.y + 0.1, -6.0)
	await _frames(40)
	camp.by_id["frost.holdout.array"].complete()
	await _frames(30)
	camp.transmission.clear()   # Command has something to say first
	await _watch("what_they_did")


func _meridian() -> void:
	var apex: Node = camp.by_id["meridian.apex.spine"]
	player.global_position = apex.center + Vector3(0, 1.0, 30)
	apex.complete()
	await _watch("hulk_falls")


## The Hulk's last three, from the finale's own steps.
func _hulk() -> void:
	await _survivors()
	var fin: Node = camp.by_id["hulk.apex.colossus"]
	player.global_position = Vector3(fin.heart.x, main.arena.height_at(fin.heart.x, fin.heart.z + 44.0) + 0.2, fin.heart.z + 44.0)
	await _frames(40)   # on its feet
	fin.stage = "approach"
	await _watch("it_walks")
	_check("then it fights", fin.boss.fighting and fin.fighting())
	fin.stage = "overload"
	fin.start_holdout()
	_check("the last stand waits for the keys", fin.holdout == null)
	await _watch("the_choice")
	_check("then it starts", fin.holdout != null and fin.holdout.state == "active" and fin.boss.visible)
	camp.flags["found_lin"] = true
	camp.play_scene("after")
	await _watch("after")
	_check("the ones who were found are in it", _saved)
	camp.flags.erase("found_lin")
	camp.flags.erase("scene_after")
	fin._on_holdout_done(fin.holdout)
	await _watch("after")
	_check("without them it's the recorder", not _saved)
	_check("then the campaign is over", main.state == "ending" and camp.flags.has("finished"))


## Lin and the others, for whoever has heard Lin's recording.
func _survivors() -> void:
	var Survivors = preload("res://scripts/campaign/survivors.gd")
	_check("nobody is down there if you haven't heard of them", camp.get_node_or_null("Survivors") == null)
	camp.intel_read.append(Survivors.HEARD)
	var them: Node3D = Survivors.place(camp)
	_check("they are if you have", them != null)
	var room: Dictionary = main.arena.survivors()
	var out := Basis(Vector3.UP, float(room.yaw)) * Vector3.FORWARD
	camp.transmission.clear()   # whatever the zone opened with
	for off: float in [14.0, 6.5]:
		var at: Vector3 = room.at + out * off
		player.global_position = Vector3(at.x, main.arena.height_at(at.x, at.z) + 0.2, at.z)
		player.look_at(Vector3(room.at.x, player.global_position.y, room.at.z))
		await _frames(50)
		if shots != "":
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("%s/survivors_%02d.png" % [shots, int(off)])
		_check("nineteen of them", them._people.size() == 19)
		_check("Lin speaks when you're close (%.0f m)" % off, them.found() == (off < 9.0) and camp.transmission.lines.is_empty() == (off > 9.0))
	camp.transmission.clear()
	player.global_position = main.arena.player_spawn
	await _frames(20)
	_check("they've gone up once you've gone on", camp.get_node_or_null("Survivors") == null)
	_check("and aren't put back", Survivors.place(camp) == null)
	camp.flags.erase("found_lin")


func _run() -> void:
	camp = main.campaign
	player = main.player
	camp.director.disable()
	for m in main.arena.nav_maps:
		while NavigationServer3D.map_get_iteration_id(m.map) == 0:
			await get_tree().physics_frame
	_check("a test sees no cutscene unless it asks", not Cutscene.allowed(main))
	Cutscene.forced = true
	player.godmode = true
	var energy: float = main.atmosphere.sun.light_energy
	main.start_game()
	if only != "" and not only in ["brood_wakes", "what_she_guarded", "rime_breathes"]:
		if _playing() and not camp.cutscene.get_script().resource_path.ends_with(only + ".gd"):
			camp.cutscene.end()   # the zone's own opening
			await _frames(60)   # on their feet
			camp.transmission.clear()
		if only == "survivors":
			await _survivors()
			_done()
			return
		if only in ["it_walks", "the_choice"]:   # they happen in the chamber, in its light
			var heart: Vector3 = main.arena.HEART
			player.global_position = Vector3(heart.x, main.arena.height_at(heart.x, heart.z + 44.0) + 0.2, heart.z + 44.0)
			player.look_at(Vector3(heart.x, player.global_position.y, heart.z))
			await _frames(60)
		if OS.get_environment("SCENE_LIN") != "":   # the ending with Lin in it
			camp.flags["found_lin"] = true
		if not _playing():
			camp.play_scene(only)
		await _watch(only)
		_done()
		return
	if only == "":
		await _opening()
		match main.Zones.current:
			"meridian": await _meridian()
			"desert": await _desert()
			"frost": await _frost()
			"hulk": await _hulk()
		if main.Zones.current != "jungle":
			_done()
			return
	elif _playing():   # the opening, not the one asked for
		camp.cutscene.end()
		await _frames(3)
	if only == "rime_breathes":
		await _frost()
		_done()
		return
	var apex: Node = camp.by_id["jungle.apex.brood"]
	var boss: Node3D = apex.boss
	var c: Vector3 = apex.center
	player.global_position = Vector3(c.x + 22.7, c.y + 0.5, c.z - 7.8)
	player.look_at(Vector3(c.x, player.global_position.y, c.z))
	if only == "what_she_guarded":
		boss.process_mode = Node.PROCESS_MODE_DISABLED
		camp.play_scene(only, {"boss": boss}.merged(apex._spec.scene_props))
		await _watch(only)
		_done()
		return
	await _watch("brood_wakes")
	if only != "":
		_done()
		return
	_check("it leaves the light as it was", absf(main.atmosphere.sun.light_energy - energy) < 0.02)
	_check("it plays once", camp.play_scene("brood_wakes") == null)
	await _frames(30)
	_check("the fight starts after it", apex.fighting())
	_check("the zone's music comes back", not main.soundscape.scored)
	_steers_round(boss)
	camp.flags.erase("scene_brood_wakes")
	camp.play_scene("brood_wakes", {"boss": boss}.merged(apex._spec.scene_props))
	await _watch("brood_wakes", true)
	_check("she is awake", boss._art == null or (boss._visual.can_process() and boss._art.eyes.emission_energy_multiplier > 0.0))
	boss.take_damage(1e7, "explosive", boss.global_position)
	for i in 10:
		if not boss.alive:
			break
		for s in boss.sacs.duplicate():
			if is_instance_valid(s):
				s.take_damage(1e6, "explosive", s.global_position)
		await get_tree().physics_frame
		boss.take_damage(1e7, "explosive", boss.global_position)
	_check("she is dead", not boss.alive and apex.is_complete())
	await _watch("what_she_guarded")
	_done()
