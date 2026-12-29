extends CharacterBody3D
## The Brood Mother, the jungle's apex (design doc "Apex hunts"): a slow,
## armoured quadruped with four egg sacs.
##
## - Weak points: on Easy and Normal each intact sac absorbs 20% of
##   body damage. Hard and Nightmare retain their full plate gate. Sacs are
##   bright, pulsing and take full damage; with all four burst the plates crack
##   open, glowing, and the body takes full damage.
## - Brood: while any sac lives, every BIRTH_EVERY s a sac births a stalker
##   pair (at most BROOD_MAX alive). `spawned` hands each to apex.gd, which
##   gives it to the director so the enemy budget counts it.
## - Phases by body health: at 50% she charges (wind-up, a straight run at
##   CHARGE_SPEED, a stagger after); at 25% she also spits acid globs that
##   leave damage-over-time pools.
## - Up close she stomps (wind-up, then a hit in front of her).
##
## Bosses don't use the navmesh: she walks straight at the player on her
## arena's open, flat floor and never leaves `arena_r` of `home`.
## apex.gd builds her, calls engage() when the fight starts and reset_fight()
## when it resets (the player died or walked out), and listens for `died`.

signal died(boss: Node)
## A brood stalker hatched (apex.gd passes it to campaign.enemy_spawned()).
signal spawned(e: Node)
## Shot before the fight started: apex.gd starts it.
signal provoked
## Health crossed a phase marker: 1 = charges (50%), 2 = acid (25%).
signal phase_changed(phase: int)

const EnemyScript = preload("res://scripts/enemy.gd")
const EnemyFactory = preload("res://scripts/enemy_factory.gd")
const Effects = preload("res://scripts/effects.gd")
const Sfx = preload("res://scripts/sfx.gd")
const Shaders = preload("res://scripts/shaders.gd")
const Difficulty = preload("res://scripts/difficulty.gd")

const BOSS_NAME := "THE BROOD MOTHER"
const BASE_HP := 2000.0
const SAC_HP := 250.0
## Hard and Nightmare keep the original encounter budget. The introductory
## fight leaves room for misses and brood even with just the starting gear.
const INTRO_HP := 1600.0
const INTRO_SAC_HP := 150.0
const ARMOUR := 0.1
const BIRTH_EVERY := 8.0
const BROOD_MAX := 6
## Health fractions where the phases start (the boss bar draws markers).
const PHASES := [0.5, 0.25]
const WALK_SPEED := 2.3
const TURN_RATE := 0.85
## She stops closing in at this range (and stomps inside STOMP_RANGE).
const HOLD_RANGE := 7.0
const STOMP_RANGE := 6.5
const STOMP_REACH := 7.5
const STOMP_WINDUP := 0.75
const STOMP_DAMAGE := 30.0
const CHARGE_EVERY := 7.0
const CHARGE_WINDUP := 1.1
const CHARGE_SPEED := 15.0
const CHARGE_TIME := 1.8
const CHARGE_DAMAGE := 35.0
const CHARGE_STAGGER := 1.5
const SPIT_EVERY := 4.5
const POOL_RADIUS := 3.2
const POOL_TIME := 7.0
const POOL_DPS := 14.0
const POOLS_MAX := 4
## Sacs: [local centre, radius] (-z is her front).
const SAC_SPOTS := [[Vector3(-1.85, 2.35, -0.9), 0.62], [Vector3(1.85, 2.35, -0.9), 0.62],
	[Vector3(-2.15, 2.85, 2.4), 0.72], [Vector3(2.15, 2.85, 2.4), 0.72]]

const ApexSkin = preload("res://scripts/thorn/apex_skin.gd")
const Feedback = preload("res://scripts/campaign/bosses/feedback.gd")
var feedback := Feedback.new()
var boss_name := BOSS_NAME
var player: Node3D
## Her arena: she stays within arena_r of home and stands on arena.height_at().
var arena: Node
var home := Vector3.ZERO
var home_yaw := 0.0
var arena_r := 22.0
## The crate she keeps by her. She steps round it.
var guarded: Node3D
## Half her width and half her length, legs and the crate's corner included.
const BERTH := Vector2(3.5, 5.6)
var tier := 1
var max_health := BASE_HP
var health := BASE_HP
var dmg_mult := 1.0
var alive := true
## Height of her middle, for the bot's aim (it treats her like a hive growth
## once she's exposed).
var size := 2.6
var fighting := false
var phase := 0
## walk / stomp / charge_windup / charge / stagger / spit
var mode := "walk"
var mode_t := 0.0
var sacs: Array = []
var brood: Array = []
var pools: Array = []
## Stalkers born this fight (tests).
var births := 0
var charges := 0
var spits := 0

