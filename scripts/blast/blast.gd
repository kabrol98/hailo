extends Node3D
## The pooled look of every blast, burst and puff of smoke (effects.gd): five
## MultiMeshes, so any number of them is at most five draws. Instances are written once
## and animated in the shaders, the oldest is reused, and nothing is drawn or
## ticked once the last one has gone (as in contact/spray.gd).
##
## There is one Blast in the world, made on first use. It draws nothing from the
## global random stream: effects.gd spends what the particles it replaces took.

const Shaders = preload("res://scripts/shaders.gd")
const Levels = preload("res://scripts/levels.gd")
const Sheet = preload("res://scripts/contact/spray.gd").Sheet

## What the pieces of a burst are.
enum Look { SPARK, WET, ARC, ICE, DIRT, FLAME }
enum Puff { SMOKE, FIRE, MIST, FLASH, EMBER }
const PIECES := 24        # in one instance of bits
const BIG := 20           # a burst of so many boxes is something breaking, not a hit
const NOWHERE := -1000.0  # a floor for what has none
const PULL := 0.45        # metres a body reaches past its collider (bits.gdshader)
const DEEP := 10.0        # and the most that anything is drawn in front of where it is
const BODIES := 4         # the collision layer of enemies
const SLAM := 14          # so much dirt or ice, thrown low, is something heavy coming down

## The most any channel gives off, in linear light: keep.gdshaderinc.
const KEEP := 1.5
const HOT := Color(1.5, 0.58, 0.15)
const SOOT := Color(0.055, 0.047, 0.040)
const SMOKE := Color(0.17, 0.155, 0.14)
const EMBER := Color(1.0, 0.36, 0.06)
## Dust off the ground of each level, and off anything else.
const DUST := {"jungle": Color(0.30, 0.225, 0.15), "desert": Color(0.50, 0.39, 0.25), "arctic": Color(0.72, 0.80, 0.90),
	"city": Color(0.33, 0.31, 0.29), "ship": Color(0.42, 0.38, 0.40)}

static var _here: Node3D

var _now := 0.0
var _warm := 3
var _sheets := {}
var _rng := RandomNumberGenerator.new()


## The one in `world`.
static func of(world: Node) -> Node3D:
	if not is_instance_valid(_here) or _here.get_parent() != world:
		_here = new()
		world.add_child(_here)
	return _here


## What a burst is made of, by what its callers have always said about it: fire
## rises, dull colours are the ground's, warm ones are hot metal, blue ones that
## hang are a shield's and those that fall are ice. All else came out of
## something alive.
static func look_of(color: Color, grav: float) -> Look:
	if grav < 0.0:
		return Look.FLAME
	if maxf(color.r, maxf(color.g, color.b)) <= 0.62:
		return Look.DIRT
	if color.h < 0.16:
		return Look.SPARK
	if color.h > 0.36 and color.h < 0.76:
		if grav > 5.0 and color.h > 0.5 and (color.h < 0.55 or color.s < 0.3):
			return Look.ICE
		return Look.ARC if grav <= 5.0 or color.h > 0.5 else Look.WET
	return Look.WET


