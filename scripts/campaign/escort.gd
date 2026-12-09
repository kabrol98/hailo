extends "res://scripts/campaign/objective.gd"
## An escort (design doc "Escort"): a self-driving vehicle on a fixed road.
## Hold interact at it to start; it then drives the road at `speed` m/s, but
## only while the player is within FOLLOW_R m (and not standing in its way).
## Thorn ambushes come out at set points along the road; they shoot the
## vehicle when it's nearer than the player (simulated fire: ranged Thorn in
## combat within FIRE_R m with a line of sight chip its hull, melee ones at
## arm's length). At 0 HP it's wrecked and respawns at the start of the road
## (start it again); the player's death sends it back too. Reaching the end of
## the road completes it.
##
## The vehicle's body is on its own collision layer (VEHICLE_LAYER), which the
## player collides with and enemies don't: it can't wedge an enemy against a
## wall, and enemies walking the navmesh (which it isn't baked into) pass
## through it. It stops rather than drive into the player.
##
## Data-driven from the zone script's escorts(), so any zone can run one:
##   {id, title, road: [Vector3, ...], vehicle: "snowcat" (the only body so
##    far; add one in _build_vehicle()), hp (1500), speed (4.0),
##    ambushes: [{at: metres along the road, from: [Vector3], types: [enemy types]}],
##    revealed, reveals, outpost}

const EnemyScript = preload("res://scripts/enemy.gd")
const Effects = preload("res://scripts/effects.gd")
const Difficulty = preload("res://scripts/difficulty.gd")

const VEHICLE_LAYER := 16
const FOLLOW_R := 30.0
const START_R := 7.0
const START_HOLD := 1.0
## A player nearer the start than this keeps a new vehicle from appearing
## there (its box reaches 3.2 m from its centre).
const CLEAR_R := 4.5
const ACCEL := 2.0
## Simulated Thorn fire on the vehicle: range, and hull damage per second by
## enemy type (ranged within FIRE_R with a line of sight; melee within MELEE_R).
const FIRE_R := 26.0
const MELEE_R := 3.8
const DPS := {"trooper": 9.0, "lancer": 22.0, "bulwark": 16.0, "sentry": 10.0, "stalker": 20.0}
const MELEE := ["stalker"]
## Share of an enemy's fire the vehicle draws when the player is nearer it.
const PLAYER_FIRST := 0.3
## The bot follows this far behind the vehicle.
const BOT_BEHIND := 7.0

var road: Array = []
var vehicle_kind := "snowcat"
var max_hp := 1500.0
var hp := 1500.0
var speed := 4.0
var ambushes: Array = []
## Metres driven along the road.
var dist := 0.0
var length := 0.0
## Ambush indices already sprung this run.
var sprung: Array = []
## Enemies the ambushes put out.
var enemies: Array = []
## Times it was wrecked (tests).
var wrecks := 0
## The player is too far (or in the way): it's waiting.
var waiting := false
var vehicle: AnimatableBody3D
var _v := 0.0
var _cum: Array = []
var _hit_fx := 0.0
var _lights: Array = []
var _smoke: CPUParticles3D
## Wrecked with the player standing at the start: the new one pulls in once
## they step clear (dropped onto them, its box pushed them through the ground).
var _respawn_pending := false


func _init() -> void:
	kind = "escort"
	radius = START_R


## The spec's centre is the start of its road.
func setup(spec: Dictionary, a: Node) -> void:
	if not spec.has("center"):
		spec = spec.duplicate()
		spec["center"] = spec.road[0]
	super(spec, a)


