extends StaticBody3D
## The Lancer Spire, the desert's apex (design doc "Apex hunts"): a 15 m Thorn
## tower on a canyon mesa. It never moves; it teaches sightlines and cover.
##
## - Shield: while any of its three pylons stands, a shield wraps the tower
##   and nothing hurts it. The pylons (PYLON_HP each, in "hive_part" so the
##   bot shoots them) stand where the apex spec's `pylons` say, each with a
##   guard squad (the apex's squads, campaign/apex.gd).
## - Core: with the pylons down, the armour petals round its core open for
##   OPEN_TIME s, then close for CLOSED_TIME s, over and over. Only the open
##   core takes damage (and it's a bot target while open); the tower itself
##   just sparks.
## - Lance beams, with the lancers' lock warning: a flickering targeting laser
##   tracks the player for CHARGE_TIME s, the last LOCK_TIME s locked on and
##   barely tracking (step out of it), then BEAM_DAMAGE. Cover blocks it.
## - Phases by health (the boss bar's markers): at 60% it fires faster; at
##   30% two beams at once, the second leading the player. In a sandstorm
##   it can only lock on at half range (beam_reach()). `weakened` (a
##   sabotage cut its roots, campaign/sabotage.gd): the 30% phase never comes.
##
## Bosses don't use the navmesh. apex.gd builds it, calls configure(spec),
## engage() when the fight starts and reset_fight() when it resets (the
## player died or walked 80 m out), and listens for `died`.

signal died(boss: Node)
## (apex.gd connects it; the Spire's guards are squads, not spawned)
signal spawned(e: Node)
## Shot (or a pylon shot) before the fight started: apex.gd starts it.
signal provoked
## Health crossed a phase marker: 1 = faster beams (60%), 2 = twin beams (30%).
signal phase_changed(phase: int)

const Contact = preload("res://scripts/contact/contact.gd")
const Effects = preload("res://scripts/effects.gd")
const Sfx = preload("res://scripts/sfx.gd")
const Shaders = preload("res://scripts/shaders.gd")
const Difficulty = preload("res://scripts/difficulty.gd")
const EnemyScript = preload("res://scripts/enemy.gd")

const BOSS_NAME := "THE LANCER SPIRE"
const BASE_HP := 1500.0
const PYLON_HP := 300.0
const PHASES := [0.6, 0.3]
const OPEN_TIME := 10.0
const CLOSED_TIME := 7.0
const BEAM_RANGE := 120.0
const BEAM_DAMAGE := 36.0
const CHARGE_TIME := 1.6
const LOCK_TIME := 0.5
## Seconds between beams, by phase.
const BEAM_EVERY := [4.2, 2.8, 3.0]
const HEIGHT := 15.5
const EYE_Y := 14.6
const CORE_Y := 6.3
const CORE_R := 1.25
## Where the plinth the zone builds ends (the tower stands on it).
const PLINTH := 1.2
const GLOW := Color(1.0, 0.32, 0.12)
const SHIELD_COL := Color(0.45, 0.55, 1.0)

const ApexSkin = preload("res://scripts/thorn/apex_skin.gd")
const Feedback = preload("res://scripts/campaign/bosses/feedback.gd")
var feedback := Feedback.new()
var boss_name := BOSS_NAME
var intro_hint := "Break the three shield pylons, then hit the core when it opens"
var retreat_text := "THE LANCER SPIRE'S SHIELD RISES AGAIN"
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
var size := CORE_Y
var fighting := false
var phase := 0
var weakened := false
var pylons: Array = []
var core: Node3D
var core_open := false
## Seconds left in the current core window (open or closed).
var core_t := 0.0
## Pylon spots from the spec (world positions on the ground).
var pylon_spots: Array = []
## Beams fired this fight, and windows opened (tests).
var beams := 0
var windows := 0

var _art: ApexSkin
var _visual: Node3D
var _petals: Array = []
var _skin: ShaderMaterial
var _core_mat: StandardMaterial3D
var _eye_mat: StandardMaterial3D
var _shield: MeshInstance3D
var _shield_mat: StandardMaterial3D
var _links: Array = []
var _eye_light: OmniLight3D
var _core_light: OmniLight3D
## [{root: Node3D, mat, t (charge left, 0 = idle), aim, cd, lead}]
var _emitters: Array = []
var _petal_open := 0.0
var _t := 0.0
var _spark_cd := 0.0
var _flash := 0.0


