extends Node3D
## The first-person weapon in hand: one model per carried weapon (built on
## demand from weapons.gd), the muzzle flash, the Arc Caster's heat cells, and
## the bob / sway / kick / reload animation. Lives under the player's camera;
## player.gd and player_combat.gd drive it.

const Weapons = preload("res://scripts/weapons.gd")
const Discharge = preload("res://scripts/shearjaw/discharge.gd")
const Ordnance = preload("res://scripts/thorn/ordnance.gd")
const Vk9 = preload("res://scripts/firstperson/vk9.gd")
const Arms = preload("res://scripts/thorn/arms.gd")
const Human = preload("res://scripts/firstperson/human.gd")
const Held = preload("res://scripts/firstperson/held.gd")

const HIP_POS := Vector3(0.21, -0.2, -0.36)
const AIM_POS := Vector3(0.0, -0.105, -0.28)
## Carried low in a scene: across the body, muzzle down, both arms still in the picture.
const LOW := Vector3(-0.045, -0.012, 0.0)
const LOW_TURN := Vector3(-0.05, 0.27, 0.22)
## In a scene, how much higher and further off a gun held like a pistol is, for
## the hand on it to be in the picture.
const PISTOL_UP := Vector3(-0.03, 0.08, -0.08)

var weapon_models: Array = []
var muzzles: Array = []
var heat_mat: StandardMaterial3D
## Weapon id -> {"gun", "cell", "jet"} of the Thorn's guns. cell: the glowing
## material of a gun that is still the mesh its Thorn carried, else null.
var _emitters := {}
var _arms: Arms                # the boss gun in the hand, or null
var _fired := ""
var _shot_age := 1.0
var flash_mesh: MeshInstance3D
var flash_t := 0.0
## Where the gun goes to put its own sights in front of the eye.
var _sights := AIM_POS
## Recoil push along z; set by firing and melee, eased back to 0.
var kick := 0.0
## Mouse / stick movement the weapon lags behind.
var sway := Vector2.ZERO
var bob_t := 0.0
var _vm_nodes := {}            # weapon id -> {"node", "muzzle"} viewmodels, built on demand
## The VK-9 with its gloves (firstperson/vk9.gd), or null when the carbine is
## the kit or procedural gun.
var vk9: Vk9
## The gloves on whichever Thorn gun is in hand (firstperson/held.gd), or null
## until the first one, and with procedural models.
var hands: Held
var human: Human


func _init() -> void:
	position = HIP_POS
	heat_mat = StandardMaterial3D.new()
	heat_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	heat_mat.albedo_color = Color(0.3, 2.0, 3.0)
	_build_muzzle_flash()


func _ready() -> void:
	# after main.gd has applied the settings: the antialiasing picks the shaders
	Vk9.warm_up.call_deferred(self)
	if Weapons.animated():
		Arms.warm_up.call_deferred(self)


