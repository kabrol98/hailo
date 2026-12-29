extends Node3D
## The Hulk from outside: a living ship four hundred metres long, plated like a
## seed, its roots trailing under it. Nose along -Z. `scale` it down for a
## model seen through a window.

const LONG := 420.0
const RINGS := 150
const SIDES := 56

const SKIN := """
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform sampler2D hide : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D plate : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform vec3 dark : source_color = vec3(0.13, 0.075, 0.09);
uniform vec3 pale : source_color = vec3(0.42, 0.31, 0.30);
uniform vec3 blood : source_color = vec3(0.85, 0.22, 0.6);
uniform vec3 air : source_color = vec3(0.3, 0.2, 0.2);
// how much of the air between shows, for a model seen as if far off
uniform float haze = 0.0;
// 0: dead. 1: lit from inside
uniform float life = 1.0;
varying vec3 at;
varying vec3 out_of;
void vertex() {
	at = VERTEX;
	out_of = NORMAL;
}
void fragment() {
	// UV.x round it, UV.y along it in plates; COLOR.r the step of a plate, COLOR.g a vent
	vec2 p = vec2(UV.x * 26.0, UV.y * 3.0);
	float cut = texture(plate, p * vec2(0.5, 1.0)).r;
	float big = texture(grain, at.zy * 0.006).r;
	float fine = texture(hide, p * 1.3).r;
	float edge = smoothstep(0.80, 1.0, COLOR.r);
	vec3 c = mix(dark, pale, clamp(edge * 0.8 + (big - 0.5) * 0.7 + (fine - 0.4) * 0.5, 0.0, 1.0));
	float under = smoothstep(0.08, 0.0, COLOR.r);
	c *= mix(1.0, 0.35, under);
	c *= 0.7 + 0.6 * cut;
	float beat = 0.55 + 0.45 * sin(TIME * 1.6 - at.z * 0.02);
	float vent = pow(COLOR.g, 2.5);
	ALBEDO = mix(c, vec3(0.0), haze * 0.6) * (1.0 - vent);
	ROUGHNESS = mix(0.42, 0.75, big);
	SPECULAR = 0.5 * (1.0 - haze);
	EMISSION = blood * (vent * 5.0 + under * 0.5 * smoothstep(0.5, 0.75, big)) * beat * life * (1.0 - 0.5 * haze) + air * haze;
}
"""

## The inside of it, seen through the wound: black, with fire in the seams.
const EMBERS := """
shader_type spatial;
render_mode unshaded, fog_disabled;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
varying vec3 at;
void vertex() { at = VERTEX; }
void fragment() {
	float a = texture(grain, at.zy * 0.33 + vec2(0.0, TIME * 0.01)).r;
	float b = texture(grain, at.yz * 0.9 + vec2(TIME * 0.02, 0.0)).r;
	float seam = 1.0 - smoothstep(0.0, 0.10, abs(a - 0.5));
	float deep = smoothstep(1.0, 0.2, length(at.yz * vec2(1.3, 1.25)));
	float hot = (seam * 0.9 + smoothstep(0.55, 0.8, b) * 0.6) * deep * (0.85 + 0.15 * sin(TIME * 7.0 + a * 20.0));
	ALBEDO = vec3(0.010, 0.004, 0.004) + vec3(1.0, 0.27, 0.06) * hot * 2.4 + vec3(1.0, 0.8, 0.4) * pow(hot, 3.0) * 1.5;
}
"""

var skin: ShaderMaterial
var _rng := RandomNumberGenerator.new()


static func build(parent: Node, wounded := false) -> Node3D:
	var l: Node3D = load("res://scripts/cutscene/leviathan.gd").new()
	l.name = "Leviathan"
	parent.add_child(l)
	l._make(wounded)
	return l


## Half width, half height and how far the middle hangs, along it (0 nose .. 1 tail).
func _girth(u: float) -> Vector3:
	var fat := pow(sin(PI * pow(u, 0.72)), 0.62)
	var wide := 58.0 * fat + 2.0
	var high := 40.0 * pow(sin(PI * pow(u, 0.66)), 0.7) + 2.0
	return Vector3(wide * (1.0 + 0.12 * sin(u * 9.0)), high, -10.0 * sin(PI * u) + 16.0 * u * u)


