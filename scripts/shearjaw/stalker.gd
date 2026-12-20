## Stalker presentation. Movement, combat, damage and drops belong to Enemy.
extends "res://scripts/enemy.gd"

const GAME_PATH := "res://assets/shearjaw/Shearjaw.scn"
const AdaptivePose = preload("res://scripts/shearjaw/adaptive_pose.gd")
const Filaments = preload("res://scripts/shearjaw/filaments.gd")
const Discharge = preload("res://scripts/shearjaw/discharge.gd")
const Ejection = preload("res://scripts/shearjaw/ejection.gd")
const GAITS := ["Run", "Gather", "Walk"]
const CLIPS := {
	"idle": "Idle", "guard": "Guard", "walk": "Walk", "run": "Run", "gather": "Gather", "shoot": "Shoot",
	"melee": "Rake", "hit": "Hit", "leap": "Leap", "death": "Death"
}

## Put hit feedback and elite markings in the opaque pass. A transparent
## overlay would redraw every skinned surface, even between hits.
const HIDE := """shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform sampler2D pigment : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D orm : filter_linear_mipmap_anisotropic;
uniform float moon;
uniform float patina = 0.0;
uniform float tone = 1.0;
uniform float pulse_speed = 2.3;
uniform float flash = 0.0;
uniform float glow_amount = 1.0;
uniform vec3 contact;
uniform vec3 glow = vec3(0.0);
void fragment() {
	vec3 hide = texture(pigment, UV).rgb;
	vec3 packed = texture(orm, UV).rgb;
	float keratin = smoothstep(0.005, 0.048, hide.g-hide.r);
	ALBEDO = hide * (tone + keratin * patina * vec3(0.55, 0.18, -0.48));
	AO = packed.r;
	ROUGHNESS = packed.g;
	METALLIC = packed.b;
	NORMAL_MAP = texture(normal_map, UV).rgb;
	float tissue = (1.0-keratin) * (1.0-METALLIC);
	BACKLIGHT = vec3(0.065,0.027,0.015) * tissue * packed.r;
	// Damp skin and the worn edges of the scutes catch a second, finer
	// highlight. Keep dry cavities and the moving parts free of the film.
	CLEARCOAT = (1.0 - smoothstep(0.34, 0.61, ROUGHNESS)) * (1.0-METALLIC) * 0.26 * packed.r;
	CLEARCOAT_ROUGHNESS = 0.34;
	float up = clamp(dot(NORMAL,VIEW_MATRIX[1].xyz)*0.5+0.5, 0.0, 1.0);
	float rim = 1.0-clamp(dot(NORMAL,VIEW),0.0,1.0);
	float edge = rim * rim * rim;
	// Let the cooler side of the silhouette survive fog and mip filtering.
	float distance_fade = smoothstep(2.7, 14.0, length(VERTEX));
	vec3 sky = vec3(0.054, 0.094, 0.154) * (0.42 + up + edge*(3.1+distance_fade));
	EMISSION = moon * sky * packed.r * (1.0 + 0.85*distance_fade)
		* (hide + vec3(0.032,0.056,0.086)*edge);
	// Elite scutes carry a gold edge and the hide's creases catch the light.
	EMISSION += glow * glow_amount * (1.0 + 0.15 * sin(TIME * pulse_speed)) * (keratin * (0.24 + 1.7 * rim * rim)
		+ 0.8 * smoothstep(0.21, 0.65, 1.0 - packed.r));
	if (flash > 0.0) {
		vec3 world_point = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
		float hit = 1.0 - smoothstep(0.09, 0.65, distance(world_point, contact));
		EMISSION += vec3(1.0, 0.31, 0.08) * flash * glow_amount * (0.02 + 0.27 * rim * rim + 0.36 * hit * hit);
	}
}
"""

const MOON := {"night": 1.0, "dusk": 0.28}
const VOICES := {"move": "step", "idle": "snarl", "alert": "alert", "pain": "bite", "ready": "ready"}
const GAINS := {"launch": -6.0, "ready": -4.0, "alert": 1.8}
static var game_asset: PackedScene
static var _sky: Node
static var _shader: Shader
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
	var part: MeshInstance3D = creature.find_children("*", "MeshInstance3D", true, false)[0]
	var original: StandardMaterial3D = part.mesh.surface_get_material(0)
	var coat := ShaderMaterial.new()
	if not _shader:
		_shader = Shader.new()
		_shader.code = HIDE
	coat.shader = _shader
	coat.set_shader_parameter("pigment", original.albedo_texture)
	coat.set_shader_parameter("normal_map", original.normal_texture)
	coat.set_shader_parameter("orm", original.roughness_texture)
	coat.set_shader_parameter("moon", MOON.get(time_of_day, 0.0))
	part.set_surface_override_material(0, coat)
	# Release instance overrides while the underlying material RIDs are
	# still live. The dummy renderer also queries them during teardown.
	part.tree_exiting.connect(func() -> void:
		for index in part.mesh.get_surface_count():
			part.set_surface_override_material(index, null)
	)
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


