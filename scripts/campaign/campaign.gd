extends Node
## The campaign mode controller (design doc "Technical architecture"): owns a
## zone's clock, objectives, outposts and save, and runs the enemy population
## through director.gd. main.gd makes one when a zone is loaded.
##
## - Objectives come from the zone script's hives(), holdouts(), uplinks() and
##   sites() and tick twice a second. Their ids are "<zone>.<kind>.<id>".
## - Outposts: the zone's outposts() (home and the landing zone, held from the
##   start) plus every completed objective with an `outpost` spec. Walking into
##   one refills health and ammo and saves; fast travel (map screen) goes
##   between them and completed uplinks when no enemy is fighting within
##   TRAVEL_SAFE m and no holdout runs.
## - Death: the player respawns at the captured outpost nearest where they
##   fell; active objectives reset; the clock keeps running.
## - Saves (save.gd) when an objective completes, at outpost visits, on fast
##   travel and on quit. No mid-fight save.
##
## start_new (static): main.gd's New campaign sets it so the zone ignores the
## old save; the first save then overwrites it.

signal objective_changed(o: Node)
signal tracked_changed
## Salvage, cores, keys or unlocks changed (HUD, terminal).
signal economy_changed

const Radio = preload("res://scripts/campaign/radio.gd")
const Save = preload("res://scripts/campaign/save.gd")
const ClockScript = preload("res://scripts/campaign/clock.gd")
const DirectorScript = preload("res://scripts/campaign/director.gd")
const HiveScript = preload("res://scripts/campaign/hive.gd")
const HoldoutScript = preload("res://scripts/campaign/holdout.gd")
const UplinkScript = preload("res://scripts/campaign/uplink.gd")
const SiteScript = preload("res://scripts/campaign/site.gd")
const CutsceneScript = preload("res://scripts/cutscene/scene.gd")
const SurvivorsScript = preload("res://scripts/campaign/survivors.gd")
const Callouts = preload("res://scripts/campaign/callouts.gd")
const EscortScript = preload("res://scripts/campaign/escort.gd")
const Progression = preload("res://scripts/campaign/progression.gd")
const GadgetsScript = preload("res://scripts/campaign/gadgets.gd")
const TutorialScript = preload("res://scripts/campaign/tutorial.gd")
const ApexScript = preload("res://scripts/campaign/apex.gd")
const EventsScript = preload("res://scripts/campaign/events.gd")
const BlightScript = preload("res://scripts/campaign/blight.gd")
const HazardsScript = preload("res://scripts/campaign/hazards.gd")
const Dressing = preload("res://scripts/campaign/outposts/dressing.gd")
const SabotageScript = preload("res://scripts/campaign/sabotage.gd")
const EnemyScript = preload("res://scripts/enemy.gd")
const AmmoCache = preload("res://scripts/ammo_cache.gd")
const Difficulty = preload("res://scripts/difficulty.gd")
const Weapons = preload("res://scripts/weapons.gd")
const Sfx = preload("res://scripts/sfx.gd")

const TICK := 0.5
const OUTPOST_RADIUS := 12.0
## Leave an outpost by this much before the next visit counts again.
const OUTPOST_LEAVE := 30.0
const TRAVEL_SAFE := 60.0
const RESPAWN_DELAY := 2.5
## Walk this close to the salvage case to pick it up.
const CASE_RADIUS := 2.2
## Hold interact this long at an outpost terminal to open it.
const TERMINAL_HOLD := 0.4
## Rewards per objective kind: [salvage per tier, cores per tier] (design doc
## "Currencies"). Apex hunts pay their own (apex.gd); a hive cleared before its
## full alert pays UNSEEN_BONUS more salvage.
const REWARDS := {"hive": [150, 2], "holdout": [300, 2], "uplink": [100, 0], "cache": [250, 0],
	"nest": [100, 1], "pod": [100, 1], "intel": [0, 0], "sabotage": [100, 0], "escort": [200, 1]}
const CAPSTONE_REWARD := [500, 4]
const UNSEEN_BONUS := 0.5

static var start_new := false

var main: Node
var arena: Node
var player: Node3D
var waves: Node
var zone := ""
var tier := 1
var clock: Node
var director: Node
## World events, blight and the zone's hazard (events.gd, blight.gd, hazards.gd).
var events: Node
var blight: Node
var hazards: Node
var objectives: Array = []
var by_id := {}
var hives: Array = []
var holdouts: Array = []
var uplinks: Array = []
var sites: Array = []
## [{id, name, at: Vector3, captured: bool, from: objective id or ""}]
var outposts: Array = []
## outpost id -> its dressing (outposts/dressing.gd), for the ids it has a site for
var dressings := {}
var tracked: Node = null
var play_time := 0.0
var intel_read: Array = []
var flags := {}
var difficulty := "normal"
## Black-screen fade for fast travel and respawns (campaign_hud.gd draws it).
var fade := 0.0
## The prompt objectives show this frame (hold E to ...), and its fill.
var prompt := ""
var prompt_fill := 0.0
## Radio lines playing (intel logs): [[speaker, text], ...]
var transmission := Radio.new()
var radio: Array:
	get: return transmission.lines
var radio_t: float:
	get: return transmission.remaining
var _prompt_frame := -1
var _prompt_tick := -10
var _t := 0.0
var _at_outpost := ""
var _left_outpost := true
var _ready_done := false
var _respawning := false
var _death_pos := Vector3.ZERO
var _cache_nodes: Array = []
## Times the player went down this session.
var deaths := 0
## Currencies (design doc "Progression"): salvage earned since the last
## outpost visit is carried (dropped on death); visiting an outpost banks it.
## Cores and keys are banked when earned and never lost.
var salvage_carried := 0
var salvage_banked := 0
var cores := 0
## Apex keys, by zone id.
var keys: Array = []
## The easiest difficulty this campaign has been played on (design doc
## "Difficulty presets": a completion is recorded at it).
var easiest := ""
## Kills in earlier sessions (the save's meta.kills); director.kills counts this one.
var kills_before := 0
## Catalogue item id -> level owned (progression.gd applies them).
var unlocks := {}
## Two weapons from the stash, a gadget, a grenade type and a mod per weapon.
var loadout := {}
## Zones the player has set foot in: their catalogue items are for sale.
var zones_reached: Array = []
var gadgets: Node
## The salvage dropped at the last death: {position: Vector3, amount: int},
## or {} (design doc "Death").
var death_case := {}
var _case_node: Node3D
## The main base's armory slots (weapon_pickup.gd).
var _racks: Array = []
## Terminal posts at captured outposts: [{id: outpost id, at: Vector3}]
var _terminals: Array = []
## The save's sections for other zones ("zone.<id>"), written back unchanged.
var _other_zones := {}
## Zones whose capstone holdout is captured (opens flights, adaptation).
var capstones: Array = []


