extends Node3D
## The Spine, Meridian's apex (design doc "Apex hunts": it teaches
## verticality): a Thorn growth climbing the gutted Halvorsen tower, with its
## core on the top floor.
##
## - The fight goes up the tower (zones/meridian.gd builds it: FLOORS floors
##   FLOOR_H apart, ramps up through broken floors). A root feeds the core from
##   each of floors 1-3; while any lives, the core's husk takes ARMOUR of the
##   damage ("ARMOURED" on the boss bar). Roots and, once they're cut, the core
##   are in the "hive_part" group, so the bot shoots them like hive growths.
## - Tendrils lash across the floor the player is on while that floor's root
##   lives (and the top floor's once the core is exposed): a glowing band
##   across the floor for SWEEP_WINDUP s, then the lash along it. Step out of
##   the band.
## - Lancers climb in at the windows of the floors above the player (at most
##   LANCERS_MAX), passed to apex.gd through `spawned` like the Brood
##   Mother's brood.
## - Phases by core health: at 66% the lashes come faster and reach every
##   floor; at 33% the lancers come faster.
##
## It doesn't move and doesn't use the navmesh: the growth is fixed to the
## tower; the enemies it calls walk the tower's navmesh. apex.gd builds it at
## the tower's centre, calls engage() and reset_fight(), listens for `died`
## and asks bot_target() where the autotest bot should go next.

signal died(boss: Node)
signal spawned(e: Node)
signal provoked
signal phase_changed(phase: int)

const EnemyFactory = preload("res://scripts/enemy_factory.gd")
const HivePart = preload("res://scripts/campaign/hive_part.gd")
const Effects = preload("res://scripts/effects.gd")
const Sfx = preload("res://scripts/sfx.gd")
const Shaders = preload("res://scripts/shaders.gd")
const Difficulty = preload("res://scripts/difficulty.gd")

const BOSS_NAME := "THE SPINE"
## The tower (zones/meridian.gd builds it to these): floor k's top at
## k * FLOOR_H over the tower's base, HALF m from the centre to the walls.
const FLOOR_H := 5.0
const FLOORS := 4
const HALF := 9.0
const CORE_HP := 700.0
const ROOT_HP := 120.0
const ARMOUR := 0.1
const PHASES := [0.66, 0.33]
## Roots on floors 1..3 (local to the tower's centre at its base) and the core
## on the top floor.
const ROOT_SPOTS := [Vector3(6.0, 5.0, 0.0), Vector3(6.0, 10.0, 0.0), Vector3(6.0, 15.0, 0.0)]
const CORE_SPOT := Vector3(4.0, 20.0, 3.0)
## Where the bot stands to shoot each (local; floors 1..4).
const SHOT_SPOTS := [Vector3(-1.0, 5.0, -2.0), Vector3(-1.0, 10.0, 2.0), Vector3(-1.0, 15.0, -2.0), Vector3(-3.0, 20.0, 2.0)]
## Where lancers climb in (local x, z; on every floor's solid slab).
const WINDOW_SPOTS := [Vector2(-7.0, -7.0), Vector2(-7.0, 3.0), Vector2(-1.0, 1.5)]
const SWEEP_EVERY := [7.0, 4.5, 4.0]
const SWEEP_WINDUP := 1.3
const SWEEP_TIME := 0.45
const SWEEP_WIDTH := 3.2
const SWEEP_DAMAGE := 22.0
const SWEEP_KNOCK := 7.0
const LANCER_EVERY := [40.0, 28.0, 18.0]
const LANCERS_MAX := 2
const GROWTH := Color(0.95, 0.25, 0.55)

const ApexSkin = preload("res://scripts/thorn/apex_skin.gd")
const Feedback = preload("res://scripts/campaign/bosses/feedback.gd")
var feedback := Feedback.new()
var boss_name := BOSS_NAME
var player: Node3D
var arena: Node
var home := Vector3.ZERO
var home_yaw := 0.0
var arena_r := 14.0
var tier := 1
var max_health := CORE_HP
var health := CORE_HP
var dmg_mult := 1.0
var alive := true
var fighting := false
var phase := 0
## HiveParts on floors 1..3 (null once cut).
var roots: Array = []
var core: StaticBody3D
var lancers: Array = []
## Lashes struck and lancers called this fight (tests).
var sweeps := 0
var calls := 0
var hits := 0
## The lash being wound up: {floor, axis (0: runs along x), at, t}, or empty.
var sweep := {}
var size := 1.4