func configure(spec: Dictionary) -> void:
	pylon_spots = spec.get("pylons", [])


func _ready() -> void:
	add_to_group("damageable")
	add_to_group("boss")
	collision_layer = 4
	collision_mask = 0
	max_health = BASE_HP * (1.0 + 0.5 * (tier - 1)) * Difficulty.v("hp")
	health = max_health
	dmg_mult = Difficulty.v("dmg") * (1.0 + 0.15 * (tier - 1))
	# the trunk below the core and above it; the core shows between them
	for s in [[2.2, 5.0 - PLINTH, PLINTH + (5.0 - PLINTH) * 0.5], [1.3, 13.0 - 7.6, 7.6 + (13.0 - 7.6) * 0.5]]:
		var cs := CollisionShape3D.new()
		var cy := CylinderShape3D.new()
		cy.radius = s[0]
		cy.height = s[1]
		cs.shape = cy
		cs.position.y = s[2]
		add_child(cs)
	var crown := CollisionShape3D.new()
	var cs2 := SphereShape3D.new()
	cs2.radius = 1.1
	crown.shape = cs2
	crown.position.y = EYE_Y - 0.2
	add_child(crown)
	_build_visual()
	core = Core.new()
	core.boss = self
	core.size = CORE_R
	core.name = "Core"
	add_child(core)
	core.position = Vector3(0, CORE_Y - CORE_R, 0)
	for i in 2:
		_emitters.append(_emitter())
	_grow_pylons()
	_set_open(false)
	core_t = CLOSED_TIME


func is_alive() -> bool:
	return alive


## The pylons are the apex's children, not the tower's: take them along.
func _exit_tree() -> void:
	for p in pylons:
		if is_instance_valid(p):
			p.queue_free()


func pylons_left() -> int:
	return pylons.filter(func(p): return is_instance_valid(p) and p.alive).size()


## Grey on the boss bar while nothing can hurt it.
func armoured() -> bool:
	return pylons_left() > 0 or not core_open


func hud_parts() -> Array:
	return pylons


func health_frac() -> float:
	return clampf(health / max_health, 0.0, 1.0)


func phase_marks() -> Array:
	return [PHASES[0]] if weakened else PHASES


## What the boss bar says under its name.
func status_text() -> String:
	if not alive:
		return ""
	if pylons_left() > 0:
		return "SHIELDED  ·  break the pylons (%d left)" % pylons_left()
	var extra := ""
	if phase >= 2:
		extra = "  ·  twin beams"
	elif phase >= 1:
		extra = "  ·  firing faster"
	if core_open:
		return "CORE OPEN  ·  %d s%s" % [ceili(core_t), extra]
	return "CORE SEALED  ·  opens in %d s%s" % [ceili(core_t), extra]


## The tracker line during the fight.
func objective_text() -> String:
	if pylons_left() > 0:
		return "Break the shield pylons: %d left" % pylons_left()
	return "Hit the core when it opens: %d%%" % int(ceil(health_frac() * 100.0))


func phase_banner(p: int) -> Array:
	if p == 1:
		return ["IT FIRES FASTER", "Move between cover: it locks on quicker now"]
	if p == 2:
		return ["TWIN BEAMS", "Two locks at once, one leading you: break line of sight"]
	return []


## Where the bot fights from: 16 m out towards the ramp, where it can see
## the core over the trunk.
func bot_spot() -> Vector3:
	# while pylons stand, a spot just outside the nearest one: from the
	# front spot alone a pylon behind the tower had no line of sight, and the
	# bot emptied its guns into the closed tower (desert loops on CI)
	var best: Node3D = null
	for py in pylons:
		if is_instance_valid(py) and py.alive and py.is_inside_tree():
			if best == null or (player != null and py.global_position.distance_to(player.global_position)
					< best.global_position.distance_to(player.global_position)):
				best = py
	if best != null:
		var out := Vector3(best.global_position.x - home.x, 0, best.global_position.z - home.z)
		if out.length() > 0.1:
			return Vector3(best.global_position.x, home.y, best.global_position.z) + out.normalized() * 7.0
	return front_spot()


## On the mesa in front of the tower, facing its emitters.
func front_spot() -> Vector3:
	var f := Vector3(sin(home_yaw), 0, cos(home_yaw)) * -1.0
	return home + f * 16.0


