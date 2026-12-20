extends CharacterBody3D
## Rime, the siege bulwark: Frost's apex (design doc "Apex hunts"). A bulwark
## grown to 1.6x, plated in ice-hard chitin, on the frozen lake by the
## icebreaker.
##
## - Plates: four armour plates (two on the chest, one on each shoulder),
##   each with PLATE_HP. While any stands the body takes ARMOUR of the damage
##   (sparks, "ARMOURED" on the boss bar). A plate shot off falls away and
##   bares a glowing weak point under it that passes WEAK_MULT times the
##   damage to the body. With all four gone the body takes full damage.
## - Slam: it rears and slams the ice; a shockwave ring runs out across the
##   lake at WAVE_SPEED m/s to WAVE_R m. On the ground in its path you take
##   WAVE_DAMAGE and are thrown; jump it. Close in, the slam itself hits too.
## - Phases by body health: at 50% it slams more often and each slam sends a
##   second ring; at 25% it also lobs mortar volleys (MORTAR_SHELLS shells
##   that land round you after a marked warning).
##
## Bosses don't use the navmesh: it walks straight at the player on its open,
## flat floor and never leaves `arena_r` of `home`. apex.gd builds it, calls
## engage() when the fight starts and reset_fight() when it resets (the player
## died or walked out past 80 m), and listens for `died`.

signal died(boss: Node)
## Unused (Rime spawns no adds); apex.gd connects it for every boss.
signal spawned(e: Node)
signal provoked
## 1 = double shockwaves (50%), 2 = mortars (25%).
signal phase_changed(phase: int)

const EnemyScript = preload("res://scripts/enemy.gd")
const Effects = preload("res://scripts/effects.gd")
const Sfx = preload("res://scripts/sfx.gd")
const Shaders = preload("res://scripts/shaders.gd")
const Difficulty = preload("res://scripts/difficulty.gd")

const BOSS_NAME := "RIME, THE SIEGE BULWARK"
const SCALE := 1.6
const BASE_HP := 2000.0
const PLATE_HP := 200.0
const ARMOUR := 0.1
const WEAK_MULT := 2.0
const PHASES := [0.5, 0.25]
const WALK_SPEED := 1.9
const TURN_RATE := 0.9
const HOLD_RANGE := 6.0
const BOT_REACH := 30.0
const SLAM_EVERY := 7.0
const SLAM_WINDUP := 1.1
const SLAM_REACH := 5.0
const SLAM_DAMAGE := 35.0
const WAVE_SPEED := 10.0
const WAVE_R := 30.0
## Feet this far over the ice clear a ring; it hits within WAVE_BAND m of it.
const WAVE_HEIGHT := 0.45
const WAVE_BAND := 0.9
const WAVE_DAMAGE := 25.0
const MORTAR_EVERY := 5.5
const MORTAR_SHELLS := 4
const MORTAR_FLIGHT := 1.7
const MORTAR_RADIUS := 3.5
const MORTAR_DAMAGE := 32.0
## Plates: [local centre, radius] (-z is its front).
const TORSO_AT := Vector3(0, 2.2, 0)
const PLATE_SPOTS := [[Vector3(-0.62, 2.95, -1.05), 0.55], [Vector3(0.62, 2.95, -1.05), 0.55],
	[Vector3(-1.6, 3.6, -0.15), 0.62], [Vector3(1.6, 3.6, -0.15), 0.62]]

const ApexSkin = preload("res://scripts/thorn/apex_skin.gd")
const Feedback = preload("res://scripts/campaign/bosses/feedback.gd")
var feedback := Feedback.new()
var boss_name := BOSS_NAME
var player: Node3D
var arena: Node
var home := Vector3.ZERO
var home_yaw := 0.0
var arena_r := 22.0
var tier := 1
var max_health := BASE_HP
var health := BASE_HP
var dmg_mult := 1.0
var alive := true
## Height of its middle, for the bot's aim once it's bare.
var size := 2.4
var fighting := false
var phase := 0
## walk / slam_windup / slam_recover / mortar
var mode := "walk"
var mode_t := 0.0
var plates: Array = []
var weak_points: Array = []
var waves: Array = []
var shells: Array = []
## Counters (tests).
var slams := 0
var rings := 0
var volleys := 0
var ring_hits := 0

var _art: ApexSkin
var _visual: Node3D
var _torso: Node3D
var _arms: Array = []
var _legs: Array = []
var _skin: ShaderMaterial
var _plate_mat: StandardMaterial3D
var _eye_mat: StandardMaterial3D
var _light: OmniLight3D
var _slam_cd := 3.0
var _mortar_cd := 2.0
var _second_ring := -1.0
var _walk_t := 0.0
var _flash := 0.0
var _spark_cd := 0.0
var _t := 0.0
var _sync_t := 0.0


