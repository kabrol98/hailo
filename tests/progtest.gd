extends Node
## Campaign progression test (design doc "New test jobs": progtest): every
## catalogue item applies and removes cleanly; costs and unlock gates match the
## table; buying spends banked salvage only; mods change the weapon state;
## gadgets and the med-injector work; the Phase 3 items (Incinerator, Railgun,
## Mauler, Hive Lance, Plasma Rounds, shield dome, sentry turret, incendiary,
## Shatter Core, grapple, ammo pouches) do what the catalogue says; objectives
## pay; the salvage case follows the difficulty's rule; the economy survives a
## save and load. Jungle zone:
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
	await _items(player)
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
	_check("waves don't restock the armory", get_tree().get_nodes_in_group("weapon_rack").is_empty())
	var hung := func(): return camp._racks.filter(func(r): return r.is_in_group("weapon_pickup")).map(func(r): return r.rack_id)
	_check("the armory holds the stash, outlines for the rest", camp._racks.size() == Weapons.RACK.size()
		and hung.call() == ["carbine", "sidearm"], str(hung.call()))
	camp.unlock("marksman")
	_check("an unlocked weapon goes up on the wall", hung.call() == ["marksman", "carbine", "sidearm"], str(hung.call()))
	var slot: Node = camp._racks.filter(func(r): return r.rack_id == "marksman")[0]
	var kept: Dictionary = camp.loadout.duplicate(true)
	player.combat.take(slot)
	_check("taking it arms you and leaves the loadout alone", player.combat.slot_of("marksman") >= 0 and camp.loadout == kept
		and not hung.call().has("marksman"))
	camp.stock_racks()
	_check("the next visit hangs another", hung.call().has("marksman"))
	camp.unlocks.erase("marksman")
	camp.stock_racks()
	camp.Progression.equip(camp, player)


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
		and camp.radio.size() == 2 and str(camp.radio[0][0]) == "OKAFOR")
	var n: int = camp.radio.size()
	camp.pay(10, 0)
	_check("tutorial: each step plays once", camp.radio.size() == n)
	camp.unlocks["reflex"] = 1
	camp.economy_changed.emit()
	_check("tutorial: the first upgrade is explained", bool(camp.flags.get("tut_upgrade", false)) and camp.radio.size() == n + 1)
	camp.unlocks = kept
	# any zone can come first, so the opening lines mustn't name a place
	var tut: Node = camp.get_node("Tutorial")
	camp.radio.clear()
	camp._place_player(camp.outpost("landing").at)
	tut._fire("start")
	var opening := " ".join(PackedStringArray(preload("res://scripts/campaign/tutorial.gd").STEPS["start"]))
	var places: Array = camp.outposts.map(func(o: Variant) -> String: return str(o.name))
	_check("tutorial: the opening plays and names no outpost", camp.radio.size() > 0 and not places.is_empty()
		and not places.any(func(p: String) -> bool: return opening.contains(p)), str(places))
	T.force = false


func _flights() -> void:
	var Z = preload("res://scripts/campaign/zones.gd")
	_check("flights: Frost opens once the Spire is down", Z.route_block("frost", ["jungle"], []) == "Defeat the Desert apex"
		and Z.route_block("frost", ["jungle", "desert"], []) == "")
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


# ---------------------------------------------------------------- Phase 3 items

const EnemyScript = preload("res://scripts/enemy.gd")
const ProjectileScript = preload("res://scripts/projectile.gd")
const GrenadeScript = preload("res://scripts/grenade.gd")
const Fire = preload("res://scripts/campaign/fire.gd")
const DomeScript = preload("res://scripts/campaign/dome.gd")
const TurretScript = preload("res://scripts/campaign/turret.gd")
const Effects = preload("res://scripts/effects.gd")

var _dummies: Array = []


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


## A test enemy at `at`: 1000 health and no shield unless asked. Frozen ones
## don't think or move but keep their collider (tests aim at them).
func _dummy(type: String, at: Vector3, frozen := true, hp := 1000.0, sh := 0.0) -> Node3D:
	var e: Node3D = EnemyScript.new()
	e.setup(type, 1)
	e.player = main.player
	main.world.add_child(e)
	e.global_position = at
	e.max_health = hp
	e.health = hp
	e.max_shield = sh
	e.shield = sh
	if frozen:
		e.disable_mode = CollisionObject3D.DISABLE_MODE_KEEP_ACTIVE
		e.process_mode = Node.PROCESS_MODE_DISABLED
	_dummies.append(e)
	return e