# ---------------------------------------------------------------- body

func _mesh(parent: Node3D, m: Mesh, mat: Material, pos: Vector3, scl := Vector3.ONE, rot := Vector3.ZERO, shadow := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = mat
	mi.position = pos
	mi.scale = scl
	mi.rotation = rot
	if not shadow:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


static func _cyl(top: float, bottom: float, h: float, segs := 10) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.top_radius = top
	m.bottom_radius = bottom
	m.height = h
	m.radial_segments = segs
	m.rings = 1
	return m


## A twisted Thorn tower: splayed roots, a ribbed lower trunk, the core cage
## (five armour petals round a glowing heart), a tapering upper trunk ringed
## with spikes and a crown of quills round the beam eye. ~70 meshes, 2 lights.
func _build_visual() -> void:
	EnemyScript._ensure_meshes()
	_visual = Node3D.new()
	_visual.name = "Visual"
	add_child(_visual)
	_skin = Shaders.enemy_skin(Color(0.2, 0.09, 0.1), GLOW, 1.2)
	_skin.set_shader_parameter("pulse_speed", 0.8)
	_core_mat = StandardMaterial3D.new()
	_core_mat.albedo_color = Color(0.5, 0.1, 0.05)
	_core_mat.emission_enabled = true
	_core_mat.emission = Color(1.0, 0.4, 0.15)
	_core_mat.emission_energy_multiplier = 2.0
	_core_mat.roughness = 0.2
	_core_mat.rim_enabled = true
	_core_mat.rim = 0.7
	_eye_mat = StandardMaterial3D.new()
	_eye_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_eye_mat.albedo_color = Color(4.0, 0.9, 0.3)
	_art = ApexSkin.mount(_visual, "lancer_spire")
	if not _art:
		_build_procedural()
	_eye_light = OmniLight3D.new()
	_eye_light.light_color = GLOW
	_eye_light.light_energy = 2.5
	_eye_light.omni_range = 14.0
	_eye_light.position = Vector3(0, EYE_Y + 0.6, 0)
	_eye_light.distance_fade_enabled = true
	_eye_light.distance_fade_begin = 160.0
	_eye_light.distance_fade_length = 30.0
	_visual.add_child(_eye_light)
	_core_light = OmniLight3D.new()
	_core_light.light_color = Color(1.0, 0.45, 0.2)
	_core_light.light_energy = 0.6
	_core_light.omni_range = 9.0
	_core_light.position = Vector3(0, CORE_Y, 0)
	_core_light.distance_fade_enabled = true
	_core_light.distance_fade_begin = 120.0
	_core_light.distance_fade_length = 20.0
	_visual.add_child(_core_light)
	# the shield, a tall translucent shell
	_shield_mat = StandardMaterial3D.new()
	_shield_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_shield_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_shield_mat.albedo_color = Color(SHIELD_COL.r, SHIELD_COL.g, SHIELD_COL.b, 0.14)
	_shield_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_shield_mat.rim_enabled = true
	_shield_mat.disable_receive_shadows = true
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sm.radial_segments = 24
	sm.rings = 12
	_shield = _mesh(_visual, sm, _shield_mat, Vector3(0, 8.0, 0), Vector3(4.6, 8.6, 4.6), Vector3.ZERO, false)


func _build_procedural() -> void:
	var sph: Mesh = EnemyScript.M_SPH
	var cone: Mesh = EnemyScript.M_CONE
	var plate := Shaders.enemy_skin(Color(0.12, 0.1, 0.09), Color(1.0, 0.5, 0.2), 0.15)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7733
	# roots over the plinth's edge into the mesa
	for i in 8:
		var a := TAU * i / 8.0 + rng.randf_range(-0.2, 0.2)
		var root := _mesh(_visual, _cyl(0.25, 0.75, 4.2, 7), _skin, Vector3(cos(a) * 2.6, PLINTH * 0.6, sin(a) * 2.6))
		root.rotation = Vector3(0, -a, 0)
		root.rotate_object_local(Vector3.FORWARD, -1.05)
	# lower trunk, ribbed
	_mesh(_visual, _cyl(1.6, 2.4, 5.0 - PLINTH + 0.3, 12), _skin, Vector3(0, PLINTH + (5.0 - PLINTH) * 0.5, 0))
	for k in 4:
		_mesh(_visual, _cyl(2.3 - k * 0.18, 2.4 - k * 0.18, 0.22, 12), plate, Vector3(0, PLINTH + 0.4 + k * 0.85, 0))
	# the core and its cage
	_mesh(_visual, sph, _core_mat, Vector3(0, CORE_Y, 0), Vector3.ONE * CORE_R, Vector3.ZERO, false)
	_mesh(_visual, _cyl(1.6, 1.4, 0.3, 12), plate, Vector3(0, 5.05, 0))
	_mesh(_visual, _cyl(1.3, 1.6, 0.3, 12), plate, Vector3(0, 7.55, 0))
	for i in 5:
		var a := TAU * i / 5.0
		var pivot := Node3D.new()
		pivot.position = Vector3(cos(a) * 1.45, 5.1, sin(a) * 1.45)
		pivot.rotation.y = -a + PI * 0.5
		_visual.add_child(pivot)
		# a curved plate: a flattened, stretched sphere standing on its pivot
		_mesh(pivot, sph, plate, Vector3(0, 1.25, 0), Vector3(0.75, 1.35, 0.18))
		_mesh(pivot, cone, plate, Vector3(0, 2.75, 0), Vector3(0.18, 0.7, 0.1))
		_petals.append(pivot)
	# upper trunk, tapering, ringed with spikes
	_mesh(_visual, _cyl(0.65, 1.45, 13.0 - 7.6, 12), _skin, Vector3(0, 7.6 + (13.0 - 7.6) * 0.5, 0))
	for k in 14:
		var y := rng.randf_range(2.0, 12.5)
		if y > 4.7 and y < 7.9:
			y += 3.3
		var a := rng.randf() * TAU
		var r := lerpf(2.1, 0.8, clampf((y - 1.0) / 12.0, 0.0, 1.0))
		var sp := _mesh(_visual, cone, plate, Vector3(cos(a) * r, y, sin(a) * r), Vector3(0.18, rng.randf_range(1.0, 2.0), 0.18))
		sp.rotation = Vector3(0, -a, 0)
		sp.rotate_object_local(Vector3.FORWARD, -rng.randf_range(0.9, 1.3))
	# crown: quills round the eye
	for k in 9:
		var a := TAU * k / 9.0
		var q := _mesh(_visual, cone, _skin, Vector3(cos(a) * 0.75, 13.6, sin(a) * 0.75), Vector3(0.22, rng.randf_range(1.6, 2.6), 0.22))
		q.rotation = Vector3(0, -a, 0)
		q.rotate_object_local(Vector3.FORWARD, -0.45)
	_mesh(_visual, sph, _eye_mat, Vector3(0, EYE_Y, 0), Vector3.ONE * 0.55, Vector3.ZERO, false)


## A beam emitter at the eye: a thin box stretched to the aim point.
func _emitter() -> Dictionary:
	var root := Node3D.new()
	root.position = Vector3(0, EYE_Y, 0)
	add_child(root)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(3.0, 0.2, 0.1, 0.6)
	var beam := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.05, 0.05, 1.0)
	beam.mesh = bm
	beam.position.z = -0.5
	beam.material_override = mat
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(beam)
	root.visible = false
	return {"root": root, "mat": mat, "t": 0.0, "aim": Vector3.ZERO, "cd": 2.5, "lead": false}


