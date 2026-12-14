extends RigidBody3D
## Player grenade: a frag, or (campaign unlocks) an EMP that strips shields
## within EMP_RADIUS and does no health damage, or an incendiary that leaves a
## burning patch (campaign/fire.gd Area: 4 m for 6 s).

const Effects = preload("res://scripts/effects.gd")
const Sfx = preload("res://scripts/sfx.gd")
const Fire = preload("res://scripts/campaign/fire.gd")

const EMP_RADIUS := 5.0

var fuse := 2.2
var kind := "frag"
var thrower: Node = null
var _light: OmniLight3D
var _blink := 0.0
var _bounces := 0


func _ready() -> void:
	collision_layer = 8
	collision_mask = 1 | 4
	mass = 0.4
	continuous_cd = true
	var pm := PhysicsMaterial.new()
	pm.bounce = 0.35
	pm.friction = 0.8
	physics_material_override = pm
	contact_monitor = true
	max_contacts_reported = 2
	body_entered.connect(_on_body_entered)
	var cs := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = 0.11
	cs.shape = sh
	add_child(cs)
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.11
	sm.height = 0.2
	mi.mesh = sm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.2, 0.26, 0.14)
	mat.roughness = 0.6
	mi.material_override = mat
	add_child(mi)
	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.3, 0.1)
	_light.omni_range = 1.5
	_light.light_energy = 0.0
	add_child(_light)


func _on_body_entered(_b: Node) -> void:
	if _bounces < 4 and linear_velocity.length() > 2.0:
		Sfx.play_at(self, "bounce", global_position, -4.0)
	_bounces += 1


func _physics_process(delta: float) -> void:
	fuse -= delta
	_blink += delta * (6.0 if fuse > 0.8 else 16.0)
	_light.light_energy = 2.0 if fmod(_blink, 1.0) < 0.3 else 0.0
	if fuse <= 0.0:
		if kind == "emp":
			_emp()
		elif kind == "incendiary":
			Fire.area_at(self, global_position, thrower)
		else:
			Effects.explode(self, global_position, 7.0, 135.0, "explosive", thrower)
		queue_free()


func _emp() -> void:
	Sfx.play_at(self, "shield_break", global_position, 4.0, 0.6)
	Effects.burst(self, global_position, Vector3.UP, Color(0.4, 0.7, 1.0), 40, 9.0, 0.5, 0.06, 2.0, 180.0)
	Effects.flash(self, global_position, Color(0.4, 0.7, 1.0), 6.0, 10.0, 0.25)
	for e in get_tree().get_nodes_in_group("enemy"):
		if not is_instance_valid(e) or not e.get("alive"):
			continue
		if (e as Node3D).global_position.distance_to(global_position) > EMP_RADIUS + float(e.get("radius") if e.get("radius") != null else 0.5):
			continue
		if float(e.get("shield") if e.get("shield") != null else 0.0) > 0.0:
			e.shield = 0.0
			e.shield_delay = maxf(float(e.shield_delay), 5.0)
			if e.has_method("_shield_break"):
				e._shield_break()
		if e.get("aware") and e.has_method("alert") and thrower is Node3D:
			e.alert((thrower as Node3D).global_position)
