extends CharacterBody3D
## The Thorn Colossus, the Hulk's last boss (design doc "The Hulk"): a
## four-legged giant, its belly ten metres up, walking a slow circle round the
## reactor heart it grew out of. campaign/finale.gd runs the fight round it.
##
## - Knees: each leg's knee is a glowing weak point (the only thing that hurts
##   it while it walks). A broken leg drags; with all four broken it topples
##   (`toppled`).
## - Shield: down, it raises a shield fed by pylons round the chamber
##   (Membranes.Pylon, the gates' pylons). Burst them all and it is open
##   (`exposed`), but it starts to regenerate: the bar climbs back while the
##   finale's holdout runs at the heart. Shooting its body knocks it back, and
##   every wave the heart holds surges through it (surge()). At each quarter
##   it regains it hatches a pair of stalkers.
## - The heart's overload, at the end of the holdout, kills it (overload()).
## - While it walks it spits acid globs at the player (the Brood Mother's,
##   leaving burning pools), drops stalker pairs from its belly, and each foot
##   it plants stomps the ground round it.
##
## It doesn't use the navmesh or chase: it walks its circle (path_r round
## `home`), so the fight is about where you stand. Same interface as the
## Brood Mother for apex.gd-style owners and the HUD's boss bar:
## boss_name, PHASES, health_frac(), armoured(), status_text(), engage(),
## reset_fight(), died / spawned / provoked / phase_changed.

signal died(boss: Node)
signal spawned(e: Node)
signal provoked
signal phase_changed(phase: int)
## All four knees broken: it falls and raises its shield.
signal toppled
signal foot_planted(at: Vector3, strength: float)
## Every shield pylon down: open, and regenerating.
signal exposed

const EnemyScript = preload("res://scripts/enemy.gd")
const EnemyFactory = preload("res://scripts/enemy_factory.gd")
const Effects = preload("res://scripts/effects.gd")
const Sfx = preload("res://scripts/sfx.gd")
const Shaders = preload("res://scripts/shaders.gd")
const Difficulty = preload("res://scripts/difficulty.gd")
const BroodMother = preload("res://scripts/campaign/bosses/brood_mother.gd")
const Membranes = preload("res://scripts/campaign/membranes.gd")

const BOSS_NAME := "THE THORN COLOSSUS"
const KNEE_HP := 300.0
const PYLON_HP := 380.0
## Bar markers: it falls at 50%, its shield breaks at 25%.
const PHASES := [0.5, 0.25]
const WALK_SPEED := 1.6
## Its belly's height standing and lying down.
const BODY_Y := 10.0
const DOWN_Y := 3.4
## Hips and resting feet, local to the root (-z is its front).
const HIPS := [Vector3(-2.6, 0, -3.2), Vector3(2.6, 0, -3.2), Vector3(-2.8, 0, 3.4), Vector3(2.8, 0, 3.4)]
const FEET := [Vector3(-9.5, 0, -8.0), Vector3(9.5, 0, -8.0), Vector3(-10.0, 0, 8.0), Vector3(10.0, 0, 8.0)]
## Feet step in diagonal pairs.
const PAIR := [3, 2, 1, 0]
const STEP_DIST := 3.6
const STEP_TIME := 0.8
const STOMP_R := 4.5
const STOMP_DAMAGE := 26.0
const SPIT_EVERY := 5.5
const SPIT_RANGE := 70.0
const POOLS_MAX := 5
const POOL_DPS := 14.0
const DROP_EVERY := 16.0
const DROP_MAX := 4
## Regeneration once exposed: from REGEN_START it gains REGEN_RATE a second
## (to REGEN_CAP); REGEN_HP of damage takes off the whole bar.
const REGEN_START := 0.08
const REGEN_RATE := 0.003
const REGEN_CAP := 0.97
const REGEN_HP := 2500.0
const SURGE := 0.1

const ApexSkin = preload("res://scripts/thorn/apex_skin.gd")
const Feedback = preload("res://scripts/campaign/bosses/feedback.gd")
var feedback := Feedback.new()
var boss_name := BOSS_NAME
var player: Node3D
var arena: Node
## The heart: it walks a circle of path_r round it.
var home := Vector3.ZERO
var home_yaw := 0.0
var arena_r := 40.0
var path_r := 32.0
## Where on its circle it starts (radians; 0 is +z of home).
var start_ang := 0.0
var tier := 1
## Where its shield pylons grow (finale.gd passes the zone's spots).
var pylon_spots: Array = []
var dmg_mult := 1.0
var alive := true
var fighting := false
## walk / toppled / exposed / dead
var mode := "walk"
var phase := 0
## The bot's aim height over global_position (it shoots the body once open).
var size := BODY_Y
var knees: Array = []
var pylons: Array = []
var brood: Array = []
var pools: Array = []
var regen := 0.0
## Counters for tests.
var spits := 0
var drops := 0
var stomps := 0

