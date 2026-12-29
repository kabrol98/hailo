extends Node3D
## Sky, sun/moon, environment post-processing, time of day and ambient particles.
## All visual quality settings that live on the Environment / lights are applied here.

const Levels = preload("res://scripts/levels.gd")
const Shaders = preload("res://scripts/shaders.gd")

var env: Environment
var world_env: WorldEnvironment
var sky_mat: ShaderMaterial
var sun: DirectionalLight3D
var pollen: CPUParticles3D
var fireflies: CPUParticles3D
var tod := "day"
var vol_fog_on := false
## The level's changes to TOD below, as {"*" or time of day: {key: value}}.
## Besides TOD's keys, "pollen_color" and "firefly_color" recolour the motes.
## Set before the first apply_time_of_day().
var overrides := {}

const TOD := {
	"day": {
		"sun_rot": Vector3(-36, -46, 0), "sun_color": Color(1.0, 0.94, 0.82), "sun_energy": 1.3,
		"top": Color(0.105, 0.36, 0.68), "horizon": Color(0.8, 0.87, 0.91), "ground": Color(0.12, 0.15, 0.08),
		"cloud": Color(1.0, 1.0, 0.98), "cloud_cover": 0.42, "sun_size": 0.035, "disk": 14.0, "stars": 0.0, "moon": 0.0,
		"ambient": Color(0.6, 0.7, 0.55), "ambient_energy": 0.85, "sky_contrib": 0.75,
		"fog": Color(0.55, 0.69, 0.75), "fog_density": 0.0045, "fog_height_density": 0.08, "sun_scatter": 0.12,
		"vfog_density": 0.012, "vfog_albedo": Color(0.85, 0.92, 0.8), "vfog_emission": Color(0, 0, 0),
		"exposure": 1.0, "lamps": 0.35, "flood": 0.0, "pollen": true, "fireflies": false, "glow_threshold": 1.0,
	},
	"dusk": {
		"sun_rot": Vector3(-9, -62, 0), "sun_color": Color(1.0, 0.58, 0.32), "sun_energy": 1.15,
		"top": Color(0.18, 0.22, 0.42), "horizon": Color(0.98, 0.56, 0.32), "ground": Color(0.1, 0.08, 0.06),
		"cloud": Color(1.0, 0.62, 0.45), "cloud_cover": 0.5, "sun_size": 0.045, "disk": 10.0, "stars": 0.15, "moon": 0.0,
		"ambient": Color(0.55, 0.45, 0.5), "ambient_energy": 0.6, "sky_contrib": 0.7,
		"fog": Color(0.72, 0.5, 0.38), "fog_density": 0.0065, "fog_height_density": 0.12, "sun_scatter": 0.18,
		"vfog_density": 0.018, "vfog_albedo": Color(1.0, 0.8, 0.65), "vfog_emission": Color(0, 0, 0),
		"exposure": 1.1, "lamps": 1.0, "flood": 0.7, "pollen": true, "fireflies": true, "glow_threshold": 0.9,
	},
	"night": {
		"sun_rot": Vector3(-42, 28, 0), "sun_color": Color(0.55, 0.66, 1.0), "sun_energy": 0.28,
		"top": Color(0.008, 0.012, 0.035), "horizon": Color(0.04, 0.06, 0.09), "ground": Color(0.01, 0.012, 0.01),
		"cloud": Color(0.06, 0.07, 0.1), "cloud_cover": 0.35, "sun_size": 0.03, "disk": 6.0, "stars": 1.0, "moon": 1.0,
		"ambient": Color(0.18, 0.24, 0.38), "ambient_energy": 0.35, "sky_contrib": 0.3,
		"fog": Color(0.04, 0.06, 0.09), "fog_density": 0.012, "fog_height_density": 0.2, "sun_scatter": 0.0,
		"vfog_density": 0.025, "vfog_albedo": Color(0.6, 0.7, 0.9), "vfog_emission": Color(0.002, 0.003, 0.006),
		"exposure": 1.35, "lamps": 2.4, "flood": 3.2, "pollen": false, "fireflies": true, "glow_threshold": 0.75,
	},
}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	sky_mat = Shaders.sky_material()
	sky_mat.set_shader_parameter("planet", 1.0 if Levels.current == "ship" else 0.0)
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	# AgX keeps bright highlights (sun, muzzle flashes, Thorn glow) from
	# clipping to flat colour and desaturates them the way film does
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_agx_white = 12.0
	env.tonemap_agx_contrast = 1.15
	env.fog_enabled = true
	env.fog_sky_affect = 0.08
	env.fog_height = -1.0
	env.glow_intensity = 0.5
	env.glow_bloom = 0.012
	env.glow_hdr_scale = 2.0
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	env.set_glow_level(2, 1.0)
	env.set_glow_level(4, 0.6)
	env.ssao_radius = 1.4
	env.ssao_intensity = 2.2
	env.ssao_light_affect = 0.15
	env.ssil_radius = 6.0
	env.ssr_max_steps = 64
	env.ssr_fade_in = 0.15
	env.ssr_fade_out = 2.0
	env.ssr_depth_tolerance = 0.25
	env.sdfgi_use_occlusion = true
	env.sdfgi_cascades = 4
	env.sdfgi_min_cell_size = 0.25
	env.sdfgi_energy = 1.0
	env.volumetric_fog_anisotropy = 0.55
	env.volumetric_fog_length = 70.0
	env.volumetric_fog_detail_spread = 2.0
	env.volumetric_fog_sky_affect = 0.06
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.04
	env.adjustment_contrast = 1.09
	world_env = WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.shadow_blur = 1.0
	sun.directional_shadow_blend_splits = true
	sun.light_angular_distance = 0.5
	add_child(sun)
	pollen = _motes(Color(1.6, 1.5, 1.1, 0.5), 160, 0.03, 9.0, Vector3(0.15, 0.05, 0.1))
	fireflies = _motes(Color(2.8, 3.2, 0.9, 1.0), 120, 0.045, 6.0, Vector3.ZERO, true)


