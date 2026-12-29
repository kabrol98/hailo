extends "res://scripts/cutscene/eyes.gd"
## The heart has burned out. From the hole in its side you can see how far the
## seed got, and then you can see it stop. Months later, something small that
## nobody sent. If you found Lin in the ship, Lin has the last word. If you
## didn't, so does the recorder Lin was carrying, still down there.

const LINES := [
	"OKAFOR: What do we tell them?",
	"CPT. HALE: Everything.",
	"PARAMEDIC LIN: Nineteen of us walked out. I counted them twice. It's a good number to say out loud.",
]
const Beast = preload("res://scripts/cutscene/beast.gd")
const Civilian = preload("res://scripts/cutscene/civilian.gd")
const Kit = preload("res://scripts/field_kit.gd")
const Recordings = preload("res://scripts/campaign/recordings.gd")

const UP := Vector3(0, 560, 0)
## How far over the crop the hole is.
const LEDGE := 3.4
const BED := Vector3(0, 600, 900)
const DEEP := Vector3(0, 600, 1500)

## Lin and the others were found, and got out.
var saved := false
var _deep := Node3D.new()
var _dark := 1e9
var _lamp: OmniLight3D
var _light: StandardMaterial3D

var _crop: Array[ShaderMaterial] = []
## [beast, how far off, whether it has fallen]
var _herd: Array = []
var _drop := 0.0
var _cut := 0.0
var _sky: ProceduralSkyMaterial
var _sun: DirectionalLight3D
var _field := Node3D.new()
var _garden := Node3D.new()
var _env: Environment


func _stage() -> void:
	enter = 0.0
	saved = campaign.flags.has("found_lin")
	score("after_music" if saved else "lost_music", &"Music", 0.0)
	score("after_sound" if saved else "lost_sound", &"Effects", 3.0)
	fade_to(1.0, 0.0, 0.02)
	fade_to(0.0, 1.0, 3.6)
	_drop = 8.6
	var ask := _drop + 10.4
	var a := say(ask, LINES[0])
	var hale := a + 2.6
	var h := say(hale, LINES[1])
	_cut = h + 5.4
	fade_to(1.0, h + 2.4, _cut - 0.8)
	fade_to(0.0, _cut + 0.4, _cut + 3.0)
	var lin := _cut + 5.0
	if not saved:
		_dark = _cut + 9.2
		fade_to(1.0, _dark - 1.9, _dark - 0.3)
		fade_to(0.0, _dark + 0.6, _dark + 2.6)
		at(_dark, _below)
		lin = _dark + 3.0
	var l := say(lin, LINES[2] if saved else str(Recordings.LINES["meridian.square"][2]))
	length = l + 7.0
	fade_to(1.0, l + 3.2, length - 0.4)

	grade(main.atmosphere.sun, "light_energy", 0.0)
	mood([[0.0, 1.0]])
	_weather()
	stage.add_child(_field)
	stage.add_child(_garden)
	stage.add_child(_deep)
	_deep.position = DEEP
	if not saved:
		_wreck()
	_field.position = UP
	_garden.position = BED
	_ledge()
	_grow()
	_thorn()
	_plant()

	var ok := person()
	var his := UP + Vector3(-1.5, LEDGE, -0.75)
	ok.way = [[0.0, his, his + Vector3(-0.3, 0, -10)]]
	ok.cue(0.0, "Idle", 0.0)
	var me := func() -> Vector3: return cam.global_position if t < _cut else UP
	var out := UP + Vector3(6, 6, -90)
	ok.gaze = [[0.0, out, 0.8], [ask - 1.4, me, 1.0], [a + 1.4, out, 1.0]]
	var eye := UP + Vector3(0.35, LEDGE + 1.62, 0.6)
	var low := BED + Vector3(0.0, 0.34, 0.0)
	path = [[0.0, eye + Vector3(0, 0, 1.6)], [4.6, eye], [_cut - 0.01, eye + Vector3(0, 0, -0.1)], [_cut, low + Vector3(-0.75, 0.05, 0.55)], [length, low + Vector3(0.35, -0.02, 0.42)]]
	look = [[0.0, UP + Vector3(3, 4.6, -40), 62.0], [4.0, UP + Vector3(1.5, 2.6, -24), 48.0], [_drop + 1.2, UP + Vector3(1.5, 2.4, -26), 48.0], [_drop + 6.0, UP + Vector3(2, 6, -160), 56.0],
		[ask - 0.5, func() -> Vector3: return (ok.bone("Head") as Vector3) + Vector3(0.35, 0, 0), 52.0], [a + 1.6, UP + Vector3(4, 8, -160), 56.0], [_cut - 0.02, UP + Vector3(4, 8, -160), 56.0], [_cut, BED + Vector3(-0.35, 0.10, -0.55), 40.0], [_cut + 4.0, BED + Vector3(0.35, 0.10, -0.6), 40.0]]
	carry = [[0.0, 1.0], [ask, 1.0], [ask + 1.0, 2.0], [length, 2.0]]
	if not saved:
		var floor_at := DEEP + Vector3(-0.03, 0.16, 0)
		path.pop_back()
		look.pop_back()
		path += [[_dark - 0.01, low + Vector3(0.1, 0.0, 0.47)], [_dark, floor_at + Vector3(0.62, 0.42, 1.35)], [length, floor_at + Vector3(0.36, 0.13, 0.74)]]
		look += [[_dark - 0.01, BED + Vector3(0.35, 0.10, -0.6), 40.0], [_dark, floor_at, 42.0], [length, floor_at, 40.0]]
	at(_cut, _dawn)
	beats = {"drop": _drop, "ask": ask, "asked": a, "hale": hale, "haled": h, "cut": _cut, "lin": lin, "lined": l, "end": length}
	if not saved:
		beats["dark"] = _dark