func _clear_dummies() -> void:
	for e in _dummies:
		if is_instance_valid(e):
			e.queue_free()
	_dummies.clear()


func _ground(p: Vector3) -> Vector3:
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 20.0, p + Vector3.DOWN * 40.0, 1)
	var hit: Dictionary = main.player.get_world_3d().direct_space_state.intersect_ray(q)
	return hit.position if not hit.is_empty() else p


func _items(player: Node) -> void:
	var start: Vector3 = player.global_position
	player.godmode = true
	_item_defs()
	_item_loadout(player)
	await _incinerator(player)
	await _railgun(player)
	await _mauler(player)
	await _hive_lance(player)
	await _plasma_rounds(player)
	await _dome(player)
	await _turret(player)
	await _incendiary(player)
	await _shatter(player)
	await _grapple(player)
	_clear_dummies()
	player.global_position = start
	player.velocity = Vector3.ZERO
	player.health = player.max_health
	player.shield = player.max_shield
	camp.set_loadout(["carbine", "sidearm"], "", "frag", {})
	await _frames(2)


## The new weapons' numbers match the design doc, and wave mode can't get them.
func _item_defs() -> void:
	var d: Dictionary = Weapons.DEFS
	_check("incinerator: an 8 m flame cone that burns for 3 s on a fuel tank", d.incinerator.mode == "flame"
		and absf(float(d.incinerator.range) - 8.0) < 0.01 and absf(float(d.incinerator.burn_time) - 3.0) < 0.01
		and Weapons.uses_battery(Weapons.new_state("incinerator")))
	_check("railgun: a charged shot, 140 damage, through 4 enemies", d.railgun.mode == "rail" and float(d.railgun.damage) == 140.0
		and int(d.railgun.pierce) == 4 and float(d.railgun.charge_time) > 0.0)
	_check("mauler: a 100-round belt, 0.6 s spin-up, slow walk while firing", int(d.mauler.mag) == 100
		and absf(float(d.mauler.charge_time) - 0.6) < 0.01 and d.mauler.has("spin_up") and float(d.mauler.fire_slow) < 1.0)
	_check("hive lance: a charged beam that chains to 2 more", d.hive_lance.mode == "beam" and int(d.hive_lance.chain) == 2)
	var wave_pool: Array = Weapons.RACK + Weapons.START
	for kind: String in Weapons.LOADOUT:
		wave_pool += Weapons.LOADOUT[kind].map(func(g): return g[0])
	_check("the campaign weapons stay out of wave mode's racks, drops and start",
		not ["incinerator", "railgun", "mauler", "hive_lance"].any(func(id): return id in wave_pool))
	# ammo pouches: +25% reserve on human magazine weapons
	var rg := Progression.make_weapon({"railgun": 1, "ammo_pouches": 1}, {}, "railgun")
	var cb := Progression.make_weapon({"carbine": 1, "ammo_pouches": 1}, {}, "carbine")
	var inc := Progression.make_weapon({"incinerator": 1, "ammo_pouches": 1}, {}, "incinerator")
	_check("ammo pouches: +25% max reserve on human weapons", rg.max_reserve == 30 and cb.max_reserve == 400
		and rg.reserve == rg.max_reserve and not inc.has("max_reserve"), "railgun %d, carbine %d" % [rg.max_reserve, cb.max_reserve])
	_check("ammo pouches leave alien weapons alone", not Progression.make_weapon({"ammo_pouches": 1}, {}, "spitter").has("max_reserve"))
	_check("plasma rounds fit the railgun and mauler, not the incinerator", Progression.mod_fits("plasma_rounds", "railgun")
		and Progression.mod_fits("plasma_rounds", "mauler") and not Progression.mod_fits("plasma_rounds", "incinerator"))


