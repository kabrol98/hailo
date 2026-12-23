extends RefCounted
## The look of everything the Thorn throw (and the Arc Caster's bolt): plasma
## bolts, spore sacs and their thread of slime, the acid glob and its pool,
## Rime's ice and the frost under it, and the splash where any of them lands.
##
## Looks only: projectile.gd, brood_mother.gd (Glob, AcidPool), rime.gd (Shell)
## and events.gd own how things move and hit. Meshes and materials are shared by
## every shot. What differs (colour, seed, where it was launched) is an instance
## uniform, and the motion is worked out in the shaders from that, so a shot in
## flight costs no script.
##
## Nothing here draws from the global random stream except splash(), which
## makes the one draw its particles used to make.

const Effects = preload("res://scripts/effects.gd")
const PLASMA := preload("res://scripts/thorn/plasma.gdshader")
const ARC := preload("res://scripts/thorn/arc.gdshader")
const POD := preload("res://scripts/thorn/pod.gdshader")
const SAC := preload("res://scripts/thorn/sac.gdshader")
const SLIME := preload("res://scripts/thorn/slime.gdshader")
const ICE := preload("res://scripts/thorn/ice.gdshader")
const BREATH := preload("res://scripts/thorn/breath.gdshader")
const FROST := preload("res://scripts/thorn/frost.gdshader")
const POOL := preload("res://scripts/thorn/pool.gdshader")
const SPLASH := preload("res://scripts/thorn/splash.gdshader")
const GLAND := preload("res://scripts/thorn/gland.gdshader")
const FROTH := preload("res://assets/environment/froth.png")
const CUTICLE := preload("res://assets/environment/cuticle.png")
const BRINE := preload("res://assets/environment/brine.png")
const SNOW := preload("res://assets/environment/snow.png")

## The colour of the Hulk's pools (campaign/membranes.gd).
const ACID := Color(0.55, 1.0, 0.12)
## Seconds of its arc a lobbed shot trails slime over.
const THREAD := 0.13
## Metres the ground films lie above the terrain, and how far above it something
## may be drawn without hiding them (film.gdshaderinc).
const LIFT := 0.07
const COVER := 0.30

static var _meshes := {}
static var _mats := {}
static var _made := 0
static var _warmed := false
static var _sky: Node
static var _haze := 1.0


## `sky` is the atmosphere whose light the shots are seen in.
static func configure(sky: Node) -> void:
	_sky = sky


# ------------------------------------------------------------------ the shots

## A bolt in `node`, flying down its -Z. `stretch` sets how far the tail streams,
## in head radii. `look`: "plasma", "arc" for the Arc Caster's, a human weapon's
## with nothing alive about it, or "pod" for a seed pod falling in its own fire.
static func bolt(node: Node3D, color: Color, size: float, stretch: float, look := "plasma") -> MeshInstance3D:
	_suit_light()
	var mi := _add(node, "bolt", look, size)
	mi.set_instance_shader_parameter("tint", linear(color))
	mi.set_instance_shader_parameter("form", Vector3(stretch * 4.0, _next(), float(look == "pod")))
	return mi


## A sac of liquid. `rate`: how fast it tumbles.
static func sac(node: Node3D, color: Color, size: float, rate := 5.0, acid := false) -> MeshInstance3D:
	_suit_light()
	# the lobes gather to about 0.86 of what is asked for, and half of what they
	# show is dark, so they are drawn larger than the bright ball they replace
	var mi := _add(node, "sac", "acid" if acid else "sac", size * (1.28 if acid else 1.42))
	mi.set_instance_shader_parameter("tint", linear(color))
	mi.set_instance_shader_parameter("form", Vector3(_next(), rate, 1.0))
	mi.set_instance_shader_parameter("rest", Vector4.ZERO)
	return mi


