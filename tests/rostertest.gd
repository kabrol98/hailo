extends Node
## Exercise the real factory, skin, combat hooks and drops together. This also
## runs with no third-party packages and with the procedural setting.
const Enemy = preload("res://scripts/enemy.gd")
const Factory = preload("res://scripts/enemy_factory.gd")
const Thorn = preload("res://scripts/thorn/creature.gd")
const Weapons = preload("res://scripts/weapons.gd")
const SPEC := {
	"trooper": [55, "Fire", "repeater", 0.45, 1.85, 100],
	"bulwark": [51, "Slam", "spore_launcher", 0.85, 2.7, 400],
	"lancer": [64, "Charge", "lance", 0.4, 2.0, 250],
	"howler": [48, "Howl", "", 0.4, 1.6, 150],
	"sentry": [30, "Spit", "", 0.8, 2.4, 300],
}

var main: Node
var failures := 0


func _check(label: String, ok: bool) -> void:
	print("PASS " if ok else "FAIL ", label)
	if not ok:
		failures += 1


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


func _run() -> void:
	main.start_game()
	main.player.scripted = true
	main.player.godmode = true
	main.waves.set_physics_process(false)
	while NavigationServer3D.map_get_iteration_id(main.world.get_world_3d().navigation_map) == 0:
		await get_tree().physics_frame
	var animated: bool = main.settings.get_v("models") == "kit"
	_check("exactly five new scenes, enabled together", Thorn.assets.size() == (5 if animated else 0))
	_check("three detachable weapons", Weapons.thorn_meshes.size() == (3 if animated else 0))
	# Headless runs skip the loading viewport. Build its shell before any
	# live enemy so both the initial mesh and the independent flash are tested.
	var sample := Enemy._shield_visual()
	var surface := sample.material_override as StandardMaterial3D
	_check("loading shield uses additive transparency", surface.blend_mode == BaseMaterial3D.BLEND_MODE_ADD
			and surface.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA)
	for kind: String in SPEC:
		var stage := Node3D.new()
		main.world.add_child(stage)
		var a := Factory.create(kind, 9)
		a.player = main.player
		a.position = main.player.global_position + Vector3.BACK * 9
		stage.add_child(a)
		a.set_physics_process(false)
		var spec: Array = SPEC[kind]
		_check(kind + " capsule, weapon and score", is_equal_approx(a.radius, spec[3])
				and is_equal_approx(a.height, spec[4]) and a.score_value == spec[5] and a.weapon_id == spec[2])
		_check(kind + " follows the setting", (a is Thorn) == animated)
		if a.max_shield > 0.0:
			_check(kind + " shares shield geometry with an independent flash", a.shell != null
					and a.shell.mesh == sample.mesh and a.shell.material_override == a.shell_mat
					and a.shell_mat != surface and a.shell_mat.albedo_color.a == 0.0)
		else:
			_check(kind + " has no shield surface", a.shell == null)
		if animated and a is Thorn:
			var b := Factory.create(kind, 9) as Thorn
			b.player = main.player
			b.position = main.player.global_position + Vector3.BACK * 11
			stage.add_child(b)
			b.set_physics_process(false)
			_inspect(a, b)
			await _act(a)
			_finish(a, b)
			_check(kind + " preserves spawn and drop random sequence", _sequence(kind, false) == _sequence(kind, true))
		else:
			_check(kind + " original fallback", a.model.is_empty() and a.get_script() == Enemy)
		stage.free()
	sample.free()
	if animated:
		await _starts()
	print("ROSTERTEST DONE: %d failure(s)" % failures)
	main.test_finished(failures)


