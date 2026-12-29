extends "res://scripts/cutscene/eyes.gd"
## The Brood Mother is dead. Okafor kneels at the crate she slept with a hand
## on, and wipes the mud off Command's mark.

const LINES := [
	"OKAFOR: That's ours. Why would she want something of ours?",
	"COMMAND: Good work, Hold. Take the key from the body. Leave the crate.",
	"OKAFOR: Director, what's in the crate?",
	"COMMAND: Fertiliser, Sergeant. Leave the crate.",
]
## How far his Examine clip has his feet from the crate's near face, and when
## in it his hand crosses the lid.
const REACH := 0.62
const WIPES := [[1.55, 1.95, 1.0], [2.15, 2.5, -1.0], [2.72, 3.15, 1.0]]

var crate: Node3D
var boss: Node3D
var pillars: Array[Vector3] = []

var _okafor: Node3D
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
	for n in main.world.get_children():
		if n.name == "Okafor":   # he was sat at the edge of the clearing
			n.queue_free()
	_lay_her()
	_mark()
	_okafor = person()
	var side: float = -crate.SIZE.z * 0.5
	var stop := spot(0.1, side - REACH)
	var lid := spot(0.0, side + 0.25, 0.8)
	_kneels = 3.0
	var from := spot(-3.6, side - REACH - 1.6)
	_okafor.way = [[0.0, from, stop], [_kneels - 0.35, stop, lid], [_kneels, stop, lid]]
	_okafor.cue(0.0, "Walk", 0.2)
	_okafor.cue(_kneels, "Examine", 0.0, 0.3)
	var eye := func() -> Vector3: return cam.global_position
	var e := say(_kneels + 4.1, LINES[0])
	var renn := e + 0.7
	var r := say(renn, LINES[1])
	var ask := r + 0.5
	var a := say(ask, LINES[2])
	_last_word = a + 0.9
	var z := say(_last_word, LINES[3])
	_okafor.gaze = [[0.0, lid, 0.8], [_kneels + 0.8, lid, 0.0], [_kneels + 5.2, eye, 0.9], [renn + 1.2, spot(-2.0, -9.0, 2.2), 0.7],
		[r - 0.9, lid, 0.6], [ask + 0.9, spot(-6.0, 4.0, 5.0), 0.7], [z - 1.0, lid, 0.5], [z + 0.3, eye, 0.9]]
	var her := func() -> Vector3: return boss.global_position + Vector3.UP * 1.2 if is_instance_valid(boss) else spot(0.0, -8.0, 1.0)
	path = [[0.0, spot(3.7, 3.4, 1.62)], [2.8, spot(2.2, 2.5, 1.62)], [_kneels + 2.6, spot(1.35, 1.55, 1.5)], [e, spot(1.25, 1.45, 1.46)],
		[r, spot(1.3, 1.5, 1.52)], [_last_word, spot(1.05, 1.5, 1.4)], [z + 1.2, spot(0.75, 1.45, 1.16)], [z + 3.0, spot(0.72, 1.4, 1.12)]]
	look = [[0.0, her, 62.0], [1.5, func() -> Vector3: return _okafor.bone("Chest"), 62.0], [_kneels + 1.2, lid, 54.0],
		[_kneels + 5.0, func() -> Vector3: return _okafor.bone("Head"), 52.0], [renn + 1.0, her, 58.0], [r - 0.4, func() -> Vector3: return _okafor.bone("Head"), 50.0],
		[_last_word + 0.8, spot(0.05, crate.SIZE.z * 0.5 + 0.1, 0.55), 44.0], [z + 3.0, spot(0.05, crate.SIZE.z * 0.5 + 0.1, 0.55), 40.0]]
	carry = [[0.0, 1.0], [_kneels, 1.0], [_kneels + 1.5, 2.0]]
	quick = 0.9
	score("what_she_guarded_music", &"Music", 0.0)
	score("what_she_guarded_sound", &"Effects", 2.0)
	fade_to(1.0, 0.0, 0.02)
	fade_to(0.0, 0.25, 1.3)
	fade_to(1.0, z + 2.2, z + 3.1)
	length = z + 3.3
	lands = spot(1.2, 2.6)
	facing = her.call()
	_light(stop)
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


func _restore() -> void:
	super()
	if _mud != null:
		for i in 3:
			_mud.set_shader_parameter("wipe%d" % i, 1.0)
	# he stays by it
	_okafor.reparent(main.world)
	_okafor.gaze.clear()
	_okafor.way.clear()
	_okafor.global_position = spot(-2.6, 0.6)
	_okafor.rotation.y = crate.global_rotation.y + 0.6
	_okafor.stay("Idle")
