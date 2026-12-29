## Animated presentation for the Colony. No independent movement or damage timers.
extends "res://scripts/thorn/body.gd"

const Pose = preload("res://scripts/thorn/pose.gd")
const COLORS := {
	"trooper": Color(1.0, 0.2, 0.75), "bulwark": Color(0.4, 1.0, 0.3),
	"lancer": Color(1.0, 0.15, 0.1), "howler": Color(0.25, 1.0, 0.85),
	"sentry": Color(1.0, 0.62, 0.12),
}
const ACTIONS := {
	"trooper": preload("res://assets/audio/thorn/trooper_action.wav"),
	"bulwark": preload("res://assets/audio/thorn/bulwark_action.wav"),
	"lancer": preload("res://assets/audio/thorn/lancer_action.wav"),
	"howler": preload("res://assets/audio/thorn/howler_action.wav"),
	"sentry": preload("res://assets/audio/thorn/sentry_action.wav"),
}
const MASS_PITCH := {"trooper": 1.08, "bulwark": 0.73, "lancer": 1.25, "howler": 1.41, "sentry": 0.87}
const LAYERS := {"trooper": "Fire", "bulwark": "Lob", "howler": "Howl"}
const GAITS := ["Walk", "Run", "Backstep", "StrafeLeft", "StrafeRight"]
static var assets := {}
static var _layers := {}
static var _sky: Node
static var _warmed_skins := -1  # Zero means only the shared shield has drawn.

var rig: Skeleton3D
var posture := Pose.new()
var motion: Dictionary
var overlay: AnimationPlayer
var last_support := -1
var shots := 0
var steps := 0
var _call_age := 2.0
var _rest_energy := 1.0
var _locked := false


static func configure(animated: bool, sky: Node) -> void:
	_sky = sky
	if not animated:
		assets.clear()
		_layers.clear()
		Weapons.thorn_meshes.clear()
		return
	for kind: String in COLORS:
		var path := "res://assets/thorn/%s.scn" % kind
		if not assets.has(kind) and ResourceLoader.exists(path):
			var scene: PackedScene = load(path)
			assets[kind] = scene
			if scene.has_meta("weapon"):
				Weapons.thorn_meshes[Weapons.standard(kind)] = scene.get_meta("weapon")


## Draw the additive shield even with procedural enemies. If animated models
## are enabled later, the same loading pass also uploads their range buffers.
static func warm_up(parent: Node) -> void:
	if _warmed_skins >= assets.size() or DisplayServer.get_name() == "headless":
		return
	_warmed_skins = assets.size()
	var view := SubViewport.new()
	view.size = Vector2i(48, 24)
	view.own_world_3d = true
	view.render_target_update_mode = SubViewport.UPDATE_ONCE
	view.msaa_3d = parent.get_viewport().msaa_3d
	parent.add_child(view)
	var camera := Camera3D.new()
	camera.position = Vector3(0, 1.25, 5.6)
	view.add_child(camera)
	var field := _shield_visual()
	field.position = Vector3(0, 1.25, 3.0)
	view.add_child(field)
	var x := -4.0
	for kind in assets:
		var creature: Node3D = assets[kind].instantiate()
		creature.position.x = x
		creature.rotation.y = -PI * 0.5
		var part := coat_skin(creature, "day")
		var far := MeshInstance3D.new()
		far.mesh = creature.get_meta("range_mesh")
		far.skeleton = part.skeleton
		far.skin = part.skin
		far.transform = part.transform
		far.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		part.get_parent().add_child(far)
		view.add_child(creature)
		x += 2.0
	RenderingServer.frame_post_draw.connect(view.queue_free, CONNECT_ONE_SHOT)


func _ready() -> void:
	asset = assets[type]
	sounds = {"action": ACTIONS[type], "latch": preload("res://assets/audio/thorn/latch.wav"),
		"ground": preload("res://assets/audio/thorn/ground.wav"), "fall": preload("res://assets/audio/thorn/shell_fall.wav")}
	tod = _sky.tod if is_instance_valid(_sky) else "day"
	super._ready()
	if thorn_audio and motion.has("Run"):
		thorn_audio.animated_steps = true


