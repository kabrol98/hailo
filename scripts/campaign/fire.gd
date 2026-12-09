extends RefCounted
## Fire for the campaign's incendiary items (design doc "Catalogue"):
##   - ignite(): sets something burning: BURN_TICK s ticks of "fire" damage
##     for a few seconds (the Incinerator's 3 s burn, the incendiary
##     grenade's area). A fresh burn refreshes the time and keeps the hotter
##     rate; burns don't stack.
##   - Area: the incendiary grenade's burning patch (AREA_RADIUS m for
##     AREA_TIME s). Burns enemies, bosses and hive growths standing in it;
##     not the player or a sentry turret.
##   - jet(): the Incinerator's flame particles.
## Wave mode never makes any of these: the Incinerator and the incendiary are
## campaign unlocks.

const Effects = preload("res://scripts/effects.gd")
const Sfx = preload("res://scripts/sfx.gd")

const BURN_TICK := 0.25
const AREA_RADIUS := 4.0
const AREA_TIME := 6.0
const AREA_DPS := 14.0
const AREA_BURN_DPS := 6.0
const AREA_BURN_TIME := 3.0
const COLOR := Color(1.0, 0.45, 0.1)


## Whether `n` is something fire may hurt: alive, damageable, not the player
## or one of the player's deployables.
static func flammable(n: Object) -> bool:
	return Lib.flammable(n)


## Sets `target` burning for `dur` s at `dps`. `source` (the player) gets the
## kill's hit marker.
static func ignite(target: Node, dps: float, dur: float, source: Node = null) -> void:
	Lib.ignite(target, dps, dur, source)


static func burning(target: Node) -> bool:
	return Lib.burning(target)


## Where on `n` to aim fire: its middle.
static func center(n: Node3D) -> Vector3:
	return Lib.center(n)


## The Incinerator's flame: a world-space particle jet, emitting while
## `emitting` is set. Point it with look_at (it sprays down -Z).
static func jet() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = 90
	p.lifetime = 0.42
	p.local_coords = false
	p.emitting = false
	var m := SphereMesh.new()
	m.radius = 0.09
	m.height = 0.18
	m.radial_segments = 6
	m.rings = 3
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color(1.6, 1.0, 0.7, 0.8)
	m.material = mat
	p.mesh = m
	p.direction = Vector3(0, 0, -1)
	p.spread = 11.0
	p.initial_velocity_min = 14.0
	p.initial_velocity_max = 19.0
	p.gravity = Vector3(0, 2.5, 0)
	p.damping_min = 4.0
	p.damping_max = 8.0
	p.scale_amount_min = 0.6
	p.scale_amount_max = 2.6
	var curve := Curve.new()
	curve.add_point(Vector2(0.0, 0.35))
	curve.add_point(Vector2(0.5, 1.0))
	curve.add_point(Vector2(1.0, 1.6))
	p.scale_amount_curve = curve
	var g := Gradient.new()
	g.set_color(0, Color(1.0, 0.85, 0.4, 0.9))
	g.set_color(1, Color(0.5, 0.08, 0.0, 0.0))
	g.add_point(0.35, Color(1.0, 0.45, 0.08, 0.8))
	p.color_ramp = g
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p


## A burn on its parent (an enemy, a boss, a hive growth).
class Burn extends Node3D:
	var dps := 0.0
	var left := 0.0
	var source: Node = null
	var _tick := 0.0
	var _fx := 0.0

	func _physics_process(delta: float) -> void:
		var t := get_parent()
		if left <= 0.0 or not Lib.flammable(t):
			queue_free()
			return
		left -= delta
		_tick += delta
		_fx -= delta
		var at: Vector3 = Lib.center(t as Node3D)
		if _fx <= 0.0:
			_fx = 0.2
			Effects.burst(t, at + Vector3(randf_range(-0.3, 0.3), randf_range(-0.4, 0.4), randf_range(-0.3, 0.3)),
				Vector3.UP, COLOR, 5, 2.5, 0.45, 0.09, -3.0, 25.0)
		if _tick >= BURN_TICK - 0.001:
			_tick -= BURN_TICK
			var from: Vector3 = (source as Node3D).global_position if source is Node3D and is_instance_valid(source) else at
			var res = t.take_damage(dps * BURN_TICK, "fire", from, at)
			if res in ["kill", "headshot_kill"] and is_instance_valid(source) and source.has_method("register_hit"):
				source.register_hit(res)


