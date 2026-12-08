extends CharacterBody3D
## "The Thorn" — biomechanical jungle invaders. Four types:
##  stalker  : fast melee leaper, no shield
##  trooper  : shielded, fires plasma bursts, strafes, retreats to recharge
##  bulwark  : heavy, huge shield, lobs explosive mortar blobs, ground slam
##  lancer   : long-range charged beam with a visible targeting laser

signal died(enemy)

const Effects = preload("res://scripts/effects.gd")
const Sfx = preload("res://scripts/sfx.gd")
const ProjectileScript = preload("res://scripts/projectile.gd")
const PickupScript = preload("res://scripts/pickup.gd")
const Shaders = preload("res://scripts/shaders.gd")
const ModelKit = preload("res://scripts/model_kit.gd")
const Weapons = preload("res://scripts/weapons.gd")
const WeaponPickup = preload("res://scripts/weapon_pickup.gd")
const Difficulty = preload("res://scripts/difficulty.gd")

## Bone each robot holds its weapon with (asset-pack models).
const HOLD_BONE := {"George": "LowerArm.R", "Mike": "LowerArm.R", "Stan": "LowerArm.R"}

const GRAVITY := 16.0

static var M_BOX: BoxMesh
static var M_SPH: SphereMesh
static var M_CAP: CapsuleMesh
static var M_CONE: CylinderMesh

var type := "trooper"
var wave := 1
var max_health := 70.0
var health := 70.0
var max_shield := 0.0
var shield := 0.0
var shield_delay := 0.0
var shield_rate := 25.0
var speed := 4.2
var accel := 22.0
var radius := 0.45
var height := 1.8
var head_y := 1.45
var score_value := 100
var dmg_mult := 1.0
var min_range := 10.0
var max_range := 26.0

var player: Node3D
var agent: NavigationAgent3D
var collider: CollisionShape3D
var visual: Node3D
var legs: Array = []
var arms: Array = []
var skin_mat: ShaderMaterial
var dark_mat: ShaderMaterial
var glow_mat: StandardMaterial3D
var shell: MeshInstance3D
var shell_mat: StandardMaterial3D
var beam_root: Node3D
var beam_mat: StandardMaterial3D

var alive := true
var headshot_kill := false
var state := "fight"
var state_t := 0.0
var goal := Vector3.ZERO
var repath_t := 0.0
var los := false
var los_t := 0.0
var fire_cd := 1.5
var burst_left := 0
var burst_cd := 0.0
var strafe_dir := 1.0
var strafe_t := 0.0
var melee_cd := 0.0
## Bulwark ground slam: wind-up time left before it lands (0 = not slamming).
var slam_t := 0.0
const SLAM_WINDUP := 0.5
const SLAM_RANGE := 3.4   # starts the wind-up
const SLAM_REACH := 4.0   # still hit when it lands, so backing off dodges it
var leap_cd := 2.0
var leaping := false
var leap_t := 0.0
var charge_t := 0.0
var beam_aim := Vector3.ZERO
var flash_t := 0.0
var shell_t := 0.0
var walk_t := 0.0
var knock := Vector3.ZERO
var vocal_cd := 0.0
var stuck_t := 0.0
var _last_pos := Vector3.ZERO
## Net-progress window (see _unstick): where it was and how long ago.
var _prog_pos := Vector3.ZERO
var _prog_t := 0.0
const PROGRESS_WINDOW := 3.0
const PROGRESS_MIN := 1.5
const PROGRESS_GOAL := 7.0
const COMMIT_AHEAD := 6.0
const COMMIT_TIME := 2.5
# asset-pack model (ModelKit); empty when using the procedural body
var model := {}
var anim: AnimationPlayer
var anim_lock := 0.0
var _cur_anim := ""
var _hover := 0.0
## The alien weapon this enemy carries (and drops).
var weapon_id := ""
var gun: Node3D
var gun_muzzle: Node3D

# ------------------------------------------------ awareness (campaign only)
## Wave mode leaves `aware` off: every enemy is in combat from the start and
## always knows where the player is. Campaign squads (campaign/squad.gd) turn
## it on before adding the enemy: it then guards or patrols, notices the
## player by sight, noise and damage, searches when it loses them and walks
## back to its post. Combat is the wave-mode AI aimed at `known_pos`.
var aware := false
## dormant / guard / patrol / investigate / combat / search / return
var awareness := "combat"
## Where it stands guard (and returns to), and which way it faces there.
var post := Vector3.ZERO
var post_yaw := 0.0
## Patrol posts, walked in a loop; empty means guard `post`.
var route: Array = []
var route_i := 0
## Gives up the chase past leash + LEASH_SLACK m from `leash_home`.
var leash_home := Vector3.ZERO
var leash := 40.0
## The squad.gd that owns it (squad alerts), or null.
var squad = null
## Detection meter, 0..1: Investigate at 0.5, Combat at 1.
var detect := 0.0
var known_pos := Vector3.ZERO
var unseen_t := 0.0
## Time spent in the current awareness state.
var aware_t := 0.0
## A squad alert arriving after a short delay (< 0 = none).
var alert_in := -1.0
var alert_pos := Vector3.ZERO
## Set by the director 90-150 m out: calm enemies update at 2 Hz.
var think_slow := false
## Campaign hazards, set by campaign/director.gd (1.0 in wave mode): sight
## range (spore fog) and shield recharge (blight) multipliers.
var sight_mult := 1.0
var shield_boost := 1.0
var _slow_acc := 0.0
var _pause_t := 0.0
var _sweep_t := 0.0
## Debug marker over its head: "?" while detecting, "!" in combat.
var marker: Label3D
var _marker_key := ""

const SIGHT := 35.0
const SIGHT_LANCER := 60.0
const SIGHT_CONE := 0.5736   # cos(55 deg): a 110 deg cone
const LEASH_SLACK := 20.0
const UNSEEN_SEARCH := 8.0
const SEARCH_TIME := 8.0
const INVESTIGATE_TIME := 10.0
const SQUAD_ALERT_RANGE := 30.0
const SQUAD_ALERT_DELAY := 0.5
const CALM_SPEED := {"dormant": 0.0, "guard": 0.5, "patrol": 0.4, "investigate": 0.65, "search": 0.75, "return": 0.55}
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


