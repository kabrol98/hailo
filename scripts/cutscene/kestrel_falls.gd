extends "res://scripts/cutscene/eyes.gd"
## The opening. On the bunker roof at night with Okafor, watching the month's
## only supply flight come in. Something in the jungle takes it out of the air,
## and the first thing Command asks about is the cargo.

const LINES := [
	"KESTREL: Kestrel to Verdant Hold. Two minutes out. Put the kettle on.",
	"OKAFOR: First supply run in a month. If it's more seed, I'm sending it back.",
	"COMMAND: Verdant Hold, this is Director Renn. Is the cargo intact?",
	"OKAFOR: ...The cargo?",
]
const Dropship = preload("res://scripts/cutscene/dropship.gd")
const Whip = preload("res://scripts/cutscene/whip.gd")
const Beast = preload("res://scripts/cutscene/beast.gd")
const Shaders = preload("res://scripts/shaders.gd")

const COMES := Vector3(84, 72, 196)
const TAKEN := Vector3(50, 34, 34)
const FALLS := Vector3(60, 3, 44)

var ship: Node3D
var _whips: Array = []
var _okafor: Node3D
var _hit := 0.0
var _pull := 0.0
var _down := 0.0
var _stir := 0.0
var _leap := 0.0
var _eyes: Array = []
var _roof := 3.9
var _glow: OmniLight3D
var _thorn: Node3D
var _was_wind := 1.0