var _ang := 0.0
var _start_ang := 0.0
var _body_y := BODY_Y
var _feet: Array = []      # planted world positions
var _step: Array = []      # -1 planted, else 0..1 through a step
var _from: Array = []
var _to: Array = []
var _leg_meshes: Array = []   # [[upper, lower, claw], ...]
var _broken: Array = [false, false, false, false]
var _art: ApexSkin
var _visual: Node3D
var _body: Node3D
var _skin: ShaderMaterial
var _plate_mat: ShaderMaterial
var _dark: ShaderMaterial
var _eye_mat: StandardMaterial3D
var _shield: MeshInstance3D
var _beams: Array = []
var _light: OmniLight3D
var _cs: CollisionShape3D
var _spit_cd := 3.0
var _drop_cd := 6.0
var _flash := 0.0
var _spark_cd := 0.0
var _t := 0.0
var _regen_q := 0


func _ready() -> void:
	add_to_group("damageable")
	add_to_group("boss")
	collision_layer = 4
	collision_mask = 0
	dmg_mult = Difficulty.v("dmg") * (1.0 + 0.15 * (tier - 1))
	_cs = CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(6.0, 4.6, 12.5)
	_cs.shape = box
	_cs.position = Vector3(0, BODY_Y + 0.6, 0.4)
	add_child(_cs)
	_build_visual()
	_start_ang = start_ang
	_ang = _start_ang
	_place()
	_plant_feet()
	_grow_knees()
	_animate(1.0)
	_animate.call_deferred(1.0)   # legs and knees posed before it ever moves


func is_alive() -> bool:
	return alive


func knees_left() -> int:
	return knees.filter(func(k): return is_instance_valid(k) and k.alive).size()


func pylons_left() -> int:
	return pylons.filter(func(p): return is_instance_valid(p) and p.alive).size()


func live_pylons() -> Array:
	return pylons.filter(func(p): return is_instance_valid(p) and p.alive)


## The body takes no damage until the shield is down.
func armoured() -> bool:
	return mode != "exposed"


## Destroyed parts leave the tree. They still count towards the original
## phase budget, otherwise each deletion makes the bar jump back to full.
func hud_parts() -> Array:
	return knees if mode == "walk" else pylons


func health_frac() -> float:
	if mode == "exposed":
		return regen
	var parts := hud_parts()
	var fill := 0.0
	for part in parts:
		if is_instance_valid(part) and part.alive:
			fill += clampf(part.health / part.max_health, 0, 1)
	fill /= maxi(parts.size(), 1)
	return 0.5 + 0.5 * fill if mode == "walk" else 0.25 + 0.25 * fill


func hud_value() -> String:
	return "%d%% %s" % [ceili(health_frac() * 100), "REGEN" if mode == "exposed" else "REMAINING"]


func status_text() -> String:
	match mode:
		"walk":
			return "ARMOURED  ·  break its knees (%d left)" % knees_left()
		"toppled":
			return "SHIELDED  ·  destroy the shield pylons (%d left)" % pylons_left()
		"exposed":
			return "REGENERATING %d%%  ·  hold the heart" % int(regen * 100.0)
	return ""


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


## A great Thorn walker: a long armoured body hung between four stilt legs,
## a low head full of eyes, a crown of thorns down its back and the heart's
## light leaking through its seams. ~70 meshes, one light.
func _build_visual() -> void:
	EnemyScript._ensure_meshes()
	var glow := Color(1.0, 0.25, 0.6)
	_skin = Shaders.enemy_skin(Color(0.26, 0.1, 0.17), glow, 1.1)
	_skin.set_shader_parameter("pulse_speed", 0.9)
	_plate_mat = Shaders.enemy_skin(Color(0.1, 0.085, 0.08), Color(1.0, 0.4, 0.2), 0.15)
	_dark = Shaders.enemy_skin(Color(0.06, 0.04, 0.05), glow, 0.4)
	_eye_mat = StandardMaterial3D.new()
	_eye_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_eye_mat.albedo_color = Color(1.0, 0.6, 0.15) * 3.0
	_visual = Node3D.new()
	add_child(_visual)
	_body = Node3D.new()
	_body.position.y = BODY_Y
	_visual.add_child(_body)
	_art = ApexSkin.mount(_visual, "colossus", _body)
	if not _art:
		_build_procedural()
	# the shield (toppled, while its pylons stand)
	_shield = MeshInstance3D.new()
	var ss := SphereMesh.new()
	ss.radius = 1.0
	ss.height = 2.0
	ss.radial_segments = 32
	ss.rings = 16
	_shield.mesh = ss
	var smat := StandardMaterial3D.new()
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smat.albedo_color = Color(1.0, 0.35, 0.75, 0.14)
	smat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_shield.material_override = smat
	_shield.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shield.scale = Vector3(9.0, 6.0, 12.0)
	_shield.visible = false
	_visual.add_child(_shield)
	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.45, 0.5)
	_light.light_energy = 2.0
	_light.omni_range = 18.0
	_light.position = Vector3(0, BODY_Y - 2.0, 0)
	_light.distance_fade_enabled = true
	_light.distance_fade_begin = 120.0
	_light.distance_fade_length = 30.0
	_visual.add_child(_light)


