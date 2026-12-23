extends Node3D
## Biome hazards (design doc "Biome hazards"). The jungle's: spore fog in the
## low ground. The zone script's spore_fog() lists patches ([centre, radius]);
## a point is in the fog within a patch's radius and below its top (TOP m over
## the ground at its centre). Sight ranges halve for both sides: an enemy in
## the fog, or looking at a player in it, sees half as far (director.gd sets
## enemy.sight_mult from sight_mult()); the player's own view is the fog.
##
## Visible as slow, low banks of drifting spore haze (a few large soft
## billboards per patch, drawn within VIS_RANGE m) and, with volumetric fog
## on, a fog volume. Entering it the first time tells the player what it does.
## --no-world-fx[=haze,fogvol,veins,spores] leaves out those visuals (all by
## default; here and in blight.gd), for perf A/B.
##
## The desert's: sandstorms (the zone's sandstorm() spec: {min, max} length
## in s, gap: [lo, hi] s of daytime between storms, sight, lock). They come
## at random by day only, ramp in and out over RAMP s, and while one blows
## (storm level over half) everyone's sight is `sight` times as far (enemies
## via director.gd; the player's through the fog) and lancers can't start a
## lock beyond `lock` m (enemy.lock_range). The fog thickens and turns to
## sand in the current light (dark at night), the sun dims, and sand streaks
## and dust billows blow past the camera. A banner and a radio line announce
## it; the HUD shows the time left (storm_text()).
## --sandstorm starts one at once, at full strength (stills, tests).

const ColdScript = preload("res://scripts/campaign/cold.gd")

const CityHazards = preload("res://scripts/campaign/city_hazards.gd")

const TOP := 3.0
const SIGHT := 0.5
const VIS_RANGE := 170.0
const HAZE_COL := Color(0.62, 0.7, 0.42, 0.55)
const MembranesScript = preload("res://scripts/campaign/membranes.gd")

var campaign: Node
var arena: Node
## Meridian's weak floors and fires (campaign/city_hazards.gd), or null.
var city: Node
## [{at: Vector3 (ground at the centre), r, top}]
var patches: Array = []
var _in := false
var _told := false
var _t := 0.0
## Frost's cold and blizzards (campaign/cold.gd), for a zone with heat_sources().
var cold: Node = null
## The Hulk's acid pools and membrane gates (membranes.gd), or null.
var membranes: Node

const RAMP := 20.0
const STORM_FOG := 0.03
const STORM_VFOG := 0.021
const SAND_COL := Color(0.8, 0.62, 0.4)
## The zone's sandstorm() spec, or {} (no storms).
var storm_spec: Dictionary = {}
## A storm is blowing (it still ramps out after).
var storm := false
## Seconds left in this storm, and of daytime until the next one.
var storm_left := 0.0
var storm_next := 0.0
## 0..1: how strong the storm looks and acts right now.
var storm_k := 0.0
## Storms so far (tests).
var storms := 0
var _sand: CPUParticles3D
var _dust: CPUParticles3D
var _sand_mat: StandardMaterial3D
var _dust_mat: StandardMaterial3D
var _wind := Vector3(1, 0, 0.3).normalized()
var _applied := false
var _clear_sky: Vector2


func setup() -> void:
	arena = campaign.arena
	if arena.has_method("sandstorm"):
		_setup_storm(arena.sandstorm())
	if arena.has_method("heat_sources"):
		cold = ColdScript.new()
		cold.name = "Cold"
		cold.campaign = campaign
		add_child(cold)
		cold.setup()
	if arena.has_method("membrane_gates") or arena.has_method("acid_pools"):
		membranes = MembranesScript.new()
		membranes.name = "Membranes"
		membranes.campaign = campaign
		add_child(membranes)
		membranes.setup()
	if arena.has_method("weak_floor_list") or arena.has_method("fires"):
		# Meridian's: weak floors and fires
		city = CityHazards.new()
		city.name = "CityHazards"
		city.campaign = campaign
		add_child(city)
		city.setup()
	if not arena.has_method("spore_fog"):
		return
	for spec in arena.spore_fog():
		var c: Vector3 = spec[0]
		var at := Vector3(c.x, arena.height_at(c.x, c.z), c.z)
		var pt := {"at": at, "r": float(spec[1]), "top": at.y + TOP}
		patches.append(pt)
		_haze(pt)


func in_fog(p: Vector3) -> bool:
	for pt in patches:
		if p.y < pt.top and Vector2(p.x - pt.at.x, p.z - pt.at.z).length() < pt.r:
			return true
	return false


