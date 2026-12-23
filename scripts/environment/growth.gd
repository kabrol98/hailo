extends RefCounted
## The Thorn's sculpted growths (docs/art/growths): hive pods, hearts, alarm
## spores, fallen seeds, hatcheries, conduits, nest eggs and ammo pods. All of
## a kind share one mesh and one material; colour, beat, hit flash, the
## ground's slope and its soil are instance uniforms.

const PATH := "res://assets/growths/%s.res"
const KINDS := ["pod", "heart", "alarm", "seed", "hatchery", "conduit", "cache", "cell", "nest", "frozen", "tendril", "egg_whole", "egg_slack", "egg_hatched"]
## Height of the ground on each model: the hive's parts stand 0.2 m deep.
const GROUND := {"pod": 0.25, "heart": 0.14, "alarm": 0.36, "seed": 0.19}
## Drawn in towards the middle of their sphere, so that what shows is what a shot hits.
const FIT := {"pod": 0.95, "heart": 0.97, "alarm": 0.95, "seed": 0.98}
## These lie on the slope as a whole. The others stand up straight, and only
## their foot follows the ground.
const LIES := ["cache"]
## Loose soil by level or zone, lying on a growth's foot.
const SOIL := {"desert": Color("b08458"), "arctic": Color("c3ccd6"), "frost": Color("c3ccd6"),
	"city": Color("55504a"), "meridian": Color("a89a84"), "ship": Color("3a2a2c"), "hulk": Color("3a2a2c")}
const EARTH := Color("5b4a3a")
const FALL_TIME := 0.8
## Floats per copy in a scatter: its transform, then its custom data.
const STRIDE := 16

static var _meshes := {}


static func mesh(kind: String) -> ArrayMesh:
	if not _meshes.has(kind):
		_meshes[kind] = load(PATH % kind)
	return _meshes[kind]