## An egg that sits still on something, `up` being the way out of it in `node`'s
## space. The same stuff as the spores, with one seed.
static func egg(node: Node3D, color: Color, size: float, up: Vector3) -> MeshInstance3D:
	var mi := _add(node, "egg", "egg", size)
	mi.set_instance_shader_parameter("tint", linear(color))
	mi.set_instance_shader_parameter("form", Vector3(_next(), 0.0, 0.7))
	mi.set_instance_shader_parameter("rest", Vector4(up.x, up.y, up.z, 1.0))
	return mi


## The slime behind a sac of radius `size`.
static func thread(node: Node3D, color: Color, size: float) -> MeshInstance3D:
	var mi := _add(node, "ribbon", "slime", 1.0)
	mi.set_instance_shader_parameter("tint", linear(color))
	mi.set_instance_shader_parameter("form", Vector3(_next(), size, THREAD))
	return mi


## Where a shot starts and how it leaves. Shooters place a shot after adding
## it to the world, so call this deferred from _ready().
static func launched(parts: Array, at: Vector3, vel: Vector3, grav: float) -> void:
	for mi: MeshInstance3D in parts:
		mi.set_instance_shader_parameter("origin", at)
		if mi.material_override == _mat("slime"):
			mi.set_instance_shader_parameter("launch", Vector4(vel.x, vel.y, vel.z, grav))


## A sac that has hit something and stays there: it sags onto the surface whose
## normal is `up` (in the world). `glow` as in sac.gdshader.
static func settle(mi: MeshInstance3D, up: Vector3) -> void:
	var n := (mi.global_basis.inverse() * up).normalized()
	mi.set_instance_shader_parameter("rest", Vector4(n.x, n.y, n.z, 1.0))
	pulse(mi, 1.0, 0.0)


static func pulse(mi: MeshInstance3D, glow: float, rate: float) -> void:
	var form: Vector3 = mi.get_instance_shader_parameter("form")
	mi.set_instance_shader_parameter("form", Vector3(form.x, rate, glow))


## Rime's shell: the splinter of ice, then the cold streaming off it.
static func shell(node: Node3D, size: float, from: Vector3, target: Vector3, rise: float) -> MeshInstance3D:
	_suit_light()
	# a splinter is thin: it takes more length to be as easily seen as a ball
	var mi := _add(node, "ice", "ice", size * 1.5)
	var spin := _next()
	mi.set_instance_shader_parameter("seed", spin)
	var cold := _add(mi, "plume", "breath", 1.0 / 1.5)
	cold.set_instance_shader_parameter("seed", spin)
	cold.set_instance_shader_parameter("origin", from)
	cold.set_instance_shader_parameter("aim", Vector4(target.x, target.y, target.z, rise))
	return mi


# ----------------------------------------------------------------- the splash

## Drops off the surface a shot hit, or `dry` sparks. The rest of the arguments are
## Effects.burst()'s.
static func splash(node: Node, pos: Vector3, normal: Vector3, color: Color, amount := 8, speed := 5.0,
		lifetime := 0.3, size := 0.04, grav := 9.8, dry := false) -> void:
	# Effects.burst() makes a CPUParticles3D, which seeds itself from the global
	# stream. Spend the same draw, or every later spawn and shot changes.
	randi()
	var up := normal.normalized() if normal.length_squared() > 0.01 else Vector3.UP
	# box confetti became drops of all sizes, so there are more of them
	var mi := _add(Effects.world(node), "drops%d" % (amount * 5 / 2), "sparks" if dry else "splash", 1.0)
	mi.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, up)) if up.y > -0.999 else Basis(Vector3.RIGHT, PI), pos)
	mi.set_instance_shader_parameter("tint", linear(color))
	mi.set_instance_shader_parameter("form", Vector4(speed, grav, size, _next()))
	mi.set_instance_shader_parameter("age", Vector2(0.0, lifetime))
	var tw := mi.create_tween()
	tw.tween_property(mi, "instance_shader_parameters/age", Vector2(lifetime, lifetime), lifetime)
	tw.tween_callback(mi.queue_free)