func setup(t: String, w: int) -> void:
	type = t
	wave = w
	var shield_scale := 1.0 + maxf(0.0, w - 4) * 0.06
	dmg_mult = minf(1.0 + (w - 1) * 0.04, 1.6)
	match type:
		"stalker":
			max_health = 50.0
			max_shield = 0.0
			speed = 7.2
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
	max_health *= Difficulty.v("hp")
	max_shield *= Difficulty.v("hp")
	dmg_mult *= Difficulty.v("dmg")
	weapon_id = Weapons.ENEMY_WEAPON.get(type, "")
	health = max_health
	shield = max_shield
	fire_cd = randf_range(1.0, 2.5)


func is_alive() -> bool:
	return alive


func _ready() -> void:
	_ensure_meshes()
	add_to_group("enemy")
	add_to_group("damageable")
	collision_layer = 4
	collision_mask = 1 | 2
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
	agent.path_desired_distance = 0.9
	agent.target_desired_distance = 1.2
	agent.radius = radius
	agent.height = height
	agent.path_max_distance = 4.0
	agent.set_navigation_map(nav_map_for(get_world_3d(), radius, height))
	add_child(agent)
	_build_visual()
	_arm()
	goal = global_position
	if aware:
		add_to_group("aware")
		known_pos = global_position
		_make_marker()
	if type == "bulwark":
		Sfx.play_at(self, "roar", global_position, 6.0, 0.9)


# ---------------------------------------------------------------- visuals