## One growth, `size` times its model, as a child of `parent`. It takes the
## slope of the ground and its soil once the caller has put it in its place;
## `turned` ones also face a way of their own, by where they stand.
static func plant(parent: Node3D, kind: String, tint: Color, size := 1.0, turned := false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh(kind)
	var fit: float = FIT.get(kind, 1.0)
	mi.scale = Vector3.ONE * size * fit
	mi.position.y = size * (1.0 - fit)
	mi.extra_cull_margin = 0.4 * size
	mi.set_instance_shader_parameter("tint", tint)
	parent.add_child(mi)
	_later(mi, func(n: GeometryInstance3D) -> void: settle(n, float(GROUND.get(kind, 0.0)), turned, kind in LIES))
	return mi


## Copies of one growth in one draw. The first `left` stand, the rest are used
## up: custom data x = 1. Written as one buffer, which a headless run keeps too.
static func scatter(parent: Node3D, kind: String, tint: Color, at: Array[Transform3D], left := 1 << 20) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh(kind)
	mm.instance_count = at.size()
	var b := PackedFloat32Array()
	for t in at:
		var m := t.basis
		b.append_array([m.x.x, m.y.x, m.z.x, t.origin.x, m.x.y, m.y.y, m.z.y, t.origin.y, m.x.z, m.y.z, m.z.z, t.origin.z,
				0.0 if b.size() < left * STRIDE else 1.0, 0.0, 0.0, 0.0])
	mm.buffer = b
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.set_instance_shader_parameter("tint", tint)
	parent.add_child(mi)
	_later(mi, dust)
	return mi


## Once the caller is done with it, if it is still there by then.
static func _later(mi: GeometryInstance3D, todo: Callable) -> void:
	var id := mi.get_instance_id()
	(func() -> void:
		var n := instance_from_id(id) as GeometryInstance3D
		if n and n.is_inside_tree():
			todo.call(n)).call_deferred()


## Fits a growth to the ground: the slope round it, and how far the ground
## lies above or below `line`, the height of it on the model.
static func settle(mi: GeometryInstance3D, line: float, turned := false, lies := false) -> void:
	if turned:
		mi.rotation.y = TAU * fposmod(mi.global_position.x * 0.377 + mi.global_position.z * 0.619, 1.0)
	dust(mi)
	var arena := _arena(mi)
	if arena == null:
		return
	var to := mi.global_transform
	var size := to.basis.get_scale().x
	if absf(arena.height_at(to.origin.x, to.origin.z) - to.origin.y - line * size) > 0.6:
		return   # on a floor or a deck, not on the ground
	const N := 12
	var slope := Vector2.ZERO
	var lift := 0.0
	for i in N:
		var d := Vector2.from_angle(TAU * i / N)
		var p := to * Vector3(d.x * 1.35, line, d.y * 1.35)
		var h: float = (arena.height_at(p.x, p.z) - p.y) / size
		slope += d * h * 2.0 / (1.35 * N)
		lift += h / N
	if lies:
		mi.basis = Basis(Quaternion(Vector3.UP, (mi.basis * Vector3(-slope.x, 1.0, -slope.y)).normalized())) * mi.basis
		mi.position.y += lift * size
		return
	mi.set_instance_shader_parameter("lean", Vector3(clampf(slope.x, -0.8, 0.8), clampf(slope.y, -0.8, 0.8), clampf(lift, -0.5, 0.5)))


## A growth's end: the body it wore goes to `heir`, collapses there and is
## swallowed by the ground. Nothing can be hit any more, and nothing here draws
## from the game's random stream.
static func collapse(mi: GeometryInstance3D, heir: Node) -> void:
	mi.reparent(heir)
	mi.set_instance_shader_parameter("flash", 0.0)
	var t := mi.create_tween()
	t.tween_method(func(k: float) -> void: mi.set_instance_shader_parameter("fall", k), 0.0, 1.0, FALL_TIME)
	t.tween_callback(mi.queue_free)


static func dust(mi: GeometryInstance3D) -> void:
	var arena := _arena(mi)
	var where: String = arena.get_script().resource_path.get_file().get_basename() if arena else ""
	mi.set_instance_shader_parameter("soil", SOIL.get(where, EARTH))


static func _arena(node: Node) -> Node:
	var world := node.get_tree().get_first_node_in_group("world")
	if world:
		for n in world.get_children():
			if n.has_method("height_at"):
				return n
	return null


## Loads every growth and draws one once, out of sight, so that the first
## seed to fall in a fight doesn't stall it.
static func warm_up(parent: Node, kinds := KINDS) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var view := SubViewport.new()
	view.size = Vector2i(48, 24)
	view.own_world_3d = true
	view.render_target_update_mode = SubViewport.UPDATE_ONCE
	view.msaa_3d = parent.get_viewport().msaa_3d
	var root := Node3D.new()
	view.add_child(root)
	var camera := Camera3D.new()
	camera.position = Vector3(0, 1.0, 30.0)
	root.add_child(camera)
	var sun := DirectionalLight3D.new()
	sun.shadow_enabled = true
	root.add_child(sun)
	var lamp := OmniLight3D.new()
	lamp.position = Vector3(0, 3, 4)
	lamp.omni_range = 30.0
	root.add_child(lamp)
	parent.add_child(view)
	for i in kinds.size():
		var x := (i - kinds.size() * 0.5) * 3.0
		if kinds[i] in ["cell", "tendril", "egg_whole", "egg_slack", "egg_hatched"]:
			var one: Array[Transform3D] = [Transform3D(Basis(), Vector3(x, 0, 0))]
			scatter(root, kinds[i], Color.WHITE, one)
		else:
			plant(root, kinds[i], Color.WHITE).position = Vector3(x, 0, -10.0 if kinds[i] == "nest" else 0.0)
	RenderingServer.frame_post_draw.connect(view.queue_free, CONNECT_ONE_SHOT)
