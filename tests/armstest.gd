extends Node
## The two sculpted boss guns (scripts/thorn/arms.gd, made by docs/art/arms):
## where hands and shots meet them, what they cost, that they show the weapon's
## state, and that the plain models take over. With --models=procedural only the
## plain ones may appear.
const Weapons = preload("res://scripts/weapons.gd")
const Arms = preload("res://scripts/thorn/arms.gd")
const Viewmodel = preload("res://scripts/viewmodel.gd")
const Pickup = preload("res://scripts/weapon_pickup.gd")
const MUZZLE := {"brood_launcher": Vector3(0, 0.01, -0.45), "hive_lance": Vector3(0, 0, -0.84)}
const MAX_TRIANGLES := 30000
const MAX_DRAWS := 4
## The middle of the grip, top to bottom, and where the other hand holds.
const GRIP := [Vector3(0, -0.045, 0), Vector3(0, -0.135, 0.028)]
const SADDLE := Vector3(0, -0.058, -0.25)

var main: Node
var failures := 0


func _check(label: String, ok: bool, detail := "") -> void:
	if not ok:
		failures += 1
	print("PASS " if ok else "FAIL ", label, "" if detail == "" else " (%s)" % detail)


func _ready() -> void:
	await get_tree().physics_frame
	for id: String in MUZZLE:
		_draws(id)
		if Weapons.animated():
			_shape(id)
			_works(id)
			_put_away(id)
			_fallback(id)
		else:
			_plain(id, "Procedural")
	print("ARMSTEST DONE: %d failure(s)" % failures)
	main.test_finished(failures)


func _draws(id: String) -> void:
	seed(77)
	for i in 2:
		randf_range(1.8, 2.8)
	var want := randi()
	seed(77)
	Weapons.model(id).free()
	_check(id + " takes two from the random stream", randi() == want)


func _plain(id: String, why: String) -> void:
	var m := Weapons.model(id)
	_check("%s: %s is the plain one" % [why, id], not m is Arms and m.find_children("*", "MeshInstance3D", true, false).size() > 1)
	_check("%s: its shots start where they did" % why, m.get_meta("muzzle") == MUZZLE[id])
	m.free()


func _fallback(id: String) -> void:
	var kept: Mesh = Arms._shapes[id]
	Arms._shapes[id] = null
	_plain(id, "no file")
	Arms._shapes[id] = kept