## Rime's shell lands: the ice flies apart, the plume is cut off and blows away,
## and the frost, its warning edge gone at once, melts. `ball` and `mark` are what
## shell() and lay() made. All of it is over in 1.2 s.
static func shatter(ball: MeshInstance3D, mark: MeshInstance3D, at: Vector3) -> void:
	# this is in place of an Effects.burst(): see splash()
	randi()
	var w := Effects.world(ball)
	var pieces := _add(w, "chips", "ice", 1.0)
	pieces.global_position = at
	pieces.set_instance_shader_parameter("seed", ball.get_instance_shader_parameter("seed"))
	var plume := ball.get_child(0) as MeshInstance3D
	for spec: Array in [[pieces, "burst", Vector2(0.0, 1.1), Vector2(1.1, 1.1), 1.1],
			[plume, "spent", 0.0, 1.0, 0.45], [mark, "state", null, null, 1.2]]:
		var mi: MeshInstance3D = spec[0]
		var from: Variant = spec[2]
		var to: Variant = spec[3]
		if mi == mark:
			var state: Vector3 = mark.get_instance_shader_parameter("state")
			from = Vector3(1.001, 0.0, state.z)
			to = Vector3(2.0, 0.0, state.z)
		if mi != pieces:
			mi.reparent(w)
		mi.set_instance_shader_parameter(spec[1], from)
		var tw := mi.create_tween()
		tw.tween_property(mi, "instance_shader_parameters/" + str(spec[1]), to, spec[4])
		tw.tween_callback(mi.queue_free)


# ---------------------------------------------------------------- on the ground

## A skin over the terrain round `at`, out to `radius`, its vertices relative to
## `at`. Like membranes.gd's film it shares the terrain's own 1 m triangles, so
## it neither floats over a dip nor sinks into a bank.
static func film(node: Node, at: Vector3, radius: float) -> ArrayMesh:
	var arena := Effects.world(node).get_node_or_null("Arena")
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for z in range(floori(at.z - radius), ceili(at.z + radius)):
		for x in range(floori(at.x - radius), ceili(at.x + radius)):
			for d: Vector2i in [Vector2i.ZERO, Vector2i.RIGHT, Vector2i.DOWN,
					Vector2i.RIGHT, Vector2i.ONE, Vector2i.DOWN]:
				var h: float = arena.height_at(x + d.x, z + d.y) if arena != null else at.y
				st.add_vertex(Vector3(x + d.x, h + LIFT, z + d.y) - at)
	st.index()
	st.generate_normals()
	return st.commit()


## The film above under `node`, in one of the ground materials.
static func lay(node: Node3D, at: Vector3, radius: float, look: String) -> MeshInstance3D:
	var mi := _add(node, "", look, 1.0)
	mi.mesh = film(node, at, radius + 0.3)
	mi.top_level = true
	mi.global_transform = Transform3D(Basis.IDENTITY, at)
	return mi


# ----------------------------------------------------------------- the weapons

## The lit organs of a Thorn weapon. A plain glow at the old strength came out
## white: the tone mapper keeps a colour only up to about its own brightness.
static func gland(color: Color) -> ShaderMaterial:
	var key := "gland" + color.to_html()
	if not _mats.has(key):
		var m := ShaderMaterial.new()
		m.shader = GLAND
		m.set_shader_parameter("cells", FROTH)
		m.set_shader_parameter("tint", linear(color))
		_mats[key] = m
	return _mats[key]


# ------------------------------------------------------------------- the parts

## A colour as the light it gives off.
static func linear(c: Color) -> Vector3:
	var l := c.srgb_to_linear()
	return Vector3(l.r, l.g, l.b)


## The glow round a sac that shows it from across a sunlit clearing would make a
## lantern of it at night. Follows the clock, a shot at a time.
static func _suit_light() -> void:
	if not is_instance_valid(_sky):
		return
	var env: Environment = _sky.env
	var day := clampf(env.ambient_light_energy * env.ambient_light_color.get_luminance() / 0.5, 0.0, 1.0)
	var haze := snappedf(0.06 + 0.94 * pow(day, 2.5), 0.02)
	if haze != _haze:
		_haze = haze
		for look: String in ["plasma", "arc", "pod", "sac", "acid", "breath"]:
			_mat(look).set_shader_parameter("haze", haze)


