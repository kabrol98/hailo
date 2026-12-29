extends "res://scripts/cutscene/eyes.gd"
## On foot into Frost, in a whiteout, with nothing to follow but the lamp on
## Okafor's back. For a few seconds the wind drops, and there is the whole
## valley and the station at the top of it.

const LINES := [
	"OKAFOR: Stay on my light. If you lose it, stop walking.",
	"OKAFOR: Please tell me there's a lift.",
]
const Dropship = preload("res://scripts/cutscene/dropship.gd")
const Snow = preload("res://scripts/cutscene/snow.gd")

const FROM := Vector3(-1.0, 0, 142.6)
const STOP := Vector3(-19.5, 0, 142.0)
const STATION := Vector3(-28, 64, -110)
const RED := Color(1.0, 0.13, 0.08)

var snow: Node3D
var _ok: Node3D
var _lamp: Node3D
var _halo: Node3D
var _red: OmniLight3D
var _torch: SpotLight3D
var _lost := 0.0
var _found := 0.0
var _drop := 0.0
var _back := 0.0
var _far: Array[GeometryInstance3D] = []


func _stage() -> void:
	enter = 0.0
	stride = 1.5
	main.atmosphere.apply_time_of_day("night")
	fade_to(1.0, 0.0, 0.02)
	fade_to(0.0, 0.3, 2.2)
	score("whiteout_music", &"Music", 0.0)
	score("whiteout_sound", &"Effects", 3.0)
	var a := say(2.4, LINES[0])
	_lost = a + 1.6
	_found = _lost + 3.6
	_drop = _found + 2.6
	var ask := _drop + 3.4
	var b := say(ask, LINES[1])
	_back = b + 0.5
	length = _back + 3.6
	fade_to(1.0, length - 1.3, length - 0.1)
	beats = {"line": 2.4, "lined": a, "lost": _lost, "found": _found, "drop": _drop, "ask": ask, "back": _back, "end": length}

	var env: Environment = main.atmosphere.env
	var dark := Color(0.17, 0.2, 0.25)
	grade(env, "fog_density", 0.2)
	grade(env, "fog_light_color", dark)
	grade(env, "fog_light_energy", 1.0)
	grade(env, "fog_sky_affect", 1.0)
	grade(env, "fog_height_density", 0.0)
	grade(env, "fog_aerial_perspective", 0.0)
	grade(env, "volumetric_fog_density", 0.0)
	grade(env, "background_energy_multiplier", 0.5)
	mood([[0.0, 1.0], [_drop - 0.2, 1.0], [_drop + 1.5, 0.0], [_back, 0.0], [_back + 0.9, 1.0]])

	# lamps far up the valley, which the haze doesn't hide
	for n in get_tree().get_nodes_in_group("lamp_bulb"):
		if n is GeometryInstance3D and n.visible and n.global_position.distance_to(_on(STOP)) > 45.0:
			_far.append(n)
	snow = Snow.new()
	stage.add_child(snow)
	var eye := Vector3(0, 1.62, 0)
	var mid := FROM.lerp(STOP, 0.62)
	path = [[0.0, _on(FROM) + eye], [_lost + 0.7, _on(mid) + eye], [_found + 0.9, _on(mid) + eye], [_drop + 0.6, _on(STOP) + eye], [_back + 1.4, _on(STOP) + eye], [length, _on(STOP + Vector3(-1.6, 0, -0.4)) + eye]]
	_ok = person()
	var ahead := Vector3(-4.6, 0, -0.5)
	var away := mid + Vector3(-9.5, 0, -1.2)
	var wait := mid + Vector3(-4.8, 0, -1.4)
	var stand := STOP + Vector3(-2.4, 0, -4.4)
	_ok.way = [[0.0, _on(FROM + ahead), _on(away)], [_lost + 1.0, _on(away), _on(away + Vector3(-5, 0, 0))], [_lost + 1.1, _on(wait), _on(mid)], [_found + 0.8, _on(wait), _on(mid)],
		[_found + 1.6, _on(wait), _on(stand)], [_drop + 0.7, _on(stand), _on(stand + Vector3(-2, 0, -5))], [_back + 0.8, _on(stand), _on(stand + Vector3(-1, 0, -8))], [_back + 1.2, _on(stand), _on(stand + Vector3(-6, 0, -1))], [length, _on(stand + Vector3(-3.6, 0, -0.5)), _on(stand + Vector3(-9, 0, -1))]]
	_ok.cue(0.0, "Walk", 0.0)
	_ok.cue(_lost + 1.1, "Wave", 0.0, 0.0)
	_ok.cue(_found + 1.3, "Walk", 0.0, 0.4)
	_ok.cue(_drop + 0.6, "Idle", 0.0, 0.5)
	_ok.cue(_back + 1.2, "Walk", 0.0, 0.4)
	var me := func() -> Vector3: return cam.global_position
	_ok.gaze = [[0.0, me, 0.0], [_lost + 1.1, me, 1.0], [_found + 1.0, me, 0.0], [_drop + 0.9, STATION, 1.0], [ask + 0.4, me, 0.8], [_back + 0.3, me, 0.0]]
	_red = OmniLight3D.new()
	_red.light_color = RED
	_red.omni_range = 5.0
	_red.light_energy = 1.4
	_red.light_volumetric_fog_energy = 0.0
	stage.add_child(_red)
	_halo = Dropship.glow(stage, Vector3.ZERO, RED, 1.0, 1.5)
	_lamp = MeshInstance3D.new()
	var bulb := SphereMesh.new()
	bulb.radius = 0.028
	bulb.height = 0.056
	_lamp.mesh = bulb
	var hot := StandardMaterial3D.new()
	hot.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hot.albedo_color = RED * 6.0
	hot.disable_fog = true
	_lamp.material_override = hot
	stage.add_child(_lamp)
	# a hand torch on the player's own shoulder: all it finds is snow
	_torch = lamp(Vector3.ZERO, Vector3(0, 0, -1), Color(0.8, 0.88, 1.0), 2.2, 34.0, 11.0)
	var back := func() -> Vector3: return _lamp.global_position
	var ground_ahead := func() -> Vector3: return cam.global_position + Vector3(-2.4, -1.35, -0.2)
	look = [[0.0, back, 64.0], [3.6, ground_ahead, 62.0], [4.9, back, 60.0], [_lost + 0.9, func() -> Vector3: return cam.global_position + Vector3(-4, -0.3, 2.4), 62.0], [_lost + 2.0, func() -> Vector3: return cam.global_position + Vector3(-4, -0.1, -2.8), 60.0],
		[_found - 0.3, back, 54.0], [_drop + 0.5, STATION + Vector3(-6, -14, 0), 58.0], [_drop + 2.2, STATION + Vector3(0, -6, 0), 38.0], [ask + 0.7, func() -> Vector3: return _ok.bone("Head") + Vector3(0.6, 0.5, 0), 50.0], [_back - 0.7, STATION + Vector3(0, -8, 0), 44.0], [_back + 1.3, back, 58.0]]
	carry = [[0.0, 2.0]]
	roll = [[0.0, 0.03], [_lost, -0.05], [_found, 0.03], [_drop + 1.0, 0.0], [_back + 0.6, 0.04]]


