extends Node
## What the Thorn throw (scripts/thorn/shot.gd): the parts every shot shares,
## what one costs, what it takes from the global random stream, and that the
## things drawn on the ground lie on it and reach as far as they burn.
##   godot --headless --fixed-fps 60 -- --test=shottest --level=jungle
## With --zone=<id> instead it looks at one thing only: that nothing lying on the
## ground of the zone's last fight hides the acid or the frost.
## Prints PASS / FAIL per check, then "SHOTTEST DONE: N failure(s)".

const Projectile = preload("res://scripts/projectile.gd")
const Shot = preload("res://scripts/thorn/shot.gd")
const Weapons = preload("res://scripts/weapons.gd")
const Mother = preload("res://scripts/campaign/bosses/brood_mother.gd")
const Rime = preload("res://scripts/campaign/bosses/rime.gd")

const ARC := Color(0.3, 0.85, 1.0)   # the Arc Caster's (scripts/weapons.gd)
const MAX_DRAWS := 2
const MAX_TRIANGLES := 420
const LOW := 0.4   # what stands higher than this off the ground is a thing on it, not a cover

var main: Node
var fails := 0


func _ready() -> void:
	_run.call_deferred()


func _check(name: String, ok: bool, detail := "") -> void:
	print("%s  %s%s" % ["PASS" if ok else "FAIL", name, ("  (" + detail + ")") if detail != "" else ""])
	if not ok:
		fails += 1


func _run() -> void:
	main.start_game()
	main.waves.process_mode = Node.PROCESS_MODE_DISABLED
	main.player.global_position = Vector3(0, 400, 0)   # out of the way of every shot
	main.player.process_mode = Node.PROCESS_MODE_DISABLED
	for i in 5:
		await get_tree().physics_frame
	if main.campaign != null:
		_uncovered()
	else:
		await _sharing()
		await _named()
		_colours()
		_air()
		await _stream()
		await _launching()
		await _sticking()
		await _ground()
		await _shattering()
		_radii()
		_guns()
	print("SHOTTEST DONE: %d failure(s)" % fails)
	main.test_finished(fails)


func _fire(vel: Vector3, grav := 0.0, at := Vector3(0, 300, 0), color := Color(1.0, 0.2, 0.75)) -> Node3D:
	var p := Projectile.new()
	p.color = color
	p.size = 0.09
	p.vel = vel
	p.grav = grav
	main.world.add_child(p)
	p.global_position = at
	return p


func _parts(n: Node) -> Array[Node]:
	return n.find_children("*", "MeshInstance3D", true, false)


## Draw calls and triangles of everything under `n`.
func _cost(n: Node) -> Vector2i:
	var c := Vector2i.ZERO
	for mi: MeshInstance3D in _parts(n):
		c += _one(mi)
	return c


func _one(mi: MeshInstance3D) -> Vector2i:
	var c := Vector2i.ZERO
	var mesh: ArrayMesh = mi.mesh
	for s in mesh.get_surface_count():
		var corners := mesh.surface_get_array_index_len(s)
		c += Vector2i(1, (corners if corners > 0 else mesh.surface_get_array_len(s)) / 3)
	return c


func _shell() -> Node3D:
	var s := Rime.Shell.new()
	s.target = _on_ground(Vector3(6, 0, 4))
	s.player = main.player
	main.world.add_child(s)
	s.launch(Vector3(0, 40, 0))
	return s


func _on_ground(p: Vector3) -> Vector3:
	return Vector3(p.x, main.arena.height_at(p.x, p.z), p.z)


