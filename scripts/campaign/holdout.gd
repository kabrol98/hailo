extends "res://scripts/campaign/objective.gd"
## A holdout (design doc "Holdouts"): hold the beacon's interact button for
## HOLD_TIME s, then press it again within CONFIRM_TIME s to confirm (the
## barriers trap you until the holdout ends), and membrane barriers rise in a
## ring around it. The wave director (waves.gd) then runs `wave_count` waves
## through breaches in the ring. Survive them all and the barriers drop.
##
## All campaign beacons supply groups. They give the player eight seconds
## to prepare and cap simultaneous attackers independently of zone tier.
##
## The player's death resets it: the wave's enemies vanish and the barriers
## drop. Fast travel is blocked while it runs.
##
## Spec (from the zone script's holdouts()):
##   {id, title, center: Vector3, radius, groups, breaches, tier, outpost,
##    breach_points: [Vector3] (optional: where the waves come in, instead
##    of `breaches` spots evenly round the ring; for a yard where the ring
##    leaves no room to walk round the building)}
## groups: [[light count, closing type or ""], ...]. Specs without groups
## retain the old waves/start_wave format for the endless wave director.

signal started(h: Node)

const Nav = preload("res://scripts/nav.gd")
const EnemyScript = preload("res://scripts/enemy.gd")

const HOLD_TIME := 1.5
const CONFIRM_TIME := 5.0
const RISE_TIME := 2.0
const WALL_H := 4.5       # above the ground
const WALL_DEPTH := 2.5   # below it, so slopes leave no gap
const SEG_LEN := 4.0

var wave_count := 3
var breach_count := 4
var start_wave := -1
## Each entry names the closing heavy, or "" for a light-only wave.
## Counts are the light attackers on Normal. Difficulty scales those only.
var groups: Array = []
var paced := false
## The zone's main installation (spec `capstone`): capturing it pays the
## capstone reward and opens routes (campaign._reward()).
var capstone := false
var waves: Node
var waves_done := 0
var walls: Array = []
var breaches: Array = []
var breach_points: Array = []
var _near := false
## > 0 while waiting for the confirming press
var _confirm_t := 0.0
var _saved_spawns: Array = []
var _exclusion: Array = []
var _out_t := 0.0
## How often a running holdout checks for wave enemies outside its walls.
const OUTSIDE_CHECK := 1.0


func _init() -> void:
	kind = "holdout"
	radius = 22.0


func _build(spec: Dictionary) -> void:
	wave_count = int(spec.get("waves", 3))
	breach_count = int(spec.get("breaches", 4))
	breach_points = spec.get("breach_points", [])
	start_wave = int(spec.get("start_wave", -1))
	groups = spec.get("groups", [])
	paced = not groups.is_empty()
	if paced:
		wave_count = groups.size()
		start_wave = 0
	capstone = bool(spec.get("capstone", false))
	_beacon()


func composition(index: int, size: float) -> Array:
	var group: Array = groups[index]
	var result := []
	for i in maxi(2, roundi(float(group[0]) * size)):
		result.append("stalker" if i % 2 == 0 else "trooper")
	result.shuffle()
	if group[1] != "":
		result.append(group[1])
	return result


func _beacon() -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.25, 0.27, 0.3)
	mat.metallic = 0.6
	mat.roughness = 0.4
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color(0.3, 0.8, 1.0)
	glow.emission_enabled = true
	glow.emission = Color(0.3, 0.8, 1.0)
	glow.emission_energy_multiplier = 3.0
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.8, 2.0, 0.8)
	cs.shape = box
	cs.position.y = 1.0
	body.add_child(cs)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = box.size
	mi.mesh = bm
	mi.material_override = mat
	mi.position.y = 1.0
	body.add_child(mi)
	var cap := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.25
	cm.bottom_radius = 0.35
	cm.height = 0.5
	cap.mesh = cm
	cap.material_override = glow
	cap.position.y = 2.25
	body.add_child(cap)
	var l := OmniLight3D.new()
	l.light_color = glow.emission
	l.light_energy = 1.5
	l.omni_range = 8.0
	l.position.y = 2.6
	body.add_child(l)
	add_child(body)
	body.global_position = center