func _grow_pylons() -> void:
	for p in pylons:
		if is_instance_valid(p):
			p.queue_free()
	pylons.clear()
	for l in _links:
		if is_instance_valid(l):
			l.queue_free()
	_links.clear()
	var hp := PYLON_HP * (1.0 + 0.5 * (tier - 1)) * Difficulty.v("hp")
	for i in pylon_spots.size():
		var at: Vector3 = pylon_spots[i]
		var py := Pylon.new()
		py.boss = self
		py.max_health = hp
		py.name = "Pylon%d" % i
		py.destroyed.connect(_on_pylon_destroyed)
		get_parent().add_child.call_deferred(py)
		py.set_deferred("global_position", Vector3(at.x, _ground_y(at) + 0.75, at.z))
		pylons.append(py)
		_links.append(_link())
	_shield.visible = true


func _ground_y(p: Vector3) -> float:
	return arena.height_at(p.x, p.z) if arena != null else home.y


## The shield link from a pylon's crystal to the tower: a faint beam.
func _link() -> MeshInstance3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(SHIELD_COL.r * 2.0, SHIELD_COL.g * 2.0, SHIELD_COL.b * 2.5, 0.35)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.08, 0.08, 1.0)
	mi.mesh = bm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


## Petals open (the core takes damage, the bot shoots it) or shut.
func _set_open(on: bool) -> void:
	core_open = on
	if on:
		core.add_to_group("hive_part")
		windows += 1
	elif core.is_in_group("hive_part"):
		core.remove_from_group("hive_part")


