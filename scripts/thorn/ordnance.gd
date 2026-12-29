extends RefCounted
## The guns of the Thorn: on the creature that carries one, on the ground and in
## the player's hand (docs/art/ordnance). Every creature was modelled with a gun
## of its own, in one skin with its body. mount() folds that one away and hangs
## the real one on the same bones. Without the file here, it keeps its own.
##
## All of a kind share one mesh and one material. What a gun is doing goes in
## its instance uniforms: energy, heat, recoil, shot.

const PATH := "res://assets/ordnance/%s.res"
const KINDS := ["spitter", "repeater", "spore_launcher", "lance", "quillcaster", "maw", "gall_cannon"]
## How far a shot drives the barrel back, in metres of the mesh, and the
## seconds in which it comes home.
const THROW := {"spitter": 0.016, "repeater": 0.013, "spore_launcher": 0.050, "lance": 0.030,
	"quillcaster": 0.010, "maw": 0.034, "gall_cannon": 0.046}
const HOME := {"spitter": 0.13, "repeater": 0.085, "spore_launcher": 0.42, "lance": 0.38,
	"quillcaster": 0.07, "maw": 0.30, "gall_cannon": 0.55}

## The bones that carry nothing but the creature's own gun.
const RIG := [&"Cradle", &"Barrel"]

static var _meshes := {}
static var _folded := {}  # a creature's Skin -> the same with its own gun folded away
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


## The later guns are carried this much bigger than that, to be told apart by
## shape across a clearing.
const LARGER := {"quillcaster": 1.4, "maw": 1.3, "gall_cannon": 1.2}


## Hangs `id` on a creature's rig in place of the gun it was modelled with, or
## returns null and changes nothing. It sits where that gun's bore was and turns
## with its cradle. The recoil is in its own shader, so it isn't on the slide.
## `standard`: the gun it was modelled with. Any other sits where that one's grip
## was, as much bigger than a hand would have it as that one is.
static func mount(creature: Node3D, id: String, standard := "") -> MeshInstance3D:
	if not mesh(id):
		return null
	var muzzle: Node3D = creature.find_child("Muzzle", true, false)
	var rig: Skeleton3D = muzzle.get_parent().get_parent()
	for part: MeshInstance3D in rig.find_children("*", "MeshInstance3D", false, false):
		if part.skin:
			part.skin = _fold(rig, part.skin)
	var cradle := BoneAttachment3D.new()
	cradle.name = "Mount"
	rig.add_child(cradle)
	cradle.bone_name = RIG[0]
	var gun := MeshInstance3D.new()
	gun.name = "Gun"
	gun.mesh = mesh(id)
	gun.set_instance_shader_parameter("carried", 1.0)
	# The mesh's bore is +X and its mouth at "reach". The marker looks down -Z.
	var mouth := rig.get_bone_global_rest(rig.find_bone(RIG[1])) * muzzle.transform
	var grown := 1.0
	var reach: float = gun.mesh.get_meta("reach")
	if standard not in ["", id]:
		grown = float(gun.mesh.get_meta("held")) / float(mesh(standard).get_meta("held")) * float(LARGER.get(id, 1.0))
		reach = mesh(standard).get_meta("reach")
		# shots leave from its own mouth
		muzzle.translate_object_local(Vector3.FORWARD * (float(gun.mesh.get_meta("reach")) * grown - reach))
	gun.transform = rig.get_bone_global_rest(cradle.bone_idx).affine_inverse() * mouth \
		* Transform3D(Basis(Vector3.UP, PI / 2) * grown, Vector3(0, 0, reach))
	gun.set_meta("grown", grown)
	cradle.add_child(gun)
	var lip := Marker3D.new()
	lip.name = "Mouth"
	lip.basis = Basis(Vector3.UP, -PI / 2)
	gun.add_child(lip)
	recoil(gun, 0.0)
	return gun


## Drives the barrel of a mounted gun back, and the flash at its mouth with it.
static func recoil(gun: MeshInstance3D, by: float) -> void:
	gun.get_node("Mouth").position = Vector3(float(gun.mesh.get_meta("reach")) - by, 0, 0)


## The bones stay as they are, since the muzzle and the aim depend on them. Only
## what they draw shrinks to a point.
static func _fold(rig: Skeleton3D, skin: Skin) -> Skin:
	if not _folded.has(skin):
		var flat: Skin = skin.duplicate()
		for i in flat.get_bind_count():
			var bone := flat.get_bind_name(i)
			if bone == &"":
				bone = rig.get_bone_name(flat.get_bind_bone(i))
			if bone in RIG:
				flat.set_bind_pose(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
		_folded[skin] = flat
		_folded[flat] = flat
	return _folded[skin]