func _ready() -> void:
	add_to_group("damageable")
	add_to_group("boss")
	collision_layer = 4
	collision_mask = 0
	max_health = BASE_HP * (1.0 + 0.25 * (tier - 1)) * Difficulty.v("hp")
	health = max_health
	dmg_mult = Difficulty.v("dmg") * (1.0 + 0.15 * (tier - 1))
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.4, 3.0, 1.8)
	cs.shape = box
	cs.position = Vector3(0, 2.2, 0)
	add_child(cs)
	_build_visual()
	_grow_plates()


func is_alive() -> bool:
	return alive


func plates_left() -> int:
	return plates.filter(func(p): return is_instance_valid(p) and p.alive).size()


func armoured() -> bool:
	return plates_left() > 0


func hud_parts() -> Array:
	return plates


func health_frac() -> float:
	return clampf(health / max_health, 0.0, 1.0)


## What the boss bar says under its name.
func status_text() -> String:
	if not alive:
		return ""
	var bits: Array = []
	if armoured():
		bits.append("90%% armour  ·  Break plates (%d left)" % plates_left())
	else:
		bits.append("BARE")
	if mode == "slam_windup":
		bits.append("SLAM: jump the shockwave")
	elif phase >= 2:
		bits.append("mortars: keep moving")
	elif phase >= 1:
		bits.append("double shockwaves")
	return "  ·  ".join(PackedStringArray(bits))


## The apex objective's tracker line (apex.gd asks bosses that have one).
func step_text() -> String:
	if armoured():
		return "Shoot Rime's plates off: %d left" % plates_left()
	return "Kill Rime: %d%%" % int(ceil(health_frac() * 100.0))


## Banners for the fight's start and its phases (apex.gd).
func banner(p: int) -> Array:
	match p:
		0:
			return [boss_name, "Shoot its plates off, then the cores under them. Jump the shockwaves"]
		1:
			return ["DOUBLE SHOCKWAVE", "Two rings now: jump, land, jump again"]
		2:
			return ["MORTARS", "Keep moving: shells land where the rings glow"]
	return []


func retreat_text() -> String:
	return "RIME RETREATS TO THE ICE"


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


## A hunched Thorn brute 4.3 m tall: a barrel torso under a frosted carapace,
## a low head with a glowing visor slit, two huge arms ending in slab fists
## (it slams with both), stumpy legs, ice spikes down its back.
func _build_visual() -> void:
	EnemyScript._ensure_meshes()
	var glow := Color(0.35, 0.8, 1.0)
	_skin = Shaders.enemy_skin(Color(0.16, 0.18, 0.24), glow, 0.8)
	_skin.set_shader_parameter("pulse_speed", 0.9)
	_eye_mat = StandardMaterial3D.new()
	_eye_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_eye_mat.albedo_color = Color(0.5, 0.9, 1.0) * 3.0
	_plate_mat = StandardMaterial3D.new()
	_plate_mat.albedo_color = Color(0.55, 0.68, 0.8)
	_plate_mat.roughness = 0.2
	_plate_mat.metallic = 0.3
	_plate_mat.rim_enabled = true
	_plate_mat.rim = 0.7
	_visual = Node3D.new()
	add_child(_visual)
	_torso = _pivot(_visual, TORSO_AT)
	_art = ApexSkin.mount(_visual, "rime", _torso)
	if not _art:
		_build_procedural()
	_light = OmniLight3D.new()
	_light.light_color = glow
	_light.light_energy = 1.4
	_light.omni_range = 10.0
	_light.position = Vector3(0, 3.0, -1.6)
	_light.distance_fade_enabled = true
	_light.distance_fade_begin = 80.0
	_light.distance_fade_length = 20.0
	_visual.add_child(_light)


