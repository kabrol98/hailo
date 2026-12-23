extends RefCounted
## The autotest bot (--autotest): fills the player's input intents instead of
## the keyboard / controller. It turns to the nearest enemy in sight (body or
## head), strafes, fires when on target, aims at range, melees up close,
## throws the odd grenade, reloads and swaps away from empty or overheated
## weapons. With no enemy in sight it shoots a hive growth it can see (campaign
## zones: hearts, pods, a boss's egg sacs and, once they're burst, the boss
## itself; all in the "hive_part" group), else walks toward the nearest one,
## else back toward the middle of the map. In a campaign it walks the navmesh to player.bot_goal (the tracked
## objective) instead.

const Weapons = preload("res://scripts/weapons.gd")

var player: CharacterBody3D
var _strafe := 1.0
var _strafe_t := 0.0
## Campaign wander: time spent pressing on without moving (a wall, a ledge).
var _stall_t := 0.0
var _detour_t := 0.0
var _path: PackedVector3Array = PackedVector3Array()
var _path_i := 0
var _path_t := 0.0
var _path_start := Vector3.INF
var _tight_turn := false
## How long it has stood at the end of a path that stops well short of its
## goal (it hopped onto a crate stack whose top baked a navmesh island).
var _island_t := 0.0
## Where it last got 4 m on, and the walking time since: sliding to and fro
## along something it can't step onto (the side of the jungle temple's ramp)
## is too quick for _stall_t.
var _lap_at := Vector3.INF
var _lap_t := 0.0


func _init(p: CharacterBody3D) -> void:
	player = p


func drive(delta: float) -> void:
	var p := player
	var camera: Camera3D = p.camera
	var head: Node3D = p.head
	p.in_move = Vector2.ZERO
	p.in_fire = false
	p.in_fire_just = false
	p.in_aim = false
	p.in_jump = false
	p.in_sprint = false
	p.in_crouch = false
	p.in_reload = false
	p.in_switch = false
	p.in_select = -1
	p.in_grenade = false
	p.in_melee = false
	var best: Node3D = null
	var best_d := 1e9
	var best_aim := Vector3.ZERO
	var space := p.get_world_3d().direct_space_state
	for e in p.get_tree().get_nodes_in_group("enemy"):
		var d := p.global_position.distance_to((e as Node3D).global_position)
		if d < best_d and d < 70.0:
			# the body, else the head: an enemy firing over a wall or through a
			# window shows only its head, and the bot has to answer it
			for y in [1.0, float(e.head_y)]:
				var aim: Vector3 = (e as Node3D).global_position + Vector3.UP * y
				var q := PhysicsRayQueryParameters3D.create(camera.global_position, aim, 1)
				if space.intersect_ray(q).is_empty():
					best = e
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
			if d < g_d and d < reach:
				# enemies' layer too: a boss's egg sac behind her body is hidden
				var q := PhysicsRayQueryParameters3D.create(camera.global_position, gp, 1 | 4, [g.get_rid()])
				if space.intersect_ray(q).is_empty():
					g_best = g
					g_d = d
					best_aim = gp
		if g_best != null:
			best = g_best
			best_d = g_d
	if goal is Vector3:
		# growths are only targets here: the path decides where it walks
		# (straight at a pod behind a ridge, it walks into the ridge)
		wander = _follow(goal, delta)
	var dry: bool = goal is Vector3 and p.weapons.all(func(st): return Weapons.is_empty(st))
	if dry and (best == null or p.bot_restock or best.is_in_group("hive_part") or Vector2(goal.x - p.global_position.x, goal.z - p.global_position.z).length() > 20.0):
		best = null   # dry: walk (campaign.gd points it at an outpost)
	var roaming: bool = not growths.is_empty() or goal is Vector3
	_strafe_t -= delta
	if _strafe_t <= 0.0:
		_strafe_t = randf_range(1.0, 2.5)
		_strafe = -_strafe
	if best != null:
		var tgt := best_aim
		var to := tgt - camera.global_position
		var yaw := atan2(-to.x, -to.z)
		var pitch := atan2(to.y, Vector2(to.x, to.z).length())
		p.rotation.y = lerp_angle(p.rotation.y, yaw, minf(8.0 * delta, 1.0))
		head.rotation.x = lerpf(head.rotation.x, pitch, minf(8.0 * delta, 1.0))
		var err := absf(angle_difference(p.rotation.y, yaw)) + absf(head.rotation.x - pitch)
		p.in_fire = err < 0.08
		p.in_aim = best_d > 20.0
		p.in_move = Vector2(_strafe, 0.3 if best_d > 15.0 else -0.3)
		var push: bool = not best.is_in_group("hive_part") and best_d > 12.0
		if goal is Vector3 and best.is_in_group("hive_part"):
			# a growth far down a city street: it stood plinking at a pod 50 m
			# off that it couldn't kill from there
			push = best_d > 30.0
		if roaming and push:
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
		if dry:
			p.in_move = Vector2(0, -1)   # at its goal (a holdout) and dry: close in and club it
		if best_d < 2.5 and (dry or not growth):
			p.in_melee = true
		if best_d < 22.0 and best_d > 8.0 and randf() < 0.004:
			p.in_grenade = true
	else:
		var to_c := wander - p.global_position
		if roaming:
			to_c.y = 0.0
		var precise: bool = goal is Vector3 and _tight_turn and _path_i < _path.size() - 1
		var stop := 0.8 if goal is Vector3 else 4.0
		if to_c.length() > (0.25 if precise else stop):
			p.rotation.y = lerp_angle(p.rotation.y, atan2(-to_c.x, -to_c.z), minf(4.0 * delta, 1.0))
			p.in_move = Vector2(0, -1)
			if roaming:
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
	var w: Dictionary = p.weapons[p.current]
	var other: int = 1 - p.current
	if w.overheated > 0.0 or Weapons.is_empty(w):
		if p.weapons.size() > 1 and not Weapons.is_empty(p.weapons[other]) and p.weapons[other].overheated <= 0.0:
			p.in_switch = true
	elif Weapons.uses_mag(w) and w.ammo == 0:
		p.in_reload = true
	if w.mode == "beam" and w.charge >= w.charge_time:
		p.in_fire = false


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
			_path = NavigationServer3D.map_get_path(map, p.global_position, goal, true)
			_path_i = 0
	var reach := 0.3 if _tight_turn else 1.5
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
