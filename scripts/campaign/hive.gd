extends Node3D
## A hive (design doc "Hives"): a garrison of squads around a heart and
## spawner pods. Clear it by destroying the heart with no garrison left inside
## its radius.
##
## Full alert: once any garrison member has been fighting for FULL_ALERT_TIME
## seconds the whole garrison joins in and each live pod releases an enemy
## every POD_INTERVAL s (at most POD_MAX alive from pods). With the heart down
## and only a few enemies left, the stragglers come for the player. Breaking
## the heart before full alert is the unseen bonus (+50% salvage, later).
##
## Spec (from the zone script's hives()):
##   {id, center: Vector3, radius, heart: Vector3, pods: [Vector3], squads: [squad spec ids]}

signal cleared(hive: Node)
## A pod released `e` (the director counts its kill).
signal released(e: Node)

const HivePart = preload("res://scripts/campaign/hive_part.gd")
const EnemyScript = preload("res://scripts/enemy.gd")

const FULL_ALERT_TIME := 5.0
const POD_INTERVAL := 20.0
const POD_MAX := 4
const STRAGGLERS := 3

var id := ""
var center := Vector3.ZERO
var radius := 30.0
var tier := 1
var player: Node3D
var squads: Array = []
var heart: Node
var pods: Array = []
var pod_enemies: Array = []
var full_alert := false
var heart_down := false
var done := false
var unseen := false
var _combat_t := 0.0
var _pod_t := 0.0
var _pod_i := 0


func setup(spec: Dictionary, arena: Node) -> void:
	id = spec.id
	tier = int(spec.get("tier", 1))
	radius = float(spec.get("radius", 30.0))
	var c: Vector3 = spec.center
	center = Vector3(c.x, arena.height_at(c.x, c.z), c.z)
	heart = _part("heart", spec.heart, arena, 1.4, 600.0 * (1.0 + 0.5 * (tier - 1)), Color(0.9, 0.2, 0.6))
	heart.destroyed.connect(_on_heart_destroyed)
	for p in spec.pods:
		var pod := _part("pod", p, arena, 0.8, 250.0, Color(0.5, 1.0, 0.3))
		pod.destroyed.connect(func(n): pods.erase(n))
		pods.append(pod)


func _part(kind: String, p: Vector3, arena: Node, size: float, hp: float, col: Color) -> Node:
	var n := HivePart.new()
	n.kind = kind
	n.size = size
	n.max_health = hp
	n.color = col
	n.name = "%s_%s" % [id, kind]
	add_child(n)
	n.global_position = Vector3(p.x, arena.height_at(p.x, p.z) - 0.2, p.z)
	return n


## Enemies of the garrison still standing inside the hive (despawned squads
## count by roster: they're at their posts).
func garrison_left() -> int:
	var n := 0
	for sq in squads:
		if not sq.spawned:
			n += sq.size()
			continue
		for e in sq.members:
			if is_instance_valid(e) and e.alive and _flat(e.global_position) <= radius + 10.0:
				n += 1
	for e in pod_enemies:
		if is_instance_valid(e) and e.alive and _flat(e.global_position) <= radius + 10.0:
			n += 1
	return n


func _flat(p: Vector3) -> float:
	return Vector2(p.x - center.x, p.z - center.z).length()


## Called by the director twice a second.
func tick(dt: float) -> void:
	if done:
		return
	pod_enemies = pod_enemies.filter(func(e): return is_instance_valid(e) and e.alive)
	if not full_alert:
		var fighting := false
		for sq in squads:
			if sq.in_combat():
				fighting = true
		_combat_t = _combat_t + dt if fighting else 0.0
		if _combat_t >= FULL_ALERT_TIME:
			_go_full_alert()
	elif not pods.is_empty() and player != null and _flat(player.global_position) < radius + 60.0:
		_pod_t -= dt
		if _pod_t <= 0.0 and pod_enemies.size() < POD_MAX:
			_pod_t = POD_INTERVAL
			_release(pods[_pod_i % pods.size()])
			_pod_i += 1
	if heart_down:
		var left := garrison_left()
		if left == 0:
			done = true
			for p in pods.duplicate():
				if is_instance_valid(p):
					p.take_damage(1e9, "explosive", center)
			print("HIVE %s CLEARED  unseen=%s" % [id, unseen])
			cleared.emit(self)
		elif left <= STRAGGLERS and player != null:
			# the last few come for the player, as in waves.gd
			for sq in squads:
				for e in sq.members:
					if is_instance_valid(e) and e.alive:
						e.leash = 1000.0
						e.alert(player.global_position)
			for e in pod_enemies:
				e.leash = 1000.0


func _go_full_alert() -> void:
	full_alert = true
	_pod_t = 2.0
	print("HIVE %s FULL ALERT" % id)
	var at: Vector3 = player.global_position if player != null else center
	for sq in squads:
		sq.alert_all(at)


func _release(pod: Node) -> void:
	var e := EnemyScript.new()
	e.setup("stalker" if _pod_i % 2 == 0 else "trooper", 1 + (tier - 1) * 2)
	e.player = player
	e.aware = true
	e.leash = radius
	e.leash_home = center
	e.awareness = "combat"
	# out of the pod's collider, on the hive side; that's also where it
	# returns to (the pod itself is solid)
	var out: Vector3 = center - pod.global_position
	out.y = 0.0
	var at: Vector3 = pod.global_position + out.normalized() * 3.0 + Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0))
	e.post = at
	get_parent().add_child(e)
	e.global_position = at + Vector3.UP * 0.5
	e.known_pos = player.global_position
	pod_enemies.append(e)
	released.emit(e)


func _on_heart_destroyed(_n: Node) -> void:
	heart_down = true
	unseen = not full_alert
	print("HIVE %s HEART DESTROYED  unseen=%s" % [id, unseen])
