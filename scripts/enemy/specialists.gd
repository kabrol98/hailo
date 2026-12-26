extends RefCounted
## Howler alarm runs and sentry targeting.

const Combat = preload("res://scripts/enemy/combat.gd")
const Effects = preload("res://scripts/effects.gd")
const Difficulty = preload("res://scripts/difficulty.gd")
const Enemy = preload("res://scripts/enemy/body.gd")


## Head for the nearest live alarm spore of its hive and raise the alarm
## there. False when there's no spore to run to (none, all broken, or the
## alarm is already raised).
static func run_to_alarm(actor: Enemy) -> bool:
	if actor.howled:
		return false
	var sp := alarm_spore(actor)
	if sp == null:
		return false
	var at: Vector3 = sp.global_position
	actor.goal = actor._nav_point(at)
	var distance := Enemy._flat(actor.global_position, at)
	var reach := float(sp.get("size")) + 2.3
	if distance < reach:
		actor._howl(sp)
		return false
	if actor.thorn_audio and distance - reach < actor.speed * 0.32 and not actor._alarm_warning:
		actor.thorn_audio.warn()
		actor._alarm_warning = true
	if actor.vocal_cd <= 0.0:
		actor.vocal_cd = randf_range(1.2, 2.0)
		Combat.call_out(actor, "screech", 4.0, randf_range(0.55, 0.7))
	return true


## The hive (hive.gd) whose spores it runs to: its own alarm_hive, else its
## squad's objective.
static func alarm_owner(actor: Enemy) -> Node:
	var h: Node = actor.alarm_hive
	if h == null and actor.squad != null:
		h = actor.squad.owner_obj
	if h == null or not is_instance_valid(h) or not h.has_method("live_alarms"):
		return null
	return h


static func alarm_spore(actor: Enemy) -> Node3D:
	var h := alarm_owner(actor)
	if h == null:
		return null
	var best: Node3D = null
	var bd := 1e9
	for s in h.live_alarms():
		var d := actor.global_position.distance_to((s as Node3D).global_position)
		if d < bd:
			bd = d
			best = s
	return best


static func howl(actor: Enemy, sp: Node3D) -> void:
	actor.howled = true
	Combat.call_out(actor, "howl", 5.0)
	Effects.flash(actor, sp.global_position + Vector3.UP * 1.5, Color(0.25, 1.0, 0.85), 6.0, 10.0, 0.6)
	var h := alarm_owner(actor)
	if h != null:
		h.raise_alarm(actor)


# ---------------------------------------------------------------- sentry


## The sentry's whole update: rooted where it grew, facing its post's way, its
## head turning within the arc, spitting bolts in bursts at a player inside
## the arc, in sight and in range. Behind it, it can't shoot.
static func sentry(actor: Enemy, delta: float, dist: float, to_p: Vector3, player_alive: bool) -> void:
	actor.goal = actor.global_position
	if actor.aware:
		actor.rotation.y = actor.post_yaw
	actor.velocity = Vector3(0.0, actor.velocity.y - Enemy.GRAVITY * delta, 0.0)
	actor.move_and_slide()
	var rel := angle_difference(actor.rotation.y, atan2(-to_p.x, -to_p.z))
	var arc := absf(rel) <= Enemy.SENTRY_ARC
	var want := 0.0
	if actor.awareness == "combat" and player_alive:
		want = clampf(rel, -Enemy.SENTRY_ARC, Enemy.SENTRY_ARC)
	elif actor.awareness in ["investigate", "search"]:
		var d := actor.known_pos - actor.global_position
		want = clampf(angle_difference(actor.rotation.y, atan2(-d.x, -d.z)), -Enemy.SENTRY_ARC, Enemy.SENTRY_ARC)
	else:
		# only for show: it sees and fires by its post's facing (_could_see,
		# in_arc), not by where the head points
		want = sin(actor.aware_t * 0.5 + actor._scan()) * 0.9
	actor.turret.rotation.y = lerp_angle(actor.turret.rotation.y, want, minf(5.0 * delta, 1.0))
	if player_alive and actor.awareness == "combat":
		sentry_fire(actor, delta, dist, arc)
	actor._weak_mat.albedo_color = Color(1.0, 0.25, 0.1) * (3.0 + 1.5 * sin(Time.get_ticks_msec() * 0.006))


## `p` is in front of it, within Enemy.SENTRY_ARC of its facing.
static func in_arc(actor: Enemy, p: Vector3) -> bool:
	var d := p - actor.global_position
	return absf(angle_difference(actor.rotation.y, atan2(-d.x, -d.z))) <= Enemy.SENTRY_ARC


static func sentry_fire(actor: Enemy, delta: float, dist: float, arc: bool) -> void:
	if actor.burst_left > 0:
		actor.burst_cd -= delta
		if actor.burst_cd <= 0.0:
			actor.burst_left -= 1
			actor.burst_cd = 0.2
			if arc and actor.los:
				actor._shoot_bolt(Color(1.0, 0.62, 0.12), 7.0, 44.0)
		return
	if actor.los and arc and dist < actor.sentry_range:
		actor._advance_attack(delta)
		if actor.fire_cd <= 0.0:
			actor.fire_cd = randf_range(1.6, 2.4) * Difficulty.v("fire_delay")
			actor.burst_left = actor.sentry_burst
			actor.burst_cd = 0.0
