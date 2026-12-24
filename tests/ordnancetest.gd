extends Node
## The Thorn's guns in the player's hand (scripts/thorn/ordnance.gd): the grip and
## the saddle a glove closes on, a muzzle at the mouth of an open bore, a clear
## line of sight, what one costs, how it answers the weapon's state, and that it
## takes from the game's random stream what the old model took.
##   godot --headless --fixed-fps 60 -- --test=ordnancetest [--models=procedural]
## Prints PASS / FAIL per check, then "ORDNANCETEST DONE: N failure(s)".

const Weapons = preload("res://scripts/weapons.gd")
const Ordnance = preload("res://scripts/thorn/ordnance.gd")
const Viewmodel = preload("res://scripts/viewmodel.gd")
const Ejection = preload("res://scripts/shearjaw/ejection.gd")
const WeaponPickup = preload("res://scripts/weapon_pickup.gd")

## Where shots and flashes have always started, in the hand's frame.
const MUZZLE := {"spitter": Vector3(0, -0.012, -0.53), "repeater": Vector3(0, -0.012, -0.59285),
	"spore_launcher": Vector3(0, -0.048, -0.51458), "lance": Vector3(0, -0.012, -0.89362)}
## The grip's axis, and its half width and half depth.
const TOP := Vector3(0, -0.045, 0)
const HEEL := Vector3(0, -0.135, 0.028)
const GRIP := Vector2(0.017, 0.024)
const PALM := Vector3(0, -0.058, -0.25)
const MAX_TRIANGLES := 30000

var main: Node
var fails := 0


func _ready() -> void:
	_run.call_deferred()


func _check(label: String, ok: bool, detail := "") -> void:
	print("%s  %s%s" % ["PASS" if ok else "FAIL", label, ("  (" + detail + ")") if detail != "" else ""])
	if not ok:
		fails += 1


func _run() -> void:
	for i in 3:
		await get_tree().physics_frame
	for id: String in Ordnance.KINDS:
		_draws(id)
		if Weapons.released(id) == null:
			var plain := Weapons.model(id)
			_check(id + " is built from primitives", plain.get_child_count() > 3 and plain.has_meta("glow_mat"))
			plain.free()
			continue
		_cost(id)
		_hold(id)
		await _drop(id)
	if Weapons.released("spitter"):
		_state()
	print("ORDNANCETEST DONE: %d failure(s)" % fails)
	main.test_finished(fails)


## Same draws with the sculpted gun, with the mesh of the rig and with none.
func _draws(id: String) -> void:
	var after := []
	var kept := Ordnance.mesh(id)
	for missing in [false, true]:
		if missing:
			Ordnance._meshes[id] = null
		seed(77)
		var gun := Weapons.model(id)
		after.append(randi())
		main.world.add_child(gun)   # the old mesh lets go of its material on its way out of the tree
		gun.free()
	Ordnance._meshes[id] = kept
	seed(77)
	for i in 2:
		randf_range(0.0, 1.0)
	after.append(randi())
	_check(id + " takes two numbers from the random stream", after[0] == after[1] and after[1] == after[2], str(after))
	_check(id + " has its file", kept != null)


func _cost(id: String) -> void:
	var a := Weapons.model(id)
	var b := Weapons.model(id)
	var parts := a.find_children("*", "MeshInstance3D", true, false)
	var mesh: ArrayMesh = parts[0].mesh
	var tris := mesh.surface_get_array_index_len(0) / 3.0
	_check(id + " is one draw", parts.size() == 1 and mesh.get_surface_count() == 1 and tris <= MAX_TRIANGLES, "%d triangles" % tris)
	var mat := mesh.surface_get_material(0) as ShaderMaterial
	_check(id + " shares its mesh and material", mesh == b.get_child(0).mesh and mat != null
		and parts[0].get_surface_override_material(0) == null and parts[0].material_override == null)
	var tint: Color = mat.get_shader_parameter("tint")
	_check(id + " keeps its colour under the tone mapper", maxf(tint.r, maxf(tint.g, tint.b)) <= 1.0 and tint.s > 0.6, str(tint))
	for map in ["form", "skin", "matter"]:
		var t: Texture2D = mat.get_shader_parameter(map)
		if t.get_width() > 2048 or not t.get_image().is_compressed() or not t.get_image().has_mipmaps():
			_check(id + " packs its maps", false, map)
	a.free()
	b.free()