# ---------------------------------------------------------------- fight

func engage() -> void:
	if fighting or not alive:
		return
	fighting = true
	for em in _emitters:
		em.cd = 2.0
		em.t = 0.0
	Sfx.play_at(self, "lancer_spire", global_position + Vector3.UP * EYE_Y, 10.0, 0.4)


## Back to how it started: full health, three pylons, the core shut.
func reset_fight() -> void:
	feedback = Feedback.new()
	if not alive:
		return
	if _art:
		_art.reset()
	fighting = false
	phase = 0
	health = max_health
	beams = 0
	windows = 0
	for em in _emitters:
		em.t = 0.0
		em.root.visible = false
	_grow_pylons()
	_set_open(false)
	core_t = CLOSED_TIME


func _player_ok() -> bool:
	return player != null and is_instance_valid(player) and player.is_alive()


func _physics_process(delta: float) -> void:
	feedback.tick(delta)
	if not alive:
		return
	if not fighting and player != null and is_instance_valid(player) \
			and player.global_position.distance_squared_to(global_position) > 220.0 * 220.0:
		return
	_t += delta
	_flash = maxf(_flash - delta, 0.0)
	_spark_cd -= delta
	if fighting:
		_tick_core(delta)
		if _player_ok():
			_tick_beams(delta)
	_animate(delta)


func _tick_core(delta: float) -> void:
	if pylons_left() > 0:
		return
	core_t -= delta
	if core_t > 0.0:
		return
	if core_open:
		_set_open(false)
		core_t = CLOSED_TIME
		Sfx.play_at(self, "shield_hit", global_position + Vector3.UP * CORE_Y, 6.0, 0.5)
	else:
		_set_open(true)
		core_t = OPEN_TIME
		print("APEX spire core opens (window %d)" % windows)
		Sfx.play_at(self, "lancer_spire", global_position + Vector3.UP * CORE_Y, 8.0, 0.7)
		Effects.burst(self, global_position + Vector3.UP * CORE_Y, Vector3.UP, Color(1.0, 0.5, 0.2), 24, 6.0, 0.7, 0.1)


func _eye() -> Vector3:
	return global_position + Vector3.UP * EYE_Y


## How far it can lock on: halved in a sandstorm (campaign/hazards.gd).
func beam_reach() -> float:
	var apex: Node = get_parent()
	var camp = apex.get("campaign") if apex != null else null
	if camp != null and camp.get("hazards") != null:
		return BEAM_RANGE * float(camp.hazards.storm_sight())
	return BEAM_RANGE


## Can the eye see the player's chest?
func _sees(target: Vector3) -> bool:
	var from := _eye()
	if from.distance_to(target) > beam_reach():
		return false
	var q := PhysicsRayQueryParameters3D.create(from, target, 1)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _tick_beams(delta: float) -> void:
	var target: Vector3 = player.global_position + Vector3.UP * 1.2
	var n := 2 if phase >= 2 else 1
	for i in _emitters.size():
		var em: Dictionary = _emitters[i]
		if i >= n:
			if em.t > 0.0:
				em.t = 0.0
				em.root.visible = false
			continue
		if em.t > 0.0:
			em.t -= delta
			var want := target
			if em.lead and player is CharacterBody3D:
				want += (player as CharacterBody3D).velocity * Vector3(0.7, 0.0, 0.7)
			# tracking slows to a crawl once it's locked: the dodge window
			var track := 8.0 if em.t > LOCK_TIME else 1.0
			em.aim = (em.aim as Vector3).lerp(want, clampf(track * delta, 0.0, 1.0))
			_update_beam(em, em.t <= LOCK_TIME)
			if em.t <= 0.0:
				_fire(em)
			continue
		em.cd -= delta
		if em.cd <= 0.0 and _sees(target):
			em.cd = float(BEAM_EVERY[mini(phase, BEAM_EVERY.size() - 1)]) * Difficulty.v("fire_delay") + (0.6 if i == 1 else 0.0)
			em.t = CHARGE_TIME
			em.lead = i == 1
			em.aim = target
			em.root.visible = true
			Sfx.play_at(self, "lancer_charge", _eye(), 6.0, 0.8)


