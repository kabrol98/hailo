## Stalker presentation. Movement, combat, damage and drops belong to Enemy.
extends "res://scripts/thorn/body.gd"

const GAME_PATH := "res://assets/shearjaw/Shearjaw.scn"
const AdaptivePose = preload("res://scripts/shearjaw/adaptive_pose.gd")
const Filaments = preload("res://scripts/shearjaw/filaments.gd")
const GAITS := ["Run", "Gather", "Walk"]
const CLIPS := {
	"idle": "Idle", "guard": "Guard", "walk": "Walk", "run": "Run", "gather": "Gather", "shoot": "Shoot",
	"melee": "Rake", "hit": "Hit", "leap": "Leap", "death": "Death"
}

const VOICES := {"move": "step", "idle": "snarl", "alert": "alert", "pain": "bite", "ready": "ready"}
const GAINS := {"launch": -6.0, "ready": -4.0, "alert": 1.8}
static var game_asset: PackedScene
static var _sky: Node
static var _shot: Animation
static var _recoil: AnimationLibrary
static var _warmed := false


## Load once while building the level, before the first wave or patrol.
## The scene includes the skin, clips, audio and the released weapon.
static func configure(animated: bool, sky: Node) -> void:
	_sky = sky
	if not animated or not ResourceLoader.exists(GAME_PATH):
		game_asset = null
	elif not game_asset:
		game_asset = load(GAME_PATH)
	Weapons.spitter_mesh = game_asset.get_meta("released_spitter") if game_asset else null


## Exercise the skinned and transparent pipelines on the loading frame.
## A hidden mesh wouldn't draw. This tiny independent world has no actors,
## collisions, audio or influence on gameplay's random sequence.
static func warm_up(parent: Node) -> void:
	if _warmed or not game_asset or DisplayServer.get_name() == "headless":
		return
	_warmed = true
	var view := SubViewport.new()
	view.size = Vector2i(32, 32)
	view.own_world_3d = true
	view.msaa_3d = parent.get_viewport().msaa_3d
	view.render_target_update_mode = SubViewport.UPDATE_ONCE
	parent.add_child(view)
	var camera := Camera3D.new()
	camera.position = Vector3(0, 0.86, -2.0)
	camera.rotation.y = PI
	view.add_child(camera)
	var creature: Node3D = game_asset.instantiate()
	creature.rotation.y = PI / 2
	dress(creature, "day")
	view.add_child(creature)
	var flash := Discharge.new()
	creature.find_child("Muzzle", true, false).add_child(flash)
	flash.expose(1.0, 0.01)
	RenderingServer.frame_post_draw.connect(view.queue_free, CONNECT_ONE_SHOT)


static func dress(creature: Node3D, time_of_day: String) -> MeshInstance3D:
	var part := coat_skin(creature, time_of_day)
	# A restrained pool of light cast by the charge cell between the plates.
	var cell := OmniLight3D.new()
	cell.name = "ChargeCell"
	cell.light_color = Color(1.0, 0.55, 0.18)
	cell.omni_range = 0.64
	cell.light_energy = 0.14
	cell.position = Vector3(0, 0.032, 0.56)
	cell.distance_fade_enabled = true
	cell.distance_fade_begin = 5.5
	cell.distance_fade_length = 2.5
	creature.find_child("Muzzle", true, false).add_child(cell)
	if DisplayServer.get_name() != "headless":
		var strands := Filaments.new()
		strands.visibility_range_end = 5.8
		creature.find_children("*", "Skeleton3D", true, false)[0].add_child(strands)
	return part


var posture := AdaptivePose.new()
var last_support := -1
var steps := 0
var slide: AnimationPlayer

var cell_energy := 3.25
var shot_pitch := 1.0


var gather_light := 0.0
var airborne := false
var shots := 0
var landings := 0


func _ready() -> void:
	if not asset:
		asset = game_asset
		tod = _sky.tod
	super._ready()
	if thorn_audio and not sounds.is_empty():
		thorn_audio.voice_override = _voice
		thorn_audio.animated_steps = true


func _voice(cue: String, speaker: AudioStreamPlayer3D) -> void:
	var key: String = "launch" if cue == "ready" and leaping else VOICES[cue]
	speaker.stream = sounds[key]
	if key == "launch":
		speaker.pitch_scale *= 0.73
	speaker.volume_db += GAINS.get(key, 0.0)
	emitted[key] = true


