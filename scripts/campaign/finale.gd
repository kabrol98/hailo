extends "res://scripts/campaign/objective.gd"
## The Hulk's finale (design doc "The Hulk": a full open zone capped by a
## final story mission, a linear assault through its corridors to the reactor
## heart). Kind "apex", so the HUD draws the boss bar and fast travel stops
## while the fight runs.
##
## Stages:
## - locked: until every objective in `requires` (the hives, the uplinks and
##   the forward base) is complete. It isn't on the tracker; the campaign log
##   shows the rule and the count.
## - assault: the corridor's membrane gates (`gates`, membranes.gd), in
##   order. Unlocking drops the first gate's pylon shields; each gate opens
##   when its pylons fall. The objective's marker moves to the next gate.
## - approach: every gate open; walking within `radius` of the heart (or
##   shooting the Colossus) starts the fight.
## - legs: the Thorn Colossus (bosses/colossus.gd) walks its circle round the
##   heart; break its four knees and it topples.
## - pylons: down, it raises a shield fed by pylons round the chamber.
## - overload: shield down, it regenerates; hold the heart's overload switch
##   to start the last stand.
## - holdout: a holdout ring (holdout.gd) round the heart, with waves
##   from the zone's defense groups, while the Colossus regenerates
##   (every wave held surges through it). The last wave held, the heart
##   overloads and burns it out: the objective completes and, a few seconds
##   later, campaign.finish() shows the ending.
##
## Walking more than LEASH m from the heart during the fight, or dying,
## resets it to the approach (the gates stay open). Supply caches drop at the
## chamber's mouth when the fight starts and at the switch for the last stand;
## their refills come back as the fight moves on.
##
## Spec (the zone script's apex(), with "script" set to this file):
##   {id, title, center (the heart), radius, revealed, requires: [kind.id],
##    gates: [membrane gate ids, in order], entry: Vector3, path_r, hold_r,
##    groups, breaches, pylons: [Vector3]}

const ThornAudio = preload("res://scripts/thorn_audio.gd")
const ColossusScript = preload("res://scripts/campaign/bosses/colossus.gd")
const HoldoutScript = preload("res://scripts/campaign/holdout.gd")
const AmmoCache = preload("res://scripts/ammo_cache.gd")
const Effects = preload("res://scripts/effects.gd")
const Weapons = preload("res://scripts/weapons.gd")

const LEASH := 95.0
## The supply drop at the chamber's mouth and the switch: this far from the
## heart toward the corridor (+z).
const SUPPLY_D := 46.0
## And for the assault, this far out from the corridor's mouth (entry).
const ASSAULT_SUPPLY_D := 10.0
const SWITCH_D := 12.5
const SWITCH_HOLD := 2.0
## Half the Colossus's body box (colossus.gd), for the bot's way round it.
const BODY_HALF := Vector2(3.0, 6.25)

var boss: Node3D
var stage := "locked"
var requires: Array = []
var gate_ids: Array = []
var heart := Vector3.ZERO
var entry := Vector3.ZERO
var path_r := 32.0
var hold_r := 18.0
var wave_count := 0
var breach_count := 4
var groups: Array = []
var pylon_spots: Array = []
var holdout: Node
var caches: Array = []
var _switch: Node3D
var _switch_hold := 0.0
var _assault_told := ""


func _init() -> void:
	kind = "apex"
	radius = 46.0


func _build(spec: Dictionary) -> void:
	heart = center
	var zone_id: String = str(campaign.zone) if campaign != null else ""
	for r in spec.get("requires", []):
		requires.append("%s.%s" % [zone_id, r] if zone_id != "" else str(r))
	gate_ids = spec.get("gates", [])
	var e: Vector3 = spec.get("entry", center)
	entry = Vector3(e.x, arena.height_at(e.x, e.z), e.z)
	path_r = float(spec.get("path_r", path_r))
	hold_r = float(spec.get("hold_r", hold_r))
	groups = spec["groups"]
	wave_count = groups.size()
	breach_count = int(spec.get("breaches", breach_count))
	pylon_spots = spec.get("pylons", [])
	_spawn_boss()


