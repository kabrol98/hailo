## Single-opponent training on the Jungle Outpost trail. The normal director
## is asleep, so it can't add enemies while the player studies a telegraph.
extends Node

const Factory = preload("res://scripts/enemy_factory.gd")
const Drops = preload("res://scripts/weapon_pickup.gd")
const Save = preload("res://scripts/campaign/save.gd")
const Part = preload("res://scripts/campaign/hive_part.gd")
const ORDER := ["trooper", "lancer", "bulwark", "sentry", "howler", "stalker"]
const HINTS := {
	"trooper": ["CLEFTCREST", "Close in while its shield recharges"],
	"lancer": ["NEEDLEWING", "Dodge as the beam turns white"],
	"bulwark": ["CRAGBACK", "Back away when it lifts its fists"],
	"sentry": ["BELLMAW", "Circle behind it to hit the glowing growth"],
	"howler": ["REEDCALL", "Stop it before it reaches the alarm spore"],
	"stalker": ["SHEARJAW", "Sidestep when it drops its shoulders"],
}
const START := Vector3(8, 0, -55)
var along := (Vector3(0, 0, 6) - START).normalized()
var main: Node
var trial := false
var repeated := ""
var alarm: Alarm


class Alarm extends Node:
	var spore: Part
	var raised := false

	func live_alarms() -> Array:
		return [spore] if not raised and is_instance_valid(spore) and spore.alive else []

	func raise_alarm(_runner: Node) -> void:
		raised = true


func _ground(p: Vector3) -> Vector3:
	return Vector3(p.x, main.arena.height_at(p.x, p.z) + 0.03, p.z)


func _ready() -> void:
	main = get_parent()
	var zone: String = main.campaign.zone if main.campaign else ""
	for arg in OS.get_cmdline_user_args():
		if arg == "--test":
			trial = true
		elif arg.begins_with("--subject=") and arg.get_slice("=", 1) in ORDER:
			repeated = arg.get_slice("=", 1)
	if zone.is_empty():
		main.waves.process_mode = Node.PROCESS_MODE_DISABLED
	else:
		# Skip the landing briefing in a direct rehearsal.
		main.campaign.get_node("Tutorial").queue_free()
	main.player.godmode = true
	main.player.autobot = false
	main.player.scripted = trial
	for frame in 12:
		await get_tree().physics_frame
	while NavigationServer3D.map_get_iteration_id(main.world.get_world_3d().navigation_map) == 0:
		await get_tree().physics_frame
	if not zone.is_empty():
		await _hunt(zone)
		return
	var player: CharacterBody3D = main.player
	var waves: Node = main.waves
	waves.in_wave = true
	waves.wave = 0
	while is_instance_valid(player) and is_instance_valid(waves):
		var kind: String = ORDER[waves.wave % ORDER.size()] if repeated.is_empty() else repeated
		waves.wave += 1
		Drops.on_wave_started(get_tree(), waves.wave)
		player.refill("human")
		player.refill("alien")
		player.global_position = _ground(START + along * 18)
		player.velocity = Vector3.ZERO
		player.rotation.y = atan2(along.x, along.z)
		player.head.rotation.x = -0.04
		var opponent := _opponent(kind)
		var direction: Array = HINTS[kind]
		main.hud.show_banner(direction[0], "Practice   ·   Invulnerable   ·   " + direction[1], 2.6)
		if trial:
			await _exercise(opponent)
		else:
			await opponent.died
		if not is_instance_valid(waves):
			return
		if kind == "howler":
			main.hud.show_banner("ALARM RAISED" if alarm.raised else "HIVE SILENT", "", 1.5)
			alarm.queue_free()
		await get_tree().create_timer(3.2, false, true).timeout
		if trial and is_instance_valid(waves) and waves.kills == ORDER.size():
			assert(waves.remaining() == 0)
			if main._record_run() or main._run_recorded:
				push_error("A practice round counted towards a best score")
				main.finish(1)
				return
			print("PRACTICE OK   ", waves.kills, " encounters")
			main.finish()
			return