# ---------------------------------------------------------------- what stayed down there

## A paramedic's recorder on the deck, where somebody put it down with care.
func _wreck() -> void:
	var skin := Color("2a2024")
	var f := Kit.new()
	for i in 7:
		for k in 6:
			f.frame = Transform3D(Basis(Vector3.UP, 0.12 * sin(i * 2.3 + k)) * Basis(Vector3.RIGHT, -PI / 2 + 0.05 * sin(i * 1.7 + k * 2.0)), Vector3((i - 3) * 0.95, -0.09 + 0.03 * sin(i * 3.1 + k * 1.3), 1.4 - k * 0.95))
			f._plate(Vector3.ZERO, Vector3(1.05, 1.1, 0.16), skin.lightened(0.05 * float((i * 5 + k * 3) % 4)), 0.16, 0, true)
	# the walls grew in after
	for s: float in [-1, 1]:
		for j in 8:
			var a := 0.2 * j
			for k in 3:
				f.frame = Transform3D(Basis(Vector3.BACK, s * a), Vector3(s * (1.7 - 1.2 * (1.0 - cos(a))), 0.1 + 2.6 * sin(a), -0.5 - k * 0.8))
				f._plate(Vector3.ZERO, Vector3(0.26 - 0.02 * j, 0.62, 0.3), skin.darkened(0.1), 0.07, 0, true)
	# the recorder: a grille, two spools under glass, keys, a stub of aerial
	f.frame = Transform3D(Basis(Vector3.UP, 0.35), Vector3(0, 0.15, 0))
	f._plate(Vector3(0, 0, -0.03), Vector3(0.27, 0.15, 0.06), Color("4c5449"), 0.02, 0, true)
	f._plate(Vector3(0, 0, 0.03), Vector3(0.25, 0.13, 0.008), Color("2a2f2a"), 0.016)
	for k in 6:
		f._plate(Vector3(-0.055, -0.045 + 0.018 * k, 0.038), Vector3(0.11, 0.007, 0.004), Color("7d8474"))
	f._plate(Vector3(0.06, -0.008, 0.038), Vector3(0.1, 0.05, 0.003), Color("0e1110"), 0.01)
	for x: float in [0.036, 0.084]:
		f._plate(Vector3(x, -0.008, 0.041), Vector3(0.034, 0.034, 0.002), Color("9a9484"), 0.012)
	for k in 4:
		f._plate(Vector3(0.024 + 0.024 * k, -0.05, 0.036), Vector3(0.018, 0.014, 0.012), Color("8d8c7c") if k != 1 else Color("a2492c"), 0.003)
	f._plate(Vector3(0, 0.075, -0.012), Vector3(0.15, 0.016, 0.022), Color("1f221f"), 0.005, 0, true)
	f._plate(Vector3(-0.118, 0.15, -0.005), Vector3(0.007, 0.16, 0.007), Color("1f221f"), 0.002, 0, true)
	# and the bag beside it, open
	f.frame = Transform3D(Basis(Vector3.UP, -0.35), Vector3(-0.42, 0.2, -0.32))
	f._plate(Vector3.ZERO, Vector3(0.46, 0.26, 0.2), Color("33261c"), 0.07, 0, true)
	f._plate(Vector3(0, 0.055, 0.2), Vector3(0.40, 0.12, 0.012), Color("261c15"), 0.03, 0, true)
	for x: float in [-0.12, 0.12]:
		f._plate(Vector3(x, 0.01, 0.206), Vector3(0.022, 0.2, 0.01), Color("5b4a36"), 0.003)
	var things := MeshInstance3D.new()
	things.mesh = f._finish()
	_deep.add_child(things)
	var bulb := MeshInstance3D.new()
	var ball := SphereMesh.new()
	ball.radius = 0.007
	ball.height = 0.014
	bulb.mesh = ball
	_light = StandardMaterial3D.new()
	_light.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bulb.material_override = _light
	var turn := Basis(Vector3.UP, 0.35)
	bulb.position = Vector3(0, 0.15, 0) + turn * Vector3(0.1, 0.045, 0.042)
	_deep.add_child(bulb)
	_lamp = OmniLight3D.new()
	_lamp.light_color = Color(1.0, 0.62, 0.26)
	_lamp.omni_range = 3.2
	_lamp.position = bulb.position + turn * Vector3(0.05, 0.12, 0.3)
	_deep.add_child(_lamp)
	# what light there is comes down the way it came in
	var shaft := SpotLight3D.new()
	shaft.position = Vector3(-1.6, 4.2, -1.8)
	shaft.look_at_from_position(shaft.position, Vector3(0.1, 0, 0.1))
	shaft.light_color = Color(0.55, 0.68, 0.85)
	shaft.light_energy = 2.2
	shaft.spot_range = 9.0
	shaft.spot_angle = 24.0
	shaft.shadow_enabled = true
	_deep.add_child(shaft)
	_deep.visible = false


