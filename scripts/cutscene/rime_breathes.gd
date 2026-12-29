extends "res://scripts/cutscene/eyes.gd"
## The frozen lake. A hill of ice beside the trapped ship, and nobody else out
## there. Then the hill breathes out.

const LINES := [
	"OKAFOR: Tell me that's just a hill.",
]
const SNOW := Color(0.72, 0.8, 0.9, 0.7)

## The boss and the hill it sleeps in (campaign/apex.gd).
var boss: Node3D
var hill: Node3D
var _ok: Node3D
var _c := Vector3.ZERO
var _front := Vector3.FORWARD
var _side := Vector3.RIGHT
var _breaths: Array = []
var _burst := 0.0
var _up := 0.0
var _slam := 0.0
var _yaw := 0.0
var _key: SpotLight3D


func _stage() -> void:
	leave = 0.8
	score("rime_breathes_music", &"Music", 0.0)
	score("rime_breathes_sound", &"Effects", 3.0)
	fade_to(0.0, 0.0, 0.01)
	_c = Vector3(boss.home.x, ground(boss.home.x, boss.home.z), boss.home.z)
	_front = player.global_position - _c
	_front.y = 0.0
	_front = _front.normalized()
	_side = _front.cross(Vector3.UP)
	_yaw = atan2(-_front.x, -_front.z)
	boss.global_position = _c
	boss.rotation = Vector3(0, _yaw, 0)
	boss._visual.process_mode = Node.PROCESS_MODE_ALWAYS
	hill.process_mode = Node.PROCESS_MODE_ALWAYS
	hill.rotation.y = _yaw
	_breaths = [2.7, 7.6]
	var ask := 4.9
	var asked := say(ask, LINES[0])
	_burst = maxf(asked + 3.0, 10.2)
	_up = _burst + 1.5
	_slam = _up + 1.5
	length = _slam + 2.3
	beats = {"breath": _breaths[0], "ask": ask, "asked": asked, "breath2": _breaths[1], "crack": _burst - 1.1, "burst": _burst, "up": _up, "slam": _slam, "end": length}
	for b: float in _breaths:
		at(b, func():
			dust.breath(_c + _front * 6.6 + Vector3.UP * 0.8, _front + Vector3.UP * 0.16, 1.7, 90, 1.7, 5.0)
			dust.puff(_c + Vector3.UP * 4.3, 1.1, 12, Color(SNOW, 0.35)))
	at(_burst - 1.1, func(): shake = 0.35)
	at(_burst, func():
		hill.burst(_front)
		boss.show()
		shake = 1.35
		dust.wave(_c + Vector3.UP * 0.4, 13.0, 60, SNOW)
		for i in 5:
			dust.puff(_c + Vector3(cos(i * 1.256) * 3.0, 1.0 + 0.6 * (i % 3), sin(i * 1.256) * 3.0), 2.3, 22, SNOW))
	at(_slam + 0.5, func():
		shake = 1.5
		dust.wave(_c + _front * 3.0 + Vector3.UP * 0.3, 12.0, 60, SNOW))
	facing = _c + Vector3.UP * 1.6
	# cloud comes over; what light there is lies low across the ice
	var env: Environment = main.atmosphere.env
	grade(main.atmosphere.sun, "light_energy", main.atmosphere.sun.light_energy * 0.22)
	grade(env, "background_energy_multiplier", env.background_energy_multiplier * 0.34)
	grade(env, "ambient_light_energy", env.ambient_light_energy * 0.42)
	grade(env, "fog_density", maxf(env.fog_density * 3.0, 0.011))
	grade(env, "fog_light_color", Color(0.20, 0.27, 0.34))
	grade(env, "fog_sky_affect", 0.85)
	mood([[0.0, 0.0], [2.2, 1.0], [length - 0.9, 1.0], [length, 0.0]])
	var eye := Vector3(0, 1.62, 0)
	var near := _place(15.2, -1.2) + eye
	path = [[0.0, player.camera.global_position], [4.2, near], [8.8, _place(14.4, -1.0) + eye], [_burst - 0.2, _place(14.6, -1.0) + eye], [_burst + 0.9, _place(14.2, -1.6) + eye - Vector3.UP * 0.55], [_slam, _place(12.4, -1.8) + eye - Vector3.UP * 0.35], [_slam + 0.9, _place(13.4, -1.8) + eye], [length, _place(14.0, -1.8) + eye]]
	var top := func() -> Vector3: return _c + Vector3.UP * 2.0
	var face := func() -> Vector3: return boss.global_position + Vector3.UP * 3.2
	_ok = person()
	look = [[0.0, _c + Vector3.UP * 2.6 + _side * -1.0, 62.0], [2.3, top, 52.0], [5.2, func() -> Vector3: return _ok.bone("Head") + _front * -1.8, 56.0], [6.7, _c + Vector3.UP * 1.5 + _front * 3.0, 44.0], [_burst + 0.1, face, 56.0], [_up - 0.2, face, 37.0], [_slam + 0.2, face, 50.0]]
	_ok.way = [[0.0, _place(19.0, 1.9), _c], [4.2, _place(13.4, 1.7), _c], [_burst + 0.2, _place(13.4, 1.7), _c], [_burst + 1.5, _place(16.6, 3.4), _c], [length, _place(17.6, 3.8), _c]]
	_ok.cue(0.0, "Creep", 0.0)
	_ok.cue(4.2, "Idle", 0.0, 0.5)
	_ok.cue(_burst + 0.25, "Backpedal", 0.0, 0.15)
	_ok.gaze = [[0.0, _c + Vector3.UP * 2.0, 0.8], [ask + 0.3, func() -> Vector3: return cam.global_position, 0.9], [asked + 0.2, _c + Vector3.UP * 2.0, 1.0]]
	carry = [[0.0, 0.0], [2.0, 1.0], [_burst + 0.2, 1.0], [_burst + 1.0, 0.45], [_slam + 0.4, 0.0]]
	quick = 1.5
	# what light the lake gives back, on the side we see
	_key = lamp(_c + _front * 11.0 + _side * 9.0 + Vector3.UP * 7.0, _c + Vector3.UP * 2.0, Color(0.62, 0.8, 1.0), 2.4, 32.0, 26.0)


