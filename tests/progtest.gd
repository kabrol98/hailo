extends Node
## Campaign progression test (design doc "New test jobs": progtest): every
## catalogue item applies and removes cleanly; costs and unlock gates match the
## table; buying spends banked salvage only; mods change the weapon state;
## gadgets and the med-injector work; objectives pay; the salvage case follows
## the difficulty's rule; the economy survives a save and load. Jungle zone:
##   godot --headless --fixed-fps 60 -- --test=progtest --zone=jungle
## Prints PASS / FAIL per check, then "PROGTEST DONE: N failure(s)".

const Save = preload("res://scripts/campaign/save.gd")
const CampaignScript = preload("res://scripts/campaign/campaign.gd")
const Progression = preload("res://scripts/campaign/progression.gd")
const Weapons = preload("res://scripts/weapons.gd")
const PlayerCombat = preload("res://scripts/player_combat.gd")
const GadgetsScript = preload("res://scripts/campaign/gadgets.gd")

var main: Node
var fails := 0
var camp: Node


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


func _check(name: String, ok: bool, detail := "") -> void:
	print("%s  %s%s" % ["PASS" if ok else "FAIL", name, ("  (" + detail + ")") if detail != "" else ""])
	if not ok:
		fails += 1


func _run() -> void:
	camp = main.campaign
	_check("a campaign zone is loaded", camp != null)
	if camp == null:
		main.test_finished(fails)
		return
	get_tree().paused = false
	camp.director.disable()
	Save.path = "user://progtest.cfg"
	Save.delete()
	var player: Node3D = main.player
	_catalogue()
	_start_state(player)
	_buying(player)
	_mods()
	await _gadgets(player)
	_rewards()
	_death_case(player)
	await _save_load(player)
	_tutorial()
	_flights()
	_ending()
	Save.delete()
	print("PROGTEST DONE: %d failure(s)" % fails)
	main.test_finished(fails)


## The table is well formed: known types, costs per level, sources.
func _catalogue() -> void:
	var bad: Array = []
	for id in Progression.ITEMS:
		var it: Dictionary = Progression.ITEMS[id]
		if not str(it.type) in ["weapon", "signature", "mod", "armour", "gadget", "grenade", "utility"]:
			bad.append("%s type" % id)
		if not Progression.ZONE_ORDER.has(str(it.zone)):
			bad.append("%s zone" % id)
		if str(it.source) == "buy" and (it.levels as Array).is_empty():
			bad.append("%s has no price" % id)
		for lv in it.levels:
			if (lv as Array).size() != 2 or int(lv[0]) < 0 or int(lv[1]) < 0:
				bad.append("%s cost" % id)
		if str(it.type) == "weapon" and str(it.zone) == "jungle" and not Weapons.DEFS.has(id):
			bad.append("%s isn't a weapon" % id)
	_check("catalogue entries are well formed", bad.is_empty(), ", ".join(PackedStringArray(bad)))
	# design doc prices
	_check("prices match the design doc", Progression.next_cost({}, "arc_caster") == [400, 0]
		and Progression.next_cost({}, "shield_cap") == [400, 0] and Progression.next_cost({"shield_cap": 1}, "shield_cap") == [900, 0]
		and Progression.next_cost({}, "suppressor") == [350, 0] and Progression.next_cost({}, "grenade_belt") == [300, 0])
	var total := 0
	for id in Progression.ITEMS:
		for lv in Progression.ITEMS[id].levels:
			total += int(lv[0])
	_check("the whole catalogue costs about 30,000 salvage", total > 20000 and total < 40000, "%d" % total)


func _start_state(player: Node) -> void:
	_check("starts with the carbine, sidearm and frags", Progression.level(camp.unlocks, "carbine") == 1
		and Progression.level(camp.unlocks, "sidearm") == 1 and Progression.level(camp.unlocks, "frag") == 1)
	_check("starting loadout is equipped", player.weapons.size() == 2 and player.weapons[0].id == "carbine"
		and player.weapons[1].id == "sidearm")
	_check("starting stats: 100 shield, 4.5 s delay, 3 grenades, no injectors", player.max_shield == 100.0
		and absf(player.shield_delay_base - 4.5) < 0.01 and player.max_grenades == 3 and player.max_injectors == 0)
	_check("the jungle is reached", camp.zones_reached.has("jungle"))
	_check("the armory rack is gone (the terminal is the stash)", get_tree().get_nodes_in_group("weapon_rack").is_empty())