func _below() -> void:
	_garden.visible = false
	_deep.visible = true
	for c in people:
		c.visible = false
	_sun.light_energy = 0.0
	_env.background_mode = Environment.BG_COLOR
	_env.background_color = Color(0.004, 0.005, 0.007)
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.ambient_light_color = Color(0.4, 0.5, 0.65)
	_env.ambient_light_energy = 0.05
	_env.fog_enabled = false
	cam.attributes = null


# ---------------------------------------------------------------- the light

func _weather() -> void:
	_env = Environment.new()
	_env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	_sky = ProceduralSkyMaterial.new()
	_sky.sky_top_color = Color(0.09, 0.13, 0.24)
	_sky.sky_horizon_color = Color(0.86, 0.50, 0.32)
	_sky.sky_curve = 0.11
	_sky.ground_horizon_color = Color(0.86, 0.50, 0.32)
	_sky.ground_bottom_color = Color(0.06, 0.05, 0.05)
	_sky.sun_angle_max = 9.0
	_sky.sun_curve = 0.12
	sky.sky_material = _sky
	_env.sky = sky
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	_env.ambient_light_energy = 0.75
	_env.tonemap_mode = Environment.TONE_MAPPER_ACES
	_env.tonemap_white = 5.0
	_env.fog_enabled = true
	_env.fog_light_color = Color(0.62, 0.36, 0.26)
	_env.fog_density = 0.0042
	_env.fog_sky_affect = 0.0
	_env.fog_sun_scatter = 0.25
	_env.glow_enabled = true
	_env.glow_intensity = 0.5
	_env.ssao_enabled = true
	cam.environment = _env
	_sun = DirectionalLight3D.new()
	_sun.light_color = Color(1.0, 0.70, 0.45)
	_sun.light_energy = 1.7
	_sun.light_angular_distance = 0.6
	_sun.shadow_enabled = true
	_sun.directional_shadow_max_distance = 120.0
	stage.add_child(_sun)
	_sun.look_at_from_position(Vector3.ZERO, Vector3(-0.42, -0.21, 0.9))