func _skin_at(u: float, a: float, lift := 0.0) -> Vector3:
	var g := _girth(u)
	var x := cos(a)
	var y := sin(a)
	# a keel along the back, flat flanks, a soft belly
	var ridge := 1.0 + 0.22 * pow(maxf(y, 0.0), 10.0) + 0.05 * sin(a * 9.0) * (0.5 + 0.5 * y)
	var r := Vector3(signf(x) * pow(absf(x), 0.86) * g.x, signf(y) * pow(absf(y), 1.05) * g.y * (1.0 if y > 0.0 else 0.72), 0) * ridge
	return r * (1.0 + lift) + Vector3(0, g.z, (u - 0.5) * LONG)


func _make(wounded: bool) -> void:
	_rng.seed = 99
	skin = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = SKIN
	skin.shader = sh
	skin.set_shader_parameter("hide", load("res://assets/environment/cuticle.png"))
	skin.set_shader_parameter("plate", load("res://assets/environment/scutes.png"))
	var noise := NoiseTexture2D.new()
	var fast := FastNoiseLite.new()
	fast.seed = 8
	fast.frequency = 0.012
	noise.noise = fast
	noise.seamless = true
	skin.set_shader_parameter("grain", noise)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_body(st, wounded)
	_crest(st)
	_roots(st)
	st.generate_normals()
	st.generate_tangents()
	var m := MeshInstance3D.new()
	m.mesh = st.commit()
	m.material_override = skin
	m.extra_cull_margin = 100.0
	add_child(m)
	if wounded:
		_wound()


const PLATES := 19.0


func _body(st: SurfaceTool, wounded: bool) -> void:
	var grid: Array = []
	for i in RINGS + 1:
		var u := float(i) / RINGS
		var row: Array = []
		for j in SIDES:
			var a := TAU * j / SIDES
			# plates that overlap towards the tail, staggered from one row to the next
			var lane := floorf(float(j) / 4.0)
			var f := fposmod(u * PLATES + 0.5 * fposmod(lane, 2.0) + 0.13 * sin(lane * 5.1), 1.0)
			var lift := 0.085 * f * f * smoothstep(0.02, 0.12, u) * (0.45 + 0.55 * absf(sin(a)))
			var p := _skin_at(u, a, lift - 0.02)
			var vent := 0.0
			var gone := false
			if wounded:
				var h := Vector2((u - 0.36) * LONG / 46.0, (p.y - 6.0) / 25.0)
				gone = p.x < 0.0 and h.length() < 0.55 + 0.5 * _tear(atan2(h.y, h.x))
			row.append([p, Color(f, vent, 0), Vector2(float(j) / SIDES, u * PLATES), gone])
		grid.append(row)
	for i in RINGS:
		for j in SIDES:
			var k := (j + 1) % SIDES
			var q := [grid[i][j], grid[i][k], grid[i + 1][k], grid[i + 1][j]]
			if q[0][3] and q[1][3] and q[2][3]:
				continue
			# a slit of light in some of the seams along the flanks
			var a := TAU * (j + 0.5) / SIDES
			var slit: bool = absf(sin(a) + 0.12) < 0.16 and float(q[0][1].r) > 0.55 and int(i * 7 + j) % 3 != 0 and i > 14 and i < RINGS - 22
			for n: int in [0, 1, 2, 0, 2, 3]:
				var c: Color = q[n][1]
				if slit and n >= 2:   # brightest under the lip of the plate
					c.g = 1.0
				st.set_color(c)
				st.set_uv(q[n][2] + (Vector2(1, 0) if n in [1, 2] and k == 0 else Vector2.ZERO))
				st.add_vertex(q[n][0])


## How far the hole reaches each way: long rips, not a round.
func _tear(a: float) -> float:
	return 0.5 + 0.32 * sin(a * 3.0 + 0.7) + 0.24 * sin(a * 7.0 + 2.1) + 0.14 * sin(a * 13.0)