func _stage() -> void:
	enter = 0.0
	leave = 1.0
	main.atmosphere.apply_time_of_day("night")
	var env: Environment = main.atmosphere.env
	env.volumetric_fog_density *= 0.45
	env.fog_density *= 0.5
	_was_wind = Shaders.wind_strength
	Shaders.set_wind(0.5)
	_roof = _floor_at(2.5, 2.6, 9.0)
	var stand := Vector3(1.7, _roof, 2.9)
	var him := Vector3(3.55, _roof, 3.2)
	ship = Dropship.build(stage)
	ship.position = COMES
	_okafor = person()
	for i in 4:
		var w := Whip.new()
		stage.add_child(w)
		w.visible = false
		w.girth = [1.15, 0.85, 1.0, 0.7][i]
		_whips.append([w, [Vector3(44, 0, 26), Vector3(60, 0, 28), Vector3(54, 0, 46), Vector3(42, 0, 42)][i], [0.0, 0.16, 0.3, 0.55][i],
			[Vector3(0, 3.0, -6.0), Vector3(8.0, 3.4, 0.6), Vector3(-1.0, 1.0, 4.0), Vector3(-8.0, 3.2, 0.5)][i]])

	score("kestrel_falls_music", &"Music", 0.0)
	score("kestrel_falls_sound", &"Effects", 3.0)
	fade_to(1.0, 0.0, 0.02)
	fade_to(0.0, 0.3, 2.4)
	var e := say(2.4, LINES[0])
	e = say(e + 0.5, LINES[1])
	_hit = e + 1.6
	_pull = _hit + 1.5
	_down = _pull + 1.15
	var renn := _down + 5.2
	var r := say(renn, LINES[2])
	var cargo := r + 1.3
	var c := say(cargo, LINES[3])
	_stir = c + 0.35
	_leap = _stir + 4.3
	length = _leap + 3.2
	fade_to(1.0, _leap + 0.38, _leap + 0.42)
	fade_to(0.0, _leap + 1.5, length - 0.3)
	at(_hit, func(): shake = 0.35)
	at(_down, _crash)
	at(_down + 0.9, func():
		dust.fire(_burn() + Vector3(4, 5, 2), 7.0, 30, 1.5, 15.0)
		shake = maxf(shake, 0.6))
	_make_eyes()
	_glow = OmniLight3D.new()
	_glow.light_color = Color(1.0, 0.45, 0.14)
	_glow.omni_range = 95.0
	_glow.omni_attenuation = 0.8
	_glow.light_energy = 0.0
	_glow.light_volumetric_fog_energy = 2.0
	_glow.position = FALLS + Vector3.UP * 11.0
	stage.add_child(_glow)

	var ship_at := func() -> Vector3: return ship.global_position
	var his_face := func() -> Vector3: return _okafor.bone("Head")
	var fire_at := FALLS + Vector3.UP * 12.0
	var trees := Vector3(-4, 4.0, 52)
	_okafor.way = [[0.0, him, Vector3(20, _roof, 14)], [_down + 0.2, him, Vector3(20, _roof, 16)], [_stir + 0.9, him, Vector3(20, _roof, 20)],
		[_stir + 1.6, him + Vector3(-0.25, 0, 0.1), Vector3(2, _roof, 30)]]
	_okafor.cue(0.0, "Idle", 0.4)
	_okafor.cue(_hit + 0.5, "Radio", 0.5, 0.5)
	_okafor.cue(_down + 0.35, "Idle", 1.0, 0.45)
	_okafor.cue(_stir + 0.9, "Fire", 0.9, 0.3)
	_okafor.gaze = [[0.0, ship_at, 0.9], [_look_back(e), func() -> Vector3: return cam.global_position, 0.95], [e - 1.6, ship_at, 0.95],
		[_down - 0.3, fire_at, 0.9], [renn + 1.0, Vector3(14, _roof + 1.0, 20), 0.8], [r + 0.35, func() -> Vector3: return cam.global_position, 1.0],
		[_stir + 0.3, trees, 1.0], [_stir + 1.2, trees, 0.0]]
	path = [[0.0, stand + Vector3(-0.5, 1.6, -0.9)], [3.2, stand + Vector3(0, 1.62, 0)], [_hit, stand + Vector3(0.1, 1.62, 0.1)],
		[_down, stand + Vector3(0.25, 1.62, 0.2)], [_down + 0.5, stand + Vector3(-0.1, 1.42, -0.35)], [_down + 2.0, stand + Vector3(0.1, 1.6, 0.1)],
		[_stir, stand + Vector3(0.1, 1.62, 0.1)], [_leap - 0.2, stand + Vector3(-0.1, 1.6, -0.2)], [_leap + 0.35, stand + Vector3(-0.5, 1.5, -0.9)], [length, stand + Vector3(-0.5, 1.5, -0.9)]]
	look = [[0.0, Vector3(60, 30, 34), 62.0], [2.2, ship_at, 56.0], [_look_back(e) - 0.2, func() -> Vector3: return _okafor.bone("Head").lerp(ship.global_position, 0.06), 56.0],
		[e - 1.0, ship_at, 46.0], [_hit, ship_at, 40.0], [_pull, ship_at, 46.0], [_down - 0.1, fire_at, 58.0],
		[renn + 1.6, func() -> Vector3: return his_face.call() + Vector3(0.6, -0.1, 0.4), 52.0], [_stir + 0.5, trees, 62.0], [_stir + 2.4, Vector3(-22, 4, 36), 62.0],
		[_leap - 0.75, func() -> Vector3: return _thorn.global_position + Vector3.UP * 0.8 if _thorn != null else trees, 66.0]]
	carry = [[0.0, 1.0], [_stir + 0.5, 1.0], [_stir + 1.1, 0.0]]
	quick = 1.1
	_moonlight(him)
	beats = {"hit": _hit, "pull": _pull, "down": _down, "renn": renn, "cargo": cargo, "stir": _stir, "leap": _leap, "end": length}


## When he looks round at the player, in his line.
func _look_back(e: float) -> float:
	return e - 3.3


func _floor_at(x: float, z: float, from: float) -> float:
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, from, z), Vector3(x, -5, z), 1)
	var hit: Dictionary = player.get_world_3d().direct_space_state.intersect_ray(q)
	return hit.position.y if not hit.is_empty() else 3.9


func _burn() -> Vector3:
	# in the crowns of the drowned trees, level with the rock she fell short of
	return Vector3(FALLS.x, FALLS.y - 1.0, FALLS.z)


