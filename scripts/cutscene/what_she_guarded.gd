extends "res://scripts/cutscene/eyes.gd"
## The Brood Mother is dead. The player kneels at the crate she slept with a
## hand on, and wipes the mud off Command's mark. Okafor is on the radio.

const LINES := [
	"OKAFOR: That's ours. Why would she want something of ours?",
	"COMMAND: Good work, Hold. Take the key from the body. Leave the crate.",
	"OKAFOR: Director, what's in the crate?",
	"COMMAND: Fertiliser, Sergeant. Leave the crate.",
]
## The hand's three passes across the lid, in seconds from kneeling, and which way.
const WIPES := [[1.55, 1.95, 1.0], [2.15, 2.5, -1.0], [2.72, 3.15, 1.0]]

var crate: Node3D
var boss: Node3D

var _mud: ShaderMaterial
var _kneels := 0.0
var _shoots: Node3D
var _last_word := 0.0
var _her := Transform3D.IDENTITY


## The crate's own axes: x along it, z out of the split side, on the ground.
func spot(x: float, z: float, h := 0.0) -> Vector3:
	var b := crate.global_basis
	var p := crate.global_position + b.x.normalized() * x + b.z.normalized() * z
	return Vector3(p.x, ground(p.x, p.z) + h, p.z)


func _stage() -> void:
	enter = 0.0
	_lay_her()
	_mark()
	var lid := spot(0.0, 0.26 - crate.SIZE.z * 0.5, 0.8)
	_kneels = 3.0
	var e := say(_kneels + 4.1, LINES[0])
	var renn := e + 0.7
	var r := say(renn, LINES[1])
	var ask := r + 0.5
	var a := say(ask, LINES[2])
	_last_word = a + 0.9
	var z := say(_last_word, LINES[3])
	var her := func() -> Vector3: return boss.global_position + Vector3.UP * 1.2 if is_instance_valid(boss) else spot(0.0, -8.0, 1.0)
	path = [[0.0, spot(3.7, 3.4, 1.62)], [2.4, spot(0.9, 1.9, 1.6)], [_kneels + 1.1, spot(0.12, 0.62, 1.34)], [_kneels + 1.6, spot(-0.02, 0.16, 1.22)], [_kneels + 3.2, spot(-0.02, 0.16, 1.22)],
		[e - 0.6, spot(0.2, 0.85, 1.36)], [r, spot(0.3, 1.0, 1.38)], [_last_word, spot(0.6, 1.4, 1.34)], [z + 1.2, spot(0.75, 1.45, 1.16)], [z + 3.0, spot(0.72, 1.4, 1.12)]]
	look = [[0.0, her, 62.0], [1.3, lid, 60.0], [_kneels + 1.2, lid, 56.0], [_kneels + 5.0, her, 58.0], [renn + 1.6, lid, 54.0], [r - 0.2, her, 56.0], [a - 0.2, lid, 52.0],
		[_last_word + 0.8, spot(0.05, crate.SIZE.z * 0.5 + 0.1, 0.55), 44.0], [z + 3.0, spot(0.05, crate.SIZE.z * 0.5 + 0.1, 0.55), 40.0]]
	carry = [[0.0, 1.0], [_kneels - 0.4, 1.0], [_kneels + 0.8, 2.0]]
	quick = 0.9
	score("what_she_guarded_music", &"Music", 0.0)
	score("what_she_guarded_sound", &"Effects", 2.0)
	fade_to(1.0, 0.0, 0.02)
	fade_to(0.0, 0.25, 1.3)
	fade_to(1.0, z + 2.2, z + 3.1)
	length = z + 3.3
	lands = spot(1.2, 2.6)
	facing = her.call()
	_light(lid - Vector3.UP * 0.8)
	beats = {"steps": 3.0, "kneels": _kneels, "wipe": _kneels + 1.55, "renn": renn, "ask": ask, "word": _last_word, "end": length}


## She falls where the fight ended. Lay her behind the crate.
func _lay_her() -> void:
	if boss == null or not is_instance_valid(boss):
		return
	var p := spot(-1.5, -8.6)
	boss.global_position = p
	boss.rotation.y = crate.global_rotation.y + 2.2
	for s in boss.sacs:
		if is_instance_valid(s):
			s.visible = false
	if boss._art:   # the world has stopped, maybe halfway through her fall
		var anim: AnimationPlayer = boss._art.player
		anim.play("Death")
		anim.seek(anim.current_animation_length, true)