## A zone's own atmosphere tweaks (its registry entry's "atmosphere", same
## shape as a level's), over the wave level's: its sight lines run 300 m+.
func _zone_atmosphere() -> void:
	var za: Dictionary = main.Zones.info().get("atmosphere", {})
	var ov: Dictionary = main.atmosphere.overrides.duplicate(true)
	for k in za:
		var d: Dictionary = ov.get(k, {})
		d.merge(za[k], true)
		ov[k] = d
	main.atmosphere.overrides = ov


func setup() -> void:
	# Stills pause the tree mid-transmission (e.g. --sandstorm). Match
	# Soundscape's silent capture path and retain the normal subtitle timer.
	transmission.simulate = DisplayServer.get_name() == "headless" or OS.get_cmdline_user_args().has("--views")
	add_child(transmission)
	zone = main.Zones.current
	tier = int(main.Zones.info().tier)
	clock = ClockScript.new()
	difficulty = main.Zones.difficulty if main.Zones.difficulty != "" else Difficulty.level
	clock.name = "Clock"
	clock.atmosphere = main.atmosphere
	_zone_atmosphere()
	clock.phase_changed.connect(_on_phase_changed)
	add_child(clock)
	director = DirectorScript.new()
	director.name = "Director"
	director.main = main
	director.arena = arena
	director.player = player
	director.tier = tier
	add_child(director)
	director.setup()
	_build_objectives()
	_build_outposts()
	unlocks = Progression.START_UNLOCKS.duplicate()
	loadout = Progression.START_LOADOUT.duplicate(true)
	gadgets = GadgetsScript.new()
	gadgets.name = "Gadgets"
	gadgets.campaign = self
	gadgets.player = player
	add_child(gadgets)
	# the wave map's armory: here it holds the stash, not the waves' restock
	for r in get_tree().get_nodes_in_group("weapon_rack"):
		r.remove_from_group("weapon_rack")
		_racks.append(r)
	var d := {} if start_new else Save.read()
	start_new = false
	var loaded := not d.is_empty()
	if loaded:
		_load(d)
	if not zones_reached.has(zone):
		_opening = true
		zones_reached.append(zone)
	for k in Progression.START_UNLOCKS:
		unlocks[k] = maxi(int(unlocks.get(k, 0)), 1)
	Progression.apply(self, player)
	stock_racks()
	gadgets.equip(str(loadout.get("gadget", "")))
	if not player.has_meta(&"weapons_loaded"):
		Progression.equip(self, player)
	if not loaded:
		player.grenades = player.max_grenades
		player.injectors = player.max_injectors
		flags["created"] = Time.get_datetime_string_from_system()
		save()   # a new campaign starts its save at once
	Difficulty.level = difficulty
	for o in outposts:
		if o.captured:
			_build_outpost(o)
	_setup_world(d)
	if not death_case.is_empty():
		_drop_case_node()
	if loaded and play_time > 300.0:
		# a campaign started before the guided opening existed
		for k in ["start", "spotted"]:
			flags["tut_" + k] = true
	SurvivorsScript.place(self)
	var tut := TutorialScript.new()
	tut.name = "Tutorial"
	tut.campaign = self
	add_child(tut)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--track="):
			# debug / tests: track (and reveal) an objective, "hive.ruins"
			var tid := "%s.%s" % [zone, a.get_slice("=", 1)]
			if by_id.has(tid):
				by_id[tid].reveal()
				tracked = by_id[tid]
			else:
				push_error("--track: no objective '%s' (ids: %s)" % [tid, ", ".join(PackedStringArray(by_id.keys()))])
	_auto_track()
	print("Campaign: zone %s, %d objectives (%d revealed), %d outposts, clock %.2f %s" % [zone, objectives.size(),
		objectives.filter(func(o): return o.revealed).size(), outposts.size(), clock.t, clock.phase])


## World events, blight and hazards, with their saved state from `d`.
func _setup_world(d: Dictionary) -> void:
	var zd: Dictionary = d.get("zone." + zone, {})
	hazards = HazardsScript.new()
	hazards.name = "Hazards"
	hazards.campaign = self
	add_child(hazards)
	hazards.setup()
	blight = BlightScript.new()
	blight.name = "Blight"
	blight.campaign = self
	add_child(blight)
	blight.setup()
	blight.load_state(zd.get("blight", {}))
	events = EventsScript.new()
	events.name = "Events"
	events.campaign = self
	add_child(events)
	events.setup()
	events.load_state(zd.get("events", {}))
	director.blight = blight
	director.hazards = hazards


func _build_objectives() -> void:
	var lists := {"hive": [], "holdout": [], "uplink": [], "site": []}
	if arena.has_method("hives"):
		lists.hive = arena.hives()
	if arena.has_method("holdouts"):
		lists.holdout = arena.holdouts()
	if arena.has_method("uplinks"):
		lists.uplink = arena.uplinks()
	if arena.has_method("sites"):
		lists.site = arena.sites()
	if arena.has_method("apex") and not arena.apex().is_empty():
		lists["apex"] = [arena.apex()]
	if arena.has_method("sabotages"):
		lists["sabotage"] = arena.sabotages()
	if arena.has_method("escorts"):
		lists["escort"] = arena.escorts()
	for k in lists:
		for spec in lists[k]:
			var o: Node
			match k:
				"hive":
					o = HiveScript.new()
				"holdout":
					o = HoldoutScript.new()
					o.waves = waves
				"uplink":
					o = UplinkScript.new()
				"apex":
					# a zone can run its own (the Hulk's finale.gd)
					if (spec as Dictionary).has("script"):
						o = (load(str(spec.script)) as GDScript).new()
					else:
						o = ApexScript.new()
				"sabotage":
					o = SabotageScript.new()
				"escort":
					o = EscortScript.new()
				_:
					o = SiteScript.new()
			var s := (spec as Dictionary).duplicate()
			s["tier"] = int(s.get("tier", tier))
			var k2: String = k if k != "site" else str(s.kind)
			s["id"] = "%s.%s.%s" % [zone, k2, s.id]
			s["reveals"] = (s.get("reveals", []) as Array).map(func(r): return "%s.%s" % [zone, r])
			o.player = player
			o.campaign = self
			o.name = str(s.id).replace(".", "_")
			add_child(o)
			for sid in s.get("squads", []):
				var sq = director.by_id[sid]
				sq.owner_obj = o
				o.squads.append(sq)
			o.setup(s, arena)
			o.changed.connect(_on_objective_changed)
			o.completed.connect(_on_objective_completed)
			if o.has_signal("released"):
				o.released.connect(enemy_spawned)
			objectives.append(o)
			by_id[o.id] = o
			match k:
				"hive":
					hives.append(o)
				"holdout":
					holdouts.append(o)
				"uplink":
					uplinks.append(o)
				"apex", "sabotage", "escort":
					pass
				_:
					sites.append(o)


