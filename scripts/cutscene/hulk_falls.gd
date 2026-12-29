extends "res://scripts/cutscene/eyes.gd"
## The Spine dies, and the thing it was steering comes down on Meridian. One
## ship is left, and it is full.

const LINES := [
	"LT. ABARA: It's leaving. Is it leaving?",
	"CPT. HALE: It's blind. It's coming down. Get off that roof. Hold, get off that roof!",
	"LT. ABARA: Go! There's no room, go!",
	"COMMAND: That's it down. Well done, Hold. Bring me the keys.",
]
const Roof = preload("res://scripts/cutscene/roof.gd")
const Dropship = preload("res://scripts/cutscene/dropship.gd")
const Civilian = preload("res://scripts/cutscene/civilian.gd")
const Gunfire = preload("res://scripts/cutscene/gunfire.gd")
const Leviathan = preload("res://scripts/cutscene/leviathan.gd")
const LastFlights = preload("res://scripts/cutscene/last_flights.gd")

const AT := Vector3(0, 36, 150)
const BLUE := Color(0.42, 0.55, 0.85)
const TOWER := Vector3(62, 14, 8)
## Where it comes down.
const GRAVE := Vector3(-370, 0, 120)

var roof: Node3D
var real: Node3D
var ship: Node3D
var fight: Node3D
var hulk: Node3D
var limbs: Array[ShaderMaterial] = []
var _limp := 0.0
var _go := 0.0
var _in := 0.0
var _hit := 0.0
var _sinks: Array = []
var _tilt: Array = []
var _violet: Array[MeshInstance3D] = []
var _town: Array[ShaderMaterial] = []
## Lamps of the city's own: [light, metres from the grave, whether it was on]
var _street: Array = []


