extends RefCounted
## Procedural bodies, shields and weapons, and the optional robot models.

const Shaders = preload("res://scripts/shaders.gd")
const ModelKit = preload("res://scripts/model_kit.gd")
const Weapons = preload("res://scripts/weapons.gd")
const Enemy = preload("res://scripts/enemy/body.gd")


static func part(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3, scl := Vector3.ONE, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.scale = scl
	mi.rotation = rot
	parent.add_child(mi)
	return mi


static func build_visual(actor: Enemy) -> void:
	actor.visual = Node3D.new()
	actor.add_child(actor.visual)
	actor.skin_mat = Shaders.enemy_skin(Color(0.2, 0.2, 0.2), Color(1, 0.2, 0.8), 1.0)
	actor.glow_mat = StandardMaterial3D.new()
	actor.glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	actor.dark_mat = Shaders.enemy_skin(Color(0.08, 0.08, 0.08), Color(1, 0.2, 0.8), 0.35)
	var dark := actor.dark_mat
	var glow_col := Color(1, 0.2, 0.8)
	match actor.type:
		"stalker":
			actor.skin_mat.set_shader_parameter("albedo", Color(0.45, 0.22, 0.1))
			dark.set_shader_parameter("albedo", Color(0.15, 0.08, 0.05))
			glow_col = Color(1.0, 0.75, 0.1)
			actor.glow_mat.albedo_color = glow_col * 3.0
			# low hunched quadruped
			part(actor.visual, actor.M_CAP, actor.skin_mat, Vector3(0, 0.75, 0), Vector3(0.75, 0.45, 0.75), Vector3(PI / 2, 0, 0))
			for i in 4:
				part(actor.visual, actor.M_CONE, dark, Vector3(0, 1.05, 0.35 - i * 0.25), Vector3(0.18, 0.35, 0.18), Vector3(-0.5, 0, 0))
			var head := part(actor.visual, actor.M_SPH, actor.skin_mat, Vector3(0, 0.8, -0.65), Vector3(0.45, 0.38, 0.55))
			head.name = "Head"
			for s in [-1.0, 1.0]:
				part(actor.visual, actor.M_SPH, actor.glow_mat, Vector3(0.12 * s, 0.86, -0.88), Vector3.ONE * 0.09)
				part(actor.visual, actor.M_CONE, dark, Vector3(0.14 * s, 0.68, -0.92), Vector3(0.07, 0.3, 0.07), Vector3(PI * 0.6, 0, 0))
			for corner in [Vector3(-0.3, 0.7, -0.35), Vector3(0.3, 0.7, -0.35), Vector3(-0.3, 0.7, 0.35), Vector3(0.3, 0.7, 0.35)]:
				var hip := actor._pivot(actor.visual, corner)
				part(hip, actor.M_BOX, dark, Vector3(0, -0.35, 0), Vector3(0.12, 0.75, 0.12))
				actor.legs.append(hip)
		"trooper":
			actor.skin_mat.set_shader_parameter("albedo", Color(0.12, 0.2, 0.2))
			dark.set_shader_parameter("albedo", Color(0.06, 0.08, 0.08))
			glow_col = Color(1.0, 0.2, 0.75)
			actor.glow_mat.albedo_color = glow_col * 3.0
			var torso := part(actor.visual, actor.M_CAP, actor.skin_mat, Vector3(0, 1.15, 0.05), Vector3(0.62, 0.38, 0.5), Vector3(-0.25, 0, 0))
			torso.name = "Torso"
			part(actor.visual, actor.M_BOX, actor.glow_mat, Vector3(0, 1.15, -0.2), Vector3(0.08, 0.5, 0.05), Vector3(-0.25, 0, 0))
			part(actor.visual, actor.M_SPH, actor.skin_mat, Vector3(0, 1.58, -0.12), Vector3(0.36, 0.34, 0.4))
			for e in [Vector3(-0.09, 1.62, -0.3), Vector3(0.09, 1.62, -0.3), Vector3(0, 1.7, -0.28)]:
				part(actor.visual, actor.M_SPH, actor.glow_mat, e, Vector3.ONE * 0.07)
			for i in 3:
				part(actor.visual, actor.M_CONE, dark, Vector3(0, 1.45 - i * 0.25, 0.3), Vector3(0.12, 0.3, 0.12), Vector3(0.9, 0, 0))
			for s in [-1.0, 1.0]:
				var hip := actor._pivot(actor.visual, Vector3(0.18 * s, 0.75, 0))
				part(hip, actor.M_BOX, dark, Vector3(0, -0.37, 0.05), Vector3(0.14, 0.78, 0.16), Vector3(0.15, 0, 0))
				actor.legs.append(hip)
				var sh := actor._pivot(actor.visual, Vector3(0.38 * s, 1.35, -0.05))
				part(sh, actor.M_BOX, dark, Vector3(0, -0.28, 0), Vector3(0.1, 0.55, 0.1))
				actor.arms.append(sh)
			# arm cannon (organic growth)
			part(actor.visual, actor.M_CAP, actor.skin_mat, Vector3(0.38, 1.05, -0.35), Vector3(0.18, 0.25, 0.18), Vector3(PI / 2, 0, 0))
			part(actor.visual, actor.M_SPH, actor.glow_mat, Vector3(0.38, 1.05, -0.62), Vector3.ONE * 0.1)
		"bulwark":
			actor.skin_mat.set_shader_parameter("albedo", Color(0.22, 0.25, 0.12))
			dark.set_shader_parameter("albedo", Color(0.1, 0.1, 0.06))
			glow_col = Color(0.4, 1.0, 0.3)
			actor.glow_mat.albedo_color = glow_col * 3.0
			part(actor.visual, actor.M_CAP, actor.skin_mat, Vector3(0, 1.7, 0), Vector3(1.5, 0.75, 1.1))
			part(actor.visual, actor.M_SPH, actor.glow_mat, Vector3(0, 1.75, -0.5), Vector3(0.35, 0.35, 0.2))
			for s in [-1.0, 1.0]:
				part(actor.visual, actor.M_BOX, dark, Vector3(0.55 * s, 2.25, 0), Vector3(0.7, 0.35, 0.9), Vector3(0, 0, 0.35 * s))
			part(actor.visual, actor.M_SPH, actor.skin_mat, Vector3(0, 2.35, -0.35), Vector3(0.5, 0.42, 0.5))
			for e in [Vector3(-0.12, 2.4, -0.58), Vector3(0.12, 2.4, -0.58)]:
				part(actor.visual, actor.M_SPH, actor.glow_mat, e, Vector3.ONE * 0.09)
			# mortar sac on back
			part(actor.visual, actor.M_SPH, actor.glow_mat, Vector3(0, 2.3, 0.6), Vector3(0.6, 0.6, 0.55))
			for i in 5:
				part(actor.visual, actor.M_CONE, dark, Vector3(-0.5 + i * 0.25, 2.55, 0.25), Vector3(0.16, 0.5, 0.16), Vector3(0.4, 0, 0))
			for s in [-1.0, 1.0]:
				var hip := actor._pivot(actor.visual, Vector3(0.45 * s, 1.0, 0))
				part(hip, actor.M_BOX, dark, Vector3(0, -0.5, 0), Vector3(0.38, 1.05, 0.42))
				actor.legs.append(hip)
				var sh := actor._pivot(actor.visual, Vector3(0.95 * s, 2.0, -0.1))
				part(sh, actor.M_BOX, dark, Vector3(0, -0.6, 0), Vector3(0.35, 1.2, 0.35))
				part(sh, actor.M_SPH, actor.skin_mat, Vector3(0, -1.25, 0), Vector3.ONE * 0.5)
				actor.arms.append(sh)
		"lancer":
			actor.skin_mat.set_shader_parameter("albedo", Color(0.18, 0.14, 0.2))
			dark.set_shader_parameter("albedo", Color(0.07, 0.05, 0.08))
			glow_col = Color(1.0, 0.15, 0.1)
			actor.glow_mat.albedo_color = glow_col * 3.0
			part(actor.visual, actor.M_CAP, actor.skin_mat, Vector3(0, 1.3, 0), Vector3(0.42, 0.42, 0.35))
			part(actor.visual, actor.M_SPH, actor.skin_mat, Vector3(0, 1.85, -0.05), Vector3(0.28, 0.4, 0.3))
			part(actor.visual, actor.M_SPH, actor.glow_mat, Vector3(0, 1.88, -0.2), Vector3(0.18, 0.06, 0.06))
			part(actor.visual, actor.M_CONE, dark, Vector3(0, 2.15, 0.05), Vector3(0.12, 0.4, 0.12), Vector3(-0.3, 0, 0))
			for s in [-1.0, 1.0]:
				var hip := actor._pivot(actor.visual, Vector3(0.14 * s, 0.85, 0))
				part(hip, actor.M_BOX, dark, Vector3(0, -0.42, 0), Vector3(0.1, 0.88, 0.12))
				actor.legs.append(hip)
			# long beam rifle
			part(actor.visual, actor.M_BOX, dark, Vector3(0.3, 1.4, -0.45), Vector3(0.1, 0.12, 1.2))
			part(actor.visual, actor.M_SPH, actor.glow_mat, Vector3(0.3, 1.4, -1.05), Vector3.ONE * 0.08)
			actor._build_beam()
		"howler":
			glow_col = Color(0.25, 1.0, 0.85)
			build_howler(actor, dark, glow_col)
		"sentry":
			glow_col = Color(1.0, 0.62, 0.12)
			build_sentry(actor, dark, glow_col)
	actor.skin_mat.set_shader_parameter("glow", glow_col)
	actor.dark_mat.set_shader_parameter("glow", glow_col)
	if ModelKit.enabled and ModelKit.ENEMIES.has(actor.type):
		use_kit_model(actor, glow_col)
	var l := OmniLight3D.new()
	l.light_color = glow_col
	l.light_energy = 0.6
	l.omni_range = 2.5
	l.position = Vector3(0, actor.head_y, -0.4)
	actor.visual.add_child(l)
	actor.glow_light = l
	actor._build_shield()


static func build_beam(actor: Enemy) -> void:
	actor.beam_root = Node3D.new()
	actor.beam_root.position = Vector3(0.3, 1.4, -1.05)
	actor.add_child(actor.beam_root)
	actor.beam_mat = StandardMaterial3D.new()
	actor.beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	actor.beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	actor.beam_mat.albedo_color = Color(3.0, 0.2, 0.1, 0.6)
	var beam := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.02, 0.02, 1.0)
	beam.mesh = bm
	beam.position.z = -0.5
	beam.material_override = actor.beam_mat
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	actor.beam_root.add_child(beam)
	actor.beam_root.visible = false


