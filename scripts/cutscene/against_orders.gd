extends "res://scripts/cutscene/eyes.gd"
## On the way to the Hulk, in the back of a Kestrel. Command wants the keys
## brought home. Okafor reaches up and turns the radio off, and somebody who
## has been waiting for that comes through on the other one.

const LINES := [
	"COMMAND: Your heading is wrong, Hold. Come home.",
	"CPT. HALE: Took you long enough. There's a hole in its left side. Bring a torch.",
]
const Hold = preload("res://scripts/cutscene/hold.gd")
const Keys = preload("res://scripts/cutscene/keys.gd")

const Leviathan = preload("res://scripts/cutscene/leviathan.gd")

const Dropship = preload("res://scripts/cutscene/dropship.gd")

const UP := Vector3(0, 420, 0)

var ship: Node3D
var keys: Node3D
var _hulk: Node3D
var _off := 0.0
var _shut := 0.0
var _hale := 0.0
var _jolt := 0.0


func _stage() -> void:
	enter = 0.0
	ship = Hold.build(stage, UP)
	for pane: ShaderMaterial in [ship.glass, ship.far]:
		pane.set_shader_parameter("high", Color(0.10, 0.10, 0.14))
		pane.set_shader_parameter("low", Color(0.52, 0.29, 0.19))
	ship.glass.set_shader_parameter("power", 0.55)
	ship.far.set_shader_parameter("speed", 0.004)
	ship.outside()
	grade(main.atmosphere.env, "ambient_light_energy", main.atmosphere.env.ambient_light_energy * 0.3)
	grade(main.atmosphere.sun, "light_energy", 0.0)   # it would come in through the plates
	mood([[0.0, 1.0]])
	_ahead()
	var place: Array = ship.seat(1.0, 0.1)
	ship.radio(Vector3(0.78, 1.47, 0.39))
	ship.switch(true)
	keys = Keys.build(stage)
	keys.position = UP + Vector3(-0.02, 0.0, 0.02)
	keys.rotation.y = 0.12
	var ok := person()
	ok.way = [[0.0, place[0], place[1]]]

	score("against_orders_music", &"Music", 0.0)
	score("against_orders_sound", &"Effects", 3.0)
	fade_to(1.0, 0.0, 0.02)
	fade_to(0.0, 0.6, 2.4)
	var renn := 6.2
	var e := say(renn, LINES[0])
	# he looks at the radio, at the keys, at you
	var reach := e + 3.4
	_off = reach + 1.52
	_shut = _off
	_hale = _off + 3.6
	var h := say(_hale, LINES[1])
	_jolt = h + 0.9
	length = h + 3.6
	fade_to(1.0, length - 1.1, length - 0.1)
	at(_off, func(): ship.switch(false))
	at(_jolt, func(): shake = 0.75)
	ok.cue(0.0, "Sit", 0.0)
	ok.cue(3.7, "Sit", 3.7, 0.5)
	ok.cue(reach, "Reach", 0.0, 0.45)
	ok.cue(reach + 3.2, "Sit", 3.7, 0.4)
	var me := func() -> Vector3: return cam.global_position
	var tray := UP + Vector3(0, 0.1, 0)
	var set_at := UP + Vector3(0.7, 1.6, 0.39)
	ok.gaze = [[0.0, tray, 0.0], [3.9, tray, 1.0], [renn + 0.5, set_at, 0.9], [e + 0.5, tray, 1.0], [e + 1.9, me, 1.0], [reach + 0.15, me, 0.0],
		[reach + 2.1, me, 1.0], [_hale + 0.6, set_at + Vector3(0, 0, -0.6), 0.6], [_hale + 1.6, UP + Vector3(-0.6, 1.5, -2), 1.0]]
	var eye := UP + Vector3(-0.98, 1.26, 0.02)
	path = [[0.0, eye], [e, eye + Vector3(0.05, -0.02, 0)], [_off, eye + Vector3(0, 0.03, 0)], [_hale + 0.9, eye + Vector3(0.05, 0, 0)],
		[_hale + 2.1, UP + Vector3(-0.32, 1.52, -0.45)], [_hale + 4.9, UP + Vector3(-0.02, 1.56, -3.5)], [length, UP + Vector3(0.0, 1.54, -4.0)]]
	var his := func() -> Vector3: return ok.bone("Head")
	look = [[0.0, tray + Vector3(0.0, 0, 0.0), 38.0], [3.2, func() -> Vector3: return (his.call() as Vector3) + Vector3(0, -0.16, 0), 46.0], [renn + 0.7, set_at + Vector3(0, -0.2, -0.16), 48.0],
		[e + 0.4, tray + Vector3(0.04, 0.02, 0), 40.0], [e + 1.8, func() -> Vector3: return (his.call() as Vector3) + Vector3(0, -0.06, 0), 40.0],
		[reach + 0.7, func() -> Vector3: return (his.call() as Vector3).lerp(set_at, 0.45), 48.0], [_off + 1.0, func() -> Vector3: return (his.call() as Vector3) + Vector3(0, -0.08, 0), 40.0],
		[_hale + 1.3, UP + Vector3(0.0, 1.4, -6.0), 58.0], [_hale + 4.2, UP + Vector3(0.1, 1.42, -9.0), 58.0], [h + 0.3, UP + Vector3(-0.2, 1.2, -17.0), 50.0]]
	carry = [[0.0, 2.0]]
	quick = 1.0
	beats = {"renn": renn, "said": e, "reach": reach, "off": _off, "hale": _hale, "done": h, "jolt": _jolt, "end": length}


