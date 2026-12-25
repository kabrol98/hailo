extends RefCounted
## Visual effects and explosion damage helpers.

const Sfx = preload("res://scripts/sfx.gd")
const Decals = preload("res://scripts/decals.gd")
const Blast = preload("res://scripts/blast/blast.gd")

static var _mat_cache: Dictionary = {}


static func world(node: Node) -> Node3D:
	var w := node.get_tree().get_first_node_in_group("world")
	if w == null:
		w = node.get_tree().current_scene
	return w as Node3D


## The first blast of a fight finds its shaders compiled: blast.gd draws its empty
## pools for a few frames.
static func warm_up(parent: Node) -> void:
	Blast.of(world(parent))
	var mi := MeshInstance3D.new()
	mi.mesh = _strip()
	mi.material_override = _beam
	mi.set_instance_shader_parameter("gone", 1.0)
	mi.custom_aabb = AABB(Vector3.ONE * -2000.0, Vector3.ONE * 4000.0)
	world(parent).add_child(mi)
	var tw := mi.create_tween()
	tw.tween_interval(0.25)
	tw.tween_callback(mi.queue_free)


static func glow_mat(color: Color, energy := 3.0, additive := false) -> StandardMaterial3D:
	var key := "%s|%s|%s" % [color, energy, additive]
	if _mat_cache.has(key):
		return _mat_cache[key]
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(color.r * energy, color.g * energy, color.b * energy, color.a)
	if color.a < 1.0 or additive:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if additive:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_mat_cache[key] = m
	return m


static func safe_look_at(n: Node3D, target: Vector3) -> void:
	var d := target - n.global_position
	if d.length_squared() < 0.0001:
		return
	var up := Vector3.UP if absf(d.normalized().y) < 0.98 else Vector3.RIGHT
	n.look_at(target, up)


static var _beam: ShaderMaterial
static var _beam_mesh: ArrayMesh


## One strip for every tracer and beam. Pre-drawn by warm_up().
static func _strip() -> ArrayMesh:
	if _beam_mesh == null:
		_beam = ShaderMaterial.new()
		_beam.shader = preload("res://scripts/blast/beam.gdshader")
		var rows := 9   # enough for the taper at the gun, which is short
		var at := PackedVector3Array()
		var uv := PackedVector2Array()
		var tri := PackedInt32Array()
		for i in rows:
			var v := pow(float(i) / (rows - 1), 3.0)
			for u in [0.0, 1.0]:
				at.append(Vector3(u - 0.5, 0.0, v))
				uv.append(Vector2(u, v))
			if i > 0:
				var n := i * 2
				tri.append_array([n - 2, n - 1, n, n - 1, n + 1, n])
		var parts := []
		parts.resize(Mesh.ARRAY_MAX)
		parts[Mesh.ARRAY_VERTEX] = at
		parts[Mesh.ARRAY_TEX_UV] = uv
		parts[Mesh.ARRAY_INDEX] = tri
		_beam_mesh = ArrayMesh.new()
		_beam_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, parts)
	return _beam_mesh


static func tracer(node: Node, from: Vector3, to: Vector3, color := Color(1.0, 0.85, 0.5), width := 0.012) -> void:
	# a bullet's starts clear of the flash, a beam at the bore
	if from.distance_to(to) > 3.0 and width < 0.05:
		from = from.move_toward(to, 1.5)
	var length := from.distance_to(to)
	if length < 0.5:
		return
	var mi := MeshInstance3D.new()
	mi.mesh = _strip()
	mi.material_override = _beam
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# the strip is laid out in the shader: tell the culling how far it goes
	mi.custom_aabb = AABB(Vector3(-0.5, -0.5, 0.0), Vector3(1.0, 1.0, length))
	mi.set_instance_shader_parameter("tint", Vector3(color.r, color.g, color.b))
	mi.set_instance_shader_parameter("wide", width)
	mi.set_instance_shader_parameter("reach", length)
	mi.set_instance_shader_parameter("gone", 0.0)
	world(node).add_child(mi)
	mi.global_position = from
	safe_look_at(mi, from * 2.0 - to)   # +Z along the shot
	var tw := mi.create_tween()
	tw.tween_property(mi, "instance_shader_parameters/gone", 1.0, 0.08)
	tw.tween_callback(mi.queue_free)