static func build_shield(actor: Enemy) -> void:
	if actor.max_shield > 0.0:
		actor.shell = actor._shield_visual()
		actor.shell_mat = actor.shell.material_override as StandardMaterial3D
		actor.shell.scale = Vector3(actor.radius * 2.8, actor.height * 1.15, actor.radius * 2.8)
		actor.shell.position.y = actor.height * 0.5
		actor.add_child(actor.shell)


## The howler: a lean, long-legged runner leaning forward on a long neck,
## with a swollen glowing throat sac it screams through and a crest of quills.
## Teal where the stalker is amber, upright where it is low.
static func build_howler(actor: Enemy, dark: ShaderMaterial, glow_col: Color) -> void:
	actor.skin_mat.set_shader_parameter("albedo", Color(0.15, 0.2, 0.18))
	dark.set_shader_parameter("albedo", Color(0.05, 0.08, 0.07))
	actor.glow_mat.albedo_color = glow_col * 3.0
	part(actor.visual, actor.M_CAP, actor.skin_mat, Vector3(0, 1.02, 0.08), Vector3(0.36, 0.3, 0.32), Vector3(-0.65, 0, 0))
	part(actor.visual, actor.M_CAP, actor.skin_mat, Vector3(0, 1.28, -0.24), Vector3(0.13, 0.2, 0.13), Vector3(-1.0, 0, 0))
	var head := part(actor.visual, actor.M_SPH, actor.skin_mat, Vector3(0, 1.4, -0.48), Vector3(0.24, 0.2, 0.36))
	head.name = "Head"
	# snout, pointing forward (-z)
	part(actor.visual, actor.M_CONE, dark, Vector3(0, 1.36, -0.72), Vector3(0.12, 0.26, 0.1), Vector3(-PI / 2, 0, 0))
	# the throat sac: pulses while it runs for an alarm spore
	actor._sac = part(actor.visual, actor.M_SPH, actor.glow_mat, Vector3(0, 1.14, -0.4), Vector3.ONE * 0.3)
	actor._sac.name = "Sac"
	for s in [-1.0, 1.0]:
		part(actor.visual, actor.M_SPH, actor.glow_mat, Vector3(0.09 * s, 1.47, -0.6), Vector3.ONE * 0.06)
	for i in 4:
		part(actor.visual, actor.M_CONE, dark, Vector3(0, 1.56 - i * 0.12, -0.36 + i * 0.17), Vector3(0.06, 0.34, 0.06), Vector3(0.9, 0, 0))
	for s in [-1.0, 1.0]:
		var hip := actor._pivot(actor.visual, Vector3(0.15 * s, 0.8, 0.12))
		part(hip, actor.M_BOX, dark, Vector3(0, -0.4, 0.04), Vector3(0.09, 0.82, 0.1), Vector3(0.2, 0, 0))
		actor.legs.append(hip)
		var sh := actor._pivot(actor.visual, Vector3(0.22 * s, 1.16, -0.14))
		part(sh, actor.M_BOX, dark, Vector3(0, -0.24, 0), Vector3(0.06, 0.48, 0.06))
		actor.arms.append(sh)


