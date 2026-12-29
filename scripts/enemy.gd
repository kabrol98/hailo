extends "res://scripts/enemy/body.gd"
## "The Thorn" — biomechanical jungle invaders. Four wave types:
##  stalker  : Spitter on approach, then a melee leap, no shield
##  trooper  : shielded, fires plasma bursts, strafes, retreats to recharge
##  bulwark  : heavy, huge shield, lobs explosive mortar blobs, ground slam
##  lancer   : long-range charged beam with a visible targeting laser
## and two campaign-only ones (design doc "New enemy types"):
##  howler   : unarmed and fast; on spotting the player it runs to its hive's
##             nearest alarm spore and puts the hive on full alert
##  sentry   : a stationary Thorn growth that spits bolts across a 180 deg arc
##             in front of it, with a glowing weak point on its back; it never
##             walks (no navmesh), but is an enemy like any other (group
##             "enemy", squads, kill salvage)
## Campaign enemies can also be elites (make_elite(): one modifier, gold
## veins, a name tag, 3x score).

## The physics update lives here. Static helpers operate on this body so
## calls to presentation hooks still dispatch to the active Thorn model.

const Difficulty = preload("res://scripts/difficulty.gd")
const WeaponPickup = preload("res://scripts/weapon_pickup.gd")
const Weapons = preload("res://scripts/weapons.gd")
const ModelKit = preload("res://scripts/model_kit.gd")
const Contact = preload("res://scripts/contact/contact.gd")
const Movement = preload("res://scripts/enemy/movement.gd")
const Specialists = preload("res://scripts/enemy/specialists.gd")
const Elites = preload("res://scripts/enemy/elites.gd")
const Combat = preload("res://scripts/enemy/combat.gd")
const Awareness = preload("res://scripts/enemy/awareness.gd")
const Damage = preload("res://scripts/enemy/damage.gd")
const Visuals = preload("res://scripts/enemy/visuals.gd")


static var M_BOX: BoxMesh
static var M_SPH: SphereMesh
static var M_CAP: CapsuleMesh
static var M_CONE: CylinderMesh

## Day/night for sight range; the campaign director sets it.
static var night := false
## Areas an enemy outside can't get into (a raised holdout's barrier ring):
## [centre: Vector3, radius: float]. Goals inside one stop at its edge.
static var exclusions: Array = []
## The zone's arena, for arena.in_foliage() (null in wave mode).
static var cover: Node = null


static func _ensure_meshes() -> void:
	if M_BOX != null:
		return
	M_BOX = BoxMesh.new()
	M_SPH = SphereMesh.new()
	M_SPH.radius = 0.5
	M_SPH.height = 1.0
	M_SPH.radial_segments = 12
	M_SPH.rings = 6
	M_CAP = CapsuleMesh.new()
	M_CAP.radius = 0.5
	M_CAP.height = 2.0
	M_CAP.radial_segments = 12
	M_CAP.rings = 4
	M_CONE = CylinderMesh.new()
	M_CONE.top_radius = 0.0
	M_CONE.bottom_radius = 0.5
	M_CONE.height = 1.0
	M_CONE.radial_segments = 6


## The loading viewport draws this same surface before the first shielded
## enemy arrives. Each live enemy animates the alpha of its own material.
static func _shield_visual() -> MeshInstance3D:
	_ensure_meshes()
	var field := MeshInstance3D.new()
	field.mesh = M_SPH
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = Color(0.6, 0.4, 1.0, 0.0)
	field.material_override = mat
	field.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return field