## A seed for the next shot, as far as can be from the last few.
static func _next() -> float:
	_made += 1
	return fposmod(_made * 0.6180339887, 1.0)


static func _add(node: Node, mesh: String, look: String, size: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	if mesh != "":
		mi.mesh = _mesh(mesh)
	mi.material_override = _mat(look)
	mi.scale = Vector3.ONE * size
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(mi)
	return mi


static func _mat(look: String) -> ShaderMaterial:
	if _mats.has(look):
		return _mats[look]
	var m := ShaderMaterial.new()
	m.shader = {"plasma": PLASMA, "arc": ARC, "pod": POD, "sac": SAC, "acid": SAC, "egg": SAC, "slime": SLIME, "ice": ICE, "breath": BREATH,
		"frost": FROST, "pool": POOL, "splash": SPLASH, "sparks": SPLASH}[look]
	# after water and smoke, which would otherwise wash over a shot in front of them
	m.render_priority = {"plasma": 6, "arc": 6, "pod": 6, "sac": 6, "acid": 6, "splash": 6, "sparks": 6, "slime": 5, "breath": 5}.get(look, 0)
	match look:
		"sac", "acid", "egg":
			m.set_shader_parameter("cells", FROTH)
			m.set_shader_parameter("vessels", BRINE)
			m.set_shader_parameter("slack", float(look == "acid"))
			m.set_shader_parameter("whole", float(look == "egg"))
			if look == "egg":
				m.set_shader_parameter("least", 0.0)   # it has a gun to stay in proportion to
		"ice":
			m.set_shader_parameter("flaws", BRINE)
		"breath":
			m.set_shader_parameter("streaks", SNOW)
		"frost":
			m.set_shader_parameter("rime", FROTH)
			m.set_shader_parameter("fern", CUTICLE)
		"pool":
			m.set_shader_parameter("froth", FROTH)
			m.set_shader_parameter("tint", linear(ACID))
		"sparks":
			m.set_shader_parameter("dry", 1.0)
	if look in ["frost", "pool"]:
		m.set_shader_parameter("over", COVER - LIFT)
	_mats[look] = m
	return m


static func _mesh(id: String) -> ArrayMesh:
	if _meshes.has(id):
		return _meshes[id]
	var m: ArrayMesh
	match id:
		"bolt":
			# half a ball, then four rings that bolt.gdshaderinc puts in their places
			m = _lathe(PackedVector2Array([Vector2(-1.0, 0.0), Vector2(-0.87, 0.5), Vector2(-0.5, 0.87), Vector2(0.0, 1.0),
				Vector2(1.0, 1.0), Vector2(2.0, 1.0), Vector2(3.0, 1.0), Vector2(4.0, 1.0)]), 10)
			# swollen to the full, with its light and the longest tail
			m.custom_aabb = _room(13.0, 58.0)
		"sac", "egg":
			# room round a sac for the light it throws
			var row := PackedVector2Array()
			for i in 8:
				var a := PI * i / 7.0
				row.append(Vector2(-cos(a), sin(a)))
			m = _lathe(row, 12)
			# as far as sac.gdshader can take it: the light round it, swollen
			m.custom_aabb = _room(9.2 if id == "sac" else 1.5)
		"ribbon":
			m = _ribbon(36)
			m.custom_aabb = _room(4.0)
		"plume":
			m = _ribbon(18, true)
			m.custom_aabb = _room(9.0)
		"ice":
			m = _splinters()
			m.custom_aabb = _room(4.8)
		"chips":
			m = _chips()
			m.custom_aabb = _room(8.0)
		_:
			m = _drops(int(id.trim_prefix("drops")))
			m.custom_aabb = _room(3.0)
	m.resource_name = "Shot" + id.capitalize()
	_meshes[id] = m
	return m


## A box that holds all a shader makes of a mesh. The middle of it stays on the
## shot, as that is what see-through things are sorted by.
static func _room(r: float, back := 0.0) -> AABB:
	var far := Vector3(r, r, maxf(r, back))
	return AABB(-far, far * 2.0)


## A hull turned round Z: x of each row is along the axis, y the radius.
static func _lathe(rows: PackedVector2Array, sides: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var at := func(j: int, i: int) -> Vector3:
		var a := TAU * i / sides
		return Vector3(cos(a) * rows[j].y, sin(a) * rows[j].y, rows[j].x)
	for j in rows.size() - 1:
		for i in sides:
			var a: Vector3 = at.call(j, i)
			var b: Vector3 = at.call(j, i + 1)
			var c: Vector3 = at.call(j + 1, i + 1)
			var d: Vector3 = at.call(j + 1, i)
			if rows[j].y > 0.0:
				for v in [a, c, b]:
					st.add_vertex(v)
			if rows[j + 1].y > 0.0:
				for v in [a, d, c]:
					st.add_vertex(v)
	st.index()
	return st.commit()


## UV: across, and back along it. `glow` adds a square to it, marked in UV2.x.
static func _ribbon(steps: int, glow := false) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	if glow:
		st.set_uv2(Vector2(1, 0))
		for v: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			st.set_uv(v)
			st.add_vertex(Vector3(v.x, v.y, 0.0))
	st.set_uv2(Vector2.ZERO)
	for i in steps:
		for v: Vector2 in [Vector2(-1, i), Vector2(1, i), Vector2(1, i + 1), Vector2(-1, i), Vector2(1, i + 1), Vector2(-1, i + 1)]:
			st.set_uv(Vector2(v.x, v.y / steps))
			st.add_vertex(Vector3(v.x, 0.0, v.y / steps))
	st.index()
	return st.commit()


## Drops, then the star they leave on the surface (splash.gdshader).
static func _drops(amount: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 811 + amount
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in amount + 1:
		st.set_color(Color(rng.randf(), rng.randf(), rng.randf()))
		for v: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			st.set_uv(v)
			st.set_uv2(Vector2(i, 1.0 if i == amount else 0.0))
			st.add_vertex(Vector3(v.x, i * 0.001, v.y))
	st.index()
	return st.commit()


## One long splinter with others broken off beside it: hexagonal, uneven, each
## end snapped at its own slant. Every face keeps its own normal.
static func _splinters() -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4071
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	_splinter(st, rng, Vector3(0, 0, 0.15), Vector3(0.05, 0.02, -1), 2.5, 0.40)
	for i in 6:
		var a := TAU * i / 6.0 + rng.randf_range(-0.35, 0.35)
		var out := Vector3(cos(a), sin(a), 0.0)
		var lean := rng.randf_range(0.45, 1.05)
		_splinter(st, rng, out * 0.17 + Vector3(0, 0, rng.randf_range(0.0, 0.5)),
			(out * lean + Vector3(0, 0, -1.0 if i % 3 else 0.7)).normalized(), rng.randf_range(0.9, 1.7), rng.randf_range(0.13, 0.24))
	st.generate_normals()
	return st.commit()


## What it breaks into: eleven pieces round the origin, thrown by ice.gdshader.
static func _chips() -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 907
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	for i in 11:
		var length := rng.randf_range(0.14, 0.28) if i > 2 else rng.randf_range(0.36, 0.48)
		_splinter(st, rng, Vector3.ZERO, Vector3(0.1, 0.05, -1), length, length * rng.randf_range(0.18, 0.32), 5, i / 11.0)
	st.generate_normals()
	return st.commit()


static func _splinter(st: SurfaceTool, rng: RandomNumberGenerator, root: Vector3, dir: Vector3, length: float, girth: float,
		sides := 6, piece := 0.0) -> void:
	var frame := Basis.looking_at(dir)
	var rings := []
	for spec: Vector2 in [Vector2(-0.34, 0.45), Vector2(-0.12, 1.0), Vector2(0.42, 0.78)]:
		var row := []
		for i in sides:
			var a := TAU * (i + rng.randf_range(-0.22, 0.22)) / sides
			var r := girth * spec.y * rng.randf_range(0.78, 1.15)
			row.append(root + frame * Vector3(cos(a) * r, sin(a) * r, -(spec.x + rng.randf_range(-0.05, 0.05)) * length))
		rings.append(row)
	var tail: Vector3 = root + frame * Vector3(girth * 0.2, 0, 0.42 * length)
	var tip: Vector3 = root + frame * Vector3(girth * rng.randf_range(-0.3, 0.3), girth * 0.2, -0.66 * length)
	for i in sides:
		var k := (i + 1) % sides
		_face(st, rng, [tail, rings[0][k], rings[0][i]], [1.0, 0.85, 0.85], piece)
		for j in 2:
			_face(st, rng, [rings[j][i], rings[j][k], rings[j + 1][k], rings[j + 1][i]],
				[0.85, 0.85, 0.35, 0.35] if j == 0 else [0.35, 0.35, 0.08, 0.08], piece)
		_face(st, rng, [rings[2][i], rings[2][k], tip], [0.08, 0.08, 0.0], piece)


## A facet. UV and UV2.x run from 0 on its outline to 1 inside, so the shader
## can light the broken edges.
static func _face(st: SurfaceTool, rng: RandomNumberGenerator, p: Array, frost: Array, piece := 0.0) -> void:
	var shade := rng.randf()
	var last := p.size() - 2
	for i in range(1, p.size() - 1):
		var corner := 0
		for j: int in [0, i, i + 1]:
			var off := Vector3(corner == 0, corner == 1 or i < last, corner == 2 or i > 1)
			st.set_uv(Vector2(off.x, off.y))
			st.set_uv2(Vector2(off.z, 0.0))
			st.set_color(Color(frost[j], shade, piece))
			st.add_vertex(p[j])
			corner += 1


# ---------------------------------------------------------------- first use

## Draw one of everything where nobody sees it, so the first shot of a fight
## doesn't wait for its shaders (see Thorn.warm_up()).
static func warm_up(parent: Node) -> void:
	if _warmed or DisplayServer.get_name() == "headless":
		return
	_warmed = true
	var view := _sampler(parent)
	RenderingServer.frame_post_draw.connect(view.queue_free, CONNECT_ONE_SHOT)


## A small picture with one of everything in it.
static func _sampler(parent: Node) -> SubViewport:
	var view := SubViewport.new()
	view.size = Vector2i(48, 24)
	view.own_world_3d = true
	view.render_target_update_mode = SubViewport.UPDATE_ONCE
	view.msaa_3d = parent.get_viewport().msaa_3d
	parent.add_child(view)
	var camera := Camera3D.new()
	camera.position = Vector3(0, 0, 6.0)
	view.add_child(camera)
	gland(ACID)
	var sun := DirectionalLight3D.new()
	sun.shadow_enabled = true
	view.add_child(sun)
	var x := -4.0
	for spec: Array in [["bolt", "plasma"], ["bolt", "arc"], ["bolt", "pod"], ["sac", "sac"], ["sac", "acid"], ["egg", "egg"], ["ribbon", "slime"],
			["ice", "ice"], ["plume", "breath"], ["ice", "gland" + ACID.to_html()], ["", "frost"], ["", "pool"], ["drops20", "splash"]]:
		var mi := _add(view, spec[0], spec[1], 0.4)
		if spec[0] == "":
			# a ground film has normals and the hulls have not, which is another pipeline
			mi.mesh = film(parent, Vector3.ZERO, 1.0)
			mi.mesh.custom_aabb = _room(400.0)
		mi.position.x = x
		x += 0.7
	return view