func _physics_process(delta: float) -> void:
	if state != "dormant" or player == null or not is_instance_valid(player) or not player.is_alive():
		return
	var near := flat_dist(player.global_position) < 3.0
	if near and not _near and campaign == null:
		player.notify("HOLD E / X: START HOLDOUT (%d WAVES)" % wave_count)
	_near = near
	if near and player.autobot:
		activate()   # the bot doesn't need asking
		return
	var down := near and (Input.is_action_pressed("interact") or Input.is_action_pressed("pad_x"))
	var pressed := down and not _was_down
	_was_down = down
	if _confirm_t > 0.0:
		_confirm_t -= delta
		if near and campaign != null:
			campaign.set_prompt("PRESS E / X AGAIN TO RAISE THE BARRIERS · they trap you until the last wave", _confirm_t / CONFIRM_TIME)
		if not near:
			_confirm_t = 0.0
			player.notify("HOLDOUT CANCELLED")
		elif pressed:
			_confirm_t = 0.0
			activate()
		elif _confirm_t <= 0.0:
			player.notify("HOLDOUT CANCELLED")
		return
	if near and campaign != null:
		campaign.set_prompt("HOLD E / X · %d waves · %d s prep · barriers" % [wave_count, 8 if paced else 3], _hold / HOLD_TIME)
	if down:
		_hold += delta
		if _hold >= HOLD_TIME:
			_hold = 0.0
			_was_down = true   # the confirming press must be a new one
			request_start()
	else:
		_hold = 0.0


## Ask before raising the barriers: they trap the player until the end.
func request_start() -> void:
	_confirm_t = CONFIRM_TIME
	if campaign == null:
		player.notify("BARRIERS WILL TRAP YOU: PRESS E / X AGAIN TO START, WALK AWAY TO CANCEL")


## Raise the barriers and start the first wave.
func activate() -> void:
	if state != "dormant" or waves.auto_start or waves.in_wave:
		return
	waves.defense = self
	set_state("active")
	waves_done = 0
	_raise_walls()
	_exclusion = [center, radius]
	EnemyScript.exclusions.append(_exclusion)
	_out_t = 0.0
	_saved_spawns = waves.spawn_points
	waves.spawn_points = breaches
	waves.wave = start_wave if start_wave >= 0 else 2 * tier
	waves.wave_cleared.connect(_on_wave_cleared)
	waves.auto_start = true
	waves.intermission = 8.0 if paced else RISE_TIME + 1.0
	print("HOLDOUT %s STARTED  waves=%d from wave %d" % [id, wave_count, waves.wave + 1])
	started.emit(self)


func _on_wave_cleared(_n: int) -> void:
	waves_done += 1
	print("HOLDOUT %s wave %d/%d cleared" % [id, waves_done, wave_count])
	if waves_done < wave_count:
		return
	_stop()
	print("HOLDOUT %s COMPLETE" % id)
	complete()


## Hand the wave director back and drop the barriers.
func _stop() -> void:
	waves.auto_start = false
	waves.defense = null
	if waves.wave_cleared.is_connected(_on_wave_cleared):
		waves.wave_cleared.disconnect(_on_wave_cleared)
	waves.spawn_points = _saved_spawns
	EnemyScript.exclusions.erase(_exclusion)
	_lower_walls()


## The player died inside: the wave's enemies go and the barriers drop.
func _reset() -> void:
	waves.abort()
	_stop()
	waves.wave = 0
	waves_done = 0
	print("HOLDOUT %s RESET" % id)


