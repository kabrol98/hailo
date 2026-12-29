extends RefCounted
## Campaign elite modifiers and their effects on nearby enemies.

const Effects = preload("res://scripts/effects.gd")
const Sfx = preload("res://scripts/sfx.gd")
const ProjectileScript = preload("res://scripts/projectile.gd")
const Enemy = preload("res://scripts/enemy/body.gd")


## Makes this enemy an elite with modifier `mod` (a key of Enemy.ELITE_MODS): gold
## veins, a name tag ("Regenerating Trooper"), 3x score; the campaign director
## pays 3x salvage for it and it always drops a pickup. Call it before or
## after the enemy joins the tree. Unknown modifiers are ignored.
static func make_elite(actor: Enemy, mod: String) -> void:
	if actor.elite != "" or not Enemy.ELITE_MODS.has(mod):
		return
	actor.elite = mod
	actor.score_value *= Enemy.ELITE_SCORE
	if actor.visual != null:
		apply_look(actor)


## "Regenerating Trooper"
static func elite_name(actor: Enemy) -> String:
	return "%s %s" % [actor.elite.capitalize(), actor.type.capitalize()]


static func apply_look(actor: Enemy) -> void:
	actor.skin_mat.set_shader_parameter("glow", Enemy.ELITE_GOLD)
	actor.skin_mat.set_shader_parameter("glow_amount", 1.5)
	actor.dark_mat.set_shader_parameter("glow", Enemy.ELITE_GOLD)
	actor.glow_mat.albedo_color = Enemy.ELITE_GOLD * 3.0
	if not actor.model.is_empty() and actor.model.overlay != null:
		(actor.model.overlay as ShaderMaterial).set_shader_parameter("glow", Enemy.ELITE_GOLD)
	if actor.glow_light != null:
		actor.glow_light.light_color = Enemy.ELITE_GOLD
		actor.glow_light.light_energy = 1.0
	if actor.elite == "cloaked":
		actor._cloak_meshes = actor.visual.find_children("*", "GeometryInstance3D", true, false)
		actor._cloak = Enemy.CLOAK_FAR_ALPHA   # starts unseen; fades in up close
		actor._cloak_update(0.0, 1e9)


static func tick(actor: Enemy, delta: float, dist: float) -> void:
	actor._since_hit += delta
	match actor.elite:
		"regenerating":
			if actor._since_hit >= Enemy.REGEN_DELAY and actor.health < actor.max_health:
				actor.health = minf(actor.max_health, actor.health + actor.max_health * Enemy.REGEN_RATE * delta)
		"warden":
			ward(actor, delta)
		"cloaked":
			actor._cloak_update(delta, dist)


## Warden: every ally within Enemy.WARDEN_RANGE m recharges its shield faster while
## the tether to it holds.
static func ward(actor: Enemy, delta: float) -> void:
	actor._warden_t -= delta
	if actor._warden_t <= 0.0:
		actor._warden_t = 0.25
		actor._warded.clear()
		for e in actor.get_tree().get_nodes_in_group("enemy"):
			if e != actor and e.alive and actor.global_position.distance_to((e as Node3D).global_position) <= Enemy.WARDEN_RANGE:
				e.warded_t = 0.5
				actor._warded.append(e)
	if actor._tether_mat == null:
		actor._tether_mat = StandardMaterial3D.new()
		actor._tether_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		actor._tether_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		actor._tether_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		actor._tether_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	actor._tether_mat.albedo_color = Color(Enemy.ELITE_GOLD.r * 2.5, Enemy.ELITE_GOLD.g * 2.5, Enemy.ELITE_GOLD.b * 2.5,
		0.35 + 0.2 * sin(Time.get_ticks_msec() * 0.008))
	var from := actor.global_position + Vector3.UP * actor.height * 0.6
	var n := 0
	for e in actor._warded:
		if not is_instance_valid(e) or not e.alive:
			continue
		if n >= actor._tethers.size():
			var mi := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(0.05, 0.05, 1.0)
			mi.mesh = bm
			mi.material_override = actor._tether_mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.top_level = true
			actor.add_child(mi)
			actor._tethers.append(mi)
		var t: MeshInstance3D = actor._tethers[n]
		var to: Vector3 = (e as Node3D).global_position + Vector3.UP * float(e.height) * 0.6
		t.visible = true
		t.global_position = (from + to) * 0.5
		Effects.safe_look_at(t, to)
		t.scale = Vector3(1.0, 1.0, maxf(from.distance_to(to), 0.05))
		n += 1
	for i in range(n, actor._tethers.size()):
		(actor._tethers[i] as Node3D).visible = false


## Allies a warden is tethered to right now.
static func warded(actor: Enemy) -> Array:
	return actor._warded.filter(func(e): return is_instance_valid(e) and e.alive)


## Cloaked: fades out past Enemy.CLOAK_NEAR m; a shimmer that grows as it moves
## (and a flicker when hit) gives it away.
static func cloak_update(actor: Enemy, delta: float, dist: float) -> void:
	actor._cloak_t += delta
	actor._cloak = move_toward(actor._cloak, Enemy.CLOAK_FAR_ALPHA if dist > Enemy.CLOAK_NEAR else 0.0, delta * 1.5)
	var hv := Vector2(actor.velocity.x, actor.velocity.z).length()
	var shimmer := (0.04 + 0.14 * clampf(hv / maxf(actor.speed, 0.1), 0.0, 1.0)) * (0.5 + 0.5 * sin(actor._cloak_t * 11.0))
	if actor.flash_t > 0.0:
		shimmer += 0.4
	var a := clampf(actor._cloak * (1.0 - shimmer), 0.0, 0.97)
	for m in actor._cloak_meshes:
		if is_instance_valid(m):
			(m as GeometryInstance3D).transparency = a
	if actor.glow_light != null:
		actor.glow_light.visible = actor._cloak < 0.5