## The Thorn sentry: a root mound and a trunk with a turning head that spits
## bolts from a glowing mouth; a bright sac on its back is the weak point.
static func build_sentry(actor: Enemy, dark: ShaderMaterial, glow_col: Color) -> void:
	actor.skin_mat.set_shader_parameter("albedo", Color(0.2, 0.13, 0.09))
	dark.set_shader_parameter("albedo", Color(0.08, 0.05, 0.04))
	actor.glow_mat.albedo_color = glow_col * 3.0
	part(actor.visual, actor.M_SPH, actor.skin_mat, Vector3(0, 0.2, 0), Vector3(2.0, 0.8, 2.0))
	for i in 7:
		var a := TAU * i / 7.0 + 0.3
		var d := Vector3(cos(a), 0, sin(a))
		var root := part(actor.visual, actor.M_CONE, dark, d * 0.95 + Vector3.UP * 0.3, Vector3(0.22, 0.9, 0.22))
		root.rotation = Vector3(0, atan2(d.x, d.z), 0)
		root.rotate_object_local(Vector3.RIGHT, 1.15)
	part(actor.visual, actor.M_CAP, actor.skin_mat, Vector3(0, 1.1, 0), Vector3(0.6, 0.62, 0.6))
	for i in 3:
		part(actor.visual, actor.M_CONE, dark, Vector3(0.28 * (i - 1), 1.0 + 0.15 * i, -0.25), Vector3(0.1, 0.4, 0.1), Vector3(-0.8, 0, 0.3 * (i - 1)))
	actor.turret = actor._pivot(actor.visual, Vector3(0, 1.8, 0))
	var head := part(actor.turret, actor.M_SPH, actor.skin_mat, Vector3.ZERO, Vector3(0.78, 0.62, 0.9))
	head.name = "Head"
	part(actor.turret, actor.M_SPH, actor.glow_mat, Vector3(0, -0.02, -0.4), Vector3(0.26, 0.2, 0.14))
	for i in 6:
		var a := TAU * i / 6.0
		part(actor.turret, actor.M_CONE, dark, Vector3(cos(a) * 0.2, sin(a) * 0.16 - 0.02, -0.42), Vector3(0.06, 0.22, 0.06), Vector3(-PI / 2 + sin(a) * 0.5, 0, -cos(a) * 0.5))
	for s in [-1.0, 1.0]:
		part(actor.turret, actor.M_SPH, actor.glow_mat, Vector3(0.2 * s, 0.17, -0.3), Vector3.ONE * 0.07)
	for i in 4:
		part(actor.turret, actor.M_CONE, dark, Vector3(0.18 * (i - 1.5), 0.3, 0.1), Vector3(0.08, 0.36, 0.08), Vector3(0.5, 0, 0.25 * (i - 1.5)))
	actor.mouth = actor._pivot(actor.turret, Vector3(0, -0.02, -0.56))
	# the weak point: a bright pulsing sac on its back, where the arc can't turn
	actor._weak_mat = StandardMaterial3D.new()
	actor._weak_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	actor._weak_mat.albedo_color = Color(1.0, 0.25, 0.1) * 4.0
	actor.weak_point = part(actor.visual, actor.M_SPH, actor._weak_mat, Vector3(0, 1.45, 0.5), Vector3(0.5, 0.56, 0.42))
	actor.weak_point.name = "WeakPoint"
	var wl := OmniLight3D.new()
	wl.light_color = Color(1.0, 0.3, 0.1)
	wl.light_energy = 0.8
	wl.omni_range = 2.2
	wl.position = Vector3(0, 0, 0.6)
	actor.weak_point.add_child(wl)