func _build_procedural() -> void:
	var sph: Mesh = EnemyScript.M_SPH
	var cone: Mesh = EnemyScript.M_CONE
	var b := _body
	# thorax, abdomen, head
	_part(b, sph, _skin, Vector3(0, 0.4, -1.6), Vector3(6.0, 4.4, 7.0))
	_part(b, sph, _skin, Vector3(0, 0.9, 3.6), Vector3(6.8, 5.2, 8.0), Vector3(-0.15, 0, 0))
	_part(b, sph, _skin, Vector3(0, -0.3, -6.0), Vector3(3.0, 2.4, 3.4), Vector3(0.3, 0, 0))
	for row in 3:
		for s in [-1.0, 1.0]:
			_part(b, sph, _eye_mat, Vector3(s * (0.55 + 0.3 * row), 0.4 - row * 0.4, -7.45 + row * 0.2), Vector3.ONE * (0.34 - row * 0.06), Vector3.ZERO, false)
	for s in [-1.0, 1.0]:
		_part(b, cone, _dark, Vector3(s * 0.9, -1.2, -7.6), Vector3(0.45, 2.4, 0.45), Vector3(PI * 0.6, 0, s * 0.3))
		_part(b, cone, _dark, Vector3(s * 1.1, 1.0, -5.4), Vector3(0.4, 2.2, 0.4), Vector3(-0.8, 0, s * 0.5))
	# plates and the thorn crown down its back
	var plate_z := [-4.2, -2.0, 0.4, 2.6, 4.8, 6.8]
	for i in plate_z.size():
		var z: float = plate_z[i]
		var top := 2.6 if z < 0.0 else 3.3 - absf(z - 3.0) * 0.18
		var w := 5.2 if z < 0.0 else 6.4 - absf(z - 3.6) * 0.4
		_part(b, sph, _plate_mat, Vector3(0, top, z), Vector3(w, 1.1, 2.9), Vector3(0.18, 0, 0))
		var h := 2.6 + 1.6 * sin(float(i) / plate_z.size() * PI)
		_part(b, cone, _dark, Vector3(0, top + h * 0.45, z + 0.3), Vector3(0.5, h, 0.5), Vector3(-0.4, 0, 0))
		for s in [-1.0, 1.0]:
			_part(b, cone, _dark, Vector3(s * w * 0.36, top + 0.3, z), Vector3(0.3, 1.6, 0.3), Vector3(-0.3, 0, s * 0.9))
	# seams the heart's light leaks through
	for s in [-1.0, 1.0]:
		_part(b, EnemyScript.M_BOX, _eye_mat, Vector3(s * 3.1, 0.4, 2.0), Vector3(0.1, 0.16, 8.0), Vector3.ZERO, false)
	_part(b, cone, _dark, Vector3(0, 0.2, 8.6), Vector3(1.0, 3.4, 1.0), Vector3(-PI * 0.6, 0, 0))
	# legs: an upper and a lower segment and a claw, posed every frame
	var leg_box := EnemyScript.M_CAP
	for i in 4:
		var up := _part(_visual, leg_box, _dark, Vector3.ZERO, Vector3.ONE)
		var lo := _part(_visual, leg_box, _skin, Vector3.ZERO, Vector3.ONE)
		var claw := _part(_visual, cone, _dark, Vector3.ZERO, Vector3.ONE)
		_leg_meshes.append([up, lo, claw])


## Knee weak points, one per leg (the legs' knees, posed every frame).
func _grow_knees() -> void:
	for k in knees:
		if is_instance_valid(k):
			k.queue_free()
	knees.clear()
	var hp := KNEE_HP * (1.0 + 0.25 * (tier - 1)) * Difficulty.v("hp")
	for i in 4:
		var k := Knee.new()
		k.max_health = hp
		k.name = "Knee%d" % i
		k.leg = i
		k.destroyed.connect(_on_knee_destroyed)
		add_child(k)
		if _art:
			k._mat = _art.fit(k._mesh, "Knee%d" % i)
		knees.append(k)
	_broken = [false, false, false, false]