func _stage() -> void:
	enter = 0.0
	main.atmosphere.apply_time_of_day("night")
	var env: Environment = main.atmosphere.env
	grade(env, "ambient_light_energy", env.ambient_light_energy * 0.9)
	grade(main.atmosphere.sun, "light_energy", main.atmosphere.sun.light_energy * 0.6)
	mood([[0.0, 1.0]])
	real = main.arena.get("evac_roof")   # the zone's own roof stands aside for the stage's
	if real != null:
		real.visible = false
	roof = Roof.build(stage, AT, main.arena.ROOF_GAPS if real != null else [])
	for l: SpotLight3D in roof.floods.slice(0, 2):
		l.light_color = Color(1.0, 0.80, 0.56)
	ship = Dropship.build(stage, false, true)
	ship.rotation.y = -PI / 2
	fight = Gunfire.build(stage, 5)
	fight.gun(Vector3(150, 14, 30), -0.7, -1.0, 2.0, 0.6)
	fight.gun(Vector3(30, 14, -60), 0.5, -0.6, 1.6, 0.9)
	fight.gun(Vector3(-40, 10, -130), 0.7, -1.4, 1.8, 0.8)
	LastFlights.city_burns(fight, GRAVE)
	_spine()
	hulk = Leviathan.build(stage)
	hulk.scale = Vector3.ONE * 1.25
	_light_it()
	_streets()
	_find_lights()

	score("hulk_falls_music", &"Music", 0.0)
	score("hulk_falls_sound", &"Effects", 3.0)
	fade_to(1.0, 0.0, 0.02)
	fade_to(0.0, 0.2, 1.2)
	_limp = 4.6
	fight.cease = _limp + 0.6
	var ask := 10.4
	var a := say(ask, LINES[0])
	var hale := a + 2.6
	var h := say(hale, LINES[1])
	_go = hale + 3.0
	_in = _go + 3.7
	var shout := maxf(h + 0.5, _in + 0.9)
	var g := say(shout, LINES[2])
	_hit = g + 9.0
	var renn := _hit + 9.4
	var r := say(renn, LINES[3])
	length = r + 3.6
	fade_to(1.0, length - 2.4, length - 0.4)
	_sinks = [[0.0, 480.0], [ask - 2.6, 440.0], [hale, 270.0], [_go, 240.0], [_in, 215.0], [g + 2.0, 170.0], [_hit, 34.0], [_hit + 4.0, 20.0]]
	_tilt = [[0.0, 0.0], [hale, 0.03], [_in, 0.09], [_hit - 1.0, 0.2], [_hit + 2.5, 0.05]]
	at(_limp, func(): shake = 0.5)
	at(_in, func(): _aboard())
	at(_hit + 1.3, func(): shake = 1.25)
	at(_hit + 2.6, func(): shake = 0.8)
	for k in 5:
		fight.flash(GRAVE + Vector3(70 - 10 * k, 30, -190 + 90 * k), _hit - 0.9 + 0.35 * absf(k - 0.6), 240.0, Color(1.0, 0.5, 0.2))

	var eye := Vector3(0, 1.62, 0)
	var spot := AT + Vector3(-9.4, 0, 4.4)
	var floor_in := _ship_at(_in).y + Dropship.HOLD_AT.y
	var inside := Vector3(AT.x + 2.9, floor_in, AT.z + 0.35)
	var edge := AT + Vector3(-0.1, 0, 0.3)
	path = [[0.0, spot + eye], [ask, spot + Vector3(-0.3, 0, 0.1) + eye], [_go, spot + Vector3(-0.5, 0, 0.2) + eye], [_go + 0.5, spot + Vector3(0.4, -0.05, -0.2) + eye], [_go + 2.75, edge + eye],
		[_go + 3.15, edge + Vector3(1.5, 1.35, 0) + eye], [_in, Vector3(inside.x, floor_in + 1.05, inside.z)], [_in + 0.9, inside + eye + Vector3(0.7, 0, 0)], [_in + 2.4, inside + eye + Vector3(-0.35, 0, -0.1)], [_hit, inside + eye + Vector3(-0.6, 0, -0.1)], [length, inside + eye + Vector3(-0.6, 0, -0.1)]]
	var ab := person("Abara", BLUE)
	var hers := AT + Vector3(-7.7, 0, 1.0)
	var west := AT + Vector3(-60, 0, -6)
	var by := AT + Vector3(-2.6, 0, 0.9)
	ab.way = [[0.0, hers, AT + Vector3(30, 0, -60)], [ask - 3.4, hers, AT + Vector3(30, 0, -60)], [ask - 1.6, hers, west], [_go + 0.4, hers, west], [_go + 1.3, hers, by], [_go + 4.0, by, AT + Vector3(8, 0, 0)], [length, by, AT + Vector3(8, 0, 0)]]
	ab.cue(0.0, "Look", 0.0)
	ab.cue(ask - 2.2, "Idle", 0.0, 0.5)
	ab.cue(_go + 1.1, "Run", 0.0, 0.25)
	ab.cue(_go + 3.9, "Idle", 0.5, 0.3)
	ab.cue(shout - 0.2, "Wave", 0.0, 0.3)
	var ok := person()
	var his := AT + Vector3(-7.2, 0, 3.0)
	ok.way = [[0.0, his, AT + Vector3(30, 0, -60)], [ask - 2.4, his, AT + Vector3(30, 0, -60)], [ask - 0.6, his, west + Vector3(0, 0, 14)], [_go - 1.3, his, west + Vector3(0, 0, 14)], [_go - 0.7, his, edge], [_go + 1.5, edge + Vector3(0, 0, -0.7), edge + Vector3(9, 0, -0.7)],
		[_go + 2.0, Vector3(AT.x + 3.4, floor_in - 0.15, AT.z - 0.75), Vector3(AT.x + 20, floor_in, AT.z - 0.75)], [_go + 2.6, Vector3(AT.x + 3.5, floor_in - 0.05, AT.z - 0.95), edge], [_in, Vector3(AT.x + 3.5, floor_in, AT.z - 0.95), edge]]
	ok.cue(0.0, "Hold", 0.0)
	ok.cue(ask - 2.2, "Idle", 0.0, 0.5)
	ok.cue(_go - 0.9, "Run", 0.0, 0.2)
	ok.cue(_go + 2.1, "Help", 0.0, 0.3)
	ok.cue(_in + 0.5, "Idle", 0.0, 0.6)
	var me := func() -> Vector3: return cam.global_position
	var up_there := func() -> Vector3: return hulk.global_position + Vector3(60, 20, 0)
	var her := func() -> Vector3: return ab.bone("Head")
	ab.gaze = [[0.0, TOWER + Vector3.UP * 60.0, 1.0], [ask - 3.0, up_there, 1.0], [ask + 1.0, me, 1.0], [a + 0.6, up_there, 1.0], [_go - 0.6, me, 1.0], [_go + 1.0, me, 0.0], [_in, me, 1.0]]
	ok.gaze = [[0.0, TOWER + Vector3.UP * 60.0, 1.0], [ask - 2.0, up_there, 1.0], [_go - 1.0, up_there, 0.0], [_go + 2.4, me, 1.0], [_in + 1.0, her, 1.0], [g + 1.5, up_there, 1.0]]
	look = [[0.0, TOWER + Vector3(0, 50, 0), 50.0], [_limp + 0.9, TOWER + Vector3(0, 30, 0), 44.0], [ask - 3.0, func() -> Vector3: return (her.call() as Vector3) + Vector3(-0.5, 0.2, 0), 58.0], [ask + 1.4, func() -> Vector3: return (her.call() as Vector3) + Vector3(0, 0.0, 0), 50.0],
		[a + 0.5, func() -> Vector3: return hulk.global_position + Vector3(0, -30, -10), 68.0], [_go - 0.3, AT + Vector3(3.0, 2.2, 0), 70.0], [_go + 2.0, func() -> Vector3: return ship.global_position + Vector3(0, 0.6, -0.3), 72.0],
		[_in + 0.7, func() -> Vector3: return (her.call() as Vector3) + Vector3(0, -0.2, 0), 66.0], [g + 1.6, func() -> Vector3: return (her.call() as Vector3).lerp(hulk.global_position, 0.12), 64.0], [g + 3.4, func() -> Vector3: return hulk.global_position + Vector3(0, -40, 0), 64.0],
		[_hit + 1.9, her, 34.0], [_hit + 7.0, GRAVE + Vector3(0, 60, 0), 62.0]]
	carry = [[0.0, 0.7], [_go, 0.7], [_go + 0.8, 1.6], [length, 2.0]]
	pitch = [[_in - 0.5, 0.0], [_in + 0.12, -0.35], [_in + 0.8, 0.0]]
	quick = 1.15
	_load()
	beats = {"limp": _limp, "ask": ask, "asked": a, "hale": hale, "haled": h, "go": _go, "in": _in, "shout": shout, "shouted": g, "hit": _hit, "renn": renn, "renned": r, "end": length}