var _art: ApexSkin
var _visual: Node3D
var _body_pivot: Node3D
var _legs: Array = []   # [hip, knee, side, phase offset]
var _plates: Array = []
var _skin: ShaderMaterial
var _plate_mat: ShaderMaterial
var _eye_mat: StandardMaterial3D
var _light: OmniLight3D
var _birth_t := 3.0
var _charge_cd := 3.0
var _spit_cd := 2.0
var _stomp_cd := 0.0
var _charge_dir := Vector3.FORWARD
var _charge_hit := false
var _walk_t := 0.0
var _flash := 0.0
var _spark_cd := 0.0
var _t := 0.0
var _exposed := false
var _intro := false
var break_time := 0.0


func _ready() -> void:
	add_to_group("damageable")
	add_to_group("boss")
	collision_layer = 4
	collision_mask = 0
	_intro = Difficulty.level in ["easy", "normal"]
	max_health = (INTRO_HP if _intro else BASE_HP) * (1.0 + 0.5 * (tier - 1)) * Difficulty.v("hp")
	health = max_health
	dmg_mult = Difficulty.v("dmg") * (1.0 + 0.15 * (tier - 1))
	# A single abdomen-width box used to intercept rays aimed at the
	# bright sacs well before they reached the visible thorax.
	_body_shape(Vector3(0, 2.45, -3.05), Vector3(1.45, 1.35, 1.8))
	_body_shape(Vector3(0, 2.50, -0.8), Vector3(2.55, 2.3, 3.4))
	_body_shape(Vector3(0, 2.70, 2.7), Vector3(3.25, 2.85, 4.4))
	_build_visual()
	_grow_sacs()