func _build_outposts() -> void:
	if arena.has_method("outposts"):
		for spec in arena.outposts():
			outposts.append({"id": spec.id, "name": spec.name, "at": _ground(spec.at), "captured": true, "from": "",
				"pad": bool(spec.get("pad", false))})
	for o in objectives:
		if not o.outpost.is_empty():
			outposts.append({"id": o.id, "name": o.outpost.name, "at": _ground(o.outpost.at), "captured": false, "from": o.id,
				"pad": bool(o.outpost.get("pad", false))})
	for op in outposts:
		if Dressing.SITES.has(op.id):
			var dress := Dressing.new()
			dress.player = player
			add_child(dress)
			dress.setup(op, arena)
			dressings[op.id] = dress


func _ground(p: Vector3) -> Vector3:
	return Vector3(p.x, arena.floor_at(p), p.z)


## An objective spawned an enemy outside its squads (pods, uplink waves).
func enemy_spawned(e: Node) -> void:
	director.add_extra(e)


func set_prompt(text: String, fill := 0.0) -> void:
	prompt = text.replace("E / X", "X" if main != null and main.Gamepad.active else "E")
	prompt_fill = clampf(fill, 0.0, 1.0)
	_prompt_frame = Engine.get_process_frames()
	_prompt_tick = Engine.get_physics_frames()


## The prompt, if an objective set one this frame or the last, counted in
## drawn frames or in physics ticks: some set it from one, some from the other,
## and either can be the faster. Set it every frame, never from tick().
func current_prompt() -> String:
	return prompt if Engine.get_process_frames() - _prompt_frame <= 1 or Engine.get_physics_frames() - _prompt_tick <= 1 else ""


# ---------------------------------------------------------------- tick

func _process(delta: float) -> void:
	play_time += delta
	_terminal_hold(delta)


func _physics_process(delta: float) -> void:
	_t -= delta
	if _t > 0.0:
		return
	_t = TICK
	if not director.nav_ready:
		return
	if not _ready_done:
		_ready_done = true
		if OS.get_cmdline_user_args().has("--holdout") and not holdouts.is_empty():
			holdouts[0].activate()
	for o in objectives:
		o.tick(TICK)
	if player == null or not is_instance_valid(player) or not player.is_alive():
		return
	_check_outposts()
	_check_case()
	if player.autobot:
		_drive_bot()
	if main.autotest and Engine.get_physics_frames() % 600 < 30:
		var done := objectives.filter(func(o): return o.is_complete()).size()
		print("CAMPAIGN objectives=%d/%d tracked=%s clock=%.3f %s ammo=%d" % [done, objectives.size(),
			tracked.id if tracked != null else "-", clock.t, clock.phase, _ammo_total()])


## Autotest: the bot heads for a running holdout's beacon, else the tracked
## objective, and fast-travels to an outpost when every weapon is dry.
func _drive_bot() -> void:
	var goal: Node = tracked
	for o in holdouts:
		if o.blocks_travel():
			goal = o
	player.bot_goal = (goal.bot_target() if goal.has_method("bot_target") else (goal.bot_goal() if goal.has_method("bot_goal") else goal.center)) if goal != null else null
	if goal != null and goal.has_method("bot_spot"):
		player.bot_goal = goal.bot_spot()   # round what the navmesh doesn't know (the Hulk's fallen Colossus)
	player.bot_restock = false
	if events != null and events.drive_bot(player):
		return   # defending a counterattack or the First Night nearby
	if _respawning:
		return
	var dry: bool = player.weapons.all(func(st): return Weapons.is_empty(st))
	if (dry or _ammo_frac() < 0.25) and goal != null and goal.has_method("bot_resupply") and goal.bot_resupply() is Vector3:
		# a fight with its own supply drop (the Hulk's finale; low counts:
		# a plasma battery's trickle never reads as dry)
		player.bot_goal = goal.bot_resupply()
		player.bot_restock = true
		return
	# don't start a holdout or an apex fight low (no cache, no fast travel)
	var low: bool = goal != null and goal.kind in ["holdout", "apex"] and goal.state == "dormant" and _ammo_frac() < 0.6
	if not dry and not low:
		return
	var pp := player.global_position
	if travel_blocked() == "":
		var pts := travel_points()
		pts.sort_custom(func(a, b): return _flat(a.at, pp) < _flat(b.at, pp))
		if dry:
			print("CAMPAIGN bot out of ammo: travelling to %s" % pts[0].id)
		else:
			print("CAMPAIGN bot low on ammo before %s: restocking" % goal.id)
		travel(pts[0].id)
	elif goal != null and goal.kind == "apex" and goal.has_method("bot_cache") and goal.bot_cache() != Vector3.INF:
		player.bot_goal = goal.bot_cache()   # the arena's own cache: no reset
		player.bot_restock = true
	elif goal != null and goal.has_method("bot_resupply") and goal.bot_resupply() is Vector3:
		player.bot_goal = goal.bot_resupply()
		player.bot_restock = true
	elif goal == null or not goal.blocks_travel() or goal.kind == "apex":
		# enemies close and nothing to shoot them with (or too little to
		# start a boss fight or holdout with): walk back to an outpost and
		# restock there. Dry, the bot stops fighting on the way. Out of an
		# apex arena the boss resets, which frees fast travel once the
		# chasers lose it; until then it keeps walking (low used to send it
		# straight back into the reset arena, round and round).
		var home := {}
		for o in outposts:
			if o.captured and (home.is_empty() or _flat(o.at, pp) < _flat(home.at, pp)):
				home = o
		if not home.is_empty():
			player.bot_goal = home.at
			player.bot_restock = dry


## Mean fill of the player's weapons (magazine + reserve, or battery).
func _ammo_frac() -> float:
	var sum := 0.0
	for st in player.weapons:
		if Weapons.uses_mag(st):
			sum += float(st.ammo + st.reserve) / float(maxi(st.mag + st.max_reserve, 1))
		else:
			sum += float(st.battery)
	return sum / maxf(player.weapons.size(), 1.0)


func _ammo_total() -> int:
	var n := 0
	for st in player.weapons:
		n += int(st.get("ammo", 0)) + int(st.get("reserve", 0)) + int(float(st.get("battery", 0.0)) * 100.0)
	return n


func _check_outposts() -> void:
	var pp := player.global_position
	var near := ""
	var nearest := 1e9
	for o in outposts:
		if not o.captured:
			continue
		var d := _flat(o.at, pp)
		nearest = minf(nearest, d)
		if d <= OUTPOST_RADIUS:
			near = o.id
	if near != "" and _left_outpost:
		_left_outpost = false
		_at_outpost = near
		_visit(outpost(near))
	elif nearest > OUTPOST_LEAVE:
		_left_outpost = true