func _hunt(zone: String) -> void:
	var encounter: Node
	for objective in main.campaign.by_id.values():
		if objective.kind == "apex":
			encounter = objective
			break
	if not encounter or not encounter.boss:
		push_error("No apex in " + zone)
		main.finish(1)
		return
	var boss: Node3D = encounter.boss
	var target := boss.global_position
	match zone:
		"hulk":
			# Only this rehearsal starts beyond the three reactor gates. The
			# encounter handles the knees, pylons and last stand as usual.
			if encounter.locked():
				encounter.stage = "approach"
			# The heart is at the bottom of a bowl, below the walking ring.
			main.player.global_position = _ground(encounter.heart + Vector3(24, 0, -13)) + Vector3.UP * 0.5
			target.y += 8.5
		"meridian":
			# Start on the first root's floor, clear of the ramp and posts.
			main.player.global_position = boss.base() + boss.SHOT_SPOTS[0] + Vector3.UP * 0.08
			target = boss.roots[0].global_position + Vector3.UP * 1.0
		"desert":
			main.player.global_position = boss.global_position + Vector3(-12, 0.1, 15)
			target.y += 7.5
		"jungle":
			target.y += 2.15
		"frost":
			target.y += 2.4
	main.player.velocity = Vector3.ZERO
	main.campaign.track(encounter)
	var aim: Vector3 = target - main.player.camera.global_position
	main.player.rotation.y = atan2(-aim.x, -aim.z)
	main.player.head.rotation.x = atan2(aim.y, Vector2(aim.x, aim.z).length())
	if trial:
		await get_tree().create_timer(3.5, false, true).timeout
		if Save.path != main.HUNT_SLOT or not main.player.godmode:
			push_error("Unsafe rehearsal profile in " + zone)
			main.finish(1)
			return
		var at: Vector3 = main.player.global_position
		if at.y < _ground(at).y - 0.6:
			push_error("Player fell through the floor at %s in %s" % [at, zone])
			main.finish(1)
			return
		if not encounter.fighting() or not boss._art:
			push_error("No live encounter for " + zone)
			main.finish(1)
			return
		print("HUNT OK ", zone, " ", boss._art.kind)
		main.finish()


func _opponent(kind: String) -> CharacterBody3D:
	var actor := Factory.create(kind, 1)
	actor.player = main.player
	actor.position = _ground(START + along * (7.8 if kind == "sentry" else 2.4))
	actor.rotation.y = atan2(-along.x, -along.z)
	actor.post_yaw = actor.rotation.y
	if kind == "howler":
		alarm = Alarm.new()
		alarm.spore = Part.new()
		alarm.spore.kind = "alarm"
		alarm.spore.size = 0.68
		alarm.spore.color = Color("5ce1ba")
		alarm.spore.max_health = 100.0
		alarm.spore.position = _ground(START + along * 13.7 + along.cross(Vector3.UP) * 3.5)
		alarm.add_child(alarm.spore)
		main.world.add_child(alarm)
		actor.alarm_hive = alarm
	main.world.add_child(actor)
	main.waves.alive_count += 1
	actor.died.connect(main.waves._on_enemy_died)
	return actor


func _exercise(opponent: CharacterBody3D) -> void:
	assert(main.waves.remaining() == 1)
	assert(main.player.godmode and opponent.anim)
	await get_tree().create_timer(4.5, false, true).timeout
	if opponent.type == "howler":
		assert(alarm.raised and opponent.howled)
	elif opponent.type != "stalker":
		assert(opponent.shots > 0)
	print("PRACTICE ", opponent.type, " ", opponent.global_position)
	for shot in 5:
		if not opponent.alive:
			break
		opponent.take_damage(1000.0, "ballistic", main.player.global_position)
	assert(not opponent.alive)
