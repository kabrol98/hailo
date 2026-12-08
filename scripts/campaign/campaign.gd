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

const Save = preload("res://scripts/campaign/save.gd")
const ClockScript = preload("res://scripts/campaign/clock.gd")
const DirectorScript = preload("res://scripts/campaign/director.gd")
const HiveScript = preload("res://scripts/campaign/hive.gd")
const HoldoutScript = preload("res://scripts/campaign/holdout.gd")
const UplinkScript = preload("res://scripts/campaign/uplink.gd")
const SiteScript = preload("res://scripts/campaign/site.gd")
const EventsScript = preload("res://scripts/campaign/events.gd")
const BlightScript = preload("res://scripts/campaign/blight.gd")
const HazardsScript = preload("res://scripts/campaign/hazards.gd")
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
const INTEL_LINE_TIME := 4.5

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
var radio: Array = []
var radio_t := 0.0
var map_image: Image
var _prompt_frame := -1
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
## Catalogue item id -> level owned (progression.gd applies them).
var unlocks := {}


func setup() -> void:
	zone = main.Zones.current
	tier = int(main.Zones.info().tier)
	clock = ClockScript.new()
	difficulty = main.Zones.difficulty if main.Zones.difficulty != "" else Difficulty.level
	clock.name = "Clock"
	clock.atmosphere = main.atmosphere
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
	var d := {} if start_new else Save.read()
	start_new = false
	if not d.is_empty():
		_load(d)
	else:
		flags["created"] = Time.get_datetime_string_from_system()
		save()   # a new campaign starts its save at once
	Difficulty.level = difficulty
	for o in outposts:
		if o.captured and o.from != "":
			_build_outpost(o)
	_setup_world(d)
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
				_:
					sites.append(o)


func _build_outposts() -> void:
	if arena.has_method("outposts"):
		for spec in arena.outposts():
			outposts.append({"id": spec.id, "name": spec.name, "at": _ground(spec.at), "captured": true, "from": ""})
	for o in objectives:
		if not o.outpost.is_empty():
			outposts.append({"id": o.id, "name": o.outpost.name, "at": _ground(o.outpost.at), "captured": false, "from": o.id})


func _ground(p: Vector3) -> Vector3:
	return Vector3(p.x, arena.height_at(p.x, p.z), p.z)


## An objective spawned an enemy outside its squads (pods, uplink waves).
func enemy_spawned(e: Node) -> void:
	director.add_extra(e)


func set_prompt(text: String, fill := 0.0) -> void:
	prompt = text
	prompt_fill = clampf(fill, 0.0, 1.0)
	_prompt_frame = Engine.get_process_frames()


## The prompt, if an objective set one this frame or the last.
func current_prompt() -> String:
	return prompt if Engine.get_process_frames() - _prompt_frame <= 1 else ""


# ---------------------------------------------------------------- tick

func _process(delta: float) -> void:
	play_time += delta
	if not radio.is_empty():
		radio_t -= delta
		if radio_t <= 0.0:
			radio.pop_front()
			radio_t = INTEL_LINE_TIME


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
	player.bot_goal = goal.center if goal != null else null
	if events != null and events.drive_bot(player):
		return   # defending a counterattack or the First Night nearby
	if _respawning:
		return
	var dry: bool = player.weapons.all(func(st): return Weapons.is_empty(st))
	# don't start a holdout low (there is no cache in the ring)
	var low: bool = goal != null and goal.kind == "holdout" and goal.state == "dormant" and _ammo_frac() < 0.6
	if not dry and not low:
		return
	var pp := player.global_position
	if low:
		if travel_blocked() == "":
			print("CAMPAIGN bot low on ammo before %s: restocking" % goal.id)
			var pts := travel_points()
			pts.sort_custom(func(a, b): return _flat(a.at, pp) < _flat(b.at, pp))
			travel(pts[0].id)
		return
	if travel_blocked() == "":
		var pts := travel_points()
		pts.sort_custom(func(a, b): return _flat(a.at, pp) < _flat(b.at, pp))
		print("CAMPAIGN bot out of ammo: travelling to %s" % pts[0].id)
		travel(pts[0].id)
	elif goal == null or not goal.blocks_travel():
		# enemies close and nothing to shoot them with: walk back to an
		# outpost and restock there (the bot stops fighting while dry)
		var home := {}
		for o in outposts:
			if o.captured and (home.is_empty() or _flat(o.at, pp) < _flat(home.at, pp)):
				home = o
		if not home.is_empty():
			player.bot_goal = home.at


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
	player.notify("%s  ·  resupplied%s  ·  progress saved" % [o.name.to_upper(), ", healed" if low else ""])
	print("CAMPAIGN visit %s" % o.id)
	bank_salvage()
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
	if o.kind == "uplink":
		lines.push_front("Fast travel point")
	main.hud.show_banner(("%s CLEARED" % o.title.to_upper()) if o.kind == "hive" else ("%s COMPLETE" % o.title.to_upper()),
		"\n".join(PackedStringArray(lines.map(func(x): return str(x)))) if not lines.is_empty() else "", 5.0)
	if tracked == o:
		tracked = null
		_auto_track()
	save()


## Revealed, unfinished objectives, nearest first.
func open_objectives() -> Array:
	var pp := player.global_position
	var out := objectives.filter(func(o): return o.revealed and not o.is_complete())
	out.sort_custom(func(a, b): return _flat(a.center, pp) < _flat(b.center, pp))
	return out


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