func _build(spec: Dictionary) -> void:
	vehicle_kind = str(spec.get("vehicle", "snowcat"))
	max_hp = float(spec.get("hp", 1500.0))
	hp = max_hp
	speed = float(spec.get("speed", 4.0))
	ambushes = spec.get("ambushes", [])
	road.clear()
	for p in spec.road:
		road.append(Vector3(p.x, arena.height_at(p.x, p.z), p.z))
	_cum = [0.0]
	for i in range(1, road.size()):
		_cum.append(float(_cum[i - 1]) + _flat(road[i - 1], road[i]))
	length = float(_cum[_cum.size() - 1])
	if player != null and player is CollisionObject3D:
		(player as CollisionObject3D).collision_mask |= VEHICLE_LAYER
	_build_vehicle()
	_place(0.0, true)


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## Where the road is `d` metres along, and its heading there.
func road_at(d: float) -> Array:
	d = clampf(d, 0.0, length)
	for i in range(1, road.size()):
		if d <= float(_cum[i]) or i == road.size() - 1:
			var a: Vector3 = road[i - 1]
			var b: Vector3 = road[i]
			var seg := float(_cum[i]) - float(_cum[i - 1])
			var t := clampf((d - float(_cum[i - 1])) / maxf(seg, 0.001), 0.0, 1.0)
			var p := a.lerp(b, t)
			var dir := Vector3(b.x - a.x, 0, b.z - a.z).normalized()
			return [Vector3(p.x, arena.height_at(p.x, p.z), p.z), dir]
	return [road[0], Vector3.FORWARD]


## Put the vehicle `d` metres along the road, on the ground, nose to the road.
func _place(d: float, snap := false) -> void:
	dist = d
	var at: Array = road_at(d)
	var p: Vector3 = at[0]
	var dir: Vector3 = at[1]
	var hf: float = arena.height_at(p.x + dir.x * 2.4, p.z + dir.z * 2.4)
	var hb: float = arena.height_at(p.x - dir.x * 2.4, p.z - dir.z * 2.4)
	var side := Vector3(-dir.z, 0, dir.x)
	var hl: float = arena.height_at(p.x + side.x * 1.3, p.z + side.z * 1.3)
	var hr: float = arena.height_at(p.x - side.x * 1.3, p.z - side.z * 1.3)
	var yaw := atan2(-dir.x, -dir.z)
	var pitch := atan2(hf - hb, 4.8)
	var roll := atan2(hr - hl, 2.6)
	var y := (hf + hb + hl + hr) * 0.25
	var tr := Transform3D(Basis.from_euler(Vector3(pitch, yaw, roll)), Vector3(p.x, maxf(y, p.y), p.z))
	if snap or vehicle.global_transform.origin.distance_to(tr.origin) > 3.0:
		vehicle.global_transform = tr
	else:
		var cur := vehicle.global_transform
		vehicle.global_transform = Transform3D(cur.basis.slerp(tr.basis, 0.15).orthonormalized(), tr.origin)
	center = vehicle.global_position


func is_travel_point() -> bool:
	return false


## Where the autotest bot should walk: a few metres behind the vehicle.
func bot_goal() -> Vector3:
	var at: Array = road_at(dist)
	var p: Vector3 = at[0]
	var dir: Vector3 = at[1]
	if state == "dormant":
		return p - dir * (START_R - 2.0)
	return p - dir * BOT_BEHIND


func _physics_process(delta: float) -> void:
	if vehicle == null or player == null or not is_instance_valid(player):
		return
	_hit_fx = maxf(_hit_fx - delta, 0.0)
	if _respawn_pending and not _start_taken():
		_respawn_pending = false
		vehicle.collision_layer = VEHICLE_LAYER
		vehicle.visible = true
		_place(0.0, true)
	if state != "active":
		return
	waiting = not player.is_alive() or _flat(player.global_position, vehicle.global_position) > FOLLOW_R or _in_the_way()
	_v = move_toward(_v, 0.0 if waiting else speed, (ACCEL * 2.0 if waiting else ACCEL) * delta)
	if _v > 0.0:
		_place(minf(dist + _v * delta, length))
	for i in ambushes.size():
		if not sprung.has(i) and dist >= float(ambushes[i].get("at", 0.0)):
			sprung.append(i)
			_ambush(i)
	if dist >= length - 0.01:
		_v = 0.0
		complete()


## The player is just ahead of the bow: stop rather than push into them.
func _in_the_way() -> bool:
	var local: Vector3 = vehicle.global_transform.affine_inverse() * player.global_position
	return local.z < -2.0 and local.z > -6.5 and absf(local.x) < 2.4 and absf(local.y) < 3.0