func _update_beam(em: Dictionary, locked: bool) -> void:
	var root: Node3D = em.root
	var from := root.global_position
	var aim: Vector3 = em.aim
	var len := from.distance_to(aim)
	var q := PhysicsRayQueryParameters3D.create(from, from + (aim - from).normalized() * BEAM_RANGE, 1 | 2)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		len = from.distance_to(hit.position)
	Effects.safe_look_at(root, aim)
	root.scale = Vector3(1.0 if not locked else 2.5, 1.0 if not locked else 2.5, maxf(len, 0.1))
	(em.mat as StandardMaterial3D).albedo_color = Color(3.0, 0.2, 0.1, 0.35 + 0.4 * absf(sin(_t * 30.0))) if not locked \
		else Color(4.0, 1.5, 1.0, 0.9)


func _fire(em: Dictionary) -> void:
	var root: Node3D = em.root
	root.visible = false
	beams += 1
	var from := root.global_position
	var dir := ((em.aim as Vector3) - from).normalized()
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * BEAM_RANGE, 1 | 2)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	var end := from + dir * BEAM_RANGE
	if not hit.is_empty():
		end = hit.position
		var c: Object = hit.collider
		if c != null and c.has_method("take_damage") and c.is_in_group("player"):
			c.take_damage(BEAM_DAMAGE * dmg_mult, "plasma", global_position, end)
		end = Contact.impact(self, from, hit)
		Effects.impact(self, end, hit.normal, Color(1, 0.3, 0.1))
	Effects.tracer(self, from, end, Color(1.0, 0.35, 0.2), 0.14)
	Effects.flash(self, from, Color(1, 0.3, 0.2), 6.0, 10.0, 0.25)
	Sfx.play_at(self, "lancer_fire", from, 8.0, 0.75)


func _animate(delta: float) -> void:
	var want := 1.0 if core_open else 0.0
	_petal_open = move_toward(_petal_open, want, delta * 1.6)
	var o := smoothstep(0.0, 1.0, _petal_open)
	for p in _petals:
		(p as Node3D).rotation.x = -1.15 * o
	var beat := pow(maxf(sin(_t * 2.2), 0.0), 6.0)
	_skin.set_shader_parameter("flash", _flash * 4.0)
	_core_mat.emission_energy_multiplier = (2.0 + 5.0 * o) * (0.8 + 0.4 * beat) + (6.0 if _flash > 0.0 else 0.0)
	_core_light.light_energy = 0.4 + 2.6 * o
	var charging := _emitters.any(func(em): return em.t > 0.0)
	_eye_mat.albedo_color = Color(4.0, 0.9, 0.3) * (1.0 + (2.0 if charging else 0.0) + beat)
	if _art:
		_art.spire(delta, o, charging, _flash, _core_mat.emission_energy_multiplier, beat)
	_eye_light.light_energy = 2.0 + (3.0 if charging else 0.0)
	var up := pylons_left() > 0
	_shield.visible = up
	if up:
		_shield_mat.albedo_color.a = 0.1 + 0.05 * sin(_t * 1.7) + (0.25 if _flash > 0.0 else 0.0)
	# shield links from each live pylon's crystal to the tower
	for i in _links.size():
		var l: MeshInstance3D = _links[i]
		var py = pylons[i] if i < pylons.size() else null
		if py == null or not is_instance_valid(py) or not py.alive or not py.is_inside_tree():
			l.visible = false
			continue
		l.visible = true
		var a: Vector3 = py.global_position + Vector3.UP * 4.2
		var b := global_position + Vector3.UP * 9.0
		l.global_position = (a + b) * 0.5
		Effects.safe_look_at(l, b)
		l.scale = Vector3(1, 1, a.distance_to(b))


# ---------------------------------------------------------------- damage

## The tower: armoured all over (the core is a separate body).
func take_damage(_amount: float, _kind: String, _from: Vector3, hit_pos = null) -> String:
	if not alive:
		return ""
	if not fighting:
		provoked.emit()
	_spark(hit_pos)
	return "armour"


