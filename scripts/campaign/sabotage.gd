extends "res://scripts/campaign/objective.gd"
## Sabotage (design doc "Sabotage"): plant charges on three Thorn structures
## (hold interact PLANT_TIME s at each), then hold the site for DEFEND_TIME s
## while Thorn waves come at it, until the charges blow. Success weakens what
## the structures feed, through its weaken(): a hive gets no reinforcements
## (its pods stop releasing and its alarm brings nobody), an apex skips a
## phase. Pays REWARD_CORES cores (campaign.gd reads reward_cores).
##
## - Active from the first charge (its guards fighting doesn't count: a
##   fight next door would start it, and walking off would then reset it).
## - The countdown runs while the player is within DEFEND_R m of the centre
##   and pauses outside it. Past LEAVE_R m, or on death, the site resets:
##   charges gone, attackers gone, guards back.
## - Fast travel is blocked while the countdown runs. A completed site stays
##   destroyed (the save), and its weakening is applied again on load.
## - The bot (campaign._drive_bot) walks to bot_target(): the nearest
##   unplanted structure, then the centre.
##
## Data-driven: any zone lists its sites in sabotages().
## Spec: {id, title, center: Vector3, targets: [Vector3, Vector3, Vector3],
##        weakens: "<kind>.<id>" (a hive or apex in the same zone),
##        squads: [squad ids] (guards), approaches: [Vector3] (where the
##        waves come from), waves: [[types], ...] (optional),
##        look: "conduit" | "hatchery" (how the structures look)}

const EnemyFactory = preload("res://scripts/enemy_factory.gd")
const Effects = preload("res://scripts/effects.gd")
const Shaders = preload("res://scripts/shaders.gd")

const PLANT_TIME := 2.0
const PLANT_R := 2.8
const DEFEND_TIME := 45.0
const DEFEND_R := 30.0
const LEAVE_R := 75.0
## Seconds into the countdown when each wave comes.
const WAVE_AT := [1.0, 15.0, 30.0]
const REWARD_CORES := 3
const GLOW := Color(1.0, 0.45, 0.15)

var squads: Array = []
## [{at: Vector3, node: Node3D, planted: bool, charge: Node3D}]
var targets: Array = []
var weakens := ""
var approaches: Array = []
var waves: Array = []
var look := "conduit"
var defending := false
var countdown := 0.0
var enemies: Array = []
## campaign.gd pays this many cores instead of its per-tier table.
var reward_cores := REWARD_CORES
var _wave_i := 0
var _t := 0.0
var _skin: ShaderMaterial
var _bulb: StandardMaterial3D
var _charge_mat: StandardMaterial3D


func _init() -> void:
	kind = "sabotage"
	radius = DEFEND_R


func _build(spec: Dictionary) -> void:
	weakens = str(spec.get("weakens", ""))
	look = str(spec.get("look", "conduit"))
	approaches = spec.get("approaches", [])
	waves = spec.get("waves", [["stalker", "stalker", "trooper"], ["trooper", "lancer", "stalker"], ["trooper", "bulwark", "stalker"]])
	if approaches.is_empty():
		for i in 3:
			var a := TAU * i / 3.0 + 0.5
			approaches.append(center + Vector3(cos(a), 0, sin(a)) * 36.0)
	_skin = Shaders.enemy_skin(Color(0.24, 0.09, 0.08), GLOW, 1.6)
	_bulb = StandardMaterial3D.new()
	_bulb.albedo_color = Color(0.4, 0.14, 0.05)
	_bulb.emission_enabled = true
	_bulb.emission = GLOW
	_bulb.emission_energy_multiplier = 2.2
	_bulb.roughness = 0.25
	_charge_mat = StandardMaterial3D.new()
	_charge_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_charge_mat.albedo_color = Color(3.0, 0.2, 0.1)
	for p in spec.get("targets", []):
		var at := Vector3(p.x, arena.height_at(p.x, p.z), p.z)
		targets.append({"at": at, "node": null, "planted": false, "charge": null})
	_grow()


## The structures, standing and uncharged.
func _grow() -> void:
	for t in targets:
		if t.node != null and is_instance_valid(t.node):
			t.node.queue_free()
		t.node = _structure(t.at)
		t.planted = false
		t.charge = null


