extends Node
## What Effects.burst(), smoke() and explode() draw (scripts/blast/blast.gd): that
## it is where it was asked for, made of the right stuff, in its own colour, a
## handful of draws, and that it takes from the global random stream exactly what
## the particles it replaced took.
##   godot --headless --fixed-fps 60 -- --test=blasttest --level=jungle
## Prints PASS / FAIL per check, then "BLASTTEST DONE: N failure(s)".

const Effects = preload("res://scripts/effects.gd")
const Blast = preload("res://scripts/blast/blast.gd")
const Projectile = preload("res://scripts/projectile.gd")
const Fire = preload("res://scripts/campaign/fire.gd")
const Factory = preload("res://scripts/enemy_factory.gd")

const MAX_DRAWS := 4
## The most a channel may give off, in linear light. Measured on screen, day and
## night: at 1.5 every colour code has kept its hue to 0.02 and about half of the
## saturation it has at 0.5; at 2.5 it is down to a third.
const BLEACHES := 1.5
const GREEN := Color(0.4, 1.0, 0.3)

var main: Node
var fails := 0
var blast: Spy


## Keeps what it is told to draw.
class Spy extends "res://scripts/blast/blast.gd":
	var puts: Array[Dictionary] = []

	func _put(kind: String, xf: Transform3D, color: Color, custom: Color, spread: float, life: float) -> void:
		puts.append({"kind": kind, "at": xf.origin, "xf": xf, "color": color, "custom": custom, "spread": spread, "life": life})
		super(kind, xf, color, custom, spread, life)


## Something that can be hurt.
class Dummy extends Node3D:
	var taken: Array = []

	func take_damage(amount: float, kind: String, from: Vector3, at: Vector3) -> String:
		taken.append([amount, kind, from, at])
		return "hit"


func _ready() -> void:
	_run.call_deferred()


func _check(name: String, ok: bool, detail := "") -> void:
	print("%s  %s%s" % ["PASS" if ok else "FAIL", name, ("  (" + detail + ")") if detail != "" else ""])
	if not ok:
		fails += 1


func _run() -> void:
	main.start_game()
	main.waves.process_mode = Node.PROCESS_MODE_DISABLED
	main.player.global_position = Vector3(0, 400, 0)
	main.player.process_mode = Node.PROCESS_MODE_DISABLED
	for i in 5:
		await get_tree().physics_frame
	_check("the pool is made with the level, not with the first blast", is_instance_valid(Blast._here) and Blast._here.get_parent() == main.world)
	blast = Spy.new()
	main.world.add_child(blast)
	Blast._here = blast
	_places()
	_stuff()
	_colours()
	_fog()
	_named()
	_stream()
	_blasts()
	_fuses()
	_feet()
	await _dying()
	await _inside()
	await _pool()
	await _sacs()
	await _beams()
	print("BLASTTEST DONE: %d failure(s)" % fails)
	main.test_finished(fails)


func _on_ground(x: float, z: float) -> Vector3:
	return Vector3(x, main.arena.height_at(x, z), z)


## How far the furthest thing written since the last look starts from `at`. What
## comes down round a sac is not counted: _blasts() looks at that.
func _off(at: Vector3) -> float:
	var most := 0.0 if not blast.puts.is_empty() else INF
	for p in blast.puts:
		if not _spot(p):
			most = maxf(most, (p.at as Vector3).distance_to(at))
	blast.puts.clear()
	return most


func _spot(p: Dictionary) -> bool:
	return p.kind == "splat" and p.custom.a > 0.5


## The looks of the bits written since the last look, each once.
func _looks() -> String:
	var got: PackedStringArray = []
	for p in blast.puts:
		var look: String = Blast.Look.keys()[floori(p.custom.g)] if p.kind == "bits" else ""
		if look != "" and look not in got:
			got.append(look)
	blast.puts.clear()
	return ", ".join(got)


