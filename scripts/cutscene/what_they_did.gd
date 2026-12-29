extends "res://scripts/cutscene/eyes.gd"
## The top of the Frost Array. What Santos left on a cracked screen: wheat
## standing in snow. Then the thing they took the seed from is still sending,
## and something that isn't in the ice sends back. Command knew. Through the
## broken roof one of the stars is moving.

const LINES := [
	"DR. SANTOS: Eleven bad harvests, and then this. One gram of it, and the ground just woke up.",
	"DR. SANTOS: We should have asked what it was. We asked how much more we could cut.",
	"DR. OSEI: That's not an echo. Something answered.",
	"OKAFOR: Director. Did you know?",
	"COMMAND: Forty thousand people ate this winter, Sergeant. Yes. I knew.",
]
const Civilian = preload("res://scripts/cutscene/civilian.gd")
const Dropship = preload("res://scripts/cutscene/dropship.gd")
const IceStation = preload("res://scripts/environment/ice_station.gd")

## Where the screen stands, in the station's own metres, and its size.
const AT := Vector3(8.5, 1.52, 11.5)
const WIDE := Vector2(1.86, 1.05)
const EVERY := 1.7
## Across the screen in this many seconds.
const SWEEP := 5.2

const SCREEN := """
shader_type spatial;
render_mode unshaded, fog_disabled;
uniform sampler2D footage : source_color, filter_linear;
uniform float now = 0.0;
uniform float pulse_from = 1000.0;
uniform float answer_from = 1000.0;
uniform float every = 1.7;
uniform float sweep = 5.2;
uniform float on = 1.0;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
vec2 hash2(vec2 p) { return vec2(hash(p), hash(p + 19.7)); }
float rough(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
float cracks(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p);
	float a = 9.0; float b = 9.0;
	for (int x = -1; x <= 1; x++) for (int y = -1; y <= 1; y++) {
		vec2 g = vec2(float(x), float(y));
		float d = length(g + hash2(i + g) - f);
		if (d < a) { b = a; a = d; } else if (d < b) { b = d; }
	}
	return b - a;
}
// one heartbeat, `u` seconds after it starts
float beat(float u) {
	float v = 0.10 * exp(-pow((u - 0.10) * 26.0, 2.0));
	v -= 0.14 * exp(-pow((u - 0.225) * 70.0, 2.0));
	v += 1.00 * exp(-pow((u - 0.26) * 62.0, 2.0));
	v -= 0.30 * exp(-pow((u - 0.30) * 60.0, 2.0));
	v += 0.20 * exp(-pow((u - 0.47) * 15.0, 2.0));
	return v;
}
float slow(float u) {
	float v = 1.15 * exp(-pow((u - 0.30) * 13.0, 2.0));
	v -= 0.55 * exp(-pow((u - 0.50) * 14.0, 2.0));
	v += 0.35 * exp(-pow((u - 0.74) * 9.0, 2.0));
	return v;
}
float lane(float when, float from, bool other) {
	if (when < from) { return 0.0; }
	float u = mod(when - from, every);
	return other ? slow(u) : beat(u);
}
void fragment() {
	vec2 uv = UV;
	vec3 c;
	if (now < pulse_from) {
		float tear = step(0.985, hash(vec2(floor(uv.y * 22.0), floor(now * 14.0)))) * 0.05;
		float cut = smoothstep(pulse_from - 0.55, pulse_from - 0.05, now);
		tear += cut * (hash(vec2(floor(uv.y * 40.0), floor(now * 30.0))) - 0.5) * 0.5;
		c = vec3(texture(footage, uv + vec2(tear + 0.0015, 0.0)).r, texture(footage, uv + vec2(tear, 0.0)).g, texture(footage, uv + vec2(tear - 0.0015, 0.0)).b);
		c = pow(c, vec3(1.9)) * vec3(0.66, 0.62, 0.56);
		c *= 1.0 + 0.10 * hash(floor(uv * vec2(320.0, 180.0)) + floor(now * 24.0));
		c = mix(c, vec3(0.7) * hash(floor(uv * vec2(200.0, 110.0)) + floor(now * 30.0)), cut * 0.6);
	} else {
		float t = now - pulse_from;
		float head = fract(t / sweep);
		float back = head - uv.x;
		if (back < 0.0) { back += 1.0; }
		float when = now - back * sweep;
		float step_ = 0.0014;
		float px = 0.0;
		c = vec3(0.004, 0.012, 0.012);
		vec2 g = abs(fract(uv * vec2(26.0, 14.6)) - 0.5);
		c += vec3(0.0, 0.028, 0.026) * smoothstep(0.47, 0.5, max(g.x, g.y));
		float seen = when > pulse_from ? pow(1.0 - back, 0.55) : 0.0;
		for (int k = 0; k < 2; k++) {
			bool other = k == 1;
			float from = other ? answer_from : pulse_from + 0.5;
			float mid = other ? 0.70 : 0.32;
			float tall = other ? 0.20 : 0.155;
			float y0 = mid - tall * lane(when, from, other);
			float y1 = mid - tall * lane(when + step_ * sweep, from, other);
			float lo = min(y0, y1); float hi = max(y0, y1);
			float off = max(max(lo - uv.y, uv.y - hi), 0.0);
			float line = smoothstep(0.0075, 0.0018, off) + 0.22 * exp(-off * 60.0);
			vec3 tint = other ? (when > answer_from ? vec3(1.0, 0.16, 0.55) : vec3(0.30, 0.07, 0.17)) : vec3(0.25, 1.0, 0.72);
			c += tint * line * seen * (other && when > answer_from ? 1.7 : 1.15);
		}
	}
	c *= 0.86 + 0.14 * sin(uv.y * 720.0);
	c *= 0.97 + 0.03 * sin(now * 47.0);
	c *= on;
	// a blow low on the right: rays from it, a dead corner, bright splinters
	vec2 hit = (uv - vec2(0.86, 0.80)) * vec2(1.77, 1.0);
	float r = length(hit);
	float ang = atan(hit.y, hit.x);
	float wob = 0.10 * sin(r * 17.0) + 0.05 * sin(r * 43.0);
	float ray = abs(sin(ang * 3.5 + wob * 2.0 + 0.6));
	float split = smoothstep(0.012 / max(r, 0.05), 0.0, ray) * smoothstep(1.25, 0.2, r);
	float web = smoothstep(0.05, 0.0, cracks(uv * vec2(9.0, 5.0) + 3.0)) * smoothstep(0.42, 0.06, r);
	// the panel has bled out from the blow to the corner, in a ragged edge
	float bled = (uv.x - 0.80) * 0.9 + (uv.y - 0.80) * 1.1 + (rough(uv * 9.0) - 0.5) * 0.16 + (rough(uv * 31.0) - 0.5) * 0.05;
	float dead = smoothstep(0.055, 0.085, bled);
	c *= 1.0 - dead;
	c = mix(c, c * 1.5 + vec3(0.10, 0.12, 0.13) * on, clamp(split + web, 0.0, 1.0) * 0.7);
	ALBEDO = c * 1.35;
}
"""