func _shape(id: String) -> void:
	var m := Weapons.model(id)
	var two := Weapons.model(id)
	_check(id + " is the sculpted one", m is Arms)
	_check(id + "'s shots start where they did", m.get_meta("muzzle") == MUZZLE[id])
	_check("two of them share their mesh", m.skin.mesh == two.skin.mesh)
	two.free()
	var mesh: ArrayMesh = m.skin.mesh
	var a := mesh.surface_get_arrays(0)
	var points: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var count := (a[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	_check(id + " is one surface within its budget", mesh.get_surface_count() == 1 and count <= MAX_TRIANGLES, "%d triangles" % count)
	var lods: Dictionary = RenderingServer.mesh_get_surface(mesh.get_rid(), 0).get("lods", [{}])[0]
	_check(id + " has coarser levels", not lods.is_empty())
	var mat: ShaderMaterial = mesh.surface_get_material(0)
	for k in ["deep", "hot"]:
		var c: Vector3 = mat.get_shader_parameter(k)
		_check("%s's %s light keeps its colour" % [id, k], maxf(c.x, maxf(c.y, c.z)) <= 1.5 and minf(c.x, minf(c.y, c.z)) <= 0.4, str(c))
	# the grip: an oval post, and air behind it and to its sides
	var axis: Vector3 = (GRIP[1] - GRIP[0]).normalized()
	var fore := axis.cross(Vector3.RIGHT).normalized()
	var wide := 0.0
	var long := 0.0
	var near := 0
	for p in points:
		var along: float = (p - GRIP[0]).dot(axis)
		if along < 0.025 or along > 0.080:
			continue
		var x := absf(p.x)
		var z: float = (p - GRIP[0]).dot(fore)
		if Vector2(x, z).length() < 0.030:
			wide = maxf(wide, x)
			long = maxf(long, absf(z))
		elif Vector2(x, z).length() < 0.045 and p.y < -0.075:
			near += 1
	_check(id + "'s grip fits the hand", absf(wide - 0.017) < 0.004 and absf(long - 0.024) < 0.005, "%.1f x %.1f mm" % [wide * 1000, long * 1000])
	_check("with room for the fingers", near == 0, "%d points" % near)
	var solid := mesh.generate_triangle_mesh()
	var under := []
	for z in [-0.028, 0.0, 0.028]:
		var hit := solid.intersect_ray(Vector3(0, -0.3, SADDLE.z + z), Vector3.UP)
		under.append((hit.position.y if hit else 0.0) - SADDLE.y)
	_check(id + "'s saddle is where the palm goes, with air below", under.all(func(d: float) -> bool: return absf(d) < 0.006), str(under))
	# aiming, the eye is here. Nothing may come near the middle of the picture.
	var eye := -Viewmodel.AIM_POS
	var top := -1.0
	for p in points:
		if p.z < eye.z - 0.05:
			top = maxf(top, (p.y - eye.y) / (eye.z - p.z))
	_check(id + " leaves the sight line free", top < -0.03, "%.1f degrees below" % -rad_to_deg(atan(top)))
	m.free()


func _works(id: String) -> void:
	var m := Weapons.model(id)
	var mouth := Node3D.new()
	mouth.position = MUZZLE[id]
	m.add_child(mouth)
	main.world.add_child(m)
	m.arm(mouth)
	m.tint_jet(Weapons.DEFS[id].flash)
	var w := Weapons.new_state(id)
	var state := func(k: String) -> Variant: return m.skin.get_instance_shader_parameter(k)
	m.operate(w, 0.016)
	var parts := get_tree().get_node_count()
	_check(id + " is at rest", state.call("state").x == 0.0 and state.call("state").z > 0.9)
	if id == "brood_launcher":
		_check("with three eggs up", state.call("eggs") == Vector2(0, minf(3, ceilf(1.0 / w.drain))) or state.call("eggs").y >= 3.0)
	else:
		w.charge = w.charge_time
		m.operate(w, 0.016)
		_check("the charge runs up the lance", state.call("state").x == 1.0 and m.sparks.visible)
		w.charge = 0.0
	m.fired()
	seed(77)
	var want := randi()
	seed(77)
	m.operate(w, 0.016)
	_check("a shot shows at once", state.call("state").y < 0.05 and m.sparks.visible)
	var most := m.find_children("*", "GeometryInstance3D", true, false).filter(func(g: GeometryInstance3D) -> bool: return g.is_visible_in_tree()).size()
	_check("in few draws", most <= MAX_DRAWS, str(most))
	var fed := 0.0
	for i in 90:
		m.operate(w, 0.016)
		if id == "brood_launcher":
			fed = maxf(fed, state.call("eggs").x)
	_check("and is over soon", not m.sparks.visible and state.call("state").x == 0.0)
	if id == "brood_launcher":
		_check("the next egg moves up", fed > 0.9 and state.call("eggs").x == 0.0)
	w.battery = 0.0
	for i in 90:
		m.operate(w, 0.016)
	_check("empty, it goes dark", state.call("state").z == 0.0 and state.call("eggs") == (Vector2.ZERO if id == "brood_launcher" else null))
	_check("without new nodes or random draws", get_tree().get_node_count() == parts and randi() == want)
	m.free()
	var drop := Pickup.new()
	drop.state = Weapons.new_state(id)
	main.world.add_child(drop)
	_check("on the ground it shows what is left", drop._model is Arms and drop._model.skin.get_instance_shader_parameter("state").z > 1.0)
	# the player walks over it with an almost empty one, and takes what it held
	var mine := Weapons.new_state(id)
	mine.battery = float(mine.drain) * 0.9
	Weapons.scavenge(mine, drop.state)
	drop.touched()
	var left: Vector4 = drop._model.skin.get_instance_shader_parameter("state")
	_check("and what is left once its charge is taken", mine.battery == 1.0 and absf(left.z - 1.9 * Arms._left(drop.state)) < 0.001 and left.z < 1.6, "%.2f" % left.z)
	if id == "brood_launcher":
		_check("one egg", drop._model.skin.get_instance_shader_parameter("eggs").y == 1.0)
	drop.free()


## Fires, changes weapon at once and changes back. The shot must be over.
func _put_away(id: String) -> void:
	var p: CharacterBody3D = main.player
	var vm: Node3D = p.viewmodel
	var had: Array = p.weapons
	var slot: int = p.current
	p.weapons = [Weapons.new_state(id), Weapons.new_state("carbine")]
	p.current = 0
	vm.refresh(p.weapons, 0)
	var gun: Arms = vm.weapon_models[0]
	if id == "hive_lance":
		p.weapons[0].charge = p.weapons[0].charge_time
	vm.animate(p, 0.016)
	p.weapons[0].charge = 0.0
	vm.fire_thorn(id)
	vm.animate(p, 0.016)
	_check(id + " fires in the hand", gun.jet.visible and gun.sparks.visible)
	for i in [1, 0]:
		p.current = i
		vm.show_slot(i)
		if i == 1:
			vm.animate(p, 0.016)
	var state: Vector4 = gun.skin.get_instance_shader_parameter("state")
	_check("put away and drawn again, its shot is over", not gun.jet.visible and not gun.sparks.visible and gun.jet.lamp.light_energy == 0.0 and state.x == 0.0 and state.y > 1.0, str(state))
	vm.animate(p, 0.016)
	_check("and stays over", not gun.jet.visible and not gun.sparks.visible and gun.charge == 0.0)
	p.weapons = had
	p.current = slot
	vm.refresh(had, slot)