## Months later: a clear morning, low over the bed.
func _dawn() -> void:
	_field.visible = false
	people[0].visible = false
	_sky.sky_top_color = Color(0.22, 0.42, 0.68)
	_sky.sky_horizon_color = Color(0.92, 0.80, 0.62)
	_sky.ground_horizon_color = Color(0.55, 0.50, 0.38)
	_env.fog_light_color = Color(0.86, 0.78, 0.62)
	_env.fog_density = 0.012
	_sun.light_color = Color(1.0, 0.86, 0.66)
	_sun.light_energy = 2.6
	_sun.directional_shadow_max_distance = 14.0
	_sun.look_at_from_position(Vector3.ZERO, Vector3(-0.75, -0.36, 0.55))
	var far := CameraAttributesPractical.new()
	far.dof_blur_far_enabled = true
	far.dof_blur_far_distance = 1.5
	far.dof_blur_far_transition = 2.6
	far.dof_blur_amount = 0.11
	cam.attributes = far


# ---------------------------------------------------------------- the field

class Hull extends "res://scripts/field_kit.gd":
	func lip(parent: Node) -> void:
		var skin := Color("2a2024")
		for i in 9:
			for k in 3:
				frame = Transform3D(Basis(Vector3.UP, 0.09 * sin(i * 2.3 + k)) * Basis(Vector3.RIGHT, -PI / 2 + 0.05 * sin(i * 1.7 + k * 2.0)), Vector3((i - 4) * 1.35, -0.12 + 0.05 * sin(i * 3.1 + k), -0.5 + k * 1.5 + 0.35 * sin(i * 1.3)))
				_plate(Vector3.ZERO, Vector3(1.5, 1.75, 0.16), skin.lightened(0.035 * float((i * 5 + k * 3) % 4)), 0.24, 0, true)
		# torn ribs either side and over you
		for s: float in [-1, 1]:
			for r in 3:
				for j in 9:
					var a := 0.16 * j
					frame = Transform3D(Basis(Vector3.BACK, s * a), Vector3(s * (3.1 + 1.5 * r) - s * 2.6 * (1.0 - cos(a)) , 0.2 + 5.4 * sin(a), 0.2 + 1.0 * r))
					_plate(Vector3.ZERO, Vector3(0.42 - 0.03 * j, 0.95, 0.42 - 0.03 * j), skin.darkened(0.25), 0.1, 0, true)
		var m := MeshInstance3D.new()
		m.mesh = _finish()
		parent.add_child(m)


func _ledge() -> void:
	var at_ledge := Node3D.new()
	_field.add_child(at_ledge)
	at_ledge.position = Vector3(0, LEDGE, 0)
	Hull.new().lip(at_ledge)
	# the flank of the ship going down into the crop
	var side := MeshInstance3D.new()
	var slab := BoxMesh.new()
	slab.size = Vector3(120, LEDGE + 1.0, 8)
	side.mesh = slab
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.07, 0.05, 0.055)
	dark.roughness = 0.8
	side.material_override = dark
	side.position = Vector3(0, LEDGE * 0.5 - 0.7, 3.6)
	_field.add_child(side)