func _body_shape(at: Vector3, dimensions: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = dimensions
	cs.shape = box
	cs.position = at
	add_child(cs)


func is_alive() -> bool:
	return alive


func sacs_left() -> int:
	return sacs.filter(func(s): return is_instance_valid(s) and s.alive).size()


func armoured() -> bool:
	return sacs_left() > 0


func body_multiplier() -> float:
	if _intro:
		return 1.0 - 0.2 * sacs_left()
	return ARMOUR if armoured() else 1.0


func hud_parts() -> Array:
	return sacs


func health_frac() -> float:
	return clampf(health / max_health, 0.0, 1.0)


## What the boss bar says under her name.
# ---------------------------------------------------------------- body

func _part(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3, scl: Vector3, rot := Vector3.ZERO, shadow := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.scale = scl
	mi.rotation = rot
	if not shadow:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _pivot(parent: Node3D, pos: Vector3) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	parent.add_child(n)
	return n


## A scaled-up Thorn quadruped: thorax and a swollen abdomen under overlapping
## chitin plates, a low head with mandibles and six eyes, four long jointed
## legs and a spined ridge. ~60 meshes, one light.
func _build_visual() -> void:
	EnemyScript._ensure_meshes()
	var glow := Color(1.0, 0.3, 0.6)
	_skin = Shaders.enemy_skin(Color(0.3, 0.15, 0.2), glow, 1.0)
	_skin.set_shader_parameter("pulse_speed", 1.3)
	_plate_mat = Shaders.enemy_skin(Color(0.11, 0.1, 0.09), Color(1.0, 0.45, 0.2), 0.12)
	_eye_mat = StandardMaterial3D.new()
	_eye_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_eye_mat.albedo_color = Color(1.0, 0.75, 0.2) * 3.0
	_visual = Node3D.new()
	add_child(_visual)
	_body_pivot = _pivot(_visual, Vector3(0, 2.2, 0))
	_art = ApexSkin.mount(_visual, "brood_mother")
	if not _art:
		_build_procedural()
	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.5, 0.4)
	_light.light_energy = 1.2
	_light.omni_range = 9.0
	_light.position = Vector3(0, 1.4, -1.0)
	_light.distance_fade_enabled = true
	_light.distance_fade_begin = 80.0
	_light.distance_fade_length = 20.0
	_visual.add_child(_light)


func _build_procedural() -> void:
	var sph: Mesh = EnemyScript.M_SPH
	var cap: Mesh = EnemyScript.M_CAP
	var cone: Mesh = EnemyScript.M_CONE
	var glow := Color(1.0, 0.3, 0.6)
	var dark := Shaders.enemy_skin(Color(0.07, 0.05, 0.06), glow, 0.35)
	var b := _body_pivot
	# thorax, abdomen, head (positions relative to the 2.2 m pivot)
	_part(b, sph, _skin, Vector3(0, 0.3, -0.8), Vector3(2.9, 2.2, 3.4))
	_part(b, sph, _skin, Vector3(0, 0.5, 2.7), Vector3(3.6, 2.9, 4.8), Vector3(-0.12, 0, 0))
	var head := _part(b, sph, _skin, Vector3(0, 0.25, -3.0), Vector3(1.5, 1.2, 1.7), Vector3(0.2, 0, 0))
	head.name = "Head"
	# six eyes, two rows
	for row in 2:
		for s in [-1.0, 1.0]:
			_part(b, sph, _eye_mat, Vector3(s * (0.3 + 0.15 * row), 0.55 - row * 0.22, -3.72 + row * 0.08), Vector3.ONE * (0.17 - row * 0.04), Vector3.ZERO, false)
	_part(b, sph, _eye_mat, Vector3(0, 0.72, -3.6), Vector3.ONE * 0.12, Vector3.ZERO, false)
	# mandibles and a crest
	for s in [-1.0, 1.0]:
		_part(b, cone, dark, Vector3(s * 0.42, -0.3, -3.85), Vector3(0.22, 1.1, 0.22), Vector3(PI * 0.62, 0, s * 0.25))
		_part(b, cone, dark, Vector3(s * 0.55, 0.85, -2.7), Vector3(0.2, 0.9, 0.2), Vector3(-0.7, 0, s * 0.5))
	# chitin plates down her back (armour: dull until the sacs burst)
	var plate_z := [-1.9, -0.7, 0.6, 1.9, 3.2, 4.3]
	for i in plate_z.size():
		var z: float = plate_z[i]
		var top := 1.35 if z < 0.0 else 1.78 - (z - 0.6) * 0.12
		var w := 2.55 if z < 0.0 else 3.35 - absf(z - 2.3) * 0.25
		_plates.append(_part(b, sph, _plate_mat, Vector3(0, top, z), Vector3(w, 0.55, 1.55), Vector3(0.18, 0, 0)))
		_part(b, cone, dark, Vector3(0, top + 0.35, z + 0.2), Vector3(0.22, 0.9, 0.22), Vector3(-0.45, 0, 0))
	for s in [-1.0, 1.0]:
		_plates.append(_part(b, sph, _plate_mat, Vector3(s * 1.18, 0.45, -0.9), Vector3(0.75, 1.5, 2.5), Vector3(0, 0, s * 0.25)))
		# glowing seams along her flanks
		_part(b, EnemyScript.M_BOX, _eye_mat, Vector3(s * 1.55, 0.2, 2.6), Vector3(0.05, 0.08, 3.2), Vector3(0, s * 0.05, 0), false)
	# ovipositor
	_part(b, cone, dark, Vector3(0, -0.2, 5.0), Vector3(0.5, 1.6, 0.5), Vector3(-PI * 0.62, 0, 0))
	# legs: hip -> upper segment up and out -> knee -> lower segment down
	var hips := [Vector3(-1.3, 2.2, -1.6), Vector3(1.3, 2.2, -1.6), Vector3(-1.4, 2.2, 1.4), Vector3(1.4, 2.2, 1.4)]
	var phases := [0.0, PI, PI, 0.0]
	for i in 4:
		var hp: Vector3 = hips[i]
		var s := signf(hp.x)
		var hip := _pivot(_visual, hp)
		hip.rotation.z = -s * 0.75
		_part(hip, cap, dark, Vector3(0, 0.9, 0), Vector3(0.7, 0.9, 0.7))
		var knee := _pivot(hip, Vector3(0, 1.8, 0))
		knee.rotation.z = s * 1.0
		_part(knee, sph, _skin, Vector3.ZERO, Vector3.ONE * 0.78)
		_part(knee, cap, dark, Vector3(0, -1.8, 0), Vector3(0.5, 1.8, 0.5))
		_part(knee, cone, dark, Vector3(0, -3.75, 0), Vector3(0.45, 0.6, 0.45), Vector3(PI, 0, 0))
		_part(knee, cone, dark, Vector3(0, 0.45, 0.1), Vector3(0.18, 0.7, 0.18), Vector3(0.3, 0, 0))
		_legs.append([hip, knee, s, phases[i]])
	for p in _plates:
		p.set_meta(&"base_scale", (p as Node3D).scale)


func _grow_sacs() -> void:
	for s in sacs:
		if is_instance_valid(s):
			s.queue_free()
	sacs.clear()
	var hp := (INTRO_SAC_HP if _intro else SAC_HP) * (1.0 + 0.5 * (tier - 1)) * Difficulty.v("hp")
	for i in SAC_SPOTS.size():
		var sac := Sac.new()
		sac.size = SAC_SPOTS[i][1]
		sac.max_health = hp
		sac.socket = "Sac%d" % i
		sac.name = sac.socket
		sac.destroyed.connect(_on_sac_destroyed)
		sac.art = _art
		_visual.add_child(sac)
		var c: Vector3 = SAC_SPOTS[i][0]
		sac.position = c - Vector3.UP * sac.size
		sacs.append(sac)
	_set_exposed(false)


## Plates dull and the body armoured, or cracked open and glowing.
func _set_exposed(on: bool) -> void:
	_exposed = on
	_plate_mat.set_shader_parameter("glow_amount", 2.2 if on else 0.12)
	_plate_mat.set_shader_parameter("albedo", Color(0.22, 0.08, 0.06) if on else Color(0.11, 0.1, 0.09))
	_skin.set_shader_parameter("glow_amount", 1.8 if on else 1.0)
	for p in _plates:
		# cracked plates sit lower and split open
		var base: Vector3 = p.get_meta(&"base_scale")
		(p as Node3D).scale = Vector3(base.x * (1.08 if on else 1.0), base.y * (0.7 if on else 1.0), base.z)
	if on:
		add_to_group("hive_part")   # the bot shoots her now
	elif is_in_group("hive_part"):
		remove_from_group("hive_part")


# ---------------------------------------------------------------- fight

## The fight starts: she wakes and comes for the player.
func engage() -> void:
	if fighting or not alive:
		return
	fighting = true
	mode = "walk"
	_birth_t = 3.0
	_charge_cd = 3.0
	_spit_cd = 2.0
	Sfx.play_at(self, "brood_mother", global_position + Vector3.UP * 3.0, 10.0, 0.55)


## Back to how she started: full health, four sacs, no brood, asleep at home.
func reset_fight() -> void:
	feedback = Feedback.new()
	if not alive:
		return
	if _art:
		_art.reset()
	fighting = false
	mode = "walk"
	mode_t = 0.0
	phase = 0
	break_time = 0.0
	health = max_health
	births = 0
	charges = 0
	spits = 0
	_clear_brood()
	for p in pools:
		if is_instance_valid(p):
			p.queue_free()
	pools.clear()
	_grow_sacs()
	global_position = _ground(home)
	rotation = Vector3(0, home_yaw, 0)
	_body_pivot.rotation = Vector3.ZERO


func _clear_brood() -> void:
	for e in brood:
		if is_instance_valid(e):
			e.remove_from_group("enemy")
			e.remove_from_group("aware")
			e.queue_free()
	brood.clear()


func _ground(p: Vector3) -> Vector3:
	return Vector3(p.x, arena.height_at(p.x, p.z) if arena != null else p.y, p.z)


func _player_ok() -> bool:
	return player != null and is_instance_valid(player) and player.is_alive()


func _physics_process(delta: float) -> void:
	feedback.tick(delta)
	if not alive:
		return
	if not fighting and player != null and is_instance_valid(player) \
			and player.global_position.distance_squared_to(global_position) > 150.0 * 150.0:
		return   # asleep and nobody near: not worth animating
	_t += delta
	_flash = maxf(_flash - delta, 0.0)
	_spark_cd -= delta
	break_time = maxf(0, break_time - delta)
	brood = brood.filter(func(e): return is_instance_valid(e) and e.alive)
	pools = pools.filter(func(p): return is_instance_valid(p))
	var moving := 0.0
	if fighting and _player_ok():
		moving = _fight(delta)
	_animate(delta, moving)


## One frame of the fight; returns how fast she moved (for the gait).
func _fight(delta: float) -> float:
	var pp: Vector3 = player.global_position
	var to := pp - global_position
	to.y = 0.0
	var dist := to.length()
	var fwd := -global_transform.basis.z
	mode_t -= delta
	_stomp_cd -= delta
	_charge_cd -= delta
	_spit_cd -= delta
	if armoured():
		_birth_t -= delta
		if _birth_t <= 0.0:
			_birth_t = BIRTH_EVERY
			_birth()
	var speed := 0.0
	match mode:
		"walk":
			var lining_up: bool = phase >= 1 and _charge_cd <= 0.0 and dist > 9.0
			# with a charge ready she plants her feet and turns to line it up
			_turn_to(to, TURN_RATE * (2.0 if lining_up else 1.0), delta)
			if dist > HOLD_RANGE and not lining_up:
				speed = WALK_SPEED * (1.25 if phase >= 1 else 1.0)
			if dist < STOMP_RANGE and _stomp_cd <= 0.0 and fwd.dot(to.normalized()) > 0.5:
				mode = "stomp"
				mode_t = STOMP_WINDUP
				Sfx.play_at(self, "screech", global_position + Vector3.UP * 3.0, 6.0, 0.45)
			elif phase >= 1 and _charge_cd <= 0.0 and dist > 9.0 and fwd.dot(to.normalized()) > 0.8:
				mode = "charge_windup"
				mode_t = CHARGE_WINDUP
				Sfx.play_at(self, "brood_mother", global_position + Vector3.UP * 3.0, 10.0, 0.7)
			elif phase >= 2 and _spit_cd <= 0.0 and dist > 6.0 and pools.size() < POOLS_MAX:
				mode = "spit"
				mode_t = 0.55
				Sfx.play_at(self, "screech", global_position + Vector3.UP * 3.0, 4.0, 0.6)
		"stomp":
			if mode_t <= 0.0:
				_stomp()
				mode = "walk"
				_stomp_cd = 2.5
		"charge_windup":
			_turn_to(to, TURN_RATE * 2.0, delta)
			if mode_t <= 0.0:
				mode = "charge"
				mode_t = CHARGE_TIME
				_charge_dir = -global_transform.basis.z
				_charge_dir.y = 0.0
				_charge_dir = _charge_dir.normalized()
				_charge_hit = false
				charges += 1
				_charge_cd = CHARGE_EVERY + CHARGE_TIME + CHARGE_STAGGER
				print("APEX boss charges")
		"charge":
			speed = CHARGE_SPEED
			if not _charge_hit and _charge_contact(pp):
				_charge_hit = true
				player.take_damage(CHARGE_DAMAGE * dmg_mult, "melee", global_position)
				if player.has_method("apply_knockback"):
					player.apply_knockback(_charge_dir * 14.0 + Vector3.UP * 5.0)
				if player.has_method("add_shake"):
					player.add_shake(0.8)
			if mode_t <= 0.0:
				_stagger()
		"stagger":
			if mode_t <= 0.0:
				mode = "walk"
		"spit":
			_turn_to(to, TURN_RATE * 2.0, delta)
			if mode_t <= 0.0:
				_spit(pp)
				mode = "walk"
				_spit_cd = SPIT_EVERY
	if speed > 0.0:
		var dir: Vector3 = _charge_dir if mode == "charge" else -global_transform.basis.z
		var next := global_position + dir * speed * delta
		var off := Vector2(next.x - home.x, next.z - home.z)
		if off.length() > arena_r:
			if mode == "charge":
				# ran into the edge of her clearing
				Effects.burst(self, global_position + dir * 4.0 + Vector3.UP * 0.3, Vector3.UP, Color(0.35, 0.3, 0.22), 20, 7.0, 0.8, 0.12)
				_stagger()
			off = off.limit_length(arena_r)
			next = Vector3(home.x + off.x, next.y, home.z + off.y)
		global_position = _ground(next)
	_step_clear(delta, speed)
	return speed


## Sideways off the crate when her walk, charge or turn would put her on it.
func _step_clear(delta: float, speed: float) -> void:
	if guarded == null or not is_instance_valid(guarded):
		return
	var at := global_transform.affine_inverse() * guarded.global_position
	var along := at.z / BERTH.y
	if absf(along) >= 1.0:
		return
	var short := BERTH.x * sqrt(1.0 - along * along) - absf(at.x)
	if short <= 0.0:
		return
	var step := minf(short, maxf(speed * 1.5, 3.0) * delta)
	global_position = _ground(global_position - global_transform.basis.x * step * (1.0 if at.x >= 0.0 else -1.0))


func _turn_to(to: Vector3, rate: float, delta: float) -> void:
	if to.length_squared() < 0.01:
		return
	var want := atan2(-to.x, -to.z)
	var diff := angle_difference(rotation.y, want)
	rotation.y += clampf(diff, -rate * delta, rate * delta)


func _charge_contact(pp: Vector3) -> bool:
	var local: Vector3 = global_transform.affine_inverse() * pp
	return absf(local.x) < 2.6 and local.z > -5.0 and local.z < 1.0 and local.y < 4.0


func _stagger() -> void:
	mode = "stagger"
	mode_t = CHARGE_STAGGER
	Sfx.play_at(self, "melee", global_position + Vector3.UP, 6.0, 0.5)
	if player != null and is_instance_valid(player) and player.has_method("add_shake"):
		player.add_shake(clampf(1.0 - player.global_position.distance_to(global_position) / 30.0, 0.0, 0.6))


func _stomp() -> void:
	var front := global_position - global_transform.basis.z * 3.5
	Effects.burst(self, front + Vector3.UP * 0.2, Vector3.UP, Color(0.35, 0.3, 0.22), 24, 7.0, 0.7, 0.12, 14.0, 70.0)
	Sfx.play_at(self, "explosion", front, -2.0, 0.6)
	var pp: Vector3 = player.global_position
	var d := Vector2(pp.x - front.x, pp.z - front.z).length()
	if player.has_method("add_shake"):
		player.add_shake(clampf(1.0 - d / 20.0, 0.0, 0.7))
	if d < STOMP_REACH * 0.6 and absf(pp.y - global_position.y) < 3.0:
		player.take_damage(STOMP_DAMAGE * dmg_mult, "melee", global_position)
		if player.has_method("apply_knockback"):
			var away := (pp - global_position)
			away.y = 0.0
			player.apply_knockback(away.normalized() * 10.0 + Vector3.UP * 4.0)


## A stalker pair from a live sac, out on her flank.
func _birth() -> void:
	if brood.size() + 2 > BROOD_MAX:
		return
	var live := sacs.filter(func(s): return is_instance_valid(s) and s.alive)
	if live.is_empty():
		return
	var sac: Node3D = live[randi() % live.size()]
	var c: Vector3 = sac.global_position + Vector3.UP * sac.size
	Effects.burst(self, c, Vector3.UP, Color(0.7, 1.0, 0.3), 18, 5.0, 0.6, 0.08, 9.8, 90.0)
	Sfx.play_at(self, "screech", c, 2.0, 1.4)
	var side := (c - global_position)
	side.y = 0.0
	side = side.normalized() if side.length_squared() > 0.01 else global_transform.basis.x
	for i in 2:
		var at := c + side * (2.2 + i * 1.2) + global_transform.basis.z * (i * 1.4 - 0.7)
		var off := Vector2(at.x - home.x, at.z - home.z).limit_length(arena_r + 2.0)
		at = _ground(Vector3(home.x + off.x, 0.0, home.z + off.y))
		var e := EnemyFactory.create("stalker", 1 + (tier - 1) * 2)
		e.player = player
		e.aware = true
		e.awareness = "combat"
		e.leash = 80.0
		e.leash_home = home
		e.post = at
		get_parent().add_child(e)
		e.global_position = at + Vector3.UP * 0.3
		e.known_pos = player.global_position
		brood.append(e)
		births += 1
		spawned.emit(e)


func _spit(target: Vector3) -> void:
	spits += 1
	var g := Glob.new()
	g.boss = self
	var mouth: Vector3 = global_position + Vector3.UP * 2.4 - global_transform.basis.z * 4.0
	get_parent().add_child(g)
	g.global_position = mouth
	# lead the player a little, then a lob that lands there in ~1 s
	var aim := target
	if player is CharacterBody3D:
		aim += (player as CharacterBody3D).velocity * Vector3(0.6, 0.0, 0.6)
	var t := clampf(mouth.distance_to(aim) / 18.0, 0.6, 1.6)
	var v := (aim - mouth) / t
	v.y = (aim.y - mouth.y) / t + 0.5 * Glob.GRAV * t
	g.vel = v


## A glob landed: an acid pool there.
func make_pool(at: Vector3) -> void:
	var p := AcidPool.new()
	p.dps = POOL_DPS * dmg_mult
	p.player = player
	get_parent().add_child(p)
	p.global_position = _ground(at) + Vector3.UP * 0.04
	pools.append(p)


func _animate(delta: float, moving: float) -> void:
	var b := _body_pivot
	var breathe := sin(_t * 1.4)
	var gait := 0.0
	if moving > 0.0:
		_walk_t += delta * (2.2 + moving * 0.45)
		gait = 1.0
	var tilt := 0.0
	var lift := 0.0
	match mode:
		"stomp":
			tilt = -0.28 * clampf(1.0 - mode_t / STOMP_WINDUP, 0.0, 1.0)   # rears up
			lift = 0.4 * clampf(1.0 - mode_t / STOMP_WINDUP, 0.0, 1.0)
		"charge_windup":
			tilt = 0.12 + sin(_t * 30.0) * 0.02   # head down, shaking
			lift = -0.25
		"charge":
			tilt = 0.16
		"stagger":
			tilt = -0.08 + sin(_t * 9.0) * 0.04
			lift = -0.35
		"spit":
			tilt = -0.18
	b.rotation.x = lerpf(b.rotation.x, tilt, minf(10.0 * delta, 1.0))
	b.position.y = lerpf(b.position.y, 2.2 + breathe * 0.06 + lift + absf(sin(_walk_t)) * 0.12 * gait, minf(10.0 * delta, 1.0))
	for leg in _legs:
		var hip: Node3D = leg[0]
		var knee: Node3D = leg[1]
		var s: float = leg[2]
		var ph: float = leg[3]
		var sw := sin(_walk_t + ph) * gait
		hip.rotation.x = lerpf(hip.rotation.x, sw * 0.32, minf(12.0 * delta, 1.0))
		knee.rotation.z = s * (1.0 + maxf(0.0, -cos(_walk_t + ph)) * 0.25 * gait)
	var beat := pow(maxf(sin(_t * 2.6), 0.0), 6.0)
	if _art:
		_art.brood(delta, moving, mode, mode_t, _exposed, _flash, beat)
	_skin.set_shader_parameter("flash", _flash * 4.0)
	_eye_mat.albedo_color = Color(1.0, 0.75, 0.2) * (3.0 + (4.0 if mode == "charge_windup" else 0.0) + beat)
	_light.light_energy = 1.2 + (2.0 if _exposed else 0.0) * (0.6 + 0.4 * beat)


# ---------------------------------------------------------------- damage

func take_damage(amount: float, _kind: String, _from: Vector3, hit_pos = null) -> String:
	if not alive:
		return ""
	if not fighting:
		provoked.emit()
	var armour := armoured()
	var dealt := minf(health, amount * body_multiplier())
	health -= dealt
	feedback.record("armour" if armour else "body", dealt)
	var at: Vector3 = hit_pos if hit_pos is Vector3 else global_position + Vector3.UP * size
	if armour:
		# sparks off the chitin, no flesh: the sacs are what to shoot
		if _spark_cd <= 0.0:
			_spark_cd = 0.12
			Effects.burst(self, at, Vector3.UP, Color(1.0, 0.9, 0.6), 6, 6.0, 0.25, 0.04)
			Sfx.play_at(self, "shield_hit", at, -4.0, 0.6)
	else:
		_flash = 0.08
		Effects.burst(self, at, Vector3.UP, Color(1.0, 0.35, 0.6), 6, 4.0, 0.35, 0.07)
	_check_phase()
	if health <= 0.0:
		health = 0.0
		_die()
		return "kill"
	return "armour" if armour else "hit"


func _check_phase() -> void:
	var f := health_frac()
	var p := 0
	for i in PHASES.size():
		if f <= float(PHASES[i]):
			p = i + 1
	if p > phase:
		phase = p
		print("APEX boss phase %d at %d%%" % [phase, int(f * 100.0)])
		if phase == 1:
			_charge_cd = 1.0
		else:
			_spit_cd = 0.5
		Sfx.play_at(self, "brood_mother", global_position + Vector3.UP * 3.0, 10.0, 0.5)
		phase_changed.emit(phase)


func _on_sac_destroyed(_s: Node) -> void:
	break_time = 0.9
	Sfx.play_at(self, "brood_mother", global_position + Vector3.UP * 3.0, 8.0, 0.8)
	print("APEX sac burst, %d left" % sacs_left())
	if sacs_left() == 0:
		_set_exposed(true)
		mode = "stagger"
		mode_t = 2.0
		Effects.burst(self, global_position + Vector3.UP * 3.5, Vector3.UP, Color(1.0, 0.45, 0.2), 40, 8.0, 0.9, 0.1, 9.8, 120.0)


func _die() -> void:
	alive = false
	fighting = false
	if _art:
		_art.death()
	remove_from_group("damageable")
	remove_from_group("hive_part")
	remove_from_group("boss")
	for s in sacs:
		if is_instance_valid(s):
			s.queue_free()
	sacs.clear()
	# the brood withers with her
	for e in brood:
		if is_instance_valid(e) and e.alive:
			e.take_damage(1e6, "explosive", global_position, null)
	brood.clear()
	var c := global_position + Vector3.UP * 3.0
	Effects.burst(self, c, Vector3.UP, Color(1.0, 0.35, 0.6), 60, 10.0, 1.2, 0.14, 9.8, 180.0)
	Effects.flash(self, c, Color(1.0, 0.4, 0.6), 8.0, 30.0, 0.8)
	Sfx.play_at(self, "brood_mother", c, 12.0, 0.4)
	Sfx.play_at(self, "enemy_die", c, 8.0, 0.4)
	print("APEX boss down")
	died.emit(self)
	set_deferred("collision_layer", 0)
	_eye_mat.albedo_color = Color(0.3, 0.1, 0.05)
	_light.visible = false
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(_body_pivot, "position:y", 0.9, 1.4).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	tw.tween_property(_body_pivot, "rotation:z", 0.35, 1.4)
	for leg in _legs:
		tw.tween_property(leg[0], "rotation:z", -float(leg[2]) * 1.35, 1.0)
	tw.chain().tween_interval(20.0)
	tw.chain().tween_property(_visual, "position:y", -4.0, 6.0)
	tw.chain().tween_callback(queue_free)


# ---------------------------------------------------------------- parts

## An egg sac: a pulsing, translucent weak point that takes full damage.
## In the "hive_part" group so the bot shoots it like a hive growth.
class Sac extends StaticBody3D:
	var art: ApexSkin
	var socket: String
	signal destroyed(sac: Node)
	const Fx = preload("res://scripts/effects.gd")
	const Snd = preload("res://scripts/sfx.gd")
	var size := 0.65
	var max_health := 300.0
	var health := 300.0
	var alive := true
	var _mat: StandardMaterial3D
	var _mesh: MeshInstance3D
	var _flash := 0.0
	var _t := 0.0

	func _ready() -> void:
		add_to_group("damageable")
		add_to_group("hive_part")
		add_to_group("boss")
		collision_layer = 4
		collision_mask = 0
		health = max_health
		_t = randf() * TAU
		var cs := CollisionShape3D.new()
		var sh := SphereShape3D.new()
		sh.radius = size
		cs.shape = sh
		cs.position.y = size
		add_child(cs)
		_mat = StandardMaterial3D.new()
		_mat.albedo_color = Color(0.55, 0.75, 0.2, 0.85)
		_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_mat.emission_enabled = true
		_mat.emission = Color(0.7, 1.0, 0.25)
		_mat.emission_energy_multiplier = 1.6
		_mat.roughness = 0.15
		_mat.rim_enabled = true
		_mat.rim = 0.8
		_mesh = MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = size
		sm.height = size * 2.2
		sm.radial_segments = 14
		sm.rings = 7
		_mesh.mesh = sm
		_mesh.material_override = _mat
		_mesh.position.y = size
		_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_mesh)
		if art:
			_mat = art.fit(_mesh, socket)
			return
		# eggs inside, darker
		var egg := StandardMaterial3D.new()
		egg.albedo_color = Color(0.25, 0.3, 0.05)
		egg.emission_enabled = true
		egg.emission = Color(1.0, 0.6, 0.1)
		egg.emission_energy_multiplier = 0.8
		var em := SphereMesh.new()
		em.radius = size * 0.28
		em.height = size * 0.6
		em.radial_segments = 8
		em.rings = 4
		for i in 3:
			var mi := MeshInstance3D.new()
			mi.mesh = em
			mi.material_override = egg
			var a := TAU * i / 3.0
			mi.position = Vector3(cos(a) * size * 0.35, size * (0.8 + 0.25 * i), sin(a) * size * 0.35)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mi)

	func is_alive() -> bool:
		return alive

	func _process(delta: float) -> void:
		if not alive:
			return
		_t += delta
		_flash = maxf(_flash - delta, 0.0)
		var beat := pow(maxf(sin(_t * 3.4), 0.0), 4.0)
		_mesh.scale = Vector3.ONE * (1.0 + beat * 0.1)
		_mat.emission_energy_multiplier = 1.4 + beat * 1.6 + (6.0 if _flash > 0.0 else 0.0)

	func take_damage(amount: float, _kind: String, _from: Vector3, hit_pos = null) -> String:
		if not alive:
			return ""
		var dealt := minf(health, amount)
		health -= dealt
		_flash = 0.08
		if hit_pos is Vector3:
			Fx.burst(self, hit_pos, Vector3.UP, Color(0.7, 1.0, 0.3), 5, 4.0, 0.3, 0.06)
		var boss := get_parent().get_parent() if get_parent() != null else null
		if boss != null:
			if not boss.fighting:
				boss.provoked.emit()
			boss.feedback.record("sac", dealt, health + dealt, boss.sacs.find(self))
		if health > 0.0:
			return "hit"
		alive = false
		remove_from_group("damageable")
		remove_from_group("hive_part")
		var c := global_position + Vector3.UP * size
		Fx.burst(self, c, Vector3.UP, Color(0.7, 1.0, 0.3), 30, 8.0, 0.8, 0.1, 12.0, 180.0)
		Fx.flash(self, c, Color(0.7, 1.0, 0.3), 6.0, 10.0, 0.4)
		Snd.play_at(self, "shield_break", c, 4.0, 0.5)
		destroyed.emit(self)
		queue_free()
		return "kill"