func _ready() -> void:
	name = "Blast"
	_rng.seed = 5150
	var card := QuadMesh.new()
	var flat := PlaneMesh.new()
	flat.size = Vector2.ONE
	_sheets = {"splat": Sheet.new(64, flat, preload("res://scripts/blast/splat.gdshader")),
		"puff": Sheet.new(192, card, preload("res://scripts/blast/puff.gdshader")),
		"mist": Sheet.new(96, card, preload("res://scripts/blast/mist.gdshader")),
		"skin": Sheet.new(8, _ball(46, 26), preload("res://scripts/blast/skin.gdshader")),
		"bits": Sheet.new(160, _handful(), preload("res://scripts/blast/bits.gdshader"))}
	var cells := _cells()
	_sheets.splat.mat.set_shader_parameter("cells", cells)
	_sheets.skin.mat.set_shader_parameter("cells", cells)
	var cloud := Shaders.noise_tex(Color.BLACK, Color.WHITE, 0.033, 256, 5)
	_sheets.puff.mat.set_shader_parameter("cloud", cloud)
	_sheets.mist.mat.set_shader_parameter("cloud", cloud)
	var order := 1
	for kind: String in _sheets:
		var sheet: Sheet = _sheets[kind]
		sheet.mat.render_priority = order
		sheet.mat.set_shader_parameter("keep", KEEP)
		sheet.mat.set_shader_parameter("haze", 0.0)
		order += 1
		# The first few frames draw the empty pools, so the pipelines are built
		# while the level loads and not in the first fight.
		sheet.bounds = AABB(Vector3.ONE * -500.0, Vector3.ONE * 1000.0)
		sheet.node.custom_aabb = sheet.bounds
		add_child(sheet.node)


func _process(delta: float) -> void:
	if _warm > 0:
		_warm -= 1
		return
	_now += delta
	var live := false
	for sheet: Sheet in _sheets.values():
		sheet.node.visible = _now < sheet.until
		live = live or sheet.node.visible
		if sheet.node.visible:
			sheet.mat.set_shader_parameter("now", _now)
	set_process(live)


func _put(kind: String, xf: Transform3D, color: Color, custom: Color, spread: float, life: float) -> void:
	var sheet: Sheet = _sheets[kind]
	sheet.put(xf, color, custom, spread, _now + life, _now)
	sheet.node.visible = true
	sheet.mat.set_shader_parameter("now", _now)
	sheet.mat.set_shader_parameter("haze", _haze())
	set_process(true)


## What the air takes of the light of anything, per metre.
func _haze() -> float:
	var env := get_world_3d().environment
	if env == null:
		return 0.0
	return (env.fog_density if env.fog_enabled else 0.0) + (env.volumetric_fog_density if env.volumetric_fog_enabled else 0.0)


# ------------------------------------------------------------------ the pieces

## `amount` pieces thrown from `at` into the cone of `spread` degrees round
## `axis` (below 0: a fan over the ground, that many degrees high). `hot`: how
## much of a drop glows as it leaves, up to 0.4.
func bits(at: Vector3, axis: Vector3, look: Look, color: Color, amount: int, speed: float, life: float, size: float,
		grav: float, spread: float, floor_y := NOWHERE, pull := 0.0, hot := 0.0, wait := 0.0) -> void:
	var tint := _light(color)
	var form := Vector3(deg_to_rad(spread), life, 0.0)
	var reach := speed * life + 0.5 * absf(grav) * life * life + 1.0
	while amount > 0:
		form.z = _rng.randf()
		tint.a = float(mini(amount, PIECES)) / PIECES
		_put("bits", Transform3D(axis, Vector3(speed, size, grav), form, at), tint, Color(_now + wait, look + hot, floor_y, pull), reach, life + wait)
		amount -= PIECES


func puff(at: Vector3, way: Vector3, from: float, to: float, color: Color, life: float, look := Puff.SMOKE, heat := 0.0,
		floor_y := NOWHERE, rise := 0.0, wait := 0.0, sheet := "puff") -> void:
	_put("mist" if look in [Puff.MIST, Puff.FLASH] else sheet, Transform3D(way, Vector3(from, to, _rng.randf_range(-0.8, 0.8)), Vector3(floor_y, _rng.randf(), rise), at),
		color, Color(_now + wait, life, look, heat), way.length() + to + absf(rise), life + wait)


# ------------------------------------------------------------------- the bursts