func _visit(o: Dictionary) -> void:
	var low: bool = player.health < player.max_health - 1.0
	player.health = player.max_health
	player.restock_all()
	stock_racks()
	player.notify("%s  ·  resupplied%s  ·  progress saved" % [o.name.to_upper(), ", healed" if low else ""])
	print("CAMPAIGN visit %s" % o.id)
	bank_salvage()
	if player.autobot:
		var bought := Progression.bot_shop(self)
		if not bought.is_empty():
			print("CAMPAIGN bot bought %s (banked %d, cores %d)" % [", ".join(PackedStringArray(bought)), salvage_banked, cores])
			Progression.apply(self, player)
			player.restock_all()
	save()


func outpost(id: String) -> Dictionary:
	for o in outposts:
		if o.id == id:
			return o
	return {}


# ---------------------------------------------------------------- objectives

func _on_objective_changed(o: Node) -> void:
	objective_changed.emit(o)


func _on_objective_completed(o: Node) -> void:
	var lines: Array = []
	for rid in o.reveals:
		if by_id.has(rid) and not by_id[rid].revealed:
			by_id[rid].reveal()
			lines.append(by_id[rid].title)
	if not o.outpost.is_empty():
		var op := outpost(o.id)
		op.captured = true
		_build_outpost(op)
		lines.push_front("Outpost captured: %s" % op.name)
	if o.kind == "hive":
		for op in outposts:
			refresh_outpost(op.id)   # the last hive takes the raids with it
	if o.kind == "uplink":
		lines.push_front("Fast travel point")
	if o.has_method("result_text") and o.result_text() != "":
		lines.push_front(o.result_text())
	_reward(o, lines)
	main.hud.show_banner(("%s CLEARED" % o.title.to_upper()) if o.kind == "hive" else ("%s COMPLETE" % o.title.to_upper()),
		"\n".join(PackedStringArray(lines.map(func(x): return str(x)))) if not lines.is_empty() else "", 5.0)
	if tracked == o:
		tracked = null
		_auto_track()
	save()
	if AFTER.has(o.id):
		_play_when_quiet(AFTER[o.id])


## Revealed, unfinished objectives, nearest first.
func open_objectives() -> Array:
	var pp := player.global_position
	var out := objectives.filter(func(o): return o.revealed and not o.is_complete() and not (o.has_method("locked") and o.locked()))
	# nearest first, but the zone's big fights after the rest: the capstone
	# holdout and the apex (a fresh arrival following the tracker otherwise
	# met the capstone first, as it sits mid-zone), and the finale last. A zone
	# that is one journey numbers its stretches instead (`leg` in the specs)
	out.sort_custom(func(a, b):
		if a.leg != b.leg:
			return a.leg < b.leg
		if _track_rank(a) != _track_rank(b):
			return _track_rank(a) < _track_rank(b)
		return _flat(a.center, pp) < _flat(b.center, pp))
	return out


static func _track_rank(o: Node) -> int:
	if o.has_method("locked"):
		return 2
	if o.kind == "apex" or (o.kind == "holdout" and o.get("capstone") == true):
		return 1
	return 0


func track(o: Node) -> void:
	tracked = o
	tracked_changed.emit()


func track_next() -> void:
	var open := open_objectives()
	if open.is_empty():
		track(null)
		return
	var i := open.find(tracked)
	track(open[(i + 1) % open.size()])
	player.notify("TRACKING  %s" % tracked.title.to_upper())


func _auto_track() -> void:
	if tracked != null and is_instance_valid(tracked) and not tracked.is_complete():
		return
	var open := open_objectives()
	track(open[0] if not open.is_empty() else null)


## Share of objectives complete, 0..100.
func completion() -> int:
	if objectives.is_empty():
		return 0
	return int(round(100.0 * objectives.filter(func(o): return o.is_complete()).size() / objectives.size()))


## Queue radio lines ("SPEAKER: text") after any already playing.
func say(lines: Array) -> void:
	transmission.enqueue(lines)


## Say a callouts.gd line, once a session. `urgent` cuts in on whatever is
## playing: a warning that waits its turn is about something already over.
var _called := {}


func call_out(key: String, urgent := false) -> void:
	if _called.has(key) or not Callouts.LINES.has(key):
		return
	_called[key] = true
	transmission.enqueue(Callouts.LINES[key], urgent)


var cutscene: Node


## Play scripts/cutscene/<id>.gd, once a campaign, with `props` set on it.
## Returns it (await its `finished`), or null when it doesn't play: bot runs,
## tests, or already seen.
func play_scene(id: String, props := {}) -> Node:
	if not will_play(id):
		return null
	flags["scene_" + id] = true
	cutscene = load("res://scripts/cutscene/%s.gd" % id).new()
	for k in props:
		cutscene.set(k, props[k])
	cutscene.play(self)
	return cutscene


## Whether play_scene(id) would play it now.
func will_play(id: String) -> bool:
	return not flags.has("scene_" + id) and main.state == "playing" and CutsceneScript.allowed(main)


## How each zone begins, the first time the campaign gets there.
const OPENINGS := {"jungle": "kestrel_falls", "desert": "shot_down", "frost": "whiteout", "meridian": "last_flights", "hulk": "against_orders"}
## And what follows an objective, once the shooting and the radio stop.
const AFTER := {"desert.intel.wreck": "other_voice", "frost.holdout.array": "what_they_did"}
var _opening := false


func _play_when_quiet(id: String) -> void:
	var calm := 0.0
	while calm < 3.0:
		await get_tree().create_timer(0.5, false).timeout
		if flags.has("scene_" + id) or not CutsceneScript.allowed(main):
			return
		var pp := player.global_position
		var fought := get_tree().get_nodes_in_group("enemy").any(func(e): return e.alive and (not e.aware or e.awareness == "combat") and e.global_position.distance_to(pp) < 45.0)
		var busy: bool = fought or not transmission.lines.is_empty() or not player.is_alive() or cutscene != null and is_instance_valid(cutscene)
		calm = 0.0 if busy else calm + 0.5
	play_scene(id)


func play_opening() -> void:
	if _opening:
		_opening = false
		if OPENINGS.has(zone):
			play_scene(OPENINGS[zone])


func play_intel(site: Node) -> void:
	if not intel_read.has(site.id):
		intel_read.append(site.id)
	transmission.enqueue(site.text, true)
	Sfx.play_ui(self, "pickup", -4.0)


# ---------------------------------------------------------------- economy

