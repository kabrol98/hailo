## The standard pickup handles the projectile motion, charge and interaction.
## Its child keeps the barrel's orientation through release and ground contact.
extends MeshInstance3D

signal impact(point: Vector3, strength: float)

const Pickup = preload("res://scripts/weapon_pickup.gd")
const UP := Vector3.UP
const GRAVITY := 14.0  # WeaponPickup's acceleration in metres per second squared.
## Seconds in which a gun comes from the size its Thorn carried it at to the
## size the player holds it at (the mesh's "held" meta).
const SHRINK := 0.55
var pickup: Pickup
var carried := 1.0  # the size its Thorn had it at
var spin: float
var yaw_speed: float
var settled := false
var bounces := 0
var bounce_speed := 0.0
var elapsed := 0.0
var resting_basis := Basis.IDENTITY
var resting_point := Vector3.ZERO
var loose := 0.0  # seconds since the release
# A gun with a grip falls over onto one of its flanks ("rests" in its mesh).
var falling := false
var fall_time := 0.0
var fallen := 0.0
var upright := Quaternion.IDENTITY
var lying := Quaternion.IDENTITY
var ground_point := Vector3.ZERO
var ground_normal := UP


func _ready() -> void:
	# Reuse the two random draws from the procedural weapon's materials.
	spin = randf_range(10.8, 12.4)
	yaw_speed = randf_range(1.25, 1.53)


func release(item: Pickup, barrel: Transform3D, side: Vector3, grown := 1.0) -> void:
	pickup = item
	# Rotate about the same point on the first free frame as on the rig.
	# The original Spitter's grip is 330 mm behind its muzzle.
	carried = grown
	item.global_position = barrel * Vector3(0, 0, mesh.get_meta("reach", 0.33) * grown)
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
	loose += delta
	var size := lerpf(carried, mesh.get_meta("held", 1.0), smoothstep(0.0, SHRINK, loose))
	if not pickup._resting:
		global_basis = Basis(UP, signf(spin) * yaw_speed * delta) * global_basis.orthonormalized() * Basis(Vector3.RIGHT, spin * delta) * size
		return
	if bounces == 0:
		_contact(size)
		bounce_speed = minf(1.12, absf(pickup.drop_velocity.y) * 0.18)
		bounces = 1
		impact.emit(resting_point, 1.0)
	else:
		elapsed += delta
		if falling:
			_fall(delta, size)
	var height := elapsed * (bounce_speed - 0.5 * GRAVITY * elapsed)
	if height < 0.0:
		height = 0.0
		if bounces == 1:
			impact.emit(resting_point, 0.28)
			bounces = 2
			elapsed = 0.0
			bounce_speed *= 0.29
		elif fallen >= fall_time and loose >= SHRINK:
			settled = true
			set_physics_process(false)
	# A brief rocking motion, limited by the available clearance at each end.
	global_position = resting_point + UP * height
	global_basis = resting_basis * Basis(Vector3.BACK, height * 1.95) * size


func _contact(size: float) -> void:
	resting_point = pickup.global_position
	resting_basis = global_basis.orthonormalized()
	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(resting_point + UP * 0.18, resting_point - UP * 0.29, 1)
	var ground := space.intersect_ray(query)
	if ground.is_empty() or ground.normal.y < 0.72:
		return
	ground_point = ground.position
	ground_normal = ground.normal
	if mesh.has_meta("rests"):
		# Whichever flank is lower. It pivots on what touched first, so it
		# never stands on its grip or lies with the grip in the air.
		var flanks: PackedVector3Array = mesh.get_meta("rests")
		var down := -ground_normal * resting_basis
		var flank := flanks[0] if down.dot(flanks[0]) > down.dot(flanks[1]) else flanks[1]
		upright = resting_basis.get_rotation_quaternion()
		lying = Quaternion(resting_basis * flank, -ground_normal) * upright
		fall_time = 0.12 + 0.17 * upright.angle_to(lying)
		falling = true
		_fall(0.0, size)
		return
	# Keep axial roll. Set the bore parallel to the slope and lower the
	# actual hardware onto it. A fixed radius leaves the thin side floating.
	var axis := resting_basis.x.normalized()
	var tangent := axis.slide(ground_normal).normalized()
	resting_basis = Basis(Quaternion(axis, tangent)) * resting_basis
	_lower(size)


## Slowly off its edge, then faster, and dead when the flank meets the ground.
func _fall(delta: float, size: float) -> void:
	fallen += delta
	var t := minf(fallen / fall_time, 1.0)
	resting_basis = Basis(upright.slerp(lying, t * t * (1.5 - 0.5 * t)))
	_lower(size)


## Puts the lowest point of the gun on the ground.
func _lower(size: float) -> void:
	var down := -ground_normal * resting_basis
	var support := 0.0
	var points: PackedVector3Array = mesh.get_meta("support_points") if mesh.has_meta("support_points") \
		else mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]  # older standalone art builds
	for point in points:
		support = maxf(support, point.dot(down))
	resting_point = ground_point + UP * ((support * size + 0.0015) / ground_normal.y)