## Alive, lit from inside and leaning at the light; then not. `front` is how
## far off the dying has got, coming in from the horizon.
const CROP := """
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
uniform float front = 1000.0;
uniform float tall = 1.0;
varying float dead;
varying float s;
varying float own;
void vertex() {
	vec3 foot = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	own = fract(sin(dot(foot.xz, vec2(12.9898, 78.233))) * 43758.5);
	float off = length(foot.xz);
	dead = smoothstep(front - 5.0, front + 5.0, off + (own - 0.5) * 10.0);
	s = VERTEX.y / tall;
	float wind = sin(TIME * 1.3 + foot.x * 0.21 + foot.z * 0.13) * 0.16 + sin(TIME * 2.9 + own * 6.0) * 0.05;
	float lean = mix(wind + 0.12, 1.25 + own * 0.35, dead) * s;
	vec3 v = VERTEX;
	v.y = cos(lean) * VERTEX.y * mix(1.0, 0.86, dead);
	v.x += sin(lean) * VERTEX.y * (own > 0.5 ? 1.0 : mix(1.0, -1.0, dead));
	VERTEX = v;
}
void fragment() {
	vec3 live = mix(vec3(0.020, 0.016, 0.026), vec3(0.10, 0.045, 0.085), s) * (0.7 + 0.6 * own);
	vec3 ash = mix(vec3(0.10, 0.12, 0.14), vec3(0.36, 0.42, 0.48), s) * (0.7 + 0.5 * own);
	ALBEDO = mix(live, ash, dead);
	ROUGHNESS = 0.7;
	SPECULAR = 0.25;
	BACKLIGHT = mix(vec3(0.10, 0.03, 0.06), vec3(0.05, 0.06, 0.07), dead) * s;
	EMISSION = vec3(0.78, 0.10, 0.42) * pow(s, 5.0) * (1.0 - dead) * 0.9 * (0.75 + 0.25 * sin(TIME * 1.6 - own * 3.0));
}
"""
const SOIL := """
shader_type spatial;
uniform float front = 1000.0;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
varying vec3 at;
void vertex() { at = VERTEX; }
void fragment() {
	float n = texture(grain, at.xz * 0.02).r;
	float f = texture(grain, at.xz * 0.21).r;
	float dead = smoothstep(front - 6.0, front + 6.0, length(at.xz) + (n - 0.5) * 24.0);
	float far = smoothstep(60.0, 180.0, length(at.xz));
	// past where the plants stop being drawn it wears their colour
	vec3 live = mix(vec3(0.030, 0.021, 0.028), vec3(0.10, 0.04, 0.075) * (0.6 + f), far);
	vec3 ash = mix(vec3(0.075, 0.085, 0.095), vec3(0.30, 0.35, 0.40) * (0.6 + f), far);
	ALBEDO = mix(live, ash, dead) * (0.75 + 0.5 * n);
	ROUGHNESS = 0.95;
	SPECULAR = 0.1;
	EMISSION = vec3(0.72, 0.16, 0.62) * (1.0 - dead) * far * 0.16 * smoothstep(0.45, 0.7, f);
}
"""


func _noise(freq: float) -> NoiseTexture2D:
	var tex := NoiseTexture2D.new()
	var n := FastNoiseLite.new()
	n.seed = 21
	n.frequency = freq
	tex.noise = n
	tex.seamless = true
	return tex


