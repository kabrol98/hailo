extends Node3D
## The Hulk's hazards (design doc "Biome hazards": acid pools, membrane
## gates; route planning is the counterplay). hazards.gd makes one when the
## zone script has membrane_gates() or acid_pools().
##
## - Acid pools ([centre, radius]): the player standing in one burns,
##   ACID_DPS a second. The Thorn don't mind it. Drawn as glowing green
##   fluid in shallow dips the zone script leaves for them.
## - Membrane gates: a living membrane across a pass or corridor. The zone
##   builds its body before the navmesh bakes, so a closed gate blocks
##   movement, sight and pathing. Each gate is fed by pylons nearby (some on
##   the far side): when the last one falls the membrane tears and the gate
##   opens for good. Opening adds navigation links across it on every
##   enemy-size map (the navmesh was baked with it shut). A `sealed` gate's
##   pylons are shielded until something unseals it (the finale, when it
##   opens). Open gates are saved in campaign.flags["gates.<zone>"].
##
## - What waits behind a gate (its `behind` list) charges out when it opens:
##   enemies made then, in combat, handed to the director like a pod's. Nothing
##   stands behind a closed gate, so no enemy is ever shut in with no way to
##   the player; an opened gate loaded from the save has nobody left behind it.
##
## Spec (zone script's membrane_gates()):
##   {id, title, at: Vector3, yaw (0: the membrane spans x), half_w,
##    pylons: [Vector3], sealed: bool, behind: [[type, Vector3]],
##    optional: bool (a shortcut: the autotest bot leaves its pylons alone
##    and walks the long way round)}
## The zone script keeps the built bodies in arena.gates[id].

signal gate_opened(id: String)

const Effects = preload("res://scripts/effects.gd")
const EnemyFactory = preload("res://scripts/enemy_factory.gd")
const Sfx = preload("res://scripts/sfx.gd")

const ACID_DPS := 12.0
const ACID_COL := Color(0.55, 1.0, 0.12)
const PYLON_HP := 450.0
const TEAR_TIME := 1.4
## Links across an opened gate: from this far out on each side, snapped to
## the navmesh's edge (no further than LINK_SNAP).
const LINK_REACH := 1.0
const LINK_SNAP := 3.0
## The bot shoots a gate's pylons from this close (Pylon.bot_reach).
const BOT_REACH := 35.0

var campaign: Node
var arena: Node
## [{at (ground at the centre), r, top, surface}]
var pools: Array = []
## id -> {spec, open: bool, pylons: [Pylon], beams: [Node3D], links: [], sealed: bool}
var gates := {}
var _pending_links: Array = []
var _in_acid := false
var _told := false
var _t := 0.0


func setup() -> void:
	arena = campaign.arena
	var opened: Array = campaign.flags.get(_flag_key(), [])
	if arena.has_method("acid_pools"):
		for spec in arena.acid_pools():
			var c: Vector3 = spec[0]
			var at := Vector3(c.x, arena.height_at(c.x, c.z), c.z)
			var pt := {"at": at, "r": float(spec[1]), "top": at.y + 1.4}
			pools.append(pt)
			_draw_acid(pt)
	if arena.has_method("membrane_gates"):
		for spec in arena.membrane_gates():
			var id := str(spec.id)
			var g := {"spec": spec, "open": false, "pylons": [], "beams": [], "links": [], "sealed": bool(spec.get("sealed", false))}
			gates[id] = g
			if opened.has(id):
				open(id, true)
			else:
				_grow_pylons(id)
	print("Membranes: %d gates (%d open), %d acid pools" % [gates.size(), gates.values().filter(func(g): return g.open).size(), pools.size()])


func _flag_key() -> String:
	return "gates." + str(campaign.zone)


func is_open(id: String) -> bool:
	return gates.has(id) and bool(gates[id].open)


func pylons_left(id: String) -> int:
	if not gates.has(id):
		return 0
	return (gates[id].pylons as Array).filter(func(p): return is_instance_valid(p) and p.alive).size()


func live_pylons(id: String) -> Array:
	if not gates.has(id):
		return []
	return (gates[id].pylons as Array).filter(func(p): return is_instance_valid(p) and p.alive)


## Drop a sealed gate's shields: its pylons can be shot.
func unseal(id: String) -> void:
	if not gates.has(id) or not gates[id].sealed:
		return
	gates[id].sealed = false
	for p in live_pylons(id):
		p.set_shielded(false)
	print("GATE %s unsealed" % id)


