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

const ColdScript = preload("res://scripts/campaign/cold.gd")

const TOP := 3.0
const SIGHT := 0.5
const VIS_RANGE := 170.0
const HAZE_COL := Color(0.62, 0.7, 0.42, 0.55)

var campaign: Node
var arena: Node
## [{at: Vector3 (ground at the centre), r, top}]
var patches: Array = []
var _in := false
var _told := false
var _t := 0.0
## Frost's cold and blizzards (campaign/cold.gd), for a zone with heat_sources().
var cold: Node = null


func setup() -> void:
	arena = campaign.arena
	if arena.has_method("heat_sources"):
		cold = ColdScript.new()
		cold.name = "Cold"
		cold.campaign = campaign
		add_child(cold)
		cold.setup()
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


## An enemy's sight multiplier: halved if it or the player is in the fog.
func sight_mult(enemy_pos: Vector3, player_pos: Vector3) -> float:
	return SIGHT if in_fog(enemy_pos) or in_fog(player_pos) else 1.0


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