func setup(t: String, w: int) -> void:
	type = t
	wave = w
	var shield_scale := 1.0 + maxf(0.0, w - 4) * 0.06
	dmg_mult = minf(1.0 + (w - 1) * 0.04, 1.6)
	match type:
		"stalker":
			max_health = 50.0
			max_shield = 0.0
			speed = 6.35
			accel = 32.0
			radius = 0.4
			height = 1.25
			head_y = 0.85
			score_value = 50
		"trooper":
			max_health = 70.0
			max_shield = 50.0 * shield_scale
			speed = 4.3
			radius = 0.45
			height = 1.85
			head_y = 1.45
			score_value = 100
			min_range = 9.0
			max_range = 26.0
		"bulwark":
			max_health = 260.0
			max_shield = 170.0 * shield_scale
			speed = 2.7
			accel = 12.0
			radius = 0.85
			height = 2.7
			head_y = 2.15
			score_value = 400
			min_range = 6.0
			max_range = 32.0
			shield_rate = 35.0
		"lancer":
			max_health = 55.0
			max_shield = 30.0 * shield_scale
			speed = 4.0
			radius = 0.4
			height = 2.0
			head_y = 1.65
			score_value = 250
			min_range = 22.0
			max_range = 48.0
		"howler":
			max_health = 60.0
			max_shield = 0.0
			speed = 8.0
			accel = 36.0
			radius = 0.4
			height = 1.6
			head_y = 1.35
			score_value = 150
			min_range = 14.0
			max_range = 30.0
		"sentry":
			max_health = 300.0
			max_shield = 0.0
			speed = 0.0
			accel = 0.0
			radius = 0.8
			height = 2.4
			head_y = 1.9
			score_value = 300
			# holding in range of anything it can see (stuck_watch: busy)
			min_range = 0.0
			max_range = 100.0
	max_health *= Difficulty.v("hp")
	max_shield *= Difficulty.v("hp")
	dmg_mult *= Difficulty.v("dmg")
	weapon_id = Weapons.standard(type)
	health = max_health
	shield = max_shield
	fire_cd = randf_range(0.45, 0.75) if type == "stalker" else randf_range(1.0, 2.5)


## Arms it with `id` in place of the standard gun, before it joins the tree. It
## then keeps the distance that gun wants (enemy/combat.gd).
func carry(id: String) -> void:
	if id == weapon_id:
		return
	weapon_id = id
	var keep: Vector2 = Combat.KEEP[type][id]
	min_range = keep.x
	max_range = keep.y


func is_alive() -> bool:
	return alive


func _ready() -> void:
	_ensure_meshes()
	add_to_group("enemy")
	add_to_group("damageable")
	collision_layer = 4
	collision_mask = 1 | 2 | ENEMY_ONLY_LAYER
	floor_max_angle = deg_to_rad(48)
	floor_snap_length = 0.4
	collider = CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = radius
	cap.height = height
	collider.shape = cap
	collider.position.y = height * 0.5
	add_child(collider)
	agent = NavigationAgent3D.new()
	agent.path_desired_distance = PATH_REACH
	agent.target_desired_distance = TARGET_REACH
	agent.radius = radius
	agent.height = height
	agent.path_max_distance = 4.0
	agent.path_search_max_polygons = 0   # no limit, as in long_path.gd
	agent.set_navigation_map(nav_map_for(get_world_3d(), radius, height))
	add_child(agent)
	_build_visual()
	_arm()
	if minion:
		visual.scale = Vector3.ONE * SPLIT_SCALE
	# Use the former spawn roar's pitch draw for the bulwark's voice. Its
	# first call now waits for combat and the spawner's final position.
	var voice_pitch := randf_range(0.94, 1.06) if type == "bulwark" else 1.0
	thorn_audio = ThornAudio.attach(self, type, voice_pitch)
	goal = global_position
	if aware:
		add_to_group("aware")
		known_pos = global_position
	if elite != "":
		Elites.apply_look(self)


# ---------------------------------------------------------------- visuals


func _build_visual() -> void:
	Visuals.build_visual(self)


func _build_beam() -> void:
	Visuals.build_beam(self)


func _build_shield() -> void:
	Visuals.build_shield(self)


## Gives the enemy its weapon model: in the robot's hand (or slung under its
## body) for asset-pack models, at the arm for the procedural ones.
func _arm() -> void:
	Visuals.arm(self)


## Plays a one-shot animation (shoot, melee, hit...) and holds it for `hold` seconds.
func _anim_action(key: String, hold := 0.35, speed := 1.0) -> void:
	if anim == null or not model.anims.has(key):
		return
	var n: String = model.anims[key]
	anim.play(n, 0.08, speed)
	anim.seek(0.0, true)
	_cur_anim = n
	anim_lock = hold


# ---------------------------------------------------------------- damage