func _sharing() -> void:
	var glob := Mother.Glob.new()
	var other := Mother.Glob.new()
	main.world.add_child(glob)
	main.world.add_child(other)
	var pairs := {"a bolt": [_fire(Vector3(0, 0, -30)), _fire(Vector3(0, 0, -30))],
		"an arc": [_fire(Vector3(0, 0, -75), 0.0, Vector3(0, 300, 0), ARC), _fire(Vector3(0, 0, -75), 0.0, Vector3(0, 300, 0), ARC)],
		"a spore": [_fire(Vector3(0, 0, -9), 9.8), _fire(Vector3(0, 0, -9), 9.8)],
		"a glob": [glob, other]}
	for what: String in pairs:
		var a := _parts(pairs[what][0])
		var b := _parts(pairs[what][1])
		var same := a.size() == b.size() and not a.is_empty()
		var seeds := false
		for i in mini(a.size(), b.size()):
			same = same and a[i].mesh == b[i].mesh and a[i].material_override == b[i].material_override
			seeds = seeds or a[i].get_instance_shader_parameter("form") != b[i].get_instance_shader_parameter("form")
		_check(what + " shares its meshes and materials with the next", same)
		_check(what + " is not the twin of the next", seeds)
		var c := _cost(pairs[what][0])
		_check(what + " is cheap", c.x <= MAX_DRAWS and c.y <= MAX_TRIANGLES, "%d draws, %d triangles" % [c.x, c.y])
		var scripted := 0
		for mi in a:
			scripted += int(mi.get_script() != null)
		_check(what + " looks after itself", scripted == 0)
	var s := _shell()
	var c := _cost(s._ball) + _one(s._ball)
	_check("Rime's shell is cheap", c.x <= MAX_DRAWS and c.y <= MAX_TRIANGLES, "%d draws, %d triangles, and %d of frost" % [
		c.x, c.y, _one(s._mark).y])
	var mats := {}
	for what: String in ["a bolt", "an arc", "a spore", "a glob"]:
		mats[_parts(pairs[what][0])[0].material_override] = true
	_check("each kind has a look of its own", mats.size() == 4)
	for n: Node in [s, glob, other] + pairs["a bolt"] + pairs["an arc"] + pairs["a spore"]:
		n.queue_free()
	await get_tree().physics_frame


## Setting a shader parameter that the shader hasn't got does nothing, in
## silence: everything a shot is given has to be asked for by its shader.
func _named() -> void:
	var egg := Node3D.new()
	main.world.add_child(egg)
	Shot.egg(egg, Color.GREEN, 0.04, Vector3.UP)
	var pool := Mother.AcidPool.new()
	main.world.add_child(pool)
	pool.global_position = _on_ground(Vector3(4, 0, 4))
	var hit := Node3D.new()
	main.world.add_child(hit)
	Shot.splash(hit, Vector3(0, 300, 0), Vector3.UP, Color.RED)
	Shot.splash(hit, Vector3(0, 300, 0), Vector3.UP, ARC, 8, 5.0, 0.16, 0.04, 0.0, true)
	var pod := Node3D.new()
	main.world.add_child(pod)
	Shot.launched([Shot.bolt(pod, Color(0.75, 1.0, 0.3), 1.2, 4.0, "pod")], Vector3(0, 400, 0), Vector3.ZERO, 0.0)
	var broken := _shell()
	Shot.shatter(broken._ball, broken._mark, broken.target)
	broken.queue_free()
	var shots := {"a bolt": _fire(Vector3(0, 0, -30)), "an arc": _fire(Vector3(0, 0, -75), 0.0, Vector3(0, 300, 0), ARC),
		"a spore": _fire(Vector3(0, 0, -9), 9.8), "Rime's shell": _shell(),
		"a pool": pool, "an egg": egg, "a seed pod": pod, "what is left of a shot": null}
	await get_tree().physics_frame
	await get_tree().physics_frame
	for what: String in shots:
		var parts: Array = _parts(shots[what]) if shots[what] != null else main.world.find_children("*", "MeshInstance3D", false, false).filter(
			func(m: MeshInstance3D) -> bool: return m.material_override is ShaderMaterial and m.get_script() == null)
		var lost: Array[String] = []
		var given := 0
		for mi: MeshInstance3D in parts:
			var mat: ShaderMaterial = mi.material_override
			var code := _source(mat.shader)
			for id: String in ["tint", "form", "origin", "launch", "rest", "seed", "aim", "age", "state", "radius", "spent", "burst"]:
				if mi.get_instance_shader_parameter(id) != null:
					given += 1
					if RegEx.create_from_string("(?m)^instance uniform \\w+ %s\\b" % id).search(code) == null:
						lost.append(id)
			for id: String in ["cells", "vessels", "slack", "whole", "haze", "flaws", "streaks", "rime", "fern", "froth", "tint", "least", "over", "dry"]:
				if mat.get_shader_parameter(id) != null:
					given += 1
					if RegEx.create_from_string("(?m)^uniform \\w+ %s\\b" % id).search(code) == null:
						lost.append(id)
		_check(what + " is told only what its shader asks for", given > 0 and lost.is_empty(), "%d given, lost: %s" % [given, lost])
	var on_gun: ShaderMaterial = _parts(egg)[0].material_override
	_check("an egg keeps in proportion to the gun it is on", on_gun.get_shader_parameter("least") == 0.0)
	hit.queue_free()
	for what: String in shots:
		if shots[what] != null:
			shots[what].queue_free()
	await get_tree().physics_frame


