extends StaticBody3D
## A hive's heart or one of its spawner pods: a pulsing growth that takes
## damage like an enemy (hitscan, bolts and blasts) and breaks when emptied.

signal destroyed(part: Node)

const Effects = preload("res://scripts/effects.gd")
const Sfx = preload("res://scripts/sfx.gd")

var kind := "heart"
var max_health := 600.0
var health := 600.0
var alive := true
var size := 1.4
var color := Color(0.85, 0.2, 0.55)
var _mat: StandardMaterial3D
var _mesh: MeshInstance3D
var _flash := 0.0
var _t := 0.0


func _ready() -> void:
	add_to_group("damageable")
	add_to_group("hive_part")
	collision_layer = 1
	collision_mask = 0
	health = max_health
	var shape := CollisionShape3D.new()
	var sph := SphereShape3D.new()
	sph.radius = size
	shape.shape = sph
	shape.position.y = size
	add_child(shape)
	_mat = StandardMaterial3D.new()
	_mat.albedo_color = color.darkened(0.5)
	_mat.emission_enabled = true
	_mat.emission = color
	_mat.emission_energy_multiplier = 1.5
	_mat.roughness = 0.35
	_mesh = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = size
	sm.height = size * (2.0 if kind == "heart" else 2.6)
	sm.radial_segments = 16
	sm.rings = 8
	_mesh.mesh = sm
	_mesh.material_override = _mat
	_mesh.position.y = size
	add_child(_mesh)
	var l := OmniLight3D.new()
	l.light_color = color
	l.light_energy = 1.4 if kind == "heart" else 0.7
	l.omni_range = size * 6.0
	l.position.y = size * 1.4
	add_child(l)


func is_alive() -> bool:
	return alive


func _process(delta: float) -> void:
	if not alive:
		return
	_t += delta
	_flash = maxf(_flash - delta, 0.0)
	var beat := pow(maxf(sin(_t * (3.2 if kind == "heart" else 2.0)), 0.0), 6.0)
	_mesh.scale = Vector3.ONE * (1.0 + beat * 0.06)
	_mat.emission_energy_multiplier = 1.2 + beat * 1.8 + (4.0 if _flash > 0.0 else 0.0)


func take_damage(amount: float, _kind: String, _from: Vector3, hit_pos = null) -> String:
	if not alive:
		return ""
	health -= amount
	_flash = 0.08
	if hit_pos is Vector3:
		Effects.burst(self, hit_pos, Vector3.UP, color, 5, 4.0, 0.3, 0.06)
	if health > 0.0:
		return "hit"
	alive = false
	remove_from_group("damageable")
	var c := global_position + Vector3.UP * size
	Effects.burst(self, c, Vector3.UP, color, 30, 9.0, 0.8, 0.12, 12.0, 180.0)
	Effects.flash(self, c, color, 6.0, size * 8.0, 0.5)
	Sfx.play_at(self, "shield_break", c, 4.0, 0.6)
	destroyed.emit(self)
	queue_free()
	return "kill"