func _points(id: String) -> PackedVector3Array:
	var gun := Weapons.model(id)
	var part: MeshInstance3D = gun.get_child(0)
	var out := part.transform * part.mesh.get_faces()
	gun.free()
	return out


## Everything here is in the hand's frame: -Z along the bore, metres.
func _hold(id: String) -> void:
	var gun := Weapons.model(id)
	var muzzle: Vector3 = gun.get_meta("muzzle")
	gun.free()
	_check(id + " fires from where it always did", muzzle.distance_to(MUZZLE[id]) < 0.0005, str(muzzle))
	var faces := _points(id)
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)
	var body := StaticBody3D.new()
	var form := CollisionShape3D.new()
	form.shape = shape
	body.add_child(form)
	body.collision_layer = 1 << 20
	body.position = Vector3(0, 300, 0)
	main.world.add_child(body)
	var space := body.get_world_3d().direct_space_state
	var hit := func(from: Vector3, to: Vector3) -> Vector3:
		var q := PhysicsRayQueryParameters3D.create(from + body.position, to + body.position, 1 << 20)
		var got := space.intersect_ray(q)
		return got.position - body.position if not got.is_empty() else to
	# the bore: open for 4 cm at the least, with its lip at the muzzle
	var depth := (hit.call(muzzle + Vector3.FORWARD * 0.05, muzzle + Vector3.BACK * 0.3) as Vector3).z - muzzle.z
	var lip := 0.0
	for i in faces.size():
		if Vector2(faces[i].x - muzzle.x, faces[i].y - muzzle.y).length() < 0.085:
			lip = minf(lip, faces[i].z)
	_check(id + " has an open bore at the muzzle", depth > 0.012 and absf(lip - muzzle.z) < 0.012, "%.0f mm deep, lip %.1f mm ahead" % [depth * 1000, (muzzle.z - lip) * 1000])
	# the grip: an oval post, half a millimetre in or two out for its binding
	var axis := (HEEL - TOP).normalized()
	var fore := Vector3.RIGHT.cross(axis).normalized()
	var low := 1.0
	var high := -1.0
	var clear := 1.0
	for along in [0.022, 0.035, 0.050, 0.065, 0.080]:
		for k in 24:
			var ang := TAU * k / 24.0
			var out := Vector3.RIGHT * cos(ang) + fore * sin(ang)
			var c: Vector3 = TOP + axis * along
			var r := 1.0 / Vector2(cos(ang) / GRIP.x, sin(ang) / GRIP.y).length()
			var far: Vector3 = hit.call(c, c + out * 0.03)
			low = minf(low, c.distance_to(far) - r)
			high = maxf(high, c.distance_to(far) - r)
			if along > 0.030:
				var next: Vector3 = hit.call(c + out * 0.0275, c + out * 0.045)
				clear = minf(clear, c.distance_to(next))
	_check(id + " has the grip", low > -0.0026 and high < 0.0022, "%.1f to %.1f mm off" % [low * 1000, high * 1000])
	_check(id + " leaves room round it", clear > 0.0445, "%.1f mm" % [clear * 1000])
	# the saddle, and room for a hand under it
	if id != "spitter":
		var under := 0.0
		for z in [-0.036, -0.018, 0.0, 0.018, 0.036]:
			for x in [-0.010, 0.0, 0.010]:
				var p := PALM + Vector3(x, 0, z)
				var y: float = (hit.call(p + Vector3.DOWN * 0.09, p + Vector3.UP * 0.05) as Vector3).y
				under = maxf(under, absf(y - PALM.y))
		_check(id + " has the saddle", under < 0.004, "%.1f mm off at most" % [under * 1000])
	# nothing in the way of the eye along the sights
	var top := -90.0
	for p in faces:
		var q := p + Viewmodel.AIM_POS
		if q.z < -0.05:
			top = maxf(top, rad_to_deg(atan2(q.y, Vector2(q.x, q.z).length())))
	_check(id + " stays under the crosshair", top < -1.0, "%.1f degrees" % top)
	body.free()