## `shield_mult` / `health_mult` scale this hit's damage to shields and to
## health (Plasma Rounds); callers that don't pass them get the usual hit.
func take_damage(amount: float, kind: String, from: Vector3, hit_pos = null, shield_mult := 1.0, health_mult := 1.0) -> String:
	return Damage.take_damage(self, amount, kind, from, hit_pos, shield_mult, health_mult)


func _shield_break() -> void:
	Damage.shield_break(self)


func apply_knockback(v: Vector3) -> void:
	Damage.apply_knockback(self, v)


func _die(_from: Vector3) -> void:
	Damage.die(self, _from)


## Every Thorn drops its weapon, partly charged.
func _drop_weapon() -> void:
	_release_weapon()


func _release_weapon(appearance: Node3D = null) -> WeaponPickup:
	if weapon_id == "":
		return null
	var at := global_position + Vector3.UP * 1.0
	if gun != null and is_instance_valid(gun):
		if gun.is_inside_tree():
			at = gun.global_position
		gun.visible = false
	var p := WeaponPickup.new()
	p.state = Weapons.new_state(weapon_id, randf_range(0.35, 0.85))
	p.initial_model = appearance
	get_parent().add_child(p)
	p.global_position = at
	p.drop_velocity = Vector3(randf_range(-1.5, 1.5), 2.5, randf_range(-1.5, 1.5))
	return p


# ---------------------------------------------------------------- AI

func _physics_process(delta: float) -> void:
	if not alive:
		return
	if global_position.y < -20.0:
		_die(global_position)
		return
	if player == null or not is_instance_valid(player):
		return
	# campaign, 90-150 m from the player and calm: think at 2 Hz, repath every
	# 2 s, no sight checks or crowd separation (it still walks its route)
	var slow := think_slow and aware and awareness in ["dormant", "guard", "patrol", "return"]
	_timers(delta)
	if stun_t > 0.0:
		_stunned(delta)
		return
	var player_alive: bool = player.is_alive()
	var to_p := player.global_position - global_position
	to_p.y = 0.0
	var dist := to_p.length()
	los_t -= delta
	if los_t <= 0.0:
		los_t = 0.2
		los = _check_los() if not aware or (not slow and Awareness.could_see(self, dist, to_p)) else false
	if slow:
		_slow_acc += delta
		if _slow_acc >= 0.5:
			_aware(_slow_acc, dist, player_alive)
			_slow_acc = 0.0
	elif aware:
		_slow_acc = 0.0
		_aware(delta, dist, player_alive)
	if elite != "":
		Elites.tick(self, delta, dist)
	if type == "sentry":
		_sentry(delta, dist, to_p, player_alive)
		return
	if player_alive and awareness == "combat":
		Movement.think(self, delta, dist, to_p)
	elif not aware or not player_alive:
		goal = global_position
	# steering
	repath_t -= delta
	if repath_t <= 0.0:
		repath_t = 2.0 if slow else 0.3
		# A nearby target hidden by cover may be on the other side of a
		# tight turn. At 0.9 m the agent skips the foot of a tower ramp,
		# cutting back up it when the player is underneath. A 1.2 m
		# arrival radius can also end the chase across a narrow post.
		var hidden_close := awareness == "combat" and not los \
				and global_position.distance_squared_to(goal) < PROGRESS_GOAL * PROGRESS_GOAL
		agent.path_desired_distance = CORNER_REACH if hidden_close else PATH_REACH
		agent.target_desired_distance = CORNER_REACH if hidden_close else TARGET_REACH
		agent.target_position = goal
	var move_dir := Vector3.ZERO
	if ramp_dir != Vector3.ZERO:
		move_dir = ramp_dir
	elif not agent.is_navigation_finished():
		var nxt := agent.get_next_path_position()
		# NavigationAgent3D counts a waypoint reached within
		# path_desired_distance in 3D. A zone's coarse navmesh floats up to
		# ~1 m over hollows (a creek bed, the slope below the crash site), so
		# a waypoint straight overhead was never reached and the enemy
		# circled under it. Lower the path to the enemy's height (the
		# offset is subtracted from every path point): the test is then
		# horizontal. get_next_path_position() already applied the old one.
		# (Further down than up: one that fell onto a cliff's ledge has its
		# path start on the ground right under it.)
		agent.path_height_offset = clampf(nxt.y + agent.path_height_offset - global_position.y, -4.5, 2.0)
		move_dir = nxt - global_position
		move_dir.y = 0.0
		if move_dir.length_squared() > 0.0001:
			move_dir = move_dir.normalized()
	if not slow:
		move_dir += Movement.separation(self) * 0.8
	if move_dir.length() > 1.0:
		move_dir = move_dir.normalized()
	var spd := speed
	if awareness != "combat":
		spd *= float(CALM_SPEED[awareness])
	if state == "retreat":
		spd *= 1.25
	if spitter_recovery > 0.0:
		spd *= 0.35
	if type == "lancer" and charge_t > 0.0:
		spd *= 0.2
	if wind_t > 0.0:
		spd *= 0.15 if weapon_id == "gall_cannon" else 0.6
	if slam_t > 0.0:
		spd = 0.0   # planted while winding up the slam
	if leaping:
		leap_t -= delta
		if leap_t <= 0.0 and is_on_floor():
			leaping = false
	else:
		var tv := move_dir * spd
		velocity.x = move_toward(velocity.x, tv.x, accel * delta)
		velocity.z = move_toward(velocity.z, tv.z, accel * delta)
	velocity += knock
	knock = Vector3.ZERO
	velocity.y -= GRAVITY * delta
	move_and_slide()
	Movement.unstick(self, delta, move_dir)
	# facing
	if awareness != "combat":
		rotation.y = lerp_angle(rotation.y, Awareness.calm_yaw(self), minf(4.0 * delta, 1.0))
	else:
		var face := to_p if (los or dist < 12.0) and player_alive else Vector3(velocity.x, 0, velocity.z)
		if face.length_squared() > 0.01:
			var yaw := atan2(-face.x, -face.z)
			rotation.y = lerp_angle(rotation.y, yaw, 8.0 * delta)
	if player_alive and awareness == "combat":
		_combat(delta, dist)
	_animate(delta)


