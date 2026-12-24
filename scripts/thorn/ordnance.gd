extends RefCounted
## The guns the Thorn carry, as the player meets them: in the hand and on the
## ground (docs/art/ordnance). The enemies keep the gun of their own rig, which
## has the same outline but no grip a hand could hold.
##
## All of a kind share one mesh and one material. What a gun is doing goes in
## its instance uniforms: energy, heat, recoil, shot.

const PATH := "res://assets/ordnance/%s.res"
const KINDS := ["spitter", "repeater", "spore_launcher", "lance"]
## How far a shot drives the barrel back, in metres of the mesh, and the
## seconds in which it comes home.
const THROW := {"spitter": 0.016, "repeater": 0.013, "spore_launcher": 0.050, "lance": 0.030}
const HOME := {"spitter": 0.13, "repeater": 0.085, "spore_launcher": 0.42, "lance": 0.38}

static var _meshes := {}
static var _warmed := false


## The mesh of `id`, or null for a gun that has none or whose file is missing.
static func mesh(id: String) -> ArrayMesh:
	if not _meshes.has(id):
		_meshes[id] = load(PATH % id) if id in KINDS and ResourceLoader.exists(PATH % id) else null
	return _meshes[id]


## Loads them all while the level is built, and draws each once out of sight,
## so that the first one to fall or be picked up doesn't stall the fight.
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
	camera.position = Vector3(0, 0, 3.0)
	view.add_child(camera)
	var sun := DirectionalLight3D.new()
	sun.shadow_enabled = true
	view.add_child(sun)
	for i in KINDS.size():
		if mesh(KINDS[i]):
			var gun := MeshInstance3D.new()
			gun.mesh = mesh(KINDS[i])
			gun.position = Vector3(-0.4, 0.5 * i - 0.75, 0)
			view.add_child(gun)
	RenderingServer.frame_post_draw.connect(view.queue_free, CONNECT_ONE_SHOT)


static func charge(gun: GeometryInstance3D, energy: float) -> void:
	gun.set_instance_shader_parameter("energy", energy)


## One tick of the gun in the player's hand. age: seconds since its last shot.
static func work(gun: GeometryInstance3D, id: String, energy: float, heat: float, age: float) -> void:
	charge(gun, energy)
	gun.set_instance_shader_parameter("heat", heat)
	gun.set_instance_shader_parameter("shot", age)
	gun.set_instance_shader_parameter("recoil", THROW[id] * kick(age / float(HOME[id])))


## Back at once, home slowly, with a soft stop. t: 0 at the shot, 1 when home.
static func kick(t: float) -> float:
	if t >= 1.0:
		return 0.0
	return smoothstep(0.0, 0.14, t) * (1.0 - smoothstep(0.14, 1.0, t))