## The terminal lists the new items and equips them.
func _item_loadout(player: Node) -> void:
	for id in ["incinerator", "railgun", "mauler", "hive_lance", "plasma_rounds", "shield_dome", "sentry_turret",
			"grapple", "incendiary", "ammo_pouches"]:
		camp.unlocks[id] = 1
	var st: Array = Progression.stash(camp.unlocks)
	_check("the stash lists the new weapons", st.has("incinerator") and st.has("railgun") and st.has("mauler") and st.has("hive_lance"))
	var gs: Array = Progression.owned_of_type(camp.unlocks, "gadget")
	_check("the loadout lists the new gadgets", gs.has("shield_dome") and gs.has("sentry_turret") and gs.has("grapple"))
	camp.set_loadout(["railgun", "hive_lance"], "sentry_turret", "incendiary", {"railgun": "plasma_rounds"})
	_check("the terminal equips them", player.weapons[0].id == "railgun" and player.weapons[1].id == "hive_lance"
		and absf(float(player.weapons[0].get("shield_mult", 1.0)) - 1.4) < 0.01 and player.grenade_type == "incendiary"
		and camp.gadgets.gadget == "sentry_turret")
	var g: Node = camp.gadgets
	for id in ["shield_dome", "sentry_turret", "grapple"]:
		g.equip(id)
		_check("%s: HUD text and ready" % id, g.hud_text().begins_with(str(Progression.ITEMS[id].name).to_upper())
			and absf(g.ready_frac() - 1.0) < 0.01, g.hud_text())


func _incinerator(player: Node) -> void:
	var c = player.combat
	var w := Progression.make_weapon(camp.unlocks, {}, "incinerator")
	var base: Vector3 = player.global_position + Vector3(0, 60, 0)
	var front := _dummy("trooper", base + Vector3(4, 0, 0))
	var behind := _dummy("trooper", base + Vector3(-4, 0, 0))
	var far := _dummy("trooper", base + Vector3(12, 0, 0))
	await _frames(1)
	var from := base + Vector3(0, 1.0, 0)
	var hit: Array = c._flame(w, from, Vector3.RIGHT)
	_check("incinerator: a tick of fire on what's in the cone", hit.has(front) and absf(front.health - 993.0) < 0.01,
		"%.1f" % front.health)
	_check("incinerator: nothing behind or past 8 m", not hit.has(behind) and not hit.has(far)
		and behind.health == 1000.0 and far.health == 1000.0)
	_check("incinerator: the target burns", Fire.burning(front))
	var h0: float = front.health
	await _frames(60)
	_check("incinerator: the burn keeps hurting (8 a second)", h0 - front.health > 5.9 and h0 - front.health < 10.1,
		"%.1f in 1 s" % (h0 - front.health))
	await _frames(150)
	_check("incinerator: the burn ends after 3 s", not Fire.burning(front))
	_clear_dummies()


func _railgun(player: Node) -> void:
	var c = player.combat
	var w := Progression.make_weapon({"railgun": 1}, {}, "railgun")
	var base: Vector3 = player.global_position + Vector3(0, 60, 20)
	var row: Array = []
	for i in 5:
		row.append(_dummy("trooper", base + Vector3(4.0 + i * 2.5, 0, 0)))
	await _frames(1)
	var from := base + Vector3(0, 1.0, 0)
	var hits: Array = c._rail(w, from, from, Vector3.RIGHT)
	var dmg: Array = row.map(func(e): return 1000.0 - float(e.health))
	_check("railgun: 140 damage to each of the first four", dmg.slice(0, 4).all(func(x): return absf(x - 140.0) < 0.01),
		str(dmg))
	_check("railgun: the fifth is untouched", dmg[4] == 0.0 and hits.size() == 4)
	_clear_dummies()


func _mauler(player: Node) -> void:
	camp.set_loadout(["mauler", "carbine"], "", "frag", {})
	var w: Dictionary = player.weapons[0]
	player.scripted = true
	player.switching = 0.0
	player.in_fire = true
	await _frames(18)
	_check("mauler: spinning up, not firing yet", w.ammo == 100 and player.combat.move_mult() < 0.5,
		"ammo %d, pace %.2f" % [w.ammo, player.combat.move_mult()])
	await _frames(42)
	_check("mauler: fires once it's spun up", w.ammo < 100 and w.ammo > 85, "ammo %d" % w.ammo)
	player.in_fire = false
	await _frames(40)
	_check("mauler: spins down and the walk comes back", float(w.charge) == 0.0 and player.combat.move_mult() == 1.0)
	player.scripted = false


