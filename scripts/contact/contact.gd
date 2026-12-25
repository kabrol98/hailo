extends Node
## Boots and bullets meeting the world. Keeps the walking cadence, asks the
## level's surfaces.gd what was touched, and answers with a clip from that
## surface's family and a pooled effect (spray.gd).
##
## Purely cosmetic: it changes no damage, hearing or movement, and every choice
## it makes comes from its own random stream. Levels without `surfaces` keep
## the biome step pair and Effects.impact.

const Levels = preload("res://scripts/levels.gd")
const Sfx = preload("res://scripts/sfx.gd")
const Spray = preload("res://scripts/contact/spray.gd")
const Surfaces = preload("res://scripts/contact/surfaces.gd")

## A foot came down: what on, where, and how hard (0..1).
signal stepped(id: StringName, at: Vector3, force: float)
## One shot's hits on one surface: what, where, and how many pellets.
signal struck(id: StringName, at: Vector3, pellets: int)

const STRIDE := 1.8
const SPRINT_STRIDE := 2.15
## Across an edge, onto a plate or into water, the next foot comes down after
## this much stride instead of a full one, so the new surface answers near it.
const EARLY := 1.05
## Slower than this at touchdown is a kerb, not a jump.
const LANDING := 3.4
const KNEE_DEEP := 0.2
const STEP_VOICES := 4
const HIT_VOICES := 8
## Impacts are heard after the shot, as they would be: this long at least, so
## the rifle's crack doesn't cover them.
const LAG := 0.035
const SOUND_SPEED := 343.0
## A Lancer winding up near by is worth more than the player's own boots.
const HUSH := -5.0
const HUSH_RANGE := 45.0

const STEPS := {&"earth": "earth", &"sand": "earth", &"deck": "deck", &"metal": "metal",
	&"stone": "stone", &"wood": "wood", &"snow": "snow", &"ice": "ice"}
## What a round knocks loose. clods: count, size and colour of the pieces;
## dust: colour and opacity of the puff; jet: how far it spurts off the
## surface before it hangs; sky: lit like spray; sparks: hot streaks.
const HITS := {
	&"earth": {"clip": "hit_dirt", "clods": 9, "size": 0.042, "color": Color(0.25, 0.18, 0.115), "dust": Color(0.74, 0.6, 0.45, 0.74), "jet": 1.0},
	&"sand": {"clip": "hit_dirt", "pitch": 1.12, "clods": 7, "size": 0.03, "color": Color(0.55, 0.46, 0.3), "dust": Color(0.64, 0.55, 0.4, 0.62), "jet": 0.9},
	&"stone": {"clip": "hit_stone", "clods": 7, "size": 0.028, "color": Color(0.33, 0.32, 0.29), "dust": Color(0.66, 0.64, 0.58, 0.6), "jet": 0.6},
	&"wood": {"clip": "hit_wood", "clods": 9, "size": 0.03, "color": Color(0.6, 0.44, 0.27), "dust": Color(0.56, 0.45, 0.33, 0.44), "jet": 0.4, "streak": 0.6},
	&"metal": {"clip": "hit_metal", "sparks": 5},
	&"deck": {"clip": "hit_metal", "pitch": 0.86, "sparks": 5},
	&"snow": {"clip": "hit_snow", "clods": 8, "size": 0.032, "color": Color(0.8, 0.84, 0.9), "dust": Color(1.45, 1.8, 2.3, 0.75), "jet": 1.1, "sky": true},
	&"ice": {"clip": "hit_ice", "clods": 7, "size": 0.021, "color": Color(0.6, 0.76, 0.84), "dust": Color(1.4, 1.8, 2.3, 0.55), "jet": 0.5, "streak": 0.4, "sky": true},
	&"water": {"clip": "hit_water"},
}
const SPARK := Color(1.0, 0.62, 0.26)
## Over 1: white water gathers more light than the sheet it came from. A round's
## plume has to show against the glare of the open creek, so it is whiter yet.
const FOAM := Color(1.5, 1.56, 1.52, 0.8)
const PLUME := Color(3.2, 3.3, 3.25, 0.9)