## An acid glob: arcs from her mouth and leaves a pool where it lands.
class Glob extends Node3D:
	const GRAV := 16.0
	const Shot = preload("res://scripts/thorn/shot.gd")
	const TINT := Color(0.7, 1.0, 0.15)
	var vel := Vector3.ZERO
	var boss: Node
	var _life := 4.0
	var _parts: Array = []

	func _ready() -> void:
		_parts = [Shot.sac(self, TINT, 0.35, 1.6, true), Shot.thread(self, TINT, 0.35)]
		var l := OmniLight3D.new()
		l.light_color = Color(0.7, 1.0, 0.2)
		l.light_energy = 1.5
		l.omni_range = 4.0
		add_child(l)
		# whoever spits it places and throws it after adding it
		_launched.call_deferred()

	func _launched() -> void:
		if is_inside_tree():
			Shot.launched(_parts, global_position, vel, GRAV)

	func _physics_process(delta: float) -> void:
		_life -= delta
		vel.y -= GRAV * delta
		var from := global_position
		var to := from + vel * delta
		var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1 | 2 | 16))
		if not hit.is_empty() or _life <= 0.0:
			var at: Vector3 = hit.position if not hit.is_empty() else from
			if not hit.is_empty() and hit.collider != null and hit.collider.has_method("take_damage") and hit.collider.is_in_group("player"):
				hit.collider.take_damage(12.0, "plasma", from)
			Shot.splash(self, at, Vector3.UP, Color(0.7, 1.0, 0.2), 16, 5.0, 0.5, 0.08)
			if boss != null and is_instance_valid(boss):
				boss.make_pool(at)
			queue_free()
			return
		global_position = to