## Pay an objective's reward and grant the unlocks it carries (the first hive
## gives the Breacher, the first uplink the Marksman). Adds banner lines.
func _reward(o: Node, lines: Array) -> void:
	var r: Array = REWARDS.get(o.kind, [0, 0])
	if o.kind == "holdout" and o.get("capstone") == true:
		r = CAPSTONE_REWARD
		if not capstones.has(zone):
			capstones.append(zone)
			# events.gd reads {zone: tier} for adaptation
			var caps: Dictionary = flags.get("capstones", {})
			caps[zone] = tier
			flags["capstones"] = caps
			lines.append("Dropship routes updated")
	var t: int = maxi(o.tier, 1)
	var salvage: int = int(r[0]) * t
	var cores_n: int = int(r[1]) * t
	if o.get("reward_cores") != null:
		cores_n = int(o.reward_cores)
	if o.kind == "hive" and o.get("unseen") == true:
		salvage = int(salvage * (1.0 + UNSEEN_BONUS))
		lines.append("Unseen: +%d%% salvage" % int(UNSEEN_BONUS * 100.0))
	if salvage > 0 or cores_n > 0:
		pay(salvage, cores_n)
		lines.append("+%d salvage%s" % [int(round(salvage * float(_diff_key("salvage")))),
			("  +%d cores" % cores_n) if cores_n > 0 else ""])
	var grant := ""
	if o.kind == "hive" and Progression.level(unlocks, "breacher") == 0:
		grant = "breacher"
	elif o.kind == "uplink" and Progression.level(unlocks, "marksman") == 0:
		grant = "marksman"
	if grant != "":
		unlock(grant)
		lines.append("Unlocked: %s (outpost terminal)" % Progression.ITEMS[grant].name)


## Reward the player: salvage is carried until the next outpost visit, cores
## are banked at once. `why` goes on the notification ("Hive cleared").
func pay(salvage: int, cores_n := 0, why := "") -> void:
	if salvage <= 0 and cores_n <= 0:
		return
	salvage = int(round(salvage * float(_diff_key("salvage"))))
	salvage_carried += salvage
	cores += cores_n
	var bits: Array = []
	if salvage > 0:
		bits.append("+%d SALVAGE" % salvage)
	if cores_n > 0:
		bits.append("+%d CORE%s" % [cores_n, "" if cores_n == 1 else "S"])
	if why != "" and player != null and is_instance_valid(player):
		player.notify("%s  ·  %s" % [why.to_upper(), "  ".join(PackedStringArray(bits))])
	if why != "":
		print("CAMPAIGN pay %d salvage %d cores (%s)" % [salvage, cores_n, why])
	economy_changed.emit()


func grant_key(zone_id: String) -> void:
	if not keys.has(zone_id):
		keys.append(zone_id)
		print("CAMPAIGN key %s" % zone_id)
		economy_changed.emit()


## Give a catalogue item outright (boss drops, objective rewards).
func unlock(item: String, level := 1) -> void:
	if int(unlocks.get(item, 0)) >= level:
		return
	unlocks[item] = level
	print("CAMPAIGN unlock %s %d" % [item, level])
	stock_racks()
	economy_changed.emit()


func bank_salvage() -> void:
	if salvage_carried > 0:
		salvage_banked += salvage_carried
		salvage_carried = 0
		economy_changed.emit()


# ---------------------------------------------------------------- outposts

## The armory wall in the zone's main base: every weapon in the stash hangs on
## it with its mod, full, back after each outpost visit; the ones still to
## find show as an outline. Taking one doesn't change the saved loadout.
func stock_racks() -> void:
	for r in _racks:
		if is_instance_valid(r):
			var owned := Progression.level(unlocks, r.rack_id) > 0
			r.stock(Progression.make_weapon(unlocks, loadout, r.rack_id) if owned else {})


## Props a captured objective's outpost gets: a beacon, an ammo cache, a lamp.
func _build_outpost(o: Dictionary) -> void:
	if o.get("built", false):
		return
	o["built"] = true
	var at: Vector3 = o.at
	var tat := _ground(at + Vector3(-3.0, 0.0, 0.0))
	var term := SiteScript.new()   # for its _post() builder
	term.name = "Terminal_" + str(o.id).replace(".", "_")
	add_child(term)
	var screen := term._post(tat, Color(0.4, 0.8, 1.0), 1.4, 0.7)
	_terminals.append({"id": o.id, "at": tat})
	if o.from == "":
		return   # home and the landing zone have their own caches
	var beacon := SiteScript.new()   # just for its _post() builder
	beacon.name = "Outpost_" + str(o.id).replace(".", "_")
	add_child(beacon)
	var lamp := beacon._post(at, Color(0.4, 1.0, 0.5), 2.4, 0.6)
	var cache := AmmoCache.new()
	cache.family = "human"
	add_child(cache)
	cache.global_position = at + Vector3(3.0, 0.0, 0.0)
	cache.global_position.y = arena.floor_at(cache.global_position)
	_cache_nodes.append(cache)
	if dressings.has(o.id):
		dressings[o.id].adopt(screen)
		dressings[o.id].adopt(lamp)
	refresh_outpost(o.id, events == null)


## What an outpost should look like, from what the save already holds:
## "" (not captured), "held", "damaged" (a raid got through and hasn't been
## answered) or "lost". The map's "Damaged" label reads it too.
func outpost_state(id: String) -> String:
	var o := outpost(id)
	if o.get("fallen", false):
		return "lost"
	if not o.get("captured", false):
		return ""
	# damage only counts while the terminal calls the site at risk
	if events != null and int(events.fails.get(id, 0)) > 0 and events.at_risk(o):
		return "damaged"
	return "held"


## Match an outpost's dressing to its state. Call it after anything that
## changes the state; it is safe to call at any time. `snap`: no animation.
func refresh_outpost(id: String, snap := false) -> void:
	if dressings.has(id):
		dressings[id].show_state(outpost_state(id), snap)


func travel_points() -> Array:
	var out: Array = []
	for o in outposts:
		if o.captured:
			out.append({"id": o.id, "name": o.name, "at": o.at})
	for u in uplinks:
		if u.is_travel_point():
			out.append({"id": u.id, "name": u.title, "at": u.center + Vector3(0, 0, 4)})
	return out


## Why fast travel is blocked right now, or "" when it isn't.
func travel_blocked() -> String:
	if player == null or not player.is_alive():
		return "You're down"
	for o in objectives:
		if o.blocks_travel():
			return "A boss fight is on" if o.kind == "apex" else ("Charges are set" if o.kind == "sabotage" else "A holdout is running")
	if events != null and events.travel_blocked() != "":
		return events.travel_blocked()
	var pp := player.global_position
	for e in get_tree().get_nodes_in_group("enemy"):
		if not is_instance_valid(e) or not e.alive:
			continue
		var fighting: bool = (not e.aware) or e.awareness == "combat"
		if fighting and (e as Node3D).global_position.distance_to(pp) < TRAVEL_SAFE:
			return "Enemies are fighting you nearby"
	return ""