## A shader's code with what it includes.
func _source(shader: Shader) -> String:
	var code := shader.code
	for found in RegEx.create_from_string("#include \"(.*)\"").search_all(code):
		code += (load(found.get_string(1)) as ShaderInclude).code
	return code


## The light a sac throws into the air shows it from far off by day and would
## make a lantern of it at night.
func _air() -> void:
	var env: Environment = main.atmosphere.env
	var was := [env.ambient_light_energy, env.ambient_light_color]
	var seen: Array[float] = []
	env.ambient_light_color = Color.WHITE
	for light: float in [1.0, 0.05]:
		env.ambient_light_energy = light
		var p := _fire(Vector3(0, 0, -9), 9.8)
		var mat: ShaderMaterial = _parts(p)[0].material_override
		seen.append(float(mat.get_shader_parameter("haze")))
		p.queue_free()
	env.ambient_light_energy = was[0]
	env.ambient_light_color = was[1]
	_check("the air round a sac glows by day and not by night", seen[0] > 0.9 and seen[1] < 0.15, str(seen))


## The tone mapper bleaches a colour pushed past what the screen shows, so the
## colour code of the shots only survives if none of them is.
func _colours() -> void:
	var said := {"magenta": Color(1.0, 0.2, 0.75), "amber": Color(1.0, 0.7, 0.15), "orange": Color(1.0, 0.62, 0.12),
		"gold": Color(1.0, 0.75, 0.2), "green": Color(0.4, 1.0, 0.3), "acid": Mother.Glob.TINT, "arc blue": Color(0.4, 0.8, 1.0)}
	for id: String in said:
		var p := _fire(Vector3(0, 0, -30))
		p.queue_free()
		var mi := Shot.bolt(p, said[id], 0.09, 3.0)
		var t: Vector3 = mi.get_instance_shader_parameter("tint")
		var back := Color(t.x, t.y, t.z).linear_to_srgb()
		_check("%s stays %s" % [id, id], t[t.max_axis_index()] <= 1.0 and absf(back.h - said[id].h) < 0.01, str(back))


## A shot is fired in the middle of a fight whose every later spawn and aim
## comes off the global stream. Its looks may take only what they always took.
func _stream() -> void:
	seed(77)
	var next: Array[int] = [randi(), randi(), randi()]
	var spent := func(what: String, draws: int) -> void:
		var got := randi()
		_check("%s: %d from the random stream" % [what, draws], got == next[draws], "taken: %d" % next.find(got))
		seed(77)
	seed(77)
	var made: Array[Node] = [_fire(Vector3(0, 0, -30)), _fire(Vector3(0, 0, -9), 9.8)]
	spent.call("firing", 0)
	made.append(_shell())
	spent.call("Rime's shell", 0)
	var pool := Mother.AcidPool.new()
	main.world.add_child(pool)
	pool.global_position = _on_ground(Vector3(4, 0, 4))
	made.append(pool)
	spent.call("a pool", 0)
	# warm_up() itself does nothing without a screen
	var view := Shot._sampler(main.world)
	spent.call("warming up", 0)
	var warm := {}
	var skins := 0
	for mi: MeshInstance3D in _parts(view):
		warm[(mi.material_override as ShaderMaterial).shader] = true
		skins += int(mi.mesh.surface_get_format(0) & Mesh.ARRAY_FORMAT_NORMAL != 0 and mi.material_override in [Shot._mat("frost"), Shot._mat("pool")])
	var cold: Array[String] = []
	for shader: Shader in [Shot.PLASMA, Shot.ARC, Shot.POD, Shot.SAC, Shot.SLIME, Shot.SPLASH, Shot.ICE, Shot.BREATH, Shot.FROST, Shot.POOL, Shot.GLAND]:
		if not warm.has(shader):
			cold.append(shader.resource_path.get_file())
	_check("warming up draws every look", cold.is_empty() and skins == 2, "cold: %s, %d ground films with normals" % [cold, skins])
	view.queue_free()
	Shot.splash(main.world, Vector3(0, 300, 0), Vector3.UP, Color.RED)
	spent.call("a splash", 1)
	Shot.splash(main.world, Vector3(0, 300, 0), Vector3.UP, ARC, 8, 5.0, 0.16, 0.04, 0.0, true)
	spent.call("sparks", 1)
	var broken := _shell()
	seed(77)
	Shot.shatter(broken._ball, broken._mark, broken.target)
	spent.call("Rime's shell breaking", 1)
	broken.queue_free()
	await get_tree().physics_frame
	seed(77)
	for i in 45:
		await get_tree().physics_frame
	_check("a splash clears itself up", main.world.find_children("*", "MeshInstance3D", false, false).filter(
		func(m: MeshInstance3D) -> bool: return m.mesh != null and m.mesh.resource_name.begins_with("ShotDrops")).is_empty())
	for n in made:
		n.queue_free()
	await get_tree().physics_frame