## A tapering horn or root through `pts`.
func _limb(st: SurfaceTool, pts: Array, thick: float, sides := 7) -> void:
	var rows: Array = []
	for i in pts.size():
		var ahead: Vector3 = ((pts[mini(i + 1, pts.size() - 1)] as Vector3) - (pts[maxi(i - 1, 0)] as Vector3)).normalized()
		var s := ahead.cross(Vector3.UP if absf(ahead.y) < 0.9 else Vector3.RIGHT).normalized()
		var t := s.cross(ahead)
		var r := thick * pow(1.0 - float(i) / (pts.size() - 0.6), 0.8)
		var row: Array = []
		for j in sides:
			var a := TAU * j / sides
			row.append((pts[i] as Vector3) + (s * cos(a) + t * sin(a)) * r)
		rows.append(row)
	for i in pts.size() - 1:
		for j in sides:
			var k := (j + 1) % sides
			var q := [rows[i][j], rows[i][k], rows[i + 1][k], rows[i + 1][j]]
			for n: int in [0, 2, 1, 0, 3, 2]:
				st.set_color(Color(0.45 + 0.5 * float(i) / pts.size(), 0, 0))
				st.set_uv(Vector2(float(j) / sides * 0.2, i * 0.3))
				st.add_vertex(q[n])


func _crest(st: SurfaceTool) -> void:
	for i in 46:
		var u := 0.07 + 0.88 * i / 46.0
		for side: float in ([0.0] if i % 2 else [-1.0, 1.0]):
			var a := PI * 0.5 + side * _rng.randf_range(0.28, 0.62)
			var root := _skin_at(u, a, -0.05)
			var out := (root - Vector3(0, _girth(u).z, root.z)).normalized()
			var tall := (18.0 + 26.0 * sin(PI * u)) * _rng.randf_range(0.6, 1.25) * (1.25 if side == 0.0 else 0.75)
			var pts: Array = []
			for k in 7:
				var f := k / 6.0
				pts.append(root + out * tall * f + Vector3(0, 0, tall * 0.75 * f * f))
			_limb(st, pts, tall * 0.11)


func _roots(st: SurfaceTool) -> void:
	for i in 64:
		var u := _rng.randf_range(0.12, 0.93)
		var a := -PI * 0.5 + _rng.randf_range(-0.95, 0.95)
		var at := _skin_at(u, a, -0.06)
		var long := _rng.randf_range(35.0, 120.0) * (0.5 + sin(PI * u))
		var pts: Array = [at]
		var way := Vector3(_rng.randf_range(-0.3, 0.3), -1.0, 0.25)
		for k in 11:
			way += Vector3(_rng.randf_range(-0.28, 0.28), _rng.randf_range(-0.1, 0.22), _rng.randf_range(0.0, 0.3))
			at += way.normalized() * long / 11.0
			pts.append(at)
		_limb(st, pts, _rng.randf_range(1.6, 5.0), 6)


## A hole you could fly into, with fire a long way in.
func _wound() -> void:
	var g := _girth(0.36)
	var hot := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = EMBERS
	hot.shader = sh
	hot.set_shader_parameter("grain", skin.get_shader_parameter("grain"))
	var m := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = 1.0
	s.height = 2.0
	m.mesh = s
	m.material_override = hot
	m.scale = Vector3(20, 27, 50)
	m.position = Vector3(-g.x * 0.36, g.z + 2.0, -0.14 * LONG)
	add_child(m)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 9:   # broken ribs across it
		var z := -0.14 * LONG + (i - 4) * 7.5
		var pts: Array = []
		var short := _rng.randf_range(0.45, 1.0)
		for k in 7:
			var a := PI + 0.62 - 1.2 * short * k / 6.0
			pts.append(Vector3(cos(a) * g.x * 0.93, sin(a) * g.y * 0.9 + g.z, z + 2.0 * k))
		_limb(st, pts, 2.2)
	st.generate_normals()
	st.generate_tangents()
	var ribs := MeshInstance3D.new()
	ribs.mesh = st.commit()
	ribs.material_override = skin
	add_child(ribs)


## As a model behind a window: no fog of the world's, a tint of its own.
func far_off(air: Color, haze: float) -> void:
	skin.shader = skin.shader.duplicate()
	(skin.shader as Shader).code = SKIN.replace("specular_schlick_ggx;", "specular_schlick_ggx, fog_disabled;")
	skin.set_shader_parameter("air", air)
	skin.set_shader_parameter("haze", haze)