# ---------------------------------------------------------------- acid

## Whether `p` stands in acid.
func in_acid(p: Vector3) -> bool:
	for pt in pools:
		if p.y < pt.top and Vector2(p.x - pt.at.x, p.z - pt.at.z).length() < pt.r:
			return true
	return false


func _physics_process(delta: float) -> void:
	_t -= delta
	if _t > 0.0:
		return
	_t = 0.25
	_make_links()
	var player: Node3D = campaign.player
	if player == null or not is_instance_valid(player) or not player.is_alive():
		_in_acid = false
		return
	var now := in_acid(player.global_position)
	if now:
		player.take_damage(ACID_DPS * 0.25, "acid", player.global_position + Vector3.DOWN)
		if not _told:
			_told = true
			player.notify("ACID  ·  it burns: find a way round")
	_in_acid = now


# A disk at the centre elevation can vanish beneath a bank well inside
# the burn radius. A film above the same terrain triangles covers the entire
# dip. UV.y allows the shader to clip steep faces above the damage ceiling.
func _acid_film(pt: Dictionary) -> ArrayMesh:
	var at: Vector3 = pt.at
	var r: float = pt.r
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for z in range(floori(at.z-r), ceili(at.z+r)):
		for x in range(floori(at.x-r), ceili(at.x+r)):
			for d: Vector2i in [Vector2i.ZERO, Vector2i.RIGHT, Vector2i.DOWN,
					Vector2i.RIGHT, Vector2i.ONE, Vector2i.DOWN]:
				var h: float = arena.height_at(x+d.x, z+d.y)
				var liquid := clampf(at.y + 0.15 - h, 0.022, 0.15)
				st.set_uv(Vector2(liquid, h - float(pt.top)))
				st.add_vertex(Vector3(x+d.x, h+liquid, z+d.y) - at)
	st.index()
	st.generate_normals()
	return st.commit()


func _draw_acid(pt: Dictionary) -> void:
	var r: float = pt.r
	var at: Vector3 = pt.at
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://scripts/environment/acid.gdshader")
	mat.set_shader_parameter("tint", ACID_COL)
	mat.set_shader_parameter("radius", r)
	mat.set_shader_parameter("froth", load("res://assets/environment/froth.png"))
	var mi := MeshInstance3D.new()
	mi.mesh = _acid_film(pt)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.name = "Acid"
	add_child(mi)
	mi.global_position = at
	pt.surface = mi
	var b := CPUParticles3D.new()
	b.name = "AcidBubbles"
	b.amount = clampi(int(r * 2.0), 8, 24)
	b.lifetime = 1.6
	b.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	b.emission_sphere_radius = r * 0.7
	b.direction = Vector3.UP
	b.spread = 10.0
	b.gravity = Vector3.ZERO
	b.initial_velocity_min = 0.1
	b.initial_velocity_max = 0.4
	b.scale_amount_min = 0.5
	b.scale_amount_max = 1.2
	var sm := SphereMesh.new()
	sm.radius = 0.08
	sm.height = 0.16
	sm.radial_segments = 6
	sm.rings = 3
	var bm := StandardMaterial3D.new()
	bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.albedo_color = Color(1.2, 2.0, 0.4)
	sm.material = bm
	b.mesh = sm
	b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	b.visibility_range_end = 80.0
	b.position = Vector3(at.x, at.y + 0.1, at.z)
	add_child(b)
	var l := OmniLight3D.new()
	l.light_color = ACID_COL
	l.light_energy = 0.9
	l.omni_range = r * 1.6
	l.omni_attenuation = 1.6
	l.distance_fade_enabled = true
	l.distance_fade_begin = 70.0
	l.distance_fade_length = 15.0
	add_child(l)
	l.global_position = Vector3(at.x, at.y + 1.2, at.z)


# ---------------------------------------------------------------- gates