func _build_procedural() -> void:
	var sph: Mesh = EnemyScript.M_SPH
	var cap: Mesh = EnemyScript.M_CAP
	var cone: Mesh = EnemyScript.M_CONE
	var box: Mesh = EnemyScript.M_BOX
	var glow := Color(0.35, 0.8, 1.0)
	var dark := Shaders.enemy_skin(Color(0.07, 0.08, 0.11), glow, 0.25)
	var frost := StandardMaterial3D.new()
	frost.albedo_color = Color(0.62, 0.78, 0.9)
	frost.roughness = 0.25
	frost.rim_enabled = true
	frost.rim = 0.5
	var t := _torso
	_part(t, sph, _skin, Vector3(0, 0.3, 0), Vector3(2.5, 2.6, 2.0))
	_part(t, sph, _skin, Vector3(0, -0.7, 0.1), Vector3(2.0, 1.6, 1.7))
	# carapace over the back and shoulders, frosted, with ice spikes
	_part(t, sph, dark, Vector3(0, 0.9, 0.45), Vector3(2.8, 1.6, 2.0), Vector3(-0.3, 0, 0))
	for i in 5:
		var x := -0.8 + i * 0.4
		_part(t, cone, frost, Vector3(x, 1.55 - absf(x) * 0.3, 0.75), Vector3(0.22, 1.1 - absf(x) * 0.4, 0.22), Vector3(-0.5, 0, x * 0.3))
	var head := _part(t, sph, dark, Vector3(0, 0.95, -0.95), Vector3(1.0, 0.8, 1.0))
	head.name = "Head"
	_part(t, box, _eye_mat, Vector3(0, 1.0, -1.43), Vector3(0.7, 0.09, 0.05), Vector3.ZERO, false)
	for s in [-1.0, 1.0]:
		# arms: shoulder -> upper arm down and forward -> slab fist
		var sh := _pivot(t, Vector3(s * 1.45, 0.9, -0.1))
		sh.rotation = Vector3(0.25, 0, s * 0.18)
		_part(sh, cap, _skin, Vector3(0, -0.9, 0), Vector3(0.95, 1.0, 0.95))
		var el := _pivot(sh, Vector3(0, -1.8, 0))
		el.rotation.x = 0.5
		_part(el, cap, dark, Vector3(0, -0.6, 0), Vector3(0.8, 0.75, 0.8))
		_part(el, box, frost, Vector3(0, -1.35, 0), Vector3(1.0, 0.75, 1.1))
		_arms.append([sh, el, s])
		var hip := _pivot(_visual, Vector3(s * 0.7, 1.3, 0.1))
		_part(hip, cap, dark, Vector3(0, -0.55, 0), Vector3(0.95, 0.75, 0.95))
		_part(hip, box, frost, Vector3(0, -1.2, -0.15), Vector3(0.9, 0.3, 1.2))
		_legs.append([hip, s])


## Four plates, each over a (hidden) weak point.
func _grow_plates() -> void:
	for p in plates + weak_points:
		if is_instance_valid(p):
			p.queue_free()
	plates.clear()
	weak_points.clear()
	var hp := PLATE_HP * (1.0 + 0.25 * (tier - 1)) * Difficulty.v("hp")
	for i in PLATE_SPOTS.size():
		var at: Vector3 = PLATE_SPOTS[i][0]
		var r: float = PLATE_SPOTS[i][1]
		var wp := WeakPoint.new()
		wp.size = r * 0.6
		wp.boss = self
		wp.name = "Core%d" % i
		_torso.add_child(wp)
		if _art:
			wp._mat = _art.fit(wp._mesh, "Core%d" % i)
			wp.rest_scale = wp._mesh.scale
		wp.position = at - TORSO_AT - Vector3.UP * wp.size + Vector3(0, 0, 0.12)
		wp.bare(false)
		weak_points.append(wp)
		var pl := Plate.new()
		pl.size = r
		pl.max_health = hp
		pl.mat = _plate_mat
		pl.boss = self
		pl.name = "Plate%d" % i
		pl.destroyed.connect(_on_plate_broken.bind(i))
		_torso.add_child(pl)
		if _art:
			_art.fit(pl._mesh, "Plate%d" % i)
			pl.rest_scale = pl._mesh.scale
		pl.position = at - TORSO_AT - Vector3.UP * r
		plates.append(pl)
	_set_bare(false)


func _set_bare(on: bool) -> void:
	_skin.set_shader_parameter("glow_amount", 1.8 if on else 0.8)
	_sync_targets()


## The autotest bot shoots what's in "hive_part": the standing plates, the
## bared weak points and, once the plates are gone, the body; only while the
## fight is on and the player is within BOT_REACH. (It backs off from a
## hive part it's shooting; past BOT_REACH it walks back in rather than
## drifting out past the leash, or plinking from 70 m before the fight.)
func _sync_targets() -> void:
	var on := fighting and alive and player != null and is_instance_valid(player) \
		and Vector2(player.global_position.x - global_position.x, player.global_position.z - global_position.z).length() < BOT_REACH
	for p in plates:
		if is_instance_valid(p):
			_group(p, "hive_part", on and p.alive)
	for w in weak_points:
		if is_instance_valid(w):
			_group(w, "hive_part", on and w.visible)
	_group(self, "hive_part", on and not armoured())