func _hive_lance(player: Node) -> void:
	var c = player.combat
	var w := Progression.make_weapon(camp.unlocks, {}, "hive_lance")
	var base: Vector3 = player.global_position + Vector3(0, 60, 40)
	var a := _dummy("trooper", base)
	var b := _dummy("trooper", base + Vector3(6, 0, 0))
	var cc := _dummy("trooper", base + Vector3(12, 0, 0))
	var far := _dummy("trooper", base + Vector3(40, 0, 0))
	await _frames(1)
	var hops: Array = c._chain(w, a, a.global_position + Vector3.UP)
	_check("hive lance: chains to the 2 nearest", hops == [b, cc], str(hops))
	# plasma does 0.7x to health: 100 x 0.7 = 70 > 49, then 49 x 0.7 = 34.3 > 24
	_check("hive lance: each hop does 70% of the last", absf(1000.0 - b.health - 49.0) < 0.1
		and absf(1000.0 - cc.health - 34.3) < 0.1, "%.1f, %.1f" % [1000.0 - b.health, 1000.0 - cc.health])
	_check("hive lance: nothing beyond chain range", far.health == 1000.0)
	_clear_dummies()


func _plasma_rounds(player: Node) -> void:
	var c = player.combat
	var plain := Progression.make_weapon({"carbine": 1}, {}, "carbine")
	var plas := Progression.make_weapon({"carbine": 1, "plasma_rounds": 1}, {"mods": {"carbine": "plasma_rounds"}}, "carbine")
	var base: Vector3 = player.global_position + Vector3(0, 60, 60)
	var e1 := _dummy("trooper", base, true, 1000.0, 100.0)
	var e2 := _dummy("trooper", base + Vector3(5, 0, 0), true, 1000.0, 100.0)
	await _frames(1)
	c._hurt(e1, 20.0, "ballistic", e1.global_position + Vector3.UP * 0.5, plain)
	c._hurt(e2, 20.0, "ballistic", e2.global_position + Vector3.UP * 0.5, plas)
	_check("plasma rounds: 1.4x to shields", absf(100.0 - e2.shield - (100.0 - e1.shield) * 1.4) < 0.01,
		"plain %.1f, plasma %.1f" % [100.0 - e1.shield, 100.0 - e2.shield])
	e1.shield = 0.0
	e2.shield = 0.0
	c._hurt(e1, 20.0, "ballistic", e1.global_position + Vector3.UP * 0.5, plain)
	c._hurt(e2, 20.0, "ballistic", e2.global_position + Vector3.UP * 0.5, plas)
	_check("plasma rounds: 0.85x to health", absf(1000.0 - e1.health - 20.0) < 0.01 and absf(1000.0 - e2.health - 17.0) < 0.01,
		"plain %.1f, plasma %.1f" % [1000.0 - e1.health, 1000.0 - e2.health])
	_clear_dummies()