func _buying(player: Node) -> void:
	camp.salvage_banked = 0
	camp.salvage_carried = 5000
	camp.cores = 0
	_check("carried salvage can't be spent", Progression.buy_block(camp, "shield_cap").begins_with("Need") and not camp.buy("shield_cap"))
	camp.bank_salvage()
	_check("banking moves carried salvage", camp.salvage_banked == 5000 and camp.salvage_carried == 0)
	_check("buy shield capacity I", camp.buy("shield_cap") and camp.salvage_banked == 4600 and player.max_shield == 125.0)
	_check("buy shield capacity II", camp.buy("shield_cap") and player.max_shield == 150.0)
	_check("level III needs cores", Progression.buy_block(camp, "shield_cap").contains("cores") and not camp.buy("shield_cap"))
	camp.cores = 4
	_check("buy shield capacity III with cores", camp.buy("shield_cap") and player.max_shield == 175.0 and camp.cores == 0)
	_check("maxed items can't be bought", Progression.buy_block(camp, "shield_cap") == "Maxed")
	camp.salvage_banked = 10000
	camp.cores = 20
	_check("shield recharge I to III", camp.buy("shield_recharge") and camp.buy("shield_recharge") and camp.buy("shield_recharge")
		and absf(player.shield_delay_base - 3.0) < 0.01)
	_check("grenade belt carries 4 then 5", camp.buy("grenade_belt") and player.max_grenades == 4 and camp.buy("grenade_belt")
		and player.max_grenades == 5 and player.grenades == 5)
	_check("med-injectors: 1 then 2", camp.buy("med_injector") and player.max_injectors == 1 and player.injectors == 1
		and camp.buy("med_injector") and player.max_injectors == 2)
	_check("desert items wait for the desert", Progression.buy_block(camp, "health").begins_with("Reach") and not camp.buy("health"))
	_check("drops aren't for sale", Progression.buy_block(camp, "brood_launcher") == "Defeat the Jungle apex"
		and Progression.buy_block(camp, "breacher") == "Clear a hive")
	camp.zones_reached.append("desert")
	camp.zones_reached.append("frost")
	_check("health upgrade", camp.buy("health") and player.max_health == 120.0)
	_check("plating cuts plasma and explosive damage", camp.buy("plasma_plating") and camp.buy("blast_plating")
		and absf(float(player.resist.plasma) - 0.9) < 0.01 and absf(float(player.resist.explosive) - 0.85) < 0.01)
	var before: float = player.shield + player.health
	player.godmode = false
	player.take_damage(10.0, "plasma", player.global_position + Vector3.FORWARD)
	_check("plasma plating applies to hits", absf((before - (player.shield + player.health)) - 9.0) < 0.01,
		"%.2f" % (before - (player.shield + player.health)))
	player.health = player.max_health
	player.shield = player.max_shield
	# take it all back off: apply() follows the unlocks both ways
	var saved: Dictionary = camp.unlocks.duplicate()
	camp.unlocks = Progression.START_UNLOCKS.duplicate()
	Progression.apply(camp, player)
	_check("removing unlocks restores the base stats", player.max_shield == 100.0 and player.max_health == 100.0
		and absf(player.shield_delay_base - 4.5) < 0.01 and player.max_grenades == 3 and player.max_injectors == 0
		and absf(float(player.resist.plasma) - 1.0) < 0.01)
	camp.unlocks = saved
	Progression.apply(camp, player)
	camp.zones_reached.erase("desert")
	camp.zones_reached.erase("frost")


