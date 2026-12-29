extends "res://scripts/cutscene/eyes.gd"
## The reactor chamber. There is nothing in it but the heart, and then the far
## wall gets up.

const LINES := [
	"ENG. VARGA: Nobody said it walked.",
]
const HEART := Vector3(0, 0, -150)
## Where it lies folded, and what it lies like.
const BED := Vector3(-25, 0, -177)
const TUCK := 0.52

## The Colossus itself (finale.gd): posed here, put back where its fight begins.
var boss: Node3D
var _spots: Array = []
var _light: SpotLight3D
## [seconds, which leg]
var _steps: Array = []
var _backs: Array = []
var _aim_at := Vector3.ZERO
var _tucked: Array = []
var _spread: Array = []
var _rise := 0.0
var _roar := 0.0


func _stage() -> void:
	if boss == null:
		boss = campaign.by_id["hulk.apex.colossus"].boss
	enter = 1.1
	leave = 0.9
	score("it_walks_music", &"Music", 0.0)
	score("it_walks_sound", &"Effects", 3.0)
	fade_to(0.0, 0.0, 0.01)
	boss._visual.process_mode = Node.PROCESS_MODE_ALWAYS   # its skin moves though the world waits
	boss.global_position = _at(BED)
	boss.rotation.y = PI - 0.24
	for i in 4:
		var spread: Vector3 = boss.FEET[i]
		_tucked.append(_at(boss.global_transform * Vector3(spread.x * TUCK, 0, spread.z * TUCK)))
		_spread.append(_at(boss.global_transform * (spread * Vector3(1.0, 1.0, 1.15))))
		boss._feet[i] = _tucked[i]
	_rise = 8.8
	_steps = [[5.4, 1], [7.2, 0], [9.6, 3], [10.5, 2]]
	_roar = 12.2
	for s: Array in _steps:
		var foot: Vector3 = _spread[s[1]]
		at(float(s[0]) + 1.05, func():
			shake = 0.75
			dust.puff(foot + Vector3.UP * 0.3, 1.6, 26))
	at(4.6, func(): dust.puff(_at(BED) + Vector3(-3, 6.5, 6), 0.8, 24))
	at(_rise + 0.4, func(): dust.puff(_at(BED) + Vector3(2, 7.0, 6), 1.2, 30))
	at(_roar, func(): shake = 1.2)
	var varga := _roar + 2.6
	var v := say(varga, LINES[0])
	length = v + 1.3
	var eye := Vector3(0, 1.62, 0)
	path = [[0.0, _at(HEART + Vector3(0, 0, 45)) + eye], [4.4, _at(HEART + Vector3(-9, 0, 29)) + eye], [6.2, _at(HEART + Vector3(-16, 0, 14)) + eye], [8.8, _at(HEART + Vector3(-17, 0, 8)) + eye], [length, _at(HEART + Vector3(-16, 0, 14)) + eye]]
	var core := HEART + Vector3(0, 8, 0)
	var mass := _at(BED) + Vector3(0, 3.6, 0)
	look = [[0.0, core, 66.0], [3.0, mass + Vector3(6, 2, 0), 58.0], [5.6, func() -> Vector3: return boss._feet[1] + Vector3(0, 2.0, 0), 42.0], [7.2, func() -> Vector3: return boss._feet[0] + Vector3(2, 3.0, 0), 44.0],
		[_rise + 0.3, func() -> Vector3: return boss._body.global_position + Vector3(0, 0.5, 0), 46.0], [_roar + 0.2, func() -> Vector3: return boss._body.global_position + Vector3(0, -1.5, 0), 40.0]]
	carry = [[0.0, 0.5], [5.2, 0.5], [6.6, 0.0], [length, 0.0]]
	grade(main.atmosphere.env, "ambient_light_energy", main.atmosphere.env.ambient_light_energy * 0.25)
	grade(main.atmosphere.env, "background_energy_multiplier", 0.06)
	# less in the air than in the fight, so what isn't lit is dark
	grade(main.atmosphere.env, "fog_density", main.atmosphere.env.fog_density * 0.3)
	grade(main.atmosphere.env, "volumetric_fog_density", main.atmosphere.env.volumetric_fog_density * 0.35)
	grade(main.atmosphere.sun, "light_energy", main.atmosphere.sun.light_energy * 0.06)
	mood([[0.0, 0.0], [1.2, 1.0], [length - 0.9, 1.0], [length, 0.0]])
	# the torch on the gun, and the heart's own glow on what lies behind it
	_light = lamp(HEART, HEART + Vector3.FORWARD, Color(0.85, 0.92, 1.0), 19.0, 21.0, 80.0, true)
	_light.spot_angle_attenuation = 2.2
	_light.spot_attenuation = 0.35
	_light.light_volumetric_fog_energy = 0.8
	for s: Array in [[Vector3(-44, 16, -160), 7.0], [Vector3(2, 8, -152), 4.0]]:
		var l := lamp(s[0], _at(BED) + Vector3(0, 6, 0), Color(1.0, 0.32, 0.42), s[1], 42.0, 60.0)
		l.spot_attenuation = 0.5
		_backs.append([l, s[1]])
	# and enough back off the walls to see whose gun it is
	var spill := OmniLight3D.new()
	spill.light_color = Color(1.0, 0.72, 0.58)
	spill.light_energy = 0.5
	spill.omni_range = 1.8
	spill.position = Vector3(-0.35, 0.35, 0.1)
	cam.add_child(spill)
	beats = {"look": 3.0, "stir": 4.6, "step1": float(_steps[0][0]) + 1.05, "step2": float(_steps[1][0]) + 1.05, "rise": _rise, "step3": float(_steps[2][0]) + 1.05, "step4": float(_steps[3][0]) + 1.05, "roar": _roar, "varga": varga, "end": length}


