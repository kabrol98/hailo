extends Node
## The Thorn's growths (scripts/environment/growth.gd): what a player sees of
## one is what a shot hits, they stand in the ground they are planted on, share
## meshes and materials, keep the colour they are given, and leave the game's
## random stream where it was. On --level=arctic and --zone=jungle it only
## builds that level's own growths, for the stream.
const Growth = preload("res://scripts/environment/growth.gd")
const Part = preload("res://scripts/campaign/hive_part.gd")
const Cache = preload("res://scripts/ammo_cache.gd")
const Sabotage = preload("res://scripts/campaign/sabotage.gd")
## What the seed in the ice takes from its level's own random stream.
const ICE_DRAWS := 102
const SEEN := 1 << 19          # the visible mesh, as a collider of its own
const CHEST := 1.5             # metres
## What may be off, in metres, a little over what each was measured at: solid
## air a shot may meet beside a growth up to chest height, the same over that,
## how far it may stand out of its collider, and which part of what shows above
## its roots a shot may miss (thorn tips, sprouts, the lip of the horn).
const LIMITS := {
	"pod": [0.08, 0.05, 0.08, 0.10], "heart": [0.16, 0.28, 0.12, 0.05], "alarm": [0.28, 0.05, 0.05, 0.06], "seed": [0.15, 0.13, 0.13, 0.15],
	"hatchery": [0.13, 0.40, 0.03, 0.03], "conduit": [0.15, 0.15, 0.03, 0.07], "frozen": [0.08, 0.08, 0.73, 0.10],
}

var main: Node
var failures := 0


func _check(label: String, ok: bool) -> void:
	if not ok:
		failures += 1
	print("PASS " if ok else "FAIL ", label)


func _ready() -> void:
	await get_tree().physics_frame
	if main.arena.has_method("_apex_arena"):
		_draws("the nest", 1, func() -> void: main.arena._apex_arena())
	elif main.arena.has_method("_seed"):
		_level_draws()
	else:
		await _growths()
	print("GROWTHTEST DONE: %d failure(s)" % failures)
	main.test_finished(failures)


func _growths() -> void:
	for row in [["pod", 0.8, Color(0.5, 1.0, 0.3), "pod"], ["heart", 1.4, Color(0.9, 0.2, 0.6), "heart"], ["alarm", 0.55, Color(0.25, 1.0, 0.85), "alarm"],
			["pod", 1.1, Color(0.6, 1.0, 0.25), "seed"], ["root", 0.9, Color(0.9, 0.2, 0.6), "heart"]]:
		var part := _part(row[0], row[1], row[2])
		var mesh: MeshInstance3D = part._mesh
		_wears(mesh, row[3], row[2], "%s %.2f m" % [row[0], row[1]])
		_check("%s is three nodes" % row[3], part.get_child_count() == 3 and part.find_children("*", "GeometryInstance3D", true, false).size() == 1)
		await _shots(part, mesh, row[3], Vector3.UP * row[1], 0.7 * row[1], 1.8 * row[1])
		part.free()
	for look in ["hatchery", "conduit"]:
		var s := Sabotage.new()
		s.look = look
		main.world.add_child(s)
		var body: Node3D = s._structure(Vector3(0, 60, 0))
		_check("%s has its glow" % look, body.has_node("Glow"))
		_wears(body.get_node("Growth"), look, Sabotage.GLOW, "structure")
		await _shots(body, body.get_node("Growth"), look, Vector3.UP * 1.5, 0.9, 2.7, 4)
		s.free()
	# the seed in the ice: the capsule levels/arctic.gd gives it
	var ice := StaticBody3D.new()
	var husk := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 2.2
	capsule.height = 8.0
	husk.shape = capsule
	ice.add_child(husk)
	main.world.add_child(ice)
	ice.position.y = 60.0
	await _shots(ice, Growth.plant(ice, "frozen", Color.WHITE, 2.2), "frozen", Vector3.UP, 0.0, 2.6, 1, 0.05)
	ice.free()
	_draws("a hive part", 2, func() -> void: _part("pod", 0.8, Color.GREEN).free())
	_draws("an alien cache", 1, func() -> void: _pod().free())
	_draws("a sabotage site", 1, _sabotage)
	_budget()
	_rooted()
	await _slope()
	_cache()
	_beat()
	await _death()


func _wears(mi: MeshInstance3D, kind: String, tint: Color, label: String) -> void:
	_check("%s wears the %s" % [label, kind], mi.mesh == Growth.mesh(kind) and mi.material_override == null and mi.get_surface_override_material(0) == null)
	_check("%s keeps its colour" % label, mi.get_instance_shader_parameter("tint") == tint)


func _part(kind: String, size: float, color: Color) -> Node3D:
	var part := Part.new()
	part.kind = kind
	part.size = size
	part.color = color
	main.world.add_child(part)
	part.global_position = Vector3(0, 60, 0)
	return part