func _spawn_boss() -> void:
	boss = ColossusScript.new()
	boss.name = "Colossus"
	boss.player = player
	boss.arena = arena
	boss.home = heart
	boss.path_r = path_r
	boss.arena_r = radius
	boss.start_ang = PI   # the far side of the heart from the corridor
	boss.pylon_spots = pylon_spots
	boss.tier = tier
	add_child(boss)
	ThornAudio.attach(boss, "colossus")
	boss.died.connect(_on_boss_died)
	boss.spawned.connect(_on_spawned)
	boss.provoked.connect(_on_provoked)
	boss.toppled.connect(_on_toppled)
	boss.exposed.connect(_on_exposed)


func _membranes() -> Node:
	if campaign == null or campaign.hazards == null:
		return null
	return campaign.hazards.membranes


## Not on the tracker or the compass until its requirements are done.
func locked() -> bool:
	return stage == "locked"


func requires_done() -> int:
	if campaign == null:
		return requires.size()
	return requires.filter(func(r): return campaign.by_id.has(r) and campaign.by_id[r].is_complete()).size()


## The fight is on (the HUD draws the boss bar).
func fighting() -> bool:
	return state == "active" and boss != null and is_instance_valid(boss) and boss.alive


func blocks_travel() -> bool:
	return state == "active"


## The next closed gate on the way in, or "".
func next_gate() -> String:
	var m := _membranes()
	if m == null:
		return ""
	for g in gate_ids:
		if not m.is_open(str(g)):
			return str(g)
	return ""


func tick(_dt: float) -> void:
	if state == "complete" or player == null or not is_instance_valid(player):
		return
	match stage:
		"locked":
			if requires_done() >= requires.size():
				_unlock()
		"assault":
			var g := next_gate()
			if g == "":
				stage = "approach"
				_move_marker(heart)
				_say(["CPT. HALE: That's the last gate. The heart's right ahead of you.",
					"DR. OSEI: Something's moving in there. Something big."])
			else:
				var live: Array = _membranes().live_pylons(g)
				var at := Vector3.ZERO
				for p in live:
					at += (p as Node3D).global_position
				_move_marker(at / live.size() if not live.is_empty() else (_membranes().gates[g].spec.at as Vector3))
				if _assault_told != g:
					_assault_told = g
					changed.emit(self)
		"approach":
			if player.is_alive() and Vector2(player.global_position.x - heart.x, player.global_position.z - heart.z).length() < radius:
				_engage()
		"legs", "pylons", "overload":
			var d := Vector2(player.global_position.x - heart.x, player.global_position.z - heart.z).length()
			if d > LEASH:
				print("FINALE %s RESET: the player left (%.0f m)" % [id, d])
				player.notify("THE COLOSSUS RISES AGAIN")
				reset()
			elif stage == "legs":
				_mark_knee()
			elif stage == "pylons":
				# the marker (and the bot) goes to the nearest pylon
				var best: Node3D = null
				for p in boss.live_pylons():
					if best == null or (p as Node3D).global_position.distance_to(player.global_position) < best.global_position.distance_to(player.global_position):
						best = p
				if best != null:
					_move_marker(best.global_position)


## The marker (and the bot) goes to the open side of the nearest unbroken
## knee: the outer legs can't be seen from inside the Colossus's circle.
func _mark_knee() -> void:
	var k: Node3D = null
	for kn in boss.knees:
		if is_instance_valid(kn) and kn.alive and (k == null
				or kn.global_position.distance_to(player.global_position) < k.global_position.distance_to(player.global_position)):
			k = kn
	if k == null:
		return
	var side := Vector3(k.global_position.x - boss.global_position.x, 0, k.global_position.z - boss.global_position.z)
	var at := k.global_position + side.normalized() * 8.0
	var flat := Vector3(at.x - heart.x, 0, at.z - heart.z)
	if flat.length() > path_r + 9.0:
		at = heart + flat.normalized() * (path_r + 9.0)   # the floor ends at about 42 m
	_move_marker(at)


func _move_marker(at: Vector3) -> void:
	center = Vector3(at.x, arena.height_at(at.x, at.z), at.z)


