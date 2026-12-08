extends RefCounted
## The autotest bot (--autotest): fills the player's input intents instead of
## the keyboard / controller. It turns to the nearest enemy in sight (body or
## head), strafes, fires when on target, aims at range, melees up close,
## throws the odd grenade, reloads and swaps away from empty or overheated
## weapons. With no enemy in sight it walks back toward the middle of the map.

const Weapons = preload("res://scripts/weapons.gd")

var player: CharacterBody3D
var _strafe := 1.0
var _strafe_t := 0.0


func _init(p: CharacterBody3D) -> void:
	player = p


func drive(delta: float) -> void:
	var p := player
	var camera: Camera3D = p.camera
	var head: Node3D = p.head
	p.in_move = Vector2.ZERO
	p.in_fire = false
	p.in_fire_just = false
	p.in_aim = false
	p.in_jump = false
	p.in_sprint = false
	p.in_crouch = false
	p.in_reload = false
	p.in_switch = false
	p.in_select = -1
	p.in_grenade = false
	p.in_melee = false
	var best: Node3D = null
	var best_d := 1e9
	var best_aim := Vector3.ZERO
	var space := p.get_world_3d().direct_space_state
	for e in p.get_tree().get_nodes_in_group("enemy"):
		var d := p.global_position.distance_to((e as Node3D).global_position)
		if d < best_d and d < 70.0:
			# the body, else the head: an enemy firing over a wall or through a
			# window shows only its head, and the bot has to answer it
			for y in [1.0, float(e.head_y)]:
				var aim: Vector3 = (e as Node3D).global_position + Vector3.UP * y
				var q := PhysicsRayQueryParameters3D.create(camera.global_position, aim, 1)
				if space.intersect_ray(q).is_empty():
					best = e
					best_d = d
					best_aim = aim
					break
	_strafe_t -= delta
	if _strafe_t <= 0.0:
		_strafe_t = randf_range(1.0, 2.5)
		_strafe = -_strafe
	if best != null:
		var tgt := best_aim
		var to := tgt - camera.global_position
		var yaw := atan2(-to.x, -to.z)
		var pitch := atan2(to.y, Vector2(to.x, to.z).length())
		p.rotation.y = lerp_angle(p.rotation.y, yaw, minf(8.0 * delta, 1.0))
		head.rotation.x = lerpf(head.rotation.x, pitch, minf(8.0 * delta, 1.0))
		var err := absf(angle_difference(p.rotation.y, yaw)) + absf(head.rotation.x - pitch)
		p.in_fire = err < 0.08
		p.in_aim = best_d > 20.0
		p.in_move = Vector2(_strafe, 0.3 if best_d > 15.0 else -0.3)
		if best_d < 2.5:
			p.in_melee = true
		if best_d < 22.0 and best_d > 8.0 and randf() < 0.004:
			p.in_grenade = true
	else:
		var to_c := Vector3(0, 0, 8) - p.global_position
		if to_c.length() > 4.0:
			p.rotation.y = lerp_angle(p.rotation.y, atan2(-to_c.x, -to_c.z), minf(4.0 * delta, 1.0))
			p.in_move = Vector2(0, -1)
	p.in_fire_just = p.in_fire
	var w: Dictionary = p.weapons[p.current]
	var other: int = 1 - p.current
	if w.overheated > 0.0 or Weapons.is_empty(w):
		if p.weapons.size() > 1 and not Weapons.is_empty(p.weapons[other]) and p.weapons[other].overheated <= 0.0:
			p.in_switch = true
	elif Weapons.uses_mag(w) and w.ammo == 0:
		p.in_reload = true
	if w.mode == "beam" and w.charge >= w.charge_time:
		p.in_fire = false
