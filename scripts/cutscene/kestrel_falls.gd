extends "res://scripts/cutscene/scene.gd"
## The opening. A supply flight comes in at night, the jungle takes it out of
## the air, and the first thing Command asks about is the cargo.

const LINES := [
	"KESTREL: Kestrel to Verdant Hold. Two minutes out. Put the kettle on.",
	"OKAFOR: First supply run in a month. If it's more seed, I'm sending it back.",
	"COMMAND: Verdant Hold, this is Director Renn. Is the cargo intact?",
	"OKAFOR: ...The cargo?",
]
const Kestrel = preload("res://scripts/environment/kestrel.gd")
const Shaders = preload("res://scripts/shaders.gd")
const Vine = preload("res://scripts/cutscene/vine.gd")

## On the bunker roof, looking south-east.
const EYE := Vector3(3.0, 5.75, 3.2)
const COMES_FROM := Vector3(190, 62, 24)
const TAKEN := Vector3(50, 27, 40)
const FALLS := Vector3(112, 4, 112)

var ship := Node3D.new()
var vine: Node3D
var _fire: OmniLight3D
var _flame: MeshInstance3D
## The blaze where it came down, seen over and between the trees.
var _blaze: MeshInstance3D
var _burst: MeshInstance3D
var _trail: Array = []
var _trail_next := 0
var _lamps: Array = []
var _drone: AudioStreamPlayer
var _hit := 0.0
var _down := 0.0
var _eyes: Array = []
var _look_from := 0.0
var _tod := ""


func _build() -> void:
	main.atmosphere.apply_time_of_day("night")
	# a clear night: the ship is a long way off (_restore() puts the fog back)
	main.atmosphere.env.volumetric_fog_density *= 0.25
	main.atmosphere.env.fog_density *= 0.3
	_make_ship()
	fade_to(1.0, 0.0, 0.01)
	fade_to(0.0, 0.2, 2.2)
	var e := say(1.8, LINES[0])
	e = say(e + 0.7, LINES[1])
	_hit = e + 0.5
	_down = _hit + 3.4
	vine = Vine.new()
	stage.add_child(vine)
	vine.position = Vector3(TAKEN.x - 3.0, ground(TAKEN.x, TAKEN.z) - 2.0, TAKEN.z + 2.0)
	vine.build(TAKEN.y + 3.0)
	shot(0.0, _hit, [EYE, Vector3(120, 40, 30), 44.0], [EYE + Vector3(0.3, 0, 0.3), TAKEN, 30.0])
	shot(_hit, _down + 1.0, [EYE + Vector3(0.3, 0, 0.3), TAKEN, 30.0], [EYE + Vector3(0.5, 0.0, 0.5), FALLS + Vector3.UP * 30.0, 44.0])
	at(_hit - 0.9, func(): sound("spine", 3.0, 0.7))
	at(_hit, _taken)
	at(_down, _crash)
	var quiet := _down + 3.4
	e = say(quiet, LINES[2])
	e = say(e + 1.1, LINES[3])
	_look_from = _down + 1.0
	# off the fire, once she has asked, along the trees
	shot(_look_from, quiet + 3.0, [EYE + Vector3(0.5, 0, 0.5), FALLS + Vector3.UP * 30.0, 44.0], [EYE + Vector3(0.5, 0, 0.5), FALLS + Vector3.UP * 26.0, 40.0])
	shot(quiet + 3.0, e + 5.0, [EYE + Vector3(0.5, 0, 0.5), FALLS + Vector3.UP * 26.0, 40.0], [EYE + Vector3(0.2, 0, 0.9), Vector3(6, 2.5, 46), 40.0])
	_make_eyes()
	for i in _eyes.size():
		var when := e + 0.6 + 2.6 * pow(float(i) / _eyes.size(), 0.6)
		var pair: Node3D = _eyes[i]
		at(when, func(): pair.visible = true)
	at(e + 0.9, func(): sound("thorn/stalker_alert", -4.0, 0.8))
	at(e + 2.2, func(): sound("thorn/howler_alert", -2.0, 0.85))
	at(e + 3.3, func():
		sound("roar", 4.0, 0.7)
		shake = 0.8)
	fade_to(1.0, e + 4.2, e + 4.5)
	at(e + 5.4, func(): card = "NINE DAYS LATER")
	at(e + 8.0, func(): card = "")
	length = e + 8.6