## A wave enemy outside the raised walls (knocked or leapt out, or pushed out
## of a spawn by the wall itself) can never get back in, and waits at the
## barrier: the wave stalls. Bring it back through the nearest breach.
func _process(delta: float) -> void:
	if state != "active" or breaches.is_empty():
		return
	_watch_stragglers(delta)
	_out_t += delta
	if _out_t < OUTSIDE_CHECK:
		return
	_out_t = 0.0
	# the walls trap the player too: off a roof past the barrier, they could
	# never get back in (the ring has no gaps; breaches are where waves
	# appear), so the holdout could never end. Back in at the nearest breach.
	if player != null and is_instance_valid(player) and player.is_alive() and not inside(player.global_position, 1.0):
		var pb: Vector3 = breaches[0]
		for b in breaches:
			if _flat(b, player.global_position) < _flat(pb, player.global_position):
				pb = b
		player.global_position = pb + Vector3.UP * 0.5
		player.velocity = Vector3.ZERO
		player.notify("BACK INSIDE THE BARRIER")
		print("HOLDOUT %s: the player left the walls; back in at a breach" % id)
	for e in get_tree().get_nodes_in_group("enemy"):
		if not is_instance_valid(e) or not e.alive or e.aware:
			continue
		var p: Vector3 = (e as Node3D).global_position
		if inside(p, 0.6) or not inside(p, 15.0):
			continue
		var best: Vector3 = breaches[0]
		for b in breaches:
			if _flat(b, p) < _flat(best, p):
				best = b
		e.global_position = best + Vector3.UP * 0.5
		e.velocity = Vector3.ZERO
		print("HOLDOUT %s: a %s outside the walls came back through a breach" % [id, e.type])


## The wave's last one or two enemies, alive STRAGGLE_RESCUE s without a
## kill: lost somewhere they can't come back from (a CI run waited 25 game-
## minutes on one in the Hulk's wall-less counterattack, and the player can't
## leave a holdout). Like waves.gd pulling stragglers in, but by moving them
## to the nearest breach, facing the player. The line says where each was, so
## the spot can be fixed.
const STRAGGLE_RESCUE := 60.0
var _straggle_t := 0.0
var _straggle_alive := -1


func _watch_stragglers(delta: float) -> void:
	if waves == null or not waves.in_wave or (not waves.to_spawn.is_empty() and not waves.waiting_for_finale()) or waves.alive_count > 2 \
			or waves.alive_count != _straggle_alive:
		_straggle_t = 0.0
		_straggle_alive = waves.alive_count if waves != null else -1
		return
	_straggle_t += delta
	if _straggle_t < STRAGGLE_RESCUE:
		return
	_straggle_t = 0.0
	for e in get_tree().get_nodes_in_group("enemy"):
		if not is_instance_valid(e) or not e.alive or e.aware:
			continue
		var p: Vector3 = (e as Node3D).global_position
		var best: Vector3 = breaches[0]
		var pp: Vector3 = player.global_position if player != null and is_instance_valid(player) else center
		for b in breaches:
			if _flat(b, pp) < _flat(best, pp):
				best = b
		print("HOLDOUT %s: a straggling %s at (%.1f, %.1f, %.1f), %s, brought to a breach" % [id, e.type, p.x, p.y, p.z, e.state])
		e.global_position = best + Vector3.UP * 0.5
		e.velocity = Vector3.ZERO
		e.known_pos = pp


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func blocks_travel() -> bool:
	return state == "active"


func step_text() -> String:
	match state:
		"active":
			return "Survive: wave %d of %d" % [mini(waves_done + 1, wave_count), wave_count]
		"complete":
			return "Held"
	return "Hold the beacon to start (%d waves)" % wave_count


func _wall_mat() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.35, 0.1, 0.3, 0.8)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.emission_enabled = true
	m.emission = Color(0.6, 0.15, 0.45)
	m.emission_energy_multiplier = 0.8
	m.roughness = 0.3
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


