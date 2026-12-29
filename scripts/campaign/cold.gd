extends Node
## Frost's biome hazard (design doc "Biome hazards"): cold at night, and
## blizzards. hazards.gd makes one for a zone whose script has heat_sources().
##
## - Cold: at night, or in a blizzard, the player's shield recharges
##   COLD_SHIELD times as fast (30% slower) unless they stand near heat: a
##   fire drum, the station's heaters, a burning wreck (the zone's
##   heat_sources(): [position, radius]) or any captured outpost (warm within
##   OUTPOST_WARM m). Sets player.shield_rate_mult; the HUD shows COLD / WARM.
## - Blizzards: every `every` s (the zone's blizzards()) one may blow in with
##   `chance`, for `length` s; it ramps in and out over RAMP s. While it
##   blows, the fog thickens to BLIZ_FOG times its density, the snowfall
##   thickens and speeds up, and enemy sight ranges drop to BLIZ_SIGHT
##   (hazards.weather_sight(); director.gd applies it).
## - A zone can open in one (blizzards()'s `opening`, seconds): the first
##   arrival, with nothing done yet and nobody far from the start, is into a
##   whiteout that clears as you set out. It isn't called out.
##
## Flags: --blizzard starts one at once (it lasts until the run ends),
## --no-blizzard never rolls one, --blizzard-odds=<0..1> sets the roll's chance.
## Not saved: weather is weather.

const COLD_SHIELD := 0.7
const OUTPOST_WARM := 16.0
const RAMP := 8.0
const BLIZ_FOG := 7.0
const BLIZ_VFOG := 4.0
const BLIZ_SIGHT := 0.55
const BLIZ_COL := Color(0.8, 0.85, 0.92)
const TICK := 0.25

var campaign: Node
var arena: Node
## [{at: Vector3, r: float}]
var sources: Array = []
var cfg := {"chance": 0.35, "every": 300.0, "length": [90.0, 150.0]}
## The player is cold right now (night or blizzard, no heat near).
var cold := false
## Night or blizzard, and the player is by a fire / at an outpost.
var warm := false
## Blizzard intensity 0..1, and how long the current one still blows.
var blizzard := 0.0
var bliz_left := 0.0
## Blizzards started this session (tests).
var blizzards := 0
var force_roll := false
var _no_blizzard := false
var _forever := false
var _roll_t := 0.0
var _t := 0.0
var _told := false
var _snow_base := {}
var _applied := 0.0
var _sky_base := -1.0
var _opened := false


func setup() -> void:
	arena = campaign.arena
	for s in arena.heat_sources():
		var p: Vector3 = s[0]
		sources.append({"at": Vector3(p.x, arena.floor_at(p), p.z), "r": float(s[1])})
	if arena.has_method("blizzards"):
		cfg.merge(arena.blizzards(), true)
	_roll_t = float(cfg.every)
	for a in OS.get_cmdline_user_args():
		if a == "--blizzard":
			_forever = true
			start_blizzard(1e9)
			blizzard = 1.0
		elif a == "--no-blizzard":
			_no_blizzard = true
		elif a.begins_with("--blizzard-odds="):
			cfg["chance"] = clampf(float(a.get_slice("=", 1)), 0.0, 1.0)
	var snow = arena.get("snow")
	if snow is CPUParticles3D:
		_snow_base = {"amount": snow.amount, "vmin": snow.initial_velocity_min, "vmax": snow.initial_velocity_max,
			"extents": snow.emission_box_extents}


## Is `p` near heat (a fire, a heater, a burning wreck or a captured outpost)?
func warm_at(p: Vector3) -> bool:
	for s in sources:
		var q: Vector3 = s.at
		if absf(p.y - q.y) < 4.0 and Vector2(p.x - q.x, p.z - q.z).length() <= float(s.r):
			return true
	if campaign != null:
		for o in campaign.outposts:
			if o.captured and Vector2(p.x - o.at.x, p.z - o.at.z).length() <= OUTPOST_WARM:
				return true
	return false


## Night, or a blizzard blowing: the cold bites away from heat.
func cold_out() -> bool:
	var night: bool = campaign != null and campaign.clock != null and campaign.clock.phase == "night"
	return night or blizzard > 0.5


func sight_mult() -> float:
	return lerpf(1.0, BLIZ_SIGHT, blizzard)


func start_blizzard(secs := -1.0) -> void:
	if secs < 0.0:
		var l: Array = cfg.length
		secs = randf_range(float(l[0]), float(l[1]))
	bliz_left = secs
	blizzards += 1
	print("HAZARD blizzard for %.0f s" % secs)
	if campaign != null and secs < 1e8:
		campaign.call_out("blizzard")