func _mods() -> void:
	var u := {"carbine": 1, "ext_mag": 1, "reflex": 1, "suppressor": 1, "marksman": 1}
	var base := Weapons.new_state("carbine")
	var m := Progression.make_weapon(u, {"mods": {"carbine": "ext_mag"}}, "carbine")
	_check("extended mag: +50%", m.mag == int(round(base.mag * 1.5)) and m.ammo == m.mag)
	m = Progression.make_weapon(u, {"mods": {"carbine": "reflex"}}, "carbine")
	_check("reflex optic: aimed spread -40%", absf(m.aim_spread - base.aim_spread * 0.6) < 1e-5)
	m = Progression.make_weapon(u, {"mods": {"carbine": "suppressor"}}, "carbine")
	_check("suppressor: a third of the noise, -10% damage", absf(PlayerCombat.noise_radius(m) - 20.0) < 0.01
		and absf(m.damage - base.damage * 0.9) < 0.01)
	m = Progression.make_weapon({"carbine": 1}, {"mods": {"carbine": "suppressor"}}, "carbine")
	_check("an unowned mod does nothing", m.mag == base.mag and absf(m.damage - base.damage) < 0.01)
	_check("mods fit the right weapons", Progression.mod_fits("ext_mag", "carbine") and not Progression.mod_fits("ext_mag", "arc_caster")
		and not Progression.mod_fits("suppressor", "arc_caster"))
	camp.unlocks["ext_mag"] = 1
	camp.unlocks["arc_caster"] = 1
	camp.set_loadout(["arc_caster", "carbine"], "", "frag", {"carbine": "ext_mag"})
	var p: Node = main.player
	_check("the terminal equips a loadout with its mods", p.weapons[0].id == "arc_caster" and p.weapons[1].id == "carbine"
		and p.weapons[1].mag == int(round(base.mag * 1.5)))
	_check("the stash lists unlocked weapons", Progression.stash(camp.unlocks).has("arc_caster")
		and not Progression.stash(camp.unlocks).has("breacher"))


func _gadgets(player: Node) -> void:
	camp.unlocks["motion_sensor"] = 1
	camp.unlocks["dash"] = 1
	camp.unlocks["emp"] = 1
	camp.set_loadout(["carbine", "sidearm"], "motion_sensor", "emp", {})
	_check("the loadout sets the grenade type", player.grenade_type == "emp")
	var g: Node = camp.gadgets
	_check("the motion sensor is equipped", g.gadget == "motion_sensor")
	# a scripted enemy 20 m away
	var E = preload("res://scripts/enemy.gd")
	var e: Node3D = E.new()
	e.setup("trooper", 1)
	e.player = player
	e.aware = true
	e.awareness = "guard"
	e.post = player.global_position + Vector3(20, 0, 0)
	camp.add_child(e)
	e.global_position = e.post + Vector3.UP * 0.3
	await get_tree().physics_frame
	_check("an unaware enemy isn't marked", not GadgetsScript.is_marked(e))
	_check("the sensor marks enemies within 40 m", g.use_gadget() and GadgetsScript.is_marked(e))
	_check("then it cools down", not g.use_gadget() and g.cooldown > 19.0)
	# EMP: strips shields, no health damage
	var gren = preload("res://scripts/grenade.gd").new()
	gren.kind = "emp"
	gren.thrower = player
	camp.add_child(gren)
	gren.global_position = e.global_position + Vector3.UP * 0.5
	gren.freeze = true
	var hp: float = e.health
	gren.fuse = 0.0
	await get_tree().physics_frame
	await get_tree().physics_frame
	_check("an EMP strips shields and leaves health", e.shield <= 0.0 and absf(e.health - hp) < 0.01, "shield %.1f hp %.1f" % [e.shield, e.health])
	e.queue_free()
	# dash
	camp.set_loadout(["carbine", "sidearm"], "dash", "frag", {})
	_check("dash has 2 charges", g.gadget == "dash" and g.charges == 2)
	var start: Vector3 = player.global_position
	_check("dash uses a charge", g.use_gadget() and g.charges == 1)
	for i in 20:
		await get_tree().physics_frame
	var moved := Vector2(player.global_position.x - start.x, player.global_position.z - start.z).length()
	_check("dash moves about 6 m", moved > 4.0 and moved < 9.0, "%.1f m" % moved)
	_check("a second dash, then none", g.use_gadget() and g.charges == 0 and not g.use_gadget())
	# med-injector
	player.injectors = 1
	player.health = 30.0
	_check("an injector heals 50", g.use_injector() and absf(player.health - 80.0) < 0.01 and player.injectors == 0)
	_check("no injectors left, no heal", not g.use_injector())
	player.health = player.max_health
	camp.set_loadout(["carbine", "sidearm"], "", "frag", {})


