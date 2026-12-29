extends RefCounted
## Drive the same movement and combat intents as the player. In endless mode
## circle the arena, break contact to recharge and use breaks for resupply.
## Campaign objectives and restocking routes come from Campaign._drive_bot().

const Nav = preload("res://scripts/nav.gd")
const Weapons = preload("res://scripts/weapons.gd")
const Pickup = preload("res://scripts/pickup.gd")
const WeaponPickup = preload("res://scripts/weapon_pickup.gd")
const LongPath = preload("res://scripts/long_path.gd")
const PATROL := [Vector3(48, 0, 48), Vector3(-48, 0, 48), Vector3(-48, 0, -48), Vector3(48, 0, -48)]
const REACTION := 0.20

var player: CharacterBody3D
var _target: Node3D
var _tracking := 0.0
var _recovering := false
var _escape := 0.0
var _breather := 0.0
var _advance := 0.0
var _heal_delay := 0.0
var _dodge := 0.0
var _supply: Node3D
var _drop: Node3D
var _scan := 0.0
var _resupplying := false
var _corner := 0
var _restock_wave := 0
var _heading := 1
var _quiet := 0.0
var _strafe := 1.0
var _strafe_t := 0.0
## Campaign wander: time spent pressing on without moving (a wall, a ledge).
var _stall_t := 0.0
var _detour_t := 0.0
var _path: PackedVector3Array = PackedVector3Array()
var _path_i := 0
var _path_t := 0.0
var _path_start := Vector3.INF
## This corner has to be taken on the path itself, not cut.
var _careful := false
var _tight_turn := false
## How long it has stood at the end of a path that stops well short of its
## goal (it hopped onto a crate stack whose top baked a navmesh island).
var _island_t := 0.0
## Where it last got 4 m on, and the walking time since: sliding to and fro
## along something it can't step onto (the side of the jungle temple's ramp)
## is too quick for _stall_t.
var _lap_at := Vector3.INF
var _lap_t := 0.0
## The same for any path: held up for 3 s, it stops cutting corners for a while
## (a kerb it can walk round but not over).
var _held_at := Vector3.INF
var _held_t := 0.0


func _init(p: CharacterBody3D) -> void:
	player = p