func _grow() -> void:
	var ground := MeshInstance3D.new()
	var disc := PlaneMesh.new()
	disc.size = Vector2(1700, 1700)
	ground.mesh = disc
	var soil := ShaderMaterial.new()
	soil.shader = Shader.new()
	soil.shader.code = SOIL
	soil.set_shader_parameter("grain", _noise(0.02))
	ground.material_override = soil
	_field.add_child(ground)
	_crop.append(soil)
	# one plant: five blades off a stalk, with a hooked head
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for b in 6:
		var turn := Basis(Vector3.UP, TAU * b / 6.0 + 0.3 * sin(b * 4.0))
		var high := 1.0 if b == 0 else 0.45 + 0.08 * b
		var spread := 0.0 if b == 0 else 0.38
		for j in 4:
			var u := j / 4.0
			var w := (j + 1) / 4.0
			for q: Array in [[u, -1], [u, 1], [w, 1], [u, -1], [w, 1], [w, -1]]:
				var k: float = q[0]
				var wide := 0.055 * (1.0 - k * 0.85) if b > 0 else 0.032 * (1.0 - 0.6 * k) + 0.05 * exp(-pow((k - 0.85) * 7.0, 2.0))
				st.set_normal(turn * Vector3(0, 0.5, 0.86))
				st.add_vertex(turn * Vector3(float(q[1]) * wide, k * high - 0.35 * spread * k * k, spread * k))
	var plant := st.commit()
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = CROP
	_crop.append(mat)
	var spots: Array[Transform3D] = []
	for i in 34000:   # thick by the ship, thinner out, in drilled rows
		var r := 4.5 + 177.0 * pow(rng.randf(), 1.35)
		var a := rng.randf_range(-1.75, 1.75)
		var p := Vector3(sin(a) * r, 0, -cos(a) * r)
		p.x = snappedf(p.x, 1.1) + rng.randf_range(-0.22, 0.22)
		spots.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.65, 1.15)), p))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = plant
	mm.instance_count = spots.size()
	for i in spots.size():
		mm.set_instance_transform(i, spots[i])
	var m := MultiMeshInstance3D.new()
	m.multimesh = mm
	m.material_override = mat
	_field.add_child(m)


## What was coming for the ship when it stopped.
func _thorn() -> void:
	for p: Array in [["trooper", -3, -9], ["trooper", 1.6, -7], ["lancer", 5, -12], ["trooper", 8, -16], ["bulwark", 0, -16], ["stalker", -8, -20], ["trooper", -12, -28], ["trooper", 5, -30], ["trooper", -3, -36], ["lancer", 5, -44], ["bulwark", 21, -50], ["trooper", -8, -52], ["stalker", 12, -60], ["trooper", -28, -62], ["trooper", 30, -72], ["bulwark", -14, -80]]:
		var b := Beast.build(_field, p[0], "dusk")
		if b == null:
			continue
		b.position = Vector3(p[1], 0, p[2])
		b.look_at(_field.global_position + Vector3(float(p[1]) * 0.2, 0, 0), Vector3.UP)
		var gait: Dictionary = b.get_child(0).get_meta("motion", {}) if b.get_child(0).has_meta("motion") else {}
		var pace := float(gait["Walk"].speed) if gait.has("Walk") and b.anim.has_animation("Walk") else 0.0
		_herd.append([b, b.position.length(), rng.randf() * 3.0, pace, b.position])


# ---------------------------------------------------------------- the garden