const WHEAT := """
shader_type spatial;
render_mode cull_disabled;
uniform float now = 0.0;
varying float s;
varying float own;
void vertex() {
	vec3 foot = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	own = fract(sin(dot(foot.xz, vec2(12.9898, 78.233))) * 43758.5);
	s = VERTEX.y;
	float wind = 0.16 + sin(now * 1.5 - foot.x * 0.55 + foot.z * 0.2) * 0.15 + sin(now * 4.1 + own * 6.0) * 0.03;
	VERTEX.x += wind * s * s;
	VERTEX.y -= 0.35 * wind * wind * s;
}
void fragment() {
	vec3 stalk = mix(vec3(0.36, 0.30, 0.10), vec3(0.78, 0.52, 0.16), smoothstep(0.1, 0.8, s));
	ALBEDO = stalk * (0.75 + 0.5 * own);
	BACKLIGHT = vec3(0.6, 0.38, 0.10) * s;
	ROUGHNESS = 0.75;
}
"""

var _base := Vector3.ZERO
var _ok: Node3D
var _screen: ShaderMaterial
var _wheat: ShaderMaterial
var _film: SubViewport
var _film_cam: Camera3D
var _farmer: Node3D
var _glow: SpotLight3D
var _pulse := 0.0
var _answer := 0.0
var _up := 0.0
var _star: MeshInstance3D
var _star_from := Vector3.ZERO
var _star_to := Vector3.ZERO
## Which way the hole in the dome is from the rail.
var seen := Vector3.UP