func _ground(p: Vector3) -> Vector3:
	return Vector3(p.x, arena.height_at(p.x, p.z) if arena != null else p.y, p.z)


## On its circle at _ang, facing along it.
func _place() -> void:
	var p := home + Vector3(sin(_ang), 0, cos(_ang)) * path_r
	global_position = _ground(p)
	var tangent := Vector3(cos(_ang), 0, -sin(_ang))   # the way _ang grows
	rotation = Vector3(0, atan2(-tangent.x, -tangent.z), 0)


func _plant_feet() -> void:
	_feet.clear()
	_step.clear()
	_from.clear()
	_to.clear()
	for i in 4:
		var f := _ground(global_transform * (FEET[i] as Vector3))
		_feet.append(f)
		_step.append(-1.0)
		_from.append(f)
		_to.append(f)


# ---------------------------------------------------------------- fight

func engage() -> void:
	if fighting or not alive:
		return
	fighting = true
	_spit_cd = 3.0
	_drop_cd = 10.0 if Difficulty.level in ["easy", "normal"] else 6.0
	Sfx.play_at(self, "colossus", global_position + Vector3.UP * BODY_Y, 14.0, 0.35)
	print("COLOSSUS engaged")


## Back to how it started: on its feet, four knees, no shield or pylons.
func reset_fight() -> void:
	feedback = Feedback.new()
	if not alive:
		return
	if _art:
		_art.reset()
	fighting = false
	mode = "walk"
	phase = 0
	regen = 0.0
	_regen_q = 0
	spits = 0
	drops = 0
	stomps = 0
	_body_y = BODY_Y
	_body.rotation = Vector3.ZERO
	_body.position.y = BODY_Y
	_cs.position.y = BODY_Y + 0.6
	size = BODY_Y
	_shield.visible = false
	if is_in_group("hive_part"):
		remove_from_group("hive_part")
	_clear_pylons()
	_clear_brood()
	for p in pools:
		if is_instance_valid(p):
			p.queue_free()
	pools.clear()
	_ang = _start_ang
	_place()
	_plant_feet()
	_grow_knees()


func _clear_pylons() -> void:
	for p in pylons:
		if is_instance_valid(p):
			p.queue_free()
	pylons.clear()
	for bm in _beams:
		if is_instance_valid(bm):
			bm.queue_free()
	_beams.clear()


func _clear_brood() -> void:
	for e in brood:
		if is_instance_valid(e):
			e.remove_from_group("enemy")
			e.remove_from_group("aware")
			e.queue_free()
	brood.clear()


func _player_ok() -> bool:
	return player != null and is_instance_valid(player) and player.is_alive()


func _physics_process(delta: float) -> void:
	feedback.tick(delta)
	if not alive:
		return
	if not fighting and player != null and is_instance_valid(player) \
			and player.global_position.distance_squared_to(global_position) > 160.0 * 160.0:
		return   # nobody near: not worth animating
	_t += delta
	_flash = maxf(_flash - delta, 0.0)
	_spark_cd -= delta
	brood = brood.filter(func(e): return is_instance_valid(e) and e.alive)
	pools = pools.filter(func(p): return is_instance_valid(p))
	match mode:
		"walk":
			if fighting:
				_walk(delta)
				if _player_ok():
					_attack(delta)
		"toppled":
			if fighting and _player_ok():
				_spit_cd -= delta
				if _spit_cd <= 0.0:
					_spit_cd = SPIT_EVERY * 1.6
					_spit(player.global_position)
		"exposed":
			if fighting:
				_regenerate(delta)
	_animate(delta)


func _walk(delta: float) -> void:
	var lame := _broken.count(true)
	var speed := WALK_SPEED * (1.0 - 0.18 * lame)
	_ang += speed * delta / path_r
	_place()
	var fwd := -global_transform.basis.z
	for i in 4:
		if float(_step[i]) >= 0.0:
			continue
		var want := _ground(global_transform * (FEET[i] as Vector3))
		if Vector2(want.x - _feet[i].x, want.z - _feet[i].z).length() > STEP_DIST and float(_step[PAIR[i]]) < 0.0:
			# step: a broken leg drags, short and slow
			_step[i] = 0.0
			_from[i] = _feet[i]
			_to[i] = _ground(want + fwd * STEP_DIST * (0.2 if _broken[i] else 0.6))
	for i in 4:
		var s: float = _step[i]
		if s < 0.0:
			continue
		s += delta / (STEP_TIME * (1.6 if _broken[i] else 1.0))
		if s >= 1.0:
			_step[i] = -1.0
			_feet[i] = _to[i]
			_stomp(_feet[i], 0.5 if _broken[i] else 1.0)
		else:
			_step[i] = s
			var f: Vector3 = (_from[i] as Vector3).lerp(_to[i], s)
			f.y += sin(s * PI) * (0.8 if _broken[i] else 3.0)
			_feet[i] = f