func _at(p: Vector3) -> Vector3:
	return Vector3(p.x, arena.height_at(p.x, p.z), p.z)


func _step(dt: float) -> void:
	super(dt)
	for s: Array in _steps:
		var i: int = s[1]
		var u := clampf((t - float(s[0])) / 1.05, 0.0, 1.0)
		var f: Vector3 = (_tucked[i] as Vector3).lerp(_spread[i], smoothstep(0.25, 1.0, u))
		f.y += 5.2 * (sin(PI * pow(u, 0.8)) if u < 1.0 else 0.0)
		if u > 0.0:
			boss._feet[i] = f
		# asleep it gives off nothing; each knee lights as its leg takes the weight
		if i < boss.knees.size() and is_instance_valid(boss.knees[i]):
			boss.knees[i].visible = u > 0.3
	# a foot of lift, a breath, and then all of it
	var up: float = 2.5 + 0.5 * smoothstep(4.6, 5.4, t) + 0.6 * smoothstep(7.0, 8.2, t) + 6.6 * smoothstep(_rise, _roar - 0.5, t)
	boss._t += dt
	boss._body_y = up
	boss._animate(dt)
	boss._light.light_energy *= smoothstep(4.6, 9.0, t)
	boss._body.position.y = up + 0.1 * sin(t * 1.1)
	var rear := smoothstep(_roar - 0.5, _roar + 0.3, t) * smoothstep(_roar + 2.6, _roar + 1.6, t)
	boss._body.rotation.x = 0.10 * smoothstep(_rise, _roar, t) * (1.0 - rear) + 0.30 * rear + 0.02 * sin(t * 37.0) * rear
	var gun := cam.global_transform
	# nothing behind the heart until something there moves; then the torch
	# finds it and stays on it
	for b: Array in _backs:
		(b[0] as Light3D).light_energy = float(b[1]) * smoothstep(4.4, 9.0, t)
	var ahead := gun.origin - gun.basis.z * 30.0
	var on_it := smoothstep(5.8, 8.2, t) * (1.0 - smoothstep(length - 1.0, length - 0.2, t))
	var head: Vector3 = boss._body.global_position + Vector3(0, 0.4, 0)
	var want := ahead.lerp(head, on_it)
	_aim_at = want if _aim_at == Vector3.ZERO else _aim_at.lerp(want, 1.0 - exp(-dt * 5.0))
	_light.look_at_from_position(gun * Vector3(0.22, -0.2, -0.3), _aim_at, Vector3.UP)


func _restore() -> void:
	super()
	if is_instance_valid(boss):
		boss._visual.process_mode = Node.PROCESS_MODE_INHERIT
		for k in boss.knees:
			if is_instance_valid(k):
				k.visible = true
		boss.reset_fight()
