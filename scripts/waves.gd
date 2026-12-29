extends Node
## Endless escalating waves of Thorn attackers emerging from jungle trails.

signal wave_started(n: int)
signal wave_cleared(n: int)
signal announce(text: String)

const EnemyFactory = preload("res://scripts/enemy_factory.gd")
const Sfx = preload("res://scripts/sfx.gd")
const Difficulty = preload("res://scripts/difficulty.gd")

var spawn_points: Array = []
var player: Node3D
var wave := 0
var to_spawn: Array = []
var alive_count := 0
var spawn_cd := 0.0
var intermission := 5.0
## Wave mode starts the first wave after `intermission`; the campaign starts
## waves itself (holdouts), so it turns this off.
var auto_start := true
var in_wave := false
var kills := 0
var max_alive := 10
## The campaign encounter owns the director through prep and intermissions.
var defense: Node
var _announced := {}
var _count := {}   # type -> how many this wave has sent


func paced() -> bool:
	return defense != null and defense.paced


func waiting_for_finale() -> bool:
	return paced() and to_spawn.size() == 1 and to_spawn.front() in ["bulwark", "lancer"]


## Every 5th wave doubles the stalkers.
static func is_swarm(n: int) -> bool:
	return n % 5 == 0


## Bulwarks or lancers in wave n: one on the type's first wave on every
## difficulty, then one more every `every` waves on Normal. The difficulty's
## `heavy` multiplier sets the pace of those extras (Easy adds them slower,
## Hard and Nightmare faster), so the first heavies never change.
static func heavies(n: int, first: int, every: int) -> int:
	if n < first:
		return 0
	# the epsilon keeps float error from dropping an exact step (1.15 * 60 / 3)
	return 1 + int(floor(float(n - first) * Difficulty.v("heavy") / float(every) + 0.0001))


func remaining() -> int:
	return alive_count + to_spawn.size()


func _physics_process(delta: float) -> void:
	if player == null or not player.is_alive():
		return
	if not in_wave:
		if not auto_start:
			return
		intermission -= delta
		if intermission <= 0.0:
			_start_wave()
		return
	if waiting_for_finale() and alive_count > 0:
		spawn_cd = 4.0
	elif not to_spawn.is_empty() and alive_count < max_alive:
		spawn_cd -= delta
		if spawn_cd <= 0.0:
			_spawn(to_spawn.pop_front())
			spawn_cd = randf_range(1.7, 2.35) if paced() else randf_range(0.4, 1.2)
	# stragglers stop sniping from the treeline and close in
	if (to_spawn.is_empty() or waiting_for_finale()) and alive_count <= 2:
		for e in get_tree().get_nodes_in_group("enemy"):
			if e.aware:
				continue   # campaign squads aren't part of the wave
			e.min_range = minf(e.min_range, 5.0)
			e.max_range = minf(e.max_range, 14.0)
	if to_spawn.is_empty() and alive_count <= 0:
		in_wave = false
		intermission = 12.0
		player.on_wave_cleared()
		wave_cleared.emit(wave)


## Stop the wave now and remove its enemies (a campaign holdout reset when
## the player dies). Wave mode never calls it.
func abort() -> void:
	for e in get_tree().get_nodes_in_group("enemy"):
		if not e.aware:
			e.remove_from_group("enemy")
			e.queue_free()
	to_spawn.clear()
	alive_count = 0
	in_wave = false
	auto_start = false


func _start_wave() -> void:
	wave += 1
	in_wave = true
	_count.clear()
	max_alive = mini(2 + defense.waves_done, 3) if paced() else mini(8 + wave, 18)
	to_spawn = defense.composition(defense.waves_done, Difficulty.v("wave")) if paced() else _composition(wave)
	spawn_cd = 0.5
	Sfx.play_ui(self, "wave", 0.0)
	wave_started.emit(wave)


func _composition(n: int) -> Array:
	var list: Array = []
	var size := Difficulty.v("wave")
	var stalkers := maxi(1, int(round((2 + n) * size)))
	var troopers := maxi(1, int(round((1 + int(n * 1.2)) * size)))
	var bulwarks := heavies(n, 3, 3)
	var lancers := heavies(n, 4, 2)
	if is_swarm(n):
		stalkers *= 2
	for i in stalkers:
		list.append("stalker")
	for i in troopers:
		list.append("trooper")
	list.shuffle()
	# heavies arrive mid-wave
	var mid := list.size() / 2
	for i in bulwarks:
		list.insert(mini(mid + i * 2, list.size()), "bulwark")
	for i in lancers:
		list.insert(mini(2 + i * 3, list.size()), "lancer")
	return list


func _spawn(type: String) -> void:
	var candidates: Array = []
	for sp in spawn_points:
		if (sp as Vector3).distance_to(player.global_position) > 28.0:
			candidates.append(sp)
	if candidates.is_empty():
		candidates = spawn_points.duplicate()
		if paced():
			var far := 0.0
			for point in candidates:
				far = maxf(far, player.global_position.distance_to(point))
			candidates = candidates.filter(func(point): return player.global_position.distance_to(point) >= far - 3.0)
	var sp: Vector3 = candidates[randi() % candidates.size()]
	_count[type] = _count.get(type, 0) + 1
	var e := EnemyFactory.create(type, wave, "wave%d" % wave, _count[type])
	e.player = player
	get_parent().add_child(e)
	e.global_position = sp + Vector3(randf_range(-2.5, 2.5), 0.3, randf_range(-2.5, 2.5))
	e.died.connect(_on_enemy_died)
	alive_count += 1
	if (type == "bulwark" or type == "lancer") and not _announced.has(type):
		_announced[type] = true
		announce.emit("BULWARK INBOUND — strip its shield with plasma" if type == "bulwark" else "LANCER SPOTTED — watch for the red targeting beam")


func _on_enemy_died(e: Node) -> void:
	alive_count -= 1
	kills += 1
	if player != null and is_instance_valid(player):
		# headshot kills are worth 50% more
		player.add_score(int(e.score_value * (1.5 if e.headshot_kill else 1.0)), e.headshot_kill)