## Level shots from every side, at every height: where the growth is seen the
## collider must be hit, and the other way round.
func _shots(body: Node3D, mesh: MeshInstance3D, label: String, middle: Vector3, low: float, high: float, layer := 1, step := 0.025) -> void:
	var seen := StaticBody3D.new()
	seen.collision_layer = SEEN
	var shape := CollisionShape3D.new()
	var faces := ConcavePolygonShape3D.new()
	faces.backface_collision = true
	faces.set_faces(mesh.mesh.get_faces())
	shape.shape = faces
	seen.add_child(shape)
	body.add_child(seen)
	shape.transform = body.global_transform.affine_inverse() * mesh.global_transform
	await get_tree().physics_frame
	await get_tree().physics_frame
	var space := body.get_world_3d().direct_space_state
	var air: Array[float] = []
	var over: Array[float] = []
	var out: Array[float] = []
	var hits := 0
	for turn in 16:
		var along := Vector3.FORWARD.rotated(Vector3.UP, TAU * turn / 16.0)
		var side := along.cross(Vector3.UP)
		for level in 12:
			var y := lerpf(low, high, level / 11.0)
			var both := [[], []]
			for i in range(-80, 81):
				var from := body.global_position + Vector3.UP * y + side * i * step - along * 6.0
				for k in 2:
					var q := PhysicsRayQueryParameters3D.create(from, from + along * 12.0, [SEEN, layer][k])
					both[k].append(not space.intersect_ray(q).is_empty())
				hits += int(both[0][-1] and both[1][-1])
			(air if y < CHEST else over).append(_beyond(both[1], both[0]) * step)
			out.append(_beyond(both[0], both[1]) * step)
	# and of all that shows above the roots, how much a shot would miss
	var shown := 0
	var missed := 0
	for turn in 8:
		var along := Vector3.FORWARD.rotated(Vector3.UP, TAU * turn / 8.0)
		var side := along.cross(Vector3.UP)
		for j in range(int(middle.y * 0.6 / 0.05), 80):
			for i in range(-60, 61):
				var from := body.global_position + Vector3.UP * j * 0.05 + side * i * 0.05 - along * 6.0
				var q := PhysicsRayQueryParameters3D.create(from, from + along * 12.0, SEEN)
				if not space.intersect_ray(q).is_empty():
					shown += 1
					q.collision_mask = layer
					missed += int(space.intersect_ray(q).is_empty())
	air.sort()
	over.sort()
	out.sort()
	var most := func(a: Array[float], k := 0.9) -> float: return a[int((a.size() - 1) * k)] if a else 0.0
	var limit: Array = LIMITS[label]
	print("GROWTH %s hits=%d  air: %.3f most, %.3f worst  over it: %.3f most, %.3f worst  out: %.3f most, %.3f worst  missed %.1f%% of what shows" % [label, hits,
			most.call(air), most.call(air, 1.0), most.call(over), most.call(over, 1.0), most.call(out), most.call(out, 1.0), 100.0 * missed / shown])
	_check("%s: no solid air beside it" % label, most.call(air) <= limit[0] and most.call(over) <= limit[1])
	_check("%s: a shot at its body lands" % label, most.call(out) <= limit[2] and hits > 500 and missed < limit[3] * shown)
	seen.free()


## How many shots `a` reaches past the outermost `b`, on the worse side.
func _beyond(a: Array, b: Array) -> int:
	if not a.has(true):
		return 0
	var worst: int = maxi(b.find(true) - a.find(true), a.rfind(true) - b.rfind(true)) if b.has(true) else a.count(true)
	return maxi(worst, 0)


## `what` moves the game's random stream as far as `count` randf_range() do.
func _draws(label: String, count: int, what: Callable) -> void:
	seed(77)
	for i in count:
		randf_range(1.8, 2.8)
	var want := randi()
	seed(77)
	what.call()
	_check("%s takes %d from the random stream" % [label, count], randi() == want)


func _sabotage() -> void:
	var s := Sabotage.new()
	s.arena = main.arena
	main.world.add_child(s)
	s._build({"look": "hatchery", "targets": [Vector3.ZERO]})
	s.free()


## The seed in the ice, and what its level's own stream gives up for it.
func _level_draws() -> void:
	var rng: RandomNumberGenerator = main.arena.rng
	_draws("the seed in the ice", 1, func() -> void:
		rng.seed = 77
		main.arena._seed())
	var got := rng.randi()
	rng.seed = 77
	for i in ICE_DRAWS:
		rng.randf_range(0.0, 1.0)
	_check("and %d from its level's" % ICE_DRAWS, rng.randi() == got)


func _budget() -> void:
	for kind: String in Growth.KINDS:
		var mesh := Growth.mesh(kind)
		var near := mesh.surface_get_array_index_len(0) / 3
		_check("%s: one surface, %d triangles" % [kind, near], mesh.get_surface_count() == 1 and near <= 6000)
		var mat: ShaderMaterial = mesh.surface_get_material(0)
		_check("%s: shared shader" % kind, mat.shader.resource_path == "res://scripts/environment/growth.gdshader")