## A burst as its callers ask for it: `amount` of what were boxes `size` across.
## `who` asks: what goes off all ways inside its body is seen on the outside.
func burst(at: Vector3, normal: Vector3, color: Color, amount: int, speed: float, life: float, size: float, grav: float,
		spread: float, energy: float, look := -1, who: Node = null) -> void:
	var axis := normal.normalized() if normal.length_squared() > 0.01 else Vector3.UP
	if look < 0:
		look = look_of(color, grav)
	var pull := PULL if amount < 18 or spread < 100.0 else _buried(at, who)
	var near := _near(at, pull - PULL)
	match look:
		Look.SPARK, Look.ARC:
			bits(at, axis, look, color, amount * 2, speed * 1.25, life, size, grav, spread, NOWHERE, pull)
			if amount >= BIG:
				# the snap that throws them
				puff(near, Vector3.ZERO, speed * 0.10, speed * 0.22, _light(color), 0.07, Puff.FLASH, 1.0)
			if amount >= BIG and grav >= 12.0:
				# hot metal thrown that hard: a machine that blew up
				_fireball(near, speed * 0.10, NOWHERE)
				bits(near, axis, Look.DIRT, Color(0.13, 0.125, 0.12), 14, speed, life * 1.6, size * 1.6, grav, spread)
		Look.WET:
			grav = maxf(grav, 5.0)
			if amount < BIG:
				bits(at, axis, look, color, amount * 4, speed, life, size, grav, spread, NOWHERE, PULL)
			else:
				_gush(at, axis, color, amount, speed, life, size, grav, spread, pull)
		Look.ICE:
			bits(at, axis, look, color, amount * 3, speed, life, size * (1.9 if amount >= 30 else 1.0), grav, spread, NOWHERE, pull)
			if amount >= BIG:
				# white where it is beaten up off the ice, and out of the air darker than
				# the snow behind it, or it is not seen
				_dust(near, axis, Color(DUST.arctic * 1.35, 0.90) if spread < 100.0 else Color(0.40, 0.53, 0.70, 0.62), amount, speed * life, life, spread, size)
		Look.FLAME:
			bits(at, axis, look, color, amount, speed, life, size, grav, spread, NOWHERE, PULL)
		Look.DIRT:
			bits(at, axis, look, Color(color, 1.0) * clampf(energy, 0.7, 1.0), amount * 2, speed, life, size, maxf(grav, 5.0), spread, NOWHERE, maxf(pull - PULL, 0.0))
			if amount >= 12 and size > 0.05:
				var dust: Color = DUST.get(Levels.current, DUST.city)
				_dust(near, axis, Color(dust.lerp(_light(color) * 1.6, 0.25) * 1.35, 0.95), amount, speed * life, life, spread, size)


## Something big and full of juice comes apart: it goes in jets, no two alike,
## with its skin torn open between them and a mist left hanging.
func _gush(at: Vector3, axis: Vector3, color: Color, amount: int, speed: float, life: float, size: float, grav: float, spread: float, pull: float) -> void:
	# out of a body that deep it comes in gouts
	var grand := clampf(1.0 + (pull - PULL) * 0.75, 1.0, 2.4)
	var tint := _light(color)
	var most := cos(deg_to_rad(spread))
	var jets := ceili(amount * 4.0 / PIECES)
	var side := axis.cross(Vector3.UP if absf(axis.y) < 0.9 else Vector3.RIGHT).normalized()
	for i in jets:
		var up := lerpf(1.0, most, (i + _rng.randf()) / jets)
		var way := axis * up + side.rotated(axis, TAU * i * 0.618 + _rng.randf()) * sqrt(1.0 - up * up)
		bits(at, way, Look.WET, color, PIECES, speed * _rng.randf_range(0.55, 1.25), life, size * grand, grav, _rng.randf_range(16.0, 48.0), NOWHERE, pull)
	# and out past its skin
	var far := clampf(maxf(speed * life * 0.13 * grand, (pull - PULL) * 1.25), 0.35, 3.0)
	if amount >= 30:
		_put("skin", Transform3D(axis * 0.3, Vector3(far, 0.34, _rng.randf()), Vector3(NOWHERE, pull, 0), at), tint, Color(_now, 0.5, 0, 0), far * 2.0, 0.34)
	var near := _near(at, pull - PULL)
	var mist: Array[Array] = []
	for i in clampi(amount / 6, 3, 8):
		var way := Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-0.7, 1), _rng.randf_range(-1, 1)).normalized() * far * _rng.randf_range(0.5, 1.2)
		mist.append([near + way * 0.2, way, far * _rng.randf_range(0.7, 1.2)])
	_far_first(mist)
	for m: Array in mist:
		puff(m[0], m[1], float(m[2]) * 0.4, m[2], Color(tint, 0.50), minf(life, 1.0) * _rng.randf_range(0.6, 0.9), Puff.MIST, 1.0, NOWHERE, -0.2)