## What the pilots see: it came down across the plain and has been burning
## since. A model, twenty metres off.
func _ahead() -> void:
	var sh := Shader.new()
	sh.code = SMOKE
	_smoke.shader = sh
	_smoke.set_shader_parameter("cloud", ship.glass.get_shader_parameter("cloud"))
	var air := Color(0.20, 0.115, 0.095)
	_hulk = Leviathan.build(stage, true)
	_hulk.far_off(air, 0.30)
	_hulk.scale = Vector3.ONE * 0.034
	_hulk.position = UP + Vector3(0.7, 0.42, -17.5)
	_hulk.rotation = Vector3(-0.10, 2.36, -0.13)   # nose down and to the left, on its belly
	var flat := MeshInstance3D.new()
	var disc := PlaneMesh.new()
	disc.size = Vector2(90, 40)
	flat.mesh = disc
	var dirt := ShaderMaterial.new()
	var soil := Shader.new()
	soil.code = PLAIN
	dirt.shader = soil
	dirt.set_shader_parameter("cloud", ship.glass.get_shader_parameter("cloud"))
	flat.material_override = dirt
	stage.add_child(flat)
	flat.position = UP + Vector3(0, -0.1, -28.0)
	for f: Array in [[-3.2, -17.0, 0.5], [1.0, -16.6, 0.35], [3.9, -18.0, 0.6], [6.0, -21.0, 0.4], [-6.0, -21.0, 0.3]]:   # fires round it, and their smoke
		var at := UP + Vector3(f[0], 0.02, f[1])
		Dropship.soft(stage, at, Color(1.0, 0.42, 0.12), 3.0, f[2])
		var plume := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(1.6, 6.5)
		plume.mesh = q
		plume.material_override = _smoke
		plume.position = at + Vector3(0.75, 3.2, -0.1)
		stage.add_child(plume)
	var back := lamp(UP + Vector3(9.0, 7.0, -30.0), _hulk.position, Color(1.0, 0.6, 0.4), 9.0, 50.0, 21.0)
	back.spot_attenuation = 0.3
	var front := lamp(UP + Vector3(-7.0, 1.0, -9.0), _hulk.position, Color(1.0, 0.5, 0.3), 1.6, 50.0, 40.0)
	front.spot_attenuation = 0.3


const PLAIN := """
shader_type spatial;
render_mode unshaded, fog_disabled;
// Burnt ground by night, lit from low down where it burns.
uniform sampler2D cloud : repeat_enable, filter_linear_mipmap;
varying vec3 at;
void vertex() { at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float a = texture(cloud, at.xz * vec2(0.05, 0.16)).r;
	float b = texture(cloud, at.xz * vec2(0.4, 1.1)).r;
	float rough = smoothstep(0.35, 0.75, a * 0.6 + b * 0.4);
	float near = exp(-length((at.xz - vec2(0.4, -17.2)) * vec2(0.16, 0.36)));
	float far = smoothstep(-24.0, -46.0, at.z);
	ALBEDO = mix(vec3(0.014, 0.010, 0.011), vec3(0.040, 0.026, 0.023), rough) + vec3(0.42, 0.12, 0.03) * near * (0.3 + rough) + vec3(0.12, 0.055, 0.036) * far;
}
"""

const SMOKE := """
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, depth_draw_never;
uniform sampler2D cloud : repeat_enable, filter_linear_mipmap;
void fragment() {
	vec2 p = UV;   // up from a point, leaning and widening
	float up = 1.0 - p.y;
	float mid = 0.12 + 0.62 * up * up;
	float wide = 0.05 + 0.26 * up;
	float n = texture(cloud, vec2(p.x * 0.35, p.y * 0.5 + TIME * 0.012)).r;
	float d = smoothstep(1.0, 0.1, abs(p.x - mid + (n - 0.5) * 0.25) / wide);
	ALBEDO = mix(vec3(0.20, 0.07, 0.03), vec3(0.045, 0.034, 0.038), smoothstep(0.0, 0.22, up));
	ALPHA = d * smoothstep(0.25, 0.65, n + 0.2) * smoothstep(1.0, 0.55, up) * 0.85;
}
"""
var _smoke := ShaderMaterial.new()


func _step(dt: float) -> void:
	super(dt)
	# they wake as it gets nearer, and all at once when it has seen the ship
	var awake := 0.35 + 0.35 * smoothstep(0.0, _off, t) + 0.6 * smoothstep(_hale, _jolt, t)
	keys.stir(t, awake, 1.25)
	var sway := Vector3(sin(t * 0.9) * 0.006, sin(t * 1.7) * 0.004, 0)
	cam.h_offset = sway.x
	cam.v_offset = sway.y
	ship.alarm.light_energy = 2.2 * maxf(sin((t - _jolt) * 7.0), 0.0) if t > _jolt else 0.0
	for l in ship.lamps:
		if not l.has_meta("full"):
			l.set_meta("full", l.light_energy)
		var dip := 0.35 + 0.65 * absf(sin(t * 31.0) * sin(t * 17.0)) if t > _jolt and t < _jolt + 0.7 else 1.0
		l.light_energy = float(l.get_meta("full")) * dip