## One Thorn structure: a root conduit (a ribbed stalk with a glowing bulb
## and roots splayed into the sand) or a hatchery (a clutch of egg pods on a
## fleshy mound). Solid to the player (layer 4), not to the Thorn.
func _structure(at: Vector3) -> Node3D:
	var body := StaticBody3D.new()
	body.collision_layer = 4
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = 0.9
	sh.height = 3.0
	cs.shape = sh
	cs.position.y = 1.5
	body.add_child(cs)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(id) ^ int(at.x * 7.0 + at.z * 13.0)
	if look == "hatchery":
		_mesh(body, _cyl_mesh(1.5, 1.9, 0.9), _skin, Vector3(0, 0.35, 0), Vector3.ONE)
		for k in 5:
			var a := TAU * k / 5.0 + rng.randf_range(-0.2, 0.2)
			var r := 0.7 if k > 0 else 0.0
			var s := rng.randf_range(0.55, 0.8)
			_mesh(body, _sph_mesh(), _bulb, Vector3(cos(a) * r, 1.1 + s * 0.9 + (0.6 if k == 0 else 0.0), sin(a) * r),
				Vector3(s, s * 1.5, s))
	else:
		_mesh(body, _cyl_mesh(0.45, 0.75, 3.0), _skin, Vector3(0, 1.5, 0), Vector3.ONE)
		for k in 4:
			var y := 0.5 + k * 0.7
			_mesh(body, _cyl_mesh(0.7, 0.7, 0.16), _skin, Vector3(0, y, 0), Vector3(1.0 - k * 0.08, 1.0, 1.0 - k * 0.08))
		_mesh(body, _sph_mesh(), _bulb, Vector3(0, 3.3, 0), Vector3(0.85, 1.05, 0.85))
		for k in 5:
			var a := TAU * k / 5.0 + rng.randf_range(-0.3, 0.3)
			var root := _mesh(body, _cyl_mesh(0.08, 0.3, 2.6), _skin, Vector3(cos(a) * 1.0, 0.25, sin(a) * 1.0), Vector3.ONE)
			root.rotation = Vector3(0, -a, 0)
			root.rotate_object_local(Vector3.FORWARD, -1.25)
	var l := OmniLight3D.new()
	l.name = "Glow"
	l.light_color = GLOW
	l.light_energy = 1.6
	l.omni_range = 7.0
	l.position.y = 3.2
	l.distance_fade_enabled = true
	l.distance_fade_begin = 70.0
	l.distance_fade_length = 15.0
	body.add_child(l)
	add_child(body)
	body.global_position = at
	return body