var _sweep_cd := 4.0
var _call_cd := 6.0
var _art: ApexSkin
var _growth: Node3D
var _skin: Material
var _band: MeshInstance3D
var _band_mat: StandardMaterial3D
var _lash: MeshInstance3D
var _lash_t := 0.0
var _light: OmniLight3D


func _ready() -> void:
	add_to_group("boss")
	# apex.gd places the boss after adding it; the growth is built in world
	# space against the tower, so be in place first
	global_position = home
	rotation.y = home_yaw
	var hp_mult: float = (1.0 + 0.5 * (tier - 1)) * Difficulty.v("hp")
	max_health = CORE_HP * hp_mult
	health = max_health
	dmg_mult = Difficulty.v("dmg") * (1.0 + 0.15 * (tier - 1))
	_skin = Shaders.enemy_skin(Color(0.2, 0.06, 0.1), Color(1.0, 0.25, 0.5), 1.6)
	_build_growth()
	_grow_roots()
	_grow_core()
	_band_mat = StandardMaterial3D.new()
	_band_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_band_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_band_mat.albedo_color = Color(1.0, 0.2, 0.45, 0.0)
	_band_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_band = MeshInstance3D.new()
	_band.mesh = BoxMesh.new()
	_band.material_override = _band_mat
	_band.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_band.visible = false
	add_child(_band)
	_lash = MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.18
	cm.bottom_radius = 0.4
	cm.height = 1.0
	cm.radial_segments = 8
	_lash.mesh = cm
	_lash.material_override = _skin
	_lash.visible = false
	add_child(_lash)


## The tower's base under its centre.
func base() -> Vector3:
	return Vector3(home.x, 0.0, home.z)


func is_alive() -> bool:
	return alive


func roots_left() -> int:
	return roots.filter(func(r): return r != null and is_instance_valid(r) and r.alive).size()


func armoured() -> bool:
	return roots_left() > 0


func hud_parts() -> Array:
	return roots


func health_frac() -> float:
	return clampf(health / max_health, 0.0, 1.0)


func status_text() -> String:
	if not alive:
		return ""
	if armoured():
		return "ARMOURED  ·  cut the roots on each floor (%d left)" % roots_left()
	if phase >= 2:
		return "EXPOSED  ·  calling lancers"
	if phase >= 1:
		return "EXPOSED  ·  lashing every floor"
	return "EXPOSED"


# apex.gd's text hooks (the Brood Mother's are its defaults)

func retreat_text() -> String:
	return "THE SPINE REGROWS"


func intro_hint() -> String:
	return "Climb the tower: cut the roots on each floor, then the core at the top"


func armour_step() -> String:
	return "Cut the roots: %d left" % roots_left()


func phase_banner(p: int) -> Array:
	if p == 1:
		return ["IT THRASHES", "Tendrils lash every floor: step out of the glow"]
	return ["IT CALLS FOR HELP", "Lancers at the windows above"]


## Where the bot should be: the floor of the lowest live root, else the top.
func bot_target() -> Vector3:
	for i in roots.size():
		var r = roots[i]
		if r != null and is_instance_valid(r) and r.alive:
			return base() + SHOT_SPOTS[i]
	return base() + SHOT_SPOTS[FLOORS - 1]


## The ammo cache at the tower's foot while it has refills (apex.gd asks for
## the bot, out of ammo mid-fight), else null.
func bot_resupply():
	for c in get_tree().get_nodes_in_group("ammo_cache"):
		var cp: Vector3 = (c as Node3D).global_position
		if c.family == "human" and c.refills > 0 and Vector2(cp.x - home.x, cp.z - home.z).length() < 20.0:
			return cp
	return null


## The floor (0 = ground .. FLOORS) a point is on inside the tower, or -1.
func floor_of(p: Vector3) -> int:
	var b := base()
	if absf(p.x - b.x) > HALF + 0.5 or absf(p.z - b.z) > HALF + 0.5:
		return -1
	return clampi(int(floor((p.y - b.y + 1.5) / FLOOR_H)), 0, FLOORS)


# ---------------------------------------------------------------- growth