func _build_visual() -> void:
	visual = Node3D.new()
	add_child(visual)
	var creature: Node3D = asset.instantiate()
	creature.rotation.y = PI / 2
	visual.add_child(creature)
	install_skin(creature, coat_skin(creature, tod))
	skin_mat = body.get_surface_override_material(0)
	dark_mat = skin_mat
	var color: Color = COLORS[type]
	glow_mat = StandardMaterial3D.new()
	glow_mat.albedo_color = color * 3.0
	charge = body.mesh.surface_get_material(2).duplicate()
	body.set_surface_override_material(2, charge)
	_rest_energy = 1.05 if type == "howler" else 1.9
	rig = creature.find_children("*", "Skeleton3D", true, false)[0]
	anim = creature.find_child("AnimationPlayer", true, false)
	anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_PHYSICS
	motion = creature.get_meta("motion")
	model = {"root": creature, "anim": anim, "overlay": skin_mat, "anims": {"idle": "Idle", "death": "Death"}}
	# Keep the same RNG consumption as Enemy even with the optional robot
	# pack absent. Spawn placement, the director and drops share this stream.
	var patina := randf_range(-0.09, 0.09)
	var phase := fposmod(19.0 * patina, 1.0)
	skin_mat.set_shader_parameter("tone", randf_range(0.94, 1.06))
	if ModelKit.enabled and ModelKit.ENEMIES.has(type):
		patina += (int(randi() % 5) - 2) * 0.055
		skin_mat.set_shader_parameter("pulse_speed", randf_range(1.8, 2.8))
		phase = randf()
	skin_mat.set_shader_parameter("patina", patina)
	_cur_anim = "Idle"
	anim.play("Idle")
	anim.seek(phase * anim.current_animation_length, true)
	if type == "lancer":
		_build_beam()
		if ModelKit.enabled:
			head_y = 1.8
	elif type == "sentry":
		# Keep the aiming pivot and weak-point query fixed to the post.
		# Only the crown follows the controller's sweep.
		turret = _pivot(visual, Vector3.UP * 1.8)
		weak_point = _pivot(visual, Vector3(0, 1.45, 0.5))
		weak_point.name = "WeakPoint"
		_weak_mat = StandardMaterial3D.new()
		mouth = creature.find_child("Muzzle", true, false)
	_build_shield()


func _arm() -> void:
	if weapon_id != "":
		gun_muzzle = model.root.find_child("Muzzle", true, false)
		gun = gun_muzzle.get_parent()
		# The two material variations of the standard alien weapon.
		_rest_energy *= randf_range(0.87, 1.13)
		charge.emission = Color(1, randf_range(0.93, 1.0), 0.97)
		charge.emission_energy_multiplier = _rest_energy
		_mount_gun()
	var source := mouth if mouth else _flash_point()
	if source:
		discharge = Discharge.new()
		source.add_child(discharge)
		discharge.tint(_light(), 1.46 if type == "bulwark" else 0.85)
		glow_light = discharge.lamp
	if LAYERS.has(type):
		overlay = AnimationPlayer.new()
		model.root.add_child(overlay)
		overlay.callback_mode_process = anim.callback_mode_process
		overlay.process_physics_priority = anim.process_physics_priority + 1
		overlay.add_animation_library("", _upper_body(type, anim))
	posture.actor = self
	rig.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_PHYSICS
	rig.add_child(posture)


## The colour of what it shoots.
func _light() -> Color:
	return COLORS[type] if weapon_id in ["", Weapons.standard(type)] else Weapons.DEFS[weapon_id].color


## Keep the stride running under a burst, a lob and the alarm call. Use
## separate clips only on the upper body, with a single shared copy per kind.
static func _upper_body(kind: String, player_: AnimationPlayer) -> AnimationLibrary:
	if not _layers.has(kind):
		var clip: String = LAYERS[kind]
		var action: Animation = player_.get_animation(clip).duplicate()
		for i in range(action.get_track_count() - 1, -1, -1):
			var bone := action.track_get_path(i).get_concatenated_subnames().get_slice(".", 0)
			if bone in ["Pelvis", "Thigh", "Shin", "Heel", "Foot"] or bone.begins_with("Toe") or bone.begins_with("Tail"):
				action.remove_track(i)
		var library := AnimationLibrary.new()
		library.add_animation(clip, action)
		_layers[kind] = library
	return _layers[kind]


func _layer() -> void:
	overlay.play(LAYERS[type], 0.0)
	overlay.seek(0, true)


