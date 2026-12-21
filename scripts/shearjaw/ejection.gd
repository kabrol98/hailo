## The standard pickup handles the projectile motion, charge and interaction.
## Its child keeps the barrel's orientation through release and ground contact.
extends MeshInstance3D

signal impact(point: Vector3, strength: float)

const Pickup = preload("res://scripts/weapon_pickup.gd")
const UP := Vector3.UP
const GRAVITY := 14.0  # WeaponPickup's acceleration in metres per second squared.
var pickup: Pickup
var spin: float
var yaw_speed: float
var settled := false
var bounces := 0
var bounce_speed := 0.0
var elapsed := 0.0
var resting_basis := Basis.IDENTITY
var resting_point := Vector3.ZERO


func _ready() -> void:
	# Reuse the two random draws from the procedural weapon's materials.
	spin = randf_range(10.8, 12.4)
	yaw_speed = randf_range(1.25, 1.53)


func release(item: Pickup, barrel: Transform3D, side: Vector3) -> void:
	pickup = item
	# Rotate about the same point on the first free frame as on the rig.
	# The original Spitter's grip is 330 mm behind its muzzle.
	item.global_position = barrel * Vector3(0, 0, mesh.get_meta("reach", 0.33))
	global_basis = (barrel.basis * Basis(UP, PI / 2)).orthonormalized()
	# The ejector throws clear of the shoulder. Keep the original vertical
	# impulse and use the random lateral impulse to vary the axial spin.
	spin += item.drop_velocity.dot(side)
	var ray := PhysicsRayQueryParameters3D.create(item.global_position, item.global_position + side * 1.36, 1)
	if not get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
		side = -side
		spin = -spin
	item.drop_velocity = side * 1.85 + UP * item.drop_velocity.y


func _physics_process(delta: float) -> void:
	if not pickup._resting:
		global_basis = Basis(UP, signf(spin) * yaw_speed * delta) * global_basis * Basis(Vector3.RIGHT, spin * delta)
		return
	if bounces == 0:
		_contact()
		bounce_speed = minf(1.12, absf(pickup.drop_velocity.y) * 0.18)
		bounces = 1
		impact.emit(resting_point, 1.0)
	else:
		elapsed += delta
	var height := elapsed * (bounce_speed - 0.5 * GRAVITY * elapsed)
	if height < 0.0:
		height = 0.0
		if bounces == 1:
			impact.emit(resting_point, 0.28)
			bounces = 2
			elapsed = 0.0
			bounce_speed *= 0.29
		else:
			settled = true
			set_physics_process(false)
	# A brief rocking motion, limited by the available clearance at each end.
	global_position = resting_point + UP * height
	global_basis = resting_basis * Basis(Vector3.BACK, height * 1.95)


func _contact() -> void:
	resting_point = pickup.global_position
	resting_basis = global_basis
	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(resting_point + UP * 0.18, resting_point - UP * 0.29, 1)
	var ground := space.intersect_ray(query)
	if ground.is_empty() or ground.normal.y < 0.72:
		return
	var normal: Vector3 = ground.normal
	# Keep axial roll. Set the bore parallel to the slope and lower the
	# actual hardware onto it. A fixed radius leaves the thin side floating.
	var axis := resting_basis.x.normalized()
	var tangent := axis.slide(normal).normalized()
	resting_basis = Basis(Quaternion(axis, tangent)) * resting_basis
	var down := -normal * resting_basis
	var support := 0.0
	var points: PackedVector3Array = mesh.get_meta("support_points") if mesh.has_meta("support_points") \
		else mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]  # older standalone art builds
	for point in points:
		support = maxf(support, point.dot(down))
	resting_point = ground.position + UP * ((support + 0.0015) / normal.y)
