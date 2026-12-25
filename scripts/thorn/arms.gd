extends Node3D
## The two boss guns: the Brood Launcher and the Hive Lance, sculpted by
## docs/art/arms. Weapons.model() hands one out for the hand, the ground and the
## HUD's icon when the models setting is "Animated".
##
## arms.gdshader does the moving, from two instance uniforms. A gun on the
## ground breathes by itself. The one in the hand gets operate() every tick and
## fired() on a shot, and has a jet at its muzzle (arm()).

const Shot = preload("res://scripts/thorn/shot.gd")
const Discharge = preload("res://scripts/shearjaw/discharge.gd")
const LEAP := preload("res://scripts/thorn/leap.gdshader")
const PATH := "res://assets/arms/%s.res"
## Where shots start, the same as Weapons._alien()'s.
const MUZZLE := {"brood_launcher": Vector3(0, 0.01, -0.45), "hive_lance": Vector3(0, 0, -0.84)}
## Seconds the next egg takes to move up. The gun fires every 0.7 s.
const FEED := 0.46
## Seconds the drops at the lips take to fall.
const SPRAY := 0.34

static var _shapes := {}
static var _leap: ArrayMesh
static var _leap_mat: ShaderMaterial
static var _warmed := false

var id := ""
var skin: MeshInstance3D
var jet: Discharge
var sparks: MeshInstance3D
var charge := 0.0
var life := 1.0
var age := 9.0
var clock := 0.0


static func available(gun: String) -> bool:
	if not MUZZLE.has(gun):
		return false
	if not _shapes.has(gun):
		var path: String = PATH % gun
		_shapes[gun] = load(path) if ResourceLoader.exists(path) else null
	return _shapes[gun] != null


static func build(gun: String) -> Node3D:
	var n: Node3D = load("res://scripts/thorn/arms.gd").new()
	n.id = gun
	n.skin = MeshInstance3D.new()
	n.skin.name = "Skin"
	n.skin.mesh = _shapes[gun]
	n.add_child(n.skin)
	n.set_meta("muzzle", MUZZLE[gun])
	# Weapons._alien() makes two enemy skins, and each takes one of these from the
	# global stream. Spend the same, or every later spawn changes.
	randf_range(1.8, 2.8)
	randf_range(1.8, 2.8)
	return n


## Draws both guns once, too small to see, with all that comes out of them.
static func warm_up(parent: Node) -> void:
	if _warmed or DisplayServer.get_name() == "headless":
		return
	_warmed = true
	var view := SubViewport.new()
	view.size = Vector2i(48, 24)
	view.own_world_3d = true
	view.render_target_update_mode = SubViewport.UPDATE_ONCE
	view.msaa_3d = parent.get_viewport().msaa_3d
	parent.add_child(view)
	var camera := Camera3D.new()
	camera.position = Vector3(0, 0, 1.2)
	view.add_child(camera)
	var sun := DirectionalLight3D.new()
	sun.shadow_enabled = true
	view.add_child(sun)
	for gun: String in MUZZLE:
		if not available(gun):
			continue
		var mi := MeshInstance3D.new()
		mi.mesh = _shapes[gun]
		view.add_child(mi)
	var arcs := _arcs()
	view.add_child(arcs)
	arcs.set_instance_shader_parameter("power", 1.0)
	RenderingServer.frame_post_draw.connect(view.queue_free, CONNECT_ONE_SHOT)


## Shows how much is left in it: a gun on the ground is as full as it was dropped.
## It shines brighter there, to be found from across a clearing.
func hold(w: Dictionary) -> void:
	life = 1.9 * _left(w)
	_show(w)


## The one in the hand: `mouth` is the node its shots leave from.
func arm(mouth: Node3D) -> void:
	jet = Discharge.new()
	mouth.add_child(jet)
	if id == "hive_lance":
		sparks = _arcs()
		add_child(sparks)
	else:
		sparks = Shot._add(mouth, "drops20", "splash", 1.0)
		sparks.rotation.x = -PI / 2
		sparks.set_instance_shader_parameter("tint", Shot.linear(Color(0.75, 1.0, 0.25)))
		sparks.set_instance_shader_parameter("form", Vector4(2.6, 6.0, 0.012, 0.37))
	sparks.visible = false


