extends Node3D
## Simple raycast-stepped projectile (plasma bolts, mortar blobs). What it looks
## like is scripts/thorn/shot.gd: a bolt, or with gravity a sac and its slime.

const Contact = preload("res://scripts/contact/contact.gd")
const Effects = preload("res://scripts/effects.gd")
const Shot = preload("res://scripts/thorn/shot.gd")
const Quills = preload("res://scripts/thorn/quills.gd")
const Rocket = preload("res://scripts/arsenal/rocket.gd")

## Physics layers: 1 world, 2 player, 4 enemies, 8 grenades, 16 the shield
## dome (stops enemy fire, not the player's), 32 the player's deployables
## (a sentry turret: enemy fire hits it). The campaign gadgets make the last
## two; wave mode has nothing on them.
const DOME_LAYER := 16
const ALLY_LAYER := 32
const ENEMY_FIRE_MASK := 1 | 2 | DOME_LAYER | ALLY_LAYER

var vel := Vector3.ZERO
var damage := 10.0
var kind := "plasma"
var from_player := false
var shooter: Node = null
var grav := 0.0
var blast_radius := 0.0
var life := 4.0
var color := Color(1.0, 0.2, 0.8)
var size := 0.1
var stretch := 3.0
var with_light := false
var source_pos := Vector3.ZERO
## Optional: steer toward this node (charged Spitter seed). `homing` = turn rate.
var homing_target: Node3D = null
var homing := 0.0
## Optional: stick to whatever it hits (world or enemy, riding along with
## it) and burst `fuse` s later (the Brood Launcher's spores).
var sticky := false
var fuse := 1.5
## Optional: what it is instead of a bolt. "quill" stands in what it hits, and
## the last of a set bursts them for `burst` (thorn/quills.gd); "shard" is a
## splinter of bone; "orb" the Gall Cannon's; "missile" the Shrike's, which flies
## to the point its shooter looks at, turning `homing` radians a second.
var look := ""
var burst := 0.0
var stuck := false
var _stuck_to: Node3D = null
var _stuck_xf := Transform3D.IDENTITY
var _light: OmniLight3D
var _parts: Array = []
var _lit := true


func _ready() -> void:
	match look:
		"quill":
			add_child(Quills.shape("barb", color))
			_parts = [Shot.bolt(self, color, 0.045, 5.0)]
		"shard":
			var shard := Quills.shape("shard", color)
			shard.scale = Vector3.ONE * 1.7
			add_child(shard)
			_parts = [Shot.bolt(self, color, 0.032, 7.0)]
		"missile":
			add_child(Rocket.new())
		"orb":
			_parts = [Shot.bolt(self, color, size, 1.1, "pod")]
	if look != "":
		pass
	elif grav > 0.0:
		_parts = [Shot.sac(self, color, size), Shot.thread(self, color, size)]
	else:
		_parts = [Shot.bolt(self, color, size, stretch, "arc" if _human() else "plasma")]
	if with_light:
		var l := OmniLight3D.new()
		l.light_color = color
		l.light_energy = 1.6
		l.omni_range = 3.5
		add_child(l)
		_light = l
	if vel.length_squared() > 0.01:
		Effects.safe_look_at(self, global_position + vel)
	_launched.call_deferred()


## The Thorn have every colour but blue. What burns blue is the Arc Caster's.
func _human() -> bool:
	return color.b > maxf(color.r, color.g)


## The shooter has put it at the muzzle by now.
func _launched() -> void:
	if is_inside_tree():
		Shot.launched(_parts, global_position, vel, grav)


