extends Node3D
## The first-person weapon in hand: one model per carried weapon (built on
## demand from weapons.gd), the muzzle flash, the Arc Caster's heat cells, and
## the bob / sway / kick / reload animation. Lives under the player's camera;
## player.gd and player_combat.gd drive it.

const Weapons = preload("res://scripts/weapons.gd")
const Discharge = preload("res://scripts/shearjaw/discharge.gd")

const HIP_POS := Vector3(0.21, -0.2, -0.36)
const AIM_POS := Vector3(0.0, -0.105, -0.28)

var weapon_models: Array = []
var muzzles: Array = []
var heat_mat: StandardMaterial3D
var spitter_cell: StandardMaterial3D
var spitter_jet: Discharge
var _shot_age := 1.0
var flash_mesh: MeshInstance3D
var flash_t := 0.0
## Recoil push along z; set by firing and melee, eased back to 0.
var kick := 0.0
## Mouse / stick movement the weapon lags behind.
var sway := Vector2.ZERO
var bob_t := 0.0
var _vm_nodes := {}            # weapon id -> {"node", "muzzle"} viewmodels, built on demand


func _init() -> void:
	position = HIP_POS
	heat_mat = StandardMaterial3D.new()
	heat_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	heat_mat.albedo_color = Color(0.3, 2.0, 3.0)
	_build_muzzle_flash()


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
	var n := Weapons.model(id)
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mz := Node3D.new()
	mz.position = n.get_meta("muzzle")
	n.add_child(mz)
	if id == "arc_caster":
		# heat cells along the barrel: blue when cool, orange near overheat
		for s in [-1.0, 1.0]:
			_vm(n, _bm(Vector3(0.004, 0.012, 0.16)), heat_mat, Vector3(0.024 * s, -0.035, -0.2))
	elif id == "spitter" and Weapons.spitter_mesh:
		var barrel := n.get_child(0) as MeshInstance3D
		spitter_cell = barrel.get_surface_override_material(1)
		spitter_jet = Discharge.new()
		mz.add_child(spitter_jet)
	n.visible = false
	add_child(n)
	if id == "spitter" and spitter_jet:
		spitter_jet.lamp.shadow_enabled = false
	_vm_nodes[id] = {"node": n, "muzzle": mz}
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


## Shows the model in slot `i` and moves the muzzle flash to it.
func show_slot(i: int) -> void:
	for j in weapon_models.size():
		(weapon_models[j] as Node3D).visible = j == i
	_attach_flash(i)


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


func fire_spitter() -> void:
	_shot_age = 0.0


## Use the same cell and pressure jet as the shoulder mount. This material
## belongs to the carried weapon, so charging cannot light up other actors.
func _spitter(w: Dictionary, delta: float) -> void:
	var can_fire: bool = w.battery >= w.drain and w.overheated <= 0.0
	var pressure := smoothstep(0.12, w.charge_time, w.charge) if can_fire else 0.0
	spitter_cell.emission_energy_multiplier = 1.6 + pressure * 7.5 if can_fire else 0.12
	spitter_jet.expose(pressure, _shot_age)
	_shot_age += delta


## Moves the weapon toward where the player's state puts it: hip or sights,
## walk bob, sprint tilt, reload dip, weapon switch, melee swing, kick, sway.
func animate(p: CharacterBody3D, delta: float) -> void:
	if spitter_cell and p.weapons[p.current].id == "spitter":
		_spitter(p.weapons[p.current], delta)
	else:
		_shot_age = 1.0
	var target := AIM_POS if p.aiming else HIP_POS
	var rot := Vector3.ZERO
	var hv := Vector2(p.velocity.x, p.velocity.z).length()
	if p.is_on_floor() and hv > 0.5:
		bob_t += delta * hv * 1.5
	var bob_amt := 0.25 if p.aiming else 1.0
	target += Vector3(sin(bob_t) * 0.012, -absf(cos(bob_t)) * 0.014, 0) * bob_amt * clampf(hv / p.WALK_SPEED, 0.0, 1.5)
	if p.sprinting:
		target += Vector3(-0.04, -0.06, 0.02)
		rot += Vector3(-0.15, 0.55, 0.25)
	if p.reloading > 0.0:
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
