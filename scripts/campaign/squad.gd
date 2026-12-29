extends RefCounted
## A campaign squad: a few enemies sharing a home, a leash and alerts.
##
## The squad exists from zone load; its enemies exist only while the player is
## near (activation rings, run by director.gd): they spawn when the player
## comes within ACTIVATE m of home and despawn past DEACTIVATE m, or past
## COMBAT_KEEP m while any of them is fighting. Kills stand: an enemy killed
## stays dead when the squad despawns and respawns, and a survivor comes back
## where it was with the health it had (shields recharge, health doesn't), and
## walks back to its post. Within FULL m of the
## player they're fully processed; further out, calm ones update at 2 Hz.
##
## Spec (from the zone script's squads()):
##   {id, home: Vector3, leash: float, tier: int,
##    members: [{type, post: Vector3, yaw: float, route: [Vector3, ...],
##               elite: "<modifier>" (optional: forces one)}]}
## A post's y picks the storey (arena.floor_at()); 0 is the ground there. Types include
## the campaign's howler and (stationary) sentry.
##
## Elites (design doc "Elites"): each roster entry carries "elite" (a
## modifier or ""), rolled once per member from the squad's threat tier
## (ELITE_CHANCE) unless the spec forces one. It lives on the roster entry, so
## it survives despawn / respawn and the save.
##
## Idle scans: how far through its look-around cycle each member starts comes
## from the squad's id and its index in the spec (scan_phase()), so it is the
## same after a respawn or a reload, and whatever else was built first.

signal member_entered_combat(e: Node)
signal member_killed(e: Node)

const EnemyScript = preload("res://scripts/enemy.gd")
const EnemyFactory = preload("res://scripts/enemy_factory.gd")

const ACTIVATE := 150.0
const DEACTIVATE := 170.0
const COMBAT_KEEP := 200.0
const FULL := 90.0
## Chance a member is an elite, by threat level 0..6 (design doc "Threat
## level": none at 1, 3% at 2 ... 18% at 6).
const ELITE_CHANCE := [0.0, 0.0, 0.03, 0.06, 0.10, 0.14, 0.18]

var id := ""
var home := Vector3.ZERO
var leash := 40.0
var tier := 1
## Member specs still alive (killed ones are removed).
var roster: Array = []
## Live enemy nodes while spawned.
var members: Array = []
var spawned := false
## Which hive (or other objective) this squad garrisons, or null.
var owner_obj = null
## The member specs as the zone script wrote them; roster entries carry their
## index here as "i" (the save stores indices and health).
var original: Array = []


func _init(spec: Dictionary) -> void:
	id = spec.get("id", "")
	home = spec.home
	leash = float(spec.get("leash", 40.0))
	tier = int(spec.get("tier", 1))
	for i in spec.members.size():
		var m: Dictionary = (spec.members[i] as Dictionary).duplicate()
		m["i"] = i
		original.append(m)
	restore()


## Everyone back at their posts at full health (a hive reset by the player's
## death; patrols respawning).
func restore() -> void:
	despawn()
	roster.clear()
	for m in original:
		var r := (m as Dictionary).duplicate()
		r["elite"] = _elite_for(r)
		roster.append(r)


static func elite_chance(threat: int) -> float:
	return ELITE_CHANCE[clampi(threat, 0, ELITE_CHANCE.size() - 1)]


## A member's elite modifier: forced by its spec, else rolled at the squad's
## tier. The roll is seeded by squad id, member and tier, so it is the same
## every time the zone loads (a reload can't reroll an elite away).
func _elite_for(m: Dictionary) -> String:
	if m.has("elite"):
		return str(m.elite)
	return roll_elite("%s#%d" % [id, int(m.get("i", 0))], str(m.type), tier)


static func roll_elite(key: String, type: String, threat: int) -> String:
	var mods := EnemyScript.elite_mods_for(type)
	var chance := elite_chance(threat)
	if mods.is_empty() or chance <= 0.0:
		return ""
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%s#%d" % [key, threat])
	if rng.randf() >= chance:
		return ""
	return mods[rng.randi() % mods.size()]


## Member `i`'s (its index in the spec) idle-scan phase. Nothing to save: it
## only depends on ids the save already keeps.
func scan_phase(i: int) -> float:
	return EnemyScript.scan_phase_for(id, i)