func _dome(player: Node) -> void:
	var base: Vector3 = player.global_position + Vector3(0, 60, 80)
	var dome: Node3D = DomeScript.new()
	main.world.add_child(dome)
	dome.global_position = base
	var inside := _dummy("trooper", base)
	var outside := _dummy("trooper", base + Vector3(8, 0, 0))
	await _frames(2)
	# an enemy bolt from outside, at the middle
	var bolt := ProjectileScript.new()
	bolt.vel = Vector3(-36, 0, 0)
	bolt.damage = 10.0
	bolt.from_player = false
	main.world.add_child(bolt)
	bolt.global_position = base + Vector3(10, 1.0, 0.0)
	await _frames(15)
	_check("dome: an enemy bolt stops on it", not is_instance_valid(bolt) and dome.blocked == 1, "blocked %d" % dome.blocked)
	# a player's bolt from outside goes through to the enemy inside
	var shot := ProjectileScript.new()
	shot.vel = Vector3(-60, 0, 0)
	shot.damage = 10.0
	shot.kind = "ballistic"
	shot.from_player = true
	main.world.add_child(shot)
	shot.global_position = base + Vector3(5, 1.0, 0.0)
	await _frames(10)
	_check("dome: the player's shots pass through", inside.health < 1000.0 and dome.blocked == 1, "%.1f" % inside.health)
	var space: PhysicsDirectSpaceState3D = main.player.get_world_3d().direct_space_state
	var beam := space.intersect_ray(PhysicsRayQueryParameters3D.create(base + Vector3(10, 1, 0), base + Vector3(0, 1, 0), ProjectileScript.ENEMY_FIRE_MASK))
	_check("dome: a lancer's beam stops on it", not beam.is_empty() and beam.collider == dome)
	var out_in := space.intersect_ray(PhysicsRayQueryParameters3D.create(base + Vector3(0, 1, 0), base + Vector3(10, 1, 0), ProjectileScript.ENEMY_FIRE_MASK))
	_check("dome: fire from inside gets out", out_in.is_empty() or out_in.collider != dome)
	var hp_in: float = inside.health
	Effects.explode(dome, base + Vector3(4.0, 0.1, 0), 4.0, 100.0, "explosive", null)
	_check("dome: shelters what's inside from a blast", inside.health == hp_in and outside.health < 1000.0,
		"inside %.1f, outside %.1f" % [inside.health, outside.health])
	dome.life = 0.05
	await _frames(5)
	_check("dome: gone when its time is up", not is_instance_valid(dome))
	# the gadget: a 6 s dome and a 45 s cooldown
	var g: Node = camp.gadgets
	g.equip("shield_dome")
	_check("dome gadget deploys one", g.use_gadget() and is_instance_valid(g.dome) and absf(float(g.dome.life) - 6.0) < 0.1)
	_check("dome gadget: 45 s cooldown", not g.use_gadget() and g.cooldown > 44.0 and g.ready_frac() < 0.05
		and g.hud_text().contains("UP"), g.hud_text())
	g.dome.queue_free()
	await _frames(2)
	_check("dome gadget: the HUD copes once it's gone", g.hud_text().begins_with("SHIELD DOME") and not g.hud_text().contains("UP"),
		g.hud_text())
	_clear_dummies()


func _turret(player: Node) -> void:
	var base: Vector3 = player.global_position + Vector3(0, 60, 100)
	var tur: Node3D = TurretScript.new()
	tur.player = player
	main.world.add_child(tur)
	tur.global_position = base
	var tgt := _dummy("stalker", base + Vector3(0, 0, -8), true, 40.0)
	var near := _dummy("trooper", base + Vector3(9, 0, 8), true, 5000.0)
	await _frames(1)
	for i in 240:
		if not tgt.alive:
			break
		await get_tree().physics_frame
	_check("turret: kills an enemy in sight", not tgt.alive and tur.shots > 0, "shots %d, hp %.0f" % [tur.shots, tgt.health])
	_check("turret: enemies nearer it than the player aim at it", near.decoy == tur and near._aim_node() == tur)
	var bolt := ProjectileScript.new()
	bolt.vel = Vector3(-36, 0, 0)
	bolt.damage = 15.0
	bolt.from_player = false
	main.world.add_child(bolt)
	bolt.global_position = base + Vector3(6, 0.8, 0)
	await _frames(15)
	_check("turret: enemy fire hits it", absf(float(tur.health) - 185.0) < 0.01, "%.1f" % tur.health)
	Effects.explode(tur, base + Vector3(1.0, 0.2, 0), 4.0, 100.0, "explosive", player)
	_check("turret: the player's own blasts spare it", absf(float(tur.health) - 185.0) < 0.01)
	_check("turret: 200 HP, then it breaks", tur.take_damage(190.0, "plasma", base) == "kill" and not tur.alive
		and near.decoy == null and near._aim_node() == player)
	await _frames(2)
	# the gadget: 30 s, 60 s cooldown
	var g: Node = camp.gadgets
	g.equip("sentry_turret")
	_check("turret gadget deploys one for 30 s", g.use_gadget() and is_instance_valid(g.turret)
		and absf(float(g.turret.life) - 30.0) < 0.1 and float(g.turret.health) == 200.0)
	_check("turret gadget: 60 s cooldown", not g.use_gadget() and g.cooldown > 59.0 and g.hud_text().contains("HP"), g.hud_text())
	g.turret.life = 0.05
	await _frames(5)
	_check("turret: gone when its time is up", not is_instance_valid(g.turret) and not g.hud_text().contains("HP"), g.hud_text())
	_clear_dummies()