## Everybody it could take.
func _load() -> void:
	var stands := [["coat", Vector3(-0.5, 0, 0.5), "stand"], ["cardigan", Vector3(0.35, 0, 0.2), "nervous"], ["sweater", Vector3(0.0, 0, -0.7), "stand"], ["hoodie", Vector3(-0.55, 0, -1.2), "look"], ["blazer", Vector3(0.55, 0, -1.5), "nervous"]]
	var sits := [["jacket", 1.0, 1.3], ["girl", 1.0, 0.75], ["elder", -1.0, 0.9], ["boy", -1.0, -0.2], ["jacket", 1.0, -0.6]]
	for p: Array in stands + sits:
		var c := Civilian.build(ship.inside, p[0])
		people.append(c)
		if p[1] is Vector3:
			c.position = p[1]
			c.rotation.y = PI + rng.randf_range(-0.5, 0.5)   # looking out of the back
			c.cue(0.0, p[2], rng.randf_range(0.0, 5.0))
		else:
			c.position = Vector3(p[1] * 1.08, 0, p[2])
			c.rotation.y = PI / 2 * float(p[1])
			c.cue(0.0, "sit", rng.randf_range(0.0, 3.0))
			c.gaze = [[0.0, func() -> Vector3: return AT + Vector3(-9, 1.5, 0), 0.7]]


