extends StaticBody3D
## A hive's heart, one of its spawner pods or an alarm spore (kind "alarm":
## a tall frilled bulb its howlers run to): a pulsing growth that takes
## damage like an enemy (hitscan, bolts and blasts) and breaks when emptied.

signal damaged(amount: float, hp: float)
signal destroyed(part: Node)

const Shaders = preload("res://scripts/shaders.gd")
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
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = 1.4 if kind == "heart" else 0.7
	light.omni_range = size * 6.0
	light.position.y = size * 1.4
	add_child(light)
	if art:
		_emitter = art.fit(_mesh, socket)
		return
	# Scalloped carapace in one draw. The thinner ends part at the crown,
	# leaving the coloured, pulsing core visible from above and between ribs.
	var shell := MultiMesh.new()
	shell.transform_format = MultiMesh.TRANSFORM_3D
	var rib := SphereMesh.new()
	rib.radius = size
	rib.height = size * 2.0
	rib.radial_segments = 10
	rib.rings = 6
	shell.mesh = rib
	shell.instance_count = 9 if kind == "heart" else 6
	for i in shell.instance_count:
		var turn := Basis(Vector3.UP, TAU * i / shell.instance_count)
		var curve := turn * Basis(Vector3.RIGHT, -0.17) * Basis(Vector3.BACK, 0.18)
		var scale_v := Vector3(0.21, sm.height / (size * 2.25), 0.29)
		var offset := turn.z * size * 0.79 - Vector3.UP * size * 0.14
		shell.set_instance_transform(i, Transform3D(curve.scaled_local(scale_v), offset))
	var casing := MultiMeshInstance3D.new()
	casing.multimesh = shell
	casing.material_override = Shaders.enemy_skin(Color("301c32"), color, 0.18)
	_mesh.add_child(casing)
	if kind == "alarm":
		# a frill of quills round the bulb's waist
		var dark := StandardMaterial3D.new()
		dark.albedo_color = color.darkened(0.8)
		var cone := CylinderMesh.new()
		cone.top_radius = 0.0
		cone.bottom_radius = size * 0.18
		cone.height = size * 1.3
		cone.radial_segments = 5
		for i in 8:
			var q := MeshInstance3D.new()
			q.mesh = cone
			q.material_override = dark
			var a := TAU * i / 8.0
			q.position = Vector3(cos(a) * size * 0.9, size * 0.9, sin(a) * size * 0.9)
			q.rotation = Vector3(0, -a, 0)
			q.rotate_object_local(Vector3.FORWARD, -1.1)
			add_child(q)


func is_alive() -> bool:
	return alive


func _process(delta: float) -> void:
	if not alive:
		return
	_t += delta
	_flash = maxf(_flash - delta, 0.0)
	var beat := pow(maxf(sin(_t * {"heart": 3.2, "alarm": 4.5}.get(kind, 2.0)), 0.0), 6.0)
	_mesh.scale = Vector3.ONE * (1.0 + beat * 0.06)
	if _emitter:
		_emitter.emission_energy_multiplier = 1.5 + beat * 1.9 + (6.0 if _flash > 0.0 else 0.0)
		return
	_mat.set_shader_parameter("glow_amount", 1.5 + beat * 1.9)
	_mat.set_shader_parameter("flash", 1.0 if _flash > 0.0 else 0.0)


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
	destroyed.emit(self)
	queue_free()
	return "kill"
