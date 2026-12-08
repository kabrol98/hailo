extends Node
## Runs a campaign zone's objectives and enemy population: builds the squads,
## hives and holdouts the zone script lists (squads(), hives(), holdouts()),
## and twice a second applies the activation rings (squad.gd): spawn squads
## the player comes near, nearest first, within MAX_ACTIVE live enemies;
## despawn the ones left behind; calm enemies past squad.FULL m update at 2 Hz.
##
## --holdout (debug/tests): start the zone's first holdout as soon as the
## navigation map is ready.

const SquadScript = preload("res://scripts/campaign/squad.gd")
const HiveScript = preload("res://scripts/campaign/hive.gd")
const HoldoutScript = preload("res://scripts/campaign/holdout.gd")
const EnemyScript = preload("res://scripts/enemy.gd")

const MAX_ACTIVE := 40
const TICK := 0.5

var main: Node
var arena: Node
var player: Node3D
var waves: Node
var tier := 1
var squads: Array = []
var hives: Array = []
var holdouts: Array = []
## Off: no squads spawn (tests that place their own enemies turn it off).
var enabled := true
## Campaign enemies killed (squads and hive pods).
var kills := 0
var _t := 0.0
var _ready_nav := false


func setup() -> void:
	EnemyScript.exclusions.clear()
	EnemyScript.cover = arena
	var by_id := {}
	if arena.has_method("squads"):
		for spec in arena.squads():
			var s := (spec as Dictionary).duplicate()
			s["tier"] = tier
			var sq := SquadScript.new(s)
			squads.append(sq)
			by_id[sq.id] = sq
	if arena.has_method("hives"):
		for spec in arena.hives():
			var h := HiveScript.new()
			h.name = "Hive_" + str(spec.id)
			h.player = player
			add_child(h)
			var s := (spec as Dictionary).duplicate()
			s["tier"] = tier
			h.setup(s, arena)
			h.released.connect(func(e): e.died.connect(_on_enemy_died))
			for sid in spec.get("squads", []):
				var sq = by_id[sid]
				sq.owner_obj = h
				h.squads.append(sq)
			hives.append(h)
	if arena.has_method("holdouts"):
		for spec in arena.holdouts():
			var o := HoldoutScript.new()
			o.name = "Holdout_" + str(spec.id)
			o.player = player
			o.waves = waves
			add_child(o)
			var s := (spec as Dictionary).duplicate()
			s["tier"] = tier
			o.setup(s, arena)
			holdouts.append(o)
	var n := 0
	for sq in squads:
		n += sq.size()
	print("Campaign: %d squads (%d enemies), %d hive(s), %d holdout(s)" % [squads.size(), n, hives.size(), holdouts.size()])


func active_count() -> int:
	var n := 0
	for sq in squads:
		if sq.spawned:
			n += sq.members.size()
	for h in hives:
		n += h.pod_enemies.size()
	return n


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
	if not _ready_nav:
		# enemies query their navigation maps as soon as they spawn
		var map: RID = get_viewport().get_world_3d().navigation_map
		if NavigationServer3D.map_get_iteration_id(map) == 0:
			return
		_ready_nav = true
		if OS.get_cmdline_user_args().has("--holdout") and not holdouts.is_empty():
			holdouts[0].activate()
	if player == null or not is_instance_valid(player):
		return
	var pp := player.global_position
	for h in hives:
		h.tick(TICK)
	if not enabled:
		return
	EnemyScript.night = main.settings.get_v("time_of_day") == "night"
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


func _on_enemy_died(e: Node) -> void:
	kills += 1
	if player != null and is_instance_valid(player):
		player.add_score(int(e.score_value * (1.5 if e.headshot_kill else 1.0)), e.headshot_kill)


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