func _motes(col: Color, amount: int, size: float, life: float, drift: Vector3, luminous := false) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.preprocess = life
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(22, 3, 22)
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = 0.1
	p.initial_velocity_max = 0.5
	p.gravity = drift
	p.damping_min = 0.0
	p.damping_max = 0.2
	var m := QuadMesh.new()
	m.size = Vector2.ONE * size * (3.7 if luminous else 2.6)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://scripts/environment/motes.gdshader")
	mat.set_shader_parameter("luminous", luminous)
	m.material = mat
	p.mesh = m
	p.color_ramp = _mote_ramp(col)
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.position = Vector3(0, 2.5, 0)
	add_child(p)
	return p


## Fade in, flicker, fade out, in colour `col`.
func _mote_ramp(col: Color) -> Gradient:
	var g := Gradient.new()
	g.set_color(0, Color(col.r, col.g, col.b, 0.0))
	g.set_color(1, Color(col.r, col.g, col.b, 0.0))
	g.add_point(0.25, col)
	g.add_point(0.45, Color(col.r, col.g, col.b, col.a * 0.2))
	g.add_point(0.65, col)
	return g


func _process(_delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam != null:
		var p := cam.global_position
		pollen.global_position = Vector3(p.x, p.y + 0.5, p.z)
		fireflies.global_position = Vector3(p.x, maxf(p.y - 0.5, 1.2), p.z)


func apply_time_of_day(name: String) -> void:
	if not TOD.has(name):
		name = "day"
	tod = name
	_apply(_tod_values(name), name)
	fireflies.amount = 120 if name == "night" else 40
	# optional per-level recolours (the alien ship's drifting spores)
	if _cur.has("pollen_color"):
		pollen.color_ramp = _mote_ramp(_cur.pollen_color)
	if _cur.has("firefly_color"):
		fireflies.color_ramp = _mote_ramp(_cur.firefly_color)


## The campaign's running clock: `t` in 0..1 of a day (campaign/clock.gd),
## blended between the presets: day, dusk, night, and dawn (dusk's values
## with the sun on the other side). Skips the work while nothing would change.
const CLOCK_KEYS := [[-0.05, "dawn"], [0.04, "day"], [0.45, "day"], [0.55, "dusk"], [0.63, "night"],
	[0.88, "night"], [0.95, "dawn"], [1.04, "day"]]
var _clock_key := ""


func apply_clock(t: float) -> void:
	t = fposmod(t, 1.0)
	var i := 0
	while i < CLOCK_KEYS.size() - 2 and t >= float(CLOCK_KEYS[i + 1][0]):
		i += 1
	var a: Array = CLOCK_KEYS[i]
	var b: Array = CLOCK_KEYS[i + 1]
	var f := clampf((t - float(a[0])) / (float(b[0]) - float(a[0])), 0.0, 1.0)
	f = snappedf(smoothstep(0.0, 1.0, f), 0.02)
	var key := "%s>%s@%.2f" % [a[1], b[1], f]
	if a[1] == b[1]:
		key = a[1]
	if key == _clock_key:
		return
	_clock_key = key
	var va := _preset(a[1])
	var vb := _preset(b[1])
	var v := va if a[1] == b[1] else _blend(va, vb, f)
	var main_name: String = a[1] if f < 0.5 else b[1]
	if main_name == "dawn":
		main_name = "dusk"
	tod = main_name
	_apply(v, main_name)
	var flies := 120 if main_name == "night" else 40
	if fireflies.amount != flies:
		fireflies.amount = flies


## A preset with the level's overrides; "dawn" is dusk with the sun in the east.
func _preset(name: String) -> Dictionary:
	if name != "dawn":
		return _tod_values(name)
	var v := _tod_values("dusk")
	var r: Vector3 = v.sun_rot
	v["sun_rot"] = Vector3(r.x, r.y + 180.0, r.z)
	return v


static func _blend(a: Dictionary, b: Dictionary, f: float) -> Dictionary:
	var out := {}
	for k in a:
		var x = a[k]
		var y = b.get(k, x)
		if x is Color:
			out[k] = (x as Color).lerp(y, f)
		elif x is float or x is int:
			out[k] = lerpf(float(x), float(y), f)
		elif x is Vector3 and k == "sun_rot":
			var p: Vector3 = x
			var q: Vector3 = y
			out[k] = Vector3(rad_to_deg(lerp_angle(deg_to_rad(p.x), deg_to_rad(q.x), f)),
				rad_to_deg(lerp_angle(deg_to_rad(p.y), deg_to_rad(q.y), f)),
				rad_to_deg(lerp_angle(deg_to_rad(p.z), deg_to_rad(q.z), f)))
		else:
			out[k] = x if f < 0.5 else y
	return out


## The values last applied (fog density reads them when quality changes).
var _cur := {}


func _apply(t: Dictionary, name: String) -> void:
	_cur = t
	var r: Vector3 = t.sun_rot
	sun.rotation = Vector3(deg_to_rad(r.x), deg_to_rad(r.y), deg_to_rad(r.z))
	sun.light_color = t.sun_color
	sun.light_energy = t.sun_energy
	sun.visible = float(t.sun_energy) > 0.0
	if t.has("planet"):
		sky_mat.set_shader_parameter("planet", t.planet)
	sky_mat.set_shader_parameter("top_color", t.top)
	sky_mat.set_shader_parameter("horizon_color", t.horizon)
	sky_mat.set_shader_parameter("ground_color", t.ground)
	sky_mat.set_shader_parameter("cloud_color", t.cloud)
	sky_mat.set_shader_parameter("cloud_cover", t.cloud_cover)
	sky_mat.set_shader_parameter("sun_size", t.sun_size)
	sky_mat.set_shader_parameter("disk_energy", t.disk)
	sky_mat.set_shader_parameter("stars", t.stars)
	sky_mat.set_shader_parameter("moon", t.moon)
	# northern lights (0..1), only where a level overrides "aurora"
	sky_mat.set_shader_parameter("aurora", t.get("aurora", 0.0))
	env.ambient_light_color = t.ambient
	env.ambient_light_energy = t.ambient_energy
	env.ambient_light_sky_contribution = t.sky_contrib
	env.fog_light_color = t.fog
	env.fog_height_density = t.fog_height_density
	env.fog_height = t.get("fog_height", -1.0)   # a zone whose ground lies deeper sets its own
	env.fog_sun_scatter = t.sun_scatter
	env.volumetric_fog_density = t.vfog_density
	env.volumetric_fog_albedo = t.vfog_albedo
	env.volumetric_fog_emission = t.vfog_emission
	env.tonemap_exposure = t.exposure
	env.glow_hdr_threshold = t.glow_threshold
	_apply_fog_density()
	pollen.emitting = t.pollen
	pollen.visible = t.pollen
	fireflies.emitting = t.fireflies
	fireflies.visible = t.fireflies
	for l in get_tree().get_nodes_in_group("lamp"):
		var base: float = l.get_meta("base_energy", 1.0)
		(l as Light3D).light_energy = base * float(t.lamps)
	for l in get_tree().get_nodes_in_group("flood"):
		var base: float = l.get_meta("base_energy", 1.0)
		(l as Light3D).light_energy = base * float(t.flood)
		(l as Light3D).visible = float(t.flood) > 0.01
	for m in get_tree().get_nodes_in_group("lamp_bulb"):
		(m as Node3D).visible = name != "day"


## TOD[name] with the level's overrides applied.
func _tod_values(name: String) -> Dictionary:
	var t: Dictionary = TOD[name].duplicate()
	t.merge(overrides.get("*", {}), true)
	t.merge(overrides.get(name, {}), true)
	if overrides.has("indoors"):
		# the same whatever the hour, and not graded: inside a ship there is no
		# day (the Hulk, which also sets its own air, hulk.gd's _process())
		t.merge(overrides.indoors, true)
		return t
	# Grade the endpoints before blending. Storms and the campaign clock
	# both read these same values, including while fading back to clear air.
	t.fog_height_density *= 0.2
	match name:
		"day":
			t.sun_energy *= 1.47
			t.ambient_energy *= 0.76
			t.ambient = t.ambient.lerp(Color("a7c5ec"), 0.55)
			t.vfog_density *= 0.49
			t.sun_size *= 0.52
		"dusk":
			t.ambient = Color("8693bf")
			t.ambient_energy = 0.72
			t.sky_contrib = 0.36
			t.fog = t.fog.lerp(Color("736d85"), 0.55)
			t.vfog_density *= 0.39
			t.fog_density *= 0.68
			t.sun_size *= 0.62
			t.sun_energy *= 1.38
		"night":
			t.vfog_density *= 0.46
			t.fog_density *= 0.7
			t.sun_color = Color("b3caff")
			t.sun_energy = 0.39
			t.ambient_energy = 0.66
			t.ambient = Color("687fa0")
			t.lamps *= 0.8
	return t


func _apply_fog_density() -> void:
	var t := _cur if not _cur.is_empty() else _tod_values(tod)
	# depth fog is lighter when volumetric fog provides the haze
	env.fog_density = float(t.fog_density) * (0.45 if vol_fog_on else 1.0)


func apply_quality(s) -> void:
	env.ssao_enabled = s.get_v("ssao")
	env.ssil_enabled = s.get_v("ssil")
	env.ssr_enabled = s.get_v("ssr")
	env.sdfgi_enabled = s.get_v("sdfgi")
	env.glow_enabled = s.get_v("glow")
	vol_fog_on = s.get_v("volumetric_fog")
	env.volumetric_fog_enabled = vol_fog_on
	var vq: int = s.get_v("vol_fog_quality")
	if vq >= 1:
		RenderingServer.environment_set_volumetric_fog_volume_size(128, 96)
	else:
		RenderingServer.environment_set_volumetric_fog_volume_size(64, 64)
	RenderingServer.environment_set_volumetric_fog_filter_active(true)
	_apply_fog_density()
	var q: int = s.get_v("shadows")
	sun.shadow_enabled = q > 0
	sun.light_angular_distance = 0.5 if q == 4 else 0.0
	var fine: bool = s.get_v("fine_detail")
	var ao_quality := RenderingServer.ENV_SSAO_QUALITY_MEDIUM if fine else RenderingServer.ENV_SSAO_QUALITY_LOW
	RenderingServer.environment_set_ssao_quality(ao_quality, not fine, 0.5, 2, 50, 300)
	# Ultra stays at 4096: an 8192 atlas cost the jungle 28-39 ms a frame on an
	# M4 Pro at 4K (rendering four cascades of foliage casters) for little visible gain.
	var atlas := [1024, 2048, 4096, 4096, 4096]
	RenderingServer.directional_shadow_atlas_set_size(atlas[q], true)
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if q <= 1 else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = [40.0, 55.0, 70.0, 84.0, 150.0][q]
	var soft := [RenderingServer.SHADOW_QUALITY_HARD, RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW,
		RenderingServer.SHADOW_QUALITY_SOFT_LOW, RenderingServer.SHADOW_QUALITY_SOFT_LOW,
		RenderingServer.SHADOW_QUALITY_SOFT_HIGH]
	RenderingServer.directional_soft_shadow_filter_set_quality(soft[q])
	RenderingServer.positional_soft_shadow_filter_set_quality(soft[q])
	for l in get_tree().get_nodes_in_group("lamp"):
		(l as Light3D).shadow_enabled = q >= 3 and l.get_meta("can_shadow", false)
	for l in get_tree().get_nodes_in_group("flood"):
		(l as Light3D).shadow_enabled = q >= 2
