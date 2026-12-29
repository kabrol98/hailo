extends RefCounted
## Campaign perception, squad alerts, investigation and patrols.

const Enemy = preload("res://scripts/enemy/body.gd")


## How far it can see the player right now: 35 m (lancers 60), 60% of that
## at night unless the player's flashlight is on (then 140%).
static func sight_range(actor: Enemy) -> float:
	var r := Enemy.SIGHT_LANCER if actor.type == "lancer" else Enemy.SIGHT
	if actor.night:
		var lit: bool = actor.player.get("flashlight") != null and actor.player.flashlight.visible
		r *= 1.4 if lit else 0.6
	if actor.awareness == "dormant":
		r *= 0.35
	return minf(r * actor.sight_mult, actor.watch_radius)


## Whether the player is inside its sight range and view cone (the ray test
## comes after). In combat it tracks the player all round to twice its sight
## range; investigating or searching it looks wider.
static func could_see(actor: Enemy, dist: float, to_p: Vector3) -> bool:
	if actor.awareness == "combat":
		return dist <= actor.sight_range() * 2.0
	if dist > actor.sight_range():
		return false
	if dist < 3.0:
		return true
	var fwd := -actor.global_transform.basis.z
	var cone := Enemy.SIGHT_CONE if actor.awareness in ["dormant", "guard", "patrol", "return"] else 0.0
	if actor.type == "sentry":
		cone = 0.0   # its whole front half, never behind it
	return Vector3(fwd.x, 0, fwd.z).normalized().dot(to_p / dist) >= cone


## Detection gained per second while it sees the player: full in 0.4 s up
## close, 2.5 s at the edge of sight, half as fast against a crouching player,
## half again for one standing in undergrowth, half again faster when it is
## already looking for them.
static func detect_rate(actor: Enemy, dist: float) -> float:
	var rate := 1.0 / lerpf(0.4, 2.5, clampf(dist / actor.sight_range(), 0.0, 1.0))
	if actor.player.get("crouching"):
		rate *= 0.5
	if is_instance_valid(actor.cover) and actor.cover.in_foliage(actor.player.global_position):
		rate *= 0.5
	if actor.awareness in ["investigate", "search"]:
		rate *= 1.5
	return rate


## Stalkers can keep continuous sight of a fleeing player. Once outside
## their patrol area, ignore distant sightings, noises and relayed alerts
## until the player comes back. Scripted pursuits set their own long leash.
static func outside_patrol(actor: Enemy, target: Vector3) -> bool:
	return actor.type == "stalker" and actor.leash_home.is_finite() and Enemy._flat(target, actor.leash_home) > actor.leash + Enemy.LEASH_SLACK


## The slack lets a Stalker keep pursuing a player just over the boundary.
## Once the player leaves that range, a blast in the slack must not keep
## turning it back out as it crosses the leash on its way home. It can
## still defend the patrol itself and respond when the player comes back.
static func ignore_alert(actor: Enemy, pos: Vector3) -> bool:
	if actor.type != "stalker" or not actor.leash_home.is_finite():
		return false
	var disengaged := is_instance_valid(actor.player) and outside_patrol(actor, actor.player.global_position)
	return Enemy._flat(pos, actor.leash_home) > (actor.leash if disengaged else actor.leash + Enemy.LEASH_SLACK)