## A loop in isolation can plant perfectly and still slide on the first
## step. Drive real capsules from rest through the animation controller
## and the skeleton modifier on a flat strip above the level.
func _starts() -> void:
	var origin := Vector3(0, 64, 0)
	var floor_ := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(30, 1, 30)
	floor_.position = origin + Vector3.DOWN * 0.5
	floor_.add_child(shape)
	main.world.add_child(floor_)
	main.player.set_physics_process(false)
	main.player.global_position = origin + Vector3(7, 0, 7)
	await get_tree().physics_frame
	var directions := {"Walk": Vector3.FORWARD, "Run": Vector3.FORWARD, "Backstep": Vector3.BACK,
		"StrafeLeft": Vector3.LEFT, "StrafeRight": Vector3.RIGHT}
	var dt := 1.0 / Engine.physics_ticks_per_second
	for kind in ["trooper", "bulwark", "howler"]:
		for clip: String in Thorn.GAITS:
			var actor := Factory.create(kind, 7) as Thorn
			actor.player = main.player
			actor.position = origin + Vector3.UP * 0.04
			main.world.add_child(actor)
			actor.set_physics_process(false)
			var speed := 0.0
			var played := false
			for tick in 60:
				var target: float = actor.motion[clip].speed
				if clip == "Run" and tick >= 32:
					target = actor.motion.Walk.speed
				if tick >= 8:
					speed = move_toward(speed, target, dt * actor.accel)
				actor.velocity = directions[clip] * speed + Vector3.DOWN
				actor.move_and_slide()
				actor._animate_kit(dt)
				await get_tree().physics_frame
				played = played or actor.anim.current_animation == clip
			var pose := actor.posture
			_check("%s %s from rest, %d plants, %.2f mm slip" % [kind, clip, pose.plants, 1000.0 * pose.max_slip],
					played and pose.plants >= 2 and pose.max_slip < 0.002
					and (clip != "Run" or actor.anim.current_animation == "Walk"))
			actor.free()
	floor_.free()


func _inspect(a: Thorn, b: Thorn) -> void:
	var kind := a.type
	var spec: Array = SPEC[kind]
	_check(kind + " distinct mono action and shared impacts", a.sounds.action is AudioStreamWAV
			and not a.sounds.action.stereo and a.sounds.action.get_length() > 0.3
			and a.sounds.ground == b.sounds.ground)
	_check(kind + " complete, independent rig", a.rig.get_bone_count() == spec[0] and a.rig != b.rig
			and ResourceLoader.get_dependencies(a.asset.resource_path).is_empty()
			and a.anim.has_animation(spec[1]) and a.anim.has_animation("Death")
			and a.anim.get_animation("Idle").loop_mode == Animation.LOOP_LINEAR)
	_check(kind + " shared mesh and tracks, independent effects", a.body.mesh == b.body.mesh
			and a.skin_mat != b.skin_mat and a.charge != b.charge and a.anim != b.anim
			and a.anim.get_animation("Death") == b.anim.get_animation("Death"))
	_check(kind + " eases into the light of the next time of day", _follows_clock(a))
	_check(kind + " keeps ticking without a sky", _outlives_sky(a))
	var shadow := a.rig.find_child("Shadow", true, false) as MeshInstance3D
	_check(kind + " one shadow surface on the same skeleton", shadow and shadow.mesh.get_surface_count() == 1
			and shadow.skin == a.body.skin and shadow.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY)
	a.update_mesh(40000)
	_check(kind + " range buffer and signal order", a.body.mesh == a.range_mesh
			and a.body.mesh.surface_get_array_len(0) < a.near_mesh.surface_get_array_len(0)
			and a.body.mesh.surface_get_material(1).resource_name.ends_with(" eyes")
			and a.body.mesh.surface_get_material(2).resource_name.ends_with(" signal")
			and a.body.get_active_material(2) == a.charge)
	a.update_mesh(0.25)
	_check(kind + " close-up buffer", a.body.mesh == a.near_mesh and a.body.get_active_material(0) == a.skin_mat)
	if kind in ["trooper", "bulwark", "howler"]:
		for name_ in Thorn.GAITS:
			a.anim.play(name_, 0.0)
			a.anim.seek(0.0, true)
			var foot := a.rig.find_bone("Foot.R")
			var start := a.rig.get_bone_global_pose(foot).origin
			# Sample the last physics tick fully inside support. At 8 m/s
			# even half of one airborne sample moves a toe several cm.
			var span := floorf(a.anim.current_animation_length * a.motion[name_].stance * 60.0) / 60.0
			a.anim.seek(span, true)
			var end := a.rig.get_bone_global_pose(foot).origin
			var expected: float = a.motion[name_].speed * span
			_check("%s planted %s (%.4f m, expected %.4f)" % [kind, name_, start.distance_to(end), expected], absf(start.y - end.y) < 0.002
					and absf(start.distance_to(end) - expected) < 0.005)
		a.anim.play("Run", 0.0)
		a.anim.seek(0.0, true)