static func _group(n: Node, g: String, on: bool) -> void:
	if on and not n.is_in_group(g):
		n.add_to_group(g)
	elif not on and n.is_in_group(g):
		n.remove_from_group(g)


# ---------------------------------------------------------------- fight

func engage() -> void:
	if fighting or not alive:
		return
	fighting = true
	mode = "walk"
	_slam_cd = 3.0
	_mortar_cd = 2.0
	_sync_targets()
	Sfx.play_at(self, "rime", global_position + Vector3.UP * 3.0, 10.0, 0.4)


## Back to how it started: full health, four plates, at home, asleep.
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
	health = max_health
	slams = 0
	rings = 0
	volleys = 0
	_second_ring = -1.0
	for n in waves + shells:
		if is_instance_valid(n):
			n.queue_free()
	waves.clear()
	shells.clear()
	_grow_plates()
	global_position = _ground(home)
	rotation = Vector3(0, home_yaw, 0)
	_torso.rotation = Vector3.ZERO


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
		return
	_t += delta
	_sync_t -= delta
	if _sync_t <= 0.0:
		_sync_t = 0.25
		_sync_targets()
	_flash = maxf(_flash - delta, 0.0)
	_spark_cd -= delta
	waves = waves.filter(func(w): return is_instance_valid(w))
	shells = shells.filter(func(s): return is_instance_valid(s))
	var moving := 0.0
	if fighting and _player_ok():
		moving = _fight(delta)
	_animate(delta, moving)


func _fight(delta: float) -> float:
	var pp: Vector3 = player.global_position
	var to := pp - global_position
	to.y = 0.0
	var dist := to.length()
	mode_t -= delta
	_slam_cd -= delta
	_mortar_cd -= delta
	if _second_ring > 0.0:
		_second_ring -= delta
		if _second_ring <= 0.0:
			_ring()
	var speed := 0.0
	match mode:
		"walk":
			_turn_to(to, TURN_RATE, delta)
			if dist > HOLD_RANGE:
				speed = WALK_SPEED * (1.3 if phase >= 1 else 1.0)
			if _slam_cd <= 0.0 and dist < WAVE_R:
				mode = "slam_windup"
				mode_t = SLAM_WINDUP
				Sfx.play_at(self, "rime", global_position + Vector3.UP * 3.5, 8.0, 0.5)
			elif phase >= 2 and _mortar_cd <= 0.0:
				mode = "mortar"
				mode_t = 0.7
				Sfx.play_at(self, "screech", global_position + Vector3.UP * 3.5, 6.0, 0.45)
		"slam_windup":
			_turn_to(to, TURN_RATE * 0.5, delta)
			if mode_t <= 0.0:
				_slam()
				mode = "slam_recover"
				mode_t = 0.9
		"slam_recover":
			if mode_t <= 0.0:
				mode = "walk"
		"mortar":
			_turn_to(to, TURN_RATE * 2.0, delta)
			if mode_t <= 0.0:
				_volley(pp)
				mode = "walk"
				_mortar_cd = MORTAR_EVERY
	if speed > 0.0:
		var next := global_position - global_transform.basis.z * speed * delta
		var off := Vector2(next.x - home.x, next.z - home.z).limit_length(arena_r)
		global_position = _ground(Vector3(home.x + off.x, next.y, home.z + off.y))
	return speed


func _turn_to(to: Vector3, rate: float, delta: float) -> void:
	if to.length_squared() < 0.01:
		return
	var want := atan2(-to.x, -to.z)
	var diff := angle_difference(rotation.y, want)
	rotation.y += clampf(diff, -rate * delta, rate * delta)


## Both fists into the ice: a hit right in front, and a shockwave ring (two
## from phase 1).
func _slam() -> void:
	slams += 1
	_slam_cd = SLAM_EVERY * (0.7 if phase >= 1 else 1.0)
	var front := global_position - global_transform.basis.z * 2.2
	Effects.burst(self, front + Vector3.UP * 0.2, Vector3.UP, Color(0.8, 0.9, 1.0), 30, 8.0, 0.8, 0.12, 14.0, 80.0)
	Effects.flash(self, front + Vector3.UP * 0.5, Color(0.6, 0.85, 1.0), 6.0, 14.0, 0.4)
	Sfx.play_at(self, "explosion", front, 2.0, 0.5)
	print("APEX boss slams")
	var pp: Vector3 = player.global_position
	var d := Vector2(pp.x - front.x, pp.z - front.z).length()
	if player.has_method("add_shake"):
		player.add_shake(clampf(1.0 - d / 30.0, 0.0, 0.8))
	if d < SLAM_REACH and absf(pp.y - global_position.y) < 3.0:
		player.take_damage(SLAM_DAMAGE * dmg_mult, "melee", global_position)
		if player.has_method("apply_knockback"):
			var away := pp - global_position
			away.y = 0.0
			player.apply_knockback(away.normalized() * 11.0 + Vector3.UP * 4.0)
	_ring()
	if phase >= 1:
		_second_ring = 0.9