## Weather's sight multiplier for every enemy (a blizzard), 1 without one.
func weather_sight() -> float:
	return cold.sight_mult() if cold != null else 1.0


## The HUD's hazard line, [text, colour] or [] (campaign_hud.gd).
func status() -> Array:
	return cold.status() if cold != null else []


## An enemy's sight multiplier: halved if it or the player is in the fog,
## and again in a sandstorm.
func sight_mult(enemy_pos: Vector3, player_pos: Vector3) -> float:
	return (SIGHT if in_fog(enemy_pos) or in_fog(player_pos) else 1.0) * storm_sight()


## Everyone's sight multiplier from a sandstorm (1.0 without one).
func storm_sight() -> float:
	return float(storm_spec.get("sight", 0.5)) if storm_k > 0.5 else 1.0


## How close a lancer must be to start a lock (m), 0 for no limit.
func lock_range() -> float:
	return float(storm_spec.get("lock", 25.0)) if storm_k > 0.5 else 0.0


## "SANDSTORM · 2:31" while one blows, else "".
func storm_text() -> String:
	if not storm:
		return ""
	var s := maxi(ceili(storm_left), 0)
	return "SANDSTORM · %d:%02d" % [s / 60, s % 60]


func _physics_process(delta: float) -> void:
	_t -= delta
	if _t > 0.0:
		return
	_t = 0.5
	var player: Node3D = campaign.player
	if player == null or not is_instance_valid(player) or not player.is_alive():
		return
	var now := in_fog(player.global_position)
	if now and not _in and not _told:
		_told = true
		player.notify("SPORE FOG  ·  sight ranges halved, theirs and yours")
	_in = now


## A patch's haze: big soft quads drifting low over the ground.
func _haze(pt: Dictionary) -> void:
	var r: float = pt.r
	if fx_off("haze"):
		_fog_volume(pt)
		return
	var p := CPUParticles3D.new()
	p.name = "SporeFog"
	p.amount = clampi(int(r * 1.4), 12, 30)
	p.lifetime = 14.0
	p.preprocess = 14.0
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(r * 0.7, 0.5, r * 0.7)
	p.direction = Vector3(1, 0, 0)
	p.spread = 180.0
	p.flatness = 1.0
	p.initial_velocity_min = 0.1
	p.initial_velocity_max = 0.35
	p.gravity = Vector3.ZERO
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.3
	var q := QuadMesh.new()
	q.size = Vector2(14.0, 6.0)
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	# lit, so it darkens at night, with a faint glow of its own
	mat.emission_enabled = true
	mat.emission = Color(0.35, 0.45, 0.15)
	mat.emission_energy_multiplier = 0.25
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = _soft_tex()
	mat.proximity_fade_enabled = true
	mat.proximity_fade_distance = 1.5
	mat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	mat.distance_fade_min_distance = 1.0
	mat.distance_fade_max_distance = 6.0
	mat.disable_receive_shadows = true
	q.material = mat
	p.mesh = q
	var g := Gradient.new()
	g.set_color(0, Color(HAZE_COL.r, HAZE_COL.g, HAZE_COL.b, 0.0))
	g.set_color(1, Color(HAZE_COL.r, HAZE_COL.g, HAZE_COL.b, 0.0))
	g.add_point(0.3, HAZE_COL)
	g.add_point(0.7, HAZE_COL)
	p.color_ramp = g
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_range_end = VIS_RANGE
	p.visibility_range_end_margin = 20.0
	p.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	# placed before it enters the tree: its preprocess (world-space particles)
	# runs then, and at the origin it left a bank of haze over home
	p.position = pt.at + Vector3.UP * 1.3
	add_child(p)
	_fog_volume(pt)


func _fog_volume(pt: Dictionary) -> void:
	if fx_off("fogvol"):
		return
	var r: float = pt.r
	var fv := FogVolume.new()
	fv.name = "SporeFogVolume"
	fv.shape = RenderingServer.FOG_VOLUME_SHAPE_ELLIPSOID
	fv.size = Vector3(r * 2.0, TOP * 2.0, r * 2.0)
	var fm := FogMaterial.new()
	fm.density = 0.12
	fm.albedo = Color(0.7, 0.78, 0.5)
	fm.edge_fade = 0.6
	fv.material = fm
	add_child(fv)
	fv.global_position = pt.at


static var _tex: Texture2D


## --no-world-fx (everything) or --no-world-fx=a,b names `what`.
static func fx_off(what: String) -> bool:
	for a in OS.get_cmdline_user_args():
		if a == "--no-world-fx":
			return true
		if a.begins_with("--no-world-fx="):
			return what in a.get_slice("=", 1).split(",")
	return false