func _physics_process(delta: float) -> void:
	if stuck:
		_stuck_tick(delta)
		return
	life -= delta
	if life <= 0.0:
		if blast_radius > 0.0:
			Effects.explode(self, global_position, blast_radius, damage, kind, _source(), color)
		queue_free()
		return
	vel.y -= grav * delta
	if homing > 0.0 and homing_target != null and is_instance_valid(homing_target):
		var aim: Vector3 = homing_target.global_position + Vector3.UP * float(homing_target.get("head_y") if homing_target.get("head_y") != null else 1.0) * 0.7
		var spd := vel.length()
		vel = vel.normalized().slerp((aim - global_position).normalized(), clampf(homing * delta, 0.0, 1.0)) * spd
	elif look == "missile":
		_steer(delta)
	var from := global_position
	var to := from + vel * delta
	var mask := (1 | 4) if from_player else ENEMY_FIRE_MASK
	var q := PhysicsRayQueryParameters3D.create(from, to, mask)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		_impact(hit)
		return
	global_position = to
	if vel.length_squared() > 0.01:
		Effects.safe_look_at(self, to + vel)


## Toward what the shooter looks at, while they are alive and still hold the
## launcher.
func _steer(delta: float) -> void:
	var by := _source()
	if by == null or not by.alive or by.weapons[by.current].mode != "missile":
		return
	var eye: Transform3D = by.camera.global_transform
	var far := eye.origin - eye.basis.z * 200.0
	var hit := get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(eye.origin, far, 1 | 4, [by.get_rid()]))
	var to: Vector3 = (hit.position if not hit.is_empty() else far) - global_position
	# what lies behind it by now is missed
	if to.dot(vel) > 0.0 and to.length() > 1.5:
		vel = vel.normalized().slerp(to.normalized(), clampf(homing * delta, 0.0, 1.0)) * vel.length()


## The shooter, or null once it's gone: a bulwark can die and be freed while
## its mortar is still in the air, and a freed node can't be passed on.
func _source() -> Node:
	return shooter if is_instance_valid(shooter) else null


func _impact(hit: Dictionary) -> void:
	var pos: Vector3 = hit.position
	var normal: Vector3 = hit.normal
	var at := Contact.impact(self, global_position, hit)
	if sticky:
		_stick(hit)
		return
	if blast_radius > 0.0:
		Effects.explode(self, pos + normal * 0.2, blast_radius, damage, kind, _source(), color)
	else:
		var c: Object = hit.collider
		if c != null and c.has_method("take_damage"):
			var dealt := damage
			if look == "quill" and c is Node3D and Quills.stick(c, pos, vel.normalized(), color) >= Quills.FULL:
				dealt += burst
			var res = c.take_damage(dealt, kind, source_pos, pos)
			if from_player and shooter != null and is_instance_valid(shooter) and shooter.has_method("register_hit"):
				shooter.register_hit(res)
		pos = at
		if _human():
			Shot.splash(self, pos + normal * 0.05, normal, color, 8, 5.0, 0.16, 0.04, 0.0, true)
		else:
			Shot.splash(self, pos + normal * 0.05, normal, color)
	queue_free()


## Sticky: glue to the surface hit (and ride along if it moves).
func _stick(hit: Dictionary) -> void:
	stuck = true
	var pos: Vector3 = hit.position
	var normal: Vector3 = hit.normal
	global_position = pos + normal * size * 0.6
	var c: Object = hit.collider
	if c is Node3D and is_instance_valid(c):
		_stuck_to = c
		_stuck_xf = _stuck_to.global_transform.affine_inverse() * global_transform
	Shot.splash(self, pos, normal, color, 6, 2.5, 0.25, 0.04)
	if grav > 0.0:
		Shot.settle(_parts[0], normal)
		_parts[1].visible = false


func _stuck_tick(delta: float) -> void:
	if _stuck_to != null:
		if is_instance_valid(_stuck_to) and _stuck_to.is_inside_tree():
			global_transform = _stuck_to.global_transform * _stuck_xf
		else:
			_stuck_to = null
	fuse -= delta
	if _light != null:
		# blinks faster as it ripens
		var lit := fmod(fuse * (6.0 if fuse > 0.5 else 14.0), 1.0) < 0.45
		_light.light_energy = 2.4 if lit else 0.3
		if lit != _lit and grav > 0.0:
			_lit = lit
			Shot.pulse(_parts[0], 2.4 if lit else 0.15, 0.0)
	if fuse <= 0.0:
		Effects.explode(self, global_position, blast_radius, damage, kind, _source(), color)
		queue_free()
