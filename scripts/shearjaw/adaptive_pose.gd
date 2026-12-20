## Small, reversible adjustments after animation blending. All rays read only
## the arena. The Stalker's controller owns both motion and attack timing.
extends SkeletonModifier3D

const UP := Vector3.UP
const FORWARD := Vector3.RIGHT  # The imported animal faces +X.
# Measured from the skinned contact patch during Land, chart frames 0–8.
const PALM := Vector3(0.045, -0.0875, -0.026)
const BRACE := Vector3(0.619, 0.0, 0.364)
const PAD := Vector3(0.171, -0.0583, 0)
var actor: CharacterBody3D
var legs := []
var eyes := PackedInt32Array()
var arm := PackedInt32Array()
var bracing := false
var contact_point := Vector3.ZERO
var surface_up := UP
var palm_samples := 0
var palm_error := 0.0
var skull: int
var thorax: int
var cradle: int
var target := Vector3.ZERO
var focus := 0.0
var aim := 0.0
var tracking := false
var solve_feet := false
var solve_eyes := false
var ground_samples := 0
var max_adjustment := 0.0
var max_error := 0.0
var recoil := Vector3.ZERO
var kick := Vector3.ZERO
var peak_recoil := 0.0
var peak_convergence := 0.0
var plants := 0
var max_slip := 0.0


func _ready() -> void:
	var rig := get_skeleton()
	for joint in ["Arm.R", "Forearm.R", "Palm.R"]:
		arm.append(rig.find_bone(joint))
	skull = rig.find_bone("Skull")
	thorax = rig.find_bone("Thorax")
	cradle = rig.find_bone("Cradle")
	for side in [".R", ".L"]:
		var joints := PackedInt32Array()
		for name_ in ["Thigh", "Shin", "Heel", "Foot"]:
			joints.append(rig.find_bone(name_ + side))
		legs.append({
			"joints": joints, "height": 0.0, "up": UP, "phase": 0.5 if side == ".L" else 0.0,
			"locked": false, "anchor": Vector3.ZERO, "drag": Vector3.ZERO, "plane": Plane(),
		})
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


## Apply torque in skeleton space. Preserve the underlying clip, including
## the reaching hand if a round hits during a rake.
func strike(source: Vector3, contact: Vector3, damage: float) -> void:
	var rig := get_skeleton()
	var center := rig.get_bone_global_pose(thorax).origin
	var incoming := center - rig.to_local(source)
	incoming.y = 0.0
	var lever := rig.to_local(contact) - center
	var spin := lever.cross(incoming.normalized())
	spin.z += 0.12
	kick = (kick + spin * clampf(damage / 48.0, 0.09, 0.71)).limit_length(0.19)


func _physics_process(delta: float) -> void:
	# Exact damped oscillation. Multiple impacts can arrive in a single
	# physics tick. Opposite sides of the skull recoil in opposite directions.
	if recoil.length_squared() + kick.length_squared() > 0.00000001:
		var fade := exp(-16.0 * delta)
		var a := cos(31.0 * delta) * fade
		var b := sin(31.0 * delta) * fade
		var old := recoil
		recoil = old * a + kick * b
		kick = kick * a - old * b
		peak_recoil = maxf(peak_recoil, recoil.length())
	else:
		recoil = Vector3.ZERO
		kick = Vector3.ZERO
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
	if not solve_feet:
		return
	var grounded: bool = actor.is_on_floor() and not actor.leaping
	var space := get_world_3d().direct_space_state
	for leg in legs:
		var height := 0.0
		var normal := UP
		leg.plane = Plane()
		if grounded:
			var sole := rig.get_bone_global_pose(leg.joints[3]).origin + PAD
			sole.y = 0.0
			var at := rig.to_global(sole)
			if leg.locked:
				at.x = leg.anchor.x
				at.z = leg.anchor.z
			elif actor.anim.current_animation in actor.GAITS:
				# Physics moved the body before this frame's pose was evaluated.
				# At touchdown the paw is already travelling back at that speed.
				at -= actor.get_position_delta().slide(UP)
			var ray := PhysicsRayQueryParameters3D.create(at + UP * 0.20, at - UP * 0.22, 1)
			var hit := space.intersect_ray(ray)
			if not hit.is_empty() and hit.normal.y >= 0.85:
				height = clampf(rig.to_local(hit.position).y, -0.12, 0.12)
				normal = rig.global_basis.inverse() * hit.normal
				leg.plane = Plane(normal, rig.to_local(hit.position))
				ground_samples += 1
		else:
			leg.locked = false
			leg.drag = Vector3.ZERO
		var blend := 1.0 if leg.locked else 1.0 - exp(-58.0 * delta)
		leg.height = lerpf(leg.height, height, blend)
		leg.up = leg.up.lerp(normal, blend).normalized()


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


func _deflect(rig: Skeleton3D, id: int, angles: Vector3) -> void:
	var pose := rig.get_bone_global_pose(id)
	pose.basis = Basis.from_euler(angles) * pose.basis
	rig.set_bone_global_pose(id, pose)