func _scatter(contact_point: Vector3, direction: Vector3) -> void:
	if DisplayServer.get_name() == "headless":
		return
	Effects.burst(self, contact_point, direction, Color(0.19, 0.12, 0.062), 19, 2.68, 0.41, 0.016, 9.8, 49, 0.71)
	Effects.burst(self, contact_point, direction, Color(0.45, 0.52, 0.59), 23, 2.24, 0.27, 0.006, 9.8, 67, 0.74)


func _build_visual() -> void:
	visual = Node3D.new()
	add_child(visual)
	# Enemy's timers and death burst also use these two materials in kit mode.
	var amber := Color(1.0, 0.6, 0.08)
	glow_mat = StandardMaterial3D.new()
	glow_mat.albedo_color = amber * 3.0
	glow_mat.emission_enabled = true
	glow_mat.emission = Color(1.0, 0.38, 0.054)
	var creature: Node3D = asset.instantiate()
	if creature.has_meta("sounds"):
		sounds = creature.get_meta("sounds")
	creature.rotation.y = PI / 2
	visual.add_child(creature)
	var part := dress(creature, tod)
	if asset == game_asset:
		install_skin(creature, part)
	skin_mat = part.get_surface_override_material(0)
	dark_mat = skin_mat
	charge = part.mesh.surface_get_material(2).duplicate()
	part.set_surface_override_material(2, charge)
	anim = creature.find_child("AnimationPlayer", true, false)
	# Sample the stride on the same clock that moved the capsule. This
	# keeps a plant valid even with two render frames per physics tick.
	anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_PHYSICS
	model = {"root": creature, "anim": anim, "overlay": skin_mat, "anims": CLIPS, "hover": 0.0, "run_speed": 4.0}
	anim.play("Idle")
	var phase := 0.0
	if asset == game_asset:
		# Match Enemy's two skin draws and ModelKit's variant, pulse and
		# idle phase. A new coat must not reroll the next spawn point.
		var patina := randf_range(-0.08, 0.08)
		skin_mat.set_shader_parameter("tone", randf_range(0.94, 1.06))
		if ModelKit.enabled:
			patina += (int(randi() % 5) - 2) * 0.07
			skin_mat.set_shader_parameter("pulse_speed", randf_range(1.8, 2.8))
			phase = randf()
		skin_mat.set_shader_parameter("patina", patina)
	anim.seek(phase * anim.current_animation_length, true)


func _arm() -> void:
	discharge = Discharge.new()
	# The emitter already lives on the recoil slide. Use it as the bolt origin.
	gun_muzzle = model.root.find_child("Muzzle", true, false)
	assert(gun_muzzle != null)
	gun = gun_muzzle.get_parent()
	gun.visible = weapon_id != ""
	if gun.visible and asset == game_asset:
		# The two materials of Weapons._alien() also draw from the game RNG.
		cell_energy = randf_range(3.05, 3.45)
		shot_pitch = randf_range(0.95, 1.05)
		charge.emission_energy_multiplier = cell_energy
		_mount_gun()
	var rig: Skeleton3D = gun.get_parent()
	if minion:
		# The smaller, unarmed offspring still spit. Follow the palate
		# through head turns, including the scale inherited from visual.
		var head := BoneAttachment3D.new()
		rig.add_child(head)
		head.bone_name = "Skull"
		mouth = Marker3D.new()
		head.add_child(mouth)
		var lip := Transform3D(Basis(Vector3.UP, -PI / 2), Vector3(0.65, 0.755, 0))
		mouth.transform = rig.get_bone_global_rest(head.bone_idx).affine_inverse() * lip
		mouth.add_child(discharge)
	else:
		_flash_point().add_child(discharge)
	glow_light = gun_muzzle.get_node("ChargeCell")
	if weapon_id != "" and weapon_id != Weapons.standard(type):
		discharge.tint(Weapons.DEFS[weapon_id].color, 0.85)
		glow_light.light_color = Weapons.DEFS[weapon_id].color
	discharge.lamp.shadow_enabled = asset != game_asset
	slide = AnimationPlayer.new()
	model.root.add_child(slide)
	slide.callback_mode_process = anim.callback_mode_process
	slide.process_physics_priority = anim.process_physics_priority + 1
	slide.add_animation_library("", _recoil_clips(anim.get_animation("Shoot")))
	posture.actor = self
	rig.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_PHYSICS
	rig.add_child(posture)