## --contact=off|sound|sight picks one half (or neither) for matched takes.
static var mode := "both"

var main: Node
var surfaces: Surfaces
var spray: Spray
## Headless runs keep the logic and skip the playback.
var silent := false

var _rng := RandomNumberGenerator.new()
var _steps: Array[AudioStreamPlayer] = []
var _hits: Array[AudioStreamPlayer3D] = []
var _due := PackedFloat32Array()
var _step_i := 0
var _hit_i := 0
var _last := {}
var _stride := 0.0
var _foot := 0
## What the last foot came down on, "" for solid ground.
var _cover := &""
var _fall := 0.0
var _settled := false
var _attached := false
var _heard := {}
var _dust_at := Vector3.INF
var _dust_t := 0.0


func _init() -> void:
	name = "Contact"
	add_to_group("contact")
	_rng.seed = 3021
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--contact="):
			mode = arg.get_slice("=", 1)


func _ready() -> void:
	silent = DisplayServer.get_name() == "headless"
	for i in STEP_VOICES:
		var p := AudioStreamPlayer.new()
		p.bus = "Effects"
		p.add_to_group("game_audio")
		add_child(p)
		_steps.append(p)
	for i in HIT_VOICES:
		var p := AudioStreamPlayer3D.new()
		p.bus = "Effects"
		p.add_to_group("game_audio")
		p.unit_size = 7.0
		p.max_db = -2.0
		p.attenuation_filter_cutoff_hz = 7000.0
		p.max_distance = 90.0
		add_child(p)
		_hits.append(p)
	_due.resize(HIT_VOICES)


## The level is built after this node. Pick up its surfaces once it is there.
func attach(arena: Node) -> void:
	_attached = true
	if mode != "off":
		surfaces = arena.get("surfaces")
		if surfaces == null:
			surfaces = Surfaces.survey(arena)
	if surfaces != null and mode != "sound":
		spray = Spray.new()
		main.world.add_child(spray)


func _physics_process(delta: float) -> void:
	if not _attached and main.arena != null:
		attach(main.arena)
	if get_tree().paused:
		# Also while main.finish() waits for the mixer to let go of its clips.
		return
	_dust_t += delta
	for i in HIT_VOICES:
		if _due[i] > 0.0:
			_due[i] -= delta
			if _due[i] <= 0.0 and not silent:
				_hits[i].play()
	if main.state == "playing":
		track(main.player, delta)
	else:
		# Dead: the respawn point is not where this stride or fall would end.
		_stride = 0.0
		_fall = 0.0


# ---------------------------------------------------------------- boots

## One tick of walking. Tests call this with their own delta.
func track(player: CharacterBody3D, delta: float) -> void:
	if not player.alive:
		return
	if not player.is_on_floor():
		_fall = maxf(_fall, -player.velocity.y)
		return
	var fell := _fall
	_fall = 0.0
	var foot := player.global_position
	var speed := Vector2(player.velocity.x, player.velocity.z).length()
	var landed := surfaces != null and _settled and fell > LANDING
	_settled = true
	_stride += speed * delta
	var cover := surfaces.cover(foot) if surfaces != null else &""
	var needed := EARLY if cover != _cover else (SPRINT_STRIDE if player.sprinting else STRIDE)
	if _stride < needed and not landed:
		return
	var entering := cover != _cover
	_cover = cover
	_stride = 0.0
	_foot = 1 - _foot
	_step(player, foot, speed, fell if landed else 0.0, entering)


