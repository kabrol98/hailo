extends Node
## A cutscene in the running zone (scripts/cutscene/). The world is paused
## while it plays, so nothing can hurt the player and nothing they left
## half-done moves on. The scene itself and whatever it wakes keep going.
##
## A scene extends this and fills in _build(): place props under `stage`, then
## queue what happens with at(), say() and shot(). say() returns when the line
## ends, so timings follow the recorded performance. _step() runs every frame.
## _restore() puts back anything it changed and runs however the scene ends.
##
## Hold interact, or press pause / back, to skip. Bot runs and tests never see
## one unless they set `forced`. LINES is what tools/audio/dialogue.py renders.

signal finished

const Radio = preload("res://scripts/campaign/radio.gd")
const Sfx = preload("res://scripts/sfx.gd")
const Overlay = preload("res://scripts/cutscene/overlay.gd")

const SKIP_HOLD := 0.7

static var forced := false

var main: Node
var campaign: Node
var player: Node3D
var arena: Node
var cam := Camera3D.new()
var stage := Node3D.new()
var voice := Radio.new()
var overlay: Control
var t := 0.0
## Set by _build(): the scene ends here.
var length := 5.0
var shake := 0.0
## Black over the picture, 0..1, and a line of text on it.
var fade := 1.0
var card := ""
var hold := 0.0
## Film bars. A scene in the player's eyes has none.
var bars := true
var _scores: Array[AudioStreamPlayer] = []
## When things happen, for tools/audio/scenes.py, which scores them.
var beats := {}
## Its own random numbers: a scene must not move the game's.
var rng := RandomNumberGenerator.new()
var _cues: Array = []
var _shots: Array = []
var _fades: Array = []
var _done := false
var _hud_was := true


static func allowed(main_node: Node) -> bool:
	if forced:
		return true
	if main_node.autotest or main_node.practice:
		return false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--test=") or a in ["--padtest", "--weapontest", "--views", "--navtest"]:
			return false
	return true


func play(on: Node) -> void:
	campaign = on
	main = campaign.main
	player = campaign.player
	arena = campaign.arena
	name = "Cutscene"
	process_mode = Node.PROCESS_MODE_ALWAYS
	rng.seed = 7
	main.add_child(self)
	stage.name = "Stage"
	main.world.add_child(stage)
	stage.process_mode = Node.PROCESS_MODE_ALWAYS
	cam.fov = 45.0
	cam.near = 0.1
	cam.far = 920.0
	stage.add_child(cam)
	voice.simulate = campaign.transmission.simulate
	add_child(voice)
	var layer := CanvasLayer.new()
	layer.layer = 8
	add_child(layer)
	overlay = Overlay.new()
	overlay.scene = self
	layer.add_child(overlay)
	main.state = "cutscene"
	get_tree().paused = true
	_hud_was = main.hud.visible
	main.hud.visible = false
	player.visible = false   # its hands are in the world, at the player's eye
	_build()
	_cues.sort_custom(func(a, b): return a[0] < b[0])
	cam.current = true
	_advance(0.0)
	print("CUTSCENE %s (%.1f s)" % [get_script().resource_path.get_file().get_basename(), length])
	if not beats.is_empty():
		print("BEATS %s" % JSON.stringify(beats))


# ------------------------------------------------------------- for a scene

func _build() -> void:
	pass


func _step(_dt: float) -> void:
	pass


func _restore() -> void:
	pass


## Run `what` at `when` seconds.
func at(when: float, what: Callable) -> void:
	_cues.append([when, what])


## Speak a line at `when`. Returns the time it ends.
func say(when: float, line: String) -> float:
	at(when, func(): voice.enqueue([line], true))
	var clip := Radio.clip(line)
	return when + (clip.get_length() if clip != null else Radio.FALLBACK_TIME)


## The camera goes from one [position, look-at, fov] to another between two
## times. Shots that don't meet are a cut.
func shot(from: float, to: float, a: Array, b: Array) -> void:
	_shots.append([from, to, a, b])


## Black goes from its last value to `v` between two times.
func fade_to(v: float, from: float, to: float) -> void:
	_fades.append([from, to, v])