static func _recoil_clips(shot: Animation) -> AnimationLibrary:
	if _shot == shot:
		return _recoil
	# The lower body keeps its gait when firing. The second player writes only
	# the trunnion, slide, eyes, mouth and scapular plates, after locomotion.
	_shot = shot
	var kick: Animation = shot.duplicate()
	for i in range(kick.get_track_count() - 1, -1, -1):
		var bone := kick.track_get_path(i).get_concatenated_subnames().get_slice(".", 0)
		if bone not in ["Jaw", "Cradle", "Barrel", "Scute"] and not bone.begins_with("Upper") and not bone.begins_with("Lower"):
			kick.remove_track(i)
	assert(kick.get_track_count() > 4)
	_recoil = AnimationLibrary.new()
	_recoil.add_animation("Recoil", kick)
	return _recoil


func _anim_action(key: String, hold := 0.35, rate := 1.0) -> void:
	match key:
		"shoot":
			shots += 1
			_foley("fire", _muzzle(), 0.0, shot_pitch)
			slide.play("Recoil", 0.0, rate)
			slide.seek(5.0 / 48.0, true)
			shot_age = 0.0
		"leap":
			airborne = true
			_scatter(global_position + global_basis.z * 0.24, Vector3.UP + global_basis.z)
			slide.stop()
			anim.speed_scale = 1.0
			super._anim_action(key, 0.625, 1.0)
		"melee":
			# Contact damage is immediate. During flight the pounce is the hit.
			if not airborne:
				_foley("slash", global_position + Vector3.UP, -4.0)
				anim.speed_scale = 1.0
				super._anim_action(key, hold, 0.86)
				anim.seek(8.0 / 48.0, true)
		_:
			anim.speed_scale = 1.0
			super._anim_action(key, hold, rate)


func _animate_kit(delta: float) -> void:
	if _skip_pose():
		return
	# Bring up the shoulder plates as the body drops. Release on interruption
	# or launch, independently of the Spitter's firing cycle.
	var light := move_toward(gather_light, 1.0 if _cur_anim == "Gather" else 0.0, delta * 15.0)
	if light != gather_light:
		gather_light = light
		skin_mat.set_shader_parameter("signal_light", Vector3(0.035, 1.05, 1.38) * light)
	# The exported leap is already pitched. Its translation comes entirely
	# from CharacterBody3D. Short and long jumps settle on the floor signal.
	# Read the existing cooldowns. Only the Spitter glows before a shot.
	var distance := global_position.distance_to(player.global_position)
	if asset == game_asset:
		follow_sky(_sky)
	var charging := los and distance > 4.5 and distance < 26.0 and not leaping
	var energy := 1.0 - smoothstep(0.0, 0.29, fire_cd) if charging else 0.0
	if weapon_id != "" and weapon_id != Weapons.standard(type):
		energy = maxf(_wind(), 0.6 if burst_left > 0 else 0.0)
	charge.emission_energy_multiplier = cell_energy + energy * 6.5
	discharge.expose(energy, shot_age)
	_work_gun()
	shot_age += delta
	if leaping:
		last_support = -1
		anim_lock = maxf(anim_lock, 0.05)
		return
	if airborne:
		airborne = false
		landings += 1
		var contact_point := posture.brace()
		_foley("landing", contact_point, -3.5)
		_foley("shale", contact_point, -7.5)
		_scatter(contact_point, Vector3.UP - global_basis.z * 0.96)
		anim.play("Land", 0.04)
		anim_lock = 0.215
		_cur_anim = "Land"
	if anim_lock > 0:
		return
	var horizontal := Vector2(velocity.x, velocity.z).length()
	var near := distance < 2.15
	if horizontal < 0.4 or (near and horizontal < 2.0):
		_anim_loop("guard" if near else "idle", 1.0, 0.19)
		last_support = -1
		return
	var previous := _cur_anim
	# In both standing poses the left foot leads. Start on that pad
	# instead of dragging the trailing foot forward along the trail.
	var phase := 0.64 if horizontal < model.run_speed else 0.58
	if previous in GAITS:
		phase = anim.current_animation_position / anim.current_animation_length
	if horizontal < model.run_speed:
		_anim_loop("walk", clampf(horizontal / 2.4, 0.6, 1.8), 0.105)
	else:
		# Both cycles move the planted foot at exactly 6 m/s. Match phase
		# while compressing the body to keep the paw on the same spot.
		var winding_up := los and is_on_floor() and distance > 3.0 and distance < 8.5 and leap_cd <= 0.31
		var key := "gather" if winding_up else "run"
		_anim_loop(key, clampf(horizontal / 6.0, 0.7, 1.6), 0.048 if winding_up else 0.105)
	if previous != _cur_anim:
		if previous in GAITS and ((previous == "Walk") != (_cur_anim == "Walk")):
			phase = _match_stride(phase, previous == "Walk")
		anim.seek(phase * anim.current_animation_length)
	var side := 0 if phase < 0.5 else 1
	if side != last_support and is_on_floor():
		steps += 1
		last_support = side
		if thorn_audio and not sounds.is_empty():
			var rig: Skeleton3D = gun.get_parent()
			var foot := rig.find_bone("Foot.R" if side == 0 else "Foot.L")
			var foot_pos := rig.to_global(rig.get_bone_global_pose(foot).origin)
			thorn_audio.footstep(foot_pos, 0.87 if _cur_anim == "Walk" else 1.0)