func _spark(hit_pos) -> void:
	feedback.record("blocked", 0)
	if _spark_cd > 0.0:
		return
	_spark_cd = 0.12
	var at: Vector3 = hit_pos if hit_pos is Vector3 else global_position + Vector3.UP * CORE_Y
	if pylons_left() > 0:
		_flash = 0.06
		Effects.burst(self, at, Vector3.UP, SHIELD_COL, 6, 5.0, 0.25, 0.05)
	else:
		Effects.burst(self, at, Vector3.UP, Color(1.0, 0.9, 0.6), 6, 6.0, 0.25, 0.04)
	Sfx.play_at(self, "shield_hit", at, -4.0, 0.55)


## The core was hit: damage only while it's open.
func hurt_core(amount: float, hit_pos) -> String:
	if not alive:
		return ""
	if not fighting:
		provoked.emit()
	if pylons_left() > 0 or not core_open:
		_spark(hit_pos)
		return "armour"
	feedback.record("core", amount, health)
	health -= amount
	_flash = 0.08
	var at: Vector3 = hit_pos if hit_pos is Vector3 else global_position + Vector3.UP * CORE_Y
	Effects.burst(self, at, Vector3.UP, Color(1.0, 0.45, 0.2), 6, 4.0, 0.35, 0.07)
	_check_phase()
	if health <= 0.0:
		health = 0.0
		_die()
		return "kill"
	return "hit"


func _check_phase() -> void:
	var f := health_frac()
	var p := 0
	for i in PHASES.size():
		if f <= float(PHASES[i]):
			p = i + 1
	if weakened:
		p = mini(p, 1)
	if p > phase:
		phase = p
		print("APEX spire phase %d at %d%%" % [phase, int(f * 100.0)])
		Sfx.play_at(self, "lancer_spire", _eye(), 10.0, 0.45)
		phase_changed.emit(phase)


func _on_pylon_destroyed(_p: Node) -> void:
	print("APEX spire pylon down, %d left" % pylons_left())
	Sfx.play_at(self, "lancer_spire", _eye(), 8.0, 0.6)
	if pylons_left() == 0:
		Effects.burst(self, global_position + Vector3.UP * 8.0, Vector3.UP, SHIELD_COL, 50, 9.0, 0.9, 0.1, 9.8, 160.0)
		Sfx.play_at(self, "shield_break", global_position + Vector3.UP * 8.0, 8.0, 0.4)
		core_t = 2.0   # the first window comes quickly
		_set_open(false)