## From here on the head and Okafor ride with the ship.
func _aboard() -> void:
	shake = 0.55
	mount = ship
	worldly = true
	var ok: Node3D = people[1]
	ok.way = []
	ok.reparent(ship)


func _ship_at(when: float) -> Vector3:
	var up := maxf(when - _go, 0.0)
	var off := maxf(when - _in - 1.6, 0.0)
	var y := 0.95 + 0.11 * up + minf(0.42 * off * off, 3.4 * off - 6.9 if off > 4.05 else INF)
	var x := 8.0 + 0.36 * maxf(off - 1.0, 0.0) ** 2 if off < 9.0 else 8.0 + 0.36 * 64.0 + 5.76 * (off - 9.0)
	return AT + Vector3(x, y + 0.04 * sin(when * 1.4), 0)


# ---------------------------------------------------------------- the Spine

const LIMB := """
shader_type spatial;
render_mode cull_disabled;
uniform sampler2D hide : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform float bend = 0.4;
uniform float tall = 60.0;
uniform float life = 1.0;
uniform float wild = 1.0;
varying float s;
void vertex() {
	// a cylinder one unit high, curled into an arc and shivering
	s = VERTEX.y + 0.5;
	float k = bend + wild * 0.22 * sin(TIME * 9.0 + s * 9.0);
	k = abs(k) < 0.01 ? 0.01 : k;
	float a = k * s;
	vec2 mid = vec2((1.0 - cos(a)) / k, sin(a) / k) * tall;
	float r = VERTEX.x;
	VERTEX = vec3(mid.x + r * cos(a), mid.y - r * sin(a), VERTEX.z + wild * 1.3 * s * sin(TIME * 13.0 + s * 14.0));
	NORMAL = normalize(vec3(NORMAL.x * cos(a), -NORMAL.x * sin(a), NORMAL.z));
}
void fragment() {
	vec3 h = texture(hide, UV * vec2(2.0, 9.0)).rgb;
	ALBEDO = h * vec3(0.32, 0.18, 0.24);
	ROUGHNESS = 0.6;
	float vein = smoothstep(0.55, 0.9, h.r + 0.25 * sin(UV.x * 25.0));
	EMISSION = vec3(0.9, 0.22, 0.75) * life * (0.12 + 3.4 * vein) * (0.7 + 0.3 * sin(s * 20.0 - TIME * 18.0));
}
"""


func _spine() -> void:
	var sh := Shader.new()
	sh.code = LIMB
	for i in 7:
		var m := MeshInstance3D.new()
		var c := CylinderMesh.new()
		c.top_radius = 0.12
		c.bottom_radius = 4.2 - 0.35 * i
		c.height = 1.0
		c.rings = 60
		c.radial_segments = 14
		m.mesh = c
		var mat := ShaderMaterial.new()
		mat.shader = sh
		mat.set_shader_parameter("hide", load("res://assets/environment/cuticle.png"))
		mat.set_shader_parameter("tall", 96.0 - 7.0 * i)
		m.material_override = mat
		m.extra_cull_margin = 90.0
		stage.add_child(m)
		m.position = TOWER + Vector3(rng.randf_range(-6, 6), 0, rng.randf_range(-6, 6))
		m.rotation.y = TAU * i / 7.0 + 0.4
		limbs.append(mat)
	for y: float in [14.0, 50.0]:
		_violet.append(Dropship.glow(stage, TOWER + Vector3(22, y, -45), Color(0.9, 0.25, 0.8), 0.45, 110.0))


# ---------------------------------------------------------------- the ship

var _on_it: Array[Light3D] = []
var _cloud: Array[MeshInstance3D] = []
var _dust: Array[MeshInstance3D] = []
const ALONE := 1 << 14