func tick(dt: float) -> void:
	if state == "complete" or vehicle == null or player == null or not is_instance_valid(player):
		return
	enemies = enemies.filter(func(e): return is_instance_valid(e) and e.alive)
	if state == "dormant":
		if _respawn_pending:
			return
		var near: bool = player.is_alive() and _flat(player.global_position, vehicle.global_position) < START_R
		if hold_interact(dt, near, START_HOLD, "Hold E / X · Start the %s (stay within %d m)" % [vehicle_kind, int(FOLLOW_R)]):
			_start()
		return
	_take_fire(dt)


func _start() -> void:
	set_state("active")
	reveal()
	sprung.clear()
	_v = 0.0
	print("ESCORT %s STARTED (%.0f m, %d ambushes)" % [id, length, ambushes.size()])
	if campaign != null and campaign.main != null and campaign.main.hud != null:
		campaign.main.hud.show_banner(title.to_upper(), "Stay within %d m: it stops when you fall behind" % int(FOLLOW_R), 3.5)


## Thorn in combat near the vehicle chip its hull: ranged ones with a clear
## line, melee ones at arm's length; less when the player is nearer them.
func _take_fire(dt: float) -> void:
	var vp := vehicle.global_position + Vector3.UP * 1.4
	var space := get_world_3d().direct_space_state
	var pp: Vector3 = player.global_position
	var dmg := 0.0
	var shooter: Node3D = null
	for e in get_tree().get_nodes_in_group("enemy"):
		if not is_instance_valid(e) or not e.alive or str(e.get("awareness")) != "combat":
			continue
		var ep: Vector3 = (e as Node3D).global_position
		var d := ep.distance_to(vp)
		var t := str(e.type)
		if not DPS.has(t) or d > FIRE_R:
			continue
		if MELEE.has(t):
			if d > MELEE_R:
				continue
		else:
			var q := PhysicsRayQueryParameters3D.create(ep + Vector3.UP * 1.4, vp, 1)
			if not space.intersect_ray(q).is_empty():
				continue
		var w := 1.0 if d < ep.distance_to(pp) else PLAYER_FIRST
		dmg += float(DPS[t]) * w * dt
		shooter = e
	if dmg <= 0.0:
		return
	damage(dmg * Difficulty.v("dmg"), shooter)


## Hull damage (from the Thorn's fire, or tests).
func damage(amount: float, from: Node3D = null) -> void:
	if state != "active" or amount <= 0.0:
		return
	hp -= amount
	if _hit_fx <= 0.0:
		_hit_fx = 0.35
		var at := vehicle.global_position + Vector3.UP * 1.6 + Vector3(randf_range(-1.0, 1.0), randf_range(-0.4, 0.6), randf_range(-1.0, 1.0))
		if from != null and is_instance_valid(from):
			Effects.tracer(self, from.global_position + Vector3.UP * 1.4, at, Color(1.0, 0.3, 0.7), 0.03)
		Effects.burst(self, at, Vector3.UP, Color(1.0, 0.8, 0.4), 8, 5.0, 0.3, 0.05)
		Sfx.play_at(self, "shield_hit", at, -2.0, 0.6)
	if _smoke != null:
		_smoke.emitting = hp < max_hp * 0.5
	changed.emit(self)
	if hp <= 0.0:
		_wrecked()


## Destroyed: a fireball, then a fresh one waits at the start of the road.
func _wrecked() -> void:
	wrecks += 1
	var at := vehicle.global_position + Vector3.UP * 1.5
	Effects.flash(self, at, Color(1.0, 0.6, 0.25), 10.0, 18.0, 0.6)
	Effects.burst(self, at, Vector3.UP, Color(1.0, 0.5, 0.1), 40, 12.0, 0.8, 0.1, 14.0, 120.0)
	Effects.smoke(self, at, 20, 1.4, 2.4)
	Sfx.play_at(self, "explosion", at, 6.0, 0.8)
	print("ESCORT %s WRECKED at %.0f m; back at the start" % [id, dist])
	if player != null and is_instance_valid(player):
		player.notify("%s DESTROYED  ·  a new one waits at the start of the road" % vehicle_kind.to_upper())
	_back_to_start()
	set_state("dormant")


func _back_to_start() -> void:
	hp = max_hp
	_v = 0.0
	waiting = false
	sprung.clear()
	if _smoke != null:
		_smoke.emitting = false
	if not _start_taken():
		_place(0.0, true)
		return
	_respawn_pending = true
	vehicle.visible = false
	vehicle.collision_layer = 0
	dist = 0.0
	center = road[0]