func _incendiary(player: Node) -> void:
	var gp := _ground(player.global_position + Vector3(7, 0, 0))
	var tgt := _dummy("trooper", gp)
	await _frames(1)
	var gren: RigidBody3D = GrenadeScript.new()
	gren.kind = "incendiary"
	gren.thrower = player
	main.world.add_child(gren)
	gren.global_position = gp + Vector3.UP * 0.5
	gren.freeze = true
	gren.fuse = 0.0
	await _frames(2)
	var areas := get_tree().get_nodes_in_group("fire_area")
	_check("incendiary: leaves a burning area", areas.size() == 1 and not is_instance_valid(gren))
	if areas.is_empty():
		_clear_dummies()
		return
	var area: Node3D = areas[0]
	_check("incendiary: 4 m for 6 s", absf(float(area.radius) - 4.0) < 0.01 and float(area.life) > 5.9)
	await _frames(60)
	var lost: float = 1000.0 - float(tgt.health)
	_check("incendiary: burns what stands in it", lost >= 12.0 and lost < 30.0 and Fire.burning(tgt), "%.1f in 1 s" % lost)
	_check("incendiary: not the player", not Fire.flammable(player))
	area.life = 0.05
	await _frames(5)
	_check("incendiary: the fire goes out", get_tree().get_nodes_in_group("fire_area").is_empty())
	_clear_dummies()


func _shatter(player: Node) -> void:
	var near := _dummy("trooper", _ground(player.global_position + Vector3(3, 0, 0)) + Vector3.UP * 0.2, false)
	var far := _dummy("trooper", _ground(player.global_position + Vector3(12, 0, 0)) + Vector3.UP * 0.2, false)
	await _frames(10)
	player.godmode = false
	player.shield = 5.0
	camp.unlocks.erase("shatter_core")
	player.take_damage(10.0, "melee", near.global_position)
	_check("no Shatter Core, no stun", near.stun_t <= 0.0)
	camp.unlocks["shatter_core"] = 1
	player.shield = 5.0
	player.take_damage(10.0, "melee", near.global_position)
	player.godmode = true
	_check("shatter core: the shield breaking stuns enemies within 6 m for 1.5 s", absf(near.stun_t - 1.5) < 0.01 and far.stun_t <= 0.0,
		"near %.2f, far %.2f" % [near.stun_t, far.stun_t])
	var at: Vector3 = near.global_position
	await _frames(30)
	var moved := Vector2(near.global_position.x - at.x, near.global_position.z - at.z).length()
	_check("shatter core: a stunned enemy stands still", moved < 0.3 and near.stun_t > 0.9 and near.stun_t < 1.1,
		"moved %.2f, %.2f s left" % [moved, near.stun_t])
	await _frames(70)
	_check("shatter core: the stun wears off", near.stun_t <= 0.0)
	camp.unlocks.erase("shatter_core")
	player.health = player.max_health
	player.shield = player.max_shield
	_clear_dummies()


func _grapple(player: Node) -> void:
	var start: Vector3 = player.global_position
	var sky := start + Vector3(0, 60, 0)
	player.global_position = sky
	player.velocity = Vector3.ZERO
	player.rotation.y = 0.0
	player.head.rotation.x = 0.0
	var wall := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(8, 8, 0.5)
	cs.shape = bs
	wall.add_child(cs)
	main.world.add_child(wall)
	wall.global_position = sky + Vector3(0, 1.6, -15.25)
	await _frames(1)
	var g: Node = camp.gadgets
	g.equip("grapple")
	player.global_position = sky
	player.velocity = Vector3.ZERO
	_check("grapple: hooks a wall 15 m away", g.use_gadget() and g.cooldown > 7.0)
	var from: Vector3 = player.global_position
	var expect := Vector2(g.hook.x - from.x, g.hook.z - from.z).length()
	for i in 120:
		if g._hook_t <= 0.0:
			break
		await get_tree().physics_frame
	var moved := Vector2(player.global_position.x - from.x, player.global_position.z - from.z).length()
	_check("grapple: pulls the player to it", absf(expect - 14.2) < 0.3 and absf(moved - expect) < 0.8,
		"moved %.1f m of %.1f" % [moved, expect])
	_check("grapple: then a cooldown", not g.use_gadget())
	# out of reach: 30 m
	wall.global_position = player.global_position + Vector3(0, 1.6, -30.0)
	player.velocity = Vector3.ZERO
	await _frames(1)
	g.cooldown = 0.0
	_check("grapple: nothing past 25 m", not g.grapple() and not g.use_gadget())
	wall.queue_free()
	player.global_position = start
	player.velocity = Vector3.ZERO
	await _frames(2)