func _stage() -> void:
	enter = 0.0
	stride = 0.7
	main.atmosphere.apply_time_of_day("night")
	_base = arena.STATION + Vector3(0, arena.FLOORS[2] - arena.STATION.y, 0)
	score("what_they_did_music", &"Music", 0.0)
	score("what_they_did_sound", &"Effects", 3.0)
	fade_to(1.0, 0.0, 0.02)
	fade_to(0.0, 0.3, 1.9)
	var one := 4.4
	var a := say(one, LINES[0])
	var two := a + 1.0
	var b := say(two, LINES[1])
	_pulse = b + 1.1
	_answer = _pulse + 0.5 + EVERY * 3.0 + 0.62
	var osei := _answer + EVERY * 1.0 + 1.1
	var c := say(osei, LINES[2])
	var ask := c + 1.7
	var d := say(ask, LINES[3])
	var renn := d + 1.5
	var e := say(renn, LINES[4])
	_up = e + 1.2
	length = _up + 11.0
	fade_to(1.0, length - 1.6, length - 0.1)
	beats = {"one": one, "oned": a, "two": two, "twod": b, "pulse": _pulse, "every": EVERY, "answer": _answer, "osei": osei, "oseid": c, "ask": ask, "asked": d, "renn": renn, "rennd": e, "up": _up, "end": length}

	seen = (Vector3(0, 4.6, 0) + Vector3(0.12, 0.86, 0.5) * IceStation.DOME_R - Vector3(5.75, 1.62, 1.6)).normalized()
	_props()
	_footage()
	var eye := Vector3(0, 1.62, 0)
	var seat := _in(Vector3(10.35, 0, 9.55))
	var rail := _in(Vector3(5.75, 0, 1.6))
	path = [[0.0, _in(Vector3(9.7, 0, 3.0)) + eye], [2.6, _in(Vector3(11.0, 0, 5.2)) + eye], [4.8, _in(Vector3(11.6, 0, 7.6)) + eye], [7.2, seat + eye], [_answer, seat + eye], [_answer + 2.6, seat + eye + Vector3(-0.28, -0.04, 0.3)], [ask - 0.4, seat + eye + Vector3(-0.1, 0, 0.1)], [renn + 1.0, seat + eye], [_up + 0.2, seat + eye], [_up + 1.6, _in(Vector3(11.3, 0, 7.4)) + eye], [_up + 3.4, _in(Vector3(9.8, 0, 4.0)) + eye], [_up + 5.4, rail + eye], [length, rail + eye + Vector3(-0.15, 0, -0.05)]]
	_ok = person()
	var his := _in(Vector3(7.55, 0, 9.75))
	var face := _in(AT)
	_ok.way = [[0.0, _in(Vector3(9.4, 0, 6.6)), _in(Vector3(11.4, 0, 9.0))], [1.6, _in(Vector3(10.9, 0, 7.0)), _in(Vector3(11.4, 0, 10.0))], [3.8, _in(Vector3(10.7, 0, 9.7)), _in(Vector3(9.0, 0, 10.0))], [6.0, his, face], [ask - 1.2, his, face], [ask - 0.2, his, _in(Vector3(12.0, 0, 8.2))], [_up, his, _in(Vector3(12.0, 0, 8.2))], [_up + 1.4, his, _in(Vector3(2.0, 0, 1.0))]]
	_ok.cue(0.0, "Walk", 0.0)
	_ok.cue(5.9, "Idle", 0.0, 0.5)
	_ok.cue(ask - 1.3, "Radio", 0.0, 0.6)
	_ok.cue(renn + 0.4, "Idle", 0.0, 0.8)
	var me := func() -> Vector3: return cam.global_position
	var sky := _in(Vector3(-2, 14, -2))
	_ok.gaze = [[0.0, face, 0.6], [ask - 0.8, me, 0.5], [renn + 0.2, face + Vector3(0, -0.8, 0), 1.0], [e - 0.6, me, 0.9], [_up + 0.6, sky, 1.0]]
	var head := func() -> Vector3: return (_ok.bone("Head") as Vector3) + Vector3(0.05, -0.06, 0)
	look = [[0.0, _in(Vector3(9.5, 1.5, 12.0)), 64.0], [2.6, face, 58.0], [6.6, face, 42.0], [two - 0.4, face + Vector3(-0.1, 0.0, 0), 35.0], [_pulse, face, 38.0], [_answer + 0.7, face + Vector3(0, -0.12, 0), 30.0], [c - 0.2, head, 50.0], [renn + 1.8, _in(Vector3(8.6, 1.5, 14.2)), 54.0], [renn + 4.4, head, 48.0], [_up + 0.6, _in(Vector3(10.4, 1.9, 4.0)), 62.0], [_up + 2.8, _in(Vector3(3.0, 4.5, 1.6)), 64.0], [_up + 4.6, func() -> Vector3: return _star.global_position.lerp(_in(Vector3(5.75, 1.62, 1.6)) + seen * 440.0, 0.75), 50.0]]
	carry = [[0.0, 1.0], [3.0, 1.0], [4.4, 2.0], [length, 2.0]]
	quick = 1.0
	# the room goes down so that the screen can be what lights them
	mood([[0.0, 1.0]])
	for n in get_tree().get_nodes_in_group("lamp"):
		if n is Light3D and n.global_position.distance_to(_in(Vector3(8, 2, 8))) < 14.0:
			grade(n, "light_energy", n.light_energy * 0.45)


