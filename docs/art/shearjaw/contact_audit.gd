## Test-only CPU skinning of the actual exported mesh. During a foot or palm
## plant, check the lowest deformed point against the jungle collision mesh.
extends RefCounted

var samples := PackedInt32Array([0, 0, 0])
var low := INF
var high := -INF
var groups := [PackedInt32Array(), PackedInt32Array(), PackedInt32Array()]
var positions: PackedVector3Array
var bones: PackedInt32Array
var weights: PackedFloat32Array
var indices := PackedInt32Array()
var inverse: Array[Transform3D] = []


func watch(enemy: CharacterBody3D) -> void:
	var rig: Skeleton3D = enemy.gun.get_parent()
	if indices.is_empty():
		var part: MeshInstance3D = enemy.model.root.find_children("*", "MeshInstance3D", true, false)[0]
		var data := part.mesh.surface_get_arrays(0)
		positions = data[Mesh.ARRAY_VERTEX]
		bones = data[Mesh.ARRAY_BONES]
		weights = data[Mesh.ARRAY_WEIGHTS]
		for bind in part.skin.get_bind_count():
			var name_ := part.skin.get_bind_name(bind)
			var index := part.skin.get_bind_bone(bind) if name_.is_empty() else rig.find_bone(name_)
			assert(index >= 0)
			indices.append(index)
			inverse.append(part.skin.get_bind_pose(bind))
		for i in positions.size():
			var bone := String(rig.get_bone_name(indices[bones[4 * i]]))
			if bone == "Foot.R":
				groups[0].append(i)
			elif bone == "Foot.L":
				groups[1].append(i)
			elif bone.ends_with(".R") and bone.get_slice(".", 0).rstrip("012") in ["Digit", "Tip", "Palm"]:
				groups[2].append(i)
		for group in groups:
			assert(group.size() > 100)
	rig.skeleton_updated.connect(_sample.bind(rig, enemy))


func _lowest(group: PackedInt32Array, matrices: Array[Transform3D], surface: Plane) -> Vector3:
	var point := Vector3.ZERO
	var lowest := INF
	for vertex in group:
		var world := Vector3.ZERO
		var total := 0.0
		for k in range(vertex * 4, vertex * 4 + 4):
			if weights[k] > 0.0:
				world += (matrices[bones[k]] * positions[vertex]) * weights[k]
				total += weights[k]
		world /= total
		var height := surface.distance_to(world)
		if height < lowest:
			lowest = height
			point = world
	return point


func _ground(space: PhysicsDirectSpaceState3D, point: Vector3) -> Dictionary:
	var ray := PhysicsRayQueryParameters3D.create(point + Vector3.UP * 0.45, point - Vector3.UP * 0.6, 1)
	var hit := space.intersect_ray(ray)
	assert(not hit.is_empty())
	return hit


func _sample(rig: Skeleton3D, enemy: CharacterBody3D) -> void:
	if not enemy.alive:
		return
	var pose = enemy.posture
	var matrices: Array[Transform3D] = []
	for side in 3:
		if side < 2 and not pose.legs[side].locked:
			continue
		if side == 2 and (enemy.anim.current_animation != "Land" or enemy.anim.current_animation_position > 8.0 / 48.0):
			continue
		if matrices.is_empty():
			for i in indices.size():
				matrices.append(rig.global_transform * rig.get_bone_global_pose(indices[i]) * inverse[i])
		var space := rig.get_world_3d().direct_space_state
		var anchor: Vector3 = pose.legs[side].anchor if side < 2 else pose.contact_point
		var hit := _ground(space, anchor)
		var point := _lowest(groups[side], matrices, Plane(hit.normal, hit.position))
		# A claw may sit on the next triangle across a slope change.
		var gap: float = point.y - _ground(space, point).position.y
		low = minf(low, gap)
		high = maxf(high, gap)
		samples[side] += 1


func verify() -> void:
	print("Deformed contact samples ", samples, " ground clearance ", low * 1000, " to ", high * 1000, " mm")
	assert(samples[0] > 600 and samples[1] > 600 and samples[2] >= 160)
	assert(low >= -0.001 and high < 0.008)