func _play(clip: String, blend: float, hold: float) -> void:
	anim.speed_scale = 1.0
	anim.play(clip, blend)
	anim.seek(0, true)
	_cur_anim = clip
	anim_lock = hold


func _anim_action(key: String, hold := 0.35, _rate := 1.0) -> void:
	match key:
		"shoot":
			shots += 1
			if type != "lancer":
				_foley("action", _muzzle(), -7.0 if type == "sentry" else -10.0, 0.98 + 0.021 * (shots % 3))
			shot_age = 0.0
			if overlay:
				_layer()
			else:
				_play("Spit" if type == "sentry" else "Fire", 0.025, hold)
		"melee":
			if overlay:
				overlay.stop()
			_play("Slam", 0.065, hold)
		"charge":
			_play("Charge", 0.12, hold)
			_foley("action", _muzzle(), -13.0)
		"hit":
			# Moving and busy actors absorb the hit through directional
			# recoil. A full flinch would interrupt a plant or a telegraph.
			if _cur_anim == "Idle" and not (overlay and overlay.is_playing()):
				_play("Hit", 0.035, hold)


func _howl(sp: Node3D) -> void:
	super._howl(sp)
	_call_age = 0
	_foley("action", global_position + Vector3.UP * head_y, -8.0)
	_layer()


func _sentry(delta: float, dist: float, to_p: Vector3, player_alive: bool) -> void:
	super._sentry(delta, dist, to_p, player_alive)
	_animate_kit(delta)


func _update_beam(locked: bool) -> void:
	beam_root.global_position = gun_muzzle.global_position
	super._update_beam(locked)


func _pulse(delta: float) -> void:
	follow_sky(_sky)
	var energy := 0.0
	var lit := los and awareness == "combat" and stun_t <= 0.0
	match type:
		"lancer":
			energy = 1.0 - charge_t / 1.4 if charge_t > 0.0 else _wind()
			var white := charge_t > 0.0 and charge_t < 0.45
			# Red wing tips precede the beam. Follow its existing lock and
			# release, including a charge cancelled by a stun.
			var fins := Vector3(0.74, 0.045, 0.015)
			if wind_t > 0.0:
				fins = fins * (1.0 + energy)
			elif charge_t > 0.0:
				fins = Vector3(1.42, 0.56, 0.21) if white else fins * (1.15 + energy)
			elif not lit:
				fins = Vector3.ZERO
			skin_mat.set_shader_parameter("signal_light", fins)
			if white != _locked:
				_locked = white
				discharge.tint(Color.WHITE if white else COLORS[type], 1.2 if white else 0.85)
		"bulwark":
			if lit and slam_t <= 0.0:
				energy = 1 - smoothstep(0.0, 0.58, fire_cd)
		"trooper":
			if lit:
				energy = 0.63 if burst_left > 0 else 1.0 - smoothstep(0.0, 0.29, fire_cd)
		"howler":
			energy = 0.26 if _alarm_warning and not howled else 1 - smoothstep(0.04, 0.95, _call_age)
			_call_age += delta
		"sentry":
			charge.emission_energy_multiplier = _weak_mat.albedo_color.r
			if lit:
				energy = 0.76 if burst_left > 0 else 1 - smoothstep(0.0, 0.31, fire_cd)
	if weapon_id != "" and weapon_id != Weapons.standard(type):
		energy = maxf(_wind(), 0.6 if burst_left > 0 else 0.0)
	if type != "sentry":
		charge.emission_energy_multiplier = _rest_energy + energy * (1.4 if type == "howler" else 5.2)
	if discharge:
		discharge.expose(energy, shot_age)
	_work_gun()
	shot_age += delta


