extends Node3D
## The Lancer Spire's reach down the canyon (the desert's; hazards.gd builds it
## for a zone with a spire_watch() spec: {reach, sweep}). While the Spire lives
## and its own fight hasn't started, its eye looks for the player from the far
## end of the zone. Nothing on the HUD says so:
##
## - Its light wanders along `sweep`, a thin red line with a red pool where it
##   lands, so anyone can see where it can reach.
## - Out in the open the light swings to the player and stays on them, the pool
##   round their feet brightening and drawing in, a whine climbing with it:
##   FIND s in the open, then CHARGE s.
## - The last LOCK s it holds still, white hot. Then it fires, and whatever is
##   within BLAST m of where it was pointing takes up to DAMAGE.
##
## Rock stops it. Get behind some before the lock and it shoots the rock; caught
## in the open, sprint out of the pool once it stops following. Sandstorms
## blind it past STORM of its reach. A Spire whose roots were cut
## (apex.weakened) takes half as long again to charge and to come back.
## It leaves the player alone at a captured outpost, in a holdout, uplink or
## sabotage already fighting them, and in a cutscene.
##
## Runs are repeatable: it draws no random numbers of its own.

const Effects = preload("res://scripts/effects.gd")
const Sfx = preload("res://scripts/sfx.gd")
const Difficulty = preload("res://scripts/difficulty.gd")

const FIND := 0.7
const CHARGE := 2.6
const LOCK := 0.75
const REST := 7.0
const DAMAGE := 34.0
const BLAST := 4.2
const STORM := 0.25
## Nearer than this the Spire's own arena is the threat.
const NEAR := 46.0
## Seconds from one point of the sweep to the next.
const LEG := 5.0
const RED := Color(1.0, 0.2, 0.08)

var campaign: Node
var reach := 480.0
var sweep: Array = []
## "sweep", "found", "charge", "lock" or "rest".
var state := "sweep"
## Seconds left in this state.
var left := 0.0
var aim := Vector3.ZERO
## Shots fired, and those that hurt the player (tests).
var shots := 0
var hits := 0

var _apex: Node
var _seen := 0.0
var _along := 0.0
var _look := 0.0
var _sees_now := false
var _end := Vector3.ZERO
var _beam: MeshInstance3D
var _beam_mat: ShaderMaterial
var _star: MeshInstance3D
var _star_mat: ShaderMaterial
var _pool: OmniLight3D
var _t := 0.0


func setup(spec: Dictionary) -> void:
	reach = float(spec.get("reach", reach))
	sweep = spec.get("sweep", [])
	for o in campaign.objectives:
		if o.kind == "apex":
			_apex = o
	_beam = MeshInstance3D.new()
	_beam.mesh = _shaft()
	_beam_mat = ShaderMaterial.new()
	_beam_mat.shader = preload("res://scripts/campaign/spire_beam.gdshader")
	_beam.material_override = _beam_mat
	_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_beam.custom_aabb = AABB(Vector3(-6, -6, -1), Vector3(12, 12, 2))
	add_child(_beam)
	_star = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	_star.mesh = q
	_star_mat = ShaderMaterial.new()
	_star_mat.shader = preload("res://scripts/campaign/spire_star.gdshader")
	_star.material_override = _star_mat
	_star.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_star.extra_cull_margin = 40.0
	add_child(_star)
	_pool = OmniLight3D.new()
	_pool.light_color = RED
	_pool.shadow_enabled = false
	_pool.omni_attenuation = 1.2
	add_child(_pool)
	if not sweep.is_empty():
		aim = sweep[0]


## A square tube one metre long down -z, open at both ends.
static func _shaft() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side in 2:
		var x := Vector3.RIGHT if side == 0 else Vector3.UP
		for k in [[-1.0, 0.0], [1.0, 0.0], [1.0, 1.0], [-1.0, 0.0], [1.0, 1.0], [-1.0, 1.0]]:
			st.set_uv(Vector2(k[0] * 0.5 + 0.5, k[1]))
			st.add_vertex(x * float(k[0]) + Vector3.FORWARD * float(k[1]))
	return st.commit()


## The Spire is standing and hasn't been met yet.
func awake() -> bool:
	return _apex != null and _apex.state == "dormant" and _apex.boss != null \
		and is_instance_valid(_apex.boss) and _apex.boss.alive


func eye() -> Vector3:
	return _apex.boss.global_position + Vector3.UP * _apex.boss.EYE_Y


## How far it can see: a sandstorm blinds it.
func sight() -> float:
	return reach * lerpf(1.0, STORM, float(campaign.hazards.storm_k))


## Is the player its business just now?
func _hunting(p: Node3D) -> bool:
	if p == null or not is_instance_valid(p) or not p.is_alive() or campaign.main.state != "playing":
		return false
	if campaign.cutscene != null and is_instance_valid(campaign.cutscene):
		return false
	if campaign.at_outpost():
		return false
	for o in campaign.objectives:
		if o.state == "active" and o.blocks_travel():
			return false
	return true


func _open_to(at: Vector3) -> bool:
	var from := eye()
	var d := from.distance_to(at)
	if d > sight() or d < NEAR:
		return false
	return _cast(from, at, 1).is_empty()


func _cast(from: Vector3, to: Vector3, mask: int) -> Dictionary:
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, mask))


func _slow() -> float:
	return 1.5 if _apex.weakened else 1.0