# The wreck's own panels, on level bodies.
func _make_ship() -> void:
	stage.add_child(ship)
	var hull := _body(Vector3(0, 1.4, 0))
	var cabin := _body(Vector3(0, 1.0, -8.2))
	var wing := _body(Vector3(5.5, 3.2, 0.5))
	var other := _body(Vector3(-5.5, 3.2, 0.5), Vector3(0, PI, 0))
	var engine := _body(Vector3(-8.0, 2.4, 0.8), Vector3(PI * 0.5, 0, 0))
	var k := Kestrel.new()
	k.cargo(ship, hull, cabin, wing, engine)
	k._wing(other.transform, 9.0, 3.2, 0.35, k.HIDE, k.RESCUE)
	k._engine(Transform3D(engine.basis, Vector3(8.0, 2.4, 0.8)))
	k.mount(ship)
	for l in [[Vector3(0, 0.4, -10.8), Color(1.0, 0.96, 0.85), 5.0, 0.42], [Vector3(10.0, 3.4, 0.5), Color(0.2, 1.0, 0.4), 1.6, 0.26],
			[Vector3(-10.0, 3.4, 0.5), Color(1.0, 0.15, 0.1), 1.6, 0.26], [Vector3(-8.0, 2.4, 3.0), Color(0.4, 0.7, 1.0), 2.4, 0.8],
			[Vector3(8.0, 2.4, 3.0), Color(0.4, 0.7, 1.0), 2.4, 0.8]]:
		_lamps.append(_glow(ship, l[0], l[1], l[2], l[3]))
	var beam := SpotLight3D.new()
	beam.position = Vector3(0, 0.4, -11.0)
	beam.rotation.x = -0.5
	beam.light_color = Color(1.0, 0.96, 0.85)
	beam.light_energy = 14.0
	beam.spot_range = 80.0
	beam.spot_angle = 17.0
	beam.light_volumetric_fog_energy = 5.0
	ship.add_child(beam)
	_lamps.append(beam)
	_fire = OmniLight3D.new()
	_fire.light_color = Color(1.0, 0.5, 0.18)
	_fire.omni_range = 60.0
	_fire.light_energy = 0.0
	stage.add_child(_fire)
	_flame = _light(15.0, Color(1.0, 0.45, 0.14), 1.5)
	_blaze = _light(150.0, Color(1.0, 0.36, 0.09), 0.9)
	_burst = _light(100.0, Color(1.0, 0.68, 0.36), 1.9)
	for i in 26:
		_trail.append([_light(7.0, Color(1.0, 0.4, 0.1), 1.6), 9.0])
	_drone = sound("dropship", -8.0)


## What Kestrel dresses: a transform with the collider and mesh it expects.
func _body(pos: Vector3, rot := Vector3.ZERO) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	n.rotation = rot
	n.add_child(Node3D.new())
	n.add_child(Node3D.new())
	ship.add_child(n)
	return n


func _glow(parent: Node, pos: Vector3, c: Color, energy: float, r: float) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = 12
	s.rings = 6
	m.mesh = s
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = c * energy
	mat.disable_fog = true
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.position = pos
	parent.add_child(m)
	return m


## A soft light that faces the camera and shows through the fog.
func _light(size: float, c: Color, energy: float) -> MeshInstance3D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.25, 0.6, 1.0])
	g.colors = PackedColorArray([Color.WHITE, Color(0.55, 0.55, 0.55), Color(0.12, 0.12, 0.12), Color.BLACK])
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.width = 128
	tex.height = 128
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	var m := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	m.mesh = q
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.billboard_keep_scale = true
	mat.albedo_texture = tex
	mat.albedo_color = Color(c.r * energy, c.g * energy, c.b * energy)
	mat.disable_fog = true
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.visible = false
	stage.add_child(m)
	return m