## The tail reaches back to the muzzle and no further, so the shot has to know
## where it was put after it was added.
func _launching() -> void:
	var p := _fire(Vector3(0, 4, -9), 9.8, Vector3(3, 310, 2))
	await get_tree().physics_frame
	var muzzle: Vector3 = p._parts[1].get_instance_shader_parameter("origin")
	_check("a shot remembers its muzzle", muzzle.distance_to(Vector3(3, 310, 2)) < 0.4, str(muzzle))
	var from: Vector4 = p._parts[1].get_instance_shader_parameter("launch")
	_check("and its thread the arc", from.distance_to(Vector4(0, 4, -9, 9.8)) < 0.35, str(from))
	p.queue_free()
	# the bosses place and throw a glob after adding it, too
	var glob := Mother.Glob.new()
	main.world.add_child(glob)
	glob.global_position = Vector3(5, 320, 1)
	glob.vel = Vector3(6, 3, 0)
	await get_tree().physics_frame
	var mouth: Vector3 = glob._parts[1].get_instance_shader_parameter("origin")
	var thrown: Vector4 = glob._parts[1].get_instance_shader_parameter("launch")
	_check("a glob remembers the mouth it left", mouth.distance_to(Vector3(5, 320, 1)) < 0.4
		and thrown.distance_to(Vector4(6, 3, 0, Mother.Glob.GRAV)) < 0.5, "%s, %s" % [mouth, thrown])
	glob.queue_free()
	await get_tree().physics_frame


func _sticking() -> void:
	var at := _on_ground(Vector3(0, 0, -19))
	var p := Projectile.new()
	p.color = Color(0.75, 1.0, 0.3)
	p.size = 0.2
	p.vel = Vector3(0, -20, 0)
	p.grav = 9.8
	p.from_player = true
	p.with_light = true
	p.sticky = true
	p.fuse = 1.5
	main.world.add_child(p)
	p.global_position = at + Vector3.UP * 3.0
	for i in 60:
		if p.stuck:
			break
		await get_tree().physics_frame
	var body: MeshInstance3D = p._parts[0]
	var rest: Vector4 = body.get_instance_shader_parameter("rest")
	_check("a brood spore settles on what it hits", p.stuck and rest.w == 1.0 and Vector3(rest.x, rest.y, rest.z).is_normalized()
		and not p._parts[1].visible, str(rest))
	# the blink is the warning: it must show on the spore, not only as light
	var blinks := [0, 0]
	var was := -1.0
	var agree := true
	for i in 120:
		if not is_instance_valid(p) or p.fuse < 0.03:
			break
		var form: Vector3 = body.get_instance_shader_parameter("form")
		if was >= 0.0:
			agree = agree and (form.z > 1.0) == (p._light.light_energy > 1.0)
			blinks[int(p.fuse <= 0.5)] += int(form.z != was)
		was = form.z
		await get_tree().physics_frame
	_check("it blinks with its light", agree)
	_check("faster as it ripens", blinks[1] / 0.5 > 1.5 * blinks[0] / 1.0, "%d in the first second, %d in the last half" % blinks)
	if is_instance_valid(p):
		p.queue_free()
	await get_tree().physics_frame