## Hold interact at a captured outpost's terminal to open it (main.gd).
var _term_hold := 0.0


func _terminal_hold(delta: float) -> void:
	if player == null or not is_instance_valid(player) or not player.is_alive() or player.autobot:
		return
	if main.state != "playing":
		_term_hold = 0.0
		return
	var near := false
	for t in _terminals:
		if _flat(t.at, player.global_position) < 2.2 and outpost(t.id).get("captured", false):
			near = true
	if not near:
		_term_hold = 0.0
		return
	set_prompt("Hold X to open the outpost terminal" if main.Gamepad.active else "Hold E to open the outpost terminal",
		_term_hold / TERMINAL_HOLD)
	if Input.is_action_pressed("interact") or Input.is_action_pressed("pad_x"):
		_term_hold += delta
		if _term_hold >= TERMINAL_HOLD:
			_term_hold = 0.0
			main.open_terminal()
	else:
		_term_hold = 0.0


## Is the player at a captured outpost (the terminal's Wait tab needs it)?
func at_outpost() -> bool:
	for o in outposts:
		if o.captured and _flat(o.at, player.global_position) <= OUTPOST_RADIUS:
			return true
	return false


## The terminal's Loadout tab: equip two stash weapons, a gadget, a grenade
## type and mods; refills like an outpost visit.
func set_loadout(weapons: Array, gadget: String, grenade: String, mods: Dictionary) -> void:
	loadout = {"weapons": weapons, "gadget": gadget, "grenade": grenade, "mods": mods}
	Progression.apply(self, player)
	Progression.equip(self, player)
	gadgets.equip(gadget)
	player.restock_all()
	stock_racks()
	save()


func buy(id: String) -> bool:
	if not Progression.buy(self, id):
		return false
	print("CAMPAIGN bought %s %d" % [id, Progression.level(unlocks, id)])
	Progression.apply(self, player)
	stock_racks()
	if Progression.ITEMS[id].type == "utility":
		player.restock_all()
	economy_changed.emit()
	save()
	return true


## The terminal's difficulty switch (design doc "Difficulty presets"):
## applies to enemies that spawn afterwards.
func set_difficulty(d: String) -> void:
	easiest = Difficulty.easier(easiest if easiest != "" else difficulty, difficulty)
	difficulty = d
	Difficulty.level = d
	easiest = Difficulty.easier(easiest, d)
	print("CAMPAIGN difficulty %s (easiest %s)" % [d, easiest])
	for op in outposts:
		refresh_outpost(op.id)   # it decides whether damage counts
	save()


## The campaign is won (the Hulk's finale): record it and show the ending.
func finish() -> void:
	flags["finished"] = Time.get_datetime_string_from_system()
	flags["finished_difficulty"] = Difficulty.easier(easiest, difficulty)
	print("CAMPAIGN FINISHED in %d min at %s" % [int(play_time / 60.0), flags.finished_difficulty])
	for line in ending_lines():
		print("CAMPAIGN ENDING  %s" % line)
	save()
	main.show_campaign_ending()


## The ending screen's lines: play time, completion, difficulty, kills.
func ending_lines() -> Array:
	var mins := int(play_time / 60.0)
	var total := 0
	var done := 0
	for k in _other_zones:
		var objs: Dictionary = _other_zones[k].get("objectives", {})
		total += objs.size()
		done += objs.values().filter(func(v): return str(v.get("state", "")) == "complete").size()
	total += objectives.size()
	done += objectives.filter(func(o): return o.is_complete()).size()
	var pct := int(round(100.0 * done / maxf(total, 1.0)))
	var out := ["Play time  %dh %02dm" % [mins / 60, mins % 60], "Completion  %d%%  (%d of %d objectives)" % [pct, done, total],
		"Difficulty  %s" % str(Difficulty.easier(easiest, difficulty)).capitalize(),
		"Kills  %d" % (kills_before + director.kills)]
	# the rest of the run: deaths, intel, apex kills, and a verdict on it
	out.append("Deaths this session  %d  ·  Intel recovered  %d  ·  Apex hunts won  %d" % [deaths, intel_read.size(), keys.size()])
	if pct >= 100:
		out.append("Nothing of the Thorn was left standing on any world you reached.")
	elif deaths == 0:
		out.append("You went down the corridor and came back without a scratch.")
	elif pct < 50:
		out.append("You went straight for the heart. Pockets of the Thorn still hold out in the wilds.")
	else:
		out.append("The Thorn are broken. Mopping up what's left will take the rest of the year.")
	return out


## Zones the dropship can fly to from here, with why each is closed:
## [{id, name, block}] (the terminal's Fly tab).
func flights() -> Array:
	var out: Array = []
	for id in main.Zones.ROUTES:
		if id == zone:
			continue
		out.append({"id": id, "name": main.Zones.ROUTES[id].name, "block": main.Zones.route_block(id, keys, capstones)})
	return out


## Is the player at an outpost with a dropship pad?
func at_pad() -> bool:
	for o in outposts:
		if o.captured and o.get("pad", false) and _flat(o.at, player.global_position) <= OUTPOST_RADIUS:
			return true
	return false


## Board the dropship: save with the player bound for `dest`'s landing zone,
## then main.gd builds that zone behind the loading screen.
func fly(dest: String) -> bool:
	var why: String = main.Zones.route_block(dest, keys, capstones)
	if why == "" and not at_pad():
		why = "Board at an outpost with a dropship pad"
	if why == "":
		why = travel_blocked()
	if why != "":
		player.notify("CAN'T FLY: " + why.to_upper())
		return false
	print("CAMPAIGN fly %s -> %s" % [zone, dest])
	bank_salvage()
	var d := state_dict()
	d.player.zone = dest
	d.player.outpost = "landing"
	d.player.erase("position")
	# the next zone loads from this file, so a test flight writes it too
	# (to its own --campaign-save / Save.path, never the player's save)
	if not main.autotest or Save.path != Save.DEFAULT_PATH:
		Save.write(d)
	main.fly_to(dest)
	return true


## Fade out, move to `id` (an outpost or uplink), refill, fade in, save.
var _travelling := false


func travel(id: String) -> bool:
	if _travelling:
		return false
	var why := travel_blocked()
	if why != "":
		player.notify("CAN'T FAST TRAVEL: " + why.to_upper())
		return false
	var dest := {}
	for p in travel_points():
		if p.id == id:
			dest = p
	if dest.is_empty():
		return false
	print("CAMPAIGN travel %s" % id)
	_travelling = true
	await _fade_to(1.0, 0.35)
	_place_player(dest.at)
	player.health = player.max_health
	player.restock_all()
	for c in get_tree().get_nodes_in_group("ammo_cache"):
		c.reset_refills()
	_left_outpost = false
	_at_outpost = id
	save()
	_travelling = false
	await get_tree().create_timer(0.3).timeout
	await _fade_to(0.0, 0.5)
	player.notify("%s  ·  resupplied" % str(dest.name).to_upper())
	return true