func _step(player: CharacterBody3D, foot: Vector3, speed: float, fell: float, entering: bool) -> void:
	var gain := -18.0 if player.crouching else -9.0
	var pitch := 1.08 if player.sprinting else 1.0
	var id := &""
	if surfaces != null:
		id = surfaces.under(foot, player.get_world_3d().direct_space_state, [player.get_rid()])
	if id == &"":
		# Steps have their own cadence and never draw from gameplay's random stream.
		var biome: String = Levels.current if Levels.current in main.soundscape.ROOMS else "jungle"
		_play_step(Sfx.get_stream("step_%s_%d" % [biome, _foot]), gain, pitch)
		stepped.emit(id, foot, 0.0)
		return
	var force := clampf(speed / player.SPRINT_SPEED, 0.0, 1.0)
	if fell > 0.0:
		force = clampf(fell / 9.0, 0.45, 1.0)
		gain = -6.0
		pitch = 0.92
	var clip: String = STEPS.get(id, "")
	if id == &"water":
		# The boot that is coming down leads the body by about half a pace.
		var ahead := player.velocity.slide(Vector3.UP).limit_length(1.0) * 0.36
		var toe := foot + ahead + player.global_basis.x * (0.13 if _foot == 0 else -0.13)
		if surfaces.depth_at(toe) > 0.0:
			foot = toe
		var depth := surfaces.depth_at(foot)
		# The first boot in breaks the surface, however deep it lands.
		clip = "wade" if depth > KNEE_DEEP and not entering else "splash"
		gain += lerpf(-4.0, 0.0, force)
		# A dash or the grapple crosses the creek at up to 47 m/s. Water thrown at
		# that speed lands 30 m away.
		_wet_step(Vector3(foot.x, surfaces.sheet_y, foot.z), player.velocity.limit_length(player.SPRINT_SPEED), force, depth, fell > 0.0, entering)
	if mode != "sight":
		_play_step(_clip(clip), gain + _hush() + _rng.randf_range(-1.2, 0.8), pitch * _rng.randf_range(0.96, 1.04))
	stepped.emit(id, foot, force)


func _hush() -> float:
	for enemy: Node3D in get_tree().get_nodes_in_group("enemy"):
		var windup: Variant = enemy.get("charge_t")
		if windup != null and windup > 0.0 and enemy.global_position.distance_to(main.player.global_position) < HUSH_RANGE:
			return HUSH
	return 0.0


func _play_step(stream: AudioStream, gain: float, pitch: float) -> void:
	var p := _steps[_step_i]
	_step_i = (_step_i + 1) % STEP_VOICES
	p.stream = stream
	p.volume_db = gain
	p.pitch_scale = pitch
	if not silent:
		p.play()


# ---------------------------------------------------------------- bullets

## What a shot from `from` struck, or {} for flesh, shields and anything the
## level hasn't registered: those keep their own feedback.
func strike(from: Vector3, hit: Dictionary) -> Dictionary:
	var body: Object = hit.collider
	if surfaces == null or body == null or body.has_method("take_damage"):
		return {}
	return surfaces.struck(from, hit)


## A single projectile or beam keeps its existing discharge and its random
## draws. Add only the pooled material response at the visible point of impact.
static func impact(node: Node, from: Vector3, hit: Dictionary) -> Vector3:
	var contact := node.get_tree().get_first_node_in_group("contact")
	if contact != null:
		var what: Dictionary = contact.strike(from, hit)
		if not what.is_empty():
			contact.land(what)
			contact.settle()
			return what.at
	return hit.position


## Shows one hit. `share` is below 1 for a shotgun pellet. Call settle() once
## the whole shot has landed.
func land(what: Dictionary, share := 1.0) -> void:
	var at: Vector3 = what.at
	var seen: Array = _heard.get(what.id, [])
	if seen.is_empty():
		_heard[what.id] = [at, 1]
	else:
		seen[1] += 1
	if spray == null:
		return
	if what.id == &"water":
		_wet_hit(at, share)
	else:
		_dry_hit(what.id, at, what.normal, share)


## One sound per surface per shot, however many pellets reached it.
func settle() -> void:
	for id: StringName in _heard:
		var at: Vector3 = _heard[id][0]
		var pellets: int = _heard[id][1]
		if mode != "sight":
			var spec: Dictionary = HITS[id]
			_play_hit(_clip(spec.clip), at, -7.0 + _hush() + 1.5 * minf(pellets - 1, 3),
				float(spec.get("pitch", 1.0)) * _rng.randf_range(0.93, 1.07))
		struck.emit(id, at, pellets)
	_heard.clear()