func _raise_walls() -> void:
	var mat := _wall_mat()
	var n := int(ceil(TAU * radius / SEG_LEN))
	var seg := TAU * radius / n + 0.6   # overlap so corners close
	var total := WALL_H + WALL_DEPTH
	breaches.clear()
	for i in breach_count:
		var a := TAU * (float(i) + 0.5) / breach_count
		var bp := center + Vector3(cos(a), 0, sin(a)) * (radius - 4.0)
		if not breach_points.is_empty():
			# the zone placed them (the Desert relay's gaps)
			bp = breach_points[i % breach_points.size()]
			breaches.append(Vector3(bp.x, arena.height_at(bp.x, bp.z), bp.z))
		else:
			breaches.append(_walkable_breach(Vector3(bp.x, arena.height_at(bp.x, bp.z), bp.z), a))
	for i in n:
		var a := TAU * i / n
		var p := center + Vector3(cos(a), 0, sin(a)) * radius
		var ground: float = arena.height_at(p.x, p.z)
		var body := StaticBody3D.new()
		body.collision_layer = 1
		body.collision_mask = 0
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(seg, total, 1.0)
		cs.shape = box
		body.add_child(cs)
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = box.size
		mi.mesh = bm
		mi.material_override = mat
		body.add_child(mi)
		add_child(body)
		var top := Vector3(p.x, ground + WALL_H - total * 0.5, p.z)
		body.global_position = top - Vector3.UP * total
		# face the centre: the box's x axis runs along the ring
		body.rotation.y = -a + PI * 0.5
		var tw := body.create_tween()
		tw.tween_property(body, "global_position", top, RISE_TIME).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		walls.append(body)
	# breaches: glowing rifts in the wall where the waves come through
	for bp in breaches:
		var l := OmniLight3D.new()
		l.light_color = Color(0.9, 0.3, 0.7)
		l.light_energy = 2.0
		l.omni_range = 7.0
		add_child(l)
		l.global_position = bp + Vector3.UP * 1.5
		walls.append(l)
	Sfx.play_at(self, "roar", center, 2.0, 0.6)


## A breach where enemies can stand and walk in to the centre without
## leaving the ring: `bp` itself when it can (always, on open ground like the
## jungle's), else the nearest such spot round the ring from `a`. Meridian's
## rings cross city blocks, where a breach could land inside a building or
## behind one, with the only way in back out through the barrier.
func _walkable_breach(bp: Vector3, a: float) -> Vector3:
	var maps: Array = arena.get("nav_maps") if arena.get("nav_maps") != null else []
	if maps.is_empty():
		return bp
	var map: RID = maps[maps.size() - 1].map   # the bulwark's: everything fits there
	if NavigationServer3D.map_get_iteration_id(map) == 0 or _breach_ok(map, bp):
		return bp
	for step in range(1, 19):
		for s in [1.0, -1.0]:
			var b: float = a + s * step * deg_to_rad(5.0)
			for r in [radius - 4.0, radius - 7.0, radius - 10.0]:
				var p := center + Vector3(cos(b), 0, sin(b)) * maxf(r, 3.0)
				p.y = arena.height_at(p.x, p.z)
				if _breach_ok(map, p):
					return p
	return bp


## On the navmesh, and from it and from round it (waves.gd drops enemies
## within 2.5 m) the path to the centre stays inside the ring.
func _breach_ok(map: RID, p: Vector3) -> bool:
	var q := NavigationServer3D.map_get_closest_point(map, p)
	if Vector2(q.x - p.x, q.z - p.z).length() > 1.0 or absf(q.y - p.y) > 1.2:
		return false
	var goal := NavigationServer3D.map_get_closest_point(map, Vector3(center.x, arena.height_at(center.x, center.z), center.z))
	for o in [Vector3.ZERO, Vector3(2.5, 0, 0), Vector3(-2.5, 0, 0), Vector3(0, 0, 2.5), Vector3(0, 0, -2.5)]:
		var s := NavigationServer3D.map_get_closest_point(map, q + o)
		var path := Nav.path(map, s, goal)
		if path.is_empty() or path[path.size() - 1].distance_to(goal) > 2.0:
			return false
		for pt in path:
			if Vector2(pt.x - center.x, pt.z - center.z).length() > radius - 0.5:
				return false
	return true


func _lower_walls() -> void:
	for w in walls:
		if not is_instance_valid(w):
			continue
		if w is StaticBody3D:
			var tw := (w as Node3D).create_tween()
			tw.tween_property(w, "global_position", (w as Node3D).global_position - Vector3.UP * (WALL_H + WALL_DEPTH), RISE_TIME)
			tw.tween_callback(w.queue_free)
		else:
			w.queue_free()
	walls.clear()


## Whether `p` is inside the ring (for tests).
func inside(p: Vector3, margin := 0.0) -> bool:
	return Vector2(p.x - center.x, p.z - center.z).length() <= radius + margin