func _ring() -> void:
	rings += 1
	var w := Shockwave.new()
	w.boss = self
	w.player = player
	w.arena = arena
	w.damage = WAVE_DAMAGE * dmg_mult
	get_parent().add_child(w)
	w.global_position = _ground(global_position) + Vector3.UP * 0.05
	waves.append(w)


## A mortar volley: shells that land round the player after a marked warning.
func _volley(target: Vector3) -> void:
	volleys += 1
	print("APEX boss mortar volley")
	var lead := target
	if player is CharacterBody3D:
		lead += (player as CharacterBody3D).velocity * Vector3(0.8, 0.0, 0.8)
	var from := global_position + Vector3.UP * 4.2 + global_transform.basis.z * 0.6
	for i in MORTAR_SHELLS:
		var at := lead
		if i > 0:
			var a := TAU * i / float(MORTAR_SHELLS - 1) + randf() * 0.6
			at += Vector3(cos(a), 0, sin(a)) * randf_range(3.5, 6.5)
		var off := Vector2(at.x - home.x, at.z - home.z).limit_length(arena_r + 8.0)
		at = _ground(Vector3(home.x + off.x, 0.0, home.z + off.y))
		var s := Shell.new()
		s.boss = self
		s.player = player
		s.target = at
		s.flight = MORTAR_FLIGHT + i * 0.15
		s.radius = MORTAR_RADIUS
		s.damage = MORTAR_DAMAGE * dmg_mult
		get_parent().add_child(s)
		s.launch(from)
		shells.append(s)
	Sfx.play_at(self, "mortar", from, 6.0, 0.6)


func _animate(delta: float, moving: float) -> void:
	var gait := 0.0
	if moving > 0.0:
		_walk_t += delta * (2.0 + moving * 0.5)
		gait = 1.0
	var rear := 0.0
	var arm_up := 0.0
	match mode:
		"slam_windup":
			var k := clampf(1.0 - mode_t / SLAM_WINDUP, 0.0, 1.0)
			rear = -0.3 * k
			arm_up = 2.3 * k
		"slam_recover":
			rear = 0.25
			arm_up = -0.4
		"mortar":
			rear = -0.2
	_torso.rotation.x = lerpf(_torso.rotation.x, rear, minf(9.0 * delta, 1.0))
	_torso.position.y = lerpf(_torso.position.y, 2.2 + sin(_t * 1.2) * 0.05 + absf(sin(_walk_t)) * 0.1 * gait, minf(9.0 * delta, 1.0))
	for a in _arms:
		var sh: Node3D = a[0]
		var swing := sin(_walk_t + (0.0 if float(a[2]) > 0.0 else PI)) * 0.3 * gait
		sh.rotation.x = lerpf(sh.rotation.x, 0.25 + swing + arm_up, minf(10.0 * delta, 1.0))
	for l in _legs:
		var hip: Node3D = l[0]
		hip.rotation.x = lerpf(hip.rotation.x, sin(_walk_t + (0.0 if float(l[1]) > 0.0 else PI)) * 0.35 * gait, minf(10.0 * delta, 1.0))
	if _art:
		_art.rime(delta, moving, mode, mode_t, _flash, 0.3 * sin(_t * 1.6))
	_skin.set_shader_parameter("flash", _flash * 4.0)
	_eye_mat.albedo_color = Color(0.5, 0.9, 1.0) * (3.0 + (5.0 if mode == "slam_windup" else 0.0))


# ---------------------------------------------------------------- damage