func _make_eyes() -> void:
	for i in 46:
		var a := rng.randf_range(-0.62, 0.62)
		var r := rng.randf_range(34.0, 62.0)
		var x := 5.0 + sin(a) * r
		var z := cos(a) * r
		var pair := Node3D.new()
		stage.add_child(pair)
		pair.position = Vector3(x, ground(x, z) + rng.randf_range(0.9, 2.1), z)
		for s in [-1.0, 1.0]:
			_glow(pair, Vector3(s * 0.13, 0, 0), Color(1.0, 0.55, 0.15), 4.0, 0.05 + r * 0.0006)
		pair.visible = false
		_eyes.append(pair)


func _taken() -> void:
	sound("explosion", 2.0, 0.8)
	sound("shield_break", 0.0, 0.5)
	shake = 1.0
	_fire.light_energy = 9.0
	_flame.visible = true
	for l in _lamps:
		l.visible = false


func _crash() -> void:
	sound("explosion", 5.0, 0.5)
	sound("mortar", 3.0, 0.5)
	shake = 1.5
	ship.visible = false
	_flame.visible = false
	_fire.light_energy = 40.0
	_fire.omni_range = 110.0
	_fire.position = FALLS + Vector3.UP * 16.0
	_blaze.position = FALLS + Vector3.UP * 20.0
	_blaze.visible = true
	_burst.position = FALLS + Vector3.UP * 26.0
	_burst.visible = true
	if is_instance_valid(_drone):
		_drone.stop()


func _step(dt: float) -> void:
	if t < _hit:
		var k := t / _hit
		ship.position = COMES_FROM.lerp(TAKEN, 1.0 - pow(1.0 - k, 1.35))
		ship.position.y += sin(t * 1.7) * 0.3
		ship.look_at(ship.position + Vector3(TAKEN - COMES_FROM) * Vector3(1, 0.15, 1), Vector3.UP)
		ship.rotation.z = sin(t * 0.8) * 0.04
		if is_instance_valid(_drone):
			_drone.volume_db = lerpf(-16.0, -2.0, k)
	elif t < _down:
		# held for a moment, then thrown
		var k := (t - _hit) / (_down - _hit)
		var f := pow(maxf(k - 0.18, 0.0) / 0.82, 1.5)
		ship.position = TAKEN.lerp(FALLS, f) + Vector3.UP * sin(f * PI) * 9.0
		ship.rotation += Vector3(0.9, 0.7, 2.1) * dt * (0.2 + f)
		# on the near side of the hull, and burning bits left behind it
		_flame.position = ship.position + (cam.global_position - ship.position).normalized() * 6.0
		_flame.scale = Vector3.ONE * (0.9 + 0.12 * sin(t * 31.0) + 0.08 * sin(t * 47.0) + k * 0.5)
		if k > 0.15 and dt > 0.0:
			var bit: Array = _trail[_trail_next % _trail.size()]
			_trail_next += 1
			bit[0].position = ship.position + Vector3(rng.randf_range(-3, 3), rng.randf_range(-2, 2), rng.randf_range(-3, 3))
			bit[1] = 0.0
		_fire.position = ship.position
		if is_instance_valid(_drone):
			_drone.pitch_scale = 1.0 + k * 0.7
	else:
		_fire.light_energy = lerpf(_fire.light_energy, 9.0 + 2.0 * sin(t * 13.0) + 1.3 * sin(t * 23.0), 1.0 - exp(-dt * 1.6))
		var since := t - _down
		_blaze.scale = Vector3.ONE * (0.72 + 0.3 * exp(-since * 1.2) + 0.025 * sin(t * 11.0) + 0.02 * sin(t * 19.0))
		_burst.scale = Vector3.ONE * maxf(0.3 + 1.5 * since, 0.01)
		_burst.transparency = clampf(since / 1.1, 0.0, 1.0)
		_burst.visible = since < 1.1
	for bit in _trail:
		bit[1] += dt
		bit[0].visible = bit[1] < 1.4
		bit[0].position.y -= dt * 4.0 * bit[1]
		bit[0].scale = Vector3.ONE * maxf(1.0 - bit[1] / 1.4, 0.01)
	vine.reach(smoothstep(_hit - 1.0, _hit, t) * (1.0 - 0.9 * smoothstep(_hit + 1.6, _hit + 4.0, t)), t)


func _restore() -> void:
	main.atmosphere._clock_key = ""
	main.atmosphere.apply_clock(campaign.clock.t)