## Every edge where the mesh ends lies under the ground: nothing hangs in the
## air, cut off.
func _rooted() -> void:
	for kind in ["pod", "heart", "alarm", "seed", "hatchery", "conduit", "cache"]:
		var line: float = Growth.GROUND.get(kind, 0.0)
		var faces := Growth.mesh(kind).get_faces()
		var edges := {}
		for i in faces.size():
			var a := faces[i]
			var b := faces[i - i % 3 + (i + 1) % 3]
			var side := 1 if a < b else -1   # a neighbour runs along it the other way
			if a == b:
				continue   # a sliver, closed by the packing of its corners
			var e := [a, b] if a < b else [b, a]
			edges[e] = int(edges.get(e, 0)) + side
		var top := -INF
		for e: Array in edges:
			if edges[e] != 0:
				top = maxf(top, maxf(e[0].y, e[1].y) - line)
		_check("%s ends %.2f under the ground" % [kind, -top], top < -0.1)


## A plane for ground, the way an arena answers.
class Slope extends Node:
	func height_at(x: float, z: float) -> float:
		return 60.0 + 0.3 * x - 0.2 * z


func _slope() -> void:
	var ground := Slope.new()
	main.world.add_child(ground)
	main.world.move_child(ground, 0)
	var at := Vector3(3.0, 0.0, -4.0)
	at.y = ground.height_at(at.x, at.z)
	for turned in [false, true]:
		var stand := Node3D.new()
		main.world.add_child(stand)
		stand.position = at
		var mi := Growth.plant(stand, "hatchery", Color.WHITE, 1.0, turned)
		await get_tree().process_frame
		var lean: Vector3 = mi.get_instance_shader_parameter("lean")
		var uphill := mi.basis * Vector3(lean.x, 0.0, lean.y)
		_check("a%s growth's foot follows the slope" % (" turned" if turned else ""), uphill.is_equal_approx(Vector3(0.3, 0.0, -0.2)) and is_zero_approx(lean.z)
				and is_equal_approx(mi.basis.y.y, 1.0) and is_zero_approx(mi.rotation.y) != turned)
		stand.free()
	var c := _pod()
	c.global_position = at
	await get_tree().process_frame
	_check("a cache lies on it with its charges", c._pod.global_basis.y.is_equal_approx(Vector3(-0.3, 1.0, 0.2).normalized())
			and c._cells.global_basis.is_equal_approx(c._pod.global_basis) and c._pod.global_position.is_equal_approx(at))
	c.free()
	ground.free()


func _pod() -> Node3D:
	var c := Cache.new()
	c.family = "alien"
	main.world.add_child(c)
	c.global_position = Vector3(0, 60, 0)
	return c


## How many of a cache's charges are drawn whole.
func _standing(c: Node) -> int:
	var b: PackedFloat32Array = c._cells.multimesh.buffer
	return range(c._cells.multimesh.instance_count).filter(func(i: int) -> bool: return b[i * Growth.STRIDE + 12] == 0.0).size()


func _cache() -> void:
	var c := _pod()
	c.set_process(false)
	_check("a full pod holds a charge per refill", c._cells.multimesh.instance_count == c.max_refills and _standing(c) == c.max_refills)
	c.refills -= 1
	c._update_lights()
	_check("a refill takes one", _standing(c) == c.max_refills - 1)
	c.refills = 0
	c._update_lights()
	c._process(5.0)
	_check("an empty pod is folded and dark", _standing(c) == 0 and c._pod.get_instance_shader_parameter("beat") == 1.0
			and c._pod.get_instance_shader_parameter("power") == 0.0)
	c.restock()
	c._process(5.0)
	_check("restocked, it opens again", _standing(c) == c.max_refills and c._pod.get_instance_shader_parameter("beat") == 0.0)
	c.free()


func _beat() -> void:
	var part := _part("heart", 1.4, Color.WHITE)
	part.set_process(false)
	part._t = 0.0
	part._process(PI / 2 / 3.2)
	_check("the heart beats", is_equal_approx(part._mesh.get_instance_shader_parameter("beat"), 1.0))
	part._process(PI / 3.2)
	_check("and rests", is_zero_approx(part._mesh.get_instance_shader_parameter("beat")))
	part.take_damage(1.0, "bullet", Vector3.ZERO)
	part._process(0.01)
	_check("a hit flashes", part._mesh.get_instance_shader_parameter("flash") == 1.0)
	part._process(0.2)
	_check("and fades", part._mesh.get_instance_shader_parameter("flash") == 0.0)
	part.free()


## Killed, it can't be hit any more; its body collapses where it stood and goes.
func _death() -> void:
	var part := _part("pod", 0.8, Color.WHITE)
	var body: MeshInstance3D = part._mesh
	get_tree().paused = false
	await get_tree().process_frame
	var at := body.global_transform
	part.take_damage(9999.0, "bullet", Vector3.ZERO)
	await get_tree().process_frame
	await get_tree().process_frame
	_check("a dead pod leaves its body behind", not is_instance_valid(part) and is_instance_valid(body) and body.global_transform.is_equal_approx(at)
			and body.get_child_count() == 0 and body.get_instance_shader_parameter("fall") > 0.0)
	await get_tree().create_timer(Growth.FALL_TIME + 0.1).timeout
	_check("which is gone after %.1f s" % Growth.FALL_TIME, not is_instance_valid(body))