func _vm(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _bm(s: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = s
	return b


func _viewmodel_for(id: String) -> Dictionary:
	if _vm_nodes.has(id):
		return _vm_nodes[id]
	var held := id == "carbine" and Vk9.wanted() and Vk9.available()
	var n: Node3D = Vk9.build() if held else Weapons.model(id)
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mz := Node3D.new()
	mz.position = n.get_meta("muzzle")
	if held:
		vk9 = n
		vk9.gun.add_child(mz)
	else:
		n.add_child(mz)
	if n.has_node("Action") and Vk9.available() and not human:
		human = Human.new()
		add_child(human)
	if id == "arc_caster":
		# the coil: blue when cool, orange near overheat
		if n.has_node("Glow"):
			(n.get_node("Glow") as MeshInstance3D).material_override = heat_mat
		else:
			for s in [-1.0, 1.0]:
				_vm(n, _bm(Vector3(0.004, 0.012, 0.16)), heat_mat, Vector3(0.024 * s, -0.035, -0.2))
	elif Weapons.released(id):
		var barrel := n.get_child(0) as MeshInstance3D
		var cell: StandardMaterial3D = null
		if barrel.mesh != Ordnance.mesh(id):
			cell = barrel.get_surface_override_material(1)
		var jet := Discharge.new()
		mz.add_child(jet)
		_emitters[id] = {"gun": barrel, "cell": cell, "jet": jet}
	elif n is Arms:
		n.arm(mz)
	n.visible = false
	add_child(n)
	if n is Arms:
		n.jet.lamp.shadow_enabled = false
		n.tint_jet(Weapons.DEFS[id].flash)
	if _emitters.has(id):
		var jet: Discharge = _emitters[id].jet
		jet.lamp.shadow_enabled = false
		if not _emitters[id].cell:
			jet.bare(Weapons.DEFS[id].flash)
		if id != "spitter":
			jet.tint(Weapons.DEFS[id].flash, 0.72)
	var bore := mz
	if Held.wanted(id) or (human and n.has_node("Action")):
		# Held moves the gun. The jet goes with it, but shots keep leaving from
		# where the gun rests, or its recoil would shift their aim.
		if hands == null and Held.wanted(id):
			hands = Held.new()
			add_child(hands)
		bore = Node3D.new()
		bore.position = mz.position
		add_child(bore)
	_vm_nodes[id] = {"node": n, "muzzle": bore}
	return _vm_nodes[id]


## Rebuilds the slot -> viewmodel lists after picking up or dropping a weapon,
## and shows slot `current` (already clamped to the carried weapons).
func refresh(weapons: Array, current: int) -> void:
	weapon_models.clear()
	muzzles.clear()
	for vm in _vm_nodes.values():
		(vm.node as Node3D).visible = false
	for st in weapons:
		var vm := _viewmodel_for(st.id)
		weapon_models.append(vm.node)
		muzzles.append(vm.muzzle)
	(weapon_models[current] as Node3D).visible = true
	_attach_flash(current)
	_hold(current)


## Shows the model in slot `i` and moves the muzzle flash to it.
func show_slot(i: int) -> void:
	for j in weapon_models.size():
		(weapon_models[j] as Node3D).visible = j == i
	_attach_flash(i)
	_hold(i)


func _hold(slot: int) -> void:
	var eye: Vector3 = (weapon_models[slot] as Node3D).get_meta("sight", Vector3(-AIM_POS.x, -AIM_POS.y, 0.0))
	_sights = Vector3(-eye.x, -eye.y, AIM_POS.z - eye.z)
	if human:
		var model: Node3D = weapon_models[slot]
		human.hold(model if model.has_node("Action") else null)
	if hands:
		var n: Node3D = weapon_models[slot]
		hands.hold(n.name, n if Held.wanted(n.name) else null)


func muzzle(slot: int) -> Node3D:
	return muzzles[slot]


func _attach_flash(slot: int) -> void:
	if flash_mesh == null or muzzles.is_empty():
		return
	var mz: Node3D = muzzles[slot]
	if flash_mesh.get_parent() != mz:
		if flash_mesh.get_parent():
			flash_mesh.get_parent().remove_child(flash_mesh)
		mz.add_child(flash_mesh)


func _build_muzzle_flash() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 3:
		var a := PI * k / 3.0
		var r := Vector3(cos(a), sin(a), 0) * 0.07
		for v in [Vector3.ZERO, r, Vector3(0, 0, -0.22), Vector3.ZERO, -r, Vector3(0, 0, -0.22)]:
			st.add_vertex(v)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = Color(4.0, 2.6, 1.2)
	flash_mesh = MeshInstance3D.new()
	flash_mesh.mesh = st.commit()
	flash_mesh.material_override = m
	flash_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flash_mesh.visible = false


## A hitscan muzzle flash, at a random roll.
func flash() -> void:
	if vk9 and vk9.visible:
		vk9.shot()
	if human and human.visible:
		human.shot()
	flash_t = 0.04
	flash_mesh.visible = true
	flash_mesh.rotation.z = randf() * TAU


func tick_flash(delta: float) -> void:
	if flash_t > 0.0:
		flash_t -= delta
		flash_mesh.visible = flash_t > 0.0


## Arc Caster heat cells: blue when cool, orange near overheat (0..1).
func set_heat(heat: float) -> void:
	heat_mat.albedo_color = Color(0.3, 2.0, 3.0).lerp(Color(3.5, 0.6, 0.1), heat)


func fire_thorn(id: String) -> void:
	_fired = id
	_shot_age = 0.0
	if _vm_nodes[id].node is Arms:
		_vm_nodes[id].node.fired()
	if hands and hands.visible:
		hands.shot()


## Use the same cell and pressure jet as the shoulder mount. This material
## belongs to the carried weapon, so charging cannot light up other actors.
func _thorn(w: Dictionary, delta: float) -> void:
	var can_fire: bool = w.battery >= w.drain and w.overheated <= 0.0
	var pressure := 0.0
	if w.has("charge_time") and can_fire:
		pressure = smoothstep(0.12, w.charge_time, w.charge)
	elif w.id == "repeater" and can_fire:
		pressure = 0.62 * w.heat
	var cell: StandardMaterial3D = _emitters[w.id].cell
	var jet: Discharge = _emitters[w.id].jet
	var energy := 1.6 + pressure * 7.5 if can_fire else 0.12
	var age := _shot_age if _fired == w.id else 1.0
	if cell:
		cell.emission_energy_multiplier = energy
	else:
		Ordnance.work(_emitters[w.id].gun, w.id, energy, w.heat if w.has("heat") else 0.0, age)
	jet.expose(pressure, age)
	_shot_age += delta


## What the cell of a carried Thorn gun holds: 0.12 when it can't fire, 1.6 at
## rest, 9.1 about to go off.
func cell_energy(id: String) -> float:
	var e: Dictionary = _emitters[id]
	return e.cell.emission_energy_multiplier if e.cell else e.gun.get_instance_shader_parameter("energy")


## Moves the weapon toward where the player's state puts it: hip or sights,
## walk bob, sprint tilt, reload dip, weapon switch, melee swing, kick, sway.
func animate(p: CharacterBody3D, delta: float) -> void:
	var held := weapon_models[p.current] as Arms
	if held != _arms and _arms:
		_arms.rest()
	_arms = held
	if held:
		held.operate(p.weapons[p.current], delta)
	if _emitters.has(p.weapons[p.current].id):
		_thorn(p.weapons[p.current], delta)
	else:
		_shot_age = 1.0
	# The VK-9 and gloved human guns operate their own reloads.
	var operated: bool = vk9 != null and p.weapons[p.current].id == "carbine"
	var target := _sights if p.aiming else HIP_POS
	var rot := Vector3.ZERO
	var hv := Vector2(p.velocity.x, p.velocity.z).length()
	if p.is_on_floor() and hv > 0.5:
		bob_t += delta * hv * 1.5
	var bob_amt := 0.25 if p.aiming else 1.0
	target += Vector3(sin(bob_t) * 0.012, -absf(cos(bob_t)) * 0.014, 0) * bob_amt * clampf(hv / p.WALK_SPEED, 0.0, 1.5)
	if p.sprinting:
		target += Vector3(-0.04, -0.06, 0.02)
		rot += Vector3(-0.15, 0.55, 0.25)
	if p.reloading > 0.0 and not operated and not (human and human.visible):
		var w: Dictionary = p.weapons[p.current]
		var prog: float = 1.0 - p.reloading / float(w.reload)
		var dip := sin(prog * PI)
		target += Vector3(0, -0.08, 0) * dip
		rot += Vector3(-0.5, 0.2, 0.6) * dip
	if p.switching > 0.0:
		target += Vector3(0, -0.35, 0) * (p.switching / 0.45)
	if p.combat.melee_cd > 0.55:
		target += Vector3(-0.12, 0.03, -0.18)
		rot += Vector3(0.0, 0.6, 0.0)
	kick = lerpf(kick, 0.0, 18.0 * delta)
	target.z += kick
	sway = sway.lerp(Vector2.ZERO, 10.0 * delta)
	rot += Vector3(-sway.y, -sway.x, 0) * (0.3 if p.aiming else 1.0)
	position = position.lerp(target, 16.0 * delta)
	rotation = rotation.lerp(rot, 12.0 * delta)
	if operated:
		vk9.animate(p, p.weapons[p.current], delta)
	elif human and human.visible:
		human.animate(p, p.weapons[p.current], delta)
	elif hands and hands.visible:
		hands.animate(p, p.weapons[p.current], sway, bob_t, delta)


## Held still at `at` by whoever plays a scene: both hands on the gun, whatever
## the player was doing with it when the scene began. A scene pauses the game, so
## nothing else puts the arms where they belong, and one that opens a zone comes
## before the player's first tick. `away` then takes gun and arms out of the picture
## as one: arms that reached for a gun down there would show their cut ends.
func carry(p: CharacterBody3D, at: Transform3D, delta: float, away := Transform3D.IDENTITY) -> void:
	var was := [p.reloading, p.switching, p.aiming, p.sprinting, p.in_fire, p.velocity, p.combat.melee_cd, p.combat.grenade_cd]
	p.reloading = 0.0
	p.switching = 0.0
	p.aiming = false
	p.sprinting = false
	p.in_fire = false
	p.velocity = Vector3.ZERO
	p.combat.melee_cd = 0.0
	p.combat.grenade_cd = 0.0
	# a hot gun is held in one hand, and one at full charge shakes
	var w: Dictionary = p.weapons[p.current]
	var heat := {}
	for k: String in ["overheated", "charge"]:
		if w.has(k):
			heat[k] = w[k]
			w[k] = 0.0
	sway = Vector2.ZERO
	kick = 0.0
	tick_flash(delta)
	animate(p, delta)
	# a scene's lens is longer than the player's: further off, the gun and the
	# arms take up as much of the picture as they do in play
	var lens := get_parent() as Camera3D
	if lens != null:
		at.origin.z *= lerpf(1.0, tan(deg_to_rad(37.5)) / tan(deg_to_rad(clampf(lens.fov, 40.0, 75.0) * 0.5)), 0.45)
	if w.id in ["sidearm", "spitter"]:   # held by the grip alone, which is low on them
		at.origin += PISTOL_UP
	transform = at
	# the arms again, from where the gun now is
	if vk9 != null and w.id == "carbine":
		vk9.animate(p, w, 0.0)
	elif human and human.visible:
		human.animate(p, w, 0.0)
	elif hands and hands.visible:
		hands.animate(p, w, sway, bob_t, 0.0)
	transform = Transform3D(at.basis * away.basis, at.origin + away.origin)
	p.reloading = was[0]
	p.switching = was[1]
	p.aiming = was[2]
	p.sprinting = was[3]
	p.in_fire = was[4]
	p.velocity = was[5]
	p.combat.melee_cd = was[6]
	p.combat.grenade_cd = was[7]
	w.merge(heat, true)


## How far the hands are from where the gun in them is held, for the tests.
func slack() -> float:
	var arms: Skeleton3D
	var holds := {}
	if vk9 != null and vk9.is_visible_in_tree():
		arms = vk9.arms
		holds = {"hand_l": vk9.gun.transform * vk9.poses.fore.hold, "hand_r": vk9.gun.transform * vk9.poses.grip.hold}
	elif human and human.is_visible_in_tree():
		arms = human.rig.arms
		var at: Transform3D = human.gun.transform
		holds = {"hand_l": at * (human._pistol if human.gun.name == "sidearm" else human.rig.poses.fore.hold),
			"hand_r": at * human.rig.poses.grip.hold}
	elif hands and hands.is_visible_in_tree():
		arms = hands.arms
		holds = {"hand_r": hands.gun.transform * hands.Grasps.grip_hold}
		if not hands._feel.one:
			holds["hand_l"] = hands.gun.transform * hands.keel
	var far := 0.0
	for h: String in holds:
		far = maxf(far, arms.get_bone_pose_position(arms.find_bone(h)).distance_to((holds[h] as Transform3D).origin))
	return far