func _cyl(a: Vector3, b: Vector3, r0: float, r1: float, parent: Node3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r1
	cm.bottom_radius = r0
	cm.height = maxf(a.distance_to(b), 0.05)
	cm.radial_segments = 8
	cm.rings = 1
	mi.mesh = cm
	mi.material_override = _skin
	parent.add_child(mi)
	var up := (b - a).normalized()
	var side := up.cross(Vector3.RIGHT if absf(up.x) < 0.9 else Vector3.FORWARD).normalized()
	mi.global_transform = Transform3D(Basis(side, up, side.cross(up)).orthonormalized(), (a + b) * 0.5)
	return mi


## The trunk up the tower's east face, a branch in to each root, a crown over
## the top floor, thorns all over.
func _build_growth() -> void:
	_growth = Node3D.new()
	_growth.name = "Growth"
	add_child(_growth)
	var b := base()
	_art = ApexSkin.mount(_growth, "spine")
	if _art:
		# The growth follows the east face of the tower regardless of
		# which way the player approached the encounter.
		_art.model.global_transform = Transform3D(ApexSkin.TURN, b)
	else:
		_build_procedural(b)
	var cs := b + CORE_SPOT
	_light = OmniLight3D.new()
	_light.light_color = GROWTH
	_light.light_energy = 2.0
	_light.omni_range = 14.0
	_growth.add_child(_light)
	_light.global_position = cs + Vector3.UP * 3.0


func _build_procedural(b: Vector3) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4141
	var pts: Array = []
	var top := FLOORS * FLOOR_H + 4.0
	var y := -0.5
	while y <= top:
		pts.append(b + Vector3(HALF + 1.0 + sin(y * 0.7) * 0.5, y, cos(y * 0.45) * 1.6))
		y += 2.0
	for i in pts.size() - 1:
		var r := lerpf(1.3, 0.55, float(i) / pts.size())
		_cyl(pts[i], pts[i + 1], r * 1.05, r, _growth)
	# thorns
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 0.14
	cone.height = 0.9
	cone.radial_segments = 5
	for i in 40:
		var k := rng.randf_range(0.0, pts.size() - 1.001)
		var p: Vector3 = (pts[int(k)] as Vector3).lerp(pts[int(k) + 1], k - int(k))
		var a := rng.randf() * TAU
		var q := MeshInstance3D.new()
		q.mesh = cone
		q.material_override = _skin
		q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_growth.add_child(q)
		q.global_position = p + Vector3(cos(a), 0, sin(a)) * 0.8
		q.rotation = Vector3(0, -a, -PI * 0.5 + rng.randf_range(-0.4, 0.4))
	# branches in over each floor's parapet to its root, above head height
	for i in ROOT_SPOTS.size():
		var rs: Vector3 = b + ROOT_SPOTS[i]
		var wall := b + Vector3(HALF + 1.0, rs.y + 3.8, 0.0)
		_cyl(wall, rs + Vector3(0.6, 3.4, 0.0), 0.5, 0.4, _growth)
		_cyl(rs + Vector3(0.6, 3.4, 0.0), rs + Vector3(0.2, 1.2, 0.0), 0.4, 0.35, _growth)
	# the crown: arms curling over the top floor to the core
	var cs := b + CORE_SPOT
	for k in 5:
		var a := -PI * 0.5 + (k - 2) * 0.5
		var tip := cs + Vector3(cos(a) * 3.0, 6.0 + rng.randf_range(-1.0, 1.0), sin(a) * 3.0)
		_cyl(pts[pts.size() - 1], tip, 0.5, 0.18, _growth)
	_cyl(pts[pts.size() - 2], cs + Vector3(0.6, 2.6, 0.0), 0.6, 0.45, _growth)


func _grow_roots() -> void:
	for r in roots:
		if r != null and is_instance_valid(r):
			r.queue_free()
	roots.clear()
	var hp: float = ROOT_HP * (1.0 + 0.5 * (tier - 1)) * Difficulty.v("hp")
	for i in ROOT_SPOTS.size():
		var r := HivePart.new()
		r.kind = "root"
		r.size = 0.9
		r.color = GROWTH
		r.max_health = hp
		r.art = _art
		r.socket = "Node%d" % i
		add_child(r)
		r.global_position = base() + ROOT_SPOTS[i]
		r.destroyed.connect(_on_root_cut)
		r.damaged.connect(_root_hit.bind(i))
		roots.append(r)


func _grow_core() -> void:
	if core != null and is_instance_valid(core):
		core.queue_free()
	core = Core.new()
	core.boss = self
	core.size = size
	add_child(core)
	if _art:
		core._mat = _art.fit(core._mesh, "Pearl")
		core.expose(false)
	core.global_position = base() + CORE_SPOT


func _root_hit(amount: float, hp: float, i: int) -> void:
	if not fighting and alive:
		provoked.emit()
	feedback.record("root", amount, hp, i)


func _on_root_cut(r: Node) -> void:
	if _art:
		_art.cut_root(roots.find(r))
	Sfx.play_at(self, "spine", base() + CORE_SPOT, 8.0, 0.9)
	print("APEX root cut, %d left" % roots_left())
	if not fighting and alive:
		provoked.emit()
	if roots_left() == 0 and core != null and is_instance_valid(core):
		core.expose(true)
		Effects.burst(self, core.global_position + Vector3.UP * size, Vector3.UP, GROWTH, 40, 8.0, 0.9, 0.1, 9.8, 120.0)


# ---------------------------------------------------------------- fight

func engage() -> void:
	if fighting or not alive:
		return
	fighting = true
	_sweep_cd = 3.0
	_call_cd = 5.0
	Sfx.play_at(self, "spine", base() + CORE_SPOT, 12.0, 0.45)


## Back to how it started: roots regrown, the core whole and armoured, the
## lancers it called gone.
func reset_fight() -> void:
	feedback = Feedback.new()
	if not alive:
		return
	if _art:
		_art.reset()
	fighting = false
	phase = 0
	health = max_health
	sweeps = 0
	calls = 0
	hits = 0
	sweep = {}
	_band.visible = false
	_lash.visible = false
	_clear_lancers()
	_grow_roots()
	core.expose(false)
	core.health_changed()


func _clear_lancers() -> void:
	for e in lancers:
		if is_instance_valid(e):
			e.remove_from_group("enemy")
			e.remove_from_group("aware")
			e.queue_free()
	lancers.clear()


func _player_ok() -> bool:
	return player != null and is_instance_valid(player) and player.is_alive()


func _physics_process(delta: float) -> void:
	feedback.tick(delta)
	if not alive:
		return
	if _art:
		_art.spine(delta, not armoured(), core._flash)
	if _lash.visible:
		_lash_t -= delta
		_lash.transparency = clampf(1.0 - _lash_t / SWEEP_TIME, 0.0, 1.0)
		if _lash_t <= 0.0:
			_lash.visible = false
	if not fighting or not _player_ok():
		return
	lancers = lancers.filter(func(e): return is_instance_valid(e) and e.alive)
	if sweep.is_empty():
		_sweep_cd -= delta
		if _sweep_cd <= 0.0:
			_sweep_cd = 0.5
			_start_sweep()
	else:
		sweep.t = float(sweep.t) - delta
		var k := 1.0 - float(sweep.t) / SWEEP_WINDUP
		_band_mat.albedo_color.a = 0.15 + 0.4 * absf(sin(k * 14.0)) * k
		if float(sweep.t) <= 0.0:
			_strike()
	_call_cd -= delta
	if _call_cd <= 0.0:
		_call_cd = float(LANCER_EVERY[phase])
		_call_lancer()


## Whether a floor lashes: its root lives, or the core's exposed (the top
## floor), or phase 1+ (every floor with a root spot or the top).
func _floor_lashes(f: int) -> bool:
	if f < 1 or f > FLOORS:
		return false
	if phase >= 1:
		return true
	if f <= roots.size():
		var r = roots[f - 1]
		return r != null and is_instance_valid(r) and r.alive
	return not armoured()


## Wind up a lash across the player's floor, through where they stand.
func _start_sweep() -> void:
	var pp := player.global_position
	var f := floor_of(pp)
	if not _floor_lashes(f):
		return
	var b := base()
	var axis := randi() % 2
	var at := pp.z if axis == 0 else pp.x
	var y := b.y + f * FLOOR_H + 0.08
	sweep = {"floor": f, "axis": axis, "at": at, "t": SWEEP_WINDUP}
	var length := HALF * 2.0
	_band.scale = Vector3(length, 0.05, SWEEP_WIDTH) if axis == 0 else Vector3(SWEEP_WIDTH, 0.05, length)
	_band.global_position = Vector3(b.x, y, at) if axis == 0 else Vector3(at, y, b.z)
	if _art:
		_art.lash()
	_band.visible = true
	_band_mat.albedo_color.a = 0.15
	Sfx.play_at(self, "screech", _band.global_position + Vector3.UP, 2.0, 0.7)


func _strike() -> void:
	var f: int = sweep.floor
	var axis: int = sweep.axis
	var at: float = sweep.at
	sweep = {}
	_sweep_cd = float(SWEEP_EVERY[phase])
	_band.visible = false
	sweeps += 1
	var b := base()
	var y := b.y + f * FLOOR_H + 0.7
	var mid := Vector3(b.x, y, at) if axis == 0 else Vector3(at, y, b.z)
	var dir := Vector3.RIGHT if axis == 0 else Vector3.BACK
	_lash.visible = true
	_lash_t = SWEEP_TIME
	_lash.transparency = 0.0
	_lash.global_transform = Transform3D(_basis_along(dir), mid)
	_lash.scale = Vector3(1.0, HALF * 2.0, 1.0)
	Effects.burst(self, mid, Vector3.UP, Color(0.5, 0.45, 0.4), 20, 6.0, 0.6, 0.1, 9.8, 160.0)
	Sfx.play_at(self, "explosion", mid, -4.0, 1.3)
	if not _player_ok():
		return
	var pp := player.global_position
	var off := (pp.z if axis == 0 else pp.x) - at
	if floor_of(pp) == f and absf(off) < SWEEP_WIDTH * 0.5 + 0.3:
		hits += 1
		player.take_damage(SWEEP_DAMAGE * dmg_mult, "melee", mid)
		if player.has_method("apply_knockback"):
			var away := Vector3(0, 0, signf(off) if off != 0.0 else 1.0) if axis == 0 else Vector3(signf(off) if off != 0.0 else 1.0, 0, 0)
			player.apply_knockback(away * SWEEP_KNOCK + Vector3.UP * 2.5)
		if player.has_method("add_shake"):
			player.add_shake(0.5)


## A basis whose y axis runs along `dir` (the lash is a cylinder).
func _basis_along(dir: Vector3) -> Basis:
	var y := dir.normalized()
	var x := y.cross(Vector3.UP).normalized()
	return Basis(x, y, x.cross(y)).orthonormalized()


## A lancer climbs in at a window of a floor above the player's.
func _call_lancer() -> void:
	if lancers.size() >= LANCERS_MAX:
		return
	var f := floor_of(player.global_position)
	var lo := maxi(f + 1, 1) if f >= 0 else 1
	if lo > FLOORS:
		lo = FLOORS
	var fl := randi_range(lo, FLOORS)
	var w: Vector2 = WINDOW_SPOTS[randi() % WINDOW_SPOTS.size()]
	var b := base()
	var at := Vector3(b.x + w.x, b.y + fl * FLOOR_H, b.z + w.y)
	var e := EnemyFactory.create("lancer", 1 + (tier - 1) * 2)
	e.player = player
	e.aware = true
	e.awareness = "combat"
	e.leash = 60.0
	e.leash_home = at
	e.post = at
	get_parent().add_child(e)
	e.global_position = at + Vector3.UP * 0.3
	e.known_pos = player.global_position
	lancers.append(e)
	calls += 1
	Effects.burst(self, at + Vector3.UP, Vector3.UP, GROWTH, 14, 4.0, 0.5, 0.08)
	spawned.emit(e)


# ---------------------------------------------------------------- damage

func core_hit(amount: float, hit_pos) -> String:
	if not alive:
		return ""
	if not fighting:
		provoked.emit()
	var armour := armoured()
	var dealt := amount * (ARMOUR if armour else 1.0)
	feedback.record("armour" if armour else "core", dealt, health)
	health -= dealt
	var at: Vector3 = hit_pos if hit_pos is Vector3 else core.global_position + Vector3.UP * size
	if armour:
		Effects.burst(self, at, Vector3.UP, Color(1.0, 0.9, 0.6), 5, 6.0, 0.25, 0.04)
	else:
		Effects.burst(self, at, Vector3.UP, GROWTH, 6, 4.0, 0.35, 0.07)
	core.health_changed()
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
		_sweep_cd = minf(_sweep_cd, 1.0)
		_call_cd = minf(_call_cd, 2.0)
		Sfx.play_at(self, "spine", base() + CORE_SPOT, 10.0, 0.5)
		phase_changed.emit(phase)


func _die() -> void:
	alive = false
	fighting = false
	if _art:
		_art.death()
	sweep = {}
	_band.visible = false
	remove_from_group("boss")
	for r in roots:
		if r != null and is_instance_valid(r):
			r.queue_free()
	roots.clear()
	for e in lancers:
		if is_instance_valid(e) and e.alive:
			e.take_damage(1e6, "explosive", base(), null)
	lancers.clear()
	var c := core.global_position + Vector3.UP * size
	core.die()
	Effects.burst(self, c, Vector3.UP, GROWTH, 60, 10.0, 1.2, 0.14, 9.8, 180.0)
	Effects.flash(self, c, GROWTH, 8.0, 30.0, 0.8)
	Sfx.play_at(self, "spine", c, 12.0, 0.4)
	Sfx.play_at(self, "enemy_die", c, 8.0, 0.4)
	print("APEX boss down")
	died.emit(self)
	_light.visible = false
	# the growth withers down the tower
	var tw := create_tween()
	tw.tween_interval(2.0)
	tw.tween_property(_growth, "position:y", -FLOORS * FLOOR_H - 6.0, 14.0).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(queue_free)


## The core: a pulsing bulb on the top floor. Takes damage for the boss
## (armoured while roots live); in "hive_part" once exposed so the bot shoots it.
class Core extends StaticBody3D:
	var boss: Node
	var size := 1.4
	var alive := true
	var _mat: StandardMaterial3D
	var _mesh: MeshInstance3D
	var _t := 0.0
	var _flash := 0.0

	func _ready() -> void:
		add_to_group("damageable")
		add_to_group("boss")
		collision_layer = 1
		collision_mask = 0
		var cs := CollisionShape3D.new()
		var sh := SphereShape3D.new()
		sh.radius = size
		cs.shape = sh
		cs.position.y = size
		add_child(cs)
		_mat = StandardMaterial3D.new()
		_mat.albedo_color = Color(0.3, 0.06, 0.15)
		_mat.emission_enabled = true
		_mat.emission = Color(0.95, 0.25, 0.55)
		_mat.emission_energy_multiplier = 0.6
		_mat.roughness = 0.3
		_mat.rim_enabled = true
		_mat.rim = 0.6
		_mesh = MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = size
		sm.height = size * 2.4
		sm.radial_segments = 16
		sm.rings = 8
		_mesh.mesh = sm
		_mesh.material_override = _mat
		_mesh.position.y = size
		add_child(_mesh)

	func is_alive() -> bool:
		return alive

	func expose(on: bool) -> void:
		_mat.emission_energy_multiplier = 2.4 if on else 0.6
		if boss._art:
			_mat.albedo_color = Color.WHITE if on else Color(0.54, 0.54, 0.54)
		else:
			_mat.albedo_color = Color(0.5, 0.1, 0.25) if on else Color(0.3, 0.06, 0.15)
		if on:
			add_to_group("hive_part")
		elif is_in_group("hive_part"):
			remove_from_group("hive_part")

	func health_changed() -> void:
		_flash = 0.08

	func _process(delta: float) -> void:
		if not alive:
			return
		_t += delta
		_flash = maxf(_flash - delta, 0.0)
		var beat := pow(maxf(sin(_t * 2.6), 0.0), 5.0)
		_mesh.scale = Vector3.ONE * (1.0 + beat * 0.08)

	func take_damage(amount: float, _kind: String, _from: Vector3, hit_pos = null) -> String:
		if not alive or boss == null:
			return ""
		return boss.core_hit(amount, hit_pos)

	func die() -> void:
		alive = false
		remove_from_group("damageable")
		remove_from_group("hive_part")
		remove_from_group("boss")
		set_deferred("collision_layer", 0)
		var tw := create_tween()
		tw.tween_property(_mesh, "scale", Vector3(1.3, 0.2, 1.3), 1.2)
		tw.tween_callback(func(): _mesh.visible = false)