## Shatter Core: stunned for `t` s (an opt-in campaign effect).
func stun(t: float) -> void:
	if not alive or t <= 0.0:
		return
	stun_t = maxf(stun_t, t)
	charge_t = 0.0
	wind_t = 0.0
	slam_t = 0.0
	burst_left = 0
	leaping = false
	if beam_root:
		beam_root.visible = false
	flash_t = 0.15
	Effects.burst(self, global_position + Vector3.UP * height * 0.8, Vector3.UP, Color(0.6, 0.85, 1.0), 14, 4.0, 0.5, 0.05, 2.0, 180.0)


func _stunned(delta: float) -> void:
	stun_t -= delta
	if type == "sentry":
		return   # rooted: it just holds its fire
	velocity.x = move_toward(velocity.x, 0.0, accel * 2.0 * delta)
	velocity.z = move_toward(velocity.z, 0.0, accel * 2.0 * delta)
	velocity += knock
	knock = Vector3.ZERO
	velocity.y -= GRAVITY * delta
	move_and_slide()
	_last_pos = global_position
	stuck_t = 0.0
	_prog_t = 0.0
	_prog_pos = global_position
	_animate(delta)


## Heads for the point COMMIT_AHEAD metres further along the current path and
## holds that target for COMMIT_TIME seconds, so a flip-flopping route can't
## turn the enemy around again. Without a path, the random stall hop instead.
func _commit_ahead() -> void:
	Movement.commit_ahead(self)