func _play_hit(stream: AudioStream, at: Vector3, gain: float, pitch: float) -> void:
	var i := _hit_i
	_hit_i = (_hit_i + 1) % HIT_VOICES
	var p := _hits[i]
	p.stop()
	p.stream = stream
	p.volume_db = gain
	p.pitch_scale = pitch
	p.global_position = at
	var ear: Vector3 = main.player.camera.global_position
	_due[i] = LAG + ear.distance_to(at) / SOUND_SPEED


## A clip from a family, never the one it played last.
func _clip(family: String) -> AudioStreamWAV:
	var count: int = Sfx.CONTACT[family]
	var last: int = _last.get(family, -1)
	var i := _rng.randi_range(0, count - 1 if last < 0 else count - 2)
	if last >= 0 and i >= last:
		i += 1
	_last[family] = i
	return Sfx.contact_clip(family, i)


# ---------------------------------------------------------------- effects

func _wet_step(at: Vector3, vel: Vector3, force: float, depth: float, landed: bool, entering: bool) -> void:
	if spray == null:
		return
	at.y += 0.008
	spray.ripple(at, lerpf(2.3, 4.4, force), lerpf(0.45, 1.05, force), lerpf(1.2, 1.7, force), _rng.randf())
	# A creeping boot only parts the water.
	if force < 0.36 and not landed:
		return
	var along := vel.slide(Vector3.UP)
	# The boot shoves a low wave on ahead. With the head up the water only comes
	# into view 2 m out, so this is what a level gaze sees of a step.
	var push := lerpf(0.6, 1.0, force) * (1.0 if entering or landed else 0.55)
	spray.surge(at, along * 0.55, lerpf(3.6, 5.2, force), push, 0.8, _rng.randf())
	var shallow := 1.0 - smoothstep(0.25, 0.6, depth) * 0.4
	var count := int(lerpf(9.0, 26.0, force) * shallow)
	for i in count:
		var side := Vector2.from_angle(_rng.randf() * TAU)
		var out := Vector3(side.x, 0.0, side.y) * _rng.randf_range(0.3, 1.0) * lerpf(0.7, 1.9, force)
		var up := lerpf(1.3, 3.5, force) * _rng.randf_range(0.45, 1.0)
		var v := out + along * _rng.randf_range(0.45, 1.0) + Vector3.UP * up
		# Many fine drops and a few fat ones.
		spray.fleck(at + out * 0.05, v, 0.007 + 0.013 * pow(_rng.randf(), 2.5), FOAM, 2.0 * up / 9.8 + 0.03,
			{"floor": at.y, "streak": 0.55, "drag": 0.5, "wet": 1.0, "seed": _rng.randf()})
	# The leading foot kicks some of it on ahead of the runner, up into view.
	for i in int(26.0 * smoothstep(0.25, 0.9, force) * shallow):
		var up := lerpf(2.1, 3.1, force) * _rng.randf_range(0.7, 1.0)
		var v := along * _rng.randf_range(1.12, lerpf(1.7, 1.42, force)) + along.cross(Vector3.UP).normalized() * _rng.randf_range(-1.1, 1.1) + Vector3.UP * up
		spray.fleck(at, v, 0.009 + 0.021 * pow(_rng.randf(), 2.0), FOAM, 2.0 * up / 9.8 + 0.03,
			{"floor": at.y, "streak": 0.3, "drag": 0.15, "wet": 1.0, "seed": _rng.randf()})
	if force > 0.55:
		spray.puff(at + along * 0.03 + Vector3.UP * 0.08, along * 0.7 + Vector3.UP * 0.5, 0.18, lerpf(0.4, 0.85, force),
			Color(FOAM, 0.16 * force), 0.42, at.y, _rng.randf_range(-1.0, 1.0), _rng.randf(), -1.0)