var asset: PackedScene
var body: MeshInstance3D
var near_mesh: Mesh
var range_mesh: Mesh
var posture := AdaptivePose.new()
var last_support := -1
var steps := 0
var tod := "day"
var slide: AnimationPlayer
var charge: StandardMaterial3D
var cell_energy := 3.25
var shot_pitch := 1.0
var discharge := Discharge.new()
var shot_age := 1.0
var airborne := false
var shots := 0
var landings := 0
var sounds: Dictionary
var emitted := {}
var released := false
var spent: Ejection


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


func _foley(key: String, at: Vector3, gain: float, pitch := 1.0) -> void:
	if not sounds.has(key) or DisplayServer.get_name() == "headless":
		return
	var camera := get_viewport().get_camera_3d()
	if not camera or camera.global_position.distance_squared_to(at) > 39.0 * 39.0:
		return
	var group := "shearjaw_" + key
	if get_tree().get_node_count_in_group(group) >= 4:
		return
	var sound := AudioStreamPlayer3D.new()
	sound.stream = sounds[key]
	sound.bus = "Effects"
	sound.add_to_group("game_audio")
	sound.add_to_group(group)
	sound.volume_db = gain
	sound.pitch_scale = pitch
	sound.unit_size = 4.5
	sound.max_db = -6.0
	sound.max_distance = 39
	sound.finished.connect(sound.queue_free)
	get_parent().add_child(sound)
	sound.global_position = at
	sound.play()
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
		body = part
		near_mesh = part.mesh
		range_mesh = creature.get_meta("range_mesh")
		body.lod_bias = 0.27
		# The untextured silhouette follows the same skeleton, including
		# recoil, foot contacts and the release of the shoulder gun.
		var caster := MeshInstance3D.new()
		caster.name = "Shadow"
		caster.transform = part.transform
		caster.mesh = creature.get_meta("shadow_mesh")
		caster.skeleton = part.skeleton
		caster.skin = part.skin
		caster.lod_bias = body.lod_bias
		caster.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		part.get_parent().add_child(caster)
		body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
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


## A second vertex buffer keeps GPU skinning proportional to screen size.
## Both meshes share materials, bind order and overlapping index LODs.
## Hysteresis prevents swapping every tick near the transition or on zoom.
func update_mesh(distance_sq: float) -> void:
	if not range_mesh:
		return
	var camera := get_viewport().get_camera_3d()
	if not camera:
		return
	var pixels := get_viewport().get_visible_rect().size.y
	# The coarser body starts at about 5 cm object-space error. Delay the
	# handoff for the finer threshold and keep arm's-length detail in small windows.
	var threshold := 156.0 if get_viewport().mesh_lod_threshold <= 1.0 else 222.0
	var cut := maxf(3.0, pixels / (threshold * tan(deg_to_rad(camera.fov * 0.5))))
	if minion:
		cut *= SPLIT_SCALE
	if body.mesh == near_mesh and distance_sq > cut * cut:
		body.mesh = range_mesh
	elif body.mesh == range_mesh and distance_sq < 0.8 * cut * cut:
		body.mesh = near_mesh


func _arm() -> void:
	# The emitter already lives on the recoil slide. Use it as the bolt origin.
	gun_muzzle = model.root.find_child("Muzzle", true, false)
	assert(gun_muzzle != null)
	gun = gun_muzzle.get_parent()
	gun.visible = weapon_id != ""
	if gun.visible and asset == game_asset:
		# The two materials of Weapons._alien() also draw from the game RNG.
		cell_energy = randf_range(3.05, 3.45)
		shot_pitch = randf_range(0.95, 1.05)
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
		gun_muzzle.add_child(discharge)
	glow_light = gun_muzzle.get_node("ChargeCell")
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
	# The exported leap is already pitched. Its translation comes entirely
	# from CharacterBody3D. Short and long jumps settle on the floor signal.
	# Read the existing cooldowns. Only the Spitter glows before a shot.
	var distance := global_position.distance_to(player.global_position)
	if asset == game_asset and tod != _sky.tod:
		tod = _sky.tod
		skin_mat.set_shader_parameter("moon", MOON.get(tod, 0.0))
	var charging := los and distance > 4.5 and distance < 26.0 and not leaping
	var energy := 1.0 - smoothstep(0.0, 0.29, fire_cd) if charging else 0.0
	charge.emission_energy_multiplier = cell_energy + energy * 6.5
	discharge.expose(energy, shot_age)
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
		_anim_loop(key, clampf(horizontal / 6.0, 0.7, 1.6), 0.105)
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
	spent.mesh = model.root.get_meta("released_spitter")
	spent.impact.connect(_clatter)
	var pickup := _release_weapon(spent)
	spent.release(pickup, barrel, global_basis.x)
	released = true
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