## The station's own metres to the world's, from the top floor.
func _in(p: Vector3) -> Vector3:
	return _base + p


class Stand extends "res://scripts/field_kit.gd":
	func fill(parent: Node, size: Vector2) -> void:
		var grey := Color("3a4148")
		var dark := Color("171b1f")
		var w := size.x + 0.12
		var h := size.y + 0.12
		frame = Transform3D.IDENTITY
		_plate(Vector3(0, 0, 0.055), Vector3(w, h, 0.09), dark, 0.03, 0, true)
		for s: float in [-1.0, 1.0]:
			_plate(Vector3(s * (w - 0.05) * 0.5, 0, -0.012), Vector3(0.055, h, 0.05), grey, 0.012, 0, true)
			_plate(Vector3(0, s * (h - 0.05) * 0.5, -0.012), Vector3(w, 0.055, 0.05), grey, 0.012, 0, true)
			_plate(Vector3(s * 0.62, -1.02, 0.10), Vector3(0.07, 1.0, 0.07), grey, 0.015, 0, true)
			_plate(Vector3(s * 0.62, -1.48, 0.06), Vector3(0.09, 0.06, 0.78), dark, 0.02, 0, true)
		_plate(Vector3(0, -0.98, 0.10), Vector3(1.3, 0.05, 0.05), grey, 0.01, 0, true)
		var m := MeshInstance3D.new()
		m.mesh = _finish()
		parent.add_child(m)