func _grow_pylons(id: String) -> void:
	var g: Dictionary = gates[id]
	var spec: Dictionary = g.spec
	var top: Vector3 = spec.at + Vector3.UP * 8.0
	for p in spec.pylons:
		var py := Pylon.new()
		py.max_health = PYLON_HP * (1.0 + 0.15 * (int(campaign.tier) - 1))
		py.bot_target = not bool(spec.get("optional", false))
		py.bot_reach = BOT_REACH
		py.name = "Pylon_%s_%d" % [id, (g.pylons as Array).size()]
		add_child(py)
		py.global_position = Vector3(p.x, arena.height_at(p.x, p.z) - 0.1, p.z)
		py.set_shielded(g.sealed)
		py.destroyed.connect(_on_pylon_destroyed.bind(id))
		g.pylons.append(py)
		# a vein from the pylon's bulb to the membrane it feeds
		var from: Vector3 = py.global_position + Vector3.UP * 2.8
		var gat: Vector3 = spec.at
		var to := Vector3(gat.x, arena.height_at(gat.x, gat.z) + 7.0, gat.z)
		to += (from - to).normalized() * 1.0
		var beam := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.09
		cm.bottom_radius = 0.09
		cm.height = 1.0
		cm.radial_segments = 6
		cm.rings = 1
		beam.mesh = cm
		beam.material_override = Effects.glow_mat(Color(1.0, 0.25, 0.75), 2.5)
		beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(beam)
		var y := (to - from)
		var x := y.cross(Vector3.UP if absf(y.normalized().y) < 0.9 else Vector3.RIGHT).normalized()
		beam.global_transform = Transform3D(Basis(x, y, x.cross(y).normalized()), (from + to) * 0.5)
		g.beams.append(beam)
		py.set_meta(&"beam", beam)


func _on_pylon_destroyed(py: Node, id: String) -> void:
	var beam = py.get_meta(&"beam", null)
	if beam != null and is_instance_valid(beam):
		beam.queue_free()
	var left := pylons_left(id)
	print("GATE %s pylon down, %d left" % [id, left])
	if left == 0:
		open(id)
	elif campaign.player != null and is_instance_valid(campaign.player):
		campaign.player.notify("PYLON DOWN  ·  %d more feeding the %s" % [left, str(gates[id].spec.get("title", "gate")).to_lower()])


## Tear the membrane open: no collider, a navigation link across it on each
## enemy-size map, saved. `loading`: from the save (no effects).
func open(id: String, loading := false) -> void:
	if not gates.has(id) or gates[id].open:
		return
	var g: Dictionary = gates[id]
	g.open = true
	for py in g.pylons:
		if is_instance_valid(py):
			py.queue_free()
	for bm in g.beams:
		if is_instance_valid(bm):
			bm.queue_free()
	g.pylons = []
	g.beams = []
	var built: Dictionary = arena.gates.get(id, {}) if arena.get("gates") is Dictionary else {}
	var body = built.get("body")   # untyped: freed already if another opened it
	if body != null and is_instance_valid(body):
		for c in body.get_children():
			if c is CollisionShape3D:
				(c as CollisionShape3D).set_deferred("disabled", true)
		if loading:
			body.queue_free()
		else:
			var tw: Tween = body.create_tween()
			tw.tween_property(body, "scale", Vector3(1.0, 0.03, 1.0), TEAR_TIME).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			tw.tween_callback(body.queue_free)
	_pending_links.append(id)
	var opened: Array = campaign.flags.get(_flag_key(), [])
	if not opened.has(id):
		opened.append(id)
	campaign.flags[_flag_key()] = opened
	if not loading:
		var at: Vector3 = g.spec.at
		var c := Vector3(at.x, arena.height_at(at.x, at.z) + 3.0, at.z)
		Effects.burst(self, c, Vector3.UP, Color(1.0, 0.3, 0.75), 60, 10.0, 1.2, 0.14, 9.8, 180.0)
		Sfx.play_at(self, "roar", c, 8.0, 0.7)
		Sfx.play_at(self, "shield_break", c, 6.0, 0.5)
		if campaign.player != null and is_instance_valid(campaign.player):
			campaign.player.notify("%s TORN OPEN" % str(g.spec.get("title", "gate")).to_upper())
		_release(id)
		campaign.save()
	print("GATE %s OPEN%s" % [id, " (saved)" if loading else ""])
	gate_opened.emit(id)


## What waited behind the gate comes for the player.
func _release(id: String) -> void:
	var player: Node3D = campaign.player
	var n := 0
	for m in gates[id].spec.get("behind", []):
		var p: Vector3 = m[1]
		var at := Vector3(p.x, arena.height_at(p.x, p.z), p.z)
		var e := EnemyFactory.create(str(m[0]), 1 + (int(campaign.tier) - 1) * 2)
		e.player = player
		e.aware = true
		e.awareness = "combat"
		e.leash = 80.0
		e.leash_home = at
		e.post = at
		get_parent().add_child(e)
		e.agent.link_reached.connect(_cross_gate.bind(e))
		e.global_position = at + Vector3.UP * 0.3
		e.known_pos = player.global_position if player != null and is_instance_valid(player) else gates[id].spec.at
		campaign.enemy_spawned(e)
		n += 1
	if n > 0:
		print("GATE %s: %d charge out" % [id, n])


