extends "res://scripts/cutscene/eyes.gd"
## The way into the desert: in the back of a Kestrel with a hold full of
## fertiliser. The Spire puts a beam through it. They wake in the sand, and it
## is still looking for them.

const LINES := [
	"OKAFOR: Fertiliser. My mother farmed for thirty years. She never needed a guard on the fertiliser.",
	"KESTREL: Hold on to something. Hold on to something!",
	"OKAFOR: Up. Come on, up. It's looking for us.",
]
const Hold = preload("res://scripts/cutscene/hold.gd")
const Crate = preload("res://scripts/cutscene/seed_crate.gd")
const Watch = preload("res://scripts/campaign/spire_watch.gd")

const UP := Vector3(-30, 330, 120)
const SKY := Color(0.62, 0.66, 0.70)
const SAND := Color(0.86, 0.55, 0.30)

var ship: Node3D
var _hit := 0.0
var _torn := 0.0
var _down := 0.0
var _wake := 0.0
var _seen := 0.0
var _beam: Node3D
var _glare: OmniLight3D
var _loose: Array = []
var _ok: Node3D
var _other: Node3D
var _boss: Vector3
var _flash := 0.0
var _eye_of_it: MeshInstance3D
var _star: ShaderMaterial
var _ray: MeshInstance3D
var _ray_mat: ShaderMaterial
var _red: OmniLight3D
## The one the game has, out of the way of ours.
var _watching: Node3D


func _stage() -> void:
	enter = 0.0
	leave = 1.0
	ship = Hold.build(stage, UP)
	mount = ship
	ship.glass.set_shader_parameter("high", SKY)
	ship.glass.set_shader_parameter("low", SAND)
	ship.glass.set_shader_parameter("speed", 0.12)
	ship.far.set_shader_parameter("high", SKY)
	ship.far.set_shader_parameter("low", SAND)
	ship.far.set_shader_parameter("speed", 0.01)
	for l: OmniLight3D in ship.sun:
		l.light_color = Color(1.0, 0.74, 0.5)
		l.light_energy = 1.1
	for x: Array in [[0.0, 0.0, 2.75, 0.02], [0.0, 0.81, 2.78, -0.05], [0.02, 0.0, 1.72, 0.0]]:
		var c := Crate.whole(ship, Vector3(x[0], x[1], x[2]), x[3])
		_loose.append([c, c.transform, rng.randf_range(-1, 1)])
	_beam = _lance()
	_gaze_of_it()
	_watching = campaign.hazards.get("spire")
	if _watching != null:
		_watching.visible = false
	_eye_of_it.visible = false
	_ray.visible = false
	_red.light_energy = 0.0
	_glare = OmniLight3D.new()
	_glare.light_color = Color(1.0, 0.95, 0.88)
	_glare.omni_range = 9.0
	_glare.light_energy = 0.0
	_glare.position = Vector3(-0.2, 1.1, 1.7)
	ship.add_child(_glare)

	grade(main.atmosphere.sun, "light_energy", 0.0)   # it would come in through the plates
	grade(main.atmosphere.env, "ambient_light_energy", main.atmosphere.env.ambient_light_energy * 0.4)

	score("shot_down_music", &"Music", 0.0)
	score("shot_down_sound", &"Effects", 3.0)
	fade_to(1.0, 0.0, 0.02)
	fade_to(0.0, 0.4, 1.8)
	var e := say(4.4, LINES[0])
	var call := e + 1.5
	_hit = say(call, LINES[1]) - 0.25
	_torn = _hit + 0.34
	_down = _torn + 3.1
	fade_to(1.0, _down - 0.08, _down)
	_wake = _down + 2.6
	fade_to(0.35, _wake, _wake + 0.7)
	fade_to(0.85, _wake + 0.8, _wake + 1.3)
	fade_to(0.0, _wake + 1.5, _wake + 3.0)
	var said := say(_wake + 2.5, LINES[2])
	_seen = said - 1.3
	length = maxf(said, _seen) + 4.4
	at(call - 0.35, func(): shake = 0.6)
	at(call + 1.4, func(): shake = 0.8)
	at(_hit, func(): shake = 1.6)
	at(_torn, func(): shake = 1.9)
	at(_wake - 0.6, _ashore)

	_ok = _rider(0.1)
	_ok.cue(0.0, "Sit", 0.2, 0.0)
	_ok.cue(4.2, "Sit", 3.7, 0.4)
	_ok.cue(_hit + 0.1, "Hold", 0.4, 0.2)
	var eye := UP + Vector3(-0.98, 1.26, 0.02)
	var me := func() -> Vector3: return cam.global_position
	var cargo := UP + Vector3(0, 0.6, 1.9)
	_ok.gaze = [[0.0, cargo, 0.0], [3.6, cargo, 1.0], [6.6, me, 1.0], [e - 2.6, cargo, 0.7], [e - 0.6, me, 0.9], [call + 0.2, UP + Vector3(0, 1.3, -4), 1.0], [_hit - 0.1, me, 0.6]]
	var his := func() -> Vector3: return _ok.bone("Head") + Vector3(0, -0.1, 0)
	path = [[0.0, eye + Vector3(0, -0.03, 0)], [e, eye], [call + 0.6, eye + Vector3(0.04, 0.02, 0)], [_hit, eye + Vector3(0.1, 0.02, -0.02)], [_torn + 0.5, eye + Vector3(-0.1, -0.12, -0.12)], [_down, eye + Vector3(-0.1, -0.05, -0.2)],
		[_down + 0.02, _bed() + Vector3(0, 0.22, 0)], [_wake + 2.2, _bed() + Vector3(0, 0.24, 0)], [_seen - 0.4, _bed() + Vector3(0, 0.75, 0)], [_seen + 1.6, _bed() + Vector3(0, 1.62, 0)], [length, _bed() + Vector3(0, 1.62, 0)]]
	look = [[0.0, UP + Vector3(0.4, 0.55, 1.9), 56.0], [3.0, his, 46.0], [6.1, cargo + Vector3(0, 0.25, 0), 48.0], [7.7, his, 42.0], [call + 0.35, UP + Vector3(0, 1.4, -5), 56.0],
		[_hit - 0.45, UP + Vector3(0.25, 1.0, 2.4), 64.0], [_torn + 1.5, UP + Vector3(0.0, 0.3, 6.0), 70.0], [_down + 0.02, _bed() + _face() * 2.0 + Vector3(0, 1.0, 0), 64.0],
		[_wake + 1.2, func() -> Vector3: return _other.bone("Head") if _other != null else _bed() + Vector3(0, 1.4, 2), 58.0], [_seen + 0.1, func() -> Vector3: return _boss + Vector3(0, 13, 0), 60.0],
		[_seen + 1.7, func() -> Vector3: return _boss + Vector3(0, 13, 0), 30.0], [_seen + 3.0, func() -> Vector3: return _boss + Vector3(0, 9, 0), 58.0]]
	roll = [[0.0, 0.0], [_down, 0.0], [_down + 0.02, 1.05], [_wake + 2.4, 0.95], [_seen - 0.2, 0.25], [_seen + 1.2, 0.0]]
	mood([[0.0, 1.0], [_down, 1.0], [_down + 0.1, 0.0]])
	carry = [[0.0, 2.0], [_seen + 0.4, 2.0], [_seen + 1.6, 0.6], [length - 0.6, 0.0]]
	quick = 1.5
	lands = _bed() + Vector3(0, 0.1, 0)
	var apex: Node = _apex()
	_boss = apex.center if apex != null else player.global_position + Vector3(0, 0, -100)
	facing = Vector3(_boss.x, _bed().y + 1.6, _boss.z)
	beats = {"line": 4.4, "said": e, "call": call, "hit": _hit, "torn": _torn, "down": _down, "wake": _wake, "up": _wake + 2.5, "seen": _seen, "end": length}