func _attack(delta: float) -> void:
	_spit_cd -= delta
	_drop_cd -= delta
	var pp: Vector3 = player.global_position
	if _spit_cd <= 0.0 and pp.distance_to(global_position) < SPIT_RANGE and pools.size() < POOLS_MAX:
		_spit_cd = SPIT_EVERY
		_spit(pp)
	if _drop_cd <= 0.0:
		_drop_cd = DROP_EVERY
		var limit := 2 if Difficulty.level in ["easy", "normal"] else DROP_MAX
		if brood.size() + 2 <= limit:
			_drop()


## A foot comes down: dust, a thud, and the player close by is knocked down.
func _stomp(at: Vector3, strength: float) -> void:
	stomps += 1
	foot_planted.emit(at, strength)
	Effects.burst(self, at + Vector3.UP * 0.3, Vector3.UP, Color(0.3, 0.26, 0.24), int(14 * strength), 6.0, 0.7, 0.14, 12.0, 80.0)
	Sfx.play_at(self, "explosion", at, -6.0 + 4.0 * strength, 0.4)
	if not _player_ok():
		return
	var pp: Vector3 = player.global_position
	var d := Vector2(pp.x - at.x, pp.z - at.z).length()
	if player.has_method("add_shake"):
		player.add_shake(clampf((1.0 - d / 30.0) * 0.5 * strength, 0.0, 0.6))
	if d < STOMP_R and absf(pp.y - at.y) < 3.0:
		player.take_damage(STOMP_DAMAGE * dmg_mult * strength, "melee", at)
		if player.has_method("apply_knockback"):
			var away := pp - at
			away.y = 0.0
			player.apply_knockback(away.normalized() * 11.0 + Vector3.UP * 5.0)


func _mouth() -> Vector3:
	return _body.global_transform * Vector3(0, -0.8, -7.8)


func _spit(target: Vector3) -> void:
	if _art:
		_art.spit()
	spits += 1
	var g := BroodMother.Glob.new()
	g.boss = self
	var mouth := _mouth()
	get_parent().add_child(g)
	g.global_position = mouth
	var aim := target
	if player is CharacterBody3D:
		aim += (player as CharacterBody3D).velocity * Vector3(0.7, 0.0, 0.7)
	var t := clampf(mouth.distance_to(aim) / 20.0, 0.8, 2.2)
	var v := (aim - mouth) / t
	v.y = (aim.y - mouth.y) / t + 0.5 * BroodMother.Glob.GRAV * t
	g.vel = v
	Sfx.play_at(self, "screech", mouth, 6.0, 0.4)


## A glob landed (BroodMother.Glob calls this): a burning pool there.
func make_pool(at: Vector3) -> void:
	var p := BroodMother.AcidPool.new()
	p.dps = POOL_DPS * dmg_mult
	p.player = player
	get_parent().add_child(p)
	p.global_position = _ground(at) + Vector3.UP * 0.04
	pools.append(p)


## Two stalkers dropped from its belly.
func _drop() -> void:
	var c := global_position
	Effects.burst(self, c + Vector3.UP * (_body_y - 2.0), Vector3.DOWN, Color(0.7, 1.0, 0.3), 20, 5.0, 0.8, 0.1, 9.8, 60.0)
	Sfx.play_at(self, "screech", c + Vector3.UP * 4.0, 4.0, 1.2)
	for i in 2:
		var at := _ground(c + global_transform.basis.x * (i * 3.0 - 1.5))
		var e := EnemyFactory.create("stalker", 1 + (tier - 1) * 2)
		e.player = player
		e.aware = true
		e.awareness = "combat"
		e.leash = 90.0
		e.leash_home = home
		e.post = at
		get_parent().add_child(e)
		e.global_position = at + Vector3.UP * 0.3
		e.known_pos = player.global_position if _player_ok() else home
		brood.append(e)
		drops += 1
		spawned.emit(e)


## Exposed: the bar climbs back; each quarter regained hatches a pair.
func _regenerate(delta: float) -> void:
	regen = minf(regen + REGEN_RATE * delta, REGEN_CAP)
	var q := int(regen * 4.0)
	if q > _regen_q:
		_regen_q = q
		Sfx.play_at(self, "colossus", global_position + Vector3.UP * 4.0, 10.0, 0.5)
		print("COLOSSUS regenerating: %d%%" % int(regen * 100.0))
		if q < 4 and brood.size() + 2 <= DROP_MAX:
			_drop()


