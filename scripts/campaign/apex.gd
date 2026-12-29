extends "res://scripts/campaign/objective.gd"
## An apex hunt (design doc "Apex hunts"): a boss in its arena.
##
## - Walking into the arena (within `radius` of its centre), or shooting the
##   boss, starts the fight; the HUD shows the boss bar while it runs.
## - Walking more than LEASH m from the centre resets the boss to full health
##   (sacs back, brood gone); so does dying (objective.reset()).
## - Fast travel is blocked while the fight runs.
## - On the kill: the zone's key, the boss's signature unlock and 10 cores,
##   and the signature weapon dropped as a field pickup so the player can use
##   it at once. A killed boss stays dead across saves.
##
## Spec (from the zone script's apex()):
##   {id, title, center: Vector3, radius, boss: script name under
##    campaign/bosses/, yaw (the way it faces at rest), unlock: catalogue id
##    and weapon id dropped, cores, squads: [squad ids] (guards, restored
##    when the fight resets)}; the boss gets the whole spec through its
##    configure() if it has one (the Lancer Spire reads its pylons there);
##    scenes: {start, end}, cutscenes by name (scripts/cutscene/), and
##    scene_props, what they need besides the boss; end_after: how long after
##    its death the last one starts}.
##
## The start and each phase have a radio line in callouts.gd, never a banner
## that explains them. Bosses can tailor retreat_text (or retreat_text()),
## objective_text() or step_text() for the tracker, phase_marks() for
## the boss bar and bot_spot() (where the autotest bot fights from).
## weaken() (a sabotage, campaign/sabotage.gd) sets the boss's `weakened`.

const ThornAudio = preload("res://scripts/thorn_audio.gd")
const Weapons = preload("res://scripts/weapons.gd")
const WeaponPickup = preload("res://scripts/weapon_pickup.gd")

const LEASH := 80.0

var boss: Node3D
var boss_script: GDScript
var unlock_id := ""
var cores_reward := 10
var _yaw := 0.0
var _spec := {}
var squads: Array = []
var _den: Node3D
## A sabotage weakened it (the boss skips a phase); applied again on load.
var weakened := false


func _init() -> void:
	kind = "apex"
	radius = 26.0


func _build(spec: Dictionary) -> void:
	_spec = spec
	boss_script = load("res://scripts/campaign/bosses/%s.gd" % str(spec.get("boss", "brood_mother")))
	unlock_id = str(spec.get("unlock", ""))
	cores_reward = int(spec.get("cores", 10))
	_yaw = float(spec.get("yaw", 0.0))
	_spawn_boss()
	# what it sleeps in, if the zone built something
	var hill: Variant = spec.get("scene_props", {}).get("hill")
	if is_instance_valid(hill):   # it is gone once broken
		_den = hill
		boss.hide()


func _spawn_boss() -> void:
	boss = boss_script.new()
	boss.name = "Boss"
	boss.player = player
	boss.arena = arena
	boss.home = center
	boss.home_yaw = _yaw
	boss.arena_r = radius - 4.0
	boss.tier = tier
	if boss.has_method("configure"):
		boss.configure(_spec)
	if "guarded" in boss:
		boss.guarded = _spec.get("scene_props", {}).get("crate")
	if weakened and "weakened" in boss:
		boss.weakened = true
	add_child(boss)
	boss.global_position = center
	boss.rotation.y = _yaw
	ThornAudio.attach(boss, boss_script.resource_path.get_file().get_basename())
	boss.died.connect(_on_boss_died)
	boss.spawned.connect(_on_spawned)
	boss.provoked.connect(_engage)
	boss.phase_changed.connect(_on_phase)


## The fight is on (the HUD draws the boss bar).
func fighting() -> bool:
	return state == "active" and boss != null and is_instance_valid(boss) and boss.alive


func blocks_travel() -> bool:
	return state == "active"


func tick(_dt: float) -> void:
	if state == "complete" or boss == null or player == null or not is_instance_valid(player):
		return
	var d := flat_dist(player.global_position)
	if state == "dormant":
		if player.is_alive() and d < radius:
			_engage()
	elif d > LEASH:
		print("APEX %s RESET: the player left (%.0f m)" % [id, d])
		var rt = boss.retreat_text() if boss.has_method("retreat_text") else boss.get("retreat_text")
		player.notify(str(rt) if rt != null else "%s RETREATS TO HER NEST" % str(boss.boss_name))
		reset()


## Keep separate guard posts from collapsing onto the same approach.
func tune_guard(e: Node) -> void:
	if campaign != null and campaign.difficulty in ["easy", "normal"] and _spec.has("guard_watch"):
		e.watch_radius = float(_spec.guard_watch)
		e.sentry_range = minf(e.sentry_range, e.watch_radius)


func _engage() -> void:
	if state != "dormant" or boss == null or not boss.alive:
		return
	reveal()
	set_state("active")
	var scene := _scene("start")
	if scene != null:
		await scene.finished
	if is_instance_valid(_den):
		_den.burst()
		boss.show()
	boss.engage()
	print("APEX %s FIGHT STARTS" % id)
	if campaign != null and campaign.main != null and campaign.main.hud != null:
		campaign.main.hud.show_banner(str(boss.boss_name), "", 4.0)
	_call(0)