static func aware(actor: Enemy, delta: float, dist: float, player_alive: bool) -> void:
	# Enemies promoted to campaign awareness after spawning can lack a
	# squad. Anchor them where they joined the encounter, never at (0,0,0).
	if not actor.leash_home.is_finite():
		actor.leash_home = actor.global_position
		actor.post = actor.global_position
	actor.aware_t += delta
	if actor.alert_in >= 0.0:
		actor.alert_in -= delta
		if actor.alert_in < 0.0:
			actor.alert(actor.alert_pos)
	if player_alive and outside_patrol(actor, actor.player.global_position):
		if actor.awareness == "combat" and Enemy._flat(actor.global_position, actor.leash_home) >= actor.leash:
			actor._set_awareness("return")
			actor.goal = actor.post
		if actor.awareness != "combat":
			actor.los = false
	if actor.awareness == "combat":
		if actor.los and player_alive:
			actor.known_pos = actor.player.global_position
			actor.unseen_t = 0.0
		else:
			actor.unseen_t += delta
		var far := actor.global_position.distance_to(actor.leash_home) > actor.leash + Enemy.LEASH_SLACK
		if not player_alive:
			actor._set_awareness("return")
		elif far and actor.unseen_t > 2.0:
			actor._set_awareness("return")
		elif actor.unseen_t > Enemy.UNSEEN_SEARCH and not actor._alarm_run:   # a howler on its way to a spore keeps running
			actor._set_awareness("search")
		return
	if actor.los and player_alive:
		actor.detect = minf(actor.detect + actor.detect_rate(dist) * delta, 1.0)
		if actor.detect >= 1.0:
			actor.alert(actor.player.global_position)
			return
		if actor.detect >= 0.5 and actor.awareness in ["dormant", "guard", "patrol", "return"]:
			actor.investigate(actor.player.global_position)
	else:
		actor.detect = maxf(actor.detect - 0.15 * delta, 0.0)
	match actor.awareness:
		"dormant", "guard":
			actor.goal = actor.post
		"patrol":
			var p: Vector3 = actor.route[actor.route_i]
			actor.goal = p
			if Enemy._flat(actor.global_position, p) < 1.6:
				actor._pause_t += delta
				if actor._pause_t > 2.0:
					actor._pause_t = 0.0
					actor.route_i = (actor.route_i + 1) % actor.route.size()
		"investigate":
			actor.goal = reachable(actor, actor.known_pos)
			if actor.aware_t > Enemy.INVESTIGATE_TIME:
				actor._set_awareness("return")
		"search":
			actor._sweep_t -= delta
			if actor._sweep_t <= 0.0:
				actor._sweep_t = randf_range(2.0, 3.5)
				var a := randf() * TAU
				actor.goal = reachable(actor, actor._nav_point(actor.known_pos + Vector3(cos(a), 0, sin(a)) * randf_range(3.0, 9.0)))
			if actor.aware_t > Enemy.SEARCH_TIME:
				actor._set_awareness("return")
		"return":
			actor.goal = actor.post
			if Enemy._flat(actor.global_position, actor.post) < 1.6:
				actor._set_awareness("patrol" if not actor.route.is_empty() else "guard")


static func set_awareness(actor: Enemy, s: String) -> void:
	if s == actor.awareness:
		return
	actor.awareness = s
	actor.aware_t = 0.0
	actor._pause_t = 0.0
	actor._sweep_t = 0.0
	actor.repath_t = 0.0
	if s in ["guard", "patrol", "return"]:
		actor.detect = minf(actor.detect, 0.45)
	if s == "combat":
		actor.unseen_t = 0.0
		actor.state = "fight"
	else:
		actor._alarm_run = false
		# drop whatever attack was under way
		actor.burst_left = 0
		actor.charge_t = 0.0
		actor.wind_t = 0.0
		actor.slam_t = 0.0
		if actor.beam_root:
			actor.beam_root.visible = false


## Straight into combat, aimed at `pos` (a sighting, the shooter, a noise up
## close); the squad follows.
static func alert(actor: Enemy, pos: Vector3) -> void:
	if not actor.aware or not actor.alive or ignore_alert(actor, pos):
		return
	actor.known_pos = pos
	actor.unseen_t = 0.0
	actor.detect = 1.0
	actor.alert_in = -1.0
	if actor.awareness != "combat":
		actor._set_awareness("combat")
		if actor.squad != null:
			actor.squad.member_alerted(actor, pos)