func drive(delta: float) -> void:
	var p := player
	var camera: Camera3D = p.camera
	var head: Node3D = p.head
	p.in_interact = false
	p.in_move = Vector2.ZERO
	p.in_fire = false
	p.in_fire_just = false
	p.in_aim = false
	p.in_jump = false
	_dodge -= delta
	p.in_sprint = false
	p.in_crouch = false
	p.in_reload = false
	p.in_switch = false
	p.in_select = -1
	p.in_grenade = false
	p.in_melee = false
	var best: Node3D = null
	var best_d := 1e9
	var best_score := INF
	var best_aim := Vector3.ZERO
	var waves := p.get_node_or_null("../Waves")
	# Campaign defenses also enable Waves.auto_start inside their barriers.
	var wave_mode: bool = waves != null and not p.has_node("../Campaign")
	var cleanup: bool = wave_mode and waves.remaining() in [1, 2, 3]
	var bearing := Vector3.ZERO
	var pressure := Vector3.ZERO
	var space := p.get_world_3d().direct_space_state
	for e in p.get_tree().get_nodes_in_group("enemy"):
		var d := p.global_position.distance_to((e as Node3D).global_position)
		# Stick with a visible target through a burst. Switch for a rush.
		var score := d * (0.48 if e == _target else 1.0)
		var offset: Vector3 = e.global_position - p.global_position
		offset.y = 0.0
		if wave_mode and offset.length() < 35.0:
			pressure += offset.normalized()
		if cleanup and bearing.is_zero_approx():
			bearing = offset.normalized()
		# Outside the field of view, turn only for contacts on the 35 m radar.
		if (-p.global_transform.basis.z).dot((e.global_position - p.global_position).normalized()) < 0.65:
			if d > 35.0 or (e.aware and e.awareness != "combat"):
				continue
		# A cloaked Lancer gives away its position with the charge beam.
		if e.cloak_alpha() > 0.5 and not (e.beam_root != null and e.beam_root.visible):
			continue
		if e.type == "bulwark" and d > 7.0:
			score *= 1.6
		if score < best_score and d < 70.0:
			# the head, else the body: an enemy firing over a wall or through a
			# window shows only its head, and the bot has to answer it
			for y in [float(e.head_y), 1.0]:
				var aim: Vector3 = (e as Node3D).global_position + Vector3.UP * y
				var q := PhysicsRayQueryParameters3D.create(camera.global_position, aim, 1)
				if space.intersect_ray(q).is_empty():
					best = e
					best_score = score
					best_d = d
					best_aim = aim
					break
	# campaign: hive hearts and pods when nothing is close and shooting back
	# (pods keep releasing enemies, so it has to break them to stop that)
	var growths: Array = p.get_tree().get_nodes_in_group("hive_part")
	var wander := Vector3(0, 0, 8)
	var goal = p.bot_goal
	if goal is Vector3:
		growths = growths.filter(func(g): return p.global_position.distance_to((g as Node3D).global_position) < 70.0)
	if (best == null or best_d > 12.0) and not growths.is_empty():
		var near_d := 1e9
		var reach := 70.0 if best == null else 40.0
		var g_best: Node3D = null
		var g_d := 1e9
		for g in growths:
			var gp: Vector3 = (g as Node3D).global_position + Vector3.UP * float(g.size)
			var d := p.global_position.distance_to(gp)
			if d < near_d:
				near_d = d
				wander = gp
			var score := d * (0.7 if g == _target else 1.0)
			if score < g_d and d < reach:
				# enemies' layer too: a boss's egg sac behind her body is hidden
				var q := PhysicsRayQueryParameters3D.create(camera.global_position, gp, 1 | 4, [g.get_rid()])
				if space.intersect_ray(q).is_empty():
					g_best = g
					g_d = score
					best_aim = gp
		if g_best != null:
			best = g_best
			best_d = p.global_position.distance_to(best_aim)
	if goal is Vector3:
		# If a line of fire is ineffective, change the angle along the
		# objective path. A distant pod should not pin the bot in place.
		_advance -= delta
		if _tracking > 7.0 and is_instance_valid(_target) and best == _target and p.hitmarker <= 0.0:
			_advance = 2.5
		if _advance > 0.0 and best_d > 6.0:
			best = null
		_heal_delay -= delta
		if p.injectors > 0 and p.health <= p.max_health - 45.0 and _heal_delay <= 0.0:
			var gadgets := p.get_node_or_null("../Campaign/Gadgets")
			if gadgets != null:
				gadgets.use_injector()
				_heal_delay = 1.0
		# growths are only targets here: the path decides where it walks
		# (straight at a pod behind a ridge, it walks into the ridge)
		wander = _follow(goal, delta)
	var dry: bool = goal is Vector3 and p.weapons.all(func(st): return Weapons.is_empty(st))
	if dry and (best == null or p.bot_restock or best.is_in_group("hive_part") or Vector2(goal.x - p.global_position.x, goal.z - p.global_position.z).length() > 20.0):
		best = null   # dry: walk (campaign.gd points it at an outpost)
	var circuit := Vector3.ZERO
	if wave_mode:
		# The human cache is a fixed landmark on every wave map.
		if not is_instance_valid(_supply):
			for cache in p.get_tree().get_nodes_in_group("ammo_cache"):
				if cache.family == "human":
					_supply = cache
					break
		circuit = _wave_move(waves, pressure, bearing, delta)
		wander = p.global_position + circuit
		if _recovering or (_resupplying and Weapons.is_empty(p.weapons[0])):
			best = null
	var roaming: bool = not growths.is_empty() or goal is Vector3
	_strafe_t -= delta
	if _strafe_t <= 0.0:
		_strafe_t = randf_range(1.0, 2.5)
		_strafe = -_strafe
	if not is_instance_valid(_target) or best != _target:
		_target = best
		_tracking = 0.0
	_tracking += delta
	_quiet = _quiet + delta if best == null else 0.0
	if best != null:
		# Follow our own strafe with the mouse; leave enemy motion to tracking.
		var to := best_aim - camera.global_position - Vector3(p.velocity.x, 0, p.velocity.z) * 0.05
		var yaw := atan2(-to.x, -to.z)
		var pitch := atan2(to.y, Vector2(to.x, to.z).length())
		p.rotation.y = rotate_toward(p.rotation.y, yaw, minf(5.5, absf(angle_difference(p.rotation.y, yaw)) * 15.0) * delta)
		head.rotation.x = lerpf(head.rotation.x, pitch, minf(14.0 * delta, 1.0))
		var err := absf(angle_difference(p.rotation.y, yaw)) + absf(head.rotation.x - pitch)
		var aligned := err < clampf(0.50 / maxf(best_d, 0.1), 0.018, 0.16)
		p.in_fire = aligned and _tracking >= REACTION and (p.is_on_floor() or best_d < 10.0)
		p.in_aim = best_d > (12.0 if wave_mode else 17.0) and p.reloading <= 0.0
		var retreat: bool = best_d < 9.0 or p.reloading > 0.0 or p.shield < 35.0
		if _strafe_t < 1.0 and Vector2(p.velocity.x, p.velocity.z).length() < 2.0:
			_strafe_t = 0.0
		p.in_move = Vector2(_strafe, 0.85 if retreat else -0.25).normalized()
		var push: bool = not best.is_in_group("hive_part") and best_d > 12.0
		if goal is Vector3 and best.is_in_group("hive_part"):
			# a growth far down a city street: it stood plinking at a pod 50 m
			# off that it couldn't kill from there
			push = best_d > 30.0
		if roaming and push and (not retreat or p.bot_restock):
			# keep pushing toward the hive while trading shots at range
			var to_w := wander - p.global_position
			var local: Vector3 = p.global_transform.basis.inverse() * Vector3(to_w.x, 0.0, to_w.z).normalized()
			p.in_move = Vector2(local.x + _strafe * 0.3, local.z).limit_length(1.0)
		var growth: bool = goal is Vector3 and best.is_in_group("hive_part")
		if growth and best_d < 7.0:
			# a heart or pod up close: strafing round it at 2 m the aim lagged
			# and it barely fired, clubbing a 1500 hp heart for minutes. Step
			# back and shoot it
			p.in_move = Vector2(_strafe * 0.3, 0.6)
		if goal is Vector3 and not growth and p.is_on_floor() and _dodge <= 0.0 and (p.reloading > 0.0 or best_d < 7.0):
			p.in_jump = true
			_dodge = 1.8
		if not circuit.is_zero_approx():
			var local := p.global_transform.basis.inverse() * circuit.normalized()
			p.in_move = Vector2(local.x, local.z)
			if p.is_on_floor() and _dodge <= 0.0 and (p.reloading > 0.0 or best_d < 8.0 or p.shield < p.max_shield):
				p.in_jump = true
				_dodge = 1.65
			if p.in_move.y < -0.4 and best_d < 15.0:
				p.in_move = Vector2(_strafe, 0.4)
		if dry or (wave_mode and not _resupplying and p.weapons.all(func(st): return Weapons.is_empty(st))):
			p.in_move = Vector2(0, -1)   # at its goal (a holdout) and dry: close in and club it
		if _tracking >= REACTION and best_d < 2.5 and (dry or not growth):
			p.in_melee = true
		if p.in_fire and 13.0 < best_d and best_d < 23.0 and (p.reloading > 0.0 or best.get("type") == "bulwark"):
			p.in_grenade = true
	else:
		var to_c := wander - p.global_position
		if roaming:
			to_c.y = 0.0
		var precise: bool = goal is Vector3 and _careful and _path_i < _path.size() - 1
		var stop := 0.8 if not circuit.is_zero_approx() or goal is Vector3 else 4.0
		# Sweep for defenders behind the objective, including distant
		# snipers outside the motion tracker's range.
		if goal is Vector3 and to_c.length() <= stop:
			p.rotation.y += 1.8 * delta
		if to_c.length() > (0.25 if precise else stop):
			p.rotation.y = lerp_angle(p.rotation.y, atan2(-to_c.x, -to_c.z), minf(4.0 * delta, 1.0))
			p.in_move = Vector2(0, -1)
			p.in_sprint = not circuit.is_zero_approx()
			if _recovering and p.is_on_floor() and p.velocity.length() > 7.0 and _dodge <= 0.0:
				_dodge = 1.25
				p.in_jump = true
			if p.in_sprint:
				var direction := p.global_transform.basis.inverse() * circuit.normalized()
				p.in_move = Vector2(direction.x, direction.z)
			if roaming or p.in_sprint:
				# walking at a hive across rough ground: hop and side-step round
				# whatever stops it
				_stall_t = _stall_t + delta if Vector2(p.velocity.x, p.velocity.z).length() < 1.5 else 0.0
				_lap_t += delta
				if p.global_position.distance_squared_to(_lap_at) > 16.0:
					_lap_at = p.global_position
					_lap_t = 0.0
				if _stall_t > 0.8 or _lap_t > 6.0:
					_stall_t = 0.0
					_lap_t = 4.0   # again in 2 s if that didn't do it
					_detour_t = 1.5
					p.in_jump = true
				if precise:
					# Move toward the corner even while the camera turns.
					var local := p.global_transform.basis.inverse() * to_c.normalized()
					p.in_move = Vector2(local.x, local.z)
				elif _detour_t > 0.0:
					_detour_t -= delta
					p.in_move = Vector2(_strafe, -0.4)
	p.in_fire_just = p.in_fire
	_weapons(wave_mode)