func _apex() -> Node:
	for o in campaign.objectives:
		if o.kind == "apex":
			return o
	return null


## Okafor, riding: he goes where the ship goes.
func _rider(z: float) -> Node3D:
	var m := Marine.build(ship)
	m.position = Vector3(Hold.SEAT, 0, z)
	m.rotation.y = PI / 2
	people.append(m)
	return m


func _bed() -> Vector3:
	var p := player.global_position
	return Vector3(p.x, ground(p.x, p.z), p.z)


## Back at what is left of the ship.
func _face() -> Vector3:
	var w: Vector3 = arena.CRASH - _bed()
	return Vector3(w.x, 0, w.z).normalized()


## Its light, a canyon away: it goes along the walls until it finds them.
func _gaze_of_it() -> void:
	_eye_of_it = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	_eye_of_it.mesh = q
	_star = ShaderMaterial.new()
	_star.shader = preload("res://scripts/campaign/spire_star.gdshader")
	_eye_of_it.material_override = _star
	_eye_of_it.extra_cull_margin = 40.0
	stage.add_child(_eye_of_it)
	_ray = MeshInstance3D.new()
	_ray.mesh = Watch._shaft()
	_ray_mat = ShaderMaterial.new()
	_ray_mat.shader = preload("res://scripts/campaign/spire_beam.gdshader")
	_ray.material_override = _ray_mat
	_ray.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ray.custom_aabb = AABB(Vector3(-6, -6, -1), Vector3(12, 12, 2))
	stage.add_child(_ray)
	_red = OmniLight3D.new()
	_red.light_color = Watch.RED
	_red.omni_range = 9.0
	stage.add_child(_red)


