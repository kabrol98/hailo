## Visual layer for campaign bosses. The fight owns target positions, timers,
## damage and movement. Only the active encounter needs its skin in memory.
extends SkeletonModifier3D

const Body = preload("res://scripts/thorn/body.gd")
const RIME_SCALE := 1.6
const FORWARD := Vector3.RIGHT  # the imported rig faces +X
const TURN := Basis(Vector3.UP, PI / 2.0)

static var _enabled := false
static var _sky: Node

var kind: String
var model: Node3D
var rig: Skeleton3D
var player: AnimationPlayer
var parts: Dictionary
var eyes: StandardMaterial3D
var signal_mat: StandardMaterial3D
var coat: ShaderMaterial
var pivot: Node3D
var dead := false
var open := 0.0
var focus := 0.0
var _tod: String
var _sky_ease: Tween
var _last := ""
var _recover := 0.0
var _bones := {}
var _legs: Array = []
var _cut := Vector3.ZERO
var _severed := Vector3.ZERO


static func configure(animated: bool, sky: Node) -> void:
	_enabled = animated
	_sky = sky


static func mount(parent: Node3D, role: String, socket: Node3D = null):
	var path := "res://assets/thorn/%s.scn" % role
	if not _enabled or not ResourceLoader.exists(path):
		return null
	var scene: PackedScene = load(path)
	var art = new()
	art.kind = role
	art.pivot = socket
	art.name = "ApexSkin"
	art.model = scene.instantiate()
	art.parts = scene.get_meta("parts")
	art.model.rotation.y = PI / 2.0
	if role == "rime":
		art.model.scale = Vector3.ONE * RIME_SCALE
	parent.add_child(art.model)
	art.setup()
	return art


func setup() -> void:
	_tod = _sky.tod if is_instance_valid(_sky) else "day"
	rig = model.find_children("*", "Skeleton3D", true, false)[0]
	player = model.find_child("AnimationPlayer", true, false)
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_PHYSICS
	var body := Body.coat_skin(model, _tod)
	body.lod_bias = 0.58
	Body.install_shadow(model, body)
	coat = body.get_surface_override_material(0)
	eyes = body.mesh.surface_get_material(1).duplicate()
	signal_mat = body.mesh.surface_get_material(2).duplicate()
	body.set_surface_override_material(1, eyes)
	body.set_surface_override_material(2, signal_mat)
	eyes.emission_energy_multiplier = 2.5
	signal_mat.emission_energy_multiplier = 1.35
	for i in rig.get_bone_count():
		_bones[String(rig.get_bone_name(i))] = i
	if kind == "colossus":
		for i in 4:
			var up: int = _bones["Upper%d" % i]
			var low: int = _bones["Lower%d" % i]
			var toe: int = _bones["Foot%d" % i]
			var a := rig.get_bone_global_rest(up)
			var b := rig.get_bone_global_rest(low)
			var c := rig.get_bone_global_rest(toe)
			_legs.append({ "bones": [up, low, toe], "rest": [a, b, c],
				"points": [a.origin, b.origin, c.origin], "len": [
					a.origin.distance_to(b.origin), b.origin.distance_to(c.origin)] })
	rig.add_child(self)
	player.play("Idle")


## The collider is also the animation pivot. Copy only the emitter material,
## so each weak point can take a hit and pulse independently of the others.
func fit(mesh: MeshInstance3D, key: String) -> StandardMaterial3D:
	mesh.material_override = null
	mesh.mesh = parts[key]
	mesh.rotation = Vector3.UP * PI / 2.0
	mesh.scale = Vector3.ONE * (RIME_SCALE if kind == "rime" else 1.0)
	for i in mesh.mesh.get_surface_count():
		var shared: StandardMaterial3D = mesh.mesh.surface_get_material(i)
		if shared.emission_enabled:
			var glow: StandardMaterial3D = shared.duplicate()
			glow.emission_energy_multiplier = 1.7
			mesh.set_surface_override_material(i, glow)
			mesh.tree_exiting.connect(func() -> void: mesh.set_surface_override_material(i, null))
			return glow
	return null


func _light(flash: float, energy: float, eye: float) -> void:
	if is_instance_valid(_sky) and _sky.tod != _tod:
		_sky_ease = Body.cross_light(self, coat, _tod, _sky.tod, _sky_ease)
		_tod = _sky.tod
	coat.set_shader_parameter("flash", flash * 5.0)
	eyes.emission_energy_multiplier = eye
	signal_mat.emission_energy_multiplier = energy


