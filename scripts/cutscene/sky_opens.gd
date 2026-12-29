extends "res://scripts/cutscene/eyes.gd"
## The Spire cracks from the top and folds in on itself. It is quiet. Then
## twelve dropships that had only been waiting for that go over, north, and not
## one of them slows down.

const LINES := [
	"OKAFOR: They're not here for us.",
	"COMMAND: Thank you, Hold. You've no idea how long we've waited for that sky.",
	"CPT. HALE: Now you've seen it. Go to Frost. Find Santos.",
]
const Shatter = preload("res://scripts/cutscene/shatter.gd")
const Dropship = preload("res://scripts/cutscene/dropship.gd")

const SAND := Color(0.72, 0.52, 0.34)
const DARK := Color(0.36, 0.25, 0.20)
## Metres a second, and how far back the first of them starts.
const SPEED := 47.0
const ROWS := [[0.0, 0.0, 34.0], [-30.0, 34.0, 42.0], [27.0, 46.0, 39.0], [-6.0, 84.0, 50.0], [-52.0, 108.0, 54.0], [44.0, 118.0, 47.0], [16.0, 156.0, 60.0], [-24.0, 182.0, 44.0], [62.0, 204.0, 62.0], [-70.0, 226.0, 66.0], [4.0, 252.0, 52.0], [33.0, 288.0, 58.0]]

var boss: Node
var fleet: Array[Node3D] = []
var _at := Vector3.ZERO
var _ruin: Node3D
var _crack := 1.5
var _fall := 3.0
var _over := 0.0
var _struck := {}
var _spark: OmniLight3D
var _shown: Array = []
var _watch: Node3D


func _stage() -> void:
	enter = 0.0
	main.atmosphere.apply_time_of_day("dusk")
	if boss == null:   # asked for by name
		for o in campaign.objectives:
			if o.kind == "apex":
				boss = o.boss
	_at = boss.global_position if is_instance_valid(boss) else player.global_position + Vector3(0, 0, -20)
	_at.y = ground(_at.x, _at.z)
	score("sky_opens_music", &"Music", 0.0)
	score("sky_opens_sound", &"Effects", 3.0)
	fade_to(1.0, 0.0, 0.02)
	fade_to(0.0, 0.12, 0.5)
	_break_it()
	_watch = campaign.hazards.get("spire")
	if _watch != null:
		_watch.visible = false   # the eye goes out with it
	var quiet: float = _fall + _ruin.over + 3.8
	_over = quiet + 5.0                # the first is overhead
	var ask := _over + 3.4
	var a := say(ask, LINES[0])
	var renn := a + 1.5
	var r := say(renn, LINES[1])
	var hale := r + 1.7
	var h := say(hale, LINES[2])
	length = h + 3.2
	fade_to(1.0, length - 1.7, length - 0.1)
	beats = {"crack": _crack, "fall": _fall, "down": _fall + _ruin.over, "quiet": quiet, "over": _over, "ask": ask, "asked": a, "renn": renn, "rennd": r, "hale": hale, "haled": h, "end": length}
	at(_crack, func(): shake = 0.5)
	at(_fall + 0.5, func(): shake = 0.9)
	at(_fall + _ruin.over * 0.6, func(): shake = 1.1)
	at(_over - 0.1, func(): shake = 0.55)

	_fly()
	var eye := Vector3(0, 1.62, 0)
	var here := _stand(11.0, 18.5)
	path = [[0.0, here + eye], [_fall + 0.4, here + eye], [_fall + 1.4, _stand(11.6, 19.4) + eye], [_fall + _ruin.over + 1.0, _stand(11.7, 19.6) + eye + Vector3(0, -0.22, 0)], [quiet, _stand(11.3, 18.9) + eye], [_over, _stand(11.0, 18.5) + eye], [length, _stand(12.6, 17.4) + eye]]
	var ok := person()
	var his := _stand(10.9, 14.6)
	var north := _at + Vector3(4, 0, -60)
	var south := _at + Vector3(4, 0, 90)
	ok.way = [[0.0, his, _at], [_fall + 0.6, his, _at], [_fall + 2.0, _stand(11.6, 15.9), _at], [quiet + 2.2, _stand(11.6, 15.9), _at], [quiet + 3.2, _stand(11.6, 15.9), south], [_over + 0.6, _stand(11.6, 15.9), south], [_over + 1.9, _stand(11.6, 15.9), north], [length, _stand(11.6, 15.9), north]]
	ok.cue(0.0, "Hold", 0.0)
	ok.cue(_fall + 0.5, "Backpedal", 0.0, 0.2)
	ok.cue(_fall + 1.9, "Hold", 0.0, 0.4)
	ok.cue(quiet - 0.2, "Idle", 0.0, 0.8)
	var me := func() -> Vector3: return cam.global_position
	var first := func() -> Vector3: return fleet[0].global_position
	var third := func() -> Vector3: return fleet[4].global_position
	ok.gaze = [[0.0, _at + Vector3(0, 13, 0), 0.9], [_fall + 1.8, _at + Vector3(0, 2, 0), 0.8], [quiet + 0.6, me, 0.9], [quiet + 2.0, first, 1.0], [ask - 0.7, third, 1.0], [a - 0.2, me, 1.0], [renn + 1.6, third, 1.0]]
	var head := func() -> Vector3: return (ok.bone("Head") as Vector3) + Vector3(0, -0.05, 0)
	look = [[0.0, _at + Vector3(0, 11.5, 0), 62.0], [_fall + 1.0, _at + Vector3(0, 7.0, 0), 64.0], [_fall + _ruin.over - 0.3, _at + Vector3(0, 2.4, 0), 60.0],
		[quiet + 0.3, func() -> Vector3: return (ok.bone("Head") as Vector3) + Vector3(-0.3, -0.2, 0), 54.0], [quiet + 2.6, func() -> Vector3: return fleet[0].global_position + Vector3(6, -6, 0), 66.0],
		[_over - 0.5, func() -> Vector3: return cam.global_position + Vector3(-3, 34, -20), 74.0], [_over + 1.3, func() -> Vector3: return (fleet[1].global_position + fleet[5].global_position) * 0.5, 66.0],
		[ask - 0.1, head, 50.0], [a + 0.6, func() -> Vector3: return (fleet[11].global_position + fleet[6].global_position) * 0.5 + Vector3(0, -8, 0), 50.0],
		[hale + 0.6, _at + Vector3(-1.0, 1.6, 0), 52.0], [hale + 2.4, func() -> Vector3: return fleet[10].global_position + Vector3(0, -34, 0), 40.0]]
	carry = [[0.0, 0.2], [_fall + 1.0, 0.7], [quiet, 1.0], [length, 1.0]]
	quick = 1.1