func _animate_kit(delta: float) -> void:
	if _skip_pose():
		return
	_pulse(delta)
	if stun_t > 0.0 and _cur_anim in ["Charge", "Slam"]:
		anim_lock = 0.0
	if anim_lock > 0:
		return
	var local := global_basis.inverse() * get_position_delta()
	var speed_mps := Vector2(local.x, local.z).length() / maxf(0.0001, delta)
	var next := "Idle"
	if type == "lancer":
		if speed_mps > 1.0:
			next = "Glide"
	elif not motion.has("Run") or speed_mps < 0.33 or not is_on_floor():
		if type == "trooper" and state == "retreat":
			next = "Guard"
	elif absf(local.x) > absf(local.z) * (0.91 if _cur_anim.begins_with("Strafe") else 1.17):
		next = "StrafeRight" if local.x > 0.0 else "StrafeLeft"
	elif local.z > 0:
		next = "Backstep"
	else:
		var walk: float = motion.Walk.speed
		next = "Walk" if speed_mps < walk * (1.59 if _cur_anim == "Walk" else 1.42) else "Run"
	var phase := 0.0
	if _cur_anim in GAITS:
		phase = anim.current_animation_position / anim.current_animation_length
	if next != _cur_anim:
		if next in GAITS:
			phase = _stride_phase(next, phase)
			# Keep each clip's own seconds per metre through the crossfade.
			# The shared player speed below is ground speed in metres per second.
			var pace: float = motion[next].speed
			anim.play(next, 0.088 * pace, 1.0 / pace)
			anim.seek(phase * anim.current_animation_length)
		else:
			anim.play(next, 0.148)
		_cur_anim = next
	if next in GAITS:
		var nominal: float = motion[next].speed
		anim.speed_scale = clampf(speed_mps, 0.31 * nominal, 1.92 * nominal)
		var side := 0 if phase < 0.5 else 1
		if side != last_support:
			last_support = side
			steps += 1
			if thorn_audio:
				var foot: int = posture.legs[side].joints[3]
				var at := rig.to_global(rig.get_bone_global_pose(foot).origin)
				thorn_audio.footstep(at, 0.91 if next == "Walk" else 1.0)
	else:
		anim.speed_scale = 1.0
		last_support = -1


func _stride_phase(next: String, phase: float) -> float:
	var stance: float = motion[next].stance
	if _cur_anim not in GAITS:
		# Start under the hip, where the idle foot already rests.
		return 0.5 * stance
	if not ((_cur_anim == "Run" and next == "Walk") or (_cur_anim == "Walk" and next == "Run")):
		return phase
	# Align the supporting pad by distance from mid-stance. The stride
	# lengths and the time spent on the ground differ between the clips.
	var old_stride: float = anim.current_animation_length * motion[_cur_anim].speed
	var new_stride: float = anim.get_animation(next).length * motion[next].speed
	var side := 0.0 if phase < 0.5 else 0.5
	var travel: float = old_stride * (phase - side - 0.5 * motion[_cur_anim].stance)
	return side + clampf(0.5 * stance + travel / new_stride, 0.0, minf(stance, 0.499))


func take_damage(amount: float, kind: String, from: Vector3, hit_pos = null, shield_mult := 1.0, health_mult := 1.0) -> String:
	if alive:
		var contact: Vector3 = hit_pos if hit_pos is Vector3 else global_position + Vector3.UP * head_y
		posture.strike(from, contact, amount)
		skin_mat.set_shader_parameter("contact", contact)
	return super.take_damage(amount, kind, from, hit_pos, shield_mult, health_mult)


func _drop_weapon() -> void:
	if weapon_id == "":
		return
	var barrel := gun_muzzle.global_transform
	spent = Ejection.new()
	spent.mesh = Weapons.released(weapon_id)
	spent.impact.connect(_clatter)
	_foley("latch", barrel.origin, -7.0, MASS_PITCH[type])
	var pickup := _release_weapon(spent)
	spent.release(pickup, barrel, global_basis.x, mounted.get_meta("grown") if mounted else 1.0)
	released = true
	if mounted:
		mounted.visible = false


func _clatter(point: Vector3, strength: float) -> void:
	_foley("ground", point, linear_to_db(strength) - 6.0, MASS_PITCH[type] + 0.18 * (1.0 - strength))


func _land() -> void:
	_foley("fall", global_position, -6.0, MASS_PITCH[type])


func _die(from: Vector3) -> void:
	if overlay:
		overlay.stop()
	if discharge:
		discharge.visible = false
	super._die(from)
	var fade := create_tween().set_parallel()
	var contact := 0.686 if type == "sentry" else 0.533
	fade.tween_callback(_land).set_delay(anim.get_animation("Death").length * contact)
	skin_mat.set_shader_parameter("signal_light", Vector3.ZERO)
	fade.tween_property(skin_mat, "shader_parameter/glow_amount", 0.0, 0.16)
	fade.tween_property(charge, "emission_energy_multiplier", 0.0, 0.39)