## A pool of acid: burns the player standing in it, then dries up.
class AcidPool extends Node3D:
	const Shot = preload("res://scripts/thorn/shot.gd")
	var dps := 14.0
	var radius := 3.2
	var life := 7.0
	var player: Node3D
	var _tick := 0.0
	var _film: MeshInstance3D
	var _t := 0.0

	func _ready() -> void:
		var l := OmniLight3D.new()
		l.light_color = Color(0.6, 1.0, 0.2)
		l.light_energy = 1.0
		l.omni_range = radius * 2.0
		# no hard white reflection of it on the wet acid
		l.light_specular = 0.0
		l.position.y = 0.6
		add_child(l)
		# the boss puts it on the ground after adding it
		_pour.call_deferred()

	func _pour() -> void:
		if not is_inside_tree():
			return
		_film = Shot.lay(self, global_position, radius, "pool")
		_show()

	## The rim lies on the burn radius from the moment the splash has spread to
	## it until the last of the acid is gone.
	func _show() -> void:
		var swirl := fposmod(global_position.x * 0.37 + global_position.z * 0.61, 1.0)
		_film.set_instance_shader_parameter("state", Vector4(_t, maxf(life, 0.0), swirl, radius))

	func _physics_process(delta: float) -> void:
		life -= delta
		_t += delta
		if _film != null:
			_show()
		if life <= 0.0:
			queue_free()
			return
		_tick -= delta
		if _tick > 0.0 or player == null or not is_instance_valid(player) or not player.is_alive():
			return
		_tick = 0.25
		var d: Vector3 = player.global_position - global_position
		if Vector2(d.x, d.z).length() < radius and absf(d.y) < 1.6:
			player.take_damage(dps * 0.25, "acid", global_position)