## The particles this replaced were added to the world and moved afterwards, and
## so all of them flew at the centre of the map.
func _places() -> void:
	var at := _on_ground(8, -40) + Vector3.UP
	blast.puts.clear()
	for look: String in Blast.Look:
		for amount: int in [5, 24, 120]:
			Effects.burst(main.player, at, Vector3.UP, Color.WHITE, amount, 6.0, 0.6, 0.1, 9.8, 120.0, 3.0, Blast.Look[look])
			var off := _off(at)
			_check("%d pieces of %s start where they were asked for" % [amount, look], off < 0.9, "%.2f m off" % off)
	Effects.impact(main.player, at, Vector3.RIGHT, Color(1.0, 0.7, 0.3))
	_check("so do the sparks of a hit", _off(at) < 0.1)
	Effects.smoke(main.player, at)
	_check("and smoke", _off(at) < 0.5)
	Effects.explode(main.player, at, 7.0, 0.0, "explosive", null)
	var fire := _off(at)
	Effects.explode(main.player, at, 3.8, 0.0, "explosive", null, GREEN)
	var sac := _off(at)
	_check("and a blast", fire < 1.8 and sac < 1.8, "%.2f and %.2f m off" % [fire, sac])
	# what is written is in the world's space
	var moved: Array[String] = []
	var unseen: Array[String] = []
	for kind: String in blast._sheets:
		var node: MultiMeshInstance3D = blast._sheets[kind].node
		if not node.global_transform.is_equal_approx(Transform3D()):
			moved.append(kind)
		if not node.custom_aabb.has_point(at):
			unseen.append(kind)
	_check("nothing moves the pools", moved.is_empty(), str(moved))
	_check("and they are not culled there", unseen.is_empty(), str(unseen))


## What the callers have always passed says what a burst is made of.
func _stuff() -> void:
	var said := {
		"a round on armour": [Color(1.0, 0.7, 0.3), 9.8, Blast.Look.SPARK], "a boss's plate": [Color(1.0, 0.9, 0.6), 9.8, Blast.Look.SPARK],
		"a turret dying": [Color(1.0, 0.5, 0.2), 12.0, Blast.Look.SPARK], "a headshot": [Color(1, 0.4, 0.8), 9.8, Blast.Look.WET],
		"a hive pod": [Color(0.5, 1.0, 0.3), 9.8, Blast.Look.WET], "a boss's flesh": [Color(1.0, 0.35, 0.6), 9.8, Blast.Look.WET],
		"the heart": [Color(1.0, 0.5, 0.85), 4.0, Blast.Look.WET], "a brood sac": [Color(0.7, 1.0, 0.3), 9.8, Blast.Look.WET],
		"a trooper's shield": [Color(0.6, 0.4, 1.0), 4.0, Blast.Look.ARC],
		"an EMP": [Color(0.4, 0.7, 1.0), 2.0, Blast.Look.ARC], "the shatter core": [Color(0.6, 0.85, 1.0), 2.0, Blast.Look.ARC],
		"a sensor pulse": [Color(0.4, 1.0, 0.6), 0.0, Blast.Look.ARC], "Rime's slam": [Color(0.8, 0.9, 1.0), 14.0, Blast.Look.ICE],
		"Rime's hide": [Color(0.8, 0.95, 1.0), 9.8, Blast.Look.ICE], "a Colossus stomp": [Color(0.3, 0.26, 0.24), 12.0, Blast.Look.DIRT],
		"a stalker's claws": [Color(0.19, 0.12, 0.062), 9.8, Blast.Look.DIRT], "masonry": [Color(0.5, 0.47, 0.42), 2.0, Blast.Look.DIRT],
		"a burning enemy": [Fire.COLOR, -3.0, Blast.Look.FLAME]}
	for what: String in said:
		var got := Blast.look_of(said[what][0], said[what][1])
		_check("%s throws %s" % [what, Blast.Look.keys()[said[what][2]]], got == said[what][2], Blast.Look.keys()[got])
	blast.puts.clear()
	for hit: Array in [["a round", Color(1.0, 0.7, 0.3), "SPARK"], ["an enemy's beam", Color(1, 0.3, 0.1), "SPARK"], ["the Railgun", Color(0.35, 0.85, 1.0), "ARC"]]:
		Effects.impact(main.player, Vector3(0, 300, 0), Vector3.UP, hit[1])
		var got := _looks()
		_check("%s strikes %s off a wall" % [hit[0], hit[2]], got == hit[2], got)