func _ground() -> void:
	# the steepest ground near the middle of the map
	var at := Vector3.ZERO
	var steep := -1.0
	for x in range(-40, 41, 4):
		for z in range(-40, 41, 4):
			var rise: float = absf(main.arena.height_at(x + 3, z) - main.arena.height_at(x - 3, z))
			if rise > steep:
				steep = rise
				at = _on_ground(Vector3(x, 0, z))
	var pool := Mother.AcidPool.new()
	pool.player = main.player
	main.world.add_child(pool)
	pool.global_position = at + Vector3.UP * 0.04
	await get_tree().physics_frame
	await get_tree().physics_frame
	_lies("the pool", pool._film, pool.radius, steep)
	var state: Vector4 = pool._film.get_instance_shader_parameter("state")
	_check("the pool is told its burn radius", is_equal_approx(state.w, pool.radius), "%.2f of %.2f m" % [state.w, pool.radius])
	pool.life = 0.1
	for i in 12:
		await get_tree().physics_frame
	_check("the pool dries up", not is_instance_valid(pool))
	var s := Rime.Shell.new()
	s.target = at
	s.player = main.player
	main.world.add_child(s)
	s.launch(at + Vector3(20, 10, 0))
	_lies("the frost", s._mark, s.radius, steep)
	_check("the frost is told its blast radius",
		is_equal_approx(s._mark.get_instance_shader_parameter("radius"), s.radius))
	for i in 30:
		await get_tree().physics_frame
	var grown: Vector3 = s._mark.get_instance_shader_parameter("state")
	_check("the frost closes in as the shell falls", is_equal_approx(grown.x, clampf(s._t / s.flight, 0.0, 1.0)) and grown.x > 0.0, str(grown))
	s.queue_free()
	await get_tree().physics_frame


## Rime's shell breaks: every piece of it goes, and the rim that warned of it
## goes at once.
func _shattering() -> void:
	var s := _shell()
	await get_tree().physics_frame
	var ball: MeshInstance3D = s._ball
	var mark: MeshInstance3D = s._mark
	var plume := ball.get_child(0) as MeshInstance3D
	var there: Array[Node] = main.world.get_children()
	Shot.shatter(ball, mark, s.target)
	s.set_physics_process(false)
	s.queue_free()
	var chips: Array = main.world.get_children().filter(func(n: Node) -> bool: return not n in there and n not in [plume, mark])
	await get_tree().physics_frame
	await get_tree().physics_frame
	var c := _one(chips[0]) if chips.size() == 1 else Vector2i.ZERO
	_check("a broken shell leaves its pieces, its plume and its frost", c.x == 1 and c.y <= MAX_TRIANGLES
		and not is_instance_valid(ball) and is_instance_valid(plume) and is_instance_valid(mark), "%d of them, %d triangles" % [chips.size(), c.y])
	var state: Vector3 = mark.get_instance_shader_parameter("state") if is_instance_valid(mark) else Vector3.ZERO
	_check("the frost is past warning of anything", state.x > 1.0 and state.x < 1.2, str(state))
	for i in 85:
		await get_tree().physics_frame
	_check("and all of it goes", not is_instance_valid(plume) and not is_instance_valid(mark) and not is_instance_valid(chips[0]))


## The rims are drawn in the shaders, where no test without a screen can see them:
## at least hold the shaders to the radius they are given.
func _radii() -> void:
	for spec: Array in [["the pool's", Shot.POOL, "float radius = state.w;", "float reach = radius*burst*"],
			["the frost's", Shot.FROST, "instance uniform float radius", "float reach = radius+"]]:
		var code := _source(spec[1])
		_check("%s rim is drawn at that radius" % spec[0], spec[2] in code and spec[3] in code)