## The heart held a wave: the surge burns it back.
func surge() -> void:
	if mode != "exposed":
		return
	regen = maxf(regen - SURGE, 0.02)
	_regen_q = int(regen * 4.0)
	_flash = 0.3
	Effects.burst(self, global_position + Vector3.UP * size, Vector3.UP, Color(1.0, 0.5, 0.8), 40, 9.0, 0.9, 0.12, 6.0, 180.0)


# ---------------------------------------------------------------- phases

func _on_knee_destroyed(k: Node) -> void:
	_broken[int(k.leg)] = true
	# Breaking a leg interrupts attacks. A clean topple gives the player
	# time for a shield recharge before the first shot at the pylons.
	if Difficulty.level in ["easy", "normal"]:
		_spit_cd = maxf(_spit_cd, 7.0 if knees_left() == 0 else 3.0)
		_drop_cd = maxf(_drop_cd, 5.0)
	Sfx.play_at(self, "colossus", global_position + Vector3.UP * BODY_Y, 12.0, 0.6)
	print("COLOSSUS knee broken, %d left" % knees_left())
	if player != null and is_instance_valid(player) and knees_left() > 0:
		player.notify("KNEE BROKEN  ·  %d LEFT" % knees_left())
	if knees_left() == 0:
		_topple()


## Down: it falls, raises its shield and grows the pylons that feed it.
func _topple() -> void:
	mode = "toppled"
	phase = 1
	_body_y = DOWN_Y
	size = DOWN_Y
	_cs.position.y = DOWN_Y + 0.6
	var c := global_position + Vector3.UP * 2.0
	Effects.burst(self, c, Vector3.UP, Color(0.35, 0.3, 0.25), 60, 12.0, 1.4, 0.3, 9.8, 180.0)
	Sfx.play_at(self, "explosion", c, 10.0, 0.35)
	if player != null and is_instance_valid(player) and player.has_method("add_shake"):
		player.add_shake(0.8)
	for i in 4:
		# legs splay out flat
		var f := _ground(global_transform * ((FEET[i] as Vector3) * 1.2))
		_feet[i] = f
		_step[i] = -1.0
	_clear_brood()
	_shield.visible = true
	var hp := PYLON_HP * (1.0 + 0.25 * (tier - 1)) * Difficulty.v("hp")
	for spot in pylon_spots:
		var py := Membranes.Pylon.new()
		py.max_health = hp
		py.name = "ShieldPylon%d" % pylons.size()
		get_parent().add_child(py)
		py.global_position = _ground(spot)
		py.set_shielded(false)
		py.destroyed.connect(_on_pylon_destroyed)
		py.damaged.connect(_pylon_hit.bind(pylons.size()))
		pylons.append(py)
		var beam := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.12
		cm.bottom_radius = 0.12
		cm.height = 1.0
		cm.radial_segments = 6
		cm.rings = 1
		beam.mesh = cm
		beam.material_override = Effects.glow_mat(Color(1.0, 0.3, 0.75), 2.5)
		beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		get_parent().add_child(beam)
		var from: Vector3 = py.global_position + Vector3.UP * py.size
		var to := global_position + Vector3.UP * (DOWN_Y + 2.0)
		var y := to - from
		var x := y.cross(Vector3.UP).normalized()
		beam.global_transform = Transform3D(Basis(x, y, x.cross(y).normalized()), (from + to) * 0.5)
		py.set_meta(&"beam", beam)
		_beams.append(beam)
	print("COLOSSUS TOPPLED: %d shield pylons" % pylons.size())
	phase_changed.emit(1)
	toppled.emit()


func _pylon_hit(amount: float, hp: float, i: int) -> void:
	feedback.record("pylon", amount, hp, i)


func _on_pylon_destroyed(py: Node) -> void:
	var beam = py.get_meta(&"beam", null)
	if beam != null and is_instance_valid(beam):
		beam.queue_free()
	print("COLOSSUS shield pylon down, %d left" % pylons_left())
	Sfx.play_at(self, "colossus", global_position + Vector3.UP * 4.0, 8.0, 0.7)
	if pylons_left() > 0:
		if player != null and is_instance_valid(player):
			player.notify("SHIELD PYLON DOWN  ·  %d LEFT" % pylons_left())
		return
	mode = "exposed"
	phase = 2
	regen = REGEN_START
	_regen_q = 0
	_shield.visible = false
	# not a bot target: shooting it only knocks the bar back, and the bot's
	# job now is the overload switch and the waves
	Effects.burst(self, global_position + Vector3.UP * 5.0, Vector3.UP, Color(1.0, 0.45, 0.75), 50, 9.0, 1.0, 0.12, 9.8, 180.0)
	print("COLOSSUS EXPOSED")
	phase_changed.emit(2)
	exposed.emit()