## `amount` pieces thrown off `pos`. What they are follows from the colour and the
## gravity (Blast.look_of()); `look`, a Blast.Look, says it outright.
static func burst(node: Node, pos: Vector3, normal: Vector3, color: Color, amount := 10, speed := 5.0,
		lifetime := 0.4, size := 0.05, grav := 9.8, spread := 50.0, energy := 3.0, look := -1) -> void:
	# This used to be a CPUParticles3D, which seeds itself from the global stream.
	# Spend the same draw, or every later spawn and shot changes.
	randi()
	Blast.of(world(node)).burst(pos, normal, color, amount, speed, lifetime, size, grav, spread, energy, look, node)


static func smoke(node: Node, pos: Vector3, amount := 14, size := 0.9, lifetime := 1.6) -> void:
	randi()   # see burst()
	Blast.of(world(node)).smoke(pos, amount, size, lifetime)


## Something at `pos` that blows up in `seconds`: fire swells in it.
static func fuse(node: Node, pos: Vector3, seconds: float, wide: float) -> void:
	Blast.of(world(node)).fuse(pos, seconds, wide)


static func flash(node: Node, pos: Vector3, color: Color, energy: float, light_range: float, dur: float) -> void:
	var l := OmniLight3D.new()
	l.light_color = color
	l.light_energy = energy
	l.omni_range = light_range
	l.shadow_enabled = false
	world(node).add_child(l)
	l.global_position = pos
	var tw := l.create_tween()
	tw.tween_property(l, "light_energy", 0.0, dur)
	tw.tween_callback(l.queue_free)


static func impact(node: Node, pos: Vector3, normal: Vector3, color: Color) -> void:
	burst(node, pos + normal * 0.05, normal, color, 8, 5.0, 0.3, 0.04, 9.8, 50.0, 3.0,
		Blast.Look.ARC if color.b > maxf(color.r, color.g) else Blast.Look.SPARK)


## `sac`: the colour of the sac that burst. Without one it was powder or fuel.
static func explode(node: Node, pos: Vector3, radius: float, damage: float, kind: String, source: Node,
		sac := Color.TRANSPARENT) -> void:
	var w := world(node)
	var tree := node.get_tree()
	flash(w, pos + Vector3.UP * 0.6, Color(1.0, 0.6, 0.25), 10.0, radius * 3.0, 0.5)
	for i in 3:
		randi()   # two bursts and a smoke: see burst()
	Sfx.play_at(w, "explosion", pos, 4.0)
	tree.call_group("aware", "hear", pos, 80.0)
	var down := w.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 0.5, pos + Vector3.DOWN * 2.5, 1))
	if not down.is_empty():
		Decals.scorch(w, down.position, radius * 0.6)
	if sac.a > 0.0:
		Blast.of(w).sac(pos, radius, sac, down)
	else:
		Blast.of(w).fire(pos, radius, down)
	# damage
	var space := w.get_world_3d().direct_space_state
	for n in tree.get_nodes_in_group("damageable"):
		if not is_instance_valid(n) or not (n is Node3D):
			continue
		if n.has_method("is_alive") and not n.is_alive():
			continue
		# the player's own blasts spare the player's sentry turret (campaign)
		if n.is_in_group("ally") and source != null and is_instance_valid(source) and source.is_in_group("player"):
			continue
		var center: Vector3 = (n as Node3D).global_position + Vector3.UP * 0.8
		var d := center.distance_to(pos)
		if d > radius + 0.5:
			continue
		# 16: the campaign's shield dome shelters what's inside from blasts
		var q := PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 0.3, center, 1 | 16)
		if n is CollisionObject3D:
			q.exclude = [(n as CollisionObject3D).get_rid()]
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			continue
		var f := clampf(1.0 - d / (radius + 0.5), 0.0, 1.0)
		var dmg := damage * (0.25 + 0.75 * f)
		var res = n.take_damage(dmg, kind, pos, center)
		if source != null and is_instance_valid(source) and n != source and source.has_method("register_hit"):
			source.register_hit(res)
		if n.has_method("apply_knockback"):
			n.apply_knockback((center - pos).normalized() * 9.0 * f)
	var pl := tree.get_first_node_in_group("player")
	if pl != null and pl.has_method("add_shake"):
		pl.add_shake(clampf(1.2 - (pl as Node3D).global_position.distance_to(pos) / (radius * 4.0), 0.0, 1.0))