func _wet_hit(at: Vector3, share: float) -> void:
	at.y += 0.008
	spray.ripple(at, 2.8 * lerpf(0.7, 1.0, share), 0.95 * lerpf(0.6, 1.0, share), 1.3, _rng.randf())
	# A narrow column straight up, whatever the angle of the shot.
	for i in int(24.0 * share):
		var side := Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(0.05, 0.95)
		var up := _rng.randf_range(1.4, 4.6) * lerpf(0.75, 1.0, share)
		spray.fleck(at, Vector3(side.x, up, side.y), 0.012 + 0.021 * pow(_rng.randf(), 2.0), PLUME, 2.0 * up / 9.8 + 0.02,
			{"floor": at.y, "streak": 0.5, "drag": 0.35, "wet": 1.0, "seed": _rng.randf()})
	# No two alike, or a shotgun's four stand in a row like candles.
	var rise := Vector3(_rng.randf_range(-0.22, 0.22), 1.0, _rng.randf_range(-0.22, 0.22)) * lerpf(0.7, 1.0, share) * _rng.randf_range(0.6, 1.15)
	for i in 4:
		spray.puff(at + Vector3.UP * 0.02, rise * (0.6 + 1.7 * i), 0.08, 0.34 - 0.055 * i,
			Color(PLUME, 0.62), 0.3 + 0.045 * i, at.y, 0.0, _rng.randf(), -1.0, 0.5 + 0.7 * i)


func _dry_hit(id: StringName, at: Vector3, normal: Vector3, share: float) -> void:
	var spec: Dictionary = HITS[id]
	var floor_y := at.y - 40.0 if normal.y < 0.5 else at.y
	var side := normal.cross(Vector3.UP if absf(normal.y) < 0.9 else Vector3.RIGHT).normalized()
	var other := normal.cross(side)
	if spec.has("sparks"):
		# One flash and a few short streaks, gone before the next round.
		spray.puff(at + normal * 0.04, Vector3.ZERO, 0.08, 0.3, Color(SPARK, 0.95), 0.06, at.y - 40.0, 0.0, _rng.randf(), 4.2)
		for i in maxi(2, int(float(spec.sparks) * share)):
			var v := normal * _rng.randf_range(1.2, 4.2) + side * _rng.randf_range(-3.4, 3.4) + other * _rng.randf_range(-3.4, 3.4)
			spray.fleck(at + normal * 0.02, v, 0.013, Color(SPARK, 0.95), _rng.randf_range(0.1, 0.22),
				{"floor": floor_y, "streak": 3.0, "drag": 3.0, "glow": 5.5, "seed": _rng.randf()})
		return
	for i in maxi(2, int(float(spec.clods) * share)):
		var v := normal * _rng.randf_range(1.2, 4.6) + side * _rng.randf_range(-1.35, 1.35) + other * _rng.randf_range(-1.35, 1.35)
		var tone := _rng.randf_range(0.6, 1.5)
		var color: Color = spec.color
		spray.fleck(at + normal * 0.02, v, float(spec.size) * _rng.randf_range(0.45, 1.25), Color(color.r * tone, color.g * tone, color.b * tone, 1.0),
			_rng.randf_range(0.42, 0.8), {"floor": floor_y, "streak": spec.get("streak", 0.0), "seed": _rng.randf()})
	var dust: Color = spec.dust
	var ground := at.y - (0.0 if normal.y >= 0.5 else 40.0)
	var light := -1.0 if spec.has("sky") else 0.0
	# The spurt says where the round went. It is gone in a quarter of a second.
	for i in 3:
		var reach := float(spec.jet) * (1.0 + i) * lerpf(0.7, 1.0, share)
		spray.puff(at + normal * 0.05, normal * reach * 2.4, 0.06, 0.2 + 0.05 * i, dust, 0.24 + 0.03 * i, ground, 0.0, _rng.randf(), light, 0.4 + 0.4 * i)
	# Rapid fire into one spot must not build a cloud in front of the target:
	# the dust that is still hanging there will do.
	if _dust_t < 0.17 and _dust_at.distance_to(at) < 0.9:
		return
	_dust_t = 0.0
	_dust_at = at
	dust.a *= 0.62
	spray.puff(at + normal * 0.1, normal * 0.85 + Vector3.UP * 0.25, 0.14, 0.62 * lerpf(0.8, 1.0, share), dust, 0.55,
		ground, _rng.randf_range(-0.7, 0.7), _rng.randf(), light)