## A burst says what was hit by its colour, and the tone mapper bleaches one that
## is pushed too far.
func _colours() -> void:
	blast.puts.clear()
	for color: Color in [Color(1.0, 0.2, 0.75), Color(1.0, 0.7, 0.15), Color(1.0, 0.62, 0.12), Color(1.0, 0.75, 0.2), GREEN, Color(0.75, 1.0, 0.25),
			Color(0.5, 0.9, 1.0), Color(1.0, 0.5, 0.85), Color(0.6, 0.4, 1.0)]:
		for look: int in [Blast.Look.WET, Blast.Look.SPARK, Blast.Look.ARC]:
			Effects.burst(main.player, Vector3(0, 300, 0), Vector3.UP, color, 40, 6.0, 0.6, 0.1, 9.8, 180.0, 3.0, look)
		Effects.explode(main.player, Vector3(0, 300, 0), 3.8, 0.0, "explosive", null, color)
		var worst := 0.0
		var most := 0.0
		for p in blast.puts:
			var c: Color = p.color
			var smoke: bool = p.kind == "mist" and int(p.custom.b) == Blast.Puff.SMOKE
			if not smoke:
				worst = maxf(worst, absf(wrapf(c.linear_to_srgb().h - color.h, -0.5, 0.5)))
			most = maxf(most, maxf(c.r, maxf(c.g, c.b)))
		_check("%s stays what it is" % color.to_html(false), worst < 0.01 and most <= 1.0, "hue %.3f off, %.2f at most" % [worst, most])
		blast.puts.clear()
	Effects.explode(main.player, Vector3(0, 300, 0), 7.0, 0.0, "explosive", null)
	var hot := 0.0
	for p in blast.puts:
		hot = maxf(hot, maxf(p.color.r, maxf(p.color.g, p.color.b)))
	Effects.fuse(main.player, Vector3(0, 300, 0), 0.6, 1.8)
	for p in blast.puts:
		hot = maxf(hot, maxf(p.color.r, maxf(p.color.g, p.color.b)))
	_check("fire is not told to be white", hot <= Blast.KEEP, "%.2f" % hot)
	# and whatever a shader makes of it is held back before it goes out
	_check("nothing glows past what the tone mapper keeps", Blast.KEEP <= BLEACHES, "%.2f" % Blast.KEEP)
	var loose: Array[String] = []
	for kind: String in blast._sheets:
		var mat: ShaderMaterial = blast._sheets[kind].mat
		var code := _source(mat.shader)
		if mat.get_shader_parameter("keep") != Blast.KEEP:
			loose.append(kind + " has no limit")
		var glow := "EMISSION" if "EMISSION =" in code else "ALBEDO"
		for line in RegEx.create_from_string("(?m)^\\s*%s = .*$" % glow).search_all(code):
			if not "kept(" in line.get_string():
				loose.append("%s: %s" % [kind, line.get_string().strip_edges()])
		if RegEx.create_from_string("return light\\*min\\(1\\.0,keep/max\\(").search(code) == null:
			loose.append(kind + " does nothing with it")
	_check("and every shader holds its light to it", loose.is_empty(), str(loose))


## The engine lays its fog over all of a thin card alike, and it comes out a flat pale
## cutout. These take none, and thin with the distance instead.
func _fog() -> void:
	var wrong: Array[String] = []
	for kind: String in blast._sheets:
		var mat: ShaderMaterial = blast._sheets[kind].mat
		if not "fog_disabled" in mat.shader.code:
			wrong.append(kind + " takes the engine's fog")
		if _source(mat.shader).count("through(") < 2:
			wrong.append(kind + " shows as well from afar")
		Effects.explode(main.player, Vector3(0, 300, 0), 5.0, 0.0, "explosive", null, GREEN)
		Effects.explode(main.player, Vector3(0, 300, 0), 5.0, 0.0, "explosive", null)
		var haze: float = mat.get_shader_parameter("haze")
		if kind != "splat" and not (haze > 0.001 and haze < 0.1):
			wrong.append("%s is told of a haze of %.4f" % [kind, haze])
	_check("a haze thins them, and draws no outline", wrong.is_empty(), str(wrong))
	blast.puts.clear()