func _plant() -> void:
	var earth := StandardMaterial3D.new()
	earth.albedo_color = Color(0.17, 0.105, 0.068)
	earth.roughness = 1.0
	earth.normal_enabled = true
	var bump := _noise(0.05)
	bump.as_normal_map = true
	bump.bump_strength = 5.0
	earth.normal_texture = bump
	earth.uv1_triplanar = true
	earth.uv1_scale = Vector3.ONE * 1.6
	# ridges of turned soil
	var hills := FastNoiseLite.new()
	hills.seed = 5
	hills.frequency = 2.6
	hills.fractal_octaves = 4
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nx := 170
	var nz := 130
	var height := func(x: float, z: float) -> float:
		return 0.055 * cos(z * TAU / 0.55) + 0.045 * hills.get_noise_2d(x, z) + 0.02 * hills.get_noise_2d(x * 5.0, z * 5.0)
	for i in nx + 1:
		for j in nz + 1:
			var x := (i / float(nx) - 0.5) * 5.6
			var z := 0.9 - 4.4 * j / float(nz)
			st.add_vertex(Vector3(x, height.call(x, z), z))
	for i in nx:
		for j in nz:
			var a := i * (nz + 1) + j
			for k in [a, a + 1, a + nz + 1, a + 1, a + nz + 2, a + nz + 1]:
				st.add_index(k)
	st.generate_normals()
	var bed := MeshInstance3D.new()
	bed.mesh = st.commit()
	bed.material_override = earth
	_garden.add_child(bed)
	var yard := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(200, 200)
	yard.mesh = plane
	var turf := StandardMaterial3D.new()
	turf.albedo_color = Color(0.16, 0.19, 0.08)
	turf.roughness = 1.0
	yard.material_override = turf
	yard.position.y = -0.09
	_garden.add_child(yard)
	# seedlings: a bent stem and two leaves that don't match, a third on some
	var green := StandardMaterial3D.new()
	green.vertex_color_use_as_albedo = true
	green.roughness = 0.55
	green.cull_mode = BaseMaterial3D.CULL_DISABLED
	green.backlight_enabled = true
	green.backlight = Color(0.35, 0.5, 0.12)
	var leaf := SurfaceTool.new()
	leaf.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row in 5:
		var z := -0.0 - row * 0.55
		var x := -2.2
		while x < 2.4:
			x += rng.randf_range(0.10, 0.24)
			if rng.randf() < 0.16:
				continue   # some didn't come up
			var at_x := x + rng.randf_range(-0.02, 0.02)
			var at_z := z + rng.randf_range(-0.045, 0.045)
			_sprout(leaf, Vector3(at_x, float(height.call(at_x, at_z)) - 0.004, at_z), rng.randf_range(0.055, 0.125))
	leaf.generate_normals()
	var rows := MeshInstance3D.new()
	rows.mesh = leaf.commit()
	rows.material_override = green
	_garden.add_child(rows)
	# stakes and a string, and the people whose bed it is
	var f := Kit.new()
	for x: float in [-1.9, 1.75]:
		f.frame = Transform3D(Basis(Vector3.BACK, 0.05 * x), Vector3(x, 0.12, -0.27))
		f._plate(Vector3.ZERO, Vector3(0.028, 0.34, 0.028), Color("8a6a45"), 0.003, 0, true)
	f.frame = Transform3D(Basis(Vector3.BACK, 0.0), Vector3(-0.07, 0.2, -0.27))
	f._plate(Vector3.ZERO, Vector3(3.66, 0.003, 0.003), Color("d8cfb6"))
	# the wall of the Hold behind them, out of focus
	for k in 7:
		f.frame = Transform3D(Basis.IDENTITY, Vector3((k - 3) * 3.1, 1.4, -13.0))
		f._plate(Vector3.ZERO, Vector3(3.0, 3.0, 0.3), Color("56604f").lightened(0.04 * (k % 3)), 0.06, 0, true)
	var things := MeshInstance3D.new()
	things.mesh = f._finish()
	_garden.add_child(things)
	for p: Array in ([["paramedic", Vector3(1.0, -0.05, -3.4), "crouch", -0.5], ["girl", Vector3(-0.35, -0.05, -4.1), "stand", 0.35], ["elder", Vector3(-1.9, -0.05, -5.0), "stand", 0.5]].slice(0 if saved else 1)):
		var c := Civilian.build(_garden, p[0])
		c.position = p[1]
		c.rotation.y = PI + float(p[3])
		c.cue(0.0, p[2], 1.0)
		people.append(c)