func _mesh(parent: Node3D, m: Mesh, mat: Material, pos: Vector3, scl: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = mat
	mi.position = pos
	mi.scale = scl
	parent.add_child(mi)
	return mi


static func _cyl_mesh(top: float, bottom: float, h: float) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.top_radius = top
	m.bottom_radius = bottom
	m.height = h
	m.radial_segments = 10
	m.rings = 1
	return m


static func _sph_mesh() -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = 1.0
	m.height = 2.0
	m.radial_segments = 12
	m.rings = 6
	return m


func planted() -> int:
	return targets.filter(func(t): return t.planted).size()


## The nearest structure still to charge, or null.
func _next_target(from: Vector3) -> Variant:
	var best = null
	var bd := 1e9
	for t in targets:
		if t.planted:
			continue
		var d := Vector2(t.at.x - from.x, t.at.z - from.z).length()
		if d < bd:
			bd = d
			best = t
	return best


## Where the bot should walk: the next structure to charge, else the centre.
func bot_target() -> Vector3:
	if state == "complete" or defending or player == null:
		return center
	var t = _next_target(player.global_position)
	return t.at if t != null else center


## Unplanted structures, for the compass while this site is tracked.
func markers() -> Array:
	if state == "complete" or defending:
		return []
	return targets.filter(func(t): return not t.planted).map(func(t): return t.at)


func _physics_process(delta: float) -> void:
	if state == "complete" or defending or player == null or not is_instance_valid(player):
		return
	var pp := player.global_position
	var t = _next_target(pp)
	var near: bool = t != null and Vector2(t.at.x - pp.x, t.at.z - pp.z).length() < PLANT_R and absf(pp.y - t.at.y) < 3.0
	if hold_interact(delta, near, PLANT_TIME, "HOLD E / X · Plant charge (%d of %d)" % [planted() + 1, targets.size()]):
		_plant(t)


func _plant(t: Dictionary) -> void:
	t.planted = true
	if state == "dormant":
		set_state("active")
	# a satchel on the side facing the player, its light blinking
	var c := Node3D.new()
	var box := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.45, 0.3, 0.3)
	box.mesh = bm
	var olive := StandardMaterial3D.new()
	olive.albedo_color = Color(0.25, 0.27, 0.16)
	box.material_override = olive
	c.add_child(box)
	var dot := MeshInstance3D.new()
	var dm := SphereMesh.new()
	dm.radius = 0.06
	dm.height = 0.12
	dot.mesh = dm
	dot.material_override = _charge_mat
	dot.position = Vector3(0, 0.18, 0)
	c.add_child(dot)
	var l := OmniLight3D.new()
	l.name = "Blink"
	l.light_color = Color(1.0, 0.15, 0.1)
	l.light_energy = 1.2
	l.omni_range = 3.0
	l.position = Vector3(0, 0.3, 0)
	c.add_child(l)
	add_child(c)
	var tat: Vector3 = t.at
	var out := player.global_position - tat
	out.y = 0.0
	out = out.normalized() if out.length() > 0.1 else Vector3.BACK
	c.global_position = t.at + out * 0.95 + Vector3.UP * 1.1
	t.charge = c
	Sfx.play_at(self, "pickup", t.at + Vector3.UP, 2.0, 0.7)
	print("SABOTAGE %s charge %d/%d planted" % [id, planted(), targets.size()])
	changed.emit(self)
	if player.has_method("notify"):
		player.notify("CHARGE PLANTED  ·  %d of %d" % [planted(), targets.size()])
	if planted() == targets.size():
		_arm()


## Every charge is set: hold the site until they blow.
func _arm() -> void:
	defending = true
	countdown = DEFEND_TIME
	_wave_i = 0
	print("SABOTAGE %s ARMED  %d s" % [id, int(DEFEND_TIME)])
	if campaign != null and campaign.main != null and campaign.main.hud != null:
		campaign.main.hud.show_banner("CHARGES SET", "Hold the site for %d s: the Thorn are coming to dig them out" % int(DEFEND_TIME), 3.5)
	changed.emit(self)


func tick(dt: float) -> void:
	if state == "complete" or player == null or not is_instance_valid(player):
		return
	enemies = enemies.filter(func(e): return is_instance_valid(e) and e.alive)
	if state == "dormant":
		return
	var d := flat_dist(player.global_position)
	if player.is_alive() and d > LEAVE_R:
		print("SABOTAGE %s RESET: the player left (%.0f m)" % [id, d])
		player.notify("SABOTAGE ABANDONED: %s" % title.to_upper())
		reset()
		return
	if not defending:
		return
	if d > DEFEND_R:
		return   # the countdown waits for you
	countdown = maxf(countdown - dt, 0.0)
	var elapsed := DEFEND_TIME - countdown
	if _wave_i < WAVE_AT.size() and _wave_i < waves.size() and elapsed >= float(WAVE_AT[_wave_i]):
		_send_wave(_wave_i)
		_wave_i += 1
	changed.emit(self)
	if countdown <= 0.0:
		_detonate()
		complete()


func _process(delta: float) -> void:
	_t += delta
	if not defending:
		return
	# the charges blink faster as the countdown runs down
	var rate := lerpf(2.0, 9.0, 1.0 - countdown / DEFEND_TIME)
	var on := fposmod(_t * rate, 1.0) < 0.5
	for t in targets:
		if t.charge != null and is_instance_valid(t.charge):
			(t.charge.get_node("Blink") as OmniLight3D).visible = on
	if campaign != null and player != null and is_instance_valid(player) and player.is_alive():
		var away := flat_dist(player.global_position) > DEFEND_R
		campaign.set_prompt(("GET BACK TO THE CHARGES  ·  %d s" if away else "HOLD THE SITE  ·  charges blow in %d s") % ceili(countdown),
			1.0 - countdown / DEFEND_TIME)