## The city's fires on its belly, and its own light on the cloud behind it.
func _light_it() -> void:
	for m: MeshInstance3D in hulk.find_children("*", "MeshInstance3D", true, false):
		m.layers = ALONE
	for d: Array in [[Vector3(-0.55, 0.75, 0.25), Color(1.0, 0.68, 0.52), 0.42], [Vector3(-0.3, -0.5, -0.8), Color(0.5, 0.58, 0.85), 0.9]]:
		var l := DirectionalLight3D.new()
		l.light_color = d[1]
		l.light_cull_mask = ALONE
		l.light_volumetric_fog_energy = 0.0
		l.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
		l.set_meta("full", d[2])
		l.light_energy = 0.0
		stage.add_child(l)
		l.look_at_from_position(Vector3.ZERO, d[0])
		_on_it.append(l)
	for i in 6:
		_cloud.append(Dropship.glow(stage, GRAVE + Vector3(-190, 300, -290 + 116 * i), Color(0.62, 0.27, 0.34), 0.30, 420.0))
	for i in 6:
		var m: MeshInstance3D = fight.blaze(GRAVE + Vector3(80, 4, -230 + 92 * i), 130.0, 0.1 * (i - 2.5))
		m.visible = false
		_dust.append(m)
	for g: Array in fight._glow.slice(-6):
		_after.append(g[0])


var _after: Array = []


## Lamplight standing in the streets, as you see it from above the roofs.
func _streets() -> void:
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	q.orientation = PlaneMesh.FACE_Y
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = q
	var segs: Array = main.arena.open_segments() if main.arena.has_method("open_segments") else []
	mm.instance_count = segs.size() * 3
	for i in segs.size():
		var a := Vector3(segs[i][0].x, 0, segs[i][0].y)
		var b := Vector3(segs[i][1].x, 0, segs[i][1].y)
		var along := (b - a).normalized()
		for k in 3:
			mm.set_instance_transform(i * 3 + k, Transform3D(Basis(along * a.distance_to(b), Vector3.UP, along.cross(Vector3.UP) * 19.0), (a + b) * 0.5 + Vector3.UP * (7.0 + 5.5 * k)))
	var m := MultiMeshInstance3D.new()
	m.multimesh = mm
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = GLOW
	m.material_override = mat
	stage.add_child(m)
	_town.append(mat)