func _weapons(wave_mode: bool) -> void:
	var p := player
	var w: Dictionary = p.weapons[p.current]
	var other: int = 1 - p.current
	# Finish a reload before changing guns. A resupply may have filled the
	# other reserve while this magazine was empty.
	if not wave_mode and Weapons.uses_mag(w) and w.reserve > 0:
		if p.reloading > 0.0 or w.ammo == 0:
			p.in_reload = p.reloading <= 0.0
			p.in_fire = false
			p.in_fire_just = false
			return
	# A reload blocks sprint. Switch to cancel it and finish it once safe.
	if _recovering and p.reloading > 0.0 and not p.shield_charging and p.weapons.size() == 2:
		p.in_switch = true
	elif wave_mode and p.current == 1 and Weapons.is_empty(w) and is_instance_valid(p.interact_target) \
			and p.interact_target.state.id in ["repeater", "spitter", "quillcaster", "maw"]:
		p.in_interact = true
	elif p.current == 1 and not Weapons.is_empty(p.weapons[0]) and p.weapons[0].overheated <= 0.0 and (wave_mode or _quiet > 0.4):
		# Return to the primary after scavenging or visiting an outpost.
		p.in_switch = true
	elif w.overheated > 0.0 or Weapons.is_empty(w):
		if p.weapons.size() > 1 and not Weapons.is_empty(p.weapons[other]) and p.weapons[other].overheated <= 0.0:
			p.in_switch = true
	elif Weapons.uses_mag(w) and (w.ammo == 0 or (_quiet > 0.45 and w.ammo < w.mag * 0.75)):
		p.in_reload = not _recovering or p.shield_charging
	if w.mode in ["beam", "rail", "heave"] and w.charge >= w.charge_time:
		p.in_fire = false