## While crossing the unbaked strip a repath can snap to the near bank
## and send a slow, charging lancer back to the link entrance. Keep its
## existing route long enough to reach the far half of the crossing.
func _cross_gate(_details: Dictionary, e: Node) -> void:
	e.repath_t = maxf(e.repath_t, 4.0)


## Links across opened gates, once the navigation maps have synced.
func _make_links() -> void:
	if _pending_links.is_empty():
		return
	for m in arena.nav_maps:
		if NavigationServer3D.map_get_iteration_id(m.map) == 0:
			return
	for id in _pending_links:
		var spec: Dictionary = gates[id].spec
		var at: Vector3 = spec.at
		var b := Basis(Vector3.UP, float(spec.yaw))
		var hw: float = spec.half_w
		var n := 1 if hw < 8.0 else 3
		for m in arena.nav_maps:
			for i in n:
				var off: float = 0.0 if n == 1 else lerpf(-hw * 0.45, hw * 0.45, i / float(n - 1))
				var a: Vector3 = at + b * Vector3(off, 0, LINK_REACH)
				var c: Vector3 = at + b * Vector3(off, 0, -LINK_REACH)
				a.y = arena.height_at(a.x, a.z)
				c.y = arena.height_at(c.x, c.z)
				# snapped to the edges of the cut: a long link has an enemy
				# repathing halfway across it walk back to its start
				var pa := NavigationServer3D.map_get_closest_point(m.map, a)
				var pc := NavigationServer3D.map_get_closest_point(m.map, c)
				var fwd: Vector3 = b * Vector3(0, 0, 1)
				if _flat(pa, a) > LINK_SNAP or _flat(pc, c) > LINK_SNAP or (pa - at).dot(fwd) < 0.3 or (pc - at).dot(fwd) > -0.3:
					continue
				var link := NavigationLink3D.new()
				link.name = "Link_%s_%d" % [id, i]
				link.bidirectional = true
				link.set_navigation_map(m.map)
				link.start_position = pa
				link.end_position = pc
				add_child(link)
				gates[id].links.append(link)
	_pending_links.clear()


static func _flat(p: Vector3, q: Vector3) -> float:
	return Vector2(p.x - q.x, p.z - q.z).length()


# ---------------------------------------------------------------- pylons