## A round soft-edged blob, shared by every patch.
static func _soft_tex() -> Texture2D:
	if _tex == null:
		var gt := GradientTexture2D.new()
		gt.fill = GradientTexture2D.FILL_RADIAL
		gt.fill_from = Vector2(0.5, 0.5)
		gt.fill_to = Vector2(1.0, 0.5)
		gt.width = 64
		gt.height = 64
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		gt.gradient = g
		_tex = gt
	return _tex


# ---------------------------------------------------------------- sandstorms

func _setup_storm(spec: Dictionary) -> void:
	if spec.is_empty():
		return
	storm_spec = spec
	process_priority = 11   # after the clock's atmosphere update
	var gap: Array = spec.get("gap", [240.0, 600.0])
	storm_next = randf_range(float(gap[0]), float(gap[1]))
	_storm_fx()
	if OS.get_cmdline_user_args().has("--sandstorm"):
		start_storm()
		storm_k = 1.0


func _storm_len() -> float:
	return randf_range(float(storm_spec.get("min", 180.0)), float(storm_spec.get("max", 300.0)))


## Start a storm now (any time of day; the timer only starts them by day).
func start_storm(length := -1.0) -> void:
	if storm_spec.is_empty():
		return
	storm = true
	storms += 1
	storm_left = length if length > 0.0 else _storm_len()
	var a := randf() * TAU
	_wind = Vector3(cos(a), 0, sin(a))
	_aim_fx()
	print("HAZARD sandstorm %d starts (%d s)" % [storms, int(storm_left)])
	var main: Node = campaign.main
	if main != null and main.get("hud") != null:
		main.hud.show_banner("SANDSTORM", "Sight halved for both sides  ·  lancers can't lock on past %d m" % int(storm_spec.get("lock", 25.0)), 4.0)
	campaign.say(["RELAY: Sandstorm coming over the ridges. You won't see far in it, and neither will they."])


## End the storm now (it still fades out over RAMP s).
func end_storm() -> void:
	if not storm:
		return
	storm = false
	storm_left = 0.0
	var gap: Array = storm_spec.get("gap", [240.0, 600.0])
	storm_next = randf_range(float(gap[0]), float(gap[1]))
	print("HAZARD sandstorm %d ends" % storms)
	var player: Node3D = campaign.player
	if player != null and is_instance_valid(player) and player.has_method("notify"):
		player.notify("THE SANDSTORM PASSES")


func _process(delta: float) -> void:
	if storm_spec.is_empty():
		return
	var clock: Node = campaign.clock
	if storm:
		storm_left -= delta
		if storm_left <= 0.0:
			end_storm()
	elif clock != null and clock.phase == "day":
		storm_next -= delta
		# only one that can blow out before dusk
		var day_left: float = (0.5 - float(clock.t)) * float(clock.DAY_LENGTH) / maxf(float(clock.speed), 0.01)
		if storm_next <= 0.0 and day_left > float(storm_spec.get("min", 180.0)) + RAMP:
			start_storm(minf(_storm_len(), day_left - RAMP))
	storm_k = move_toward(storm_k, 1.0 if storm else 0.0, delta / RAMP)
	_apply_storm()