## The player stands where the vehicle would appear at the start of the road.
func _start_taken() -> bool:
	if player == null or not is_instance_valid(player):
		return false
	var pp: Vector3 = player.global_position
	return _flat(pp, road[0]) < CLEAR_R and absf(pp.y - float(road[0].y)) < 4.0


func _ambush(i: int) -> void:
	var amb: Dictionary = ambushes[i]
	var from: Array = amb.get("from", [])
	var types: Array = amb.get("types", [])
	if from.is_empty() or types.is_empty():
		return
	var map: RID = get_world_3d().navigation_map
	print("ESCORT %s AMBUSH %d: %d Thorn" % [id, i + 1, types.size()])
	if campaign != null and campaign.main != null and campaign.main.hud != null:
		campaign.main.hud.show_banner("AMBUSH", "Keep them off the %s" % vehicle_kind, 2.5)
	for k in types.size():
		var src: Vector3 = from[k % from.size()]
		var e := EnemyScript.new()
		e.setup(str(types[k]), 1 + (tier - 1) * 2 + i)
		e.player = player
		e.aware = true
		e.leash = 1000.0
		e.leash_home = vehicle.global_position
		e.awareness = "combat"
		var p := src + Vector3(randf_range(-3.0, 3.0), 0.0, randf_range(-3.0, 3.0))
		p.y = arena.height_at(p.x, p.z)
		if NavigationServer3D.map_get_iteration_id(map) > 0:
			p = NavigationServer3D.map_get_closest_point(map, p)
		e.post = p
		get_parent().add_child(e)
		e.global_position = p + Vector3.UP * 0.3
		e.known_pos = vehicle.global_position
		enemies.append(e)
		if campaign != null:
			campaign.enemy_spawned(e)


func step_text() -> String:
	match state:
		"complete":
			return "Delivered"
		"active":
			if waiting:
				return "Waiting for you: stay within %d m  ·  hull %d%%" % [int(FOLLOW_R), int(ceil(100.0 * hp / max_hp))]
			return "Escort the %s: %d%%  ·  hull %d%%" % [vehicle_kind, int(100.0 * dist / maxf(length, 1.0)), int(ceil(100.0 * hp / max_hp))]
	return "Hold interact at the %s to start it" % vehicle_kind


func _process(_delta: float) -> void:
	if state == "active" and campaign != null and player != null and is_instance_valid(player) \
			and _flat(player.global_position, vehicle.global_position) <= FOLLOW_R + 15.0:
		var t := "%s  ·  HULL %d%%  ·  %d%% OF THE ROAD" % [title.to_upper(), int(ceil(100.0 * hp / max_hp)), int(100.0 * dist / maxf(length, 1.0))]
		if waiting:
			t = "%s WAITING  ·  stay within %d m" % [vehicle_kind.to_upper(), int(FOLLOW_R)]
		campaign.set_prompt(t, hp / max_hp)
	for l in _lights:
		(l as Light3D).visible = state == "active"


func _on_complete(_loading: bool) -> void:
	_place(length, true)
	_v = 0.0
	hp = max_hp
	if _smoke != null:
		_smoke.emitting = false
	# its ambushers keep fighting; they just stop being the escort's
	enemies.clear()


## The player died: the vehicle goes back to the start; the ambush goes.
func _reset() -> void:
	for e in enemies:
		if is_instance_valid(e):
			e.remove_from_group("enemy")
			e.remove_from_group("aware")
			e.queue_free()
	enemies.clear()
	_back_to_start()


# ---------------------------------------------------------------- the vehicle

func _mat(key: String, col: Color, rough := 0.7, metal := 0.2) -> Material:
	if arena != null and arena.get("mats") is Dictionary and arena.mats.has(key):
		return arena.mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	return m