func play_intel(site: Node) -> void:
	if not intel_read.has(site.id):
		intel_read.append(site.id)
	radio.clear()
	for line in site.text:
		var parts := str(line).split(":", true, 1)
		radio.append([parts[0].strip_edges(), parts[1].strip_edges()] if parts.size() == 2 else ["", str(line)])
	radio_t = INTEL_LINE_TIME
	Sfx.play_ui(self, "pickup", -4.0)


# ---------------------------------------------------------------- economy

## Reward the player: salvage is carried until the next outpost visit, cores
## are banked at once. `why` goes on the notification ("Hive cleared").
func pay(salvage: int, cores_n := 0, why := "") -> void:
	if salvage <= 0 and cores_n <= 0:
		return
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
	economy_changed.emit()


func bank_salvage() -> void:
	if salvage_carried > 0:
		salvage_banked += salvage_carried
		salvage_carried = 0
		economy_changed.emit()


# ---------------------------------------------------------------- outposts

## Props a captured objective's outpost gets: a beacon, an ammo cache, a lamp.
func _build_outpost(o: Dictionary) -> void:
	if o.get("built", false):
		return
	o["built"] = true
	var at: Vector3 = o.at
	var beacon := SiteScript.new()   # just for its _post() builder
	beacon.name = "Outpost_" + str(o.id).replace(".", "_")
	add_child(beacon)
	beacon._post(at, Color(0.4, 1.0, 0.5), 2.4, 0.6)
	var cache := AmmoCache.new()
	cache.family = "human"
	add_child(cache)
	cache.global_position = at + Vector3(3.0, 0.0, 0.0)
	cache.global_position.y = arena.height_at(cache.global_position.x, cache.global_position.z)
	_cache_nodes.append(cache)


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
			return "A holdout is running"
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


func _place_player(at: Vector3) -> void:
	var p := _ground(at)
	player.global_position = p + Vector3.UP * 0.2
	player.velocity = Vector3.ZERO


func _fade_to(v: float, dur: float) -> void:
	var tw := create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_property(self, "fade", v, dur)
	await tw.finished


# ---------------------------------------------------------------- death

func respawn_outpost() -> Dictionary:
	var best := {}
	var bd := 1e9
	for o in outposts:
		if o.captured and _flat(o.at, _death_pos) < bd:
			bd = _flat(o.at, _death_pos)
			best = o
	return best


func on_player_died() -> void:
	_death_pos = player.global_position
	deaths += 1
	print("CAMPAIGN player died at %s" % _death_pos.snapped(Vector3.ONE))
	if main.autotest:
		get_tree().create_timer(RESPAWN_DELAY).timeout.connect(respawn)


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
	player.restock_all()
	_place_player(op.at)
	_left_outpost = false
	_at_outpost = op.id
	print("CAMPAIGN respawn at %s" % op.id)
	main.on_campaign_respawned()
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
		var tips := {"dusk": "Night is coming: they see less in the dark, but a lit flashlight gives you away",
			"night": "Sight ranges are down. Flashlight: T / D-pad up", "dawn": "First light", "day": ""}
		main.hud.show_banner(ph.to_upper(), tips.get(ph, ""), 3.0)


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
	return {
		"meta": {"version": Save.VERSION, "difficulty": difficulty, "play_time": play_time, "clock": clock.t,
			"day": clock.day, "completion": completion(), "created": flags.get("created", Time.get_datetime_string_from_system())},
		"player": {"zone": zone, "position": player.global_position, "health": player.health, "grenades": player.grenades,
			"weapons": weapons, "outpost": _at_outpost},
		"zone." + zone: {"objectives": objs, "squads": sqs, "tracked": tracked.id if tracked != null else "",
			"events": events.save_state() if events != null else {}, "blight": blight.save_state() if blight != null else {}},
		"log": {"intel": intel_read, "flags": flags},
		"bank": {"salvage": salvage_banked, "carried": salvage_carried, "cores": cores, "keys": keys},
		"unlocks": unlocks,
	}


func _load(d: Dictionary) -> void:
	var meta: Dictionary = d.meta
	difficulty = str(meta.get("difficulty", difficulty))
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
	unlocks = d.get("unlocks", {})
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
		if pos is Vector3:
			# exactly where it was saved (above the ground, so it settles)
			player.global_position = Vector3(pos.x, maxf(pos.y, arena.height_at(pos.x, pos.z) + 0.1), pos.z)
			player.velocity = Vector3.ZERO
		elif op != "" and not outpost(op).is_empty():
			_place_player(outpost(op).at)
	player.health = clampf(float(pl.get("health", player.max_health)), 1.0, player.max_health)
	player.grenades = int(pl.get("grenades", player.grenades))
	var ws: Array = pl.get("weapons", [])
	if not ws.is_empty():
		var states: Array = []
		for w in ws:
			if not Weapons.DEFS.has(str(w.get("id", ""))):
				continue
			var st := Weapons.new_state(str(w.id))
			for k in ["ammo", "reserve", "battery"]:
				if w.has(k) and st.has(k):
					st[k] = w[k]
			states.append(st)
		if not states.is_empty():
			player.weapons = states
			player.combat.refresh_viewmodels()
			player.combat.select_weapon(0, true)
	print("Campaign save loaded: %d%% complete, %d min played" % [completion(), int(play_time / 60.0)])


static func _has_arg(prefix: String) -> bool:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(prefix):
			return true
	return false


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