func _timers(delta: float) -> void:
	state_t -= delta
	strafe_t -= delta
	melee_cd -= delta
	leap_cd -= delta
	spitter_recovery = maxf(0.0, spitter_recovery - delta)
	vocal_cd -= delta
	shield_delay -= delta
	if shield_delay <= 0.0 and shield < max_shield:
		# a warden nearby (campaign elites) and blight (director.gd) speed it up
		shield = minf(max_shield, shield + shield_rate * shield_boost * (WARDEN_BOOST if warded_t > 0.0 else 1.0) * delta)
	if warded_t > 0.0:
		warded_t -= delta
	if flash_t > 0.0:
		flash_t -= delta
	skin_mat.set_shader_parameter("flash", 1.0 if flash_t > 0.0 else 0.0)
	if not model.is_empty():
		if model.overlay != skin_mat:
			(model.overlay as ShaderMaterial).set_shader_parameter("flash", 1.0 if flash_t > 0.0 else 0.0)
		anim_lock = maxf(anim_lock - delta, 0.0)
	if shell_mat:
		shell_t = maxf(shell_t - delta, 0.0)
		shell_mat.albedo_color.a = clampf(shell_t * 2.0, 0.0, 0.7)


func _check_los() -> bool:
	var from := global_position + Vector3.UP * head_y
	var to: Vector3 = player.global_position + Vector3.UP * 1.3
	var q := PhysicsRayQueryParameters3D.create(from, to, 1)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


## The navigation map baked for the smallest agent that fits an enemy of this
## size (arena._bake_nav()): the world's default map for most enemies, a
## bulwark-sized one for the bulwark. Falls back to the largest map there is,
## and to the default map in a world without an arena.
static func nav_map_for(world: World3D, r: float, h: float) -> RID:
	var maps: Array = world.get_meta(&"nav_maps", [])
	for m in maps:
		var nm: NavigationMesh = m.mesh
		if nm.agent_radius >= r - 0.001 and nm.agent_height >= h - 0.001:
			return m.map
	return maps[maps.size() - 1].map if not maps.is_empty() else world.navigation_map


# ---------------------------------------------------------------- awareness


## How far it can see the player right now: 35 m (lancers 60), 60% of that
## at night unless the player's flashlight is on (then 140%).
func sight_range() -> float:
	return Awareness.sight_range(self)


## Detection gained per second while it sees the player: full in 0.4 s up
## close, 2.5 s at the edge of sight, half as fast against a crouching player,
## half again for one standing in undergrowth, half again faster when it is
## already looking for them.
func detect_rate(dist: float) -> float:
	return Awareness.detect_rate(self, dist)


func _aware(delta: float, dist: float, player_alive: bool) -> void:
	Awareness.aware(self, delta, dist, player_alive)


func _set_awareness(s: String) -> void:
	Awareness.set_awareness(self, s)


## Straight into combat, aimed at `pos` (a sighting, the shooter, a noise up
## close); the squad follows.
func alert(pos: Vector3) -> void:
	Awareness.alert(self, pos)


## A squad mate went into combat: follow after a short delay.
func alert_later(pos: Vector3, delay := SQUAD_ALERT_DELAY) -> void:
	Awareness.alert_later(self, pos, delay)


## Go and look at `pos` (a glimpse or a distant noise).
func investigate(pos: Vector3) -> void:
	Awareness.investigate(self, pos)


## A noise at `pos` audible to `radius` m (the campaign calls this on the
## "aware" group: player_combat.gd for shots, effects.gd for explosions).
## Inside a third of the radius it means combat; otherwise investigate.
func hear(pos: Vector3, radius: float) -> void:
	Awareness.hear(self, pos, radius)


## Its scan phase; one with no squad takes it from its type and post (to
## 10 cm), so the same reinforcement at the same spot looks round the same way.
func _scan() -> float:
	return Awareness.scan(self)


## The HUD projects cues only for visible enemies. A cloak suppresses
## both the awareness cue and the focused elite identification.
func hud_cue() -> String:
	return Awareness.hud_cue(self)


## The existing cooldown only advances when a shot is possible. Tie the
## warning to that same clock without changing the timing of the attack.
func _advance_attack(delta: float) -> void:
	Combat.advance_attack(self, delta)


func _combat(delta: float, dist: float) -> void:
	Combat.attack(self, delta, dist)


func _muzzle() -> Vector3:
	return Combat.muzzle(self)


func _shoot_bolt(col := Color(1.0, 0.2, 0.75), damage := 6.5, spd := 36.0) -> void:
	Combat.shoot_bolt(self, col, damage, spd)


func _lob_mortar() -> void:
	Combat.lob_mortar(self)


func _update_beam(locked: bool) -> void:
	Combat.update_beam(self, locked)