func _physics_process(delta: float) -> void:
	if not awake():
		visible = false
		state = "sweep"
		return
	visible = true
	_t += delta
	left -= delta
	var p: Node3D = campaign.player
	_look -= delta
	if _look <= 0.0:
		_look = 0.1
		_sees_now = _hunting(p) and _open_to(p.global_position + Vector3.UP * 1.2)
	match state:
		"sweep":
			_wander(delta)
			if _sees_now:
				_go("found", FIND)
		"found":
			# the light swings over to them; cover shakes it off
			aim = aim.lerp(p.global_position, 1.0 - exp(-6.0 * delta))
			if not _sees_now:
				_go("sweep", 0.0)
			elif left <= 0.0:
				_go("charge", CHARGE * _slow())
				_sound("lancer_charge", 4.0, 0.55)
		"charge":
			if _sees_now:
				aim = aim.lerp(p.global_position + _drift(p) * 0.35, 1.0 - exp(-5.0 * delta))
			if left <= 0.0:
				_go("lock", LOCK)
				_sound("lancer_charge", 7.0, 1.1)
		"lock":
			if left <= 0.0:
				_fire(p)
				_go("rest", REST * _slow() * Difficulty.v("fire_delay"))
		"rest":
			_wander(delta)
			if left <= 0.0:
				_go("sweep", 0.0)
	_draw_light()


func _go(s: String, t: float) -> void:
	state = s
	left = t


func _drift(p: Node3D) -> Vector3:
	return (p as CharacterBody3D).velocity * Vector3(1, 0, 1) if p is CharacterBody3D else Vector3.ZERO


## The light goes back and forth along the sweep.
func _wander(delta: float) -> void:
	if sweep.size() < 2:
		return
	_along += delta / LEG
	var n := sweep.size() - 1
	var at := pingpong(_along, float(n))
	var i := mini(int(at), n - 1)
	var to: Vector3 = (sweep[i] as Vector3).lerp(sweep[i + 1], smoothstep(0.0, 1.0, at - i))
	aim = aim.lerp(to, 1.0 - exp(-1.5 * delta))


## Heard from the player's side of the canyon: the Spire is far past where a
## sound carries.
func _sound(clip: String, level: float, pitch: float) -> void:
	var p: Node3D = campaign.player
	if p == null or not is_instance_valid(p):
		return
	Sfx.play_at(self, clip, p.global_position + (eye() - p.global_position).limit_length(14.0), level, pitch)


func _fire(p: Node3D) -> void:
	shots += 1
	var from := eye()
	var dir := (aim + Vector3.UP * 0.4 - from).normalized()
	var hit := _cast(from, from + dir * reach, 1)
	var end: Vector3 = hit.position if not hit.is_empty() else aim
	var up: Vector3 = hit.normal if not hit.is_empty() else Vector3.UP
	Effects.tracer(self, from, end, Color(1.0, 0.4, 0.2), 0.9)
	Effects.flash(self, end + up * 1.2, Color(1.0, 0.35, 0.15), 9.0, 16.0, 0.45)
	Effects.burst(self, end, up, Color(1.0, 0.4, 0.15), 26, 9.0, 0.6, 0.09)
	Effects.smoke(self, end + up * 0.4, 14, 1.4, 2.2)
	_sound("lancer_fire", 8.0, 0.6)
	if p == null or not is_instance_valid(p) or not p.is_alive():
		return
	var chest := p.global_position + Vector3.UP * 1.0
	var d := end.distance_to(chest)
	if d < 30.0:
		p.add_shake(clampf(0.7 - d / 45.0, 0.1, 0.6))
	# from just off the ground it hit, so the lip of that doesn't shield them
	if d >= BLAST or not _cast(end + up * 0.5, chest, 1).is_empty():
		return
	hits += 1
	p.take_damage(DAMAGE * clampf(1.25 - d / BLAST, 0.35, 1.0) * Difficulty.v("dmg"), "plasma", from, end)


# ---------------------------------------------------------------- the light

func _draw_light() -> void:
	var from := eye()
	var to := aim + Vector3.UP * 0.4
	var dir := (to - from).normalized()
	var hit := _cast(from, from + dir * (from.distance_to(to) + 40.0), 1)
	_end = hit.position if not hit.is_empty() else to
	# 0 searching, up to 1 through the charge, 2 locked
	var heat := 0.0
	match state:
		"found":
			heat = 0.25
		"charge":
			heat = lerpf(1.0, 0.3, clampf(left / (CHARGE * _slow()), 0.0, 1.0))
		"lock":
			heat = 2.0
	var dim := 1.0 - 0.85 * float(campaign.hazards.storm_k)
	if state == "rest":
		dim *= 0.35
	_beam.global_position = from
	Effects.safe_look_at(_beam, _end)
	var wide := lerpf(0.22, 0.5, clampf(heat, 0.0, 1.0)) if heat < 2.0 else 0.8
	_beam.scale = Vector3(wide, wide, maxf(from.distance_to(_end), 0.1))
	var flicker := 0.8 + 0.2 * sin(_t * (8.0 + 30.0 * minf(heat, 1.0)))
	_beam_mat.set_shader_parameter("heat", heat)
	_beam_mat.set_shader_parameter("level", dim * flicker * (0.3 + 0.55 * minf(heat, 1.0) + (0.8 if heat >= 2.0 else 0.0)))
	_star.global_position = from
	_star_mat.set_shader_parameter("level", dim * (0.75 + 0.15 * sin(_t * 1.7) + 0.9 * heat))
	var n: Vector3 = hit.normal if not hit.is_empty() else Vector3.UP
	_pool.global_position = _end + n * lerpf(2.4, 1.3, clampf(heat, 0.0, 1.0))
	_pool.omni_range = lerpf(9.0, 6.0, clampf(heat, 0.0, 1.0))
	_pool.light_energy = dim * flicker * (1.6 + 5.0 * heat)
	_pool.light_color = RED.lerp(Color(1.0, 0.75, 0.55), clampf(heat - 1.0, 0.0, 1.0))