## Setting a parameter a shader hasn't got does nothing, in silence.
func _named() -> void:
	var lost: Array[String] = []
	var bare: Array[String] = []
	for kind: String in blast._sheets:
		var mat: ShaderMaterial = blast._sheets[kind].mat
		var code := _source(mat.shader)
		for id: String in ["now", "keep", "haze", "cells", "cloud"]:
			var asked := RegEx.create_from_string("(?m)^uniform \\w+ %s\\b" % id).search(code) != null
			if mat.get_shader_parameter(id) != null and not asked:
				lost.append(kind + "." + id)
			if asked and mat.get_shader_parameter(id) == null:
				bare.append(kind + "." + id)
	_check("the shaders are told only what they ask for", lost.is_empty(), str(lost))
	_check("and all of it", bare.is_empty(), str(bare))


func _source(shader: Shader) -> String:
	var code := shader.code
	for found in RegEx.create_from_string("#include \"(.*)\"").search_all(code):
		code += (load(found.get_string(1)) as ShaderInclude).code
		for deeper in RegEx.create_from_string("#include \"(.*)\"").search_all((load(found.get_string(1)) as ShaderInclude).code):
			code += (load(deeper.get_string(1)) as ShaderInclude).code
	return code


## Every spawn and aim after a burst comes off the global stream it used to draw on.
func _stream() -> void:
	seed(77)
	var next: Array[int] = []
	for i in 9:
		next.append(randi())
	var spent := func(what: String, draws: int) -> void:
		var got := randi()
		_check("%s: %d from the random stream" % [what, draws], got == next[draws], "taken: %d" % next.find(got))
		seed(77)
	var at := _on_ground(8, -40) + Vector3.UP
	seed(77)
	for look: String in Blast.Look:
		Effects.burst(main.player, at, Vector3.UP, Color.WHITE, 120, 6.0, 0.6, 0.25, 9.8, 120.0, 3.0, Blast.Look[look])
		spent.call("a burst of " + look, 1)
	Effects.impact(main.player, at, Vector3.UP, Color.RED)
	spent.call("a hit", 1)
	Effects.smoke(main.player, at)
	spent.call("smoke", 1)
	Effects.flash(main.player, at, Color.WHITE, 1.0, 2.0, 0.1)
	spent.call("a flash of light", 0)
	Effects.fuse(main.player, at, 0.6, 1.8)
	spent.call("a fuse", 0)
	for sac: Color in [Color.TRANSPARENT, GREEN]:
		var what := "a sac" if sac.a > 0.0 else "a blast"
		Effects.explode(main.player, Vector3(8, 300, -40), 7.0, 0.0, "explosive", null, sac)
		spent.call(what + " in the air", 6)
		Effects.explode(main.player, at, 7.0, 0.0, "explosive", null, sac)
		spent.call(what + " with its scorch", 7)
	var second: Node3D = Blast.new()
	main.world.add_child(second)
	spent.call("the pool itself", 0)
	second.free()