## Command's mark on the lid, under mud.
func _mark() -> void:
	var at := Vector3(0.02, float(crate.SIZE.y) + 0.003, -crate.SIZE.z * 0.5 + 0.26)
	var m := MeshInstance3D.new()
	m.name = "Mark"
	var q := PlaneMesh.new()
	q.size = Vector2(0.62, 0.42)
	m.mesh = q
	m.position = at
	_mud = ShaderMaterial.new()
	_mud.shader = load("res://scripts/cutscene/mark.gdshader")
	m.material_override = _mud
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if crate.has_node("Mark"):
		crate.get_node("Mark").free()
	crate.add_child(m)
	_shoots = crate.get_node_or_null("Shoots")


func _light(at: Vector3) -> void:
	var env: Environment = main.atmosphere.env
	var sun: DirectionalLight3D = main.atmosphere.sun
	grade(sun, "light_energy", sun.light_energy * 0.62)
	grade(env, "adjustment_contrast", env.adjustment_contrast * 1.12)
	grade(env, "fog_density", env.fog_density * 0.6)
	grade(env, "adjustment_saturation", env.adjustment_saturation * 0.86)
	grade(env, "volumetric_fog_density", env.volumetric_fog_density * 0.8)
	env.adjustment_enabled = true
	mood([[0.0, 1.0]])
	lamp(spot(4.0, 3.5, 4.5), at + Vector3.UP * 0.9, Color(0.9, 0.95, 1.0), 5.0, 26.0, 16.0)
	lamp(spot(-3.0, -5.0, 5.0), at + Vector3.UP * 1.2, Color(1.0, 0.86, 0.62), 9.0, 26.0, 16.0, true)
	dust.mist(spot(0.0, -4.0, 0.2), 12.0, 50)


func _step(dt: float) -> void:
	super(dt)
	var u := t - _kneels
	for i in 3:
		var w: Array = WIPES[i]
		_mud.set_shader_parameter("wipe%d" % i, clampf((u - float(w[0])) / (float(w[1]) - float(w[0])), 0.0, 1.0))
	if _shoots != null:
		# they turn, slowly, to whoever is nearest
		var k := smoothstep(_last_word + 1.6, _last_word + 4.6, t)
		_shoots.basis = Basis.from_scale(Vector3.ONE) * Basis(Vector3(1.0, 0.0, 0.0), 0.16 * k) * Basis(Vector3.FORWARD, -0.1 * k)


## Their own glove, across the lid and back and across.
func _aim(dt: float) -> void:
	super(dt)
	var u := t - _kneels
	var on := smoothstep(0.75, 1.45, u) * (1.0 - smoothstep(3.3, 3.95, u))
	if on <= 0.0:
		hands({})
		return
	var x := -0.24
	var lift := 0.0
	for w: Array in WIPES:
		var k := clampf((u - float(w[0])) / (float(w[1]) - float(w[0])), 0.0, 1.0)
		x += 0.48 * float(w[2]) * smoothstep(0.0, 1.0, k)
	for i in 2:   # up off it at each turn
		var turn := (float(WIPES[i][1]) + float(WIPES[i + 1][0])) * 0.5
		lift = maxf(lift, 0.025 * (1.0 - clampf(absf(u - turn) / 0.13, 0.0, 1.0)))
	var b := crate.global_basis.orthonormalized()
	var there := crate.global_position + b * Vector3(x, crate.SIZE.y + 0.075 + lift, 0.40 - crate.SIZE.z * 0.5)
	var local := cam.global_transform.affine_inverse()
	var h := hand(local * there, local.basis * (b * Vector3(-0.3 - 0.4 * x, -0.02, -1.0)), local.basis * (b * Vector3(0.1, 1.0, 0.0)))
	h.origin += Vector3(0.16, -0.42, 0.12) * (1.0 - on)
	hands({"r": h})


func _restore() -> void:
	super()
	if _mud != null:
		for i in 3:
			_mud.set_shader_parameter("wipe%d" % i, 1.0)