## A gland of chitin with a glowing bulb that feeds a membrane gate. Takes
## damage like a hive growth (the bot shoots it, "hive_part"); a shielded one
## (a sealed gate) shrugs it off.
class Pylon extends StaticBody3D:
	signal damaged(amount: float, hp: float)
	signal destroyed(p: Node)
	const Fx = preload("res://scripts/effects.gd")
	const Snd = preload("res://scripts/sfx.gd")
	const Sh = preload("res://scripts/shaders.gd")
	## Where the bot aims: the bulb, this far up.
	var size := 2.8
	## In the "hive_part" group (the bot shoots it) when unshielded.
	var bot_target := true
	## Over 0: only while the player is this close (the bot walks the path
	## up to a gate rather than plinking at it down the corridor).
	var bot_reach := 0.0
	var max_health := 500.0
	var health := 500.0
	var alive := true
	var shielded := false
	var _bulb: StandardMaterial3D
	var _shield: MeshInstance3D
	var _flash := 0.0
	var _spark_cd := 0.0
	var _t := 0.0
	var _reach_cd := 0.0

	func _ready() -> void:
		add_to_group("pylon")
		collision_layer = 4   # shots and the player hit it; enemies walk past
		collision_mask = 0
		health = max_health
		_t = randf() * TAU
		var cs := CollisionShape3D.new()
		var sh := CylinderShape3D.new()
		sh.radius = 0.75
		sh.height = 3.6
		cs.shape = sh
		cs.position.y = 1.8
		add_child(cs)
		var skin := Sh.enemy_skin(Color(0.16, 0.08, 0.12), Color(1.0, 0.25, 0.7), 0.6)
		var stalk := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.28
		cm.bottom_radius = 0.8
		cm.height = 2.6
		cm.radial_segments = 10
		stalk.mesh = cm
		stalk.material_override = skin
		stalk.position.y = 1.3
		add_child(stalk)
		for i in 3:
			var claw := MeshInstance3D.new()
			var cc := CylinderMesh.new()
			cc.top_radius = 0.0
			cc.bottom_radius = 0.16
			cc.height = 1.4
			cc.radial_segments = 5
			claw.mesh = cc
			claw.material_override = skin
			var a := TAU * i / 3.0
			claw.position = Vector3(cos(a) * 0.45, 3.0, sin(a) * 0.45)
			claw.rotation = Vector3(sin(a) * 0.5, 0, -cos(a) * 0.5)
			add_child(claw)
		_bulb = StandardMaterial3D.new()
		_bulb.albedo_color = Color(0.5, 0.1, 0.3)
		_bulb.emission_enabled = true
		_bulb.emission = Color(1.0, 0.3, 0.8)
		_bulb.emission_energy_multiplier = 2.5
		_bulb.roughness = 0.2
		var bulb := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.6
		sm.height = 1.3
		sm.radial_segments = 14
		sm.rings = 7
		bulb.mesh = sm
		bulb.material_override = _bulb
		bulb.position.y = size
		add_child(bulb)
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.3, 0.8)
		l.light_energy = 1.2
		l.omni_range = 6.0
		l.position.y = size + 0.3
		l.distance_fade_enabled = true
		l.distance_fade_begin = 60.0
		l.distance_fade_length = 15.0
		add_child(l)
		_shield = MeshInstance3D.new()
		var ss := SphereMesh.new()
		ss.radius = 1.7
		ss.height = 4.6
		ss.radial_segments = 20
		ss.rings = 10
		_shield.mesh = ss
		var smat := StandardMaterial3D.new()
		smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		smat.albedo_color = Color(0.5, 0.8, 1.0, 0.18)
		smat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_shield.material_override = smat
		_shield.position.y = 2.0
		_shield.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_shield)
		set_shielded(shielded)

	func set_shielded(on: bool) -> void:
		shielded = on
		if _shield != null:
			_shield.visible = on
		if on:
			if is_in_group("hive_part"):
				remove_from_group("hive_part")
			add_to_group("damageable")
		else:
			add_to_group("damageable")
			if bot_target and bot_reach <= 0.0:
				add_to_group("hive_part")   # the bot shoots it

	func is_alive() -> bool:
		return alive

	func _process(delta: float) -> void:
		if not alive:
			return
		_t += delta
		_flash = maxf(_flash - delta, 0.0)
		_spark_cd -= delta
		if bot_reach > 0.0 and bot_target and not shielded:
			_reach_cd -= delta
			if _reach_cd <= 0.0:
				_reach_cd = 0.5
				var pl := get_tree().get_first_node_in_group("player") as Node3D
				var near := pl != null and pl.global_position.distance_to(global_position) < bot_reach
				if near and not is_in_group("hive_part"):
					add_to_group("hive_part")
				elif not near and is_in_group("hive_part"):
					remove_from_group("hive_part")
		var beat := pow(maxf(sin(_t * 3.0), 0.0), 5.0)
		_bulb.emission_energy_multiplier = 2.0 + beat * 2.5 + (6.0 if _flash > 0.0 else 0.0)

	func take_damage(amount: float, _kind: String, _from: Vector3, hit_pos = null) -> String:
		if not alive:
			return ""
		var at: Vector3 = hit_pos if hit_pos is Vector3 else global_position + Vector3.UP * size
		if shielded:
			if _spark_cd <= 0.0:
				_spark_cd = 0.15
				Fx.burst(self, at, Vector3.UP, Color(0.6, 0.85, 1.0), 6, 5.0, 0.25, 0.04)
				Snd.play_at(self, "shield_hit", at, -6.0, 0.8)
			return "armour"
		damaged.emit(amount, health)
		health -= amount
		_flash = 0.08
		Fx.burst(self, at, Vector3.UP, Color(1.0, 0.3, 0.75), 4, 4.0, 0.3, 0.06)
		if health > 0.0:
			return "hit"
		alive = false
		remove_from_group("damageable")
		remove_from_group("hive_part")
		var c := global_position + Vector3.UP * size
		Fx.burst(self, c, Vector3.UP, Color(1.0, 0.3, 0.75), 30, 8.0, 0.8, 0.1, 12.0, 180.0)
		Fx.flash(self, c, Color(1.0, 0.35, 0.8), 6.0, 12.0, 0.4)
		Snd.play_at(self, "shield_break", c, 4.0, 0.7)
		destroyed.emit(self)
		queue_free()
		return "kill"
