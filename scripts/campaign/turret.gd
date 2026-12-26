extends StaticBody3D
## The Sentry Turret gadget (design doc "Catalogue": 30 s, 200 HP; gadgets.gd
## places it and runs the 60 s cooldown).
##
## It shoots the nearest awake enemy it can see (wave-mode style enemies, or
## campaign ones that are investigating, searching or fighting; a dormant or
## patrolling enemy is left alone so the turret doesn't spring ambushes).
## Enemies fight back: an enemy closer to the turret than to the player aims
## at it (enemy.gd `decoy`; it still chases the player), and their fire hits
## it on its own physics layer (projectile.gd ALLY_LAYER). Blasts hurt it too
## (group "damageable"). Groups "ally" keep the player's own fire off it.

const ProjectileScript = preload("res://scripts/projectile.gd")
const Contact = preload("res://scripts/contact/contact.gd")
const Effects = preload("res://scripts/effects.gd")
const Sfx = preload("res://scripts/sfx.gd")

const MAX_HP := 200.0
const LIFE := 30.0
const RANGE := 30.0
const RATE := 0.14
const DAMAGE := 9.0
const LURE_RANGE := 25.0
const HEAD_Y := 1.15
const COLOR := Color(0.4, 0.9, 1.0)

var health := MAX_HP
var life := LIFE
var alive := true
var radius := 0.45
var height := 1.4
var player: Node3D
var target: Node3D = null
var shots := 0
var _scan := 0.0
var _cd := 0.0
var _flash := 0.0
var _head: Node3D
var _muzzle: Node3D
var _eye: StandardMaterial3D
var _body_mat: StandardMaterial3D


func _ready() -> void:
	add_to_group("ally")
	add_to_group("damageable")
	add_to_group("sentry_turret")
	collision_layer = ProjectileScript.ALLY_LAYER
	collision_mask = 0
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = radius
	sh.height = height
	cs.shape = sh
	cs.position.y = height * 0.5
	add_child(cs)
	_body_mat = StandardMaterial3D.new()
	_body_mat.albedo_color = Color(0.55, 0.58, 0.5)
	_body_mat.metallic = 0.6
	_body_mat.roughness = 0.45
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.08, 0.08, 0.09)
	dark.roughness = 0.7
	_eye = StandardMaterial3D.new()
	_eye.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_eye.albedo_color = COLOR * 3.0
	# tripod
	for i in 3:
		var a := TAU * i / 3.0
		var leg := _box(self, Vector3(0.06, 0.8, 0.06), dark, Vector3(cos(a) * 0.3, 0.32, sin(a) * 0.3))
		leg.rotation = Vector3(sin(a) * 0.45, 0, -cos(a) * 0.45)
	_cyl(self, 0.16, 0.5, _body_mat, Vector3(0, 0.75, 0))
	_head = Node3D.new()
	_head.position.y = HEAD_Y
	add_child(_head)
	_box(_head, Vector3(0.48, 0.32, 0.56), _body_mat, Vector3(0, 0, 0))
	var stripe := StandardMaterial3D.new()
	stripe.albedo_color = Color(0.85, 0.65, 0.12)
	stripe.roughness = 0.6
	_box(_head, Vector3(0.5, 0.06, 0.4), stripe, Vector3(0, 0.13, 0.02))
	_box(_head, Vector3(0.16, 0.09, 0.04), _eye, Vector3(0, 0.06, -0.29))
	for s in [-1.0, 1.0]:
		var b := _cyl(_head, 0.035, 0.55, dark, Vector3(0.09 * s, -0.04, -0.45))
		b.rotation.x = PI / 2
	_box(_head, Vector3(0.08, 0.16, 0.3), dark, Vector3(0.25, -0.02, 0.05))
	_muzzle = Node3D.new()
	_muzzle.position = Vector3(0, -0.04, -0.75)
	_head.add_child(_muzzle)
	var l := OmniLight3D.new()
	l.light_color = COLOR
	l.light_energy = 0.6
	l.omni_range = 2.5
	l.position = Vector3(0, 0.1, -0.4)
	_head.add_child(l)
	Sfx.play_at(self, "pickup", global_position + Vector3.UP, 0.0, 0.7)