func _blasts() -> void:
	var at := _on_ground(8, -40) + Vector3.UP * 0.2
	for sac: bool in [false, true]:
		var what := "a sac" if sac else "a grenade"
		blast.puts.clear()
		var lights: int = main.world.find_children("*", "OmniLight3D", false, false).size()
		Effects.explode(main.player, at, 5.0, 0.0, "explosive", null, GREEN if sac else Color.TRANSPARENT)
		var used := {}
		var longest := 0.0
		var flash := 0.0
		for p in blast.puts:
			used[p.kind] = true
			longest = maxf(longest, p.life)
			if p.kind == "mist" and int(p.custom.b) == Blast.Puff.FLASH:
				flash = maxf(flash, p.life)
		_check("%s is cheap" % what, used.size() <= MAX_DRAWS, "%d draws" % used.size())
		_check("%s lights up once" % what, main.world.find_children("*", "OmniLight3D", false, false).size() - lights == 1)
		_check("%s flashes for a few frames and is over fast" % what, flash > 0.0 and flash <= 0.067 and longest <= 1.7, "%.3f s, %.2f s" % [flash, longest])
		_check("%s tells its own kind" % what, used.has("skin") == sac)
		# the dust runs out as far as the blast hurts, and the last drops come down there
		var far := 0.0
		var ways := {}
		var lost := 0.0
		for p in blast.puts:
			var form: Basis = (p.xf as Transform3D).basis
			if _spot(p):
				var off := Vector2(p.at.x - at.x, p.at.z - at.z)
				far = maxf(far, off.length() + form.x.length() * 0.5)
				ways[posmod(roundi(off.angle() / TAU * 8.0), 8)] = true
				lost = maxf(lost, absf(p.at.y - main.arena.height_at(p.at.x, p.at.z)))
			elif not sac and _dust(p):
				far = maxf(far, form.x.length() + form.y.y * 0.5)
				ways[posmod(roundi(Vector2(form.x.x, form.x.z).angle() / TAU * 8.0), 8)] = true
		_check("%s shows how far it reaches, all round" % what, far > 4.5 and far < 5.05 and ways.size() == 8, "%.2f m, %d ways of 8" % [far, ways.size()])
		_check("%s leaves nothing in the air" % what, lost < 0.4, "%.2f m off the ground" % lost)
	for sac: Color in [Color.TRANSPARENT, GREEN]:
		blast.puts.clear()
		Effects.explode(main.player, Vector3(0, 300, 0), 5.0, 0.0, "explosive", null, sac)
		_check("%s in the air marks no ground" % ("a sac" if sac.a > 0.0 else "a grenade"),
			blast.puts.filter(func(p: Dictionary) -> bool: return p.kind == "splat" or (sac.a == 0.0 and _dust(p))).is_empty())
	# the look decides nothing
	var hurt: Array = []
	for sac: Color in [Color.TRANSPARENT, GREEN]:
		var d := Dummy.new()
		d.add_to_group("damageable")
		main.world.add_child(d)
		d.global_position = Vector3(2, 299, 0)
		Effects.explode(main.player, Vector3(0, 300, 0), 5.0, 100.0, "explosive", null, sac)
		hurt.append(d.taken)
		d.free()
	_check("and both do the same harm", hurt[0].size() == 1 and hurt[0] == hurt[1], str(hurt))
	# full at the middle, a quarter at the edge, which is half a metre past the radius
	var share := 1.0 - Vector3(2, 299.8, 0).distance_to(Vector3(0, 300, 0)) / 5.5
	_check("as much as ever", hurt[0].size() == 1 and is_equal_approx(hurt[0][0][0], 100.0 * (0.25 + 0.75 * share)))


## Dust along the ground is there from the first; the smoke of a blast comes later.
func _dust(p: Dictionary) -> bool:
	return p.kind == "puff" and int(p.custom.b) == Blast.Puff.SMOKE and p.custom.r <= blast._now


## A volatile elite swells for as long as its fuse burns, where it fell.
func _fuses() -> void:
	var at := Vector3(3, 300, 2)
	blast.puts.clear()
	var nodes: int = main.world.get_child_count()
	Effects.fuse(main.player, at, 0.6, 1.8)
	var used := {}
	var wide := 0.0
	var ends := INF
	var late := 0.0
	for p in blast.puts:
		used[p.kind] = true
		late = maxf(late, p.life)
		if p.kind == "puff":
			wide = maxf(wide, (p.xf as Transform3D).basis.y.y)
			ends = minf(ends, p.life)
			_check("a fuse is not smoke yet", int(p.custom.b) == Blast.Puff.EMBER)
	_check("it burns until the blast", ends >= 0.6 and late < 0.85, "%.2f to %.2f s" % [ends, late])
	_check("as wide as it was asked to", absf(wide - 1.8) < 0.4, "%.2f m" % wide)
	_check("and is cheap", used.size() <= MAX_DRAWS and main.world.get_child_count() == nodes)
	_check("in its place", _off(at) < 0.4)


## What comes down hard raises dust as far as it is felt, the Colossus's foot most.
func _feet() -> void:
	var far := {}
	for who: Array in [["a stalker's claws", 12, 4.0, 0.5, 0.06], ["the bulwark", 20, 6.0, 0.6, 0.12], ["the Colossus", 14, 6.0, 0.7, 0.14]]:
		blast.puts.clear()
		Effects.burst(main.player, Vector3(0, 300, 0), Vector3.UP, Color(0.3, 0.26, 0.24), who[1], who[2], who[3], who[4], 12.0, 80.0)
		far[who[0]] = 0.0
		for p in blast.puts:
			if p.kind == "puff":
				far[who[0]] = maxf(far[who[0]], (p.xf as Transform3D).basis.x.length() + (p.xf as Transform3D).basis.y.y * 0.5)
	_check("the heavier the foot the wider the dust", far["a stalker's claws"] < 2.0 and far["the bulwark"] > 3.5 and far["the Colossus"] > 5.5, str(far))
	blast.puts.clear()