## The requirements are done: the first gate's pylons lose their shields.
func _unlock() -> void:
	stage = "assault"
	reveal()
	var m := _membranes()
	if m != null:
		for g in gate_ids:
			m.unseal(str(g))
	_drop_supply(entry + Vector3(0, 0, ASSAULT_SUPPLY_D))   # for the corridor
	var told: bool = campaign != null and campaign.flags.get("finale_unlocked", false)
	print("FINALE %s UNLOCKED" % id)
	if campaign != null and (campaign.tracked == null or not is_instance_valid(campaign.tracked) or campaign.tracked.is_complete()):
		campaign.track(self)   # nothing else on the tracker: this is what's left
	if campaign != null and not told:
		campaign.flags["finale_unlocked"] = true
		_say(["CPT. HALE: Hives are down, the uplinks are ours, and the base held. That's everything.",
			"CPT. HALE: The heart gate's pylons just lost their shields. Break them, go down the corridor, and end this."])
		campaign.save()
	changed.emit(self)


func _say(lines: Array) -> void:
	if campaign != null:
		campaign.say(lines)


func _banner(t: String, sub: String, dur := 4.0) -> void:
	if campaign != null and campaign.main != null and campaign.main.hud != null:
		campaign.main.hud.show_banner(t, sub, dur)


func _on_provoked() -> void:
	if stage == "approach":
		_engage()


func _engage() -> void:
	if state != "dormant" or stage != "approach" or boss == null or not boss.alive:
		return
	reveal()
	set_state("active")
	stage = "legs"
	_move_marker(heart)
	var scene: Node = campaign.play_scene("it_walks", {"boss": boss}) if campaign != null else null
	if scene != null:
		await scene.finished
	boss.engage()
	_drop_supply(heart + Vector3(0, 0, SUPPLY_D))
	print("FINALE %s FIGHT STARTS" % id)
	_banner(str(boss.boss_name), "", 4.0)
	_say(["DR. OSEI: It grew out of the reactor. It IS the reactor now.", "CPT. HALE: Then take its legs out from under it."])


func _on_toppled() -> void:
	if stage != "legs":
		return
	stage = "pylons"
	_refill()
	print("FINALE %s: toppled, shield pylons" % id)
	if campaign != null:
		campaign.call_out("colossus.1", true)
	changed.emit(self)


func _on_exposed() -> void:
	if stage != "pylons":
		return
	stage = "overload"
	_refill()
	var at := heart + Vector3(0, 0, SWITCH_D)
	_move_marker(at)
	_build_switch(center)
	print("FINALE %s: exposed, overload switch" % id)
	_say(["ENG. VARGA: The overload switch is still live. Hold it and the heart starts to burn.",
		"ENG. VARGA: It'll take a while, and everything in here will come for you."])
	changed.emit(self)


func _physics_process(delta: float) -> void:
	if stage != "overload" or state != "active" or player == null or not is_instance_valid(player) or not player.is_alive():
		_switch_hold = 0.0
		return
	var near := flat_dist(player.global_position) < 3.0
	if hold_interact(delta, near, SWITCH_HOLD, "HOLD E / X · Put the keys in the heart"):
		start_holdout()


## The last stand: a holdout ring round the heart.
func start_holdout() -> void:
	if stage != "overload":
		return
	stage = "holdout"
	var scene: Node = campaign.play_scene("the_choice", {"boss": boss}) if campaign != null else null
	if scene != null:
		await scene.finished
	var h := HoldoutScript.new()
	h.waves = campaign.waves if campaign != null else null
	h.player = player
	h.campaign = campaign
	h.name = "HeartHoldout"
	add_child(h)
	h.setup({"id": id + ".heart", "title": "The Heart", "center": heart, "radius": hold_r,
		"groups": groups,
		"breaches": breach_count, "tier": tier}, arena)
	for c in h.get_children():
		c.queue_free()   # its beacon: the switch is the beacon here
	h.completed.connect(_on_holdout_done)
	holdout = h
	h.waves.wave_cleared.connect(_on_wave_cleared)
	_drop_supply(center + Vector3(0, 0, 0.6))
	h.activate()
	print("FINALE %s: last stand, %d waves" % [id, wave_count])
	_banner("HOLD THE HEART", "", 4.0)
	changed.emit(self)


func _on_wave_cleared(_n: int) -> void:
	if stage != "holdout":
		return
	_refill()
	if boss != null and is_instance_valid(boss):
		boss.surge()