func _turn(rig: Skeleton3D, id: int, point: Vector3, amount: float, limit: float, eye := false) -> float:
	var pose := rig.get_bone_global_pose(id)
	# Each eye bone's Y axis follows its optical axis in the bind pose.
	var axis := pose.basis.y.normalized()
	if not eye:
		var delta_basis := pose.basis * rig.get_bone_global_rest(id).basis.inverse()
		axis = (delta_basis * FORWARD).normalized()
	var offset := point - pose.origin
	if offset.length_squared() < 0.0001:
		return 0.0
	var q := Quaternion(axis, offset.normalized())
	var correction := minf(1, limit / maxf(0.0001, q.get_angle())) * amount
	pose.basis = Basis(Quaternion.IDENTITY.slerp(q, correction)) * pose.basis
	rig.set_bone_global_pose(id, pose)
	return q.get_angle() * correction


func _stance(rig: Skeleton3D, leg: Dictionary, pad: Vector3) -> Vector3:
	var clip: String = actor.anim.current_animation
	if clip not in actor.GAITS:
		leg.locked = false
		leg.drag = Vector3.ZERO
		return Vector3.ZERO
	# Match the support intervals in motion.locomotion. A crossfade can move
	# the paw even when both source clips have perfectly straight trajectories.
	var u := fposmod(actor.anim.current_animation_position / actor.anim.current_animation_length + leg.phase, 1.0)
	var contact := 0.51 if clip == "Walk" else 0.29
	if u < contact and (leg.locked or pad.y < 0.02):
		if not leg.locked:
			leg.anchor = rig.to_global(pad)
			leg.locked = true
			plants += 1
		# Bound the reach during sharp turns or external knockback.
		var reach := rig.to_local(leg.anchor) - pad
		reach.y = 0.0
		leg.drag = reach.limit_length(0.137)
		return leg.drag
	leg.locked = false
	# Release the offset through the first part of the airborne swing.
	if u < contact or u >= contact + 0.18:
		leg.drag = Vector3.ZERO
	return leg.drag * (1 - smoothstep(contact, contact + 0.18, u))


func _place(rig: Skeleton3D, leg: Dictionary) -> void:
	var ids: PackedInt32Array = leg.joints
	var foot := rig.get_bone_global_pose(ids[3])
	var pad := foot.origin + PAD
	var correction := _stance(rig, leg, pad)
	var weight := 1.0 if leg.locked else 1.0 - smoothstep(0.005, 0.105, pad.y)
	if weight <= 0.0 and correction.is_zero_approx():
		return
	var plane: Plane = leg.plane
	if leg.locked and plane.normal.y > 0.85:
		# The first support sample may land a few centimetres from the ray
		# after blending. Evaluate the slope at the locked point itself.
		var at := rig.to_local(leg.anchor)
		leg.height = clampf(at.y - plane.distance_to(at) / plane.normal.y, -0.12, 0.12)
		leg.up = plane.normal
	var q := Quaternion.IDENTITY.slerp(Quaternion(UP, leg.up), weight)
	var sink := pad.y - 0.00135 if leg.locked else minf(pad.y, 0.0)
	correction += UP * (float(leg.height) * weight - sink) + PAD - q * PAD
	if correction.length_squared() < 0.00000001:
		return
	var shift := _bend(rig, ids, correction)
	foot.origin += shift
	# Blending a swinging foot into a support pose can point the claws
	# below the slope. The bind pose puts all three pads on one plane.
	var basis_at_pad := rig.get_bone_global_rest(ids[3]).basis if leg.locked else foot.basis
	foot.basis = Basis(q) * basis_at_pad
	rig.set_bone_global_pose(ids[3], foot)
	max_adjustment = maxf(max_adjustment, shift.length())
	if leg.locked:
		var drift: Vector3 = rig.to_global(foot.origin + q * PAD) - leg.anchor
		max_slip = maxf(max_slip, Vector2(drift.x, drift.z).length())
	if weight > 0.99:
		max_error = maxf(max_error, (correction - shift).length())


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


## Solve either hip–knee–hock or shoulder–elbow–wrist without stretching.
func _bend(rig: Skeleton3D, ids: PackedInt32Array, correction: Vector3) -> Vector3:
	var root := rig.get_bone_global_pose(ids[0])
	var hinge := rig.get_bone_global_pose(ids[1])
	var end := rig.get_bone_global_pose(ids[2])
	var a := hinge.origin - root.origin
	var b := end.origin - hinge.origin
	var goal := end.origin + correction - root.origin
	var axis := goal.normalized()
	var d := clampf(goal.length(), absf(a.length() - b.length()) + 0.00025, a.length() + b.length() - 0.00025)
	# Preserve the animator's bend plane and both segment lengths. Clamp at
	# full extension to prevent a pole flip on the far side of a stone.
	var pole := a.slide(axis).normalized()
	if pole.is_zero_approx():
		return Vector3.ZERO
	var along := (a.length_squared() - b.length_squared() + d * d) / (2.0 * d)
	var joint := axis * along + pole * sqrt(maxf(0, a.length_squared() - along * along))
	var shift := axis * d + root.origin - end.origin
	root.basis = Basis(Quaternion(a.normalized(), joint.normalized())) * root.basis
	hinge.basis = Basis(Quaternion(b.normalized(), (axis * d - joint).normalized())) * hinge.basis
	hinge.origin = root.origin + joint
	end.origin += shift
	rig.set_bone_global_pose(ids[0], root)
	rig.set_bone_global_pose(ids[1], hinge)
	rig.set_bone_global_pose(ids[2], end)
	return shift
