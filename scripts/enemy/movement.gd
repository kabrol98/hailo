extends RefCounted
## Navigation recovery, goal selection and separation.

const Specialists = preload("res://scripts/enemy/specialists.gd")
const Combat = preload("res://scripts/enemy/combat.gd")
const Awareness = preload("res://scripts/enemy/awareness.gd")
const Enemy = preload("res://scripts/enemy/body.gd")

## Higher above its feet than an enemy can hop.
const OVERHEAD := 2.0


static func unstick(actor: Enemy, delta: float, move_dir: Vector3) -> void:
	# hop over small ledges we walk into
	if actor.is_on_floor() and actor.is_on_wall() and move_dir.length_squared() > 0.25 and not actor.leaping:
		var n := actor.get_wall_normal()
		if n.dot(move_dir) < -0.5:
			actor.velocity.y = 4.5
	# detect stalls: wanting to move but not making progress
	var moved := Vector2(actor.global_position.x - actor._last_pos.x, actor.global_position.z - actor._last_pos.z).length()
	actor._last_pos = actor.global_position
	if move_dir.length_squared() > 0.25 and moved < actor.speed * delta * 0.25:
		actor.stuck_t += delta
	else:
		actor.stuck_t = maxf(actor.stuck_t - delta * 2.0, 0.0)
	# dithering: Godot's navmesh A* scores polygons by their entry points, so
	# near a big polygon's edge it can return a long detour from one spot and
	# the short way from a step further on. With a repath every 0.3 s the
	# enemy turns back and forth between the two at full speed and never gets
	# anywhere (the city yard's barrier corner did this to bulwarks). Heading
	# somewhere far but no further from where it was a few seconds ago: stop
	# repathing and follow the route it's on out of there.
	var far := Vector2(actor.goal.x - actor.global_position.x, actor.goal.z - actor.global_position.z).length() > Enemy.PROGRESS_GOAL
	actor._prog_t += delta
	if not far or actor.leaping or actor.slam_t > 0.0 or actor.charge_t > 0.0:
		actor._prog_t = 0.0
		actor._prog_pos = actor.global_position
	elif actor._prog_t >= Enemy.PROGRESS_WINDOW:
		if Vector2(actor.global_position.x - actor._prog_pos.x, actor.global_position.z - actor._prog_pos.z).length() < Enemy.PROGRESS_MIN:
			actor._commit_ahead()
		actor._prog_t = 0.0
		actor._prog_pos = actor.global_position
	if actor.stuck_t > 1.2:
		actor.stuck_t = 0.0
		var a := randf() * TAU
		actor.goal = actor._nav_point(actor.global_position + Vector3(cos(a), 0, sin(a)) * 5.0)
		actor.agent.target_position = actor.goal
		actor.repath_t = 1.5
		var walk := actor._nav_point(actor.global_position)
		if walk.y - actor.global_position.y > OVERHEAD:
			# it fell off a rim onto a ledge of the rock face, and every path
			# starts back up there: jump clear of the face, to the ground below
			var out := Vector3(actor.global_position.x - walk.x, 0, actor.global_position.z - walk.z)
			out = (out.normalized() if out.length() > 0.1 else Vector3.ZERO) + Vector3(cos(a), 0, sin(a)) * 0.6
			actor.velocity = out.normalized() * 6.0 + Vector3.UP * 5.0
			actor.leaping = true
			actor.leap_t = 0.3
		elif actor.is_on_floor():
			actor.velocity = Vector3(cos(a) * actor.speed, 4.5, sin(a) * actor.speed)
		else:
			# wedged off the ground (e.g. against a door frame): push sideways
			# and down instead of hopping further into it
			actor.velocity = Vector3(cos(a) * actor.speed, minf(actor.velocity.y, -2.0), sin(a) * actor.speed)


## Heads for the point Enemy.COMMIT_AHEAD metres further along the current path and
## holds that target for Enemy.COMMIT_TIME seconds, so a flip-flopping route can't
## turn the enemy around again. Without a path, the random stall hop instead.
static func commit_ahead(actor: Enemy) -> void:
	var path := actor.agent.get_current_navigation_path()
	var i := actor.agent.get_current_navigation_path_index()
	if i < 0 or i >= path.size():
		actor.stuck_t = 1.3
		return
	var from := actor.global_position
	var left := Enemy.COMMIT_AHEAD
	var target := path[path.size() - 1]
	while i < path.size():
		var d := from.distance_to(path[i])
		if d >= left:
			target = from.lerp(path[i], left / d)
			break
		left -= d
		from = path[i]
		i += 1
	actor.agent.target_position = target
	actor.repath_t = Enemy.COMMIT_TIME


static func think(actor: Enemy, _delta: float, dist: float, to_p: Vector3) -> void:
	var dir := to_p.normalized() if dist > 0.01 else Vector3.FORWARD
	var perp := Vector3(-dir.z, 0, dir.x)
	# aware enemies chase where they last saw (or heard) the player
	var ppos: Vector3 = actor.player.global_position if not actor.aware or actor.los else actor.known_pos
	if actor.aware:
		ppos = Awareness.reachable(actor, ppos)
	if actor.type == "howler":
		actor._alarm_run = Specialists.run_to_alarm(actor)
		if actor._alarm_run:
			return
		# no spore to run to (or the alarm is raised): it keeps its distance
		# like a trooper, with nothing to shoot
	var hunts: String = actor.type
	if hunts == "stalker" and actor.weapon_id == "quillcaster":
		hunts = "circles"   # it keeps off and strafes, like a trooper
	match hunts:
		"stalker":
			actor.goal = ppos
			if actor.vocal_cd <= 0.0 and dist < 25.0:
				actor.vocal_cd = randf_range(3.0, 6.0)
				Combat.call_out(actor, "screech", -2.0, randf_range(0.9, 1.2))
		"bulwark":
			if not actor.los or dist > (30.0 if actor.weapon_id == "gall_cannon" else 16.0):
				actor.goal = ppos
			else:
				if actor.strafe_t <= 0.0:
					actor.strafe_t = randf_range(2.0, 4.0)
					actor.strafe_dir = -actor.strafe_dir
				actor.goal = actor._nav_point(actor.global_position + perp * actor.strafe_dir * 3.0 + dir * 1.5)
		_:
			if actor.state == "retreat":
				if actor.state_t <= 0.0 or actor.shield >= actor.max_shield * 0.9:
					actor.state = "fight"
				elif actor.repath_t <= 0.05:
					actor.goal = actor._nav_point(actor.global_position - dir * 8.0 + perp * actor.strafe_dir * 4.0)
				return
			if not actor.los or dist > actor.max_range:
				actor.goal = ppos
			elif dist < actor.min_range:
				actor.goal = actor._nav_point(actor.global_position - dir * 6.0 + perp * actor.strafe_dir * 2.0)
			else:
				if actor.strafe_t <= 0.0:
					actor.strafe_t = randf_range(1.2, 2.8)
					if randf() < 0.6:
						actor.strafe_dir = -actor.strafe_dir
					actor.goal = actor._nav_point(actor.global_position + perp * actor.strafe_dir * randf_range(3.0, 6.0))


static func separation(actor: Enemy) -> Vector3:
	var push := Vector3.ZERO
	for e in actor.get_tree().get_nodes_in_group("enemy"):
		if e == actor:
			continue
		var d: Vector3 = actor.global_position - (e as Node3D).global_position
		d.y = 0.0
		var l := d.length()
		var min_d: float = actor.radius + e.radius + 0.4
		if l < min_d and l > 0.001:
			push += d / l * (1.0 - l / min_d)
	return push