## The campaign clock changes the name of the light in one tick. The skin of
## everyone in view has to cross over slowly instead of switching. Only a jump
## between night and day, from the settings, takes effect at once.
func _follows_clock(a: Thorn) -> bool:
	var sky: Node = main.atmosphere
	var before: String = sky.tod
	var start: float = a.skin_mat.get_shader_parameter("moon")
	a.tod = "day"
	a.skin_mat.set_shader_parameter("moon", 0.0)
	var eases: Array[Tween] = []
	var ok := true
	# Time of day, share of the ease that passes, moon after it. Each change
	# comes before the last ease is over.
	for step: Array in [["dusk", 0.0, 0.0], ["dusk", 0.5, 0.14], ["night", 0.5, 0.57], ["day", 0.0, 0.0]]:
		sky.tod = step[0]
		a._pulse(0.0)
		if a._sky_ease:
			a._sky_ease.custom_step(Thorn.SKY_EASE * step[1])
			eases.append(a._sky_ease)
		ok = ok and is_equal_approx(a.skin_mat.get_shader_parameter("moon"), step[2])
	# An ease that was cut short must not pull the skin back.
	for old in eases:
		old.custom_step(Thorn.SKY_EASE)
	ok = ok and a.skin_mat.get_shader_parameter("moon") == 0.0
	sky.tod = before
	a.tod = before
	a.skin_mat.set_shader_parameter("moon", start)
	return ok and eases.size() == 3


## The tick that follows the sky also drives the charge cues.
func _outlives_sky(a: Thorn) -> bool:
	var sky := Thorn._sky
	var gone := Node.new()
	Thorn._sky = gone
	gone.free()
	var age := a.shot_age
	a._pulse(0.05)
	Thorn._sky = sky
	return is_equal_approx(a.shot_age, age + 0.05)


