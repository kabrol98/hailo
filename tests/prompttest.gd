extends Node
## Can a person (not the bot, which "holds" whenever it is near) find and
## trigger everything a zone asks them to hold interact at? For every
## recorder, crate, escort and sabotage: stand where the waypoint points, see
## the prompt on every frame, hold E once, and it triggers. The prompt has to
## stay up on displays faster and slower than the physics rate too, so CI runs
## it at --fixed-fps 30 and 240.
##   godot --headless --fixed-fps 240 -- --test=prompttest --zone=frost --at=landing

var main: Node
var player: Node3D
var arena: Node
var camp: Node
var fails := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


func _check(name: String, ok: bool, detail := "") -> void:
	print("%s  %s%s" % ["PASS" if ok else "FAIL", name, ("  (" + detail + ")") if detail != "" else ""])
	if not ok:
		fails += 1


func _secs(t: float) -> void:
	for i in int(ceil(t * Engine.physics_ticks_per_second)):
		await get_tree().physics_frame


func _run() -> void:
	arena = main.arena
	player = main.player
	camp = main.campaign
	camp.director.disable()
	main.start_game()
	player.godmode = true
	for m in arena.nav_maps:
		while NavigationServer3D.map_get_iteration_id(m.map) == 0:
			await get_tree().physics_frame
	await _secs(1.0)
	var tried := 0
	for o in camp.objectives:
		if o.kind in ["intel", "cache", "escort", "sabotage"]:
			tried += 1
			await _trigger(o)
	_check("the zone has something to trigger", tried > 0, "%d" % tried)
	print("PROMPTTEST DONE: %d failure(s)" % fails)
	main.test_finished(fails)


## Walk up to `o` as its waypoint shows it, on the side facing away from the
## solid prop, and hold E.
func _trigger(o: Node) -> void:
	var at: Vector3 = o.nav_point()
	var off := Vector3(0, 0, 4.0) if o.kind == "escort" else Vector3(1.9, 0, 0)
	var p := at + off
	player.global_position = Vector3(p.x, arena.height_at(p.x, p.z) + 0.3, p.z)
	player.velocity = Vector3.ZERO
	await _secs(0.7)
	var shown := 0
	for i in 60:
		await get_tree().process_frame
		if camp.current_prompt() != "":
			shown += 1
	_check("%s: the prompt stays up" % o.id, shown == 60, "%d of 60 frames, %.1f m off" % [shown, o.flat_dist(player.global_position)])
	var before: String = o.state
	Input.action_press("interact")
	await _secs(2.2 if o.kind == "sabotage" else 1.2)
	Input.action_release("interact")
	_check("%s: holding E triggers it" % o.id, before == "dormant" and o.state != "dormant", "%s -> %s" % [before, o.state])
	if o.state == "active":
		o.reset()
	await _secs(0.1)