func _moonlight(him: Vector3) -> void:
	lamp(him + Vector3(5.0, 4.5, 3.0), him + Vector3.UP * 1.3, Color(0.55, 0.7, 1.0), 6.0, 20.0, 14.0)
	lamp(him + Vector3(-3.0, 2.4, -4.0), him + Vector3.UP * 1.4, Color(0.75, 0.82, 1.0), 0.7, 26.0, 12.0)


## Pairs of eyes among the trees, all along the edge of the clearing.
func _make_eyes() -> void:
	for i in 64:
		var a := rng.randf_range(-1.25, 0.75)
		var r := rng.randf_range(26.0, 58.0)
		var x := 2.0 + sin(a) * r
		var z := cos(a) * r
		var pair := Node3D.new()
		stage.add_child(pair)
		pair.position = Vector3(x, ground(x, z) + rng.randf_range(0.7, 1.7), z)
		for s: float in [-1.0, 1.0]:
			Dropship.soft(pair, Vector3(s * 0.10 * cos(a), 0, s * -0.10 * sin(a)), Color(1.0, 0.5, 0.12), 6.0, 0.14 + r * 0.0028)
		pair.visible = false
		# from one side to the other
		_eyes.append([pair, 0.8 + 2.3 * (0.75 - a) / 2.0 + rng.randf_range(-0.3, 0.4), rng.randf_range(0.6, 2.0)])


func _crash() -> void:
	shake = 1.35
	ship.visible = false
	var b := _burn()
	dust.fire(b + Vector3(0, 4, 0), 13.0, 46, 2.3, 24.0)
	dust.fire(b + Vector3(0, 1, 0), 6.0, 44, 1.5, 9.0, true)
	dust.smoke(b + Vector3(0, 9, 0), 11.0, 46, Color(0.16, 0.10, 0.08, 0.85), 9.0)


func _step(dt: float) -> void:
	super(dt)
	_fly(dt)
	_grab()
	# the wind drops, and then the trees move
	var wind := 0.5 * (1.0 - smoothstep(_hit - 1.4, _hit - 0.5, t)) + 1.6 * smoothstep(_hit - 0.2, _hit + 0.6, t) * (1.0 - smoothstep(_down + 0.6, _down + 2.6, t))
	wind += 3.2 * smoothstep(_stir, _stir + 1.6, t) * (1.0 - smoothstep(_leap, length - 0.6, t)) + _was_wind * smoothstep(_leap + 0.8, length, t)
	Shaders.set_wind(maxf(wind, 0.04))
	for e: Array in _eyes:
		var u: float = t - _stir - float(e[1])
		e[0].visible = u > 0.0 and t < _leap + 0.4 and fposmod(u, float(e[2]) + 1.4) > 0.11
	var since := t - _down
	if since >= 0.0:
		_glow.light_energy = 26.0 * exp(-since * 2.2) + 7.0 + 1.6 * sin(t * 13.0) + 1.1 * sin(t * 23.0)
	if t > _leap + 0.5:
		_dawn()
	_spring()


func _fly(dt: float) -> void:
	if t < _hit:
		var k := t / _hit
		ship.position = COMES.lerp(TAKEN, 1.0 - pow(1.0 - k, 1.5))
		ship.position.y += sin(t * 1.7) * 0.3
		var ahead := (TAKEN - COMES) * Vector3(1, 0.1, 1)
		ship.look_at(ship.position + ahead, Vector3.UP)
		ship.rotation.z = sin(t * 0.8) * 0.05
		if ship.beam != null:   # it looks for the pad, over the trees and over them
			ship.beam.rotation = Vector3(-0.42 + 0.12 * sin(t * 0.7), 0.35 * sin(t * 0.53 + 0.6), 0)
	elif t < _pull:
		# caught: it strains against them
		var u := t - _hit
		var fight := exp(-u * 0.8)
		ship.flare.light_energy = 14.0
		ship.position = TAKEN + Vector3(sin(u * 15.0) * 0.5, -1.2 * smoothstep(0.0, 0.4, u) + sin(u * 11.0) * 0.4, sin(u * 9.0) * 0.5) * fight + Vector3(0, -1.0, 0) * u
		ship.rotation += Vector3(sin(u * 12.0) * 0.5, 0.22, 0.75 * sin(u * 4.0 + 0.4)) * dt
		ship.power(clampf(1.3 * (0.55 + 0.45 * sin(u * 37.0) * sin(u * 23.0)), 0.0, 1.0))
	elif t < _down:
		var u := (t - _pull) / (_down - _pull)
		ship.position = (TAKEN + Vector3(0, -1.5, 0)).lerp(FALLS, u * u)
		ship.rotation += Vector3(0.5, 0.3, 1.9) * dt * (0.4 + u)
		ship.power((1.0 - u) * (0.5 + 0.5 * sin(u * 50.0)))