func _switch(clip: String, blend := 0.14, rate := 1.0) -> void:
	if player.assigned_animation != clip:
		player.play(clip, blend)
	player.speed_scale = rate


func _timed(clip: String, time: float) -> void:
	# Fit the anticipation to the actual attack clock even after a long frame.
	_switch(clip, 0.09)
	player.seek(clampf(time, 0.0, player.current_animation_length), true)


func reset() -> void:
	_last = ""
	_recover = 0.0
	_cut = Vector3.ZERO
	_severed = Vector3.ZERO
	open = 0.0
	focus = 0.0
	_switch("Idle")


func death() -> void:
	dead = true
	_light(0, 0.05, 0.08)
	_switch("Death", 0.095)


func _walk(speed: float) -> void:
	if speed < 0.02:
		_switch("Idle", 0.21)
	else:
		var pace: float = model.get_meta("motion").Walk.speed * model.scale.x
		_switch("Walk", 0.16, clampf(speed / pace, 0.4, 2.1))


func brood(delta: float, speed: float, mode: String, left: float, exposed: bool, flash: float, beat: float) -> void:
	open = move_toward(open, float(exposed), delta * 2.4)
	focus = move_toward(focus, float(mode == "charge_windup" or mode == "charge"), delta * 4.0)
	_light(flash, 1.2 + 2.0 * open + beat, 2.6 + 4.0 * focus + beat)
	if mode != _last:
		_recover = 0.0
		if mode == "walk" and _last in ["stomp", "spit"]:
			_recover = 0.46 if _last == "stomp" else 0.32
	_last = mode
	match mode:
		"charge_windup":
			_timed("Gather", 1.1 - left)
		"charge":
			_switch("Run", 0.075, clampf(speed / 15.0, 0.75, 1.25))
		"stomp":
			_timed("Stomp", 0.75 - left)
		"spit":
			_timed("Spit", 0.55 - left)
		"stagger":
			_switch("Stagger", 0.08)
		_:
			_recover -= delta
			if _recover <= 0.0:
				_walk(speed)


func rime(delta: float, speed: float, mode: String, left: float, flash: float, beat: float) -> void:
	focus = move_toward(focus, float(mode == "mortar"), delta * 2.8)
	_light(flash, 1.0 + 4.5 * focus + beat, 2.6 + 1.6 * float(mode == "slam_windup"))
	if _last == "mortar" and mode == "walk":
		_switch("Lob", 0.04)
		_recover = 0.58
	_last = mode
	match mode:
		"slam_windup":
			_timed("Slam", 0.5 * (1.0 - left / 1.1))
		"slam_recover":
			_timed("Slam", 0.5 + 0.63 * (1.0 - left / 0.9))
		_:
			_recover -= delta
			if _recover <= 0.0:
				_walk(speed)


func spire(delta: float, opening: float, charging: bool, flash: float, energy: float, beat: float) -> void:
	open = opening
	focus = move_toward(focus, float(charging), delta * (1.25 if charging else 5.0))
	_light(flash, energy, 2.1 + 5.4 * focus + beat)


func lash() -> void:
	player.play("Lash", 0.12)
	_recover = 1.71


func cut_root(index: int) -> void:
	_severed[index] = 1.0


func spine(delta: float, unsealed: bool, flash: float) -> void:
	open = move_toward(open, float(unsealed), delta * 1.35)
	for i in 3:
		_cut[i] = move_toward(_cut[i], _severed[i], 1.7 * delta)
	_recover -= delta
	if _recover <= 0.0:
		_switch("Idle")
	_light(flash, 1.0 + open * 2.0, 1.8 + 1.1 * open + (2.2 if _recover > 0.0 else 0.0))


func spit() -> void:
	player.play("Spit", 0.045)
	_recover = 0.65


func colossus(delta: float, exposed: bool, flash: float, beat: float, regen: float) -> void:
	open = move_toward(open, float(exposed), delta * 1.2)
	_light(flash, 1.0 + (1.0 + regen) * open + beat, 2.3 + beat)
	_recover -= delta
	if _recover <= 0.0:
		_switch("Idle")


## Feed the exact three controller points to the modifier. No second gait
## clock, so planting and damage never drift away from the leg colliders.
func leg(index: int, hip: Vector3, knee: Vector3, foot: Vector3) -> void:
	var points: Array = _legs[index].points
	points[0] = rig.to_local(hip)
	points[1] = rig.to_local(knee)
	points[2] = rig.to_local(foot)