## Whatever colour it glows in, what dies was alive: it bleeds, and throws no sparks.
func _dying() -> void:
	for kind: String in ["stalker", "trooper", "bulwark", "lancer", "howler", "sentry"]:
		var e: Node3D = Factory.create(kind, 1)
		e.player = main.player
		e.position = _on_ground(4, -30)
		main.world.add_child(e)
		await get_tree().physics_frame
		e.shield = 0.0
		blast.puts.clear()
		e.take_damage(1e6, "ballistic", e.global_position + Vector3.BACK * 5.0)
		var got := _looks()
		_check("a %s bleeds" % kind, got == "WET", got)
		e.free()


## A boss breaks in the middle of a body metres across. The player sees that on its
## near side, on the same line of sight, and not at all through a wall.
func _inside() -> void:
	var eye := main.get_viewport().get_camera_3d().global_position
	var at := eye + Vector3.DOWN * 30.0
	var solid := func(layer: int, where: Vector3, tall := 6.0) -> StaticBody3D:
		var b := StaticBody3D.new()
		b.collision_layer = layer
		var shape := CollisionShape3D.new()
		shape.shape = BoxShape3D.new()
		(shape.shape as BoxShape3D).size = Vector3(12, tall, 12)
		b.add_child(shape)
		main.world.add_child(b)
		b.global_position = where
		return b
	var pulled := func(amount: int, who: Node) -> float:
		blast.puts.clear()
		Effects.burst(who, at, Vector3.UP, Color(1.0, 0.45, 0.75), amount, 9.0, 1.0, 0.12, 9.8, 180.0)
		var most := 0.0
		for p in blast.puts:
			if p.kind == "bits":
				most = maxf(most, p.custom.a if (p.at as Vector3).is_equal_approx(at) else INF)
		return most
	_check("a burst in the open is drawn where it is", is_equal_approx(pulled.call(50, main.player), Blast.PULL))
	var body: StaticBody3D = solid.call(4, at)
	var part := Node3D.new()
	body.add_child(part)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var near: float = pulled.call(50, body)
	_check("one inside a boss shows on its near side", near > 3.0 and near < 4.0, "%.2f m nearer" % near)
	var aside := 0.0
	for p in blast.puts:
		if p.kind == "mist":
			aside = maxf(aside, Vector2(p.at.x - at.x, p.at.z - at.z).length())
	_check("in the same place on the screen", aside < 1.0, "%.2f m aside" % aside)
	_check("and so does what a part of it asks for", is_equal_approx(pulled.call(50, part), near))
	_check("a hit on it does not", is_equal_approx(pulled.call(6, body), Blast.PULL))
	_check("nor does what bursts there and is not the boss", is_equal_approx(pulled.call(50, main.player), Blast.PULL))
	var other: StaticBody3D = solid.call(4, at + Vector3.UP * 10.0, 2.0)
	await get_tree().physics_frame
	await get_tree().physics_frame
	_check("whoever stands in front stays in front", is_equal_approx(pulled.call(50, body), near), "%.2f m nearer" % pulled.call(50, body))
	var wall: StaticBody3D = solid.call(1, at + Vector3.UP * 16.0, 2.0)
	await get_tree().physics_frame
	await get_tree().physics_frame
	_check("and nothing shows through a wall", is_equal_approx(pulled.call(50, body), Blast.PULL))
	for b: Node in [body, other, wall]:
		b.free()
	# a hive's pod is on the walls' own layer
	var pod: StaticBody3D = solid.call(1, at)
	await get_tree().physics_frame
	await get_tree().physics_frame
	near = pulled.call(50, pod)
	_check("a hive's pod shows on its near side too", near > 3.0 and near < 4.0, "%.2f m nearer" % near)
	pod.free()


