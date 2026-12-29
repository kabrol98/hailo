extends "res://scripts/cutscene/eyes.gd"
## Meridian, from the last roof ships still land on. Sixty were promised.
## Two came.

const LINES := [
	"LT. ABARA: You're the relief? There were supposed to be sixty of you.",
	"OKAFOR: You got the good two.",
]
const Roof = preload("res://scripts/cutscene/roof.gd")
const Dropship = preload("res://scripts/cutscene/dropship.gd")
const Civilian = preload("res://scripts/cutscene/civilian.gd")
const Gunfire = preload("res://scripts/cutscene/gunfire.gd")

const AT := Vector3(0, 36, 150)
const BLUE := Color(0.42, 0.55, 0.85)
const HOVER := 1.05

var roof: Node3D
var real: Node3D
var ship: Node3D
var fight: Node3D
var _up := 0.0


func _stage() -> void:
	enter = 0.0
	main.atmosphere.apply_time_of_day("night")
	var env: Environment = main.atmosphere.env
	grade(env, "ambient_light_energy", env.ambient_light_energy * 0.9)
	grade(main.atmosphere.sun, "light_energy", main.atmosphere.sun.light_energy * 0.6)
	mood([[0.0, 1.0]])
	real = main.arena.get("evac_roof")   # the zone's own roof stands aside for the stage's
	if real != null:
		real.visible = false
	roof = Roof.build(stage, AT, main.arena.ROOF_GAPS if real != null else [])
	ship = Dropship.build(stage, false, true)
	ship.ramp(HOVER)
	ship.position = AT + Vector3(8.0, HOVER, 0)
	ship.rotation.y = -PI / 2
	fight = Gunfire.build(stage)
	fight.gun(Vector3(-60, 14, 20), 0.25, 0.0, 1.7, 1.3)
	fight.gun(Vector3(70, 14, -40), -0.35, 0.8, 1.2, 1.9)
	fight.gun(Vector3(-150, 10, -80), 0.6, 0.4, 2.2, 1.6)
	fight.gun(Vector3(20, 10, -150), -0.1, 1.6, 1.5, 1.2)
	fight.gun(Vector3(-190, 14, 120), 1.0, 2.4, 1.4, 2.2)

	city_burns(fight)
	for l: SpotLight3D in roof.floods.slice(0, 2):
		l.light_color = Color(1.0, 0.80, 0.56)
	score("last_flights_music", &"Music", 0.0)
	score("last_flights_sound", &"Effects", 3.0)
	fade_to(1.0, 0.0, 0.02)
	fade_to(0.0, 0.3, 2.0)
	var ask := 10.6
	var a := say(ask, LINES[0])
	var reply := a + 0.95
	var o := say(reply, LINES[1])
	_up = o + 3.4
	length = _up + 7.4
	fade_to(1.0, length - 1.2, length - 0.1)
	for f: Array in [[Vector3(90, 34, -120), 1.5, 60.0], [Vector3(40, 34, -190), 4.0, 50.0], [Vector3(150, 30, 160), a - 1.4, 60.0], [Vector3(-190, 34, 90), reply + 0.9, 60.0], [Vector3(80, 34, -110), _up + 5.6, 60.0]]:
		fight.flash(f[0], f[1], f[2])
	fight.pod(Vector3(20, 230, -260), Vector3(110, 30, -200), 0.9, 3.0)
	fight.pod(Vector3(60, 210, -330), Vector3(20, 6, -230), 6.1, 2.8)
	fight.pod(Vector3(-20, 220, -300), Vector3(-90, 6, -170), _up + 3.6, 2.6)
	at(a + 0.25, func(): shake = 0.35)

	_queue()
	var me := func() -> Vector3: return cam.global_position
	var line := AT + Vector3(-5.6, 1.0, 3.0)
	var ab := person("Abara", BLUE)
	var post := AT + Vector3(-4.3, 0, 5.4)
	var near := AT + Vector3(-7.4, 0, 6.35)
	ab.way = [[0.0, post, line], [ask - 2.5, post, line], [ask - 2.1, post, near], [ask - 0.1, near, AT + Vector3(-10.2, 0, 7.4)], [o + 1.9, near, AT + Vector3(-10.2, 0, 7.4)], [o + 2.6, near, AT + Vector3(-4.0, 0, 2.0)]]
	ab.cue(0.0, "Wave", 0.0)
	ab.cue(ask - 2.6, "Walk", 0.0, 0.35)
	ab.cue(ask - 0.3, "Idle", 0.5, 0.4)
	ab.cue(o + 2.0, "Wave", 0.0, 0.4)
	var ok := person()
	var his := AT + Vector3(-10.6, 0, 5.75)
	var ok_from := AT + Vector3(-13.6, 0, -3.4)
	var ok_walk := his.distance_to(ok_from) / 1.35
	ok.way = [[0.0, ok_from, his], [0.6, ok_from, his], [0.6 + ok_walk, his, line], [ask - 1.0, his, near], [_up + 1.0, his, near]]
	ok.cue(0.0, "Walk", 0.0)
	ok.cue(0.5 + ok_walk, "Idle", 1.0, 0.4)
	var her := func() -> Vector3: return ab.bone("Head")
	var him := func() -> Vector3: return ok.bone("Head")
	var ship_at := func() -> Vector3: return ship.global_position + Vector3.UP * 1.5
	ab.gaze = [[0.0, line, 0.5], [ask - 2.0, me, 1.0], [ask + 1.6, him, 1.0], [a - 0.9, me, 0.9], [reply + 0.2, him, 1.0], [o + 1.7, line, 0.7], [_up + 0.5, ship_at, 1.0]]
	ok.gaze = [[0.0, line, 0.6], [ask - 1.0, her, 1.0], [reply + 0.7, me, 1.0], [reply + 1.4, her, 1.0], [_up, ship_at, 1.0]]

	var eye := Vector3(0, 1.62, 0)
	var stop := AT + Vector3(-10.4, 0, 7.7) + eye
	path = [[0.0, AT + Vector3(-13.6, 0, -6.4) + eye], [1.4, AT + Vector3(-13.2, 0, -5.4) + eye], [5.6, AT + Vector3(-9.1, 0, 1.9) + eye], [8.8, stop], [_up, stop], [_up + 3.0, stop + Vector3(-0.3, 0, 0.35)], [length, stop + Vector3(-0.3, 0, 0.35)]]
	look = [[0.0, AT + Vector3(40, 14, -120), 64.0], [1.9, AT + Vector3(60, 8, -90), 64.0], [3.4, AT + Vector3(0.5, 1.6, 1.6), 62.0], [5.0, func() -> Vector3: return _girl.bone("Head") + Vector3(0.1, 0.1, 0), 50.0], [7.4, func() -> Vector3: return _girl.bone("Head") + Vector3(0.1, 0.1, 0), 48.0], [ask - 1.6, her, 50.0],
		[ask + 1.2, func() -> Vector3: return (her.call() as Vector3) + Vector3(0, -0.08, 0), 44.0], [reply + 0.15, him, 48.0], [o + 0.45, her, 46.0], [_up + 0.2, ship_at, 58.0], [_up + 4.8, AT + Vector3(50, 6, -100), 62.0]]
	carry = [[0.0, 1.0]]
	quick = 1.05
	beats = {"ask": ask, "asked": a, "reply": reply, "replied": o, "up": _up, "end": length}


