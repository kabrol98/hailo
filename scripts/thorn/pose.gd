## Apply targeting, impact, slope and strafe adjustments after clip blending.
## The rig faces +X, so Z is right and a positive rotation about Z lifts the bore.
extends "res://scripts/thorn/ground_pose.gd"

var neck := -1
var bank := 0.0
var barrel_target := Vector3.ZERO
var _sweep := 0.0


func _ready() -> void:
	var rig := get_skeleton()
	skull = rig.find_bone("Skull")
	neck = rig.find_bone("Neck")
	thorax = rig.find_bone("Mantle" if actor.type == "lancer" else "Thorax")
	cradle = rig.find_bone("Cradle")
	for side in [".R", ".L"]:
		eyes.append(rig.find_bone("Eye0" + side))
	if actor.motion.has("Run"):
		_prepare_legs(rig)
		# The walk briefly supports both feet. Keep the trailing pad planted
		# as the longer run fades out, especially on the tall bulwark.
		walk_drag_limit = actor.height * 0.125
		pad_offset = Vector3.DOWN * rig.get_bone_global_rest(legs[0].joints[3]).origin.y
		for clip in actor.GAITS:
			contacts[clip] = actor.motion[clip].stance


func _physics_process(delta: float) -> void:
	_advance_impact(delta)
	if not actor.alive or not is_instance_valid(actor.player):
		return
	var rig := get_skeleton()
	var distance_sq := actor.global_position.distance_squared_to(actor.player.global_position)
	actor.update_mesh(distance_sq)
	solve_eyes = distance_sq < 100.0
	var close := distance_sq < 18.0 * 18.0
	if solve_feet and not close:
		for leg in legs:
			leg.locked = false
			leg.drag = Vector3.ZERO
			leg.height = 0.0
			leg.up = UP
	solve_feet = not legs.is_empty() and close
	if solve_feet:
		_sample_terrain(rig, delta)
	if actor.type == "sentry":
		_sweep = actor.turret.rotation.y
	elif actor.type == "lancer":
		var lateral := actor.velocity.dot(actor.global_basis.x)
		bank = lerpf(bank, clampf(-0.066 * lateral, -0.33, 0.33), 1 - exp(-9.0 * delta))
	var watching: bool = actor.los and actor.awareness == "combat" and actor.stun_t <= 0.0
	var charging: bool = actor.charge_t > 0.0
	var active: bool = (watching or charging) and actor._cur_anim not in ["Slam", "Hit", "Howl"]
	if not active and focus <= 0 and aim <= 0:
		tracking = false
		return
	focus = move_toward(focus, 1.0 if active else 0.0, 6.0 * delta)
	aim = move_toward(aim, 1.0 if active and actor.shot_age > 0.12 else 0.0, 13.5 * delta)
	var victim: Node3D = actor._aim_node()
	var at := victim.global_position + UP * 1.31
	target = target.lerp(at, 1.0 - exp(-24.0 * delta)) if tracking else at
	tracking = true
	barrel_target = target - UP * 0.21
	if charging:
		barrel_target = actor.beam_aim
	elif actor.weapon_id == "spore_launcher" and actor.gun_muzzle:
		# Tangent of Enemy's ballistic arc at release.
		var landing: Vector3 = victim.global_position + actor._aim_vel(victim) * 0.6
		var flight := clampf(actor.gun_muzzle.global_position.distance_to(landing) / 14.0, 0.9, 2.4)
		barrel_target = landing + UP * (7.0 * flight * flight)


func _process_modification() -> void:
	var rig := get_skeleton()
	if not actor.alive:
		if cradle >= 0 and actor.released:
			rig.set_bone_pose_scale(cradle, Vector3.ONE * 0.0001)
		return
	if not recoil.is_zero_approx():
		if actor._cur_anim != "Slam":
			_deflect(rig, thorax, recoil * 0.34)
		_deflect(rig, skull, recoil * 0.83)
	if actor.type == "sentry":
		_deflect(rig, neck, UP * _sweep * 0.38)
		_deflect(rig, skull, UP * _sweep * 0.62)
	elif actor.type == "lancer" and absf(bank) > 0.002:
		_deflect(rig, thorax, FORWARD * bank)
		_deflect(rig, skull, FORWARD * (-bank * 0.68))
	if focus > 0.0:
		var point := rig.to_local(target)
		if actor.type == "sentry":
			# The turret controller owns yaw and its stops. Aim vertically.
			var offset := point - rig.get_bone_global_pose(skull).origin
			var pitch := atan2(offset.y, Vector2(offset.x, offset.z).length())
			var tilt := Vector3.BACK.rotated(UP, _sweep) * clampf(pitch, -0.49, 0.41) * focus
			_deflect(rig, skull, tilt)
		elif actor.type != "howler" or actor._call_age > 0.82:
			_turn(rig, skull, point, focus * 0.64, 0.31)
		if solve_eyes:
			for eye in eyes:
				var angle := _turn(rig, eye, point, minf(1, 1.9 * focus), 0.24, true)
				peak_convergence = maxf(peak_convergence, angle)
	if cradle >= 0 and aim > 0.0:
		_turn(rig, cradle, rig.to_local(barrel_target), aim, 0.53)
	if solve_feet and actor.is_on_floor():
		for leg in legs:
			_place(rig, leg)