func _animate(delta: float) -> void:
	if not model.is_empty():
		_animate_kit(delta)
		return
	var hv := Vector2(velocity.x, velocity.z).length()
	var ratio := clampf(hv / maxf(speed, 0.1), 0.0, 1.5)
	walk_t += delta * (4.0 + hv * 1.6)
	for i in legs.size():
		var phase := PI if i % 2 == 1 else 0.0
		if type == "stalker" and i >= 2:
			phase += PI * 0.5
		(legs[i] as Node3D).rotation.x = sin(walk_t + phase) * 0.6 * ratio
	for i in arms.size():
		(arms[i] as Node3D).rotation.x = -sin(walk_t + (PI if i % 2 == 0 else 0.0)) * 0.3 * ratio
	visual.position.y = absf(sin(walk_t)) * 0.05 * ratio
	if _sac != null:
		# the howler's throat sac swells as it runs for a spore
		_sac.scale = Vector3.ONE * (0.3 + (0.08 + 0.06 * sin(walk_t * 3.0) if _alarm_run else 0.02 * sin(walk_t)))
	if leaping:
		visual.rotation.x = 0.3
	else:
		visual.rotation.x = lerpf(visual.rotation.x, 0.0, 6.0 * delta)


func _animate_kit(delta: float) -> void:
	var hv := Vector2(velocity.x, velocity.z).length()
	if _hover > 0.0:
		walk_t += delta
		model.root.position.y = _hover + sin(walk_t * 2.2) * 0.12
		model.root.rotation.z = -velocity.dot(global_transform.basis.x) * 0.04
	if leaping:
		visual.rotation.x = 0.25
	else:
		visual.rotation.x = lerpf(visual.rotation.x, 0.0, 6.0 * delta)
	if anim_lock > 0.0:
		return
	var run_speed: float = model.run_speed
	if hv < 0.4:
		_anim_loop("idle")
	elif hv < run_speed:
		_anim_loop("walk", clampf(hv / 2.4, 0.6, 1.8))
	else:
		_anim_loop("run", clampf(hv / 6.0, 0.7, 1.6))


# ---------------------------------------------------------------- elites


## The modifiers a type can carry (none for howlers and sentries).
static func elite_mods_for(t: String) -> Array:
	var out: Array = []
	for m in ELITE_MODS:
		if (ELITE_MODS[m] as Array).has(t):
			out.append(m)
	return out


## Makes this enemy an elite with modifier `mod` (a key of ELITE_MODS): gold
## veins, a name tag ("Regenerating Trooper"), 3x score; the campaign director
## pays 3x salvage for it and it always drops a pickup. Call it before or
## after the enemy joins the tree. Unknown modifiers are ignored.
func make_elite(mod: String) -> void:
	Elites.make_elite(self, mod)


## "Regenerating Trooper"
func elite_name() -> String:
	return Elites.elite_name(self)


## Allies a warden is tethered to right now.
func warded() -> Array:
	return Elites.warded(self)


## Cloaked: fades out past CLOAK_NEAR m; a shimmer that grows as it moves
## (and a flicker when hit) gives it away.
func _cloak_update(delta: float, dist: float) -> void:
	Elites.cloak_update(self, delta, dist)


## How see-through a cloaked elite is right now (0 = solid).
func cloak_alpha() -> float:
	return Elites.cloak_alpha(self)


## A splitter's offspring: a small, quick stalker with a third of the health
## and nothing to drop. Call before adding it to the tree.
func shrink() -> void:
	Elites.shrink(self)


func _split() -> void:
	Elites.split(self)


func _howl(sp: Node3D) -> void:
	Specialists.howl(self, sp)


## The sentry's whole update: rooted where it grew, facing its post's way, its
## head turning within the arc, spitting bolts in bursts at a player inside
## the arc, in sight and in range. Behind it, it can't shoot.
func _sentry(delta: float, dist: float, to_p: Vector3, player_alive: bool) -> void:
	Specialists.sentry(self, delta, dist, to_p, player_alive)


## `p` is in front of it, within SENTRY_ARC of its facing.
func in_arc(p: Vector3) -> bool:
	return Specialists.in_arc(self, p)