## What so much of anything raises when it is thrown `far`: off the ground it runs
## out low along it, and out of the air it hangs where it broke. Under something
## heavy it goes as far as the blow is felt, and stands as high as a man.
func _dust(at: Vector3, axis: Vector3, color: Color, amount: int, far: float, life: float, spread: float, size: float) -> void:
	var low := spread < 100.0 and axis.y > 0.7
	var grand := 1.8 * pow(size / 0.12, 2.0) if low and amount >= SLAM else 1.0
	far *= grand
	var side := axis.cross(Vector3.FORWARD if absf(axis.z) < 0.9 else Vector3.RIGHT).normalized()
	var n := clampi(amount * 2 / 3, 10, 16)
	for i in n:
		var out := side.rotated(axis, TAU * (i + _rng.randf_range(-0.35, 0.35)) / n) + axis * (_rng.randf_range(0.03, 0.22) if low else _rng.randf_range(-0.8, 0.8))
		puff(at, out * far * (_rng.randf_range(0.26, 0.52) if low else _rng.randf_range(0.10, 0.36)), 0.35 * grand, far * _rng.randf_range(0.24, 0.42) * (1.25 if grand > 1.0 else 1.0), color,
			life * _rng.randf_range(0.9, 1.5), Puff.SMOKE, 0.0, NOWHERE, 0.45 * grand if low else 0.0)


func smoke(at: Vector3, amount: int, size: float, life: float) -> void:
	for i in amount * 2 / 3:
		var a := TAU * (i + _rng.randf()) * 0.618
		var out := Vector3(cos(a), 0.0, sin(a)) * _rng.randf_range(0.1, 0.9)
		puff(at + out * size * 0.3, (out * 0.7 + Vector3.UP * _rng.randf_range(0.5, 1.4)) * size, size * 0.8, size * _rng.randf_range(1.7, 2.8),
			Color(SMOKE, 0.80), life * _rng.randf_range(0.85, 1.15), Puff.SMOKE, 0.0, NOWHERE, size * 0.5, _rng.randf_range(0.0, 0.1))


# ------------------------------------------------------------------- the blasts

## A grenade, a barrel, a volatile elite. `ground`: what lies under it, {} for
## nothing near. The dust that runs out along the ground stops where the blast does.
func fire(at: Vector3, radius: float, ground: Dictionary) -> void:
	var floor_y: float = ground.position.y if not ground.is_empty() else NOWHERE
	var dust: Color = DUST.get(Levels.current, DUST.city)
	if not ground.is_empty():
		for i in 16:
			var a := TAU * (i + _rng.randf_range(-0.3, 0.3)) / 16.0
			var wide := radius * _rng.randf_range(0.20, 0.34)
			var way := (Vector3(cos(a), 0.0, sin(a)) * (radius - wide * 0.5)).slide(ground.normal)
			puff(ground.position + Vector3.UP * 0.12, way, 0.5, wide, Color(dust * 1.4, 1.0), _rng.randf_range(0.55, 0.8), Puff.SMOKE, 0.0, NOWHERE, 0.2)
	_fireball(at, 1.0 + radius * 0.17, floor_y)
	puff(at + Vector3.UP * 0.15, Vector3.ZERO, radius * 0.45, radius * 0.8, HOT, 0.05, Puff.FLASH, 1.0)
	bits(at, Vector3.UP, Look.SPARK, EMBER.linear_to_srgb(), 36, radius * 2.0, 0.9, 0.16, 13.0, 85.0, floor_y)
	bits(at, Vector3.UP, Look.DIRT, dust.linear_to_srgb() * 0.7, 26, 9.0, 1.0, 0.14, 16.0, 70.0, floor_y)