func _stand(x: float, z: float) -> Vector3:
	return Vector3(_at.x + x, ground(_at.x + x, _at.z + z), _at.z + z)


## The Spire as it stood, in pieces that haven't moved yet.
func _break_it() -> void:
	var source: MeshInstance3D
	if is_instance_valid(boss):
		var v: Node3D = boss._visual
		var was := v.transform
		v.transform = Transform3D(was.basis.orthonormalized(), Vector3.ZERO)
		v.rotation = Vector3(0, was.basis.get_euler().y, 0)
		for m: MeshInstance3D in v.find_children("*", "MeshInstance3D", true, false):
			if m.mesh is ArrayMesh and (source == null or m.name != "Shadow") and m.name != "Shadow":
				source = m
		if source != null:
			_ruin = Shatter.build(stage, source, 46, _at.y, 3.6, rng)
		v.transform = was
		boss.visible = false
		_shown.append(boss)
		for p in boss.pylons:
			if is_instance_valid(p) and p.visible:
				p.visible = false
				_shown.append(p)
	if _ruin == null:   # no art pack: there is nothing standing to break
		_ruin = Shatter.new()
		stage.add_child(_ruin)
	_spark = OmniLight3D.new()
	_spark.light_color = Color(1.0, 0.42, 0.18)
	_spark.omni_range = 26.0
	stage.add_child(_spark)
	_spark.global_position = _at + Vector3(0, 9.0, 2.6)
	at(_crack, func(): dust.puff(_at + Vector3(0.4, 14.0, 0.6), 1.2, 14, DARK))
	at(_crack + 0.55, func(): dust.puff(_at + Vector3(-0.8, 11.6, 0.9), 1.6, 16, DARK))
	at(_crack + 1.0, func(): dust.puff(_at + Vector3(0.7, 8.4, 1.3), 2.0, 20, DARK))
	for k in 4:
		at(_fall + 1.4 + 0.8 * k, func(): _billow(k))


## What a tower throws out when it comes down.
func _billow(k: int) -> void:
	dust.wave(_at + Vector3(0, 0.8, 0), 12.0 + 3.0 * k, 60, Color(SAND, 0.8))
	for i in 7:
		var way := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 7.0 + k * 0.5)
		dust.puff(_at + way * (2.5 + 2.4 * k) + Vector3(0, 1.4 + 0.5 * k, 0), 5.4 + 1.2 * k, 16, SAND.lerp(DARK, 0.25 * (i % 3)))


func _fly() -> void:
	var one := Dropship.build(stage, false)
	one.flare.shadow_enabled = false
	for i in ROWS.size():
		var s: Node3D = one if i == 0 else one.duplicate()
		if i > 0:
			stage.add_child(s)
		s.rotation = Vector3(-0.05, 0, rng.randf_range(-0.05, 0.05))
		fleet.append(s)


func _step(dt: float) -> void:
	super(dt)
	var u := t - _fall
	_ruin.pose(u)
	for i in _ruin.pieces.size():
		var p: Dictionary = _ruin.pieces[i]
		if u >= float(p.land) and not _struck.has(i) and not p.stump:
			_struck[i] = true
			if i % 2 == 0:
				dust.puff(_ruin.global_position + p.rest, 1.5 + float(p.r) * 0.8, 9, SAND)
	var hurt := smoothstep(0.2, _crack, t) * (1.0 - smoothstep(_fall + 0.6, _fall + 2.2, t))
	_spark.light_energy = 14.0 * hurt * (0.55 + 0.45 * absf(sin(t * 31.0) * sin(t * 13.0)))
	for i in fleet.size():
		var r: Array = ROWS[i]
		var z: float = _at.z + 21.0 + float(r[1]) - SPEED * (t - _over)
		var high: float = _at.y + float(r[2]) + maxf(_at.z - 20.0 - z, 0.0) * 0.17 + sin(t * 0.7 + i) * 0.8
		fleet[i].visible = z < _at.z + 900.0
		fleet[i].position = Vector3(_at.x + 9.0 + float(r[0]) + sin(t * 0.4 + i * 2.0) * 1.2, high, z)
	if t > _over - 0.2 and not _struck.has("wash"):
		_struck["wash"] = true
		dust.wave(_stand(2.0, 24.0) + Vector3(0, 0.3, 0), 16.0, 40, Color(SAND, 0.35))


func _restore() -> void:
	super()
	if _watch != null:
		_watch.visible = true   # it knows whether there is still anything to show
	for n in _shown:
		if is_instance_valid(n):
			n.visible = false   # it stays down, and what is left of it stays there
	if is_instance_valid(_ruin):
		_ruin.pose(100.0)
		_ruin.reparent(main.world)
	main.atmosphere._clock_key = ""
	main.atmosphere.apply_clock(campaign.clock.t)