## One pool for everything, drawn once at the start so that the shaders are
## compiled, and out of the way when nothing is left of what it drew.
func _pool() -> void:
	var fresh: Node3D = Blast.new()
	main.world.add_child(fresh)
	var warm := 0
	for sheet: Blast.Sheet in fresh._sheets.values():
		warm += int(sheet.node.visible and sheet.node.custom_aabb.get_longest_axis_size() > 900.0)
	_check("a new pool is drawn before it is needed", warm == fresh._sheets.size() and fresh.is_processing(), "%d of %d" % [warm, fresh._sheets.size()])
	for i in 6:
		await get_tree().process_frame
	_check("and then waits", not fresh.is_processing() and not fresh._sheets.bits.node.visible)
	fresh.free()
	for i in 150:
		await get_tree().process_frame
	var idle: int = main.world.get_child_count()
	for i in 200:
		Effects.burst(main.player, Vector3(i, 300, 0), Vector3.UP, GREEN, 5, 4.0, 0.3, 0.06)
	_check("two hundred hits add nothing to the world", main.world.get_child_count() == idle, "%d nodes" % (main.world.get_child_count() - idle))
	_check("and are drawn", blast.is_processing() and blast._sheets.bits.node.visible)
	for i in 40:
		await get_tree().process_frame
	_check("until they are gone", not blast.is_processing() and not blast._sheets.bits.node.visible)
	Effects.burst(main.player, Vector3(5, 300, 0), Vector3.UP, GREEN, 5, 4.0, 0.3, 0.06)
	var box: AABB = blast._sheets.bits.node.custom_aabb
	_check("what is not in sight costs nothing", box.has_point(Vector3(5, 300, 0)) and box.get_longest_axis_size() < 20.0, str(box))


## A shot with a blast bursts in its own colour, whichever way it ends.
func _sacs() -> void:
	for how: String in ["on the ground", "of its fuse", "of age, in the air"]:
		blast.puts.clear()
		var p := Projectile.new()
		p.color = GREEN
		p.size = 0.28
		p.vel = Vector3(0, -20, 0)
		p.blast_radius = 3.0
		p.from_player = how == "of its fuse"
		p.sticky = p.from_player
		p.fuse = 0.3 if p.from_player else p.fuse
		var at := _on_ground(0, -19)
		if how == "of age, in the air":
			at.y += 200.0
			p.vel = Vector3.RIGHT
			p.life = 0.2
		main.world.add_child(p)
		p.global_position = at + Vector3.UP * (2.0 if p.vel.y < 0.0 else 0.0)
		for i in 90:
			await get_tree().physics_frame
			if not is_instance_valid(p) or p.is_queued_for_deletion():
				break
		var skins: Array = blast.puts.filter(func(q: Dictionary) -> bool: return q.kind == "skin")
		var hue := absf((skins[0].color as Color).linear_to_srgb().h - GREEN.h) if skins.size() == 1 else 1.0
		_check("a sac that goes off %s bursts green, there" % how, hue < 0.01 and _off(at) < 1.6)


## Tracers and beams: one shared strip that lies along the shot, takes no random
## number and is gone in a moment.
func _beams() -> void:
	var from: Vector3 = main.player.global_position
	var to := from + Vector3(3, -5, 40)
	var had: Array = main.world.get_children()
	seed(5)
	Effects.tracer(main, from, to)
	Effects.tracer(main, from, to, Color(0.75, 0.35, 1.0), 0.12)
	var after := randi()
	seed(5)
	_check("a beam takes nothing from the random stream", after == randi())
	var drawn: Array = main.world.get_children().filter(func(n): return n not in had)
	_check("a beam is one node on a shared mesh and material", drawn.size() == 2 and drawn[0].mesh == drawn[1].mesh
		and drawn[0].material_override == drawn[1].material_override)
	var beam: MeshInstance3D = drawn[1]
	var reach: float = beam.get_instance_shader_parameter("reach")
	_check("a beam runs from the bore to what it hit", beam.global_position.is_equal_approx(from)
		and (beam.global_basis.z * reach + beam.global_position).distance_to(to) < 0.01)
	for i in 20:
		await get_tree().process_frame
	_check("beams are cleared away", not drawn.any(func(n): return is_instance_valid(n)))