## Fire that breaks up, turns to soot and thins to smoke. Two balls of it stay in the
## middle, so that it never opens there, one climbs, three stand round them, no two
## as far out, and two licks get away.
func _fireball(at: Vector3, ball: float, floor_y: float) -> void:
	var turn := _rng.randf() * TAU
	var lobes: Array[Array] = []   # which way round, how steep, how far, how wide, for how long
	for i in 2:
		lobes.append([PI * i, 0.8, _rng.randf_range(0.10, 0.35), _rng.randf_range(1.55, 1.80), _rng.randf_range(0.74, 0.88)])
	lobes.append([_rng.randf() * TAU, _rng.randf_range(0.85, 0.98), _rng.randf_range(0.70, 0.95), _rng.randf_range(1.15, 1.45), _rng.randf_range(0.78, 0.95)])
	for i in 3:
		# the wider it is the further it may go and still be part of the whole
		var wide := _rng.randf_range(1.0, 1.55)
		lobes.append([TAU * (i + _rng.randf_range(-0.24, 0.24)) / 3.0, _rng.randf_range(0.08, 0.60), wide * _rng.randf_range(0.48, 0.66), wide, _rng.randf_range(0.64, 0.84)])
	for i in 2:
		lobes.append([TAU * (i * 0.5 + _rng.randf_range(0.10, 0.24)), _rng.randf_range(0.10, 0.55), _rng.randf_range(0.85, 1.05), _rng.randf_range(0.75, 1.0), _rng.randf_range(0.42, 0.55)])
	var balls: Array[Array] = []
	for l: Array in lobes:
		var up: float = l[1]
		var out: float = sqrt(1.0 - up * up)
		var way := Vector3(cos(turn + l[0]) * out, up, sin(turn + l[0]) * out) * ball * float(l[2])
		balls.append([at + way * 0.25, way, ball * float(l[3]), l[4]])
	_far_first(balls)
	for b: Array in balls:
		puff(b[0], b[1], float(b[2]) * 0.45, b[2], Color(SOOT, 0.95), b[3], Puff.FIRE, _rng.randf_range(1.15, 1.5), floor_y, ball * 0.8)
	for i in 4:
		var a := TAU * i * 0.618
		puff(at + Vector3.UP * ball * 0.5, Vector3(cos(a) * 0.6, _rng.randf_range(0.5, 1.2), sin(a) * 0.6) * ball, ball * 0.7, ball * _rng.randf_range(1.3, 1.9),
			Color(SMOKE * 0.9, 0.34), _rng.randf_range(0.8, 1.2), Puff.SMOKE, 0.95, floor_y, ball * 0.5, 0.26 + 0.07 * i)


## Something about to blow in `seconds`: fire that swells to `wide` in what holds it,
## beats faster and faster, and licks out of it.
func fuse(at: Vector3, seconds: float, wide: float) -> void:
	for i in 4:
		var a := TAU * (i * 0.25 + _rng.randf_range(-0.06, 0.06))
		var way := Vector3(cos(a), _rng.randf_range(-0.5, 0.9), sin(a)) * wide * 0.17
		puff(at + way * 0.4, way, wide * 0.42, wide * _rng.randf_range(0.95, 1.2), Color(SOOT, 0.9), seconds, Puff.EMBER, 1.3)
	for i in 6:
		bits(at, Vector3.UP, Look.FLAME, EMBER.linear_to_srgb(), 3 + i, 1.4 + 0.3 * i, 0.42, 0.10 + 0.012 * i, -2.5, 60.0, NOWHERE, PULL, 0.0, (seconds - 0.25) * sqrt(i / 5.0))