## In the ground of a zone's last fight: how far the visual meshes lying on the
## terrain stand above it, since a film hidden under them warns of nothing.
func _uncovered() -> void:
	var home := Vector3.INF
	for id: String in main.campaign.by_id:
		var boss: Variant = main.campaign.by_id[id].get("boss")
		if "apex" in id and boss is Node3D:
			home = boss.home
	var finale: Variant = main.campaign.get("finale")
	if home == Vector3.INF and finale is Node and finale.get("boss") is Node3D:
		home = finale.get("boss").home
	_check("the zone has a last fight", home != Vector3.INF)
	if home == Vector3.INF:
		return
	# the highest visual surface over each point of a grid, up to LOW
	const REACH := 20.0
	const STEP := 0.5
	const SIDE := int(REACH * 2.0 / STEP) + 1
	var corner := Vector2(home.x - REACH, home.z - REACH)
	var ground := PackedFloat32Array()
	for i in SIDE * SIDE:
		ground.append(main.arena.height_at(corner.x + (i % SIDE) * STEP, corner.y + (i / SIDE) * STEP))
	var top := PackedFloat32Array()
	top.resize(SIDE * SIDE)
	var over := ""
	for mi: MeshInstance3D in main.arena.find_children("*", "MeshInstance3D", true, false):
		var box := mi.global_transform * mi.get_aabb()
		if mi.mesh == null or not mi.is_visible_in_tree() or maxf(box.size.x, box.size.z) < 4.0 \
				or not box.grow(0.5).intersects(AABB(home - Vector3(REACH, 3, REACH), Vector3(REACH * 2.0, 6, REACH * 2.0))):
			continue
		var highest := 0.0
		var faces: PackedVector3Array = mi.global_transform * mi.mesh.get_faces()
		for f in range(0, faces.size(), 3):
			var a := faces[f]
			var low := a.min(faces[f + 1]).min(faces[f + 2])
			var high := a.max(faces[f + 1]).max(faces[f + 2])
			var u := faces[f + 1] - a
			var v := faces[f + 2] - a
			var area := u.x * v.z - u.z * v.x
			if absf(area) < 1e-9:
				continue
			for z in range(maxi(ceili((low.z - corner.y) / STEP), 0), mini(floori((high.z - corner.y) / STEP), SIDE - 1) + 1):
				for x in range(maxi(ceili((low.x - corner.x) / STEP), 0), mini(floori((high.x - corner.x) / STEP), SIDE - 1) + 1):
					var q := Vector2(corner.x + x * STEP - a.x, corner.y + z * STEP - a.z)
					var s := (q.x * v.z - q.y * v.x) / area
					var t := (u.x * q.y - u.z * q.x) / area
					if s < 0.0 or t < 0.0 or s + t > 1.0:
						continue
					var up := a.y + u.y * s + v.y * t - ground[z * SIDE + x]
					if up < LOW:
						top[z * SIDE + x] = maxf(top[z * SIDE + x], up)
						highest = maxf(highest, up)
		if highest > 0.0:
			over += "\n    %s: %.3f m" % [mi.get_path().get_concatenated_names().right(50), highest]
	var hidden := 0
	var most := 0.0
	for up in top:
		hidden += int(up >= Shot.COVER)
		most = maxf(most, up)
	_check("what lies on the ground there does not hide the acid or the frost", hidden <= top.size() / 100,
		"%d of %d points covered deeper than %.2f m, the most %.3f m:%s" % [hidden, top.size(), Shot.COVER, most, over])


## A ground film covers `radius`, on the terrain wherever it goes.
func _lies(what: String, mi: MeshInstance3D, radius: float, steep: float) -> void:
	var gap := 0.0
	var reach := AABB(mi.global_position, Vector3.ZERO)
	for v: Vector3 in mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		var p := mi.global_transform * v
		reach = reach.expand(p)
		var h: float = main.arena.height_at(p.x, p.z)
		gap = maxf(gap, absf(p.y - h - Shot.LIFT))
	var c := mi.global_position
	_check(what + " lies on uneven ground", gap < 0.02 and steep > 0.5, "%.3f m off it at most, over a rise of %.1f m" % [gap, steep])
	_check(what + " has room for its radius", reach.position.x <= c.x - radius and reach.end.x >= c.x + radius
		and reach.position.z <= c.z - radius and reach.end.z >= c.z + radius)


func _guns() -> void:
	for id in ["spitter", "repeater", "spore_launcher", "lance", "brood_launcher", "hive_lance"]:
		var m := Weapons._alien(id)
		var lit := 0
		var white := 0
		for mi: MeshInstance3D in _parts(m):
			var mat := mi.material_override as ShaderMaterial
			lit += int(mat != null and mat.shader in [Shot.GLAND, Shot.SAC])
			var plain := mi.material_override as StandardMaterial3D
			white += int(plain != null and plain.emission_enabled and plain.emission_energy_multiplier > 1.5)
		_check("the %s's organs keep their colour" % id, lit > 0 and white == 0, "%d lit, %d bleached" % [lit, white])
		m.free()