## Nothing in the zone is started or done, and the player stands at the start.
func _first_arrival() -> bool:
	if campaign.director == null or not campaign.director.enabled or campaign.player == null:
		return false
	for o in campaign.objectives:
		if o.state != "dormant":
			return false
	var at: Vector3 = arena.LANDING
	return Vector2(campaign.player.global_position.x - at.x, campaign.player.global_position.z - at.z).length() < 30.0


func stop_blizzard() -> void:
	bliz_left = 0.0


func _physics_process(delta: float) -> void:
	if campaign == null:
		return
	if not _opened:
		_opened = true
		if cfg.has("opening") and not _no_blizzard and not _forever and _first_arrival():
			bliz_left = float(cfg.opening)
			blizzard = 1.0
	# blizzard: roll, blow, ramp
	if bliz_left > 0.0:
		if not _forever:
			bliz_left -= delta
	else:
		_roll_t -= delta
		if _roll_t <= 0.0:
			_roll_t = float(cfg.every)
			var live: bool = force_roll or (campaign.director != null and campaign.director.enabled)
			if live and not _no_blizzard and randf() < float(cfg.chance):
				start_blizzard()
	var want := 1.0 if bliz_left > 0.0 else 0.0
	blizzard = move_toward(blizzard, want, delta / RAMP)
	_t -= delta
	if _t > 0.0:
		return
	_t = TICK
	var player: Node3D = campaign.player
	if player == null or not is_instance_valid(player) or not player.is_alive():
		return
	var out := cold_out()
	var near := warm_at(player.global_position)
	cold = out and not near
	warm = out and near
	player.set("shield_rate_mult", COLD_SHIELD if cold else 1.0)
	if cold and not _told:
		_told = true
		campaign.call_out("cold")


func _process(_delta: float) -> void:
	if blizzard <= 0.0 and _applied <= 0.0:
		return
	_apply_weather()


## Thicken the fog and the snowfall by the blizzard's intensity, over the
## atmosphere's current values (it rewrites them when the clock moves on).
func _apply_weather() -> void:
	var atm: Node = campaign.main.atmosphere if campaign.main != null else null
	if atm == null:
		return
	var b := blizzard
	_applied = b
	var cur: Dictionary = atm.get("_cur")
	if cur == null or cur.is_empty():
		return
	var env: Environment = atm.env
	var vol: bool = atm.vol_fog_on
	var base_col: Color = cur.fog
	var lum := clampf(base_col.get_luminance() * 1.6 + 0.08, 0.08, 1.0)
	env.fog_density = float(cur.fog_density) * (0.45 if vol else 1.0) * lerpf(1.0, BLIZ_FOG, b)
	env.fog_light_color = base_col.lerp(BLIZ_COL * lum, b * 0.85)
	env.fog_height_density = lerpf(float(cur.fog_height_density), 0.0, b * 0.8)
	# fog the sky too, or the ridges stand out against it as a hard edge
	if _sky_base < 0.0:
		_sky_base = env.fog_sky_affect
	env.fog_sky_affect = lerpf(_sky_base, 0.9, b)
	env.volumetric_fog_density = float(cur.vfog_density) * lerpf(1.0, BLIZ_VFOG, b)
	var snow = arena.get("snow")
	if snow is CPUParticles3D and not _snow_base.is_empty():
		var p := snow as CPUParticles3D
		var amount := int(_snow_base.amount) * (3 if b > 0.3 else 1)
		if p.amount != amount:
			p.amount = amount
		p.initial_velocity_min = float(_snow_base.vmin) * lerpf(1.0, 2.6, b)
		p.initial_velocity_max = float(_snow_base.vmax) * lerpf(1.0, 2.6, b)
		p.emission_box_extents = (_snow_base.extents as Vector3) * lerpf(1.0, 0.7, b)
	if b <= 0.0:
		_applied = 0.0
		_sky_base = -1.0


## The HUD's line: [text, colour], or [] when there's nothing to say.
func status() -> Array:
	if blizzard > 0.3 and cold:
		return ["COLD", Color(0.6, 0.85, 1.0)]
	if blizzard > 0.3:
		return ["WARM", Color(1.0, 0.7, 0.35)]
	if cold:
		return ["COLD", Color(0.6, 0.85, 1.0)]
	if warm:
		return ["WARM", Color(1.0, 0.7, 0.35)]
	return []