func sound(clip: String, vol_db := 0.0, pitch := 1.0) -> AudioStreamPlayer:
	var path := "res://assets/audio/effects/%s.wav" % clip if not clip.contains("/") else "res://assets/audio/%s.wav" % clip
	var p := AudioStreamPlayer.new()
	p.stream = load(path)
	if clip == "dropship":
		var loop: AudioStreamWAV = p.stream.duplicate()
		loop.loop_mode = AudioStreamWAV.LOOP_FORWARD
		loop.loop_end = int(loop.get_length() * loop.mix_rate)
		p.stream = loop
	p.bus = &"Effects"
	p.volume_db = vol_db
	p.pitch_scale = pitch
	p.finished.connect(p.queue_free)
	add_child(p)
	if DisplayServer.get_name() != "headless":
		p.play()
	return p


## Music or sound written to the whole scene, kept in step with it.
func score(clip: String, bus: StringName, vol_db := 0.0) -> void:
	var file := "res://assets/audio/scene/%s.ogg" % clip
	main.soundscape.scored = true
	if not ResourceLoader.exists(file):   # not mixed yet
		push_warning("no %s" % file)
		return
	var p := AudioStreamPlayer.new()
	p.stream = load(file)
	p.bus = bus
	p.volume_db = vol_db
	p.finished.connect(p.queue_free)
	add_child(p)
	_scores.append(p)
	if DisplayServer.get_name() != "headless":
		p.play()


func _keep_time() -> void:
	for p in _scores:
		if is_instance_valid(p) and p.playing and absf(p.get_playback_position() - t) > 0.15:
			p.seek(t)


func ground(x: float, z: float) -> float:
	return arena.height_at(x, z)


# ------------------------------------------------------------- running it

func _process(delta: float) -> void:
	if _done:
		return
	_advance(minf(delta, 0.1))
	if Input.is_action_pressed("interact") or Input.is_action_pressed("pad_x"):
		hold += delta
		if hold >= SKIP_HOLD:
			end()
			return
	else:
		hold = maxf(hold - delta * 2.0, 0.0)
	if t >= length:
		end()


func _advance(dt: float) -> void:
	t += dt
	while not _cues.is_empty() and float(_cues[0][0]) <= t:
		var c: Array = _cues.pop_front()
		(c[1] as Callable).call()
	var v := 1.0
	for f in _fades:
		if t >= float(f[1]):
			v = f[2]
		elif t > float(f[0]):
			v = lerpf(v, f[2], (t - float(f[0])) / (float(f[1]) - float(f[0])))
	fade = v
	_keep_time()
	_step(dt)
	_aim(dt)
	overlay.queue_redraw()


func _aim(dt: float) -> void:
	var s: Array = []
	for c in _shots:
		if t >= float(c[0]):
			s = c
	if s.is_empty():
		return
	var k := smoothstep(0.0, 1.0, clampf((t - float(s[0])) / maxf(float(s[1]) - float(s[0]), 0.01), 0.0, 1.0))
	var a: Array = s[2]
	var b: Array = s[3]
	var pos: Vector3 = (a[0] as Vector3).lerp(b[0], k)
	var look: Vector3 = (a[1] as Vector3).lerp(b[1], k)
	shake = maxf(shake - dt * 0.6, 0.0)
	# a hand-held sway, and the blast on top of it
	var sway := Vector3(sin(t * 0.9), sin(t * 1.3 + 1.0), 0.0) * 0.004
	var hit := Vector3(sin(t * 41.0), sin(t * 53.0), sin(t * 37.0)) * shake * shake * 0.09
	cam.fov = lerpf(a[2], b[2], k)
	cam.look_at_from_position(pos, look)
	cam.rotation += sway + hit


## Over, or skipped.
func end() -> void:
	if _done:
		return
	_done = true
	main.soundscape.scored = false
	if t >= length:   # the last chord rings on into the fight
		for p in _scores:
			if is_instance_valid(p) and p.playing:
				p.reparent(main)
	voice.clear()
	_restore()
	stage.queue_free()
	player.visible = true
	main.hud.visible = _hud_was
	player.camera.current = true
	main.state = "playing"
	get_tree().paused = false
	finished.emit()
	queue_free()