## On the ice, `d` metres from the hill toward the player and `s` to the right.
func _place(d: float, s: float) -> Vector3:
	var p := _c + _front * d - _side * s
	return Vector3(p.x, ground(p.x, p.z), p.z)


func _step(dt: float) -> void:
	super(dt)
	if not hill.broken:
		var swell := 0.02
		var heat := 0.0
		for b: float in _breaths:
			# in slowly, held, and out
			var in_ := smoothstep(b - 2.2, b - 0.2, t) * (1.0 - smoothstep(b, b + 1.9, t))
			swell += 0.30 * in_
			heat += 0.75 * in_
		var last := smoothstep(_burst - 1.4, _burst, t)
		swell += 0.42 * last + 0.03 * sin(t * 60.0) * last
		heat += 3.0 * last * last
		hill.breathe(swell, heat)
	# up out of the ice, bent over, then all the way
	var out := smoothstep(_burst - 0.05, _up, t)
	boss.global_position = _c + Vector3.UP * lerpf(-1.7, 0.0, out)
	boss.rotation.x = -0.5 * (1.0 - smoothstep(_burst + 0.3, _up + 0.35, t))
	var art = boss._art
	if art != null and hill.broken:
		if t < _slam:
			art._switch("Idle", 0.2)
		else:
			art._timed("Slam", t - _slam)
		art.eyes.emission_energy_multiplier = 3.2 + 3.0 * (1.0 - smoothstep(_burst, _up, t))


func _restore() -> void:
	super()
	hill.burst()
	hill.process_mode = Node.PROCESS_MODE_INHERIT
	boss.show()
	boss.global_position = _c
	boss.rotation = Vector3(0, _yaw, 0)
	boss._visual.process_mode = Node.PROCESS_MODE_INHERIT
	if boss._art != null:
		boss._art._switch("Idle", 0.3)