## Up out of the canopy, round the hull, and down with it.
func _grab() -> void:
	for w: Array in _whips:
		var whip: MeshInstance3D = w[0]
		var u := (t - (_hit - 0.42) - float(w[2])) / 0.42
		whip.visible = u > 0.0 and t < _down + 0.5
		if not whip.visible:
			continue
		var from: Vector3 = w[1]
		whip.root = Vector3(from.x, ground(from.x, from.z) + 2.0, from.z)
		var hold: Vector3 = ship.global_transform * (w[3] as Vector3)
		var rise := 1.0 - pow(1.0 - clampf(u, 0.0, 1.0), 2.2)
		if t > _down:
			hold = hold + Vector3.DOWN * 14.0 * (t - _down)
		var over := hold + Vector3(0, 9.0 * (1.0 - clampf(u - 0.7, 0.0, 1.0)), 0)
		whip.tip = whip.root.lerp(over, rise)
		var out := (from - TAKEN) * Vector3(1, 0, 1)
		whip.knee = whip.root.lerp(whip.tip, 0.6) + out.normalized() * lerpf(9.0, 5.0, rise) + Vector3.UP * 5.0
		whip.coil = 1.6 * smoothstep(0.7, 1.7, u)
		whip.axis = ship.global_basis.x if absf((w[3] as Vector3).x) > 4.0 else ship.global_basis.z
		whip.bend()


## The first of them comes over the parapet.
func _spring() -> void:
	if t < _leap - 1.0:
		return
	if _thorn == null and t < _leap + 0.5:
		_thorn = Beast.build(stage, "stalker")
	if _thorn == null:
		return
	var u := t - _leap
	var edge := Vector3(-0.6, _roof + 1.05, 4.35)
	var me := cam.global_position
	var from := edge + Vector3(-0.9, -3.0, 1.6)
	_thorn.visible = u < 0.5
	if u < -0.25:   # up the wall
		var k := (u + 1.0) / 0.75
		_thorn.global_position = from.lerp(edge, k)
		_thorn.pose("Run", t)
		_thorn.rotation = Vector3(0.9 * (1.0 - k), atan2(-(me.x - edge.x), -(me.z - edge.z)), 0)
	elif u < 0.0:   # on the edge, gathering
		_thorn.global_position = edge
		_thorn.pose("Gather", u + 0.3, 0.1)
		_thorn.rotation.x = 0.0
	else:
		var k := clampf(u / 0.42, 0.0, 1.0)
		_thorn.global_position = edge.lerp(me + Vector3(0, -0.75, 0) + (edge - me).normalized() * 0.35, k) + Vector3.UP * 0.5 * sin(PI * k)
		_thorn.pose("Leap", u * 1.2, 0.05)


var _day := false


## Black on the leap, and then it is morning and they are still there.
func _dawn() -> void:
	if _day:
		return
	_day = true
	main.atmosphere._clock_key = ""
	main.atmosphere.apply_clock(campaign.clock.t)
	_glow.visible = false
	_okafor.visible = false
	for c in dust.get_children():
		c.queue_free()
	_gaze = _home_look()
	_gaze_v = Vector3.ZERO


func _restore() -> void:
	super()
	Shaders.set_wind(_was_wind)
	main.atmosphere._clock_key = ""
	main.atmosphere.apply_clock(campaign.clock.t)