## Match the distance already covered on the support foot. Walking puts
## weight on one side for 51% of the cycle, running for just 29%.
static func _match_stride(phase: float, from_walk: bool) -> float:
	var side := 0.5 if phase >= 0.5 else 0.0
	var u := phase - side
	var run_span := 6.0 * 18.0 / 48.0
	var walk_span := 2.4 * 28.0 / 48.0
	if from_walk:
		return side + clampf(0.145 + (u - 0.255) * walk_span / run_span, 0.0, 0.29)
	return side + minf(0.499, 0.255 + (u - 0.145) * run_span / walk_span)


func _drop_weapon() -> void:
	if weapon_id == "":
		return
	var barrel := gun_muzzle.global_transform
	# Keep the native pickup, including charge, gravity and expiry.
	spent = Ejection.new()
	spent.mesh = Weapons.released(weapon_id)
	spent.impact.connect(_clatter)
	var pickup := _release_weapon(spent)
	spent.release(pickup, barrel, global_basis.x, mounted.get_meta("grown") if mounted else 1.0)
	released = true
	if mounted:
		mounted.visible = false
	_foley("clack", gun.global_position, -4.0)


func _clatter(point: Vector3, strength: float) -> void:
	var gain := linear_to_db(strength)
	_foley("clack", point, gain - 5.0, 0.67 if strength == 1.0 else 0.86)
	_foley("step", point, gain - 11.0, 1.34)


func take_damage(amount: float, kind: String, from: Vector3, hit_pos = null, shield_mult := 1.0, health_mult := 1.0) -> String:
	if alive:
		var contact: Vector3 = hit_pos if hit_pos is Vector3 else global_position + Vector3.UP * 0.85
		posture.strike(from, contact, amount)
		var overlay: ShaderMaterial = model.overlay
		overlay.set_shader_parameter("contact", contact)
		overlay.set_shader_parameter("flash", 1.0)
	return super.take_damage(amount, kind, from, hit_pos, shield_mult, health_mult)


func _die(from: Vector3) -> void:
	skin_mat.set_shader_parameter("signal_light", Vector3.ZERO)
	slide.stop()
	# The death animation catches the body on its forearm. Preserve a
	# portion of the lunge when a round interrupts the leap.
	if airborne:
		velocity.x *= 0.54
		velocity.z *= 0.54
	super._die(from)
	# Enemy stops its damage flash timer at death. Let the last hit disperse.
	var overlay: ShaderMaterial = model.overlay
	create_tween().tween_property(overlay, "shader_parameter/glow_amount", 0.0, 0.13)


func _physics_process(delta: float) -> void:
	if alive:
		super._physics_process(delta)
		return
	if not airborne:
		return
	# Enemy disables its collider on death. Sweep the sole origin against
	# the arena so the falling body cannot push the player or hang in space.
	velocity.y -= GRAVITY * delta
	var next := global_position + velocity * delta
	var query := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 0.035, next, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		global_position = next
	elif hit.normal.y > 0.5:
		global_position = hit.position
		airborne = false
		_foley("landing", global_position, -4.0)
		_scatter(global_position, Vector3.UP)
	else:
		velocity.x = 0.0
		velocity.z = 0.0