func _send_wave(i: int) -> void:
	var from: Vector3 = approaches[i % approaches.size()]
	var map: RID = get_world_3d().navigation_map
	print("SABOTAGE %s wave %d" % [id, i + 1])
	for ty in waves[i]:
		var e := EnemyFactory.create(str(ty), 1 + (tier - 1) * 2 + i)
		e.player = player
		e.aware = true
		e.leash = 1000.0
		e.leash_home = center
		e.awareness = "combat"
		var p := from + Vector3(randf_range(-3.0, 3.0), 0.0, randf_range(-3.0, 3.0))
		p.y = arena.height_at(p.x, p.z)
		if NavigationServer3D.map_get_iteration_id(map) > 0:
			p = NavigationServer3D.map_get_closest_point(map, p)
		e.post = p
		get_parent().add_child(e)
		e.global_position = p + Vector3.UP * 0.3
		e.known_pos = center
		enemies.append(e)
		if campaign != null:
			campaign.enemy_spawned(e)


func _detonate() -> void:
	defending = false
	for t in targets:
		var c: Vector3 = t.at + Vector3.UP * 1.6
		Effects.burst(self, c, Vector3.UP, GLOW, 34, 10.0, 0.9, 0.14, 12.0, 180.0)
		Effects.flash(self, c, Color(1.0, 0.6, 0.3), 8.0, 14.0, 0.6)
		Effects.smoke(self, c, 16, 1.4, 2.4)
		Sfx.play_at(self, "explosion", c, 6.0, 0.8)
	if player != null and is_instance_valid(player) and player.has_method("add_shake"):
		player.add_shake(clampf(1.0 - flat_dist(player.global_position) / 60.0, 0.1, 0.6))
	print("SABOTAGE %s DETONATED" % id)


## The objective this site weakens (a hive or an apex), or null.
func linked() -> Node:
	if campaign == null or weakens == "":
		return null
	return campaign.by_id.get("%s.%s" % [campaign.zone, weakens])


## The banner line for what blowing it did.
func result_text() -> String:
	var o := linked()
	if o == null:
		return ""
	return "%s weakened: %s" % [o.title, "no reinforcements" if o.kind == "hive" else "one phase fewer"]


func _on_complete(loading: bool) -> void:
	defending = false
	for t in targets:
		for n in [t.node, t.charge]:
			if n != null and is_instance_valid(n):
				n.queue_free()
		t.node = null
		t.charge = null
		t.planted = true
	# its attackers keep fighting; they just stop being the site's
	enemies.clear()
	if loading:
		for sq in squads:
			sq.despawn()
			sq.roster.clear()
	var o := linked()
	if o != null and o.has_method("weaken"):
		o.weaken()
	elif weakens != "":
		push_warning("sabotage %s: nothing to weaken at '%s'" % [id, weakens])


func _reset() -> void:
	defending = false
	countdown = 0.0
	_wave_i = 0
	for e in enemies:
		if is_instance_valid(e):
			e.remove_from_group("enemy")
			e.remove_from_group("aware")
			e.queue_free()
	enemies.clear()
	for t in targets:
		if t.charge != null and is_instance_valid(t.charge):
			t.charge.queue_free()
		t.charge = null
		t.planted = false
	for sq in squads:
		sq.restore()
	print("SABOTAGE %s RESET" % id)


func is_travel_point() -> bool:
	return false


func blocks_travel() -> bool:
	return defending


func step_text() -> String:
	if state == "complete":
		return "Destroyed"
	if defending:
		if player != null and is_instance_valid(player) and flat_dist(player.global_position) > DEFEND_R:
			return "Get back to the charges: %d s" % ceili(countdown)
		return "Hold the site: %d s" % ceili(countdown)
	return "Plant charges: %d of %d" % [planted(), targets.size()]


func save_state() -> Dictionary:
	var d := super.save_state()
	if state != "complete":
		d["state"] = "dormant"   # no mid-fight saves: charges come off on reload
	return d