func take_damage(amount: float, _kind: String, _from: Vector3, hit_pos = null) -> String:
	if not alive:
		return ""
	if not fighting:
		provoked.emit()
	var armour := armoured()
	var dealt := amount * (ARMOUR if armour else 1.0)
	feedback.record("armour" if armour else "body", dealt, health)
	health -= dealt
	var at: Vector3 = hit_pos if hit_pos is Vector3 else global_position + Vector3.UP * size
	if armour:
		if _spark_cd <= 0.0:
			_spark_cd = 0.12
			Effects.burst(self, at, Vector3.UP, Color(0.8, 0.95, 1.0), 6, 6.0, 0.25, 0.04)
			Sfx.play_at(self, "shield_hit", at, -4.0, 0.5)
	else:
		_flash = 0.08
		Effects.burst(self, at, Vector3.UP, Color(0.4, 0.85, 1.0), 6, 4.0, 0.35, 0.07)
	return _after_hit("armour" if armour else "hit")


## A bared weak point took `amount` (before WEAK_MULT).
func weak_hit(amount: float, at: Vector3) -> String:
	if not alive:
		return ""
	if not fighting:
		provoked.emit()
	feedback.record("weak point", amount * WEAK_MULT, health)
	health -= amount * WEAK_MULT
	_flash = 0.1
	Effects.burst(self, at, Vector3.UP, Color(0.5, 0.95, 1.0), 8, 5.0, 0.35, 0.07)
	return _after_hit("hit")


func _after_hit(res: String) -> String:
	_check_phase()
	if health <= 0.0:
		health = 0.0
		_die()
		return "kill"
	return res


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
			_slam_cd = minf(_slam_cd, 1.5)
		else:
			_mortar_cd = 0.8
		Sfx.play_at(self, "rime", global_position + Vector3.UP * 3.5, 10.0, 0.45)
		phase_changed.emit(phase)


func _on_plate_broken(_p: Node, i: int) -> void:
	Sfx.play_at(self, "rime", global_position + Vector3.UP * 3.5, 8.0, 0.7)
	if i < weak_points.size() and is_instance_valid(weak_points[i]):
		weak_points[i].bare(true)
	_sync_targets()
	print("APEX plate broken, %d left" % plates_left())
	if plates_left() == 0:
		_set_bare(true)
		Effects.burst(self, global_position + Vector3.UP * 3.0, Vector3.UP, Color(0.6, 0.9, 1.0), 40, 8.0, 0.9, 0.1, 9.8, 120.0)


func _die() -> void:
	alive = false
	fighting = false
	if _art:
		_art.death()
	remove_from_group("damageable")
	remove_from_group("hive_part")
	remove_from_group("boss")
	for n in plates + weak_points + waves + shells:
		if is_instance_valid(n):
			n.queue_free()
	plates.clear()
	weak_points.clear()
	waves.clear()
	shells.clear()
	var c := global_position + Vector3.UP * 3.0
	Effects.burst(self, c, Vector3.UP, Color(0.5, 0.9, 1.0), 60, 10.0, 1.2, 0.14, 9.8, 180.0)
	Effects.flash(self, c, Color(0.5, 0.85, 1.0), 8.0, 30.0, 0.8)
	Sfx.play_at(self, "rime", c, 12.0, 0.35)
	Sfx.play_at(self, "enemy_die", c, 8.0, 0.35)
	print("APEX boss down")
	died.emit(self)
	set_deferred("collision_layer", 0)
	_eye_mat.albedo_color = Color(0.05, 0.1, 0.15)
	_light.visible = false
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(_torso, "rotation:x", 0.9, 1.6).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	tw.tween_property(_torso, "position:y", 1.2, 1.6)
	tw.chain().tween_interval(20.0)
	tw.chain().tween_property(_visual, "position:y", -5.0, 6.0)
	tw.chain().tween_callback(queue_free)


# ---------------------------------------------------------------- parts