func _part(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi


## The vehicle's body: kinematic, on VEHICLE_LAYER, -z forward.
func _build_vehicle() -> void:
	vehicle = AnimatableBody3D.new()
	vehicle.name = "Vehicle"
	vehicle.collision_layer = VEHICLE_LAYER
	vehicle.collision_mask = 0
	add_child(vehicle)
	match vehicle_kind:
		_:
			_snowcat()


## A tracked snowcat (like the arctic level's): cargo bed with heater cores,
## cab at the front, dozer blade, headlights and a smoke plume when hurt.
func _snowcat() -> void:
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(3.0, 2.6, 5.6)
	cs.shape = sh
	cs.position = Vector3(0, 1.4, 0)
	vehicle.add_child(cs)
	var orange := _mat("orange", Color(0.75, 0.32, 0.08))
	var white := _mat("white", Color(0.8, 0.82, 0.85))
	var dark := _mat("metal_dark", Color(0.12, 0.12, 0.13), 0.5, 0.6)
	var tread := _mat("tread", Color(0.05, 0.05, 0.055), 0.9, 0.0)
	var glass := _mat("glass", Color(0.08, 0.1, 0.12), 0.08, 0.3)
	var v := vehicle
	_part(v, Vector3(2.4, 1.0, 5.0), Vector3(0, 1.2, 0), orange)
	_part(v, Vector3(2.3, 1.25, 2.0), Vector3(0, 2.3, -1.2), orange)
	_part(v, Vector3(2.0, 0.6, 0.05), Vector3(0, 2.5, -2.21), glass, Vector3(0.15, 0, 0))
	_part(v, Vector3(3.2, 0.9, 0.15), Vector3(0, 0.6, -3.2), dark, Vector3(0.35, 0, 0))
	for s in [-1.0, 1.0]:
		_part(v, Vector3(0.75, 0.85, 5.6), Vector3(s * 1.15, 0.45, 0), tread)
		_part(v, Vector3(0.05, 0.55, 1.5), Vector3(s * 1.16, 2.45, -1.2), glass)
	# the cargo: heater cores under a tarp, strapped down
	var core := StandardMaterial3D.new()
	core.albedo_color = Color(0.9, 0.5, 0.2)
	core.emission_enabled = true
	core.emission = Color(1.0, 0.45, 0.15)
	core.emission_energy_multiplier = 1.2
	for k in 3:
		var c := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.32
		cm.bottom_radius = 0.32
		cm.height = 0.9
		c.mesh = cm
		c.material_override = core
		c.position = Vector3(-0.7 + k * 0.7, 2.15, 1.3)
		v.add_child(c)
	_part(v, Vector3(2.4, 0.1, 2.4), Vector3(0, 2.65, 1.3), white)
	_part(v, Vector3(1.4, 0.15, 0.25), Vector3(0, 3.0, -1.6), dark)
	for s in [-1.0, 1.0]:
		var hl := SpotLight3D.new()
		hl.light_color = Color(1.0, 0.92, 0.75)
		hl.light_energy = 2.5
		hl.spot_range = 22.0
		hl.spot_angle = 28.0
		hl.position = Vector3(s * 0.8, 1.6, -2.6)
		hl.rotation = Vector3(-0.12, 0, 0)
		hl.visible = false
		v.add_child(hl)
		_lights.append(hl)
	var beacon := OmniLight3D.new()
	beacon.light_color = Color(1.0, 0.6, 0.15)
	beacon.light_energy = 1.2
	beacon.omni_range = 7.0
	beacon.position = Vector3(0, 3.3, -1.6)
	beacon.visible = false
	v.add_child(beacon)
	_lights.append(beacon)
	_smoke = CPUParticles3D.new()
	_smoke.amount = 24
	_smoke.lifetime = 2.5
	_smoke.emitting = false
	var sm := SphereMesh.new()
	sm.radius = 0.5
	sm.height = 1.0
	sm.radial_segments = 6
	sm.rings = 3
	var smat := StandardMaterial3D.new()
	smat.albedo_color = Color(0.1, 0.1, 0.1, 0.45)
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.material = smat
	_smoke.mesh = sm
	_smoke.direction = Vector3.UP
	_smoke.initial_velocity_min = 1.5
	_smoke.initial_velocity_max = 2.5
	_smoke.gravity = Vector3(0.5, 0.4, 0)
	_smoke.scale_amount_min = 0.6
	_smoke.scale_amount_max = 1.8
	_smoke.position = Vector3(0, 2.6, 0.6)
	_smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	v.add_child(_smoke)

