extends "res://scripts/cutscene/eyes.gd"
## The heart is open and the keys want to go in. Command says what they are
## for. Nobody in the room answers; you do.

const LINES := [
	"COMMAND: Put them in. That's all. It stops fighting us, and nobody goes hungry again.",
	"CPT. HALE: And who's holding the leash, Director?",
	"COMMAND: Someone who's thought about it longer than you have.",
]
const HEART := Vector3(0, 0, -150)
const Keys = preload("res://scripts/cutscene/keys.gd")
const Dropship = preload("res://scripts/cutscene/dropship.gd")

var keys: Node3D
## The Colossus, down (finale.gd): out of the picture when it lies in the way.
var boss: Node3D
var core := Vector3.ZERO
var _show := 0.0
var _throw := 0.0
var _burn := 0.0
var _blaze: Array = []
var _hot: OmniLight3D


func _stage() -> void:
	for n in get_tree().get_nodes_in_group("reactor_core"):
		if n.global_position.distance_to(HEART) < 30.0:
			core = n.global_position
	enter = 0.0
	leave = 0.9
	score("the_choice_music", &"Music", 0.0)
	score("the_choice_sound", &"Effects", 3.0)
	fade_to(1.0, 0.0, 0.02)
	fade_to(0.0, 0.2, 1.4)
	_show = 4.0
	var renn := 6.6
	var a := say(renn, LINES[0])
	var hale := a + 1.3
	var b := say(hale, LINES[1])
	var c := say(b + 0.8, LINES[2])
	_throw = c + 4.2
	_burn = _throw + 1.05
	length = _burn + 6.4
	grade(main.atmosphere.env, "ambient_light_energy", main.atmosphere.env.ambient_light_energy * 0.3)
	grade(main.atmosphere.env, "background_energy_multiplier", 0.06)
	# less in the air than in the fight, so what isn't lit is dark
	grade(main.atmosphere.env, "fog_density", main.atmosphere.env.fog_density * 0.3)
	grade(main.atmosphere.env, "volumetric_fog_density", main.atmosphere.env.volumetric_fog_density * 0.35)
	grade(main.atmosphere.sun, "light_energy", main.atmosphere.sun.light_energy * 0.06)
	mood([[0.0, 1.0], [length - 0.9, 1.0], [length, 0.0]])
	if boss != null and boss.global_position.distance_to(_at(HEART + Vector3(-2.0, 0, 15))) < 14.0:
		boss.hide()
		finished.connect(boss.show)
	keys = Keys.bundle(cam)
	keys.position = Vector3(0, -1.2, -0.5)
	var spill := OmniLight3D.new()
	spill.light_color = Color(1.0, 0.66, 0.5)
	spill.light_energy = 0.55
	spill.omni_range = 1.6
	spill.position = Vector3(0.25, 0.3, 0.0)
	cam.add_child(spill)
	var eye := Vector3(0, 1.62, 0)
	var far := _at(HEART + Vector3(-1.0, 0, 21)) + eye
	var near := _at(HEART + Vector3(-1.4, 0, 14.0)) + eye
	path = [[0.0, far], [5.2, near], [_throw - 0.4, near], [_throw + 0.35, near + Vector3(0, 0.02, -0.5)], [_burn + 0.6, near + Vector3(0, 0, 0.5)], [length, near + Vector3(0.1, 0, 1.0)]]
	var ok := person()
	var his := _at(HEART + Vector3(-4.0, 0, 12.2))
	ok.way = [[0.0, _at(HEART + Vector3(-3.6, 0, 18.4)), _at(HEART)], [5.0, his, _at(HEART + Vector3(0.6, 0, 0))], [hale, his, _at(HEART + Vector3(0.6, 0, 0))], [hale + 1.0, his, _at(HEART + Vector3(5, 0, 11))]]
	ok.cue(0.0, "Walk", 0.0)
	ok.cue(4.8, "Idle", 0.0, 0.5)
	var me := func() -> Vector3: return cam.global_position
	ok.gaze = [[0.0, core, 1.0], [_show + 2.0, func() -> Vector3: return keys.global_position, 0.9], [hale + 0.6, me, 1.0], [_throw - 0.2, core, 1.0], [_burn + 3.2, me, 1.0]]
	var his_head := func() -> Vector3: return ok.bone("Head")
	var middle := core + Vector3(0, -1.6, 0)
	look = [[0.0, core, 62.0], [_show + 0.2, near.lerp(middle, 0.4) + Vector3(0, -1.7, 0), 58.0], [renn + 2.6, middle, 60.0], [hale + 0.3, func() -> Vector3: return (his_head.call() as Vector3) + Vector3(1.25, -0.1, 0), 52.0],
		[b + 0.6, near.lerp(middle, 0.4) + Vector3(0, -1.5, 0), 56.0], [c + 1.2, func() -> Vector3: return (his_head.call() as Vector3) + Vector3(1.2, -0.1, 0), 50.0], [c + 2.9, middle, 58.0], [_burn + 3.4, func() -> Vector3: return (his_head.call() as Vector3) + Vector3(0.5, 0, 0), 56.0]]
	carry = [[0.0, 2.0], [_burn + 1.0, 2.0], [_burn + 2.2, 0.6], [length, 0.0]]
	quick = 1.1
	_hot = OmniLight3D.new()
	_hot.position = core + Vector3(0, -1.5, 4.5)
	_hot.light_color = Color(1.0, 0.5, 0.2)
	_hot.omni_range = 34.0
	_hot.light_energy = 0.0
	stage.add_child(_hot)
	# the sergeant in the light of the heart, and a little of the torch's
	var face := his + Vector3(0, 1.4, 0)
	for l: Array in [[Vector3(3.6, 0.2, -0.6), Color(1.0, 0.42, 0.18), 9.0], [Vector3(1.6, 1.4, 3.4), Color(1.0, 0.70, 0.52), 3.5], [Vector3(-2.6, 1.6, -1.8), Color(1.0, 0.30, 0.14), 6.0]]:
		var on := lamp(face + (l[0] as Vector3), face, l[1], l[2], 24.0, 8.0)
		on.spot_attenuation = 0.5
		on.spot_angle_attenuation = 1.6
	for i in 5:
		_blaze.append(Dropship.glow(stage, core + Vector3(-2.2 + 1.1 * i, -1.6 + 0.9 * sin(i * 2.3), 3.6), Color(1.0, 0.42, 0.12), 0.0, 7.0))
	at(_burn, func():
		shake = 0.7
		dust.fire(core + Vector3(0, -1.8, 4.0), 1.5, 40, 1.4, 4.5, true))
	beats = {"show": _show, "renn": renn, "renned": a, "hale": hale, "haled": b, "end2": c, "throw": _throw, "burn": _burn, "end": length}