func _rewards() -> void:
	camp.salvage_carried = 0
	camp.cores = 0
	var cache: Node = camp.by_id["jungle.cache.west"]
	cache.complete()
	_check("a cache pays 250 salvage", camp.salvage_carried == 250, "%d" % camp.salvage_carried)
	var nest: Node = camp.by_id["jungle.nest.north"]
	nest.complete()
	_check("a lancer nest pays salvage and a core", camp.salvage_carried == 350 and camp.cores == 1)
	camp.unlocks.erase("marksman")
	camp.by_id["jungle.uplink.west"].complete()
	_check("the first uplink unlocks the Marksman", Progression.level(camp.unlocks, "marksman") == 1)
	camp.unlocks.erase("breacher")
	var hive: Node = camp.by_id["jungle.hive.ruins"]
	hive.unseen = true
	var before: int = camp.salvage_carried
	hive.complete()
	_check("the first hive unlocks the Breacher", Progression.level(camp.unlocks, "breacher") == 1)
	_check("an unseen hive pays +50% salvage and 2 cores per tier", camp.salvage_carried - before == 225 and camp.cores == 3,
		"%d" % (camp.salvage_carried - before))
	var kills0: int = camp.salvage_carried
	var E = preload("res://scripts/enemy.gd")
	var e: Node3D = E.new()
	e.setup("lancer", 1)
	camp.director._on_enemy_died(e)
	_check("a lancer kill pays 20", camp.salvage_carried - kills0 == 20)
	e.free()


func _death_case(player: Node) -> void:
	camp.difficulty = "normal"
	camp.salvage_carried = 300
	camp.death_case = {}
	player.global_position = Vector3(10, player.global_position.y, 20)
	camp._death_pos = player.global_position
	camp._drop_salvage()
	_check("dying drops carried salvage in a case", camp.salvage_carried == 0 and int(camp.death_case.get("amount", 0)) == 300)
	camp.salvage_carried = 50
	camp._death_pos = player.global_position + Vector3(30, 0, 0)
	camp._drop_salvage()
	_check("Normal: dying again loses the old case", int(camp.death_case.amount) == 50)
	camp.difficulty = "easy"
	camp.salvage_carried = 40
	camp._drop_salvage()
	_check("Easy: the old case is kept", int(camp.death_case.amount) == 90)
	camp.difficulty = "nightmare"
	camp.salvage_carried = 40
	camp._drop_salvage()
	_check("Nightmare: nothing drops", camp.death_case.is_empty())
	camp.difficulty = "normal"
	camp.salvage_carried = 120
	camp._drop_salvage()
	camp.salvage_carried = 0
	player.global_position = camp.death_case.position
	camp._check_case()
	_check("walking into the case recovers it", camp.salvage_carried == 120 and camp.death_case.is_empty())
	camp.salvage_carried = 70
	camp._drop_salvage()