func _on_holdout_done(_h: Node) -> void:
	if stage != "holdout":
		return
	stage = "done"
	_unhook_waves()
	print("FINALE %s: the heart overloads" % id)
	_heart_dark(false)
	if boss != null and is_instance_valid(boss) and boss.alive:
		boss.overload()   # -> _on_boss_died -> complete()
	else:
		complete()


func _on_boss_died(_b: Node) -> void:
	complete()


func _on_spawned(e: Node) -> void:
	if campaign != null:
		campaign.enemy_spawned(e)


## Autotest: where the bot walks (campaign.gd). The marker, or a corner of
## the fallen Colossus when its body lies in the way: the navmesh doesn't
## know it's there (the bot stood against its flank till the run ran out).
func bot_spot() -> Vector3:
	if boss == null or not is_instance_valid(boss) or not (boss.mode in ["toppled", "exposed"]) or player == null:
		return center
	var to_local: Transform3D = boss.global_transform.affine_inverse()
	var p: Vector3 = to_local * player.global_position
	var g: Vector3 = to_local * center
	if not _through_body(p, g):
		return center
	# the corner that clears it both ways, else (from behind it) the next
	# corner along, never the one it's standing on
	var best := center
	var best_d := INF
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var c := Vector3(sx * (BODY_HALF.x + 2.5), 0, BODY_HALF.y * sz + 0.4 + sz * 2.5)
			var near := Vector2(c.x - p.x, c.z - p.z).length()
			if _through_body(p, c) or near < 1.5:
				continue
			var d := near + Vector2(g.x - c.x, g.z - c.z).length() + (1000.0 if _through_body(c, g) else 0.0)
			if d < best_d:
				best_d = d
				best = boss.global_transform * c
	return best


## Whether the flat line a-b (the boss's local space) crosses its body box.
func _through_body(a: Vector3, b: Vector3) -> bool:
	for i in 17:
		var q := a.lerp(b, i / 16.0)
		if absf(q.x) < BODY_HALF.x + 0.8 and absf(q.z - 0.4) < BODY_HALF.y + 0.8:
			return true
	return false


## Autotest: where a dry bot refills during the fight (campaign.gd).
func bot_resupply() -> Variant:
	if caches.is_empty() or stage in ["locked", "done"]:
		return null
	# the cache for the family that ran dry
	var fam := "human"
	for st in player.weapons:
		if Weapons.is_empty(st):
			fam = str(st.get("family", "human"))
	for c in caches:
		if is_instance_valid(c) and c.family == fam:
			return (c as Node3D).global_position
	return (caches[0] as Node3D).global_position


func _drop_supply(at: Vector3) -> void:
	_clear_caches()
	var i := 0
	for fam in ["human", "alien"]:
		var cache := AmmoCache.new()
		cache.family = fam
		cache.name = "FinaleCache_" + fam
		add_child(cache)
		var p := at + Vector3(-1.4 + 2.8 * i, 0, 0)
		cache.global_position = Vector3(p.x, arena.height_at(p.x, p.z), p.z)
		caches.append(cache)
		i += 1
	Effects.flash(self, at + Vector3.UP * 2.0, Color(0.4, 0.9, 1.0), 4.0, 10.0, 0.6)
	if player != null and is_instance_valid(player):
		player.notify("SUPPLY DROP  ·  ammo at the %s" % ({"holdout": "switch", "assault": "heart gate"}.get(stage, "chamber mouth")))


func _refill() -> void:
	for c in caches:
		if is_instance_valid(c):
			c.reset_refills()


func _clear_caches() -> void:
	for c in caches:
		if is_instance_valid(c):
			c.queue_free()
	caches.clear()


## The overload switch: a console with a glowing lever-head by the heart.
func _build_switch(at: Vector3) -> void:
	if _switch != null and is_instance_valid(_switch):
		_switch.queue_free()
	_switch = _post(at, Color(1.0, 0.55, 0.2), 1.5, 1.0)
	_switch.name = "OverloadSwitch"


func _unhook_waves() -> void:
	if holdout != null and is_instance_valid(holdout) and holdout.waves != null \
			and holdout.waves.wave_cleared.is_connected(_on_wave_cleared):
		holdout.waves.wave_cleared.disconnect(_on_wave_cleared)