func _sprout(st: SurfaceTool, at_foot: Vector3, high: float) -> void:
	var turn := Basis(Vector3.UP, rng.randf() * TAU)
	var bend := rng.randf_range(-0.5, 0.7)
	var pale := Color(0.42, 0.55, 0.20)
	var tip := Vector3.ZERO
	for j in 5:
		var u := j / 5.0
		var w := (j + 1) / 5.0
		var a := Vector3(sin(bend * u) * high * u, high * u, 0)
		var b := Vector3(sin(bend * w) * high * w, high * w, 0)
		tip = b
		for s in 5:
			var r0 := Vector3(cos(TAU * s / 5.0), 0, sin(TAU * s / 5.0)) * 0.0032 * (1.2 - u * 0.5)
			var r1 := Vector3(cos(TAU * (s + 1) / 5.0), 0, sin(TAU * (s + 1) / 5.0)) * 0.0032 * (1.2 - u * 0.5)
			for v: Vector3 in [a + r0, b + r0, b + r1, a + r0, b + r1, a + r1]:
				st.set_color(pale)
				st.add_vertex(at_foot + turn * v)
	for n in (3 if rng.randf() < 0.35 else 2):
		var out := Basis(Vector3.UP, PI * n + rng.randf_range(-0.5, 0.5))
		var long := high * rng.randf_range(0.42, 0.75)
		var wide := long * rng.randf_range(0.30, 0.42)
		var lift := rng.randf_range(0.1, 0.8)
		var tone := Color(0.24, 0.42, 0.10).lerp(Color(0.46, 0.55, 0.16), rng.randf())
		for j in 6:
			var u := j / 6.0
			var w := (j + 1) / 6.0
			for side: float in [-1, 1]:
				var edge := func(k: float, e: float) -> Vector3:
					var y := long * (lift * k - 0.75 * k * k * lift)
					return tip + out * Vector3(k * long, y + 0.22 * absf(e) * wide, e * wide * sin(PI * pow(k, 0.75)))
				for v: Vector3 in [edge.call(u, 0.0), edge.call(w, 0.0), edge.call(w, side), edge.call(u, 0.0), edge.call(w, side), edge.call(u, side)]:
					st.set_color(tone)
					st.add_vertex(at_foot + turn * v)


func _step(dt: float) -> void:
	super(dt)
	if t >= _dark:
		# it's been running a long time
		var on := 0.75 + 0.25 * sin(t * 5.1) * sin(t * 1.7)
		_lamp.light_energy = 0.5 * on
		_light.albedo_color = Color(1.0, 0.62, 0.26) * 3.0 * on
	if t < _cut + 0.2:
		# in from the horizon, slower as it comes
		var u := clampf((t - _drop) / 6.4, 0.0, 1.0)
		var front := lerpf(620.0, -12.0, 1.0 - pow(1.0 - u, 2.6))
		for m in _crop:
			m.set_shader_parameter("front", front)
		var cold := smoothstep(_drop, _drop + 7.0, t)
		_sun.light_color = Color(1.0, 0.70, 0.45).lerp(Color(1.0, 0.90, 0.78), cold)
		_env.fog_light_color = Color(0.62, 0.36, 0.26).lerp(Color(0.58, 0.55, 0.52), cold)
		_sky.sky_horizon_color = Color(0.86, 0.50, 0.32).lerp(Color(0.78, 0.68, 0.58), cold)
		_sky.ground_horizon_color = _sky.sky_horizon_color
		for h: Array in _herd:
			var b: Node3D = h[0]
			var since := _reached(float(h[1]))
			if t < since:
				b.pose("Walk" if float(h[3]) > 0.0 else "Idle", t + float(h[2]))
				# still coming, and all of them there when it stops
				b.position = (h[4] as Vector3) - b.basis.z * float(h[3]) * (t - since)
			else:
				b.pose("Death", t - since, 0.1)


## When the front gets to `off` metres.
func _reached(off: float) -> float:
	return _drop + 6.4 * (1.0 - pow(1.0 - (620.0 - off) / 632.0, 1.0 / 2.6))
