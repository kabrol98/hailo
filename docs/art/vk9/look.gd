## Headless pose recorder: plays the real Viewmodel against a stand-in player
## and writes every part's transform per tick for look.py and contact.py.
##   godot --headless --script docs/art/vk9/look.gd
## Writes build/vk9/look.json: {take: [{tick, t, parts, bones}]} in camera space.
extends SceneTree

const Viewmodel = preload("res://scripts/viewmodel.gd")
const Weapons = preload("res://scripts/weapons.gd")
const Vk9 = preload("res://scripts/firstperson/vk9.gd")
const DT := 1.0 / 60.0


class Stand extends CharacterBody3D:
	const WALK_SPEED := 6.2
	var weapons: Array = [Weapons.new_state("carbine"), Weapons.new_state("sidearm")]
	var current := 0
	var aiming := false
	var sprinting := false
	var reloading := 0.0
	var switching := 0.0
	var combat := {"melee_cd": 0.0}


var p := Stand.new()
var vm: Node3D
var takes := {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	Weapons.thorn_meshes["stand"] = null   # the animated arsenal is on
	root.add_child(p)
	vm = Viewmodel.new()
	p.add_child(vm)
	vm.refresh(p.weapons, 0)
	assert(vm.vk9)
	_settle()
	for dry in [false, true]:
		p.weapons[0].ammo = 0 if dry else 11
		p.reloading = 1.8
		var out := []
		for i in 126:
			_tick()
			if p.reloading <= 0.0:
				p.weapons[0].ammo = 32
			out.append(_sample(i, 1.8 - maxf(p.reloading, 0.0)))
		takes["empty" if dry else "partial"] = out
		_settle()
	p.aiming = true
	_settle()
	takes.aim = [_sample(0, 0.0)]
	takes.aim_burst = _burst(8, 30)
	p.aiming = false
	_settle()
	takes.idle = [_sample(0, 0.0)]
	takes.burst = _burst(8, 40)
	p.sprinting = true
	_settle()
	takes.sprint = [_sample(0, 0.0)]
	p.sprinting = false
	_settle()
	p.combat.melee_cd = 0.8
	var swing := []
	for i in 40:
		p.combat.melee_cd -= DT
		_tick()
		swing.append(_sample(i, i * DT))
	takes.melee = swing
	_settle()
	p.switching = 0.45
	vm.position.y -= 0.35
	var draw := []
	for i in 40:
		_tick()
		draw.append(_sample(i, i * DT))
	takes.draw = draw
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build/vk9"))
	var f := FileAccess.open("res://build/vk9/look.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(takes))
	f.close()
	Weapons.thorn_meshes.clear()
	print("LOOK OK ", takes.keys())
	quit()


func _burst(rounds: int, after: int) -> Array:
	var out := []
	var cd := 0.0
	var left := rounds
	for i in rounds * 6 + after:
		cd -= DT
		if left > 0 and cd <= 0.0:
			cd = 0.095
			left -= 1
			vm.kick = 0.04
			vm.flash()
		_tick()
		out.append(_sample(i, i * DT))
	return out


func _settle() -> void:
	for i in 70:
		_tick()


func _tick() -> void:
	if p.reloading > 0.0:
		p.reloading -= DT
	if p.switching > 0.0:
		p.switching -= DT
	vm.animate(p, DT)


func _flat(x: Transform3D) -> Array:
	return [x.basis.x.x, x.basis.y.x, x.basis.z.x, x.origin.x, x.basis.x.y, x.basis.y.y, x.basis.z.y, x.origin.y,
		x.basis.x.z, x.basis.y.z, x.basis.z.z, x.origin.z]


func _sample(i: int, t: float) -> Dictionary:
	var parts := {}
	var bones := []
	for mi: MeshInstance3D in vm.vk9.find_children("*", "MeshInstance3D", true, false):
		if mi.is_visible_in_tree() and mi.mesh != vm.flash_mesh.mesh:
			parts[mi.name] = _flat(vm.vk9.get_parent().transform * _local(mi))
	var rig: Skeleton3D = vm.vk9.arms
	var skin: Skin = rig.get_node("Gloves").skin
	for b in rig.get_bone_count():
		bones.append(_flat(vm.transform * rig.get_bone_global_pose(b) * skin.get_bind_pose(b)))
	return {"tick": i, "t": t, "parts": parts, "bones": bones, "muzzle": _flat(vm.transform * _local(vm.muzzle(0)))}


## Transform relative to the viewmodel.
func _local(n: Node3D) -> Transform3D:
	var x := Transform3D.IDENTITY
	while n != vm:
		x = n.transform * x
		n = n.get_parent()
	return x
