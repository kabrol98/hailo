extends "res://scripts/campaign/objective.gd"
## An uplink (design doc "Uplinks"): a relay mast (the zone builds the mast
## itself, so the navmesh bakes around it). Standing within RADIUS m charges it
## over CHARGE_TIME s; outside, the charge decays DECAY per second. While it
## charges, light Thorn waves come at it from fixed directions. Charged, it
## reveals the objectives in `reveals` and becomes a fast-travel point.
##
## Spec (from the zone script's uplinks()):
##   {id, title, center: Vector3, reveals: [objective ids], waves: [[types], ...],
##    approaches: [Vector3] (where the waves come from)}

const Nav = preload("res://scripts/nav.gd")
const EnemyFactory = preload("res://scripts/enemy_factory.gd")

const RADIUS := 8.0
const CHARGE_TIME := 60.0
const DECAY := 0.02
## Charge fractions at which each wave comes.
const WAVE_AT := [0.08, 0.4, 0.72]

var progress := 0.0
var waves: Array = []
var approaches: Array = []
var enemies: Array = []
var _wave_i := 0
var _ring: MeshInstance3D
var _ring_mat: StandardMaterial3D
var _light: OmniLight3D


func _init() -> void:
	kind = "uplink"
	radius = RADIUS


func _build(spec: Dictionary) -> void:
	waves = spec.get("waves", [["stalker", "stalker"], ["trooper", "stalker", "stalker"], ["trooper", "trooper", "stalker"]])
	approaches = spec.get("approaches", [])
	if approaches.is_empty():
		for i in 3:
			var a := TAU * i / 3.0 + 0.4
			approaches.append(center + Vector3(cos(a), 0, sin(a)) * 40.0)
	_ring_mat = StandardMaterial3D.new()
	_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ring_mat.albedo_color = Color(0.3, 0.8, 1.0, 0.35)
	_ring_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_ring = MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = RADIUS - 0.15
	tm.outer_radius = RADIUS + 0.15
	tm.rings = 48
	tm.ring_segments = 4
	_ring.mesh = tm
	_ring.material_override = _ring_mat
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ring)
	_ring.global_position = center + Vector3.UP * 0.25
	_ring.scale = Vector3(1.0, 0.3, 1.0)
	var console := _post(center + Vector3(2.2, 0, 0), Color(0.3, 0.8, 1.0), 1.1, 0.7)
	_light = console.get_child(console.get_child_count() - 1) as OmniLight3D


func is_travel_point() -> bool:
	return state == "complete"


func tick(dt: float) -> void:
	if state == "complete" or player == null or not is_instance_valid(player):
		return
	enemies = enemies.filter(func(e): return is_instance_valid(e) and e.alive)
	var inside: bool = player.is_alive() and flat_dist(player.global_position) <= RADIUS and _level(player.global_position)
	if inside:
		if state == "dormant":
			set_state("active")
			print("UPLINK %s CHARGING" % id)
		progress = minf(1.0, progress + dt / CHARGE_TIME)
	else:
		progress = maxf(0.0, progress - DECAY * dt)
	if state == "active" and _wave_i < WAVE_AT.size() and _wave_i < waves.size() and progress >= float(WAVE_AT[_wave_i]):
		_send_wave(_wave_i)
		_wave_i += 1
	var c := Color(0.3, 0.8, 1.0).lerp(Color(0.4, 1.0, 0.5), progress)
	_ring_mat.albedo_color = Color(c.r, c.g, c.b, 0.25 + 0.5 * progress)
	if _light != null:
		_light.light_color = c
	if progress >= 1.0:
		complete()


func _process(_delta: float) -> void:
	if state == "active" and campaign != null and player != null and is_instance_valid(player) \
			and flat_dist(player.global_position) <= RADIUS + 4.0 and _level(player.global_position):
		campaign.set_prompt("UPLINKING  %d%%  ·  stay inside the ring" % int(progress * 100.0), progress)


## On the ring's floor, not a storey under or over it.
func _level(p: Vector3) -> bool:
	return absf(p.y - center.y) < 4.0


func _send_wave(i: int) -> void:
	var from: Vector3 = approaches[i % approaches.size()]
	var map: RID = get_world_3d().navigation_map
	print("UPLINK %s wave %d" % [id, i + 1])
	var place := 0
	for t in waves[i]:
		var e := EnemyFactory.create(str(t), 1 + (tier - 1) * 2 + i, "%s/%d" % [id, i], place)
		place += 1
		e.player = player
		e.aware = true
		e.leash = 1000.0
		e.leash_home = center
		e.awareness = "combat"
		var p := from + Vector3(randf_range(-3.0, 3.0), 0.0, randf_range(-3.0, 3.0))
		p.y = arena.floor_at(p)
		p = Nav.landing(map, p, Vector3(from.x, arena.floor_at(from), from.z))
		e.post = p
		get_parent().add_child(e)
		e.global_position = p + Vector3.UP * 0.3
		e.known_pos = center
		enemies.append(e)
		if campaign != null:
			campaign.enemy_spawned(e)


func step_text() -> String:
	match state:
		"active":
			return "Hold the uplink ring: %d%%" % int(progress * 100.0)
		"complete":
			return "Online"
	return "Stand inside the ring to uplink"


func _on_complete(_loading: bool) -> void:
	progress = 1.0
	_ring_mat.albedo_color = Color(0.4, 1.0, 0.5, 0.5)
	if _light != null:
		_light.light_color = Color(0.4, 1.0, 0.5)
	# its attackers keep fighting; they just stop being the uplink's
	enemies.clear()


func _reset() -> void:
	for e in enemies:
		if is_instance_valid(e):
			e.remove_from_group("enemy")
			e.remove_from_group("aware")
			e.queue_free()
	enemies.clear()
	progress = 0.0
	_wave_i = 0
	_ring_mat.albedo_color = Color(0.3, 0.8, 1.0, 0.35)
