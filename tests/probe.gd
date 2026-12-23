extends Node
## What a probe (tools/probe.py) starts from: the level is built, the player
## stands in it, the navigation maps are ready, and the things a question is
## usually about are a name away. tools/probe.py writes `extends` this file and
## puts your snippet in _probe().

const Enemy = preload("res://scripts/enemy.gd")
const EnemyFactory = preload("res://scripts/enemy_factory.gd")
const Weapons = preload("res://scripts/weapons.gd")
const Levels = preload("res://scripts/levels.gd")
const Zones = preload("res://scripts/campaign/zones.gd")

var main: Node
var arena: Node
var player: Node3D
var waves: Node
## the campaign, in a zone (else null)
var camp: Node
var fails := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_go.call_deferred()


func _go() -> void:
	arena = main.arena
	player = main.player
	waves = main.waves
	camp = main.campaign
	# nobody turns up unasked: no waves, no squads (--play leaves them on)
	if not OS.get_cmdline_user_args().has("--play"):
		waves.set_physics_process(false)
		if camp:
			camp.director.disable()
	main.start_game()
	for m in arena.nav_maps:
		while NavigationServer3D.map_get_iteration_id(m.map) == 0:
			await get_tree().physics_frame
	await get_tree().physics_frame
	await _probe()
	print("PROBE DONE")
	main.test_finished(fails)


func _probe() -> void:
	pass


## Let the game run for t seconds of game time.
func secs(t: float) -> void:
	for i in int(ceil(t * Engine.physics_ticks_per_second)):
		await get_tree().physics_frame


## Let the game run until cond() holds; false if it still doesn't after limit s.
func until(cond: Callable, limit := 30.0) -> bool:
	for i in int(ceil(limit * Engine.physics_ticks_per_second)):
		if cond.call():
			return true
		await get_tree().physics_frame
	return false


func check(what: String, ok: bool, detail := "") -> void:
	print("%s  %s%s" % ["PASS" if ok else "FAIL", what, "  (%s)" % detail if detail != "" else ""])
	if not ok:
		fails += 1


## The terrain's surface at x, z.
func ground(x: float, z: float) -> Vector3:
	return Vector3(x, arena.height_at(x, z), z)


## The first solid thing between two points: {position, normal, collider, ...}.
func ray(from: Vector3, to: Vector3) -> Dictionary:
	return arena.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to))


## The path an enemy takes between two points. big: on the bulwark's map.
func path(from: Vector3, to: Vector3, big := false) -> PackedVector3Array:
	var map: RID = arena.nav_maps[1 if big else 0].map
	return NavigationServer3D.map_get_path(map, NavigationServer3D.map_get_closest_point(map, from),
		NavigationServer3D.map_get_closest_point(map, to), true)


## The nearest point of the navmesh, and so how far p is off it.
func on_nav(p: Vector3, big := false) -> Vector3:
	return NavigationServer3D.map_get_closest_point(arena.nav_maps[1 if big else 0].map, p)


## A live enemy ("trooper", "stalker", "bulwark", ...) at p, after the player.
func spawn(type: String, p: Vector3, wave := 3) -> Node3D:
	var e: Node3D = EnemyFactory.create(type, wave)
	e.player = player
	main.world.add_child(e)
	e.global_position = p + Vector3.UP * 0.2
	return e


func enemies() -> Array:
	return get_tree().get_nodes_in_group("enemy")


func move_player(p: Vector3) -> void:
	player.global_position = p + Vector3.UP * 0.5
	player.velocity = Vector3.ZERO
	await secs(0.3)
