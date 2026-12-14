extends Node
## A campaign zone's enemy population: builds the squads the zone script lists
## (squads()) and twice a second applies the activation rings (squad.gd):
## spawn squads the player comes near, nearest first, within MAX_ACTIVE live
## enemies; despawn the ones left behind; calm enemies past squad.FULL m update
## at 2 Hz. Objectives (campaign.gd) hand it the other enemies they spawn
## (hive pods, uplink waves) through add_extra(), so the budget counts them.

const SquadScript = preload("res://scripts/campaign/squad.gd")
const EnemyScript = preload("res://scripts/enemy.gd")

const MAX_ACTIVE := 40
const TICK := 0.5

var main: Node
var arena: Node
var player: Node3D
var tier := 1
var squads: Array = []
var by_id := {}
## Enemies objectives spawned outside squads.
var extras: Array = []
## Off: no squads spawn (tests that place their own enemies turn it off).
var enabled := true
## Campaign enemies killed (squads, pods, uplink waves).
var kills := 0
## The navigation maps have synced (enemies can spawn).
var nav_ready := false
## Blight (shield recharge) and hazards (spore-fog sight), set by campaign.gd.
var blight: Node
var hazards: Node
var _t := 0.0


func setup() -> void:
	EnemyScript.exclusions.clear()
	EnemyScript.cover = arena
	if arena.has_method("squads"):
		for spec in arena.squads():
			var s := (spec as Dictionary).duplicate()
			s["tier"] = tier
			var sq := SquadScript.new(s)
			squads.append(sq)
			by_id[sq.id] = sq
	var n := 0
	for sq in squads:
		n += sq.size()
	print("Campaign: %d squads (%d enemies)" % [squads.size(), n])


func add_extra(e: Node) -> void:
	extras.append(e)
	e.died.connect(_on_enemy_died)


func active_count() -> int:
	var n := 0
	for sq in squads:
		if sq.spawned:
			n += sq.members.size()
	extras = extras.filter(func(e): return is_instance_valid(e) and e.alive)
	return n + extras.size()


## Despawn every squad and stop spawning (tests).
func disable() -> void:
	enabled = false
	for sq in squads:
		sq.despawn()


func _physics_process(delta: float) -> void:
	_t -= delta
	if _t > 0.0:
		return
	_t = TICK
	if not nav_ready:
		# enemies query their navigation maps as soon as they spawn
		var map: RID = get_viewport().get_world_3d().navigation_map
		if NavigationServer3D.map_get_iteration_id(map) == 0:
			return
		nav_ready = true
	if player == null or not is_instance_valid(player):
		return
	_world_effects()
	if not enabled:
		return
	var pp := player.global_position
	if main.autotest and Engine.get_physics_frames() % 600 < 30:
		_report()
	for sq in squads:
		if sq.spawned:
			var keep: float = SquadScript.COMBAT_KEEP if sq.in_combat() else SquadScript.DEACTIVATE
			if _flat(sq.home, pp) > keep or sq.size() == 0:
				sq.despawn()
	var near: Array = []
	for sq in squads:
		if not sq.spawned and sq.size() > 0 and _flat(sq.home, pp) < SquadScript.ACTIVATE:
			near.append(sq)
	near.sort_custom(func(a, b): return _flat(a.home, pp) < _flat(b.home, pp))
	var active := active_count()
	for sq in near:
		if active + sq.size() > MAX_ACTIVE:
			break
		sq.spawn(get_parent(), player, arena)
		for e in sq.members:
			e.died.connect(_on_enemy_died)
		active += sq.size()
	for sq in squads:
		if not sq.spawned:
			continue
		for e in sq.members:
			if is_instance_valid(e):
				e.think_slow = _flat(e.global_position, pp) > SquadScript.FULL


## Every live Thorn enemy (squads, objectives' and waves'): shields recharge
## faster inside blight, spore fog halves sight (theirs or the player's), and
## a sandstorm halves everyone's and keeps lancers from locking on far out;
## a blizzard cuts it (hazards.weather_sight()).
func _world_effects() -> void:
	var fogged: bool = hazards != null and hazards.in_fog(player.global_position)
	var storm: float = hazards.storm_sight() if hazards != null else 1.0
	var lock: float = hazards.lock_range() if hazards != null else 0.0
	var weather: float = hazards.weather_sight() if hazards != null else 1.0
	for e in get_tree().get_nodes_in_group("enemy"):
		if not e.alive:
			continue
		var p: Vector3 = e.global_position
		if blight != null:
			e.shield_boost = blight.shield_mult(p)
		if hazards != null:
			e.sight_mult = (hazards.SIGHT if fogged or hazards.in_fog(p) else 1.0) * storm * weather
			e.lock_range = lock


## Autotest: one line on what the campaign's enemies are doing.
func _report() -> void:
	var states := {}
	for sq in squads:
		for e in sq.members:
			if is_instance_valid(e) and e.alive:
				states[e.awareness] = int(states.get(e.awareness, 0)) + 1
	var spawned := squads.filter(func(s): return s.spawned).size()
	print("CAMPAIGN squads=%d/%d active=%d %s kills=%d player=%s" % [spawned, squads.size(), active_count(), states, kills,
		player.global_position.snapped(Vector3.ONE)])


## Salvage per kill (design doc "Currencies"); elites pay ELITE_MULT times.
const KILL_SALVAGE := {"stalker": 5, "trooper": 10, "lancer": 20, "bulwark": 30, "howler": 10, "sentry": 20}
const ELITE_MULT := 3


func _on_enemy_died(e: Node) -> void:
	kills += 1
	var camp := get_parent()
	if camp != null and camp.has_method("pay"):
		var s: int = KILL_SALVAGE.get(e.type, 5)
		if str(e.get("elite")) not in ["", "<null>"]:
			s *= ELITE_MULT
		camp.pay(s)
	if player != null and is_instance_valid(player):
		player.add_score(int(e.score_value * (1.5 if e.headshot_kill else 1.0)), e.headshot_kill)


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