## A spore, a mortar egg or a brood egg.
func sac(at: Vector3, radius: float, color: Color, ground: Dictionary) -> void:
	var floor_y: float = ground.position.y if not ground.is_empty() else NOWHERE
	var off: Vector3 = ground.normal if not ground.is_empty() else Vector3.UP
	var tint := _light(color)
	if not ground.is_empty():
		_splat(ground, Vector3.ZERO, radius * 0.66, tint, 0.75)
		_rain(ground.position, radius, tint)
	puff(at + off * 0.1, Vector3.ZERO, radius * 0.30, radius * 0.52, tint, 0.06, Puff.FLASH, 1.25)
	_put("skin", Transform3D(off, Vector3(radius * 0.36, 0.30, _rng.randf()), Vector3(floor_y, 0, 0), at), tint, Color(_now, 1.5, 0, 0), radius, 0.30)
	var mist: Array[Array] = []
	for i in 7:
		var a := TAU * (i * 0.618 + _rng.randf_range(-0.05, 0.05))
		var way := Vector3(cos(a), _rng.randf_range(0.1, 0.8), sin(a)) * radius * _rng.randf_range(0.14, 0.30)
		mist.append([at + way * 0.2, way, radius * _rng.randf_range(0.26, 0.42)])
	_far_first(mist)
	for m: Array in mist:
		puff(m[0], m[1], float(m[2]) * 0.4, m[2], Color(tint, 0.60), _rng.randf_range(0.35, 0.55), Puff.MIST, 1.0, floor_y, 0.15)
	# a crown thrown up, and a fan that comes down on the edge of the blast
	bits(at, off, Look.WET, color, 96, radius * 2.1, 0.75, 0.15, 14.0, 75.0, floor_y, 0.0, 0.4)
	bits(at, off, Look.WET, color, 48, sqrt(radius * 14.0 / 0.64) * 1.15, 0.6, 0.11, 14.0, -24.0, floor_y)
	for i in 4:
		var a := TAU * i * 0.618
		puff(at + off * 0.2, Vector3(cos(a) * 0.35, _rng.randf_range(0.25, 0.55), sin(a) * 0.35) * radius * 0.4, radius * 0.12, radius * _rng.randf_range(0.26, 0.40),
			Color(SMOKE.lerp(tint, 0.30) * 0.7, 0.20), _rng.randf_range(0.8, 1.1), Puff.SMOKE, 0.95, floor_y, 0.4, 0.20 + 0.05 * i, "mist")


## What it throws furthest comes down in spots on the edge of the blast, each on
## whatever stands there.
func _rain(at: Vector3, radius: float, tint: Color) -> void:
	var space := get_world_3d().direct_space_state
	for i in 17:
		var a := TAU * (i + _rng.randf_range(-0.36, 0.36)) / 17.0
		var out := Vector3(cos(a), 0.0, sin(a))
		var wide := radius * _rng.randf_range(0.06, 0.14)
		var over := at + out * (radius - wide * 1.4)   # its card is that much longer
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(over + Vector3.UP * 1.6, over + Vector3.DOWN * 2.5, 1))
		if not hit.is_empty() and hit.normal.y > 0.4:
			_splat(hit, out, wide, tint, _rng.randf_range(0.45, 0.65), _rng.randf_range(0.12, 0.24))


## Juice on the ground, up to `radius` from the middle, drawn out `along` the way it came.
func _splat(ground: Dictionary, along: Vector3, radius: float, tint: Color, life: float, wait := 0.0) -> void:
	var up: Vector3 = ground.normal
	var side := up.cross(Vector3.FORWARD if absf(up.z) < 0.9 else Vector3.RIGHT)
	if along != Vector3.ZERO:
		side = along.slide(up)
	side = side.normalized()
	_put("splat", Transform3D(side * radius * (2.8 if along != Vector3.ZERO else 2.0), up, side.cross(up) * radius * 2.0, ground.position + up * 0.05), tint,
		Color(_now + wait, life, _rng.randf(), 0.0 if along == Vector3.ZERO else 1.0), radius * 1.5, life + wait)