## How see-through a cloaked elite is right now (0 = solid).
static func cloak_alpha(actor: Enemy) -> float:
	for m in actor._cloak_meshes:
		if is_instance_valid(m):
			return (m as GeometryInstance3D).transparency
	return 0.0


static func on_death(actor: Enemy) -> void:
	for t in actor._tethers:
		(t as Node3D).visible = false
	actor._warded.clear()
	if actor.elite == "cloaked":
		actor._cloak = 0.0
		for m in actor._cloak_meshes:
			if is_instance_valid(m):
				(m as GeometryInstance3D).transparency = 0.0
	match actor.elite:
		"splitter":
			actor._split.call_deferred()
		"volatile":
			arm_volatile(actor)


## A splitter's offspring: a small, quick stalker with a third of the health
## and nothing to drop. Call before adding it to the tree.
static func shrink(actor: Enemy) -> void:
	actor.minion = true
	actor.max_health *= Enemy.SPLIT_HP
	actor.health = actor.max_health
	actor.radius = 0.3
	actor.height = 0.85
	actor.head_y = 0.55
	actor.speed *= 1.15
	actor.score_value = 20
	actor.weapon_id = ""


static func split(actor: Enemy) -> void:
	var parent := actor.get_parent()
	if parent == null:
		return
	var c := actor.global_position + Vector3.UP * 0.6
	Effects.burst(actor, c, Vector3.UP, Enemy.ELITE_GOLD, 24, 7.0, 0.6, 0.08, 9.8, 180.0, 3.0, Effects.Blast.Look.WET)
	Sfx.play_at(actor, "screech", c, 3.0, 1.7)
	var from := actor.global_position + Vector3.UP * 0.6
	for i in Enemy.SPLIT_COUNT:
		var e = actor.get_script().new()
		e.setup("stalker", actor.wave)
		e.shrink()
		e.player = actor.player
		e.aware = actor.aware
		e.awareness = "combat"
		e.leash = actor.leash
		e.leash_home = actor.leash_home
		var a := TAU * i / Enemy.SPLIT_COUNT + randf() * 0.6
		var out := Vector3(cos(a), 0.0, sin(a))
		# A parent that dies against a wall has less room than this on that side.
		# Past the face of a steep slope is under the ground, which stops nothing
		# from below: the small one would fall out of the world.
		var room: float = _room(actor, from, out, 1.5 + e.radius) - e.radius
		e.post = actor.global_position + out * clampf(room, 0.0, 1.5)
		parent.add_child(e)
		e.global_position = actor.global_position + out * clampf(room, 0.0, 0.9) + Vector3.UP * 0.4
		e.velocity = out * 4.0 + Vector3.UP * 3.0
		e.known_pos = actor.player.global_position if actor.player != null and is_instance_valid(actor.player) else actor.global_position
		if parent.has_method("enemy_spawned"):
			parent.enemy_spawned(e)   # campaign.gd: the director counts it


## How far it is from `from` along `dir` to the first solid thing, up to `reach`.
static func _room(actor: Enemy, from: Vector3, dir: Vector3, reach: float) -> float:
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * reach, 1)
	var hit := actor.get_world_3d().direct_space_state.intersect_ray(q)
	return reach if hit.is_empty() else from.distance_to(hit.position)


static func arm_volatile(actor: Enemy) -> void:
	var at := actor.global_position + Vector3.UP * 0.6
	Effects.fuse(actor, at, Enemy.VOLATILE_FUSE, 1.8)
	Sfx.play_at(actor, "lancer_charge", at, 3.0, 1.7)
	actor.get_tree().create_timer(Enemy.VOLATILE_FUSE, false, true).timeout.connect(actor._volatile_blast.bind(at))


## Reflective: a plasma hit on its shield doesn't land; the bolt comes back
## at whoever fired it.
static func reflect(actor: Enemy, amount: float, from: Vector3, hit_pos) -> String:
	actor.shell_t = 0.4
	Sfx.play_at(actor, "shield_hit", actor.global_position + Vector3.UP, -3.0, 1.5)
	var at: Vector3 = hit_pos if hit_pos is Vector3 else actor.global_position + Vector3.UP * actor.height * 0.6
	var dir := (from + Vector3.UP * 1.1 - at).normalized()
	var p := ProjectileScript.new()
	p.vel = dir * Enemy.REFLECT_SPEED
	p.damage = amount * Enemy.REFLECT_DAMAGE
	p.kind = "plasma"
	p.color = Enemy.ELITE_GOLD
	p.size = 0.1
	p.from_player = false
	p.shooter = actor
	p.source_pos = actor.global_position
	actor.get_parent().add_child(p)
	p.global_position = at + dir * 0.3
	Effects.flash(actor, at, Enemy.ELITE_GOLD, 2.0, 3.0, 0.15)
	if actor.aware:
		actor.alert(from)
	return "hit"