func _visible_drop(low: bool) -> Node3D:
	var p := player
	var nearest: Node3D
	var reach := 24.0
	if not low and p.health > 70.0:
		return null
	var eye: Vector3 = p.camera.global_position
	for item in p.get_parent().get_children():
		if not item is Pickup:
			continue
		if not ((item.kind == "health" and p.health <= 70.0) or (low and item.kind == "ammo")):
			continue
		var at: Vector3 = item.global_position + Vector3.UP * 0.5
		if eye.distance_to(at) >= reach or not p.camera.is_position_in_frustum(at):
			continue
		var q := PhysicsRayQueryParameters3D.create(eye, at, 1)
		if p.get_world_3d().direct_space_state.intersect_ray(q).is_empty():
			nearest = item
			reach = eye.distance_to(at)
	return nearest


func _wave_move(waves: Node, pressure: Vector3, bearing: Vector3, delta: float) -> Vector3:
	var p := player
	var pos := p.global_position
	var low: bool = Weapons.fullness(p.weapons[0]) <= p.REFILL_BELOW
	var wave: int = waves.wave if waves.in_wave else waves.wave + 1
	if is_instance_valid(_supply) and pos.distance_to(_supply.global_position) < 1.5 and _supply.refills == 0:
		# Remember the empty cache until the announced restock before a swarm.
		_restock_wave = wave + WeaponPickup.RESTOCK_EVERY - wave % WeaponPickup.RESTOCK_EVERY
	var need_ammo: bool = _resupplying or waves.remaining() <= 2 or Weapons.is_empty(p.weapons[0])
	_resupplying = low and wave >= _restock_wave and is_instance_valid(_supply) and need_ammo
	# Take a short sprint to open distance before a crowd can surround us.
	_escape = maxf(0.0, _escape - delta)
	_breather = maxf(0.0, _breather - delta)
	if pressure.length() >= 3.0 and _breather <= 0.0:
		_escape = 2.5
		_breather = 9.0
	var was_recovering := _recovering
	_recovering = _escape > 0.0 or p.shield < 75.0 or (_recovering and p.shield < 98.0)
	if _recovering and not was_recovering and pressure.dot(pos.direction_to(PATROL[_corner])) > 0.8:
		_heading *= -1
		_corner = posmod(_corner + _heading, 4)
		_path_t = 0.0
	if pos.distance_to(PATROL[_corner]) < 10.0:
		_corner = posmod(_corner + _heading, 4)
		_path_t = 0.0
	_scan -= delta
	if _scan <= 0.0:
		_scan = 0.25
		_drop = _visible_drop(low)
	var point: Vector3 = PATROL[_corner]
	if _resupplying:
		point = _supply.global_position
	elif not _recovering and is_instance_valid(_drop):
		point = _drop.global_position
	elif not _recovering and not bearing.is_zero_approx() and _quiet > 1.0:
		point = pos + bearing * 18.0
	elif _quiet > 8.0 and waves.remaining() > 0 and not _recovering:
		point = Vector3.ZERO
	var step := _follow(point, delta) - pos
	step.y = 0.0
	return step