func _box(parent: Node3D, size: Vector3, mat: Material, pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi


func _cyl(parent: Node3D, r: float, h: float, mat: Material, pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r
	cm.bottom_radius = r
	cm.height = h
	cm.radial_segments = 10
	mi.mesh = cm
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi


func is_alive() -> bool:
	return alive


## Whether the turret engages `e`: alive and awake (not dormant, guarding,
## patrolling or walking home).
static func awake(e: Node) -> bool:
	if not is_instance_valid(e) or not e.alive:
		return false
	return not e.aware or str(e.awareness) in ["investigate", "search", "combat"]


func take_damage(amount: float, _kind: String, _from: Vector3, _hit_pos = null) -> String:
	if not alive:
		return ""
	health -= amount
	_flash = 0.1
	if health <= 0.0:
		health = 0.0
		_destroy(true)
		return "kill"
	return "hit"


func _physics_process(delta: float) -> void:
	if not alive:
		return
	life -= delta
	_flash = maxf(_flash - delta, 0.0)
	_body_mat.emission_enabled = _flash > 0.0
	_body_mat.emission = Color(1.0, 0.3, 0.2)
	if life <= 0.0:
		_destroy(false)
		return
	_scan -= delta
	if _scan <= 0.0:
		_scan = 0.25
		target = _pick()
		_lure()
	_cd -= delta
	if target == null or not is_instance_valid(target) or not target.alive:
		target = null
		_head.rotation.y += delta * 0.8   # idle sweep
		_eye.albedo_color = COLOR * 3.0
		return
	_eye.albedo_color = Color(1.0, 0.3, 0.2) * 3.0
	var aim := _aim_point(target)
	var to := aim - _head.global_position
	var yaw := atan2(-to.x, -to.z) - global_rotation.y
	_head.rotation.y = lerp_angle(_head.rotation.y, yaw, minf(10.0 * delta, 1.0))
	_head.rotation.x = lerp_angle(_head.rotation.x, atan2(to.y, Vector2(to.x, to.z).length()), minf(10.0 * delta, 1.0))
	if _cd <= 0.0 and absf(angle_difference(_head.rotation.y, yaw)) < 0.25:
		_cd = RATE
		_shoot(aim)


func _aim_point(e: Node3D) -> Vector3:
	return e.global_position + Vector3.UP * float(e.height) * 0.55


func _sees(p: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * HEAD_Y, p, 1)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


## The nearest awake enemy in range and in sight.
func _pick() -> Node3D:
	var best: Node3D = null
	var best_d := RANGE
	for e in get_tree().get_nodes_in_group("enemy"):
		if not awake(e):
			continue
		var p := _aim_point(e)
		var d := p.distance_to(global_position)
		if d < best_d and _sees(p):
			best = e
			best_d = d
	return best


## Awake enemies nearer the turret than the player shoot at it.
func _lure() -> void:
	for e in get_tree().get_nodes_in_group("enemy"):
		if not awake(e):
			continue
		var at: Vector3 = (e as Node3D).global_position
		var d := at.distance_to(global_position)
		var near: bool = d < LURE_RANGE and (player == null or not is_instance_valid(player)
			or d < at.distance_to(player.global_position))
		if near and e.decoy == null:
			e.decoy = self
		elif not near and e.decoy == self:
			e.decoy = null


func _shoot(aim: Vector3) -> void:
	shots += 1
	var from := _muzzle.global_position
	var dir := (aim - from).normalized()
	var spread := 0.02
	dir = (dir + Vector3(randf_range(-spread, spread), randf_range(-spread, spread), randf_range(-spread, spread))).normalized()
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * (RANGE + 5.0), 1 | 4, [get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	var end := from + dir * (RANGE + 5.0)
	if not hit.is_empty():
		end = hit.position
		var c: Object = hit.collider
		if c != null and c.has_method("take_damage") and not (c as Node).is_in_group("player"):
			c.take_damage(DAMAGE, "ballistic", global_position, end)
		end = Contact.impact(self, from, hit)
		Effects.impact(self, end, hit.normal, Color(1.0, 0.75, 0.35))
	Effects.tracer(self, from, end, Color(1.0, 0.8, 0.45), 0.03)
	Effects.flash(self, from, Color(1.0, 0.75, 0.4), 2.0, 3.0, 0.06)
	Sfx.play_at(self, "rifle", from, -6.0, 1.25)
	get_tree().call_group("aware", "hear", global_position, 40.0)


func _destroy(broken: bool) -> void:
	alive = false
	remove_from_group("damageable")
	for e in get_tree().get_nodes_in_group("enemy"):
		if e.decoy == self:
			e.decoy = null
	var c := global_position + Vector3.UP * HEAD_Y
	if broken:
		Effects.burst(self, c, Vector3.UP, Color(1.0, 0.5, 0.2), 24, 7.0, 0.6, 0.08, 12.0, 120.0)
		Effects.flash(self, c, Color(1.0, 0.5, 0.2), 5.0, 6.0, 0.3)
		Sfx.play_at(self, "explosion", c, -2.0, 1.4)
	else:
		Effects.burst(self, c, Vector3.UP, COLOR, 14, 4.0, 0.5, 0.05, 2.0, 180.0)
		Sfx.play_at(self, "shield_break", c, -4.0, 1.3)
	queue_free()