func _turn(bone: String, axis: Vector3, amount: float) -> void:
	var id: int = _bones[bone]
	var pose := rig.get_bone_global_pose(id)
	pose.basis = Basis(axis, amount) * pose.basis
	rig.set_bone_global_pose(id, pose)


func _fit_legs() -> void:
	var base := rig.global_transform.affine_inverse() * pivot.global_transform
	var root: int = _bones["Root"]
	var rest := rig.get_bone_global_rest(root)
	rig.set_bone_global_pose(root, Transform3D(base.basis * TURN * rest.basis, base.origin))
	for link in _legs:
		var points: Array = link.points
		if dead:
			# The hull keeps sinking after the last simulation step.
			points[0] = base.origin + base.basis * TURN * (link.rest[0].origin - rest.origin)
		for i in 2:
			var v: Vector3 = points[i + 1] - points[i]
			if v.length_squared() < 0.0001:
				continue
			var axis: Basis = link.rest[i].basis
			var turn := Basis(Quaternion(axis.y.normalized(), v.normalized()))
			var scale_y: float = v.length() / link.len[i]
			var basis := (turn * axis).scaled_local(Vector3(1.0, scale_y, 1.0))
			rig.set_bone_global_pose(link.bones[i], Transform3D(basis, points[i]))
		rig.set_bone_global_pose(link.bones[2], Transform3D(link.rest[2].basis, points[2]))


func _process_modification() -> void:
	if not rig:
		return
	match kind:
		"colossus":
			_fit_legs()
			if open > 0.0:
				_spread("Valve", 7, 0.31 * open)
		"brood_mother":
			if open > 0.0:
				_spread("Case", 6, 0.47 * open)
		"rime":
			if dead:
				return
			# The plate colliders ride the original torso. Keep their sockets
			# on that exact frame while arms, neck, battery and legs animate.
			var id: int = _bones["Thorax"]
			var frame := rig.global_transform.affine_inverse() * pivot.global_transform
			var bind := Transform3D(TURN.scaled(Vector3.ONE * RIME_SCALE), Vector3.DOWN * 2.2)
			# The hands were solved against the ice in world space. Keep
			# those arcs and let the pauldrons bridge to the plate frame.
			var left: int = _bones["Arm.L"]
			var right: int = _bones["Arm.R"]
			var neck: int = _bones["Neck"]
			var gaze := rig.get_bone_global_pose(neck).basis
			var arm_l := rig.get_bone_global_pose(left)
			var arm_r := rig.get_bone_global_pose(right)
			rig.set_bone_global_pose(id, frame * bind * rig.get_bone_global_rest(id))
			var neck_pose := rig.get_bone_global_pose(neck)
			neck_pose.basis = gaze
			rig.set_bone_global_pose(neck, neck_pose)
			_shoulder(left, arm_l, _bones["Mantle.L"])
			_shoulder(right, arm_r, _bones["Mantle.R"])
			if focus > 0.0:
				_turn("Cradle", Vector3.BACK, 0.31 * focus)
		"lancer_spire":
			if dead:
				return
			for j in 8:
				var a := j * TAU / 8
				_turn("Petal%d" % j, Vector3(-sin(a), 0, -cos(a)), 1.97 * open)
			for j in 9:
				var a := j * TAU / 9
				_turn("Prong%d" % j, Vector3(-sin(a), 0, -cos(a)), 0.42 * focus)
		"spine":
			_turn("Cowl.L", Vector3.BACK, 0.58 * open)
			_turn("Cowl.R", Vector3.BACK, -0.58 * open)
			for i in 3:
				if _cut[i] > 0.0:
					_turn("Claw%d" % i, FORWARD, -1.15 * smoothstep(0.0, 1.0, _cut[i]))


func _spread(prefix: String, count: int, amount: float) -> void:
	for j in count:
		_turn(prefix + str(j) + ".L", FORWARD, amount)
		_turn(prefix + str(j) + ".R", FORWARD, -amount)

func _shoulder(arm: int, path: Transform3D, shell: int) -> void:
	var cover := rig.get_bone_global_pose(shell)
	rig.set_bone_global_pose(arm, path)
	rig.set_bone_global_pose(shell, cover.interpolate_with(rig.get_bone_global_pose(shell), 0.43))