var _girl: Node3D


## What it looks like from up here, all the way round (hulk_falls too).
static func city_burns(g: Node3D, clear := Vector3.INF) -> void:
	for b: Array in [[70, -190, 80.0], [-40, -260, 95.0], [190, -60, 85.0], [250, 90, 100.0], [180, 240, 80.0], [-170, -90, 85.0], [-230, 130, 100.0], [-120, 330, 80.0], [150, -230, 110.0]]:
		if clear != Vector3.INF and absf(b[1] - clear.z) < 130.0 and b[0] < 0.0:
			continue
		g.blaze(Vector3(b[0], 26, b[1]), b[2])


## Families, and the way they go: along the barriers, up the ramp and in.
func _queue() -> void:
	var foot := AT + Vector3(-2.2, 0.0, 0.0)
	var top := AT + Vector3(1.2, HOVER - 0.32, 0.0)
	var deep := AT + Vector3(6.2, HOVER - 0.32, 0.0)
	var turn := AT + Vector3(-5.5, 0, 0.6)
	# who, where they stand, clip, when they set off
	for p: Array in [["coat", Vector3(-3.0, 0, 0.15), "nervous", 0.2], ["cardigan", Vector3(-3.6, 0, -0.35), "bag", 0.9], ["boy", Vector3(-3.95, 0, 0.35), "stand", 1.3],
			["elder", Vector3(-5.4, 0, 1.2), "stand", 3.6], ["sweater", Vector3(-5.75, 0, 2.1), "bag", 4.4], ["jacket", Vector3(-6.0, 0, 3.4), "nervous", 14.6], ["girl", Vector3(-6.45, 0, 3.75), "stand", 14.75],
			["hoodie", Vector3(-5.6, 0, 4.6), "look", 15.4], ["blazer", Vector3(-6.2, 0, 5.2), "bag", 16.2]]:
		var c := Civilian.build(stage, p[0])
		people.append(c)
		var at: Vector3 = AT + (p[1] as Vector3)
		var go: float = p[3]
		var pace: float = c.pace("walk") * 1.05
		var side := Vector3(0, 0, rng.randf_range(-0.7, 0.7))
		var facing_to := AT + Vector3(-2.0, 0, 0.0)
		c.cue(0.0, p[2], rng.randf_range(0.0, 5.0))
		c.cue(go, "walk", rng.randf(), 0.35, 1.05)
		var way := [[0.0, at, facing_to], [go, at, facing_to]]
		var when := go
		var last := at
		var stops := [foot + side, top + side, deep + side]
		if at.z > 1.0:
			stops.push_front(turn + side * 0.4)
		for s: Vector3 in stops:
			when += last.distance_to(s) / pace
			way.append([when, s, s + Vector3(2, 0, 0)])
			last = s
		c.way = way
		if p[0] == "girl":
			_girl = c
			var turned := AT + Vector3(-9.3, 0, 2.6)   # to see who is coming
			c.way = [way[0], [4.3, at, facing_to], [5.2, at, turned], [8.4, at, AT + Vector3(-10.2, 0, 7.0)], [10.2, at, AT + Vector3(-10.2, 0, 7.0)], [11.4, at, facing_to]] + way.slice(1)
			c.gaze = [[0.0, func() -> Vector3: return cam.global_position, 0.0], [4.4, func() -> Vector3: return cam.global_position, 1.0], [11.0, func() -> Vector3: return cam.global_position, 0.4], [14.9, func() -> Vector3: return cam.global_position, 0.0]]


func _step(dt: float) -> void:
	super(dt)
	fight.act(t)
	var u := maxf(t - _up, 0.0)
	var lift := u * u * 0.9
	ship.position = AT + Vector3(8.0 + 1.3 * maxf(u - 1.5, 0.0) ** 2, HOVER + minf(lift, 26.0 + u) + 0.05 * sin(t * 1.3), -0.5 * maxf(u - 1.2, 0.0) ** 2)
	ship.rotation = Vector3(-0.10 * smoothstep(1.0, 3.0, u), -PI / 2 + 0.55 * smoothstep(1.0, 5.0, u), 0.02 * sin(t * 0.9) - 0.16 * smoothstep(1.2, 3.5, u))
	for c in people:   # whoever is aboard goes with it
		if c is Civilian and u > 0.05:
			c.visible = false
	if u > 0.0 and u < 3.0:
		shake = maxf(shake, 0.3 * (1.0 - u / 3.0))


func _restore() -> void:
	super()
	if is_instance_valid(real):
		real.visible = true
	main.atmosphere._clock_key = ""
	main.atmosphere.apply_clock(campaign.clock.t)