## A boss breaks in the middle of a body metres across: how far in front of `at` the
## player sees the near side of the body `who` is or is part of. What stands before it
## stays before it, and behind a wall it stays hidden.
func _buried(at: Vector3, who: Node) -> float:
	var camera := get_viewport().get_camera_3d()
	if camera == null or who == null:
		return PULL
	var ray := PhysicsRayQueryParameters3D.create(camera.global_position, at, 1 | BODIES)
	var passed: Array[RID] = []
	for i in 6:
		var hit := get_world_3d().direct_space_state.intersect_ray(ray)
		if hit.is_empty():
			break
		var body: CollisionObject3D = hit.collider
		if body == who or who.is_ancestor_of(body) or body.is_ancestor_of(who):
			return clampf(at.distance_to(hit.position) + PULL, PULL, DEEP)
		if not body.collision_layer & BODIES:
			break
		passed.append(hit.rid)
		ray.exclude = passed
	return PULL


## `pull` metres nearer to the eye on the same line of sight, but never past half way.
func _near(at: Vector3, pull: float) -> Vector3:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return at
	var eye := camera.global_position
	return at.lerp(eye, minf(pull / maxf(at.distance_to(eye), 0.01), 0.5))


## Cards are drawn in the order they are written: the far ones first.
func _far_first(cards: Array[Array]) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var eye := camera.global_position
	cards.sort_custom(func(a: Array, b: Array) -> bool:
		return eye.distance_squared_to(a[0] + a[1]) > eye.distance_squared_to(b[0] + b[1]))


# -------------------------------------------------------------------- the parts

## A colour as the light it gives off.
static func _light(c: Color) -> Color:
	return Color(c.srgb_to_linear(), 1.0)


## Pieces, told apart by UV2.x.
static func _handful() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in PIECES:
		st.set_uv2(Vector2(float(i) / PIECES, 0.0))
		for v: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			st.add_vertex(Vector3(v.x, v.y, 0.0))
	st.index()
	return st.commit()


static func _ball(sides: int, rows: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var at := func(j: int, i: int) -> Vector3:
		var a := PI * j / rows
		var b := TAU * i / sides
		return Vector3(cos(b) * sin(a), cos(a), sin(b) * sin(a))
	for j in rows:
		for i in sides:
			if j > 0:
				for v: Vector3 in [at.call(j, i), at.call(j, i + 1), at.call(j + 1, i)]:
					st.add_vertex(v)
			if j < rows - 1:
				for v: Vector3 in [at.call(j, i + 1), at.call(j + 1, i + 1), at.call(j + 1, i)]:
					st.add_vertex(v)
	st.index()
	return st.commit()


## Cells with strands between them: 0 on a strand, 1 in the middle of a cell.
static func _cells() -> NoiseTexture2D:
	var n := FastNoiseLite.new()
	n.seed = 41
	n.noise_type = FastNoiseLite.TYPE_CELLULAR
	n.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
	n.cellular_jitter = 1.0
	n.fractal_type = FastNoiseLite.FRACTAL_NONE
	n.frequency = 0.028
	n.domain_warp_enabled = true
	n.domain_warp_amplitude = 14.0
	n.domain_warp_frequency = 0.03
	var ramp := Gradient.new()
	ramp.set_color(0, Color.BLACK)
	ramp.set_color(1, Color.WHITE)
	ramp.set_offset(1, 0.5)
	var t := NoiseTexture2D.new()
	t.width = 256
	t.height = 256
	t.seamless = true
	t.generate_mipmaps = true
	t.noise = n
	t.color_ramp = ramp
	return t
