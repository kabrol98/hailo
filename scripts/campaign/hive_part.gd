extends StaticBody3D
## A hive's heart, one of its spawner pods, a fallen seed or an alarm spore
## (kind "alarm": a frilled horn its howlers run to): a pulsing growth that
## takes damage like an enemy (hitscan, bolts and blasts) and breaks when
## emptied. A boss brings its own `art`; the rest wear environment/growth.gd.

signal damaged(amount: float, hp: float)
signal destroyed(part: Node)

const Shaders = preload("res://scripts/shaders.gd")
const Growth = preload("res://scripts/environment/growth.gd")
const Effects = preload("res://scripts/effects.gd")
const Sfx = preload("res://scripts/sfx.gd")

var kind := "heart"
var max_health := 600.0
var health := 600.0
var alive := true
var size := 1.4
var color := Color(0.85, 0.2, 0.55)
var art: Node
var socket := ""
var _emitter: StandardMaterial3D
var _mat: ShaderMaterial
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
	if art:
		_mat = Shaders.enemy_skin(color.darkened(0.48), color, 1.5)
		_mesh = MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = size
		sm.height = size * {"heart": 2.0, "alarm": 3.4}.get(kind, 2.6)
		sm.radial_segments = 28
		sm.rings = 14
		_mesh.mesh = sm
		_mesh.material_override = _mat
		_mesh.position.y = size
		add_child(_mesh)
	else:
		# The game's random stream must not move: the two enemy skins this
		# growth used to wear each took one of these for their pulse.
		randf_range(1.8, 2.8)
		randf_range(1.8, 2.8)
		_mesh = Growth.plant(self, form(), color, size, true)
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = 1.4 if kind == "heart" else 0.7
	light.omni_range = size * 6.0
	light.position.y = size * 1.4
	add_child(light)
	if art:
		_emitter = art.fit(_mesh, socket)


## Which growth stands here. The seeds that fall from the sky are the big
## pods: a hive's own are 0.8 m.
func form() -> String:
	if kind == "alarm":
		return "alarm"
	if kind == "pod":
		return "seed" if size > 0.9 else "pod"
	return "heart"


func is_alive() -> bool:
	return alive


func _process(delta: float) -> void:
	if not alive:
		return
	_t += delta
	_flash = maxf(_flash - delta, 0.0)
	var beat := pow(maxf(sin(_t * {"heart": 3.2, "alarm": 4.5}.get(kind, 2.0)), 0.0), 6.0)
	if _mat:
		_mesh.scale = Vector3.ONE * (1.0 + beat * 0.06)
		if _emitter:
			_emitter.emission_energy_multiplier = 1.5 + beat * 1.9 + (6.0 if _flash > 0.0 else 0.0)
			return
		_mat.set_shader_parameter("glow_amount", 1.5 + beat * 1.9)
		_mat.set_shader_parameter("flash", 1.0 if _flash > 0.0 else 0.0)
		return
	_mesh.set_instance_shader_parameter("beat", beat)
	_mesh.set_instance_shader_parameter("flash", 1.0 if _flash > 0.0 else 0.0)


func take_damage(amount: float, _kind: String, _from: Vector3, hit_pos = null) -> String:
	if not alive:
		return ""
	damaged.emit(amount, health)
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
	if not art:
		Growth.collapse(_mesh, get_parent())
	destroyed.emit(self)
	queue_free()
	return "kill"