## The reactor heart goes dark (the wave map's core, in the chamber).
func _heart_dark(loading: bool) -> void:
	var c := heart + Vector3.UP * 10.0
	for n in get_tree().get_nodes_in_group("reactor_core"):
		var mi := n as MeshInstance3D
		if mi == null or Vector2(mi.global_position.x - heart.x, mi.global_position.z - heart.z).length() > 20.0:
			continue
		var dark := StandardMaterial3D.new()
		dark.albedo_color = Color(0.12, 0.06, 0.08)
		dark.emission_enabled = true
		dark.emission = Color(0.4, 0.05, 0.15)
		dark.emission_energy_multiplier = 0.3
		dark.roughness = 0.6
		mi.material_override = dark
		c = mi.global_position
		if not loading:
			var tw := mi.create_tween()
			tw.tween_property(mi, "scale", mi.scale * 0.6, 3.0).set_trans(Tween.TRANS_QUAD)
	if not loading:
		Effects.flash(self, c, Color(1.0, 0.6, 0.9), 14.0, 90.0, 2.0)
		Effects.burst(self, c, Vector3.UP, Color(1.0, 0.5, 0.85), 120, 18.0, 2.0, 0.25, 4.0, 180.0)
		Sfx.play_at(self, "explosion", c, 12.0, 0.3)


## The player died, or walked out: back to the approach. The gates stay open.
func _reset() -> void:
	_unhook_waves()
	if holdout != null and is_instance_valid(holdout):
		if holdout.state == "active":
			holdout.reset()
		holdout.queue_free()
	holdout = null
	_clear_caches()
	if _switch != null and is_instance_valid(_switch):
		_switch.queue_free()
	_switch = null
	if boss != null and is_instance_valid(boss):
		boss.reset_fight()
	stage = "approach"
	_move_marker(heart)
	print("FINALE %s RESET" % id)


func step_text() -> String:
	match stage:
		"locked":
			return "Locked: clear the three hives, take both uplinks and hold the forward base (%d of %d done)" % [requires_done(), requires.size()]
		"assault":
			var g := next_gate()
			var m := _membranes()
			if g != "" and m != null:
				return "Destroy the pylons feeding the %s: %d left" % [str(m.gates[g].spec.get("title", "gate")).to_lower(), m.pylons_left(g)]
			return "Break through the gates"
		"approach":
			return "Enter the reactor chamber"
		"legs":
			return "Break the Colossus's knees: %d left" % boss.knees_left()
		"pylons":
			return "Destroy the shield pylons: %d left" % boss.pylons_left()
		"overload":
			return "Hold the overload switch at the heart"
		"holdout":
			if holdout != null and is_instance_valid(holdout):
				return "Hold the heart: wave %d of %d" % [mini(int(holdout.waves_done) + 1, wave_count), wave_count]
		"done":
			return "The heart is dark"
	return "The heart is dark" if state == "complete" else ""


func _on_complete(loading: bool) -> void:
	stage = "done"
	_unhook_waves()
	_clear_caches()
	if _switch != null and is_instance_valid(_switch):
		_switch.queue_free()
	if loading:
		if boss != null and is_instance_valid(boss):
			boss.queue_free()
		boss = null
		_heart_dark.call_deferred(true)
		return
	print("FINALE %s COMPLETE: the Hulk has fallen" % id)
	if campaign != null:
		campaign.pay(0, 10, "The Colossus down")
		campaign.transmission.clear()
		if campaign.will_play("after"):
			# once it has burned
			get_tree().create_timer(5.0, false).timeout.connect(_after)
			return
		_banner("THE HEART IS DARK", "", 5.0)
		_say(["CPT. HALE: ...It's over. Every Thorn on the planet just went quiet.", "COMMAND: Verdant Hold, this is Command. Come home."])
		if campaign.main.autotest:
			campaign.finish()   # now: the run ends on zone_done, before the delay
		else:
			campaign.transmission.drained.connect(campaign.finish, CONNECT_ONE_SHOT)


## The last cutscene, then the ending.
func _after() -> void:
	var scene: Node = campaign.play_scene("after")
	if scene != null:
		await scene.finished
	campaign.finish()