func _at(p: Vector3) -> Vector3:
	return Vector3(p.x, arena.height_at(p.x, p.z), p.z)


func _step(dt: float) -> void:
	super(dt)
	var up := smoothstep(_show, _show + 1.3, t)
	var pull := smoothstep(_show + 1.0, _throw, t)
	var beat := keys_beat(pull)
	# they lean at it harder the longer it goes on; the hands have to hold them
	var strain := Vector3(0.003 * sin(t * 31.0), 0.002 * sin(t * 43.0), 0) * pull
	var held := Vector3(0.0, -0.20 - 0.6 * (1.0 - up) + 0.012 * sin(t * 1.3), -0.62 - 0.05 * pull - 0.03 * beat * pull) + strain
	var fling := smoothstep(_throw - 0.35, _throw, t) * -0.10 + smoothstep(_throw, _throw + 0.22, t) * 0.26
	var gone := smoothstep(_throw + 0.35, _throw + 1.0, t)
	if t < _throw + 0.16:
		keys.position = held + Vector3(0, 0.35 * maxf(fling, 0.0) + 0.3 * minf(fling, 0.0), -fling)
		keys.rotation = Vector3(-0.35 - 0.55 * pull, 0.05 * sin(t * 0.9), 0.03 * sin(t * 1.1))
	else:
		if keys.get_parent() == cam:
			keys.reparent(stage)
			keys.set_meta("from", keys.global_position)
		var u := clampf((t - _throw - 0.16) / (_burn - _throw - 0.16), 0.0, 1.0)
		var into := core + Vector3(0, -1.8, 3.6)
		keys.global_position = (keys.get_meta("from") as Vector3).lerp(into, u) + Vector3.UP * 1.3 * sin(PI * u)
		keys.rotation += Vector3(5.0, 1.4, 2.0) * dt * (1.0 if u < 1.0 else 0.0)
		keys.scale = Vector3.ONE * (1.0 - 0.9 * smoothstep(_burn + 0.2, _burn + 2.4, t))
	var show := {}
	if up > 0.0 and gone < 1.0:
		var drop := Vector3(0, -0.5 * gone, 0.1 * gone)
		for side: String in ["l", "r"]:
			var s := -1.0 if side == "l" else 1.0
			var where := held + Vector3(s * 0.105, -0.10 + 0.35 * maxf(fling, 0.0), 0.06 - fling) + drop
			show[side] = hand(where, Vector3(-s * 0.35, 0.18 + fling, -1.0), Vector3(s * 0.12, -1.0, -0.15))
	hands(show)
	var fire := smoothstep(_burn, _burn + 0.25, t) * (0.75 + 0.25 * sin(t * 13.0) * sin(t * 7.3))
	var flare := exp(-maxf(t - _burn, 0.0) * 1.6) * (1.0 if t > _burn else 0.0)
	_hot.light_energy = 5.0 * fire + 14.0 * flare
	for i in _blaze.size():
		var c := Color(1.0, 0.42, 0.12)
		if flare > 0.02:   # each key's own colour as it goes
			c = c.lerp(Keys.TINTS[i % 4], flare)
		(_blaze[i].material_override as StandardMaterial3D).albedo_color = c * (0.5 * fire * smoothstep(0.0, 1.0 + 0.4 * i, t - _burn) + 1.5 * flare)


func keys_beat(pull: float) -> float:
	return keys.stir(t, 0.35 + 0.75 * pull if t < _burn else 1.6 * exp(-(t - _burn) * 1.4), lerpf(1.35, 0.8, pull))