## The heart overloads: it burns out where it lies.
func overload() -> void:
	if not alive:
		return
	alive = false
	fighting = false
	if _art:
		_art.death()
	mode = "dead"
	remove_from_group("damageable")
	remove_from_group("hive_part")
	remove_from_group("boss")
	for k in knees:
		if is_instance_valid(k):
			k.queue_free()
	knees.clear()
	_clear_pylons()
	for e in brood:
		if is_instance_valid(e) and e.alive:
			e.take_damage(1e6, "explosive", global_position, null)
	brood.clear()
	var c := global_position + Vector3.UP * 4.0
	Effects.burst(self, c, Vector3.UP, Color(1.0, 0.5, 0.8), 90, 14.0, 1.6, 0.2, 6.0, 180.0)
	Effects.flash(self, c, Color(1.0, 0.5, 0.8), 12.0, 60.0, 1.2)
	Sfx.play_at(self, "colossus", c, 14.0, 0.3)
	Sfx.play_at(self, "explosion", c, 10.0, 0.5)
	print("COLOSSUS DOWN")
	set_deferred("collision_layer", 0)
	_eye_mat.albedo_color = Color(0.25, 0.08, 0.04)
	_skin.set_shader_parameter("glow_amount", 0.0)
	_light.visible = false
	_shield.visible = false
	died.emit(self)
	var tw := create_tween()
	tw.tween_property(_body, "position:y", 1.6, 2.0).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	tw.tween_interval(30.0)
	tw.tween_property(_visual, "position:y", -8.0, 8.0)
	tw.tween_callback(queue_free)


# ---------------------------------------------------------------- pose

func _animate(delta: float) -> void:
	var breathe := sin(_t * 1.1)
	var lame := _broken.count(true)
	var want_y := _body_y + breathe * 0.12
	if mode == "walk":
		want_y -= lame * 0.6
	_body.position.y = lerpf(_body.position.y, want_y, minf(2.5 * delta, 1.0))
	# lean toward broken legs; lying down, a roll to one side
	var roll := 0.0
	var pitch := 0.0
	for i in 4:
		if _broken[i]:
			roll += (0.05 if (HIPS[i] as Vector3).x < 0.0 else -0.05)
			pitch += (-0.04 if (HIPS[i] as Vector3).z < 0.0 else 0.04)
	if mode == "toppled" or mode == "exposed":
		roll = 0.16
		pitch = 0.05
	_body.rotation.z = lerpf(_body.rotation.z, roll, minf(2.0 * delta, 1.0))
	_body.rotation.x = lerpf(_body.rotation.x, pitch, minf(2.0 * delta, 1.0))
	_cs.position.y = _body.position.y + 0.6
	var down := _body.position.y < 6.0
	for i in 4:
		var hip: Vector3 = _body.global_transform * ((HIPS[i] as Vector3) + Vector3(0, -0.6, 0))
		var foot: Vector3 = _feet[i]
		var out := foot - hip
		out.y = 0.0
		out = out.normalized() if out.length_squared() > 0.01 else global_transform.basis.x
		# spider knees ride high over the hip; lying down they fold low
		var knee := hip.lerp(foot, 0.38) + out * 1.2 + Vector3.UP * (1.2 if down else 4.5)
		if _broken[i]:
			knee += Vector3.DOWN * 2.0
		if _art:
			_art.leg(i, hip, knee, foot + Vector3.UP * 1.2)
		else:
			var m: Array = _leg_meshes[i]
			_seg(m[0], hip, knee, 1.3)
			_seg(m[1], knee, foot + Vector3.UP * 1.2, 0.9)
			_seg(m[2], foot + Vector3.UP * 1.6, foot - Vector3.UP * 0.2, 0.7)
		if i < knees.size() and is_instance_valid(knees[i]):
			knees[i].global_position = knee - Vector3.UP * float(knees[i].size)
	var beat := pow(maxf(sin(_t * 1.8), 0.0), 6.0)
	if _art:
		_art.colossus(delta, mode == "exposed", _flash, beat, regen)
	_skin.set_shader_parameter("flash", _flash * 4.0)
	_skin.set_shader_parameter("glow_amount", 1.1 + (1.2 if mode == "exposed" else 0.0) + beat * 0.6)
	if mode == "exposed":
		_plate_mat.set_shader_parameter("glow_amount", 1.2 + regen)
	else:
		_plate_mat.set_shader_parameter("glow_amount", 0.15)
	_light.position.y = _body.position.y - 2.0
	_light.light_energy = 2.0 + beat * 1.5 + (2.0 if mode == "exposed" else 0.0)
	_shield.position = Vector3(0, _body.position.y + 0.5, 0.5)
	if _shield.visible:
		var s := 1.0 + 0.02 * sin(_t * 4.0)
		_shield.scale = Vector3(9.0, 6.0, 12.0) * s