func _die() -> void:
	alive = false
	fighting = false
	if _art:
		_art.death()
	remove_from_group("damageable")
	remove_from_group("boss")
	_set_open(false)
	core.remove_from_group("damageable")
	core.remove_from_group("boss")
	for em in _emitters:
		em.root.visible = false
	var c := global_position + Vector3.UP * CORE_Y
	Effects.burst(self, c, Vector3.UP, Color(1.0, 0.45, 0.2), 70, 12.0, 1.3, 0.16, 9.8, 180.0)
	Effects.flash(self, c, Color(1.0, 0.5, 0.25), 10.0, 40.0, 1.0)
	Sfx.play_at(self, "explosion", c, 12.0, 0.4)
	Sfx.play_at(self, "lancer_spire", _eye(), 12.0, 0.35)
	print("APEX boss down")
	died.emit(self)
	set_deferred("collision_layer", 0)
	core.set_deferred("collision_layer", 0)
	_eye_mat.albedo_color = Color(0.3, 0.08, 0.04)
	_eye_light.visible = false
	_core_light.visible = false
	# it cracks at the core and the top half topples
	var tw := create_tween()
	tw.tween_property(_visual, "rotation:z", 0.22, 2.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(_visual, "position:y", -1.2, 2.2)
	tw.chain().tween_interval(20.0)
	tw.chain().tween_property(_visual, "position:y", -16.0, 8.0)
	tw.chain().tween_callback(queue_free)


# ---------------------------------------------------------------- parts

## The core: a glowing heart between the trunk's halves. In "hive_part" (the
## bot shoots it) only while the petals are open.
class Core extends StaticBody3D:
	var boss: Node
	var size := 1.25
	var alive := true

	func _ready() -> void:
		add_to_group("damageable")
		add_to_group("boss")
		collision_layer = 4
		collision_mask = 0
		var cs := CollisionShape3D.new()
		var sh := SphereShape3D.new()
		sh.radius = size
		cs.shape = sh
		cs.position.y = size
		add_child(cs)

	func is_alive() -> bool:
		return boss != null and is_instance_valid(boss) and boss.alive

	func take_damage(amount: float, _kind: String, _from: Vector3, hit_pos = null) -> String:
		if boss == null or not is_instance_valid(boss):
			return ""
		return boss.hurt_core(amount, hit_pos)


## A shield pylon: a dark obelisk with a floating crystal that feeds the
## shield. In "hive_part", so the bot shoots it like a hive growth.
class Pylon extends StaticBody3D:
	signal destroyed(p: Node)
	const Fx = preload("res://scripts/effects.gd")
	const Snd = preload("res://scripts/sfx.gd")
	var boss: Node
	var size := 1.6
	var max_health := 300.0
	var health := 300.0
	var alive := true
	var _crystal: MeshInstance3D
	var _mat: StandardMaterial3D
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
		var sh := BoxShape3D.new()
		sh.size = Vector3(1.2, 3.8, 1.2)
		cs.shape = sh
		cs.position.y = 1.9
		add_child(cs)
		var dark := StandardMaterial3D.new()
		dark.albedo_color = Color(0.1, 0.08, 0.1)
		dark.roughness = 0.35
		dark.metallic = 0.4
		var ob := MeshInstance3D.new()
		var om := CylinderMesh.new()
		om.top_radius = 0.25
		om.bottom_radius = 0.75
		om.height = 3.6
		om.radial_segments = 4
		om.rings = 1
		ob.mesh = om
		ob.material_override = dark
		ob.position.y = 1.8
		ob.rotation.y = PI / 4.0
		add_child(ob)
		_mat = StandardMaterial3D.new()
		_mat.albedo_color = Color(0.3, 0.35, 0.9, 0.9)
		_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_mat.emission_enabled = true
		_mat.emission = Color(0.45, 0.55, 1.0)
		_mat.emission_energy_multiplier = 2.5
		_mat.roughness = 0.1
		_crystal = MeshInstance3D.new()
		var cm := SphereMesh.new()
		cm.radius = 0.55
		cm.height = 1.6
		cm.radial_segments = 4
		cm.rings = 2
		_crystal.mesh = cm
		_crystal.material_override = _mat
		_crystal.position.y = 4.2
		_crystal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_crystal)
		if boss._art:
			boss._art.fit(ob, "Pylon")
			ob.position.y = 0.0
			_mat = boss._art.fit(_crystal, "Crystal")
		var l := OmniLight3D.new()
		l.light_color = Color(0.45, 0.55, 1.0)
		l.light_energy = 1.4
		l.omni_range = 7.0
		l.position.y = 4.2
		l.distance_fade_enabled = true
		l.distance_fade_begin = 100.0
		l.distance_fade_length = 20.0
		add_child(l)

	func is_alive() -> bool:
		return alive

	func _process(delta: float) -> void:
		if not alive:
			return
		_t += delta
		_flash = maxf(_flash - delta, 0.0)
		_crystal.rotation.y += delta * 1.2
		_crystal.position.y = 4.2 + sin(_t * 1.5) * 0.12
		_mat.emission_energy_multiplier = 2.2 + 0.8 * sin(_t * 3.0) + (6.0 if _flash > 0.0 else 0.0)

	func take_damage(amount: float, _kind: String, _from: Vector3, hit_pos = null) -> String:
		if not alive:
			return ""
		if boss != null and is_instance_valid(boss) and not boss.fighting:
			boss.provoked.emit()
		if is_instance_valid(boss):
			boss.feedback.record("pylon", amount, health, boss.pylons.find(self))
		health -= amount
		_flash = 0.08
		if hit_pos is Vector3:
			Fx.burst(self, hit_pos, Vector3.UP, Color(0.5, 0.6, 1.0), 5, 4.0, 0.3, 0.06)
		if health > 0.0:
			return "hit"
		alive = false
		remove_from_group("damageable")
		remove_from_group("hive_part")
		var c := global_position + Vector3.UP * 3.0
		Fx.burst(self, c, Vector3.UP, Color(0.5, 0.6, 1.0), 36, 9.0, 0.9, 0.12, 12.0, 180.0)
		Fx.flash(self, c, Color(0.5, 0.6, 1.0), 7.0, 14.0, 0.5)
		Snd.play_at(self, "shield_break", c, 6.0, 0.6)
		destroyed.emit(self)
		queue_free()
		return "kill"