func _props() -> void:
	var stand := Node3D.new()
	stage.add_child(stand)
	stand.position = _in(AT)
	# it faces whoever comes round the end of the benches
	var to := _in(Vector3(10.6, AT.y, 9.4)) - stand.position
	stand.rotation.y = atan2(-to.x, -to.z)
	Stand.new().fill(stand, WIDE)
	var glass := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = WIDE
	glass.mesh = q
	glass.position = Vector3(0, 0, -0.02)
	glass.rotation.y = PI
	_screen = ShaderMaterial.new()
	_screen.shader = Shader.new()
	_screen.shader.code = SCREEN
	_screen.set_shader_parameter("pulse_from", _pulse)
	_screen.set_shader_parameter("answer_from", _answer)
	_screen.set_shader_parameter("every", EVERY)
	_screen.set_shader_parameter("sweep", SWEEP)
	glass.material_override = _screen
	stand.add_child(glass)
	var ahead := to.normalized()
	_glow = lamp(_in(AT) + ahead * 0.05, _in(AT) + ahead * 3.0 - Vector3.UP * 0.2, Color(1.0, 0.86, 0.62), 2.6, 74.0, 6.5, true)
	# the star that isn't one
	var side: Vector3 = seen.cross(Vector3.UP).normalized()
	_star_from = _in(Vector3(5.75, 1.62, 1.6)) + seen * 440.0 - side * 22.0
	_star_to = _in(Vector3(5.75, 1.62, 1.6)) + seen * 440.0 + side * 74.0
	for i in 34:   # the ones that stay put
		var by := seen.rotated(side, rng.randf_range(-0.42, 0.42)).rotated(seen.cross(side), rng.randf_range(-0.42, 0.42))
		Dropship.glow(stage, _in(Vector3(5.75, 1.62, 1.6)) + by * 460.0, Color(0.86, 0.92, 1.0), rng.randf_range(0.5, 1.6), rng.randf_range(1.6, 3.2))
	_star = Dropship.glow(stage, _star_from, Color(1.0, 0.93, 0.98), 4.0, 6.0)


## Santos's own recording: a trial plot in the snow, and him standing in it.
func _footage() -> void:
	_film = SubViewport.new()
	_film.size = Vector2i(768, 432)
	_film.own_world_3d = true
	_film.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	stage.add_child(_film)
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var tone := ProceduralSkyMaterial.new()
	tone.sky_top_color = Color(0.42, 0.47, 0.52)
	tone.sky_horizon_color = Color(0.70, 0.70, 0.70)
	tone.ground_horizon_color = Color(0.70, 0.70, 0.70)
	tone.ground_bottom_color = Color(0.7, 0.72, 0.76)
	sky.sky_material = tone
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.42
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.fog_enabled = true
	env.fog_light_color = Color(0.68, 0.69, 0.71)
	env.fog_density = 0.012
	_film_cam = Camera3D.new()
	_film_cam.environment = env
	_film_cam.fov = 40.0
	_film.add_child(_film_cam)
	_film_cam.current = true
	var sun := DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.86, 0.66)
	sun.light_energy = 1.05
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 40.0
	_film.add_child(sun)
	sun.look_at_from_position(Vector3.ZERO, Vector3(-0.8, -0.38, 0.5))
	var hills := FastNoiseLite.new()
	hills.seed = 9
	hills.frequency = 0.02
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rise := func(x: float, z: float) -> float:
		return 0.10 * sin(x * 1.3) * sin(z * 0.9) + maxf(-z - 34.0, 0.0) * (0.35 + 0.5 * hills.get_noise_2d(x * 1.4, z))
	for iz in 60:
		for ix in 80:
			var x := (ix - 40) * 3.0
			var z := 8.0 - iz * 3.0
			for q: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, -1), Vector2(0, 0), Vector2(1, -1), Vector2(0, -1)]:
				st.add_vertex(Vector3(x + q.x * 3.0, rise.call(x + q.x * 3.0, z + q.y * 3.0), z + q.y * 3.0))
	st.index()
	st.generate_normals()
	var land := MeshInstance3D.new()
	land.mesh = st.commit()
	var white := StandardMaterial3D.new()
	white.albedo_color = Color(0.92, 0.93, 0.95)
	white.roughness = 0.9
	white.cull_mode = BaseMaterial3D.CULL_DISABLED
	land.material_override = white
	_film.add_child(land)
	# one stalk and its ear
	st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for b in 3:
		var turn := Basis(Vector3.UP, TAU * b / 3.0)
		var keys := [[0.0, 0.007], [0.72, 0.006], [0.76, 0.026], [0.88, 0.030], [1.0, 0.004]]
		for j in keys.size() - 1:
			var u: Array = keys[j]
			var v: Array = keys[j + 1]
			for q: Array in [[u, -1], [u, 1], [v, 1], [u, -1], [v, 1], [v, -1]]:
				st.set_normal(turn * Vector3(0, 0.4, 0.9))
				st.add_vertex(turn * Vector3(float(q[1]) * float(q[0][1]), q[0][0], 0))
		# the beard, and a leaf
		for q: Array in [[Vector3(-0.010, 0.86, 0)], [Vector3(0.010, 0.86, 0)], [Vector3(0.05, 1.14, 0.02)], [Vector3(0, 0.3, 0)], [Vector3(0.0, 0.36, 0.012)], [Vector3(0.20, 0.44, 0.03)]]:
			st.set_normal(turn * Vector3(0, 0.5, 0.85))
			st.add_vertex(turn * (q[0] as Vector3))
	_wheat = ShaderMaterial.new()
	_wheat.shader = Shader.new()
	_wheat.shader.code = WHEAT
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = st.commit()
	mm.instance_count = 6200
	for i in mm.instance_count:
		var x := snappedf(rng.randf_range(-4.6, 4.6), 0.62) + rng.randf_range(-0.07, 0.07)
		var z := rng.randf_range(-13.0, -1.6)
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.82, 1.1)), Vector3(x, rise.call(x, z) - 0.03, z)))
	var crop := MultiMeshInstance3D.new()
	crop.multimesh = mm
	crop.material_override = _wheat
	_film.add_child(crop)
	_farmer = Civilian.build(_film, "elder")
	_farmer.way = [[0.0, Vector3(1.24, 0, -3.4), Vector3(-1.0, 0, -2.0)], [_pulse, Vector3(1.24, 0, -3.4), Vector3(-1.0, 0, -2.0)]]
	_farmer.cue(0.0, "stand", 0.0)
	_farmer.gaze = [[0.0, Vector3(0.6, 0.5, -3.2), 0.8], [7.0, Vector3(0.0, 1.5, 3.0), 0.9], [10.5, Vector3(0.4, 0.6, -3.0), 0.8]]