func _part(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3, scl := Vector3.ONE, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.scale = scl
	mi.rotation = rot
	parent.add_child(mi)
	return mi


func _pivot(parent: Node3D, pos: Vector3) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	parent.add_child(n)
	return n


func _build_visual() -> void:
	visual = Node3D.new()
	add_child(visual)
	skin_mat = Shaders.enemy_skin(Color(0.2, 0.2, 0.2), Color(1, 0.2, 0.8), 1.0)
	glow_mat = StandardMaterial3D.new()
	glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dark_mat = Shaders.enemy_skin(Color(0.08, 0.08, 0.08), Color(1, 0.2, 0.8), 0.35)
	var dark := dark_mat
	var glow_col := Color(1, 0.2, 0.8)
	match type:
		"stalker":
			skin_mat.set_shader_parameter("albedo", Color(0.45, 0.22, 0.1))
			dark.set_shader_parameter("albedo", Color(0.15, 0.08, 0.05))
			glow_col = Color(1.0, 0.75, 0.1)
			glow_mat.albedo_color = glow_col * 3.0
			# low hunched quadruped
			_part(visual, M_CAP, skin_mat, Vector3(0, 0.75, 0), Vector3(0.75, 0.45, 0.75), Vector3(PI / 2, 0, 0))
			for i in 4:
				_part(visual, M_CONE, dark, Vector3(0, 1.05, 0.35 - i * 0.25), Vector3(0.18, 0.35, 0.18), Vector3(-0.5, 0, 0))
			var head := _part(visual, M_SPH, skin_mat, Vector3(0, 0.8, -0.65), Vector3(0.45, 0.38, 0.55))
			head.name = "Head"
			for s in [-1.0, 1.0]:
				_part(visual, M_SPH, glow_mat, Vector3(0.12 * s, 0.86, -0.88), Vector3.ONE * 0.09)
				_part(visual, M_CONE, dark, Vector3(0.14 * s, 0.68, -0.92), Vector3(0.07, 0.3, 0.07), Vector3(PI * 0.6, 0, 0))
			for corner in [Vector3(-0.3, 0.7, -0.35), Vector3(0.3, 0.7, -0.35), Vector3(-0.3, 0.7, 0.35), Vector3(0.3, 0.7, 0.35)]:
				var hip := _pivot(visual, corner)
				_part(hip, M_BOX, dark, Vector3(0, -0.35, 0), Vector3(0.12, 0.75, 0.12))
				legs.append(hip)
		"trooper":
			skin_mat.set_shader_parameter("albedo", Color(0.12, 0.2, 0.2))
			dark.set_shader_parameter("albedo", Color(0.06, 0.08, 0.08))
			glow_col = Color(1.0, 0.2, 0.75)
			glow_mat.albedo_color = glow_col * 3.0
			var torso := _part(visual, M_CAP, skin_mat, Vector3(0, 1.15, 0.05), Vector3(0.62, 0.38, 0.5), Vector3(-0.25, 0, 0))
			torso.name = "Torso"
			_part(visual, M_BOX, glow_mat, Vector3(0, 1.15, -0.2), Vector3(0.08, 0.5, 0.05), Vector3(-0.25, 0, 0))
			_part(visual, M_SPH, skin_mat, Vector3(0, 1.58, -0.12), Vector3(0.36, 0.34, 0.4))
			for e in [Vector3(-0.09, 1.62, -0.3), Vector3(0.09, 1.62, -0.3), Vector3(0, 1.7, -0.28)]:
				_part(visual, M_SPH, glow_mat, e, Vector3.ONE * 0.07)
			for i in 3:
				_part(visual, M_CONE, dark, Vector3(0, 1.45 - i * 0.25, 0.3), Vector3(0.12, 0.3, 0.12), Vector3(0.9, 0, 0))
			for s in [-1.0, 1.0]:
				var hip := _pivot(visual, Vector3(0.18 * s, 0.75, 0))
				_part(hip, M_BOX, dark, Vector3(0, -0.37, 0.05), Vector3(0.14, 0.78, 0.16), Vector3(0.15, 0, 0))
				legs.append(hip)
				var sh := _pivot(visual, Vector3(0.38 * s, 1.35, -0.05))
				_part(sh, M_BOX, dark, Vector3(0, -0.28, 0), Vector3(0.1, 0.55, 0.1))
				arms.append(sh)
			# arm cannon (organic growth)
			_part(visual, M_CAP, skin_mat, Vector3(0.38, 1.05, -0.35), Vector3(0.18, 0.25, 0.18), Vector3(PI / 2, 0, 0))
			_part(visual, M_SPH, glow_mat, Vector3(0.38, 1.05, -0.62), Vector3.ONE * 0.1)
		"bulwark":
			skin_mat.set_shader_parameter("albedo", Color(0.22, 0.25, 0.12))
			dark.set_shader_parameter("albedo", Color(0.1, 0.1, 0.06))
			glow_col = Color(0.4, 1.0, 0.3)
			glow_mat.albedo_color = glow_col * 3.0
			_part(visual, M_CAP, skin_mat, Vector3(0, 1.7, 0), Vector3(1.5, 0.75, 1.1))
			_part(visual, M_SPH, glow_mat, Vector3(0, 1.75, -0.5), Vector3(0.35, 0.35, 0.2))
			for s in [-1.0, 1.0]:
				_part(visual, M_BOX, dark, Vector3(0.55 * s, 2.25, 0), Vector3(0.7, 0.35, 0.9), Vector3(0, 0, 0.35 * s))
			_part(visual, M_SPH, skin_mat, Vector3(0, 2.35, -0.35), Vector3(0.5, 0.42, 0.5))
			for e in [Vector3(-0.12, 2.4, -0.58), Vector3(0.12, 2.4, -0.58)]:
				_part(visual, M_SPH, glow_mat, e, Vector3.ONE * 0.09)
			# mortar sac on back
			_part(visual, M_SPH, glow_mat, Vector3(0, 2.3, 0.6), Vector3(0.6, 0.6, 0.55))
			for i in 5:
				_part(visual, M_CONE, dark, Vector3(-0.5 + i * 0.25, 2.55, 0.25), Vector3(0.16, 0.5, 0.16), Vector3(0.4, 0, 0))
			for s in [-1.0, 1.0]:
				var hip := _pivot(visual, Vector3(0.45 * s, 1.0, 0))
				_part(hip, M_BOX, dark, Vector3(0, -0.5, 0), Vector3(0.38, 1.05, 0.42))
				legs.append(hip)
				var sh := _pivot(visual, Vector3(0.95 * s, 2.0, -0.1))
				_part(sh, M_BOX, dark, Vector3(0, -0.6, 0), Vector3(0.35, 1.2, 0.35))
				_part(sh, M_SPH, skin_mat, Vector3(0, -1.25, 0), Vector3.ONE * 0.5)
				arms.append(sh)
		"lancer":
			skin_mat.set_shader_parameter("albedo", Color(0.18, 0.14, 0.2))
			dark.set_shader_parameter("albedo", Color(0.07, 0.05, 0.08))
			glow_col = Color(1.0, 0.15, 0.1)
			glow_mat.albedo_color = glow_col * 3.0
			_part(visual, M_CAP, skin_mat, Vector3(0, 1.3, 0), Vector3(0.42, 0.42, 0.35))
			_part(visual, M_SPH, skin_mat, Vector3(0, 1.85, -0.05), Vector3(0.28, 0.4, 0.3))
			_part(visual, M_SPH, glow_mat, Vector3(0, 1.88, -0.2), Vector3(0.18, 0.06, 0.06))
			_part(visual, M_CONE, dark, Vector3(0, 2.15, 0.05), Vector3(0.12, 0.4, 0.12), Vector3(-0.3, 0, 0))
			for s in [-1.0, 1.0]:
				var hip := _pivot(visual, Vector3(0.14 * s, 0.85, 0))
				_part(hip, M_BOX, dark, Vector3(0, -0.42, 0), Vector3(0.1, 0.88, 0.12))
				legs.append(hip)
			# long beam rifle
			_part(visual, M_BOX, dark, Vector3(0.3, 1.4, -0.45), Vector3(0.1, 0.12, 1.2))
			_part(visual, M_SPH, glow_mat, Vector3(0.3, 1.4, -1.05), Vector3.ONE * 0.08)
			beam_root = Node3D.new()
			beam_root.position = Vector3(0.3, 1.4, -1.05)
			add_child(beam_root)
			beam_mat = StandardMaterial3D.new()
			beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			beam_mat.albedo_color = Color(3.0, 0.2, 0.1, 0.6)
			var beam := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(0.02, 0.02, 1.0)
			beam.mesh = bm
			beam.position.z = -0.5
			beam.material_override = beam_mat
			beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			beam_root.add_child(beam)
			beam_root.visible = false
	skin_mat.set_shader_parameter("glow", glow_col)
	dark_mat.set_shader_parameter("glow", glow_col)
	if ModelKit.enabled:
		_use_kit_model(glow_col)
	var l := OmniLight3D.new()
	l.light_color = glow_col
	l.light_energy = 0.6
	l.omni_range = 2.5
	l.position = Vector3(0, head_y, -0.4)
	visual.add_child(l)
	if max_shield > 0.0:
		shell = MeshInstance3D.new()
		shell.mesh = M_SPH
		shell.scale = Vector3(radius * 2.8, height * 1.15, radius * 2.8)
		shell.position.y = height * 0.5
		shell_mat = StandardMaterial3D.new()
		shell_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		shell_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		shell_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		shell_mat.albedo_color = Color(0.6, 0.4, 1.0, 0.0)
		shell.material_override = shell_mat
		shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(shell)


## Gives the enemy its weapon model: in the robot's hand (or slung under its
## body) for asset-pack models, at the arm for the procedural ones.
func _arm() -> void:
	if weapon_id == "":
		return
	gun = Weapons.model(weapon_id)
	gun_muzzle = Node3D.new()
	gun_muzzle.position = gun.get_meta("muzzle")
	gun.add_child(gun_muzzle)
	var size: float = {"stalker": 2.2, "trooper": 1.9, "bulwark": 2.4, "lancer": 1.9}.get(type, 1.8)
	if model.is_empty():
		var at: Vector3 = {"stalker": Vector3(0, 0.95, -0.55), "trooper": Vector3(0.38, 1.05, -0.3),
			"bulwark": Vector3(0.95, 1.0, -0.4), "lancer": Vector3(0.3, 1.4, -0.3)}.get(type, Vector3(0.3, 1.1, -0.3))
		gun.position = at
		gun.scale = Vector3.ONE * size
		visual.add_child(gun)
		return
	var sk: Skeleton3D = null
	var found: Array = (model.root as Node).find_children("*", "Skeleton3D", true, false)
	if not found.is_empty():
		sk = found[0]
	var mech := ""
	for k in HOLD_BONE:
		if (model.root as Node).find_child(k, true, false) != null:
			mech = k
	var bone: String = HOLD_BONE.get(mech, "Body")
	if sk == null or sk.find_bone(bone) < 0:
		gun.position = Vector3(0.3, 1.2, -0.4)
		gun.scale = Vector3.ONE * size
		visual.add_child(gun)
		return
	var att := BoneAttachment3D.new()
	att.bone_name = bone
	sk.add_child(att)
	att.add_child(gun)
	gun.visible = false
	_fit_gun.call_deferred(att, size)


## Once the bone has a pose: undo the skeleton's scale and point the gun
## the way the enemy faces.
func _fit_gun(att: Node3D, size: float) -> void:
	await get_tree().process_frame
	if not is_instance_valid(att) or not is_instance_valid(gun):
		return
	var pb := att.global_transform.basis
	var want := global_transform.basis.scaled(Vector3.ONE * size)
	gun.transform.basis = pb.inverse() * want
	# stalker: turret on its back; lancer: slung under the eye; others: held out front
	var offset: Vector3 = {"stalker": Vector3(0, 0.55, -0.2), "lancer": Vector3(0, -0.5, -0.05)}.get(type, Vector3(0.1, -0.05, -0.42))
	gun.position = pb.inverse() * (global_transform.basis * offset)
	gun.visible = true


func _use_kit_model(glow_col: Color) -> void:
	for c in visual.get_children():
		c.free()
	legs.clear()
	arms.clear()
	model = ModelKit.enemy(type, glow_col)
	anim = model.anim
	_hover = model.hover
	visual.add_child(model.root)
	model.root.position.y = _hover
	if type == "lancer":
		# the drone's eye is the emitter
		head_y = _hover + 0.55
		beam_root.position = Vector3(0, _hover + 0.5, -0.5)


## Plays a one-shot animation (shoot, melee, hit...) and holds it for `hold` seconds.
func _anim_action(key: String, hold := 0.35, speed := 1.0) -> void:
	if anim == null or not model.anims.has(key):
		return
	var n: String = model.anims[key]
	anim.play(n, 0.08, speed)
	anim.seek(0.0, true)
	_cur_anim = n
	anim_lock = hold


func _anim_loop(key: String, speed := 1.0, blend := 0.2) -> void:
	if anim == null:
		return
	var n: String = model.anims.get(key, model.anims.idle)
	anim.speed_scale = speed
	if n != _cur_anim:
		anim.play(n, blend)
		_cur_anim = n


# ---------------------------------------------------------------- damage

func take_damage(amount: float, kind: String, from: Vector3, hit_pos = null) -> String:
	if not alive:
		return ""
	var ms := 1.0
	var mh := 1.0
	match kind:
		"ballistic":
			ms = 0.75
			mh = 1.0
		"plasma":
			ms = 1.9
			mh = 0.7
		"melee":
			ms = 1.2
	var headshot := false
	if hit_pos is Vector3 and kind == "ballistic" and shield <= 0.0:
		if (hit_pos as Vector3).y > global_position.y + head_y - 0.15:
			amount *= 2.5
			headshot = true
	var leftover := amount
	if shield > 0.0:
		var sd := amount * ms
		if sd >= shield:
			leftover = (sd - shield) / ms
			shield = 0.0
			_shield_break()
		else:
			shield -= sd
			leftover = 0.0
			shell_t = 0.25
			Sfx.play_at(self, "shield_hit", global_position + Vector3.UP, -6.0)
	shield_delay = 5.0 if type != "bulwark" else 6.0
	if leftover > 0.0:
		health -= leftover * mh
		flash_t = 0.1
		if anim_lock <= 0.0 and health > 0.0 and randf() < 0.5:
			_anim_action("hit", 0.2)
	# react: being shot pulls attention / makes troopers dodge
	if state == "fight" and randf() < 0.3:
		strafe_dir = -strafe_dir
	# aware enemies turn on whoever hurt them (a kill in one shot stays quiet:
	# the shot's own noise is what reaches the squad)
	if aware and health > 0.0:
		alert(from)
	if health <= 0.0:
		headshot_kill = headshot
		_die(from)
		return "headshot_kill" if headshot else "kill"
	if headshot:
		Effects.burst(self, hit_pos, Vector3.UP, Color(1, 0.4, 0.8), 6, 4.0, 0.3, 0.05)
		return "headshot"
	return "hit"


func _shield_break() -> void:
	shell_t = 0.6
	Sfx.play_at(self, "shield_break", global_position + Vector3.UP, 0.0)
	Effects.burst(self, global_position + Vector3.UP * height * 0.6, Vector3.UP, Color(0.6, 0.4, 1.0), 18, 6.0, 0.5, 0.06, 4.0, 180.0)
	if type == "trooper" and randf() < 0.75:
		state = "retreat"
		state_t = randf_range(2.5, 4.0)
		repath_t = 0.0


func apply_knockback(v: Vector3) -> void:
	knock += v * (0.3 if type == "bulwark" else 1.0)


func _die(_from: Vector3) -> void:
	alive = false
	if marker != null:
		marker.visible = false
	remove_from_group("aware")
	if squad != null:
		squad.member_died(self)
	remove_from_group("enemy")
	remove_from_group("damageable")
	collider.set_deferred("disabled", true)
	if beam_root:
		beam_root.visible = false
	Sfx.play_at(self, "enemy_die", global_position + Vector3.UP, 0.0, 1.3 if type == "stalker" else (0.7 if type == "bulwark" else 1.0))
	Effects.burst(self, global_position + Vector3.UP * height * 0.5, Vector3.UP, glow_mat.albedo_color / 3.0, 20, 5.0, 0.7, 0.07, 9.8, 120.0)
	_drop()
	died.emit(self)
	var tw := create_tween()
	tw.set_parallel(true)
	if not model.is_empty() and model.anims.has("death"):
		anim.speed_scale = 1.0
		anim.play(model.anims.death, 0.1)
		_cur_anim = model.anims.death
		(model.overlay as ShaderMaterial).set_shader_parameter("glow_amount", 0.25)
		tw.tween_interval(1.9)
	elif not model.is_empty():
		# drone: drops out of the air and rolls
		anim.pause()
		(model.overlay as ShaderMaterial).set_shader_parameter("glow_amount", 0.15)
		tw.tween_property(model.root, "position:y", 0.45, 0.45).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
		tw.tween_property(model.root, "rotation", Vector3(1.1, 0.0, 0.7), 0.45)
		tw.chain().tween_interval(1.2)
	else:
		tw.tween_property(visual, "rotation:x", -PI / 2 * 0.9, 0.5).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
		tw.tween_property(visual, "position:y", -0.2, 0.5)
		tw.chain().tween_interval(1.2)
	tw.chain().tween_property(visual, "position:y", -2.5, 1.0)
	tw.chain().tween_callback(queue_free)
	if shell:
		shell.visible = false


func _drop() -> void:
	_drop_weapon()
	var r := randf() / Difficulty.v("drops")
	var k := ""
	var bonus := 0.15 if type == "bulwark" else 0.0
	if r < 0.32 + bonus:
		k = "ammo"
	elif r < 0.45 + bonus:
		k = "grenade"
	elif r < 0.55 + bonus * 2.0:
		k = "health"
	if k == "":
		return
	var p := PickupScript.new()
	p.kind = k
	get_parent().add_child(p)
	p.global_position = global_position + Vector3.UP * 0.1


## Every Thorn drops its weapon, partly charged.
func _drop_weapon() -> void:
	if weapon_id == "":
		return
	var at := global_position + Vector3.UP * 1.0
	if gun != null and is_instance_valid(gun):
		if gun.is_inside_tree():
			at = gun.global_position
		gun.visible = false
	var p := WeaponPickup.new()
	p.state = Weapons.new_state(weapon_id, randf_range(0.35, 0.85))
	get_parent().add_child(p)
	p.global_position = at
	p.drop_velocity = Vector3(randf_range(-1.5, 1.5), 2.5, randf_range(-1.5, 1.5))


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
	var player_alive: bool = player.is_alive()
	var to_p := player.global_position - global_position
	to_p.y = 0.0
	var dist := to_p.length()
	los_t -= delta
	if los_t <= 0.0:
		los_t = 0.2
		los = _check_los() if not aware or (not slow and _could_see(dist, to_p)) else false
	if slow:
		_slow_acc += delta
		if _slow_acc >= 0.5:
			_aware(_slow_acc, dist, player_alive)
			_slow_acc = 0.0
	elif aware:
		_slow_acc = 0.0
		_aware(delta, dist, player_alive)
	if player_alive and awareness == "combat":
		_think(delta, dist, to_p)
	elif not aware or not player_alive:
		goal = global_position
	# steering
	repath_t -= delta
	if repath_t <= 0.0:
		repath_t = 2.0 if slow else 0.3
		agent.target_position = goal
	var move_dir := Vector3.ZERO
	if not agent.is_navigation_finished():
		var nxt := agent.get_next_path_position()
		# NavigationAgent3D counts a waypoint reached within
		# path_desired_distance in 3D. A zone's coarse navmesh floats up to
		# ~1 m over hollows (a creek bed, the slope below the crash site), so
		# a waypoint straight overhead was never reached and the enemy
		# circled under it. Lower the path to the enemy's height (the
		# offset is subtracted from every path point): the test is then
		# horizontal. get_next_path_position() already applied the old one.
		agent.path_height_offset = clampf(nxt.y + agent.path_height_offset - global_position.y, -2.0, 2.0)
		move_dir = nxt - global_position
		move_dir.y = 0.0
		if move_dir.length_squared() > 0.0001:
			move_dir = move_dir.normalized()
	if not slow:
		move_dir += _separation() * 0.8
	if move_dir.length() > 1.0:
		move_dir = move_dir.normalized()
	var spd := speed
	if awareness != "combat":
		spd *= float(CALM_SPEED[awareness])
	if state == "retreat":
		spd *= 1.25
	if type == "lancer" and charge_t > 0.0:
		spd *= 0.2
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
	_unstick(delta, move_dir)
	# facing
	if awareness != "combat":
		rotation.y = lerp_angle(rotation.y, _calm_yaw(), minf(4.0 * delta, 1.0))
	else:
		var face := to_p if (los or dist < 12.0) and player_alive else Vector3(velocity.x, 0, velocity.z)
		if face.length_squared() > 0.01:
			var yaw := atan2(-face.x, -face.z)
			rotation.y = lerp_angle(rotation.y, yaw, 8.0 * delta)
	if player_alive and awareness == "combat":
		_combat(delta, dist)
	if marker != null:
		_update_marker()
	_animate(delta)


func _unstick(delta: float, move_dir: Vector3) -> void:
	# hop over small ledges we walk into
	if is_on_floor() and is_on_wall() and move_dir.length_squared() > 0.25 and not leaping:
		var n := get_wall_normal()
		if n.dot(move_dir) < -0.5:
			velocity.y = 4.5
	# detect stalls: wanting to move but not making progress
	var moved := Vector2(global_position.x - _last_pos.x, global_position.z - _last_pos.z).length()
	_last_pos = global_position
	if move_dir.length_squared() > 0.25 and moved < speed * delta * 0.25:
		stuck_t += delta
	else:
		stuck_t = maxf(stuck_t - delta * 2.0, 0.0)
	# dithering: Godot's navmesh A* scores polygons by their entry points, so
	# near a big polygon's edge it can return a long detour from one spot and
	# the short way from a step further on. With a repath every 0.3 s the
	# enemy turns back and forth between the two at full speed and never gets
	# anywhere (the city yard's barrier corner did this to bulwarks). Heading
	# somewhere far but no further from where it was a few seconds ago: stop
	# repathing and follow the route it's on out of there.
	var far := Vector2(goal.x - global_position.x, goal.z - global_position.z).length() > PROGRESS_GOAL
	_prog_t += delta
	if not far or leaping or slam_t > 0.0 or charge_t > 0.0:
		_prog_t = 0.0
		_prog_pos = global_position
	elif _prog_t >= PROGRESS_WINDOW:
		if Vector2(global_position.x - _prog_pos.x, global_position.z - _prog_pos.z).length() < PROGRESS_MIN:
			_commit_ahead()
		_prog_t = 0.0
		_prog_pos = global_position
	if stuck_t > 1.2:
		stuck_t = 0.0
		var a := randf() * TAU
		goal = _nav_point(global_position + Vector3(cos(a), 0, sin(a)) * 5.0)
		agent.target_position = goal
		repath_t = 1.5
		if is_on_floor():
			velocity = Vector3(cos(a) * speed, 4.5, sin(a) * speed)
		else:
			# wedged off the ground (e.g. against a door frame): push sideways
			# and down instead of hopping further into it
			velocity = Vector3(cos(a) * speed, minf(velocity.y, -2.0), sin(a) * speed)


## Heads for the point COMMIT_AHEAD metres further along the current path and
## holds that target for COMMIT_TIME seconds, so a flip-flopping route can't
## turn the enemy around again. Without a path, the random stall hop instead.
func _commit_ahead() -> void:
	var path := agent.get_current_navigation_path()
	var i := agent.get_current_navigation_path_index()
	if i < 0 or i >= path.size():
		stuck_t = 1.3
		return
	var from := global_position
	var left := COMMIT_AHEAD
	var target := path[path.size() - 1]
	while i < path.size():
		var d := from.distance_to(path[i])
		if d >= left:
			target = from.lerp(path[i], left / d)
			break
		left -= d
		from = path[i]
		i += 1
	agent.target_position = target
	repath_t = COMMIT_TIME


func _timers(delta: float) -> void:
	state_t -= delta
	strafe_t -= delta
	melee_cd -= delta
	leap_cd -= delta
	vocal_cd -= delta
	shield_delay -= delta
	if shield_delay <= 0.0 and shield < max_shield:
		shield = minf(max_shield, shield + shield_rate * shield_boost * delta)
	if flash_t > 0.0:
		flash_t -= delta
	skin_mat.set_shader_parameter("flash", 1.0 if flash_t > 0.0 else 0.0)
	if not model.is_empty():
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


func _nav_point(p: Vector3) -> Vector3:
	return NavigationServer3D.map_get_closest_point(agent.get_navigation_map(), p)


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
	var r := SIGHT_LANCER if type == "lancer" else SIGHT
	if night:
		var lit: bool = player.get("flashlight") != null and player.flashlight.visible
		r *= 1.4 if lit else 0.6
	if awareness == "dormant":
		r *= 0.35
	return r * sight_mult


## Whether the player is inside its sight range and view cone (the ray test
## comes after). In combat it tracks the player all round to twice its sight
## range; investigating or searching it looks wider.
func _could_see(dist: float, to_p: Vector3) -> bool:
	if awareness == "combat":
		return dist <= sight_range() * 2.0
	if dist > sight_range():
		return false
	if dist < 3.0:
		return true
	var fwd := -global_transform.basis.z
	var cone := SIGHT_CONE if awareness in ["dormant", "guard", "patrol", "return"] else 0.0
	return Vector3(fwd.x, 0, fwd.z).normalized().dot(to_p / dist) >= cone


## Detection gained per second while it sees the player: full in 0.4 s up
## close, 2.5 s at the edge of sight, half as fast against a crouching player,
## half again for one standing in undergrowth, half again faster when it is
## already looking for them.
func detect_rate(dist: float) -> float:
	var rate := 1.0 / lerpf(0.4, 2.5, clampf(dist / sight_range(), 0.0, 1.0))
	if player.get("crouching"):
		rate *= 0.5
	if is_instance_valid(cover) and cover.in_foliage(player.global_position):
		rate *= 0.5
	if awareness in ["investigate", "search"]:
		rate *= 1.5
	return rate


func _aware(delta: float, dist: float, player_alive: bool) -> void:
	aware_t += delta
	if alert_in >= 0.0:
		alert_in -= delta
		if alert_in < 0.0:
			alert(alert_pos)
	if awareness == "combat":
		if los and player_alive:
			known_pos = player.global_position
			unseen_t = 0.0
		else:
			unseen_t += delta
		var far := global_position.distance_to(leash_home) > leash + LEASH_SLACK
		if not player_alive:
			_set_awareness("return")
		elif far and unseen_t > 2.0:
			_set_awareness("return")
		elif unseen_t > UNSEEN_SEARCH:
			_set_awareness("search")
		return
	if los and player_alive:
		detect = minf(detect + detect_rate(dist) * delta, 1.0)
		if detect >= 1.0:
			alert(player.global_position)
			return
		if detect >= 0.5 and awareness in ["dormant", "guard", "patrol", "return"]:
			investigate(player.global_position)
	else:
		detect = maxf(detect - 0.15 * delta, 0.0)
	match awareness:
		"dormant", "guard":
			goal = post
		"patrol":
			var p: Vector3 = route[route_i]
			goal = p
			if _flat(global_position, p) < 1.6:
				_pause_t += delta
				if _pause_t > 2.0:
					_pause_t = 0.0
					route_i = (route_i + 1) % route.size()
		"investigate":
			goal = _reachable(known_pos)
			if aware_t > INVESTIGATE_TIME:
				_set_awareness("return")
		"search":
			_sweep_t -= delta
			if _sweep_t <= 0.0:
				_sweep_t = randf_range(2.0, 3.5)
				var a := randf() * TAU
				goal = _reachable(_nav_point(known_pos + Vector3(cos(a), 0, sin(a)) * randf_range(3.0, 9.0)))
			if aware_t > SEARCH_TIME:
				_set_awareness("return")
		"return":
			goal = post
			if _flat(global_position, post) < 1.6:
				_set_awareness("patrol" if not route.is_empty() else "guard")


func _set_awareness(s: String) -> void:
	if s == awareness:
		return
	awareness = s
	aware_t = 0.0
	_pause_t = 0.0
	_sweep_t = 0.0
	repath_t = 0.0
	if s in ["guard", "patrol", "return"]:
		detect = minf(detect, 0.45)
	if s == "combat":
		unseen_t = 0.0
		state = "fight"
	else:
		# drop whatever attack was under way
		burst_left = 0
		charge_t = 0.0
		slam_t = 0.0
		if beam_root:
			beam_root.visible = false


## Straight into combat, aimed at `pos` (a sighting, the shooter, a noise up
## close); the squad follows.
func alert(pos: Vector3) -> void:
	if not aware or not alive:
		return
	known_pos = pos
	unseen_t = 0.0
	detect = 1.0
	alert_in = -1.0
	if awareness != "combat":
		_set_awareness("combat")
		if squad != null:
			squad.member_alerted(self, pos)


## A squad mate went into combat: follow after a short delay.
func alert_later(pos: Vector3, delay := SQUAD_ALERT_DELAY) -> void:
	if not aware or not alive or awareness == "combat" or alert_in >= 0.0:
		return
	alert_pos = pos
	alert_in = delay


## Go and look at `pos` (a glimpse or a distant noise).
func investigate(pos: Vector3) -> void:
	if not aware or not alive or awareness == "combat":
		return
	known_pos = pos
	detect = maxf(detect, 0.5)
	if awareness != "investigate":
		_set_awareness("investigate")
	else:
		aware_t = 0.0   # a fresh lead restarts the clock


## A noise at `pos` audible to `radius` m (the campaign calls this on the
## "aware" group: player_combat.gd for shots, effects.gd for explosions).
## Inside a third of the radius it means combat; otherwise investigate.
func hear(pos: Vector3, radius: float) -> void:
	if not alive or not aware:
		return
	var d := global_position.distance_to(pos)
	if awareness == "dormant":
		radius *= 0.5
	if d > radius:
		return
	if awareness == "combat":
		if not los:
			known_pos = pos
			unseen_t = 0.0
		return
	if d < radius / 3.0:
		alert(pos)
	else:
		investigate(pos)


## Where to face when not fighting: along its walk, else around its guard
## arc, else sweeping toward whatever it is looking into.
func _calm_yaw() -> float:
	var v := Vector2(velocity.x, velocity.z)
	if v.length() > 0.6:
		return atan2(-v.x, -v.y)
	match awareness:
		"investigate", "search":
			var d := known_pos - global_position
			return atan2(-d.x, -d.z) + sin(aware_t * 0.9) * 1.1
		"guard", "dormant":
			return post_yaw + sin(aware_t * 0.45 + float(get_instance_id() % 7)) * 0.8
	return rotation.y


## `p`, or the nearest point outside any raised barrier ring the enemy is not
## already inside.
func _reachable(p: Vector3) -> Vector3:
	for ex in exclusions:
		var c: Vector3 = ex[0]
		var r: float = ex[1]
		if _flat(p, c) < r + 2.0 and _flat(global_position, c) > r:
			if _flat(global_position, c) < r + 6.0:
				# already at the barrier: wait here (a shared point on the
				# ring had two of them shoving each other for it)
				return global_position
			var d := Vector3(p.x - c.x, 0, p.z - c.z)
			if d.length() < 0.1:
				d = Vector3(global_position.x - c.x, 0, global_position.z - c.z)
			p = c + d.normalized() * (r + 3.0)
	return p


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _make_marker() -> void:
	marker = Label3D.new()
	marker.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	marker.no_depth_test = true
	marker.fixed_size = true
	marker.pixel_size = 0.0018
	marker.font_size = 64
	marker.outline_size = 12
	marker.position = Vector3.UP * (height + 0.6)
	marker.visible = false
	add_child(marker)


## Debug detection feedback (the final HUD chevron comes later): a white "?"
## that firms up as detection fills, yellow while investigating or searching,
## red "!" in combat.
func _update_marker() -> void:
	var key := ""
	if not alive:
		key = ""
	elif awareness == "combat":
		key = "!"
	elif awareness in ["investigate", "search"]:
		key = "?y"
	elif detect > 0.04:
		key = "?%d" % int(detect * 5.0)
	if key == _marker_key:
		return
	_marker_key = key
	marker.visible = key != ""
	if key == "!":
		marker.text = "!"
		marker.modulate = Color(1.0, 0.2, 0.15)
	elif key == "?y":
		marker.text = "?"
		marker.modulate = Color(1.0, 0.8, 0.2)
	elif key != "":
		marker.text = "?"
		marker.modulate = Color(1, 1, 1, 0.35 + 0.65 * detect)


func _think(_delta: float, dist: float, to_p: Vector3) -> void:
	var dir := to_p.normalized() if dist > 0.01 else Vector3.FORWARD
	var perp := Vector3(-dir.z, 0, dir.x)
	# aware enemies chase where they last saw (or heard) the player
	var ppos: Vector3 = player.global_position if not aware or los else known_pos
	if aware:
		ppos = _reachable(ppos)
	match type:
		"stalker":
			goal = ppos
			if vocal_cd <= 0.0 and dist < 25.0:
				vocal_cd = randf_range(3.0, 6.0)
				Sfx.play_at(self, "screech", global_position, -2.0, randf_range(0.9, 1.2))
		"bulwark":
			if not los or dist > 16.0:
				goal = ppos
			else:
				if strafe_t <= 0.0:
					strafe_t = randf_range(2.0, 4.0)
					strafe_dir = -strafe_dir
				goal = _nav_point(global_position + perp * strafe_dir * 3.0 + dir * 1.5)
		_:
			if state == "retreat":
				if state_t <= 0.0 or shield >= max_shield * 0.9:
					state = "fight"
				elif repath_t <= 0.05:
					goal = _nav_point(global_position - dir * 8.0 + perp * strafe_dir * 4.0)
				return
			if not los or dist > max_range:
				goal = ppos
			elif dist < min_range:
				goal = _nav_point(global_position - dir * 6.0 + perp * strafe_dir * 2.0)
			else:
				if strafe_t <= 0.0:
					strafe_t = randf_range(1.2, 2.8)
					if randf() < 0.6:
						strafe_dir = -strafe_dir
					goal = _nav_point(global_position + perp * strafe_dir * randf_range(3.0, 6.0))


func _separation() -> Vector3:
	var push := Vector3.ZERO
	for e in get_tree().get_nodes_in_group("enemy"):
		if e == self:
			continue
		var d: Vector3 = global_position - (e as Node3D).global_position
		d.y = 0.0
		var l := d.length()
		var min_d: float = radius + e.radius + 0.4
		if l < min_d and l > 0.001:
			push += d / l * (1.0 - l / min_d)
	return push


func _slam(dist: float) -> void:
	Effects.burst(self, global_position, Vector3.UP, Color(0.5, 0.4, 0.3), 20, 6.0, 0.6, 0.12, 12.0, 80.0, 0.5)
	Effects.flash(self, global_position + Vector3.UP, Color(0.4, 1.0, 0.3), 4.0, 6.0, 0.3)
	Sfx.play_at(self, "melee", global_position, 6.0, 0.6)
	if dist > SLAM_REACH:
		return
	player.take_damage(35.0 * dmg_mult, "melee", global_position, null)
	if player.has_method("apply_knockback"):
		var kd: Vector3 = (player.global_position - global_position).normalized()
		player.apply_knockback(kd * 9.0 + Vector3.UP * 4.0)


func _combat(delta: float, dist: float) -> void:
	match type:
		"stalker":
			# Spitter shots on the approach, then the pounce
			if los and dist > 6.0 and dist < 26.0 and not leaping:
				fire_cd -= delta
				if fire_cd <= 0.0:
					fire_cd = randf_range(1.1, 2.0) * Difficulty.v("fire_delay")
					_shoot_bolt(Color(1.0, 0.7, 0.15), 5.0, 48.0)
			if dist < 1.8 and melee_cd <= 0.0:
				melee_cd = 1.0
				_anim_action("melee", 0.35)
				player.take_damage(18.0 * dmg_mult, "melee", global_position, null)
				Sfx.play_at(self, "melee", global_position, 0.0)
			elif los and dist > 3.0 and dist < 9.0 and leap_cd <= 0.0 and is_on_floor():
				leap_cd = randf_range(2.5, 4.0)
				var d: Vector3 = (player.global_position - global_position)
				d.y = 0.0
				var lv := d.normalized() * minf(d.length() * 1.6, 13.0)
				velocity = Vector3(lv.x, 5.0, lv.z)
				leaping = true
				leap_t = 0.25
				_anim_action("leap", 0.5)
				Sfx.play_at(self, "screech", global_position, 2.0, 1.4)
		"trooper":
			if burst_left > 0:
				burst_cd -= delta
				if burst_cd <= 0.0:
					burst_left -= 1
					burst_cd = 0.13
					_shoot_bolt()
				return
			if los and dist < max_range + 8.0 and state != "retreat":
				fire_cd -= delta
				if fire_cd <= 0.0:
					fire_cd = randf_range(1.5, 2.5) / minf(dmg_mult, 1.3) * Difficulty.v("fire_delay")
					burst_left = 3 if wave < 6 else 4
					burst_cd = 0.0
		"bulwark":
			# ground slam: a short telegraphed wind-up (roar + glow), then it
			# lands on whoever is still in reach
			if slam_t > 0.0:
				slam_t -= delta
				if slam_t <= 0.0:
					_slam(dist)
				return
			if dist < SLAM_RANGE and melee_cd <= 0.0:
				melee_cd = 2.0 + SLAM_WINDUP
				slam_t = SLAM_WINDUP
				_anim_action("melee", SLAM_WINDUP + 0.55)
				Sfx.play_at(self, "roar", global_position, 3.0, 1.3)
				Effects.flash(self, global_position + Vector3.UP * 2.2, Color(1.0, 0.45, 0.15), 3.0, 5.0, SLAM_WINDUP)
				return
			if los and dist > 6.0 and dist < 42.0:
				fire_cd -= delta
				if fire_cd <= 0.0:
					fire_cd = randf_range(2.6, 3.6) * Difficulty.v("fire_delay")
					_lob_mortar()
		"lancer":
			if charge_t > 0.0:
				charge_t -= delta
				var target: Vector3 = player.global_position + Vector3.UP * 1.2
				# tracking slows in the last moments so the player can dodge
				var track := 10.0 if charge_t > 0.45 else 1.2
				beam_aim = beam_aim.lerp(target, clampf(track * delta, 0.0, 1.0))
				_update_beam(charge_t < 0.45)
				if charge_t <= 0.0:
					_fire_beam()
				return
			if los and dist < max_range + 10.0:
				fire_cd -= delta
				if fire_cd <= 0.0:
					fire_cd = randf_range(4.0, 5.5) * Difficulty.v("fire_delay")
					charge_t = 1.4
					_anim_action("charge", 1.4)
					beam_aim = player.global_position + Vector3.UP * 1.2
					beam_root.visible = true
					Sfx.play_at(self, "lancer_charge", global_position, 2.0)


func _muzzle() -> Vector3:
	if gun_muzzle != null and is_instance_valid(gun_muzzle) and gun.visible:
		return gun_muzzle.global_position
	if not model.is_empty():
		return global_transform * Vector3(0.3, 1.3, -0.65)
	return global_transform * Vector3(0.38, 1.05, -0.7)


func _shoot_bolt(col := Color(1.0, 0.2, 0.75), damage := 6.5, spd := 36.0) -> void:
	var from := _muzzle()
	var target: Vector3 = player.global_position + Vector3.UP * 1.1
	var t := from.distance_to(target) / spd
	target += player.velocity * t * 0.55
	var dir := (target - from).normalized()
	var spread := (0.035 + from.distance_to(target) * 0.0006) * Difficulty.v("spread")
	dir = (dir + Vector3(randf_range(-spread, spread), randf_range(-spread, spread) * 0.6, randf_range(-spread, spread))).normalized()
	var p := ProjectileScript.new()
	p.vel = dir * spd
	p.damage = damage * dmg_mult
	p.kind = "plasma"
	p.color = col
	p.size = 0.09
	p.from_player = false
	p.shooter = self
	p.source_pos = global_position
	get_parent().add_child(p)
	p.global_position = from
	Sfx.play_at(self, "enemy_bolt", from, -2.0)
	_anim_action("shoot", 0.3, 1.6)


func _lob_mortar() -> void:
	var from := _muzzle() if gun_muzzle != null and gun.visible else global_transform * Vector3(0, 2.6, 0.4)
	var target: Vector3 = player.global_position + player.velocity * 0.6
	var g := 14.0
	var tof := clampf(from.distance_to(target) / 14.0, 0.9, 2.4)
	var v := (target - from) / tof + Vector3.UP * 0.5 * g * tof
	var p := ProjectileScript.new()
	p.vel = v
	p.grav = g
	p.damage = 42.0 * dmg_mult
	p.kind = "explosive"
	p.blast_radius = 3.8
	p.color = Color(0.4, 1.0, 0.3)
	p.size = 0.28
	p.stretch = 1.4
	p.with_light = true
	p.life = 6.0
	p.shooter = self
	p.source_pos = global_position
	get_parent().add_child(p)
	p.global_position = from
	Sfx.play_at(self, "mortar", from, 3.0)
	_anim_action("shoot", 0.5)


func _update_beam(locked: bool) -> void:
	var from := beam_root.global_position
	var len := from.distance_to(beam_aim)
	var q := PhysicsRayQueryParameters3D.create(from, from + (beam_aim - from).normalized() * 120.0, 1 | 2)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		len = from.distance_to(hit.position)
	Effects.safe_look_at(beam_root, beam_aim)
	beam_root.scale = Vector3(1.0 if not locked else 2.0, 1.0 if not locked else 2.0, maxf(len, 0.1))
	beam_mat.albedo_color = Color(3.0, 0.2, 0.1, 0.35 + 0.4 * absf(sin(Time.get_ticks_msec() * 0.03))) if not locked else Color(4.0, 1.5, 1.0, 0.9)


func _fire_beam() -> void:
	beam_root.visible = false
	var from := beam_root.global_position
	var dir := (beam_aim - from).normalized()
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * 120.0, 1 | 2)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	var end := from + dir * 120.0
	if not hit.is_empty():
		end = hit.position
		var c: Object = hit.collider
		if c != null and c.has_method("take_damage"):
			c.take_damage(38.0 * dmg_mult, "plasma", global_position, end)
		Effects.impact(self, end, hit.normal, Color(1, 0.3, 0.1))
	Effects.tracer(self, from, end, Color(1.0, 0.35, 0.2), 0.08)
	Effects.flash(self, from, Color(1, 0.3, 0.2), 4.0, 6.0, 0.2)
	Sfx.play_at(self, "lancer_fire", from, 4.0)
	_anim_action("shoot", 0.4)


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
