extends RefCounted
## Hits, shield breaks, death and drops.

const Elites = preload("res://scripts/enemy/elites.gd")
const Effects = preload("res://scripts/effects.gd")
const Sfx = preload("res://scripts/sfx.gd")
const PickupScript = preload("res://scripts/pickup.gd")
const Difficulty = preload("res://scripts/difficulty.gd")
const Enemy = preload("res://scripts/enemy/body.gd")


## `shield_mult` / `health_mult` scale this hit's damage to shields and to
## health (Plasma Rounds); callers that don't pass them get the usual hit.
static func take_damage(actor: Enemy, amount: float, kind: String, from: Vector3, hit_pos = null, shield_mult := 1.0, health_mult := 1.0) -> String:
	if not actor.alive:
		return ""
	if actor.elite == "reflective" and kind == "plasma" and actor.shield > 0.0:
		return Elites.reflect(actor, amount, from, hit_pos)
	actor._since_hit = 0.0
	# a sentry's weak point (counts as a headshot for the hit marker)
	var weak: bool = actor.weak_point != null and hit_pos is Vector3 \
		and (hit_pos as Vector3).distance_to(actor.weak_point.global_position) < Enemy.WEAK_REACH
	if weak:
		amount *= Enemy.WEAK_MULT
	var ms := 1.0
	var mh := 1.0
	match kind:
		"ballistic":
			ms = 0.75
			mh = 1.0
		"plasma":
			ms = 1.9
			mh = 0.7
		"melee":
			ms = 1.2
	ms *= shield_mult
	mh *= health_mult
	var headshot := weak
	if hit_pos is Vector3 and kind == "ballistic" and actor.shield <= 0.0 and actor.type != "sentry":
		if (hit_pos as Vector3).y > actor.global_position.y + actor.head_y - 0.15:
			amount *= 2.5
			headshot = true
	var leftover := amount
	if actor.shield > 0.0:
		var sd := amount * ms
		if sd >= actor.shield:
			leftover = (sd - actor.shield) / ms
			actor.shield = 0.0
			actor._shield_break()
		else:
			actor.shield -= sd
			leftover = 0.0
			actor.shell_t = 0.25
			Sfx.play_at(actor, "shield_hit", actor.global_position + Vector3.UP, -6.0)
	actor.shield_delay = 5.0 if actor.type != "bulwark" else 6.0
	if leftover > 0.0:
		actor.health -= leftover * mh
		actor.flash_t = 0.1
		if actor.anim_lock <= 0.0 and actor.health > 0.0 and randf() < 0.5:
			actor._anim_action("hit", 0.2)
	# react: being shot pulls attention / makes troopers dodge
	if actor.state == "fight" and randf() < 0.3:
		actor.strafe_dir = -actor.strafe_dir
	# aware enemies turn on whoever hurt them (a kill in one shot stays quiet:
	# the shot's own noise is what reaches the squad)
	if actor.aware and actor.health > 0.0:
		actor.alert(from)
	if actor.health <= 0.0:
		actor.headshot_kill = headshot
		actor._die(from)
		return "headshot_kill" if headshot else "kill"
	if headshot:
		Effects.burst(actor, hit_pos, Vector3.UP, Color(1, 0.4, 0.8), 6, 4.0, 0.3, 0.05)
		return "headshot"
	return "hit"


static func shield_break(actor: Enemy) -> void:
	actor.shell_t = 0.6
	Sfx.play_at(actor, "shield_break", actor.global_position + Vector3.UP, 0.0)
	var big := maxf(actor.height / 1.85, 1.0)   # against a trooper
	Effects.burst(actor, actor.global_position + Vector3.UP * actor.height * 0.6, Vector3.UP, Color(0.6, 0.4, 1.0), int(18 * big), 6.0 * big, 0.5, 0.06 * big, 4.0, 180.0)
	if actor.type == "trooper" and randf() < 0.75:
		actor.state = "retreat"
		actor.state_t = randf_range(2.5, 4.0)
		actor.repath_t = 0.0


static func apply_knockback(actor: Enemy, v: Vector3) -> void:
	if actor.type == "sentry":
		return   # rooted
	actor.knock += v * (0.3 if actor.type == "bulwark" else 1.0)


static func die(actor: Enemy, _from: Vector3) -> void:
	actor.alive = false
	if actor.elite != "":
		Elites.on_death(actor)
	actor.remove_from_group("aware")
	if actor.squad != null:
		actor.squad.member_died(actor)
	actor.remove_from_group("enemy")
	actor.remove_from_group("damageable")
	actor.collider.set_deferred("disabled", true)
	if actor.beam_root:
		actor.beam_root.visible = false
	var voice := "enemy_die" if actor.type == "trooper" else "die_" + actor.type
	Sfx.play_at(actor, voice, actor.global_position + Vector3.UP)
	Effects.burst(actor, actor.global_position + Vector3.UP * actor.height * 0.5, Vector3.UP, actor.glow_mat.albedo_color / 3.0, 20, 5.0, 0.7, 0.07, 9.8, 120.0, 3.0,
		Effects.Blast.Look.WET)
	drop(actor)
	actor.died.emit(actor)
	var tw := actor.create_tween()
	tw.set_parallel(true)
	if not actor.model.is_empty() and actor.model.anims.has("death"):
		actor.anim.speed_scale = 1.0
		actor.anim.play(actor.model.anims.death, 0.1)
		actor._cur_anim = actor.model.anims.death
		(actor.model.overlay as ShaderMaterial).set_shader_parameter("glow_amount", 0.25)
		tw.tween_interval(1.9)
	elif not actor.model.is_empty():
		# drone: drops out of the air and rolls
		actor.anim.pause()
		(actor.model.overlay as ShaderMaterial).set_shader_parameter("glow_amount", 0.15)
		tw.tween_property(actor.model.root, "position:y", 0.45, 0.45).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
		tw.tween_property(actor.model.root, "rotation", Vector3(1.1, 0.0, 0.7), 0.45)
		tw.chain().tween_interval(1.2)
	else:
		tw.tween_property(actor.visual, "rotation:x", -PI / 2 * 0.9, 0.5).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
		tw.tween_property(actor.visual, "position:y", -0.2, 0.5)
		tw.chain().tween_interval(1.2)
	tw.chain().tween_property(actor.visual, "position:y", -2.5, 1.0)
	tw.chain().tween_callback(actor.queue_free)
	if actor.shell:
		actor.shell.visible = false


static func drop(actor: Enemy) -> void:
	if actor.minion:
		return
	actor._drop_weapon()
	var r := randf() / Difficulty.v("drops")
	var k := ""
	var bonus := 0.15 if actor.type == "bulwark" else 0.0
	if r < 0.32 + bonus:
		k = "ammo"
	elif r < 0.45 + bonus:
		k = "grenade"
	elif r < 0.55 + bonus * 2.0:
		k = "health"
	if k == "" and actor.elite != "":
		k = "ammo"   # an elite always leaves something
	if k == "":
		return
	var p := PickupScript.new()
	p.kind = k
	actor.get_parent().add_child(p)
	p.global_position = actor.global_position + Vector3.UP * 0.1