func tint_jet(color: Color) -> void:
	jet.tint(color, 0.44 if id == "hive_lance" else 0.42)


func fired() -> void:
	age = 0.0


## Out of the hand, a shot or a charge is over: it must not go on when the gun is
## drawn again.
func rest() -> void:
	age = 9.0
	charge = 0.0
	sparks.visible = false
	jet.expose(0.0, age)
	skin.set_instance_shader_parameter("state", Vector4(0.0, age, life, clock))
	if id == "brood_launcher":
		var up: Variant = skin.get_instance_shader_parameter("eggs")
		skin.set_instance_shader_parameter("eggs", Vector2(0.0, up.y if up is Vector2 else 0.0))


## One tick of the weapon it stands for.
func operate(w: Dictionary, delta: float) -> void:
	clock += delta
	life = move_toward(life, _left(w), delta * 1.6)
	var ready: bool = w.battery > 0.0005 and w.overheated <= 0.0
	var pull := clampf(w.charge / float(w.charge_time), 0.0, 1.0) if w.has("charge_time") and ready else 0.0
	# it takes the charge as fast as it comes, and lets go of it over a moment
	charge = pull if pull > charge else move_toward(charge, pull, delta * 5.0)
	_show(w)
	jet.expose(pull * pull, age)
	if id == "hive_lance":
		jet.lamp.light_energy *= 0.35   # the beam has a light of its own there
		var leap := maxf(smoothstep(0.35, 1.0, pull), 0.9 * exp(-9.0 * age))
		sparks.visible = leap > 0.03
		if sparks.visible:
			sparks.set_instance_shader_parameter("power", leap)
			sparks.set_instance_shader_parameter("clock", clock)
	else:
		sparks.visible = age < SPRAY
		if sparks.visible:
			sparks.set_instance_shader_parameter("age", Vector2(age, SPRAY))
	age += delta


func _show(w: Dictionary) -> void:
	skin.set_instance_shader_parameter("state", Vector4(charge, age, life, clock if jet else -1.0))
	if id == "brood_launcher":
		var feed := clampf((age - 0.07) / FEED, 0.0, 1.0)
		skin.set_instance_shader_parameter("eggs", Vector2(maxf(smoothstep(0.0, 1.0, feed), 0.001) if feed < 1.0 else 0.0,
			ceilf(maxf(w.battery - 0.0005, 0.0) / float(w.drain))))


static func _left(w: Dictionary) -> float:
	# dead when it is spent, and never so faint before that as to look it
	return 0.0 if w.battery <= 0.0005 else 0.45 + 0.55 * float(w.battery)


## Ribbons between the tines, and from the emitter to each of them.
static func _arcs() -> MeshInstance3D:
	if _leap == null:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var ends := [[Vector3(-0.036, 0.001, -0.80), Vector3(0.037, 0.001, -0.815)], [Vector3(-0.028, 0.001, -0.845), Vector3(0.026, 0.0, -0.85)],
			[Vector3(-0.020, 0.0, -0.875), Vector3(0.019, 0.0, -0.872)], [Vector3(0, 0, -0.838), Vector3(-0.034, 0.0, -0.835)],
			[Vector3(0, 0, -0.838), Vector3(0.032, 0.0, -0.845)]]
		for i in ends.size():
			for k in 14:
				for v: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
					st.set_uv(Vector2((k + v.x) / 14.0, v.y))
					st.set_uv2(Vector2(i, 0))
					st.set_normal(ends[i][1])
					st.add_vertex(ends[i][0])
		_leap = st.commit()
		_leap.custom_aabb = AABB(Vector3(-0.1, -0.1, -1.0), Vector3(0.2, 0.2, 0.3))
		_leap_mat = ShaderMaterial.new()
		_leap_mat.shader = LEAP
		_leap_mat.set_shader_parameter("tint", Shot.linear(Color(0.72, 0.32, 1.0)))
	var mi := MeshInstance3D.new()
	mi.mesh = _leap
	mi.material_override = _leap_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi
