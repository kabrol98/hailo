extends Node3D
## A city being fought over, from a roof: tracer climbing out of the streets,
## flashes behind the blocks, and things that come down out of the cloud.

const Dropship = preload("res://scripts/cutscene/dropship.gd")

## [where it is, heading, when its bursts start, how long they last, how long between]
var guns: Array = []
## When they stop, one after another.
var cease := INF
var _rounds: Array = []
var _flash: Array = []
var _fall: Array = []
var _rng := RandomNumberGenerator.new()


static func build(parent: Node, seed_value := 3) -> Node3D:
	var g: Node3D = load("res://scripts/cutscene/gunfire.gd").new()
	g.name = "Gunfire"
	parent.add_child(g)
	g._rng.seed = seed_value
	return g


func gun(at: Vector3, heading: float, start: float, burst := 1.6, rest := 1.4) -> void:
	guns.append([at, heading, start, burst, rest, _rng.randf() * TAU])


## A flash behind the roofs, and a glow that dies away.
func flash(at: Vector3, when: float, size := 26.0, c := Color(1.0, 0.62, 0.3)) -> void:
	var m := Dropship.glow(self, at, c, 0.0, size * 2.0)
	var l := OmniLight3D.new()
	l.light_color = c
	l.omni_range = size * 2.6
	l.position = at + Vector3.UP * 6.0
	l.light_energy = 0.0
	add_child(l)
	_flash.append([m, when, c, l])


## A pod: a violet streak that ends behind the skyline.
func pod(from: Vector3, to: Vector3, when: float, dur := 2.6) -> void:
	var m := _streak(Color(0.9, 0.4, 1.0), 5.0, Vector3(1.0, 1.0, 34.0))
	_fall.append([m, from, to, when, dur])
	flash(to + Vector3.UP * 4.0, when + dur, 20.0, Color(0.85, 0.4, 1.0))


## A block that has been burning for hours: its light on the cloud and the
## smoke, and the smoke going up out of it.
func blaze(at: Vector3, size := 70.0, lean := 0.35) -> MeshInstance3D:
	_glow.append([Dropship.glow(self, at, Color(1.0, 0.36, 0.1), 0.30, size * 2.2), _rng.randf() * TAU])
	var m := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(size * 1.5, size * 2.6)
	q.center_offset = Vector3(size * 0.2, size * 1.2, 0)
	m.mesh = q
	if _smoke == null:
		_smoke = ShaderMaterial.new()
		_smoke.shader = Shader.new()
		_smoke.shader.code = SMOKE
		var n := FastNoiseLite.new()
		n.seed = 11
		n.frequency = 0.012
		var tex := NoiseTexture2D.new()
		tex.seamless = true
		tex.noise = n
		_smoke.set_shader_parameter("cloud", tex)
	m.material_override = _smoke
	m.set_instance_shader_parameter("lean", lean)
	m.set_instance_shader_parameter("off", _rng.randf() * 9.0)
	m.position = at
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(m)
	return m


const SMOKE := """
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, depth_draw_never;
uniform sampler2D cloud : repeat_enable, filter_linear_mipmap;
instance uniform float lean = 0.3;
instance uniform float off = 0.0;
instance uniform float grown = 1.0;
void vertex() {
	VERTEX *= grown;   // turned to face you, but upright
	vec3 back = normalize(vec3(INV_VIEW_MATRIX[2].x, 0.0, INV_VIEW_MATRIX[2].z));
	mat4 m = mat4(vec4(normalize(cross(vec3(0.0, 1.0, 0.0), back)), 0.0), vec4(0.0, 1.0, 0.0, 0.0), vec4(back, 0.0), MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = VIEW_MATRIX * m;
}
void fragment() {
	float up = 1.0 - UV.y;
	float mid = 0.34 + lean * up * up;
	float wide = 0.07 + 0.24 * up;
	float n = texture(cloud, vec2(UV.x * 0.8 + off, UV.y * 1.1 + TIME * 0.010)).r;
	float k = texture(cloud, vec2(UV.x * 2.3 + off, UV.y * 2.9 + TIME * 0.022)).r;
	float d = smoothstep(1.0, 0.15, abs(UV.x - mid + (n - 0.5) * 0.3) / wide);
	float lit = exp(-up * 5.0) * (0.4 + k);
	ALBEDO = vec3(0.020, 0.020, 0.026) + vec3(0.62, 0.17, 0.04) * lit;
	ALPHA = d * smoothstep(0.2, 0.6, n * 0.6 + k * 0.5) * smoothstep(1.0, 0.5, up) * smoothstep(0.0, 0.06, up) * 0.9;
}
"""
var _smoke: ShaderMaterial
var _glow: Array = []


func _streak(c: Color, energy: float, size: Vector3) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	m.mesh = b
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = c * energy
	mat.disable_fog = true
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.visible = false
	add_child(m)
	return m


const EVERY := 0.11
const FAST := 190.0
const LIFE := 2.4


func act(t: float) -> void:
	var used := 0
	for i in guns.size():
		var g: Array = guns[i]
		var stops := cease + 0.45 * i
		var since: float = t - float(g[2])
		var cycle: float = float(g[3]) + float(g[4])
		# every round still in the air
		var k := floori((since - LIFE) / EVERY)
		while k * EVERY <= since:
			var fired := k * EVERY
			k += 1
			if fired < 0.0 or fired > stops or fposmod(fired, cycle) > float(g[3]):
				continue
			var u := since - fired
			if u > LIFE or u < 0.0:
				continue
			var way := Vector3(sin(float(g[1]) + 0.22 * sin(fired * 0.7 + float(g[5]))), 0.62 + 0.16 * sin(fired * 0.9 + float(g[5]) * 2.0), -cos(float(g[1]) + 0.22 * sin(fired * 0.7 + float(g[5])))).normalized()
			if used >= _rounds.size():
				_rounds.append(_streak(Color(1.0, 0.42, 0.13), 3.2, Vector3(0.3, 0.3, 8.0)))
			var m: MeshInstance3D = _rounds[used]
			used += 1
			var at: Vector3 = (g[0] as Vector3) + way * FAST * u + Vector3.DOWN * 4.9 * u * u
			m.visible = true
			m.look_at_from_position(at, at + way * FAST + Vector3.DOWN * 9.8 * u, Vector3.RIGHT)
	for i in range(used, _rounds.size()):
		_rounds[i].visible = false
	for f: Array in _flash:
		var u: float = t - float(f[1])
		var e := 0.0 if u < 0.0 else exp(-u * 2.4) * (0.75 + 0.25 * sin(u * 40.0))
		var c: Color = f[2]
		(f[0].material_override as StandardMaterial3D).albedo_color = c * 1.9 * e
		f[0].visible = e > 0.004
		f[3].light_energy = 9.0 * e
	for g: Array in _glow:
		var w: float = g[1]
		g[0].scale = Vector3.ONE * (1.0 + 0.035 * sin(t * 3.1 + w) + 0.025 * sin(t * 7.7 + w * 3.0))
	for p: Array in _fall:
		var u: float = (t - float(p[3])) / float(p[4])
		p[0].visible = u > 0.0 and u < 1.0
		if p[0].visible:
			var at := (p[1] as Vector3).lerp(p[2], u)
			p[0].look_at_from_position(at, at + (p[2] as Vector3) - (p[1] as Vector3))
