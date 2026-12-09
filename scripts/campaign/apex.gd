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
##    and weapon id dropped, cores}

const Weapons = preload("res://scripts/weapons.gd")
const WeaponPickup = preload("res://scripts/weapon_pickup.gd")

const LEASH := 80.0

var boss: Node3D
var boss_script: GDScript
var unlock_id := ""
var cores_reward := 10
var _yaw := 0.0


func _init() -> void:
	kind = "apex"
	radius = 26.0


func _build(spec: Dictionary) -> void:
	boss_script = load("res://scripts/campaign/bosses/%s.gd" % str(spec.get("boss", "brood_mother")))
	unlock_id = str(spec.get("unlock", ""))
	cores_reward = int(spec.get("cores", 10))
	_yaw = float(spec.get("yaw", 0.0))
	_spawn_boss()


func _spawn_boss() -> void:
	boss = boss_script.new()
	boss.name = "Boss"
	boss.player = player
	boss.arena = arena
	boss.home = center
	boss.home_yaw = _yaw
	boss.arena_r = radius - 4.0
	boss.tier = tier
	add_child(boss)
	boss.global_position = center
	boss.rotation.y = _yaw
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
		player.notify(boss.retreat_text() if boss.has_method("retreat_text") else "%s RETREATS TO HER NEST" % str(boss.boss_name))
		reset()


func _engage() -> void:
	if state != "dormant" or boss == null or not boss.alive:
		return
	reveal()
	set_state("active")
	boss.engage()
	print("APEX %s FIGHT STARTS" % id)
	if campaign != null and campaign.main != null and campaign.main.hud != null:
		var hint: String = boss.intro_hint() if boss.has_method("intro_hint") else "Burst her egg sacs to crack her armour"
		campaign.main.hud.show_banner(str(boss.boss_name), hint, 4.0)


func _reset() -> void:
	if boss != null and is_instance_valid(boss):
		boss.reset_fight()


func _on_spawned(e: Node) -> void:
	if campaign != null:
		campaign.enemy_spawned(e)


func _on_phase(p: int) -> void:
	if campaign == null or campaign.main == null or campaign.main.hud == null:
		return
	if boss != null and is_instance_valid(boss) and boss.has_method("phase_banner"):
		var b: Array = boss.phase_banner(p)
		campaign.main.hud.show_banner(str(b[0]), str(b[1]), 3.0)
	elif p == 1:
		campaign.main.hud.show_banner("SHE CHARGES", "Side-step when she lowers her head", 3.0)
	elif p == 2:
		campaign.main.hud.show_banner("ACID", "Keep moving: her spit leaves burning pools", 3.0)


## Where the autotest bot heads (campaign.gd): a boss with a route through
## its arena (the Spine's tower) says where next; else the centre.
func bot_target() -> Vector3:
	if state == "active" and boss != null and is_instance_valid(boss) and boss.has_method("bot_target"):
		return boss.bot_target()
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
		return
	var at: Vector3 = boss.global_position if boss != null and is_instance_valid(boss) else center
	if campaign != null:
		campaign.grant_key(campaign.zone)
		if unlock_id != "":
			campaign.unlock(unlock_id)
		campaign.pay(0, cores_reward, "%s down" % _short_name())
	print("APEX %s DEFEATED" % id)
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
		p.global_position = Vector3(drop.x, arena.height_at(drop.x, drop.z) + 1.5, drop.z)
		p.drop_velocity = Vector3.UP * 2.0


## "Brood Mother" from "THE BROOD MOTHER".
func _short_name() -> String:
	var n := str(boss.boss_name) if boss != null and is_instance_valid(boss) else title
	n = n.to_lower().capitalize()
	return n.trim_prefix("The ")