func _seek() -> void:
	var on := smoothstep(_seen + 0.2, _seen + 0.8, t)
	var found := smoothstep(_seen + 3.0, _seen + 3.9, t)
	var from := _boss + Vector3(0, 14.6, 0)
	var to: Vector3 = ease_keys([[_seen, _bed() + Vector3(70, -8, -34)], [_seen + 1.6, _bed() + Vector3(34, -3, -46)], [_seen + 2.6, _bed() + Vector3(18, 0.0, -13)], [_seen + 3.7, _bed() + Vector3(2.4, 0.5, -1.7)], [length, _bed() + Vector3(1.6, 1.2, -1.2)]], t)
	_eye_of_it.visible = on > 0.0
	_ray.visible = on > 0.0
	_eye_of_it.global_position = from
	_star.set_shader_parameter("level", on * (1.0 + 1.6 * found))
	_ray.look_at_from_position(from, to)
	var wide := lerpf(0.28, 0.5, found)
	_ray.scale = Vector3(wide, wide, from.distance_to(to))
	var beat := 0.85 + 0.15 * sin(t * (8.0 + 26.0 * found))
	_ray_mat.set_shader_parameter("heat", found)
	_ray_mat.set_shader_parameter("level", on * beat * (0.6 + 0.6 * found))
	_red.global_position = to + (from - to).normalized() * 1.5 + Vector3.UP * 0.6
	_red.light_energy = on * beat * (3.0 + 9.0 * found)


## White light a hand wide that goes through both sides of the hull.
func _lance() -> Node3D:
	var n := Node3D.new()
	ship.add_child(n)
	n.position = Vector3(0.0, 1.1, 1.75)
	n.rotation = Vector3(0.5, 0, 0.62)
	for r: Array in [[0.05, 1.0, 14.0], [0.13, 0.4, 5.0], [0.4, 0.10, 2.0]]:
		var m := MeshInstance3D.new()
		var c := CylinderMesh.new()
		c.top_radius = r[0]
		c.bottom_radius = r[0]
		c.height = 60.0
		m.mesh = c
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.albedo_color = Color(1.0, 0.93, 0.84, r[1]) * float(r[2])
		mat.albedo_color.a = r[1]
		mat.disable_fog = true
		m.material_override = mat
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.add_child(m)
	n.visible = false
	return n


## On the ground, with him over you and the wreck burning behind.
func _ashore() -> void:
	mount = null
	ship.visible = false
	people.clear()
	_other = person()
	var ahead := _face()
	var side := ahead.cross(Vector3.UP)
	var stand := _bed() + ahead * 1.75 + side * 0.35
	stand.y = ground(stand.x, stand.z)
	var over := _bed() - ahead * 1.9 - side * 1.25
	over.y = ground(over.x, over.z)
	_other.way = [[0.0, stand, _bed()], [_seen - 0.5, stand, _bed()], [_seen + 1.3, over, Vector3(_boss.x, stand.y, _boss.z)]]
	_other.cue(0.0, "Idle", 0.0, 0.0)
	_other.cue(_seen - 0.4, "Walk", 0.0, 0.3)
	_other.cue(_seen + 1.2, "Hold", 0.0, 0.4)
	_other.gaze = [[0.0, _bed() + Vector3(0, 0.3, 0), 1.0], [_seen - 0.7, _boss + Vector3(0, 13, 0), 1.0]]
	for i in 5:
		var at := _bed() + ahead * rng.randf_range(9.0, 16.0) + side * rng.randf_range(-9.0, 9.0)
		at.y = ground(at.x, at.z)
		dust.fire(at, 1.6, 30, 3.5, 2.0)
		dust.smoke(at + Vector3.UP * 1.5, 3.0, 26, Color(0.10, 0.08, 0.07, 0.7), 5.0)


func _step(dt: float) -> void:
	super(dt)
	var lit := t >= _hit and t < _torn + 0.12
	_beam.visible = lit
	_glare.light_energy = 40.0 * (1.0 - 0.5 * absf(sin(t * 90.0))) if lit else 0.0
	_flash = exp(-(t - _torn) * 3.0) if t > _torn else (0.25 if lit else 0.0)
	var call: float = beats.get("call", 1e6)
	ship.alarm.light_energy = 3.2 * maxf(sin((t - call) * 8.0), 0.0) if t > call and t < _down else 0.0
	if t < _torn:
		ship.rotation = Vector3(sin(t * 0.7) * 0.012, 0, sin(t * 0.9) * 0.02 - 0.22 * smoothstep(call - 0.3, call + 1.0, t))
		return
	if t > _down:
		_seek()
		return
	# the tail is gone; it goes over and down
	var u := t - _torn
	ship.ramp.transform = Transform3D(Basis.from_euler(Vector3(-2.6 * u, 0.8 * u, 1.4 * u)), Vector3(1.2 * u, 1.8 * u - 5.0 * u * u, 26.0 * u))
	for c: Array in _loose:
		var go := maxf(u - 0.12 - 0.18 * absf(float(c[2])), 0.0)
		var from: Transform3D = c[1]
		(c[0] as Node3D).transform = Transform3D(from.basis * Basis.from_euler(Vector3(2.4 * go, float(c[2]) * 2.0 * go, 1.7 * go)), from.origin + Vector3(float(c[2]) * 2.0 * go, 1.4 * go - 1.2 * go * go, 9.0 * go * go))
	var k := u / (_down - _torn)
	ship.position = UP + Vector3(20.0 * k, -300.0 * k * k, -40.0 * k)
	ship.rotation = Vector3(0.85 * smoothstep(0.0, 0.7, k) + 0.1 * sin(u * 7.0), 0.5 * k, -0.22 - 1.5 * k * k)
	shake = maxf(shake, 0.75)


func _restore() -> void:
	super()
	if _watching != null:
		_watching.visible = true