## An armour plate: frosted chitin over a weak point (in "hive_part" for the
## bot during the fight); breaks off and falls when it's done.
class Plate extends StaticBody3D:
	signal destroyed(p: Node)
	const Fx = preload("res://scripts/effects.gd")
	const Snd = preload("res://scripts/sfx.gd")
	var size := 0.55
	var max_health := 300.0
	var health := 300.0
	var alive := true
	var rest_scale := Vector3(1.15, 1.0, 0.6)
	var mat: Material
	var boss: Node
	var _mesh: MeshInstance3D

	func _ready() -> void:
		add_to_group("damageable")
		add_to_group("boss")
		collision_layer = 4
		collision_mask = 0
		health = max_health
		var cs := CollisionShape3D.new()
		var sh := SphereShape3D.new()
		sh.radius = size
		cs.shape = sh
		cs.position.y = size
		add_child(cs)
		_mesh = MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = size
		sm.height = size * 1.2
		sm.radial_segments = 8
		sm.rings = 4
		_mesh.mesh = sm
		_mesh.material_override = mat
		_mesh.position.y = size
		_mesh.scale = rest_scale
		add_child(_mesh)

	func is_alive() -> bool:
		return alive

	func take_damage(amount: float, _kind: String, _from: Vector3, hit_pos = null) -> String:
		if not alive:
			return ""
		if is_instance_valid(boss):
			boss.feedback.record("plate", amount, health, boss.plates.find(self))
		health -= amount
		if hit_pos is Vector3:
			Fx.burst(self, hit_pos, Vector3.UP, Color(0.8, 0.95, 1.0), 5, 4.0, 0.3, 0.05)
		if boss != null and is_instance_valid(boss) and not boss.fighting:
			boss.provoked.emit()
		if health > 0.0:
			_mesh.scale = rest_scale * (0.85 + 0.15 * health / max_health)
			return "hit"
		alive = false
		remove_from_group("damageable")
		remove_from_group("hive_part")
		remove_from_group("boss")
		var c := global_position + Vector3.UP * size
		Fx.burst(self, c, Vector3.UP, Color(0.75, 0.9, 1.0), 30, 8.0, 0.8, 0.1, 12.0, 180.0)
		Snd.play_at(self, "shield_break", c, 4.0, 0.5)
		destroyed.emit(self)
		# it falls off onto the ice and melts away
		collision_layer = 0
		var xf := global_transform
		var w := Fx.world(self)
		get_parent().remove_child(self)
		w.add_child(self)
		global_transform = xf
		var tw := create_tween()
		tw.tween_property(self, "global_position:y", global_position.y - 2.5, 0.6).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.tween_interval(4.0)
		tw.tween_property(_mesh, "scale", Vector3.ZERO, 1.5)
		tw.tween_callback(queue_free)
		return "kill"


## A weak point: a glowing core under a plate. Hidden and out of reach until
## its plate breaks; then it takes hits for the boss at WEAK_MULT.
class WeakPoint extends StaticBody3D:
	var rest_scale := Vector3.ONE
	var size := 0.35
	var boss: Node
	var alive := true
	var _mat: StandardMaterial3D
	var _mesh: MeshInstance3D
	var _cs: CollisionShape3D
	var _t := 0.0

	func _ready() -> void:
		collision_mask = 0
		_cs = CollisionShape3D.new()
		var sh := SphereShape3D.new()
		sh.radius = size
		_cs.shape = sh
		_cs.position.y = size
		add_child(_cs)
		_mat = StandardMaterial3D.new()
		_mat.albedo_color = Color(0.3, 0.8, 1.0)
		_mat.emission_enabled = true
		_mat.emission = Color(0.4, 0.9, 1.0)
		_mat.emission_energy_multiplier = 2.5
		_mesh = MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = size
		sm.height = size * 2.0
		sm.radial_segments = 10
		sm.rings = 5
		_mesh.mesh = sm
		_mesh.material_override = _mat
		_mesh.position.y = size
		_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_mesh)

	## Bared (shootable, glowing) or covered (no collider, hidden).
	func bare(on: bool) -> void:
		if _cs == null:
			_ready_later(on)
			return
		visible = on
		collision_layer = 4 if on else 0
		if on:
			add_to_group("damageable")
			add_to_group("boss")
		else:
			for g in ["damageable", "hive_part", "boss"]:
				if is_in_group(g):
					remove_from_group(g)

	func _ready_later(on: bool) -> void:
		await ready
		bare(on)

	func is_alive() -> bool:
		return alive and visible and boss != null and is_instance_valid(boss) and boss.alive

	func _process(delta: float) -> void:
		if not visible:
			return
		_t += delta
		var beat := pow(maxf(sin(_t * 3.0), 0.0), 4.0)
		_mat.emission_energy_multiplier = 2.5 + beat * 3.0
		_mesh.scale = rest_scale * (1.0 + beat * 0.12)

	func take_damage(amount: float, _kind: String, _from: Vector3, hit_pos = null) -> String:
		if not is_alive():
			return ""
		var at: Vector3 = hit_pos if hit_pos is Vector3 else global_position + Vector3.UP * size
		return boss.weak_hit(amount, at)