## A position from a save made before the zone was rebuilt can be inside a wall
## now (the Hulk's).
func _standable(p: Vector3) -> bool:
	return outposts.is_empty() or not arena.has_method("standable") or arena.standable(p)


func _place_player(at: Vector3) -> void:
	var p := _ground(at)
	player.global_position = p + Vector3.UP * 0.2
	if not outposts.is_empty() and at.is_equal_approx(outposts[0].at):
		player.rotation.y = arena.player_yaw
	player.velocity = Vector3.ZERO


func _fade_to(v: float, dur: float) -> void:
	var tw := create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_property(self, "fade", v, dur)
	await tw.finished


# ---------------------------------------------------------------- death

func respawn_outpost() -> Dictionary:
	return nearest_outpost(_death_pos)


func nearest_outpost(at: Vector3) -> Dictionary:
	var best := {}
	var bd := 1e9
	for o in outposts:
		if o.captured and _flat(o.at, at) < bd:
			bd = _flat(o.at, at)
			best = o
	return best


func on_player_died() -> void:
	_death_pos = player.global_position
	deaths += 1
	var encounters := PackedStringArray()
	for o in objectives:
		if o.state == "active":
			encounters.append(o.id)
	print("CAMPAIGN player died at %s tracked=%s active=%s" % [_death_pos.snapped(Vector3.ONE),
		tracked.id if tracked != null else "-", ",".join(encounters) if not encounters.is_empty() else "-"])
	_drop_salvage()
	if main.autotest:
		get_tree().create_timer(RESPAWN_DELAY).timeout.connect(respawn)


## A campaign difficulty key (difficulty.gd CAMPAIGN) for this campaign's
## difficulty.
func _diff_key(key: String) -> Variant:
	return Difficulty.CAMPAIGN.get(difficulty, Difficulty.CAMPAIGN.normal)[key]


## Carried salvage drops in a case where the player fell (design doc
## "Death"). Dying again before reaching the old case loses it, except on
## Easy, where it's added to the new one; Nightmare drops nothing.
func _drop_salvage() -> void:
	var rule := str(_diff_key("death_case"))
	var amount := salvage_carried
	salvage_carried = 0
	var lost := 0
	if not death_case.is_empty():
		if rule == "keep":
			amount += int(death_case.amount)
		else:
			lost = int(death_case.amount)
	if rule == "lost":
		lost += amount
		amount = 0
	_clear_case()
	if amount > 0:
		death_case = {"position": _death_pos, "amount": amount}
		_drop_case_node()
	if lost > 0:
		print("CAMPAIGN salvage lost %d" % lost)
	print("CAMPAIGN salvage case %d" % amount)
	economy_changed.emit()


## What the death screen says about salvage.
func death_text() -> String:
	if death_case.is_empty():
		return ""
	return "%d salvage dropped where you fell (marked on the compass)" % int(death_case.amount)


func _clear_case() -> void:
	death_case = {}
	if _case_node != null and is_instance_valid(_case_node):
		_case_node.queue_free()
	_case_node = null


func _drop_case_node() -> void:
	var at: Vector3 = death_case.position
	at.y = arena.floor_at(at)
	var holder := SiteScript.new()   # for its _post() builder
	holder.name = "SalvageCase"
	add_child(holder)
	holder._post(at, Color(1.0, 0.8, 0.3), 0.6, 0.9)
	_case_node = holder


func _check_case() -> void:
	if death_case.is_empty():
		return
	if _flat(death_case.position, player.global_position) <= CASE_RADIUS:
		var amount := int(death_case.amount)
		_clear_case()
		salvage_carried += amount
		player.notify("SALVAGE RECOVERED  ·  +%d" % amount)
		Sfx.play_ui(self, "pickup", -2.0)
		print("CAMPAIGN salvage recovered %d" % amount)
		economy_changed.emit()


## Back on its feet at the nearest outpost; active objectives reset.
func respawn() -> void:
	if _respawning or player.is_alive():
		return
	_respawning = true
	var op := respawn_outpost()
	fade = 1.0
	for o in objectives:
		o.reset()
	player.revive()
	Progression.apply(self, player)
	player.restock_all()
	_place_player(op.at)
	_left_outpost = false
	_at_outpost = op.id
	print("CAMPAIGN respawn at %s" % op.id)
	main.on_campaign_respawned()
	# Persist retry progress only after the player is safely back on their feet.
	save()
	await get_tree().create_timer(0.4).timeout
	await _fade_to(0.0, 0.8)
	player.notify("RESPAWNED AT %s" % str(op.name).to_upper())
	_respawning = false


# ---------------------------------------------------------------- waiting

## The outpost terminal's Wait (design doc "The clock"): skip the clock to the
## next start of `phase` (dawn, dusk or night), stepping through the phases
## between so pods grow and patrols return at a skipped dawn. Only at a
## captured outpost, out of combat and with no counterattack pending; an event
## that starts on the way (the First Night) stops the wait there. Returns
## whether the clock moved.
func wait_until(phase: String) -> bool:
	var why := wait_blocked()
	if why == "" and not phase in ["dawn", "dusk", "night", "day"]:
		why = "No such time"
	if why != "":
		player.notify("CAN'T WAIT: " + why.to_upper())
		return false
	events.skipping = true
	for i in ClockScript.PHASES.size():
		var nxt: String = clock.next_phase()[1]
		var start := 0.0
		for ph in ClockScript.PHASES:
			if ph[1] == nxt:
				start = float(ph[0])
		if start <= clock.t:
			clock.day += 1   # past midnight
		clock.set_time(start)
		if nxt == phase or events.wait_blocked() != "":
			break
	events.skipping = false
	print("CAMPAIGN waited until %s (clock %.3f, day %d)" % [clock.phase, clock.t, clock.day])
	player.notify("WAITED UNTIL %s" % clock.phase.to_upper())
	save()
	return true


## Why the player can't wait here and now, or "".
func wait_blocked() -> String:
	if player == null or not player.is_alive():
		return "You're down"
	var at := ""
	for o in outposts:
		if o.captured and _flat(o.at, player.global_position) <= OUTPOST_RADIUS:
			at = o.id
	if at == "":
		return "Only at an outpost"
	if events != null and events.wait_blocked() != "":
		return events.wait_blocked()
	return travel_blocked()


func _on_phase_changed(ph: String) -> void:
	if main.settings.get_v("flashlight_auto"):
		player.set_flashlight(ph == "night")
	if main.game_started and player.is_alive():
		call_out(ph)


# ---------------------------------------------------------------- save