## Thicken and tint the fog, dim the sun, show the sand. Runs every frame
## while a storm is up, after the clock (which re-applies its own values
## every so often).
func _apply_storm() -> void:
	var at: Node = campaign.main.atmosphere if campaign.main != null else null
	if at == null:
		return
	var k := smoothstep(0.0, 1.0, storm_k)
	var on := k > 0.001
	_sand.visible = on
	_sand.emitting = on
	_dust.visible = on
	_dust.emitting = on
	if not on:
		if _applied:
			_applied = false
			_restore(at)
		return
	var cur: Dictionary = at._cur
	if cur.is_empty():
		return
	var env: Environment = at.env
	if not _applied:
		_clear_sky = Vector2(env.fog_sky_affect, env.volumetric_fog_sky_affect)
		_applied = true
	var base_fog: Color = cur.fog
	# sand in the light there is: tan by day, dull rust at dusk, dark at night
	var lum := clampf((base_fog.r + base_fog.g + base_fog.b) / 3.0 / 0.7, 0.06, 1.0)
	var sand := Color(SAND_COL.r * lum, SAND_COL.g * lum, SAND_COL.b * lum)
	env.fog_light_color = base_fog.lerp(base_fog.lerp(sand, 0.7), k)
	var vol: bool = at.vol_fog_on
	var base_d := float(cur.fog_density) * (0.45 if vol else 1.0)
	env.fog_density = lerpf(base_d, STORM_FOG * (0.51 if vol else 0.76), k)
	env.fog_height_density = lerpf(float(cur.fog_height_density), 0.0, k)
	env.fog_sun_scatter = lerpf(float(cur.sun_scatter), 0.35, k)
	# The dust scatters skylight even in the shadow of the mesa. Carry its
	# colour across the skyline and keep the spire visible through the veil.
	env.fog_sky_affect = lerpf(_clear_sky.x, 0.6, k)
	env.volumetric_fog_sky_affect = lerpf(_clear_sky.y, 0.51, k)
	var scattered := Color(0.49, 0.353, 0.243) * (lum * lum)
	env.volumetric_fog_emission = (cur.vfog_emission as Color).lerp(scattered, k)
	# volumetric fog scatters lamps and the flashlight: thinner and darker in
	# low light, or at night the sand around you glows
	env.volumetric_fog_density = lerpf(float(cur.vfog_density), STORM_VFOG * (0.25 + 0.75 * lum), k)
	env.volumetric_fog_albedo = (cur.vfog_albedo as Color).lerp(SAND_COL * (0.3 + 0.7 * lum), k)
	at.sun.light_energy = float(cur.sun_energy) * (1.0 - 0.5 * k)
	env.ambient_light_energy = float(cur.ambient_energy) * (1.0 - 0.2 * k)
	_sand_mat.albedo_color = Color(sand.r * 1.1, sand.g * 1.1, sand.b * 1.1, 0.5 * k)
	_dust_mat.albedo_color = Color(sand.r, sand.g, sand.b, 0.35 * k)
	var cam := get_viewport().get_camera_3d()
	if cam != null:
		var cp := cam.global_position
		_sand.global_position = cp - _wind * 16.0
		_dust.global_position = cp - _wind * 34.0 + Vector3.UP * 2.0


## Put back what the clock last applied.
func _restore(at: Node) -> void:
	var cur: Dictionary = at._cur
	if cur.is_empty():
		return
	var env: Environment = at.env
	env.fog_light_color = cur.fog
	env.fog_height_density = cur.fog_height_density
	env.fog_sun_scatter = cur.sun_scatter
	env.fog_sky_affect = _clear_sky.x
	env.volumetric_fog_sky_affect = _clear_sky.y
	env.volumetric_fog_emission = cur.vfog_emission
	env.volumetric_fog_density = cur.vfog_density
	env.volumetric_fog_albedo = cur.vfog_albedo
	env.ambient_light_energy = cur.ambient_energy
	at.sun.light_energy = cur.sun_energy
	at._apply_fog_density()


func _particles(pname: String, amount: int, life: float, box: Vector3, speed: Vector2, quad: Vector2, mat: Material) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.name = pname
	p.amount = amount
	p.lifetime = life
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = box
	p.spread = 10.0
	p.flatness = 0.7
	p.initial_velocity_min = speed.x
	p.initial_velocity_max = speed.y
	p.gravity = Vector3(0, -0.4, 0)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.3
	var q := QuadMesh.new()
	q.size = quad
	q.material = mat
	p.mesh = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visible = false
	p.emitting = false
	add_child(p)
	return p


## Sand streaks (small quads flying with the wind round the camera) and dust
## billows (big soft quads further out), tinted to the light by _apply_storm.
func _storm_fx() -> void:
	_sand_mat = StandardMaterial3D.new()
	_sand_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_sand_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_sand_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	_sand_mat.disable_receive_shadows = true
	_sand_mat.albedo_texture = _soft_tex()
	_sand = _particles("SandStreaks", 500, 1.6, Vector3(18, 5, 18), Vector2(14, 22), Vector2(0.6, 0.06), _sand_mat)
	_dust_mat = StandardMaterial3D.new()
	_dust_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_dust_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_dust_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	_dust_mat.disable_receive_shadows = true
	_dust_mat.albedo_texture = _soft_tex()
	_dust_mat.proximity_fade_enabled = true
	_dust_mat.proximity_fade_distance = 2.0
	_dust_mat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	_dust_mat.distance_fade_min_distance = 1.0
	_dust_mat.distance_fade_max_distance = 8.0
	_dust = _particles("DustBillows", 40, 6.0, Vector3(30, 3, 30), Vector2(8, 12), Vector2(12, 7), _dust_mat)
	_aim_fx()


func _aim_fx() -> void:
	if _sand != null:
		_sand.direction = _wind
		_dust.direction = _wind