## A shockwave ring running out over the ice. Hits the player once if their
## feet are within WAVE_BAND of it and less than WAVE_HEIGHT over the ground.
class Shockwave extends Node3D:
	var boss: Node
	var player: Node3D
	var arena: Node
	var damage := 25.0
	var r := 1.5
	var hit := false
	var _mi: MeshInstance3D
	var _mat: StandardMaterial3D

	func _ready() -> void:
		_mat = StandardMaterial3D.new()
		_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_mat.albedo_color = Color(0.6, 0.9, 1.0, 0.75)
		_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		var tm := TorusMesh.new()
		tm.inner_radius = 0.92
		tm.outer_radius = 1.0
		tm.rings = 64
		tm.ring_segments = 6
		_mi = MeshInstance3D.new()
		_mi.mesh = tm
		_mi.material_override = _mat
		_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_mi)
		_apply()

	func _apply() -> void:
		_mi.scale = Vector3(r, 3.5, r)
		_mi.position.y = 0.2

	func _physics_process(delta: float) -> void:
		r += 10.0 * delta
		_apply()
		_mat.albedo_color.a = 0.75 * clampf(1.0 - (r - 22.0) / 8.0, 0.0, 1.0)
		if r > 30.0:
			queue_free()
			return
		if hit or player == null or not is_instance_valid(player) or not player.is_alive():
			return
		var pp: Vector3 = player.global_position
		var d := Vector2(pp.x - global_position.x, pp.z - global_position.z).length()
		if absf(d - r) > 0.9:
			return
		var ground: float = arena.height_at(pp.x, pp.z) if arena != null else global_position.y
		if pp.y - ground > 0.45:
			return   # jumped it
		hit = true
		if boss != null and is_instance_valid(boss):
			boss.ring_hits += 1
		player.take_damage(damage, "explosive", global_position)
		if player.has_method("apply_knockback"):
			var away := pp - global_position
			away.y = 0.0
			player.apply_knockback(away.normalized() * 8.0 + Vector3.UP * 5.0)


## A mortar shell: a glowing ring marks where it lands; it arcs over and
## bursts there, hurting the player inside `radius`.
class Shell extends Node3D:
	const Fx = preload("res://scripts/effects.gd")
	const Snd = preload("res://scripts/sfx.gd")
	var boss: Node
	var player: Node3D
	var target := Vector3.ZERO
	var flight := 1.7
	var radius := 3.5
	var damage := 30.0
	var _from := Vector3.ZERO
	var _t := 0.0
	var _mark: MeshInstance3D
	var _mark_mat: StandardMaterial3D
	var _ball: MeshInstance3D

	func launch(from: Vector3) -> void:
		_from = from
		global_position = from
		_ball = MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.35
		sm.height = 0.7
		sm.radial_segments = 8
		sm.rings = 4
		_ball.mesh = sm
		_ball.material_override = Fx.glow_mat(Color(0.5, 0.9, 1.0), 4.0)
		_ball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_ball)
		_mark_mat = StandardMaterial3D.new()
		_mark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_mark_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_mark_mat.albedo_color = Color(0.5, 0.85, 1.0, 0.0)
		var tm := TorusMesh.new()
		tm.inner_radius = radius - 0.2
		tm.outer_radius = radius
		tm.rings = 32
		tm.ring_segments = 4
		_mark = MeshInstance3D.new()
		_mark.mesh = tm
		_mark.material_override = _mark_mat
		_mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_mark.top_level = true
		add_child(_mark)
		_mark.global_position = target + Vector3.UP * 0.08
		_mark.scale = Vector3(1.0, 0.2, 1.0)

	func _physics_process(delta: float) -> void:
		_t += delta
		var k := clampf(_t / flight, 0.0, 1.0)
		var p := _from.lerp(target, k)
		p.y += sin(k * PI) * 12.0
		_ball.global_position = p
		_mark_mat.albedo_color.a = 0.3 + 0.5 * k + 0.2 * sin(_t * 20.0)
		if k < 1.0:
			return
		Fx.flash(self, target + Vector3.UP * 0.6, Color(0.5, 0.85, 1.0), 8.0, radius * 3.0, 0.4)
		Fx.burst(self, target, Vector3.UP, Color(0.75, 0.92, 1.0), 26, 10.0, 0.7, 0.08, 14.0, 80.0)
		Fx.smoke(self, target + Vector3.UP * 0.4, 10, 1.0, 1.4)
		Snd.play_at(self, "explosion", target, 3.0, 0.8)
		if player != null and is_instance_valid(player) and player.is_alive():
			var d := (player.global_position + Vector3.UP * 0.8).distance_to(target)
			if d < radius + 0.5:
				var f := clampf(1.0 - d / (radius + 0.5), 0.0, 1.0)
				player.take_damage(damage * (0.35 + 0.65 * f), "explosive", target)
				if player.has_method("apply_knockback"):
					player.apply_knockback((player.global_position - target).normalized() * 7.0 * f)
		queue_free()