## Pose a capsule (2 m long at scale 1) between two points.
func _seg(mi: MeshInstance3D, a: Vector3, b: Vector3, w: float) -> void:
	var y := b - a
	var l := y.length()
	if l < 0.01:
		return
	var yn := y / l
	var x := yn.cross(Vector3.UP if absf(yn.y) < 0.95 else Vector3.RIGHT).normalized()
	var z := x.cross(yn).normalized()
	mi.global_transform = Transform3D(Basis(x * w, yn * (l * 0.5), z * w), (a + b) * 0.5)


# ---------------------------------------------------------------- damage

func take_damage(amount: float, _kind: String, _from: Vector3, hit_pos = null) -> String:
	if not alive:
		return ""
	if not fighting:
		provoked.emit()
	var at: Vector3 = hit_pos if hit_pos is Vector3 else global_position + Vector3.UP * size
	if mode != "exposed":
		feedback.record("blocked", 0)
		if _spark_cd <= 0.0:
			_spark_cd = 0.12
			Effects.burst(self, at, Vector3.UP, Color(1.0, 0.9, 0.6) if mode == "walk" else Color(1.0, 0.5, 0.85), 6, 6.0, 0.25, 0.04)
			Sfx.play_at(self, "shield_hit", at, -4.0, 0.5)
		return "armour"
	var before := regen
	regen = maxf(regen - amount / (REGEN_HP * Difficulty.v("hp")), 0.02)
	feedback.record("regen", (before - regen) * 100)
	_regen_q = mini(_regen_q, int(regen * 4.0))
	_flash = 0.08
	Effects.burst(self, at, Vector3.UP, Color(1.0, 0.35, 0.6), 6, 4.0, 0.35, 0.07)
	return "hit"


# ---------------------------------------------------------------- parts

## A knee: a swollen, glowing joint, the only thing that hurts it standing.
## In the "hive_part" group so the bot shoots it.
class Knee extends StaticBody3D:
	signal destroyed(k: Node)
	const Fx = preload("res://scripts/effects.gd")
	const Snd = preload("res://scripts/sfx.gd")
	var size := 1.15
	var leg := 0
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
		_mat.albedo_color = Color(0.6, 0.2, 0.3)
		_mat.emission_enabled = true
		_mat.emission = Color(1.0, 0.55, 0.2)
		_mat.emission_energy_multiplier = 2.0
		_mat.roughness = 0.25
		_mat.rim_enabled = true
		_mat.rim = 0.7
		_mesh = MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = size
		sm.height = size * 2.0
		sm.radial_segments = 16
		sm.rings = 8
		_mesh.mesh = sm
		_mesh.material_override = _mat
		_mesh.position.y = size
		_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_mesh)
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.55, 0.2)
		l.light_energy = 1.0
		l.omni_range = 5.0
		l.position.y = size
		add_child(l)

	func is_alive() -> bool:
		return alive

	func _process(delta: float) -> void:
		if not alive:
			return
		_t += delta
		_flash = maxf(_flash - delta, 0.0)
		var beat := pow(maxf(sin(_t * 3.0), 0.0), 4.0)
		_mesh.scale = Vector3.ONE * (1.0 + beat * 0.08)
		_mat.emission_energy_multiplier = 1.8 + beat * 2.0 + (6.0 if _flash > 0.0 else 0.0)

	func take_damage(amount: float, _kind: String, _from: Vector3, hit_pos = null) -> String:
		if not alive:
			return ""
		get_parent().feedback.record("knee", amount, health, leg)
		health -= amount
		_flash = 0.08
		if hit_pos is Vector3:
			Fx.burst(self, hit_pos, Vector3.UP, Color(1.0, 0.6, 0.3), 5, 4.0, 0.3, 0.06)
		var boss := get_parent()
		if boss != null and boss.has_signal("provoked") and not boss.fighting:
			boss.provoked.emit()
		if health > 0.0:
			return "hit"
		alive = false
		remove_from_group("damageable")
		remove_from_group("hive_part")
		var c := global_position + Vector3.UP * size
		Fx.burst(self, c, Vector3.UP, Color(1.0, 0.55, 0.25), 40, 9.0, 0.9, 0.12, 12.0, 180.0)
		Fx.flash(self, c, Color(1.0, 0.5, 0.2), 7.0, 14.0, 0.5)
		Snd.play_at(self, "shield_break", c, 6.0, 0.4)
		destroyed.emit(self)
		queue_free()
		return "kill"