## The zone's cutscene for the fight's "start" or "end", if it has one to play.
func _scene(moment: String) -> Node:
	var sc: Dictionary = _spec.get("scenes", {})
	if campaign == null or not sc.has(moment) or not is_instance_valid(boss):
		return null
	return campaign.play_scene(sc[moment], {"boss": boss}.merged(_spec.get("scene_props", {})))


func _reset() -> void:
	if boss != null and is_instance_valid(boss):
		boss.reset_fight()
	for sq in squads:
		sq.restore()


## A sabotage cut it off: the boss skips a phase.
func weaken() -> void:
	if weakened:
		return
	weakened = true
	if boss != null and is_instance_valid(boss) and "weakened" in boss:
		boss.weakened = true
	print("APEX %s WEAKENED" % id)
	changed.emit(self)


## The arena's ammo cache (the spec's optional "cache") while it has refills,
## else INF: a dry bot restocks there instead of walking out (which resets
## the fight).
func bot_cache() -> Vector3:
	var at = _spec.get("cache")
	if not at is Vector3:
		return Vector3.INF
	for c in get_tree().get_nodes_in_group("ammo_cache"):
		var cp: Vector3 = (c as Node3D).global_position
		if Vector2(cp.x - at.x, cp.z - at.z).length() < 3.0 and c.family == "human" and c.refills > 0:
			return cp
	return Vector3.INF


func _on_spawned(e: Node) -> void:
	if campaign != null:
		campaign.enemy_spawned(e)


## The boss shows the change itself (its roar and what it does next). The
## ground jumps with it, and the radio reacts.
func _on_phase(p: int) -> void:
	if state != "active":
		return
	if player != null and is_instance_valid(player):
		player.add_shake(clampf(1.0 - flat_dist(player.global_position) / 60.0, 0.15, 0.6))
	_call(p)


func _call(p: int) -> void:
	if campaign != null:
		campaign.call_out("%s.%d" % [boss_script.resource_path.get_file().get_basename(), p], true)


## Where the autotest bot heads (campaign._drive_bot): a boss with a route
## through its arena (the Spine's tower) says where next once the fight is on;
## a boss with a spot to fight from (the Lancer Spire's pylons) says where;
## else the centre.
func bot_target() -> Vector3:
	if boss != null and is_instance_valid(boss) and state != "complete":
		if state == "active" and boss.has_method("bot_target"):
			return boss.bot_target()
		if boss.has_method("bot_spot"):
			return boss.bot_spot()
	return center


## Where the bot, out of ammo mid-fight, can resupply without leaving the
## arena (the Spine's cache at the tower's foot), or null: then it walks out
## to an outpost and the fight resets.
func bot_resupply():
	if state == "active" and boss != null and is_instance_valid(boss) and boss.has_method("bot_resupply"):
		return boss.bot_resupply()
	return null


func _on_boss_died(_b: Node) -> void:
	complete()


func step_text() -> String:
	if state == "complete":
		return "Defeated"
	if boss == null or not is_instance_valid(boss):
		return ""
	if state == "dormant":
		return "Enter the arena"
	if boss.has_method("objective_text"):
		return boss.objective_text()
	if boss.has_method("step_text"):
		return boss.step_text()
	if boss.armoured():
		if boss.has_method("armour_step"):
			return boss.armour_step()
		return "Burst the egg sacs: %d left" % boss.sacs_left()
	return "Kill %s: %d%%" % [str(boss.boss_name).to_lower().capitalize(), int(ceil(boss.health_frac() * 100.0))]


func _on_complete(loading: bool) -> void:
	if loading:
		if boss != null and is_instance_valid(boss):
			boss.queue_free()
		boss = null
		if is_instance_valid(_den):
			_den.queue_free()
		for sq in squads:
			sq.despawn()
			sq.roster.clear()
		return
	var at: Vector3 = boss.global_position if boss != null and is_instance_valid(boss) else center
	if campaign != null:
		campaign.grant_key(campaign.zone)
		if unlock_id != "":
			campaign.unlock(unlock_id)
		campaign.pay(0, cores_reward, "%s down" % _short_name())
	print("APEX %s DEFEATED" % id)
	if _spec.has("scenes"):
		# once she has hit the ground
		get_tree().create_timer(_spec.get("end_after", 2.6), false).timeout.connect(func():
			if player != null and is_instance_valid(player) and player.is_alive():
				_scene("end"))
	if unlock_id != "" and Weapons.DEFS.has(unlock_id):
		# the signature weapon, there and then (the stash keeps it too)
		var p := WeaponPickup.new()
		p.state = Weapons.new_state(unlock_id, 1.0)
		get_parent().add_child(p)
		var to_player := Vector3.ZERO
		if player != null and is_instance_valid(player):
			to_player = player.global_position - at
			to_player.y = 0.0
		var drop := at + to_player.normalized() * 5.5 if to_player.length() > 6.0 else at + Vector3(0, 0, 5.5)
		p.global_position = Vector3(drop.x, arena.floor_at(drop) + 1.5, drop.z)
		p.drop_velocity = Vector3.UP * 2.0


## "Brood Mother" from "THE BROOD MOTHER".
func _short_name() -> String:
	var n := str(boss.boss_name) if boss != null and is_instance_valid(boss) else title
	n = n.get_slice(",", 0).to_lower().capitalize()
	return n.trim_prefix("The ")