func _on(p: Vector3) -> Vector3:
	return Vector3(p.x, ground(p.x, p.z), p.z)


func _step(dt: float) -> void:
	super(dt)
	var full: float = ease_keys(_mood_keys, t)
	var thick := full + 0.9 * smoothstep(_lost - 0.6, _lost + 0.7, t) * (1.0 - smoothstep(_found - 1.4, _found, t))
	main.atmosphere.env.fog_density *= maxf(thick, 1.0)
	for n in _far:
		n.visible = thick < 0.3
	var gust := 0.78 + 0.22 * sin(t * 1.7) * sin(t * 0.9 + 1.0)
	var wind := Vector3(9.0, -1.4, 5.0) * (0.10 + 0.95 * full * gust) + Vector3(0, -0.5, 0)
	snow.blow(cam.global_position, wind, lerpf(0.06, 1.0, full), dt, Color(0.50, 0.58, 0.70, lerpf(0.55, 0.8, full)))
	var chest: Vector3 = _ok.bone("Head")
	var behind: Vector3 = _ok.global_basis.z
	var at := chest + Vector3(0, -0.24, 0) + behind * 0.33
	_lamp.global_position = at
	_red.global_position = at + behind * 0.15
	_halo.global_position = at + behind * 0.1
	# the snow eats it
	var far := cam.global_position.distance_to(at)
	var facing_us := clampf(behind.dot((cam.global_position - at).normalized()) * 1.6 + 0.35, 0.12, 1.0)
	var through := exp(-maxf(far - 3.0, 0.0) * 0.42 * full) * (1.0 - smoothstep(1.2, 1.7, thick)) * facing_us * (0.85 + 0.15 * sin(t * 9.0) * full)
	_halo.visible = through > 0.01
	_halo.scale = Vector3.ONE * (0.16 + 0.34 * full) * maxf(through, 0.02)
	_lamp.visible = through > 0.06
	snow.shine(at, RED, 0.9 * facing_us)
	_torch.global_position = cam.global_transform * Vector3(0.2, -0.12, 0.05)
	_torch.global_basis = cam.global_basis
	_red.light_energy = 1.4 * (1.0 - smoothstep(1.2, 1.7, thick))
	_torch.light_energy = 2.2 * full
	_hands_up(full)


## An arm up against the wind, and the other out in front, feeling the way.
func _hands_up(full: float) -> void:
	var up := 0.0
	for g: Array in [[1.2, 4.0], [_lost - 0.7, _found - 0.6], [_back + 0.3, length + 2.0]]:
		up = maxf(up, smoothstep(g[0], float(g[0]) + 0.8, t) * (1.0 - smoothstep(float(g[1]) - 0.9, g[1], t)))
	var grope := smoothstep(_lost + 0.3, _lost + 1.3, t) * (1.0 - smoothstep(_found - 0.2, _found + 0.9, t))
	if up < 0.01 and grope < 0.01:
		hands({})
		return
	var b := Vector3(sin(t * 2.1) * 0.012, sin(t * 2.9) * 0.012, 0)
	var shield := Vector3(0.25, lerpf(-0.75, 0.10, up), -0.40) + b
	var show := {"r": hand(shield, Vector3(-0.95, 0.22, -0.16), Vector3(0.05, 0.35, -1.0))}
	if grope > 0.01:
		show["l"] = hand(Vector3(-0.17, lerpf(-0.7, -0.17, grope), -0.56) - b, Vector3(0.18, 0.42, -0.9), Vector3(0, 0.9, 0.42))
	hands(show)


func _restore() -> void:
	for n in _far:
		n.show()
	super()
	main.atmosphere._clock_key = ""
	main.atmosphere.apply_clock(campaign.clock.t)