## Make member `i` (its index in the spec) an elite for good (a hive making
## sure it has one).
func force_elite(i: int, mod: String) -> void:
	for list in [original, roster]:
		for m in list:
			if int(m.i) == i:
				m["elite"] = mod


func elites() -> Array:
	return roster.filter(func(m): return str(m.get("elite", "")) != "")


## [{i, hp, elite}] for each member still alive (hp only when hurt).
func save_state() -> Array:
	if spawned:
		# survivors' health is on the live nodes
		for e in members:
			if is_instance_valid(e) and e.alive:
				var m: Dictionary = e.get_meta(&"spec")
				m["hp"] = e.health
	var out: Array = []
	for m in roster:
		var d := {"i": int(m.i), "elite": str(m.get("elite", ""))}
		if m.has("hp"):
			d["hp"] = float(m.hp)
		out.append(d)
	return out


func load_state(list: Array) -> void:
	despawn()
	roster.clear()
	for d in list:
		var i := int(d.get("i", -1))
		if i < 0 or i >= original.size():
			continue
		var m: Dictionary = (original[i] as Dictionary).duplicate()
		if d.has("hp"):
			m["hp"] = float(d.hp)
		# saves from before elites carry none: roll them as a new zone would
		m["elite"] = str(d.elite) if d.has("elite") else _elite_for(m)
		roster.append(m)


func size() -> int:
	return roster.size()


func in_combat() -> bool:
	for e in members:
		if is_instance_valid(e) and e.alive and e.awareness == "combat":
			return true
	return false


## Wave index used for enemy stats (enemy.setup()): tier 1 fights like the
## first waves, each tier adds two.
func stat_wave() -> int:
	return 1 + (tier - 1) * 2


func spawn(parent: Node, player: Node3D, arena: Node) -> void:
	if spawned:
		return
	spawned = true
	members.clear()
	for m in roster:
		var e := EnemyFactory.create(m.type, stat_wave(), str(id), int(m.i))
		e.make_elite(str(m.get("elite", "")))
		e.player = player
		e.aware = true
		e.squad = self
		e.scan_phase = scan_phase(int(m.i))
		e.leash = leash
		e.leash_home = home
		if owner_obj != null and owner_obj.has_method("tune_guard"):
			owner_obj.tune_guard(e)
		var p: Vector3 = m.post
		e.post = Vector3(p.x, arena.floor_at(p), p.z)
		e.post_yaw = float(m.get("yaw", 0.0))
		var route: Array = m.get("route", [])
		e.route = []
		for r in route:
			e.route.append(Vector3(r.x, arena.floor_at(r), r.z))
		e.awareness = "patrol" if not e.route.is_empty() else "guard"
		var at: Vector3 = e.post
		if m.has("hp"):
			e.health = minf(float(m.hp), e.max_health)
		if m.has("at"):
			at = m.at
			if Vector2(at.x - e.post.x, at.z - e.post.z).length() > 2.0:
				e.awareness = "return"
		e.set_meta(&"spec", m)
		parent.add_child(e)
		e.global_position = at + Vector3.UP * 0.3
		e.rotation.y = e.post_yaw
		members.append(e)


## Remove the enemies (survivors keep their place in the roster).
func despawn() -> void:
	if not spawned:
		return
	spawned = false
	for e in members:
		if is_instance_valid(e):
			if e.alive:
				var m: Dictionary = e.get_meta(&"spec")
				m["hp"] = e.health
				m["at"] = e.global_position
			e.squad = null
			e.remove_from_group("enemy")
			e.remove_from_group("aware")
			e.queue_free()
	members.clear()


## A member went into combat: members within SQUAD_ALERT_RANGE m follow
## after a short delay.
func member_alerted(e: Node, pos: Vector3) -> void:
	for m in members:
		if m != e and is_instance_valid(m) and m.alive \
				and (m as Node3D).global_position.distance_to((e as Node3D).global_position) <= EnemyScript.SQUAD_ALERT_RANGE:
			m.alert_later(pos)
	member_entered_combat.emit(e)


## Everyone into combat at once, aimed at `pos` (a hive's full alert).
func alert_all(pos: Vector3) -> void:
	for m in members:
		if is_instance_valid(m) and m.alive:
			m.alert_later(pos, randf_range(0.1, 0.8))


func member_died(e: Node) -> void:
	members.erase(e)
	roster.erase(e.get_meta(&"spec"))
	member_killed.emit(e)