func _step(dt: float) -> void:
	super(dt)
	_screen.set_shader_parameter("now", t)
	if t < _pulse:
		_farmer.act(t, dt)
		_wheat.set_shader_parameter("now", t)
		_screen.set_shader_parameter("footage", _film.get_texture())
		var hand_held := Vector3(sin(t * 1.1) * 0.03, sin(t * 1.7) * 0.02, 0)
		_film_cam.look_at_from_position(Vector3(-1.5 + t * 0.05, 1.95, 2.9 - t * 0.07) + hand_held, Vector3(0.6 + t * 0.02, 0.72, -5.0) + hand_held * 2.0)
	elif _film.render_target_update_mode != SubViewport.UPDATE_DISABLED:
		_film.render_target_update_mode = SubViewport.UPDATE_DISABLED
	# the light off it: sun on wheat, then green, and red on every answer
	var c := Color(1.0, 0.86, 0.62)
	var e := 2.6 + 0.2 * sin(t * 13.0)
	if t > _pulse:
		c = Color(0.35, 1.0, 0.8)
		e = 0.7 + 0.9 * exp(-fposmod(t - _pulse - 0.76, EVERY) * 5.0)
		if t > _answer:
			var hit := exp(-fposmod(t - _answer - 0.3, EVERY) * 3.2) if t > _answer + 0.3 else 0.0
			c = c.lerp(Color(1.0, 0.18, 0.5), clampf(hit * 1.4, 0.0, 0.9))
			e += 2.4 * hit
	_glow.light_color = c
	_glow.light_energy = e
	var gone := pow(clampf((t - _up - 5.6) / (length - _up - 5.6), 0.0, 1.0), 1.4)
	_star.global_position = _star_from.lerp(_star_to, gone)
	_star.scale = Vector3.ONE * (0.5 + 0.6 * gone)


func _restore() -> void:
	super()
	main.atmosphere._clock_key = ""
	main.atmosphere.apply_clock(campaign.clock.t)