func save() -> void:
	if main.autotest:
		return   # bot runs don't touch the disk (savetest writes on its own)
	Save.write(state_dict())


func state_dict() -> Dictionary:
	var objs := {}
	for o in objectives:
		objs[o.id] = o.save_state()
	var sqs := {}
	for sq in director.squads:
		sqs[sq.id] = sq.save_state()
	var weapons: Array = []
	for st in player.weapons:
		var w := {"id": st.id}
		for k in ["ammo", "reserve", "battery"]:
			if st.has(k):
				w[k] = st[k]
		weapons.append(w)
	var out := {
		"meta": {"version": Save.VERSION, "difficulty": difficulty, "easiest_difficulty": Difficulty.easier(easiest, difficulty),
			"play_time": play_time, "clock": clock.t, "kills": kills_before + director.kills,
			"day": clock.day, "completion": completion(), "created": flags.get("created", Time.get_datetime_string_from_system())},
		"player": {"zone": zone, "position": player.global_position, "health": player.health, "grenades": player.grenades,
			"weapons": weapons, "outpost": _at_outpost, "map": _map_version()},
		"zone." + zone: {"objectives": objs, "squads": sqs, "tracked": tracked.id if tracked != null else "",
			"events": events.save_state() if events != null else {}, "blight": blight.save_state() if blight != null else {}},
		"log": {"intel": intel_read, "flags": flags},
		"bank": {"salvage": salvage_banked, "carried": salvage_carried, "cores": cores, "keys": keys,
			"loadout": loadout, "zones": zones_reached, "death_case": death_case, "injectors": player.injectors},
		"unlocks": unlocks,
	}
	out.bank["capstones"] = capstones
	for k in _other_zones:
		out[k] = _other_zones[k]
	return out


func _load(d: Dictionary) -> void:
	var meta: Dictionary = d.meta
	difficulty = str(meta.get("difficulty", difficulty))
	easiest = str(meta.get("easiest_difficulty", difficulty))
	kills_before = int(meta.get("kills", 0))
	play_time = float(meta.get("play_time", 0.0))
	clock.day = int(meta.get("day", 0))
	if not _has_arg("--clock="):
		clock.set_time(float(meta.get("clock", clock.t)))
	var zd: Dictionary = d.get("zone." + zone, {})
	var sqs: Dictionary = zd.get("squads", {})
	for sq in director.squads:
		if sqs.has(sq.id):
			sq.load_state(sqs[sq.id])
	var objs: Dictionary = zd.get("objectives", {})
	for o in objectives:
		if objs.has(o.id):
			o.load_state(objs[o.id])
			if o.is_complete() and not o.outpost.is_empty():
				outpost(o.id).captured = true
	var bank: Dictionary = d.get("bank", {})
	salvage_banked = int(bank.get("salvage", 0))
	salvage_carried = int(bank.get("carried", 0))
	cores = int(bank.get("cores", 0))
	keys = bank.get("keys", [])
	var ul: Dictionary = d.get("unlocks", {})
	for k in ul:
		if Progression.ITEMS.has(k):
			unlocks[k] = int(ul[k])
	var lo = bank.get("loadout", {})
	if lo is Dictionary and not (lo as Dictionary).is_empty():
		loadout = Progression.START_LOADOUT.duplicate(true)
		loadout.merge(lo, true)
	zones_reached = bank.get("zones", [])
	capstones = bank.get("capstones", [])
	for k in d:
		if str(k).begins_with("zone.") and str(k) != "zone." + zone:
			_other_zones[k] = d[k]
	var dc = bank.get("death_case", {})
	death_case = dc if dc is Dictionary and (dc as Dictionary).has("position") else {}
	if not death_case.is_empty() and not _standable(death_case.position):
		death_case = {"position": outposts[0].at, "amount": death_case.get("amount", 0)}
	player.injectors = int(bank.get("injectors", 0))
	var lg: Dictionary = d.get("log", {})
	intel_read = lg.get("intel", [])
	flags = lg.get("flags", {})
	var tid := str(zd.get("tracked", ""))
	if by_id.has(tid):
		tracked = by_id[tid]
	var pl: Dictionary = d.get("player", {})
	_at_outpost = str(pl.get("outpost", ""))
	_left_outpost = _at_outpost == ""
	if str(pl.get("zone", zone)) == zone and not _has_arg("--at="):
		var op := _at_outpost
		var pos = pl.get("position", null)
		if pos is Vector3 and int(pl.get("map", 1)) != _map_version():
			# saved before the zone was rebuilt: that spot may be rock now
			var back := outpost(op if not outpost(op).is_empty() else "landing")
			if not back.is_empty():
				_place_player(back.at)
				if not death_case.is_empty():
					death_case.position = back.at
		elif pos is Vector3:
			# exactly where it was saved (above the ground, so it settles)
			player.global_position = Vector3(pos.x, maxf(pos.y, arena.height_at(pos.x, pos.z) + 0.1), pos.z)
			player.velocity = Vector3.ZERO
		elif op != "" and not outpost(op).is_empty():
			_place_player(outpost(op).at)
	elif str(pl.get("zone", zone)) != zone and not _has_arg("--at=") and not outpost("landing").is_empty():
		# off the dropship
		_at_outpost = _arrival()
		_place_player(outpost(_at_outpost).at)
		_left_outpost = false
	player.health = clampf(float(pl.get("health", player.max_health)), 1.0, player.max_health)
	player.grenades = int(pl.get("grenades", player.grenades))
	var ws: Array = pl.get("weapons", [])
	if not ws.is_empty():
		var states: Array = []
		for w in ws:
			if not Weapons.DEFS.has(str(w.get("id", ""))):
				continue
			var st := Progression.make_weapon(unlocks, loadout, str(w.id))
			for k in ["ammo", "reserve", "battery"]:
				if w.has(k) and st.has(k):
					st[k] = w[k]
			states.append(st)
		if not states.is_empty():
			player.set_meta(&"weapons_loaded", true)
			player.weapons = states
			player.combat.refresh_viewmodels()
			player.combat.select_weapon(0, true)
	print("Campaign save loaded: %d%% complete, %d min played" % [completion(), int(play_time / 60.0)])


## Counts up when a zone's ground is rebuilt (its script's MAP_VERSION), so an
## older save's position there isn't used.
func _map_version() -> int:
	return int(arena.get_script().get_script_constant_map().get("MAP_VERSION", 1))


## Where a flight sets down: the zone's landing zone, or where that has no pad
## (the Desert's is a crash site) a pad the player has taken, if any.
func _arrival() -> String:
	if not outpost("landing").get("pad", false):
		for o in outposts:
			if o.captured and o.get("pad", false):
				return o.id
	return "landing"


static func _has_arg(prefix: String) -> bool:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(prefix):
			return true
	return false


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