## A squad mate went into combat: follow after a short delay.
static func alert_later(actor: Enemy, pos: Vector3, delay := Enemy.SQUAD_ALERT_DELAY) -> void:
	if not actor.aware or not actor.alive or actor.awareness == "combat" or actor.alert_in >= 0.0:
		return
	actor.alert_pos = pos
	actor.alert_in = delay


## Go and look at `pos` (a glimpse or a distant noise).
static func investigate(actor: Enemy, pos: Vector3) -> void:
	if not actor.aware or not actor.alive or actor.awareness == "combat" or ignore_alert(actor, pos):
		return
	actor.known_pos = pos
	actor.detect = maxf(actor.detect, 0.5)
	if actor.awareness != "investigate":
		actor._set_awareness("investigate")
	else:
		actor.aware_t = 0.0   # a fresh lead restarts the clock


## A noise at `pos` audible to `radius` m (the campaign calls this on the
## "aware" group: player_combat.gd for shots, effects.gd for explosions).
## Inside a third of the radius it means combat; otherwise investigate.
static func hear(actor: Enemy, pos: Vector3, radius: float) -> void:
	if not actor.alive or not actor.aware:
		return
	var d := actor.global_position.distance_to(pos)
	radius = minf(radius, actor.watch_radius)
	if actor.awareness == "dormant":
		radius *= 0.5
	if d > radius:
		return
	if actor.awareness == "combat":
		if not actor.los and not ignore_alert(actor, pos):
			actor.known_pos = pos
			actor.unseen_t = 0.0
		return
	if d < radius / 3.0:
		actor.alert(pos)
	else:
		actor.investigate(pos)


## Its scan phase; one with no squad takes it from its type and post (to
## 10 cm), so the same reinforcement at the same spot looks round the same way.
static func scan(actor: Enemy) -> float:
	if actor.scan_phase < 0.0:
		actor.scan_phase = Enemy.scan_phase_for("%s@%d,%d" % [actor.type, roundi(actor.post.x * 10.0), roundi(actor.post.z * 10.0)])
	return actor.scan_phase


## Where to face when not fighting: along its walk, else around its guard
## arc, else sweeping toward whatever it is looking into.
static func calm_yaw(actor: Enemy) -> float:
	var v := Vector2(actor.velocity.x, actor.velocity.z)
	if v.length() > 0.6:
		return atan2(-v.x, -v.y)
	match actor.awareness:
		"investigate", "search":
			var d := actor.known_pos - actor.global_position
			return atan2(-d.x, -d.z) + sin(actor.aware_t * 0.9) * 1.1
		"guard", "dormant":
			return actor.post_yaw + sin(actor.aware_t * 0.45 + actor._scan()) * 0.8
	return actor.rotation.y


## `p`, or the nearest point outside any raised barrier ring the enemy is not
## already inside.
static func reachable(actor: Enemy, p: Vector3) -> Vector3:
	for ex in actor.exclusions:
		var c: Vector3 = ex[0]
		var r: float = ex[1]
		if Enemy._flat(p, c) < r + 2.0 and Enemy._flat(actor.global_position, c) > r:
			if Enemy._flat(actor.global_position, c) < r + 6.0:
				# already at the barrier: wait here (a shared point on the
				# ring had two of them shoving each other for it)
				return actor.global_position
			var d := Vector3(p.x - c.x, 0, p.z - c.z)
			if d.length() < 0.1:
				d = Vector3(actor.global_position.x - c.x, 0, actor.global_position.z - c.z)
			p = c + d.normalized() * (r + 3.0)
	return p


## The HUD projects cues only for visible enemies. A cloak suppresses
## both the awareness cue and the focused elite identification.
static func hud_cue(actor: Enemy) -> String:
	if not actor.alive or actor._cloak >= 0.5:
		return ""
	if actor.aware:
		if actor.awareness == "combat":
			return "combat"
		if actor.awareness in ["investigate", "search"]:
			return "search"
		if actor.detect > 0.04:
			return "detect"
	return "elite" if actor.elite != "" else ""
