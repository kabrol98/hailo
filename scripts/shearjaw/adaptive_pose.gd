## Small, reversible adjustments after animation blending. All rays read only
## the arena. The Stalker's controller owns both motion and attack timing.
extends "res://scripts/thorn/ground_pose.gd"

# Measured from the skinned contact patch during Land, chart frames 0–8.
const PALM := Vector3(0.045, -0.0875, -0.026)
const BRACE := Vector3(0.619, 0.0, 0.364)
const PAD := Vector3(0.171, -0.0583, 0)
var arm := PackedInt32Array()
var bracing := false
var contact_point := Vector3.ZERO
var surface_up := UP
var palm_samples := 0
var palm_error := 0.0


func _ready() -> void:
	var rig := get_skeleton()
	for joint in ["Arm.R", "Forearm.R", "Palm.R"]:
		arm.append(rig.find_bone(joint))
	skull = rig.find_bone("Skull")
	thorax = rig.find_bone("Thorax")
	cradle = rig.find_bone("Cradle")
	pad_offset = PAD
	contacts = {"Walk": 0.51, "Run": 0.29, "Gather": 0.29}
	_prepare_legs(rig)
	for side in [".R", ".L"]:
		for i in 3:
			eyes.append(rig.find_bone("Eye" + str(i) + side))


## Choose one point on the physical trail for the landing sound, impact
## spray and skin. The palm stays there while the elbow absorbs the landing.
func brace() -> Vector3:
	var at := get_skeleton().to_global(BRACE)
	var ray := PhysicsRayQueryParameters3D.create(at + UP * 0.22, at - UP * 0.22, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	bracing = not hit.is_empty() and hit.normal.y >= 0.85
	if not bracing:
		return at
	contact_point = hit.position
	surface_up = hit.normal
	return contact_point


func _physics_process(delta: float) -> void:
	_advance_impact(delta)
	if not actor.alive or not is_instance_valid(actor.player):
		return
	# The baked pose carries distant silhouettes. Never cull the gun's
	# tracking inside its firing range, even behind the player.
	var range_sq := actor.global_position.distance_squared_to(actor.player.global_position)
	actor.update_mesh(range_sq)
	solve_eyes = range_sq < 10.0 * 10.0
	if range_sq >= 20.0 * 20.0 and solve_feet:
		for leg in legs:
			leg.locked = false
			leg.drag = Vector3.ZERO
			leg.height = 0.0
			leg.up = UP
		bracing = false
	solve_feet = range_sq < 20.0 * 20.0
	if range_sq >= 30.0 * 30.0:
		tracking = false
		focus = 0.0
		aim = 0.0
		return
	var rig := get_skeleton()
	var watching: bool = actor.los and actor.anim.current_animation in ["Idle", "Guard", "Walk", "Run", "Gather"]
	var preparing: bool = watching and actor.gun.visible and not actor.slide.is_playing() and actor.fire_cd < 0.5
	var camera := actor.player.get("camera") as Camera3D
	var eye: Vector3 = camera.global_position if camera else actor.player.global_position + UP * 1.6
	if not tracking:
		target = eye
		tracking = true
	target = target.lerp(eye, 1.0 - exp(-24.0 * delta))
	focus = move_toward(focus, 1.0 if watching else 0.0, 6.0 * delta)
	aim = move_toward(aim, 1.0 if preparing else 0.0, 9.0 * delta)
	if solve_feet:
		_sample_terrain(rig, delta)


func _process_modification() -> void:
	var rig := get_skeleton()
	if not recoil.is_zero_approx():
		# Avoid rotating a planted wrist through the ground on landing.
		if actor.alive and actor.anim.current_animation != "Land":
			_deflect(rig, thorax, recoil * 0.39)
		_deflect(rig, skull, recoil * 0.79)
	if not actor.alive or actor.minion:
		# Hide just the gun on unarmed offspring and after the pickup takes over.
		rig.set_bone_pose_scale(cradle, Vector3.ONE * 0.0001)
	if not actor.alive or not is_instance_valid(actor.player):
		return
	if focus > 0.0:
		var gaze := rig.to_local(target)
		_turn(rig, skull, gaze, focus * 0.72, 0.26)
		# The primary pair acquires the player before the skull catches up.
		# Peripheral eyes make smaller corrections to keep watching the flanks.
		for i in (eyes.size() if solve_eyes else 0):
			var primary := i % 3 == 0
			var angle := _turn(rig, eyes[i], gaze, minf(1.0, focus * 1.8), 0.207 if primary else 0.065, true)
			peak_convergence = maxf(peak_convergence, angle)
	if aim > 0.0:
		var chest: Vector3 = actor.player.global_position + UP * 1.1
		_turn(rig, cradle, rig.to_local(chest), aim, 0.14)
	if solve_feet and actor.is_on_floor() and not actor.leaping:
		for leg in legs:
			_place(rig, leg)
		if bracing:
			_support_palm(rig)
	else:
		bracing = false


func _support_palm(rig: Skeleton3D) -> void:
	var wrist := rig.get_bone_global_pose(arm[2])
	var planting: bool = actor.anim.current_animation == "Land" and actor.anim.current_animation_position <= 8.0 / 48.0
	var weight := 1.0 if planting else 1.0 - smoothstep(0.11, 0.225, wrist.origin.y)
	if weight <= 0.0:
		bracing = false
		return
	var normal := rig.global_basis.inverse() * surface_up
	var q := Quaternion.IDENTITY.slerp(Quaternion(UP, normal), weight)
	var goal := rig.to_local(contact_point) + normal * 0.0025
	var correction := goal - wrist.origin - q * PALM
	if not planting:
		# Release the world lock but retain the terrain offset during lift.
		correction += wrist.origin - BRACE + PALM - UP * 0.0025
	var shift := _bend(rig, arm, (correction * weight).limit_length(0.14))
	wrist.origin += shift
	wrist.basis = Basis(q) * wrist.basis
	rig.set_bone_global_pose(arm[2], wrist)
	if planting:
		palm_samples += 1
		palm_error = maxf(palm_error, (wrist.origin + q * PALM).distance_to(goal))