func _act(a: Thorn) -> void:
	a.los = true
	a.fire_cd = 0
	match a.type:
		"trooper":
			a._shoot_bolt()
			_check("burst leaves the stride playing", a.anim.current_animation == "Run"
					and a.overlay.current_animation == "Fire" and a.shots == 1)
		"bulwark":
			a._lob_mortar()
			_check("mortar recoils over the moving body", a.overlay.current_animation == "Lob"
					and a.anim.current_animation == "Run" and a.shots == 1)
			a._combat(1.0 / 60.0, 2.0)
			var fist := a.rig.find_bone("Palm.R")
			for tick in 19:
				a.anim.advance(1.0 / 60.0)
			var up := a.rig.get_bone_global_pose(fist).origin.y
			a.anim.seek(Enemy.SLAM_WINDUP, true)
			var down := a.rig.get_bone_global_pose(fist).origin.y
			_check("hammer strikes on the damage frame (%.2f to %.2f m)" % [up, down], a.anim.current_animation == "Slam"
					and not a.overlay.is_playing() and up > 1.78 and absf(down - 0.464) < 0.012)
		"lancer":
			a._pulse(0.01)
			var fins: Vector3 = a.skin_mat.get_shader_parameter("signal_light")
			_check("fins visible before the beam", fins.x > 0.0 and not a.beam_root.visible)
			a._combat(1.0 / 60.0, 18.0)
			_check("1.4 second aperture and beam lock", a.beam_root.visible and a.anim.current_animation == "Charge"
					and is_equal_approx(a.charge_t, a.anim.current_animation_length)
					and a.gun_muzzle.global_position.is_equal_approx(a.beam_root.global_position))
			a._combat(1.0, 18.0)
			a._pulse(0.01)
			_check("white lock at the end of the trace", a.beam_mat.albedo_color.g > 1.0
					and a.discharge.lamp.light_color == Color.WHITE
					and a.skin_mat.get_shader_parameter("signal_light").y > fins.y
					and a.gun_muzzle.global_position.is_equal_approx(a.beam_root.global_position))
			a._combat(0.41, 18.0)
			_check("beam release and recoil", not a.beam_root.visible and a.shots == 1 and a.anim.current_animation == "Fire")
		"howler":
			a._howl(a)
			a.overlay.seek(0.35, true)
			_check("throat inflates during the alarm", a.howled and a.overlay.current_animation == "Howl"
					and a.rig.get_bone_pose_scale(a.rig.find_bone("Gular")).x > 1.2)
		"sentry":
			var before := a.weak_point.global_position
			a.turret.rotation.y = 0.98
			await get_tree().physics_frame
			await get_tree().physics_frame
			_check("crown sweeps independently of the weak point", before == a.weak_point.global_position
					and a.to_local(a.mouth.global_position).x < -0.25)
			a._shoot_bolt()
			_check("sentry spits from its crown", a.shots == 1 and a.anim.current_animation == "Spit"
					and a._muzzle() == a.mouth.global_position)
			var hp := a.health
			a.take_damage(5.0, "ballistic", main.player.global_position, before)
			_check("rear sac still takes triple damage", is_equal_approx(hp - a.health, 15.0))


func _finish(a: Thorn, b: Thorn) -> void:
	var kind := a.type
	var weapon := a.weapon_id
	var from: Vector3 = main.player.global_position
	var tip := a._muzzle() if weapon != "" else Vector3.ZERO
	a.take_damage(9999, "ballistic", from, a.global_position + Vector3.UP)
	_check(kind + " individual death clip", not a.alive and a.anim.current_animation == "Death"
			and b.alive and b.anim.current_animation == "Idle" and b.flash_t == 0.0)
	if weapon == "":
		_check(kind + " no bogus weapon drop", a.spent == null)
	else:
		var prop := Weapons.model(weapon)
		add_child(prop)
		var muzzle: Vector3 = prop.get_meta("muzzle")
		var mesh := (prop.get_child(0) as MeshInstance3D).mesh
		var reach: float = mesh.get_meta("reach")
		# The rig still has the gun it was sculpted with, folded away. What it
		# carries, drops and leaves to the player lies along the same bore.
		var worn: Mesh = a.asset.get_meta("weapon")
		_check(kind + " same gun on the ground and in hand, as long as the rig's", a.released and not a.gun.visible
				and b.gun.visible and a.spent.mesh == mesh and mesh == Weapons.released(weapon)
				and absf(reach - worn.get_meta("reach")) < 0.0005 and absf(mesh.get_aabb().end.x - worn.get_aabb().end.x) < 0.025
				and a.spent.pickup.state.id == weapon and a.spent.pickup.state.battery > 0.0
				and a.spent.to_global(Vector3.RIGHT * reach).distance_to(tip) < 0.001 and muzzle.z < -0.43)
		prop.free()


func _sequence(kind: String, animated: bool) -> Array:
	var stage := Node3D.new()
	main.world.add_child(stage)
	var armed := Weapons.thorn_meshes
	if not animated:
		Weapons.thorn_meshes = {}
	seed(9137)
	var actor: Enemy = Thorn.new() if animated else Enemy.new()
	actor.setup(kind, 9)
	stage.add_child(actor)
	var result := [randi()]
	actor._drop_weapon()
	result.append(randi())
	stage.free()
	Weapons.thorn_meshes = armed
	return result
