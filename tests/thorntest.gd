extends Node
## Sample the same paused encounter at known distances and orientations.
const Enemy = preload("res://scripts/enemy.gd")
const Voice = preload("res://scripts/thorn_audio.gd")

class Giant extends Node3D:
	signal foot_planted(at: Vector3, strength: float)
	var fighting := true
	var alive := true
	var hp := 1.0

	func health_frac() -> float:
		return hp


var main: Node
var failures := 0


func _check(label: String, ok: bool) -> void:
	if not ok:
		failures += 1
	print("PASS " if ok else "FAIL ", label)


func _count(cue: String) -> int:
	return get_tree().get_node_count_in_group("thorn_" + cue)


func _spawn(kind: String) -> Node3D:
	var e := Enemy.new()
	e.setup(kind, 4)
	e.player = main.player
	e.awareness = "guard"
	main.world.add_child(e)
	e.global_position = Vector3(0, 0, -7)
	# Normal headless simulations skip audio. Opt individual actors back in.
	if not e.thorn_audio:
		e.thorn_audio = Voice.new()
		e.thorn_audio.species = kind
		e.add_child(e.thorn_audio)
	return e


func _ready() -> void:
	for kind in Voice.TYPES + Voice.BOSSES:
		for cue in Voice.REACH:
			if kind in Voice.BOSSES and cue in ["alert", "ready"]:
				continue
			var clip := Voice.sample(kind, cue)
			_check("%s %s" % [kind, cue], clip != null and not clip.stereo and clip.get_length() > 0.1)
	var camera := Camera3D.new()
	add_child(camera)
	camera.position = Vector3.UP
	camera.make_current()
	var rear := AudioServer.get_bus_index(Voice.REAR_BUS)
	_check("rear filter follows effects volume", rear > 0 and AudioServer.get_bus_send(rear) == &"Effects")
	var e := _spawn("trooper")
	var v: Voice = e.thorn_audio
	v._physics_process(6.0)
	_check("nearby guard breathes", _count("idle") == 1 and _count("alert") == 0)
	e.awareness = "combat"
	v._physics_process(0.1)
	v._physics_process(0.1)
	_check("one call entering combat", _count("alert") == 1)
	e.shield -= 10
	v._physics_process(0.1)
	_check("shield absorbs hit silently for voice", _count("pain") == 0)
	e.health -= 4
	v._physics_process(0.1)
	e.health -= 4
	v._physics_process(0.1)
	_check("pain throttled", _count("pain") == 1)
	e.fire_cd = 0.4
	e._advance_attack(0.1)
	e._advance_attack(0.1)
	_check("single pre-burst cue", _count("ready") == 1 and is_equal_approx(e.fire_cd, 0.2))
	var warning: AudioStreamPlayer3D = v._warning
	_check("front direct", warning.bus == &"Effects")
	camera.rotation.y = PI
	v._physics_process(0.01)
	_check("turning away reroutes active cue", warning.bus == Voice.REAR_BUS)
	e.stun_t = 0.5
	v._physics_process(0.1)
	_check("stun cuts warning", warning.is_queued_for_deletion())
	e.free()
	e = _spawn("sentry")
	v = e.thorn_audio
	v._physics_process(0.5)
	_check("stationary sentry has no steps", _count("move") == 0)
	e.turret.rotation.y = 0.8
	v._physics_process(0.1)
	_check("turning sentry servo", _count("move") == 1)
	e.free()
	e = _spawn("lancer")
	v = e.thorn_audio
	v._physics_process(0.5)
	for i in 4:
		e.position.x += 0.6
		v._physics_process(0.1)
	_check("hover follows horizontal travel", _count("move") == 1)
	e.global_position.z = 80
	_check("distance cutoff", v._emit("ready") == null)
	e.global_position.z = 6
	for i in 12:
		v._emit("move")
	_check("motion cap", _count("move") == Voice.LIMIT.move)
	v.warn()
	_check("warnings survive saturated movement", _count("ready") == 1)
	e.alive = false
	v._physics_process(0.01)
	_check("death clears cues", v.get_children().all(func(n): return n.is_queued_for_deletion()))
	e.free()
	var giant := Giant.new()
	main.world.add_child(giant)
	v = Voice.new()
	v.species = "colossus"
	giant.add_child(v)
	var foot := Vector3(6, 0, 5)
	giant.foot_planted.emit(foot, 0.5)
	giant.position.x += 2.0
	_check("Colossus impact stays at foot contact", v.get_child_count() == 1
		and v.get_child(0).global_position.is_equal_approx(foot))
	giant.hp = 0.7
	v._physics_process(0.1)
	_check("boss injury", _count("pain") == 1)
	giant.free()
	camera.queue_free()
	await get_tree().create_timer(0.3).timeout
	print("THORNTEST DONE: %d failure(s)" % failures)
	main.test_finished(failures)