## Does the path go up onto a deck or a bridge (over 1 m above the ground)
## within the next few corners? Cutting one there means walking into the side
## of the ramp, or off it.
func _deck_ahead() -> bool:
	var camp := player.get_node_or_null("../Campaign")
	if camp == null or camp.get("arena") == null:
		return false
	for i in range(_path_i, mini(_path_i + 5, _path.size())):
		var at := _path[i]
		if at.distance_squared_to(player.global_position) > 400.0:
			return false
		if at.y > camp.arena.height_at(at.x, at.z) + 1.0:
			return true
	return false


## The next point on a navmesh path to `goal`, repathed every second.
func _follow(goal: Vector3, delta: float) -> Vector3:
	var p := player
	_path_t -= delta
	if _path_t <= 0.0 or _path_i >= _path.size():
		_path_t = 1.0
		var map: RID = p.get_world_3d().navigation_map
		if NavigationServer3D.map_get_iteration_id(map) > 0:
			# the path starts at the nearest point on the navmesh: off the mesh
			# (a slope it slid onto) the bot walks back to that point first
			# Cutting a corner can leave us sliding inside a recess (Meridian
			# metro). If a second gained little ground, follow the bends closely.
			_tight_turn = not _tight_turn and _path_start.distance_squared_to(p.global_position) < 1.0
			_path_start = p.global_position
			_path = LongPath.between(map, Nav.foothold(map, p.global_position), goal)
			_path_i = 0
	if p.global_position.distance_squared_to(_held_at) > 4.0 and _held_t < 3.0 or _held_t > 8.0:
		_held_at = p.global_position
		_held_t = 0.0
	_held_t += delta
	_careful = _tight_turn or _held_t > 3.0 or _deck_ahead()
	var reach := 0.3 if _careful else 1.5
	while _path_i < _path.size() - 1 and Vector2(_path[_path_i].x - p.global_position.x, _path[_path_i].z - p.global_position.z).length() < reach:
		_path_i += 1
	if _path_i < _path.size():
		var end: Vector3 = _path[_path.size() - 1]
		var short: bool = Vector2(end.x - goal.x, end.z - goal.z).length() > 3.0
		var there: bool = Vector2(end.x - p.global_position.x, end.z - p.global_position.z).length() < 2.0
		_island_t = _island_t + delta if short and there else 0.0
		if _island_t > 3.0:
			# stranded on an island (CI: 50 minutes on a crate stack's top,
			# its path ending at the crate's edge): walk straight off at the goal
			if _island_t > 6.0:
				_island_t = 0.0
			return goal
		return _path[_path_i]
	return goal