func _save_load(player: Node) -> void:
	camp.loadout = {"weapons": ["carbine", "arc_caster"], "gadget": "dash", "grenade": "emp", "mods": {"carbine": "reflex"}}
	camp.unlocks["reflex"] = 1
	camp.grant_key("jungle")
	camp.salvage_banked = 1234
	camp.cores = 7
	player.injectors = 1
	var d1: Dictionary = camp.state_dict()
	_check("the economy saves", Save.write(d1))
	var c := CampaignScript.new()
	c.main = main
	c.arena = main.arena
	c.player = main.player
	c.waves = main.waves
	main.world.add_child(c)
	c.setup()
	c.director.disable()
	_check("banked salvage, cores and keys load", c.salvage_banked == 1234 and c.cores == 7 and c.keys == ["jungle"])
	_check("unlocks and the loadout load", Progression.level(c.unlocks, "shield_cap") == 3 and c.loadout.grenade == "emp"
		and c.loadout.mods.get("carbine", "") == "reflex" and c.gadgets.gadget == "dash")
	_check("the salvage case loads", int(c.death_case.get("amount", 0)) == 70)
	_check("upgrades apply on load", player.max_shield == 175.0 and player.max_injectors == 2)
	c.queue_free()
	await get_tree().physics_frame
	# a v1 save migrates with an empty bank
	Save.path = "res://tests/fixtures/campaign_v1.cfg"
	var fx := Save.read()
	_check("v1 saves migrate to an empty bank", int(fx.meta.version) == Save.VERSION and int(fx.bank.salvage) == 0
		and (fx.unlocks as Dictionary).is_empty())
	Save.path = "user://progtest.cfg"


func _tutorial() -> void:
	var T = preload("res://scripts/campaign/tutorial.gd")
	T.force = true
	for k in camp.flags.keys():
		if str(k).begins_with("tut_"):
			camp.flags.erase(k)
	camp.radio.clear()
	camp.salvage_carried = 0
	var kept: Dictionary = camp.unlocks
	camp.unlocks = Progression.START_UNLOCKS.duplicate()
	camp.pay(10, 0)
	_check("tutorial: first salvage explains carrying and the case", bool(camp.flags.get("tut_salvage", false))
		and camp.radio.size() == 2 and str(camp.radio[0][0]) == "COMMAND")
	var n: int = camp.radio.size()
	camp.pay(10, 0)
	_check("tutorial: each step plays once", camp.radio.size() == n)
	camp.unlocks["reflex"] = 1
	camp.economy_changed.emit()
	_check("tutorial: the first upgrade is explained", bool(camp.flags.get("tut_upgrade", false)) and camp.radio.size() == n + 1)
	camp.unlocks = kept
	T.force = false


func _flights() -> void:
	var Z = preload("res://scripts/campaign/zones.gd")
	_check("flights: the desert opens with the jungle key", Z.route_block("desert", [], []) == "Defeat the Jungle apex"
		and Z.route_block("desert", ["jungle"], []).begins_with("Not built") or Z.route_block("desert", ["jungle"], []) == "")
	_check("flights: Meridian needs both capstones", Z.route_block("meridian", ["jungle"], ["desert"]).contains("Frost"))
	_check("flights: the Hulk needs all four keys", Z.route_block("hulk", ["jungle", "desert", "frost"], ["desert", "frost"]).contains("Meridian"))
	_check("the landing zone has a dropship pad", camp.outpost("landing").get("pad", false))
	# another zone's section survives this zone's saves
	camp._other_zones["zone.desert"] = {"objectives": {"desert.hive.x": {"state": "complete", "revealed": true}}}
	var d: Dictionary = camp.state_dict()
	_check("other zones' sections are saved back", d.has("zone.desert") and d.has("zone.jungle"))
	Save.write(d)
	var c := CampaignScript.new()
	c.main = main
	c.arena = main.arena
	c.player = main.player
	c.waves = main.waves
	main.world.add_child(c)
	c.setup()
	c.director.disable()
	_check("other zones' sections load and stay", c._other_zones.has("zone.desert") and c.state_dict().has("zone.desert"))
	c.queue_free()
	camp._other_zones.clear()


func _ending() -> void:
	var lines: Array = camp.ending_lines()
	_check("the ending summary has play time, completion, difficulty and kills", lines.size() >= 4
		and str(lines[0]).begins_with("Play time") and str(lines[1]).contains("%") and str(lines[3]).begins_with("Kills"))
	_check("the ending summary has the run's deaths and intel and a verdict", lines.size() == 6
		and str(lines[4]).begins_with("Deaths") and str(lines[5]) != "")
	camp.easiest = "hard"
	camp.difficulty = "normal"
	_check("the easiest difficulty played is recorded", str(camp.state_dict().meta.easiest_difficulty) == "normal")
	camp.difficulty = "normal"