## Let go at every roll, it comes to lie on a flank, on points well apart, at the
## size the player holds it, with the two knocks and draws it always made.
func _drop(id: String) -> void:
	var held := Weapons.model(id)
	var size: float = held.get_child(0).scale.x
	held.free()
	var floor := StaticBody3D.new()
	var slab := CollisionShape3D.new()
	slab.shape = BoxShape3D.new()
	slab.shape.size = Vector3(40, 1, 40)
	floor.add_child(slab)
	floor.position = Vector3(0, 299.5, 0)
	main.world.add_child(floor)
	var guns := []
	var knocks := [0]
	for i in 8:
		var gun := Ejection.new()
		gun.mesh = Weapons.released(id)
		gun.impact.connect(func(_at: Vector3, _strength: float) -> void: knocks[0] += 1)
		var pickup := WeaponPickup.new()
		pickup.state = Weapons.new_state(id)
		pickup.initial_model = gun
		main.world.add_child(pickup)
		pickup.drop_velocity = Vector3(0, 2.5, 0)
		var tip := Transform3D(Basis(Vector3.UP, 0.4) * Basis(Vector3.RIGHT, 0.5) * Basis(Vector3.BACK, TAU * i / 8.0), Vector3(3.0 * i - 11.0, 301.5, 0))
		gun.release(pickup, tip, Vector3.RIGHT)
		guns.append(gun)
	var small: float = guns[0].global_basis.get_scale().x
	var was := get_tree().paused   # by the menu
	get_tree().paused = false
	for i in 200:
		await get_tree().physics_frame
	get_tree().paused = was
	var fine: bool = is_equal_approx(small, 1.0) and knocks[0] == 16
	var worst := 1.0
	var steep := 0.0
	for gun: Ejection in guns:
		var under := PackedVector2Array()
		var low := 1.0
		for p: Vector3 in gun.mesh.get_meta("support_points"):
			var at := gun.to_global(p)
			low = minf(low, at.y - 300.0)
			if at.y < 300.0 + 0.008:
				under.append(Vector2(at.x, at.z))
		var apart := 0.0
		for a in under:
			for b in under:
				apart = maxf(apart, a.distance_to(b))
		worst = minf(worst, apart)
		steep = maxf(steep, absf(gun.global_basis.y.normalized().y))
		fine = fine and gun.settled and absf(low - 0.0015) < 0.001 and is_equal_approx(gun.global_basis.get_scale().x, size)
		gun.pickup.free()
	floor.free()
	_check(id + " comes to lie on its flank", fine and worst > 0.12 and steep < 0.5,
		"%d knocks, stands on %.0f mm, grip %.2f from level, size %.2f" % [knocks[0], worst * 1000, steep, size])


## The viewmodel hands it the state of the weapon.
func _state() -> void:
	var p: CharacterBody3D = main.player
	p.weapons[p.current] = Weapons.new_state("repeater")
	p.viewmodel.refresh(p.weapons, p.current)
	var w: Dictionary = p.weapons[p.current]
	var gun: MeshInstance3D = p.viewmodel._emitters.repeater.gun
	var read := func() -> Array:
		p.viewmodel._thorn(w, 1.0 / 60.0)
		return ["energy", "heat", "recoil"].map(func(k: String) -> float: return gun.get_instance_shader_parameter(k))
	var rest: Array = read.call()
	w.heat = 0.8
	var hot: Array = read.call()
	p.viewmodel.fire_thorn("repeater")
	read.call()
	var fired: Array = read.call()
	w.battery = 0.0
	var dead: Array = read.call()
	_check("the cell follows heat and battery", is_equal_approx(rest[0], 1.6) and hot[0] > 5.0 and is_equal_approx(dead[0], 0.12) and is_equal_approx(hot[1], 0.8), str([rest, hot, dead]))
	var jet: Node3D = p.viewmodel._emitters.repeater.jet
	_check("nothing but the gun itself glows in its bore", jet.iris == null and jet.lamp.light_specular < 0.5)
	_check("a shot drives the barrel back", rest[2] == 0.0 and fired[2] > 0.004 and Ordnance.kick(1.0) == 0.0 and Ordnance.kick(0.0) == 0.0, "%.4f m" % fired[2])
