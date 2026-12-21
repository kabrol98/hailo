## Pose corrections in skeleton space. Characters supply the support fraction
## for each of their own authored strides and opt into foot support.
extends SkeletonModifier3D

const UP := Vector3.UP
const MAX_DRAG := 0.137
const FORWARD := Vector3.RIGHT  # The imported animal faces +X.
var actor: CharacterBody3D
var legs := []
var eyes := PackedInt32Array()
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
var pad_offset := Vector3.ZERO
var contacts := {}
var walk_drag_limit := MAX_DRAG


func _prepare_legs(rig: Skeleton3D) -> void:
	for side in [".R", ".L"]:
		var joints := PackedInt32Array()
		for name_ in ["Thigh", "Shin", "Heel", "Foot"]:
			joints.append(rig.find_bone(name_ + side))
		legs.append({
			"joints": joints, "height": 0.0, "up": UP, "phase": 0.5 if side == ".L" else 0.0,
			"locked": false, "anchor": Vector3.ZERO, "drag": Vector3.ZERO, "plane": Plane(),
		})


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


func _advance_impact(delta: float) -> void:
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


func _sample_terrain(rig: Skeleton3D, delta: float) -> void:
	var grounded: bool = actor.is_on_floor() and not actor.leaping
	var space := get_world_3d().direct_space_state
	for leg in legs:
		var height := 0.0
		var normal := UP
		leg.plane = Plane()
		if grounded:
			var sole := rig.get_bone_global_pose(leg.joints[3]).origin + pad_offset
			sole.y = 0.0
			var at := rig.to_global(sole)
			if leg.locked:
				at.x = leg.anchor.x
				at.z = leg.anchor.z
			elif actor.anim.current_animation in contacts:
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
	if clip not in contacts:
		leg.locked = false
		leg.drag = Vector3.ZERO
		return Vector3.ZERO
	# Match the support intervals in the source clip. A crossfade can move
	# the paw even when both source clips have perfectly straight trajectories.
	var u := fposmod(actor.anim.current_animation_position / actor.anim.current_animation_length + leg.phase, 1.0)
	var contact: float = contacts[clip]
	if u < contact and (leg.locked or pad.y < 0.02):
		if not leg.locked:
			leg.anchor = rig.to_global(pad)
			leg.locked = true
			plants += 1
		# Bound the reach during sharp turns or external knockback.
		var reach := rig.to_local(leg.anchor) - pad
		reach.y = 0.0
		leg.drag = reach.limit_length(walk_drag_limit if clip == "Walk" else MAX_DRAG)
		return leg.drag
	leg.locked = false
	# Release the offset through the first part of the airborne swing.
	if u < contact or u >= contact + 0.18:
		leg.drag = Vector3.ZERO
	return leg.drag * (1 - smoothstep(contact, contact + 0.18, u))


func _place(rig: Skeleton3D, leg: Dictionary) -> void:
	var ids: PackedInt32Array = leg.joints
	var foot := rig.get_bone_global_pose(ids[3])
	var pad := foot.origin + pad_offset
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
	correction += UP * (float(leg.height) * weight - sink) + pad_offset - q * pad_offset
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
		var drift: Vector3 = rig.to_global(foot.origin + q * pad_offset) - leg.anchor
		max_slip = maxf(max_slip, Vector2(drift.x, drift.z).length())
	if weight > 0.99:
		max_error = maxf(max_error, (correction - shift).length())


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