## Gives the enemy its weapon model: in the robot's hand (or slung under its
## body) for asset-pack models, at the arm for the procedural ones.
static func arm(actor: Enemy) -> void:
	if actor.weapon_id == "":
		return
	actor.gun = Weapons.model(actor.weapon_id)
	actor.gun_muzzle = Node3D.new()
	actor.gun_muzzle.position = actor.gun.get_meta("muzzle")
	actor.gun.add_child(actor.gun_muzzle)
	var size: float = {"stalker": 2.2, "trooper": 1.9, "bulwark": 2.4, "lancer": 1.9}.get(actor.type, 1.8)
	if actor.model.is_empty():
		var at: Vector3 = {"stalker": Vector3(0, 0.95, -0.55), "trooper": Vector3(0.38, 1.05, -0.3),
			"bulwark": Vector3(0.95, 1.0, -0.4), "lancer": Vector3(0.3, 1.4, -0.3)}.get(actor.type, Vector3(0.3, 1.1, -0.3))
		actor.gun.position = at
		actor.gun.scale = Vector3.ONE * size
		actor.visual.add_child(actor.gun)
		return
	var sk: Skeleton3D = null
	var found: Array = (actor.model.root as Node).find_children("*", "Skeleton3D", true, false)
	if not found.is_empty():
		sk = found[0]
	var mech := ""
	for k in Enemy.HOLD_BONE:
		if (actor.model.root as Node).find_child(k, true, false) != null:
			mech = k
	var bone: String = Enemy.HOLD_BONE.get(mech, "Body")
	if sk == null or sk.find_bone(bone) < 0:
		actor.gun.position = Vector3(0.3, 1.2, -0.4)
		actor.gun.scale = Vector3.ONE * size
		actor.visual.add_child(actor.gun)
		return
	var att := BoneAttachment3D.new()
	att.bone_name = bone
	sk.add_child(att)
	att.add_child(actor.gun)
	actor.gun.visible = false
	actor._fit_gun.call_deferred(att, size)


static func use_kit_model(actor: Enemy, glow_col: Color) -> void:
	for c in actor.visual.get_children():
		c.free()
	actor.legs.clear()
	actor.arms.clear()
	actor.model = ModelKit.enemy(actor.type, glow_col)
	actor.anim = actor.model.anim
	actor._hover = actor.model.hover
	actor.visual.add_child(actor.model.root)
	actor.model.root.position.y = actor._hover
	if actor.type == "lancer":
		# the drone's eye is the emitter
		actor.head_y = actor._hover + 0.55
		actor.beam_root.position = Vector3(0, actor._hover + 0.5, -0.5)