## The incendiary grenade's burning patch.
class Area extends Node3D:
	var radius := AREA_RADIUS
	var life := AREA_TIME
	var source: Node = null
	var _tick := 0.0
	var _fx := 0.0
	var _light: OmniLight3D
	var _disc: MeshInstance3D

	func _ready() -> void:
		add_to_group("fire_area")
		_disc = MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = radius
		cm.bottom_radius = radius
		cm.height = 0.04
		cm.radial_segments = 24
		cm.rings = 1
		_disc.mesh = cm
		_disc.material_override = Effects.glow_mat(Color(1.0, 0.35, 0.05, 0.35), 1.6, true)
		_disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_disc.position.y = 0.06
		add_child(_disc)
		_light = OmniLight3D.new()
		_light.light_color = COLOR
		_light.light_energy = 3.0
		_light.omni_range = radius * 2.2
		_light.position.y = 1.0
		add_child(_light)

	func _physics_process(delta: float) -> void:
		life -= delta
		if life <= 0.0:
			queue_free()
			return
		var fade := clampf(life / 1.0, 0.0, 1.0)
		_light.light_energy = (2.4 + 0.8 * sin(life * 23.0)) * fade
		_disc.transparency = 1.0 - fade
		_fx -= delta
		if _fx <= 0.0:
			_fx = 0.12
			var a := randf() * TAU
			var r := sqrt(randf()) * radius
			Effects.burst(self, global_position + Vector3(cos(a) * r, 0.1, sin(a) * r), Vector3.UP, COLOR,
				6, 3.5, 0.55, 0.14, -2.0, 18.0)
		_tick += delta
		if _tick < BURN_TICK - 0.001:
			return
		_tick -= BURN_TICK
		for n in get_tree().get_nodes_in_group("damageable"):
			if not Lib.flammable(n):
				continue
			var p: Vector3 = (n as Node3D).global_position
			var d := Vector2(p.x - global_position.x, p.z - global_position.z).length()
			var rad = n.get("radius")
			if d > radius + (float(rad) if rad != null else 0.5) or absf(p.y - global_position.y) > 2.5:
				continue
			var at: Vector3 = Lib.center(n as Node3D)
			var from: Vector3 = (source as Node3D).global_position if source is Node3D and is_instance_valid(source) else global_position
			var res = n.take_damage(AREA_DPS * BURN_TICK, "fire", from, at)
			if res in ["kill", "headshot_kill"] and is_instance_valid(source) and source.has_method("register_hit"):
				source.register_hit(res)
			Lib.ignite(n, AREA_BURN_DPS, AREA_BURN_TIME, source)


## Drops a burning patch on the ground under `pos`.
static func area_at(node: Node, pos: Vector3, source: Node = null) -> Area:
	var a := Area.new()
	a.source = source
	Effects.world(node).add_child(a)
	var q := PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 0.5, pos + Vector3.DOWN * 3.0, 1)
	var hit: Dictionary = node.get_world_3d().direct_space_state.intersect_ray(q)
	a.global_position = hit.position if not hit.is_empty() else pos
	Sfx.play_at(a, "explosion", pos, -2.0, 1.6)
	Effects.flash(a, pos + Vector3.UP, COLOR, 8.0, 10.0, 0.4)
	return a


## The helpers, in a class so Burn and Area can reach them.
class Lib:
	## Whether `n` is something fire may hurt: alive, damageable, not the player
	## or one of the player's deployables.
	static func flammable(n: Object) -> bool:
		if n == null or not is_instance_valid(n) or not (n is Node3D) or not n.has_method("take_damage"):
			return false
		var node := n as Node
		if node.is_in_group("player") or node.is_in_group("ally"):
			return false
		if node.has_method("is_alive"):
			return bool(node.is_alive())
		return node.get("alive") != false


	## Sets `target` burning for `dur` s at `dps`. `source` (the player) gets the
	## kill's hit marker.
	static func ignite(target: Node, dps: float, dur: float, source: Node = null) -> void:
		if not flammable(target) or dur <= 0.0 or dps <= 0.0:
			return
		var b: Burn = target.get_node_or_null(^"Burn") as Burn
		if b == null:
			b = Burn.new()
			b.name = "Burn"
			# burns on even when its target isn't processing (a test dummy)
			b.process_mode = Node.PROCESS_MODE_PAUSABLE
			target.add_child(b)
		b.dps = maxf(b.dps if b.left > 0.0 else 0.0, dps)
		b.left = maxf(b.left, dur)
		b.source = source


	static func burning(target: Node) -> bool:
		if target == null or not is_instance_valid(target):
			return false
		var b := target.get_node_or_null(^"Burn") as Burn
		return b != null and b.left > 0.0


	## Where on `n` to aim fire: its middle.
	static func center(n: Node3D) -> Vector3:
		var h = n.get("height")
		if h != null:
			return n.global_position + Vector3.UP * float(h) * 0.5
		var s = n.get("size")
		if s is float:
			return n.global_position + Vector3.UP * float(s)
		return n.global_position + Vector3.UP * 0.8