const GLOW := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled;
uniform vec3 cut = vec3(0.0);
varying vec3 world;
void vertex() { world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float across = 1.0 - pow(abs(UV.y - 0.5) * 2.0, 2.0);
	float pools = 0.55 + 0.45 * cos((UV.x - 0.5) * 12.566);
	float on = step(cut.z, distance(floor(world.xz / 22.0) * 22.0, cut.xy));
	ALBEDO = vec3(1.0, 0.58, 0.24) * 0.16 * across * pools * on;
}
"""


# ---------------------------------------------------------------- the power

func _find_lights() -> void:
	for n in main.arena.find_children("*", "GeometryInstance3D", true, false):
		var mats: Array = [n.material_override]
		if n is MeshInstance3D and n.mesh != null:
			for i in n.mesh.get_surface_count():
				mats.append(n.get_active_material(i))
		for m: Variant in mats:
			if m is ShaderMaterial and m.shader != null and m not in _town and "uniform vec3 cut" in m.shader.code:
				_town.append(m)
	for l in main.arena.find_children("*", "Light3D", true, false):
		if not l is DirectionalLight3D:
			_street.append([l, Vector2(l.global_position.x, l.global_position.z).distance_to(Vector2(GRAVE.x, GRAVE.z)), l.visible])


func _dark(reach: float) -> void:
	for m in _town:
		m.set_shader_parameter("cut", Vector3(GRAVE.x, GRAVE.z, reach))
	for l: Array in _street:
		if is_instance_valid(l[0]):
			l[0].visible = l[2] and float(l[1]) > reach
	var here := Vector2(AT.x - GRAVE.x, AT.z - GRAVE.z).length()
	for i in roof.floods.size():
		roof.floods[i].visible = reach < here + 6.0 * i


func _step(dt: float) -> void:
	ship.position = _ship_at(t)
	var off := maxf(t - _in - 1.6, 0.0)
	ship.rotation = Vector3(-0.05 * smoothstep(1.0, 4.0, off) + 0.004 * sin(t * 1.1), -PI / 2, 0.012 * sin(t * 0.9) + 0.02 * sin(t * 2.3) * smoothstep(_hit + 1.2, _hit + 1.8, t) * smoothstep(_hit + 5.0, _hit + 2.5, t) * 4.0)
	super(dt)
	fight.act(t)
	# it stands rigid, screaming, and then nothing holds it up
	var fell := smoothstep(_limp, _limp + 2.8, t)
	for i in limbs.size():
		var u := smoothstep(_limp + 0.15 * i, _limp + 2.3 + 0.2 * i, t)
		limbs[i].set_shader_parameter("bend", lerpf(0.75 - 0.45 * smoothstep(0.0, _limp - 0.8, t), 3.3 - 0.12 * i, u * u))
		limbs[i].set_shader_parameter("wild", (0.35 + 0.65 * smoothstep(0.8, _limp - 0.4, t)) * (1.0 - smoothstep(_limp, _limp + 0.5, t)))
		limbs[i].set_shader_parameter("life", (0.5 + 1.3 * smoothstep(0.5, _limp, t)) * (1.0 - smoothstep(_limp - 0.05, _limp + 1.1, t)))
	for v in _violet:
		v.transparency = clampf(fell * 1.6, 0.0, 1.0)
	# the ship in the cloud, and out of it
	hulk.position = GRAVE + Vector3(0, float(ease_keys(_sinks, t)), 30.0 * (1.0 - t / length))
	hulk.rotation = Vector3(-float(ease_keys(_tilt, t)), 0.12, 0.10 * smoothstep(_go, _hit, t))
	hulk.far_off(Color(0.035, 0.026, 0.040), lerpf(1.0, 0.12, smoothstep(_sinks[1][0], _go, t)))
	hulk.skin.set_shader_parameter("life", (0.8 + 0.3 * sin(t * 2.3)) * (1.0 - 0.75 * smoothstep(_go, _hit, t)) * smoothstep(_sinks[1][0], _sinks[1][0] + 3.0, t))
	hulk.visible = t > float(_sinks[1][0]) - 0.5
	_dark(maxf(0.0, 120.0 + (t - _hit) * 60.0))
	for i in _dust.size():
		_dust[i].visible = t > _hit
		_dust[i].set_instance_shader_parameter("grown", 1.0 - exp(-maxf(t - _hit - 0.25 * i, 0.0) * 0.45))
	for g: MeshInstance3D in _after:
		g.visible = t > _hit
	for l: Light3D in _on_it:
		l.light_energy = float(l.get_meta("full")) * smoothstep(float(_sinks[1][0]), _go, t)
	for i in _cloud.size():
		_cloud[i].transparency = 1.0 - smoothstep(float(_sinks[1][0]) - 1.5, _go - 1.0, t) * smoothstep(_hit + 1.0, _hit - 4.0, t)
		_cloud[i].position.y = hulk.position.y + 40.0 * sin(i * 2.1)
	if t > _in:
		for l: OmniLight3D in ship.inside.lamps:
			l.light_energy = minf(l.light_energy, lerpf(1.0, 0.16, smoothstep(_in + 1.0, _in + 4.0, t)))


func _restore() -> void:
	super()
	_dark(0.0)
	if is_instance_valid(real):
		real.visible = true
	for l: Array in _street:
		if is_instance_valid(l[0]):
			l[0].visible = l[2]
	main.atmosphere._clock_key = ""
	main.atmosphere.apply_clock(campaign.clock.t)
