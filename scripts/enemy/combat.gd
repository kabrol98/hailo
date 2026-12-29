extends RefCounted
## Attack windups, melee, projectiles and lancer beams.

const Contact = preload("res://scripts/contact/contact.gd")
const Effects = preload("res://scripts/effects.gd")
const Sfx = preload("res://scripts/sfx.gd")
const Shot = preload("res://scripts/thorn/shot.gd")
const ProjectileScript = preload("res://scripts/projectile.gd")
const Weapons = preload("res://scripts/weapons.gd")
const Difficulty = preload("res://scripts/difficulty.gd")
const Enemy = preload("res://scripts/enemy/body.gd")


## The distance each kind keeps with a gun other than its standard one.
const KEEP := {
	"stalker": {"maw": Vector2(0.0, 7.0), "quillcaster": Vector2(9.0, 19.0)},
	"trooper": {"maw": Vector2(2.5, 6.5), "quillcaster": Vector2(10.0, 20.0)},
	"bulwark": {"gall_cannon": Vector2(12.0, 38.0), "repeater": Vector2(6.0, 28.0)},
	"lancer": {"gall_cannon": Vector2(20.0, 44.0), "quillcaster": Vector2(12.0, 21.0)},
}
## How it fights with each: seconds of telegraph and rest, shots in one go and
## the gap between them, speed, damage and scatter of a shot.
const STYLE := {
	"quillcaster": {"wind": 0.45, "rest": Vector2(3.4, 4.6), "shots": 7, "gap": 0.08, "speed": 25.0, "damage": 2.5, "spread": 0.085},
	"maw": {"wind": 0.42, "rest": Vector2(1.7, 2.3), "shots": 1, "gap": 0.0, "speed": 44.0, "damage": 4.2, "spread": 0.12},
	"gall_cannon": {"wind": 1.35, "rest": Vector2(3.6, 4.6), "shots": 1, "gap": 0.0, "speed": 18.0, "damage": 38.0, "spread": 0.02},
	"repeater": {"wind": 0.6, "rest": Vector2(2.2, 3.0), "shots": 12, "gap": 0.095, "speed": 34.0, "damage": 4.5, "spread": 0.07},
}
const MAW_REACH := 9.0
## Barbs seek, so nobody looses them from where they can't be shot back at.
const QUILL_REACH := 24.0
## A Lancer hangs out of easy reach, so its volley can't set off the burst by itself.
const LANCER_QUILLS := 4
const MAW_SHARDS := 7


static func slam(actor: Enemy, dist: float) -> void:
	Effects.burst(actor, actor.global_position, Vector3.UP, Color(0.5, 0.4, 0.3), 20, 6.0, 0.6, 0.12, 12.0, 80.0, 0.5)
	Effects.flash(actor, actor.global_position + Vector3.UP, Color(0.4, 1.0, 0.3), 4.0, 6.0, 0.3)
	Sfx.play_at(actor, "melee", actor.global_position, 6.0, 0.6)
	if dist > Enemy.SLAM_REACH or not level_with(actor):
		return
	actor.player.take_damage(35.0 * actor.dmg_mult, "melee", actor.global_position, null)
	if actor.player.has_method("apply_knockback"):
		var kd: Vector3 = (actor.player.global_position - actor.global_position).normalized()
		actor.player.apply_knockback(kd * 9.0 + Vector3.UP * 4.0)


## `dist` is measured flat, so claws and slams also need the player on this
## storey: up to a container's roof (2.6 m), not a floor above or below.
static func level_with(actor: Enemy) -> bool:
	return absf(actor.player.global_position.y - actor.global_position.y) < 3.2


## Existing calls still consume their original pitch draw in simulations.
static func call_out(actor: Enemy, clip: String, level: float, pitch := 1.0, windup := false) -> void:
	var pitch_scale := pitch * randf_range(0.94, 1.06)
	if actor.thorn_audio:
		actor.thorn_audio.call_out(clip, level, pitch_scale, windup)


## The existing cooldown only advances when a shot is possible. Tie the
## warning to that same clock without changing the timing of the attack.
static func advance_attack(actor: Enemy, delta: float) -> void:
	var before := actor.fire_cd
	actor.fire_cd -= delta
	if actor.thorn_audio and before > 0.32 and actor.fire_cd <= 0.32:
		actor.thorn_audio.warn()


## A gun other than the one it was modelled with: a telegraph, then its shots.
static func armed(actor: Enemy, delta: float, dist: float) -> void:
	var style: Dictionary = STYLE[actor.weapon_id]
	if actor.burst_left > 0:
		actor.burst_cd -= delta
		if actor.burst_cd <= 0.0:
			actor.burst_left -= 1
			actor.burst_cd = style.gap
			_loose(actor, style)
		return
	if actor.wind_t > 0.0:
		actor.wind_t -= delta
		if actor.wind_t <= 0.0:
			actor.burst_left = LANCER_QUILLS if actor.type == "lancer" and actor.weapon_id == "quillcaster" else int(style.shots)
			actor.burst_cd = 0.0
		return
	var reach := actor.max_range + 6.0
	if actor.weapon_id == "maw":
		reach = MAW_REACH
	elif actor.weapon_id == "quillcaster":
		reach = minf(reach, QUILL_REACH)
	if actor.lock_range > 0.0:
		reach = minf(reach, actor.lock_range)
	if not actor.los or dist > reach or actor.leaping or actor.state == "retreat":
		return
	if actor.weapon_id == "gall_cannon" and dist < 6.0:
		return   # it would stand in its own blast
	actor.fire_cd -= delta
	if actor.fire_cd > 0.0:
		return
	var rest: Vector2 = style.rest
	actor.fire_cd = randf_range(rest.x, rest.y) * Difficulty.v("fire_delay")
	actor.wind_time = style.wind
	actor.wind_t = style.wind
	actor.leap_cd = maxf(actor.leap_cd, 0.8)
	if actor.thorn_audio:
		actor.thorn_audio.warn()
	Sfx.play_at(actor, actor.weapon_id + "_ready", muzzle(actor), -2.0)


static func _loose(actor: Enemy, style: Dictionary) -> void:
	var id := actor.weapon_id
	var color: Color = Weapons.DEFS[id].color
	var from := muzzle(actor)
	var tn := actor._aim_node()
	var target: Vector3 = tn.global_position + Vector3.UP * (0.7 if id == "gall_cannon" else 1.1)
	target += actor._aim_vel(tn) * from.distance_to(target) / float(style.speed) * 0.5
	var aim := (target - from).normalized()
	for i in MAW_SHARDS if id == "maw" else 1:
		var wide: float = style.spread * Difficulty.v("spread")
		var p := ProjectileScript.new()
		p.vel = (aim + Vector3(randf_range(-wide, wide), randf_range(-wide, wide) * 0.6, randf_range(-wide, wide))).normalized() * float(style.speed)
		p.damage = float(style.damage) * actor.dmg_mult
		p.kind = "plasma"
		p.color = color
		p.shooter = actor
		p.source_pos = actor.global_position
		match id:
			"quillcaster":
				p.look = "quill"
				p.burst = 11.0 * actor.dmg_mult
				p.homing_target = tn
				p.homing = 0.55
				p.life = QUILL_REACH * 1.15 / float(style.speed)
			"maw":
				p.look = "shard"
				p.life = MAW_REACH * 1.25 / float(style.speed)
			"gall_cannon":
				p.look = "orb"
				p.size = 0.30
				p.kind = "explosive"
				p.blast_radius = 3.6
				p.with_light = true
			"repeater":
				p.size = 0.09
		actor.get_parent().add_child(p)
		p.global_position = from
	if id == "maw":
		Shot.splash(actor, from, aim, color, 14, 9.0, 0.22, 0.06)
		Effects.flash(actor, from, color, 4.0, 6.0, 0.14)
	Sfx.play_at(actor, Weapons.DEFS[id].sfx, from, 2.0 if id != "repeater" else -2.0)
	actor._anim_action("shoot", 0.3, 1.6)


## The Stalker's claws up close, and its pounce from a little further.
static func pounce(actor: Enemy, dist: float) -> void:
	if dist < 1.8 and actor.melee_cd <= 0.0 and level_with(actor):
		actor.melee_cd = 1.0
		actor._anim_action("melee", 0.35)
		actor.player.take_damage(18.0 * actor.dmg_mult, "melee", actor.global_position, null)
		Sfx.play_at(actor, "melee", actor.global_position, 0.0)
	elif actor.los and dist > 3.0 and dist < 7.0 and actor.leap_cd <= 0.0 and actor.is_on_floor():
		actor.leap_cd = randf_range(2.5, 4.0)
		var d: Vector3 = (actor.player.global_position - actor.global_position)
		d.y = 0.0
		var lv := d.normalized() * minf(d.length() * 1.6, 13.0)
		actor.velocity = Vector3(lv.x, 5.0, lv.z)
		actor.leaping = true
		actor.leap_t = 0.25
		actor._anim_action("leap", 0.5)
		call_out(actor, "screech", 2.0, 1.4)


## The Bulwark's ground slam: a short telegraphed wind-up (roar + glow), then it
## lands on whoever is still in reach. True while it is busy with that.
static func slamming(actor: Enemy, delta: float, dist: float) -> bool:
	if actor.slam_t > 0.0:
		actor.slam_t -= delta
		if actor.slam_t <= 0.0:
			slam(actor, dist)
		return true
	if dist < Enemy.SLAM_RANGE and actor.melee_cd <= 0.0 and level_with(actor):
		actor.melee_cd = 2.0 + Enemy.SLAM_WINDUP
		actor.slam_t = Enemy.SLAM_WINDUP
		actor.wind_t = 0.0
		actor.burst_left = 0
		actor._anim_action("melee", Enemy.SLAM_WINDUP + 0.55)
		call_out(actor, "roar", 3.0, 1.3, true)
		Effects.flash(actor, actor.global_position + Vector3.UP * 2.2, Color(1.0, 0.45, 0.15), 3.0, 5.0, Enemy.SLAM_WINDUP)
		return true
	return false


static func attack(actor: Enemy, delta: float, dist: float) -> void:
	if actor.weapon_id != "" and actor.weapon_id != Weapons.standard(actor.type):
		if actor.type == "bulwark" and slamming(actor, delta, dist):
			return
		armed(actor, delta, dist)
		if actor.type == "stalker" and actor.wind_t <= 0.0 and actor.burst_left == 0:
			pounce(actor, dist)
		return
	match actor.type:
		"stalker":
			# Spitter shots on the approach, then the pounce
			if actor.los and dist > 4.5 and dist < 26.0 and not actor.leaping:
				actor._advance_attack(delta)
				if actor.fire_cd <= 0.0:
					actor.fire_cd = randf_range(1.6, 2.4) * Difficulty.v("fire_delay")
					actor.spitter_recovery = 0.45
					actor.leap_cd = maxf(actor.leap_cd, 0.8)
					actor._shoot_bolt(Color(1.0, 0.7, 0.15), 5.0, 48.0)
			pounce(actor, dist)
		"trooper":
			if actor.burst_left > 0:
				actor.burst_cd -= delta
				if actor.burst_cd <= 0.0:
					actor.burst_left -= 1
					actor.burst_cd = 0.13
					actor._shoot_bolt()
				return
			if actor.los and dist < actor.max_range + 8.0 and actor.state != "retreat":
				actor._advance_attack(delta)
				if actor.fire_cd <= 0.0:
					actor.fire_cd = randf_range(1.5, 2.5) / minf(actor.dmg_mult, 1.3) * Difficulty.v("fire_delay")
					actor.burst_left = 3 if actor.wave < 6 else 4
					actor.burst_cd = 0.0
		"bulwark":
			if slamming(actor, delta, dist):
				return
			if actor.los and dist > 6.0 and dist < 42.0:
				actor._advance_attack(delta)
				if actor.fire_cd <= 0.0:
					actor.fire_cd = randf_range(2.6, 3.6) * Difficulty.v("fire_delay")
					actor._lob_mortar()
		"lancer":
			if actor.charge_t > 0.0:
				if actor.thorn_audio and actor.charge_t > 0.45 and actor.charge_t - delta <= 0.45:
					actor.thorn_audio.warn()
				actor.charge_t -= delta
				var target: Vector3 = actor._aim_node().global_position + Vector3.UP * 1.2
				# tracking slows in the last moments so the player can dodge
				var track := 10.0 if actor.charge_t > 0.45 else 1.2
				actor.beam_aim = actor.beam_aim.lerp(target, clampf(track * delta, 0.0, 1.0))
				actor._update_beam(actor.charge_t < 0.45)
				if actor.charge_t <= 0.0:
					fire_beam(actor)
				return
			if actor.los and dist < actor.max_range + 10.0 and (actor.lock_range <= 0.0 or dist <= actor.lock_range):
				actor.fire_cd -= delta
				if actor.fire_cd <= 0.0:
					actor.fire_cd = randf_range(4.0, 5.5) * Difficulty.v("fire_delay")
					actor.charge_t = 1.4
					actor._anim_action("charge", 1.4)
					actor.beam_aim = actor._aim_node().global_position + Vector3.UP * 1.2
					actor.beam_root.visible = true
					actor._update_beam(false)
					call_out(actor, "lancer_charge", 2.0, 1.0, true)


static func muzzle(actor: Enemy) -> Vector3:
	if actor.mouth != null:
		return actor.mouth.global_position
	if actor.gun_muzzle != null and is_instance_valid(actor.gun_muzzle) and actor.gun.visible:
		return actor.gun_muzzle.global_position
	if not actor.model.is_empty():
		return actor.global_transform * Vector3(0.3, 1.3, -0.65)
	return actor.global_transform * Vector3(0.38, 1.05, -0.7)


static func shoot_bolt(actor: Enemy, col := Color(1.0, 0.2, 0.75), damage := 6.5, spd := 36.0) -> void:
	var from := muzzle(actor)
	var tn := actor._aim_node()
	var target: Vector3 = tn.global_position + Vector3.UP * 1.1
	var t := from.distance_to(target) / spd
	target += actor._aim_vel(tn) * t * 0.55
	var dir := (target - from).normalized()
	var spread := (0.035 + from.distance_to(target) * 0.0006) * Difficulty.v("spread")
	dir = (dir + Vector3(randf_range(-spread, spread), randf_range(-spread, spread) * 0.6, randf_range(-spread, spread))).normalized()
	var p := ProjectileScript.new()
	p.vel = dir * spd
	p.damage = damage * actor.dmg_mult
	p.kind = "plasma"
	p.color = col
	p.size = 0.09
	p.from_player = false
	p.shooter = actor
	p.source_pos = actor.global_position
	actor.get_parent().add_child(p)
	p.global_position = from
	Sfx.play_at(actor, "enemy_bolt", from, -2.0)
	actor._anim_action("shoot", 0.3, 1.6)


static func lob_mortar(actor: Enemy) -> void:
	var from := muzzle(actor) if actor.gun_muzzle != null and actor.gun.visible else actor.global_transform * Vector3(0, 2.6, 0.4)
	var tn := actor._aim_node()
	var target: Vector3 = tn.global_position + actor._aim_vel(tn) * 0.6
	var g := 14.0
	var tof := clampf(from.distance_to(target) / 14.0, 0.9, 2.4)
	var v := (target - from) / tof + Vector3.UP * 0.5 * g * tof
	var p := ProjectileScript.new()
	p.vel = v
	p.grav = g
	p.damage = 42.0 * actor.dmg_mult
	p.kind = "explosive"
	p.blast_radius = 3.8
	p.color = Color(0.4, 1.0, 0.3)
	p.size = 0.28
	p.stretch = 1.4
	p.with_light = true
	p.life = 6.0
	p.shooter = actor
	p.source_pos = actor.global_position
	actor.get_parent().add_child(p)
	p.global_position = from
	Sfx.play_at(actor, "mortar", from, 3.0)
	actor._anim_action("shoot", 0.5)


static func update_beam(actor: Enemy, locked: bool) -> void:
	var from := actor.beam_root.global_position
	var len := from.distance_to(actor.beam_aim)
	var q := PhysicsRayQueryParameters3D.create(from, from + (actor.beam_aim - from).normalized() * 120.0, ProjectileScript.ENEMY_FIRE_MASK)
	var hit := actor.get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		len = from.distance_to(hit.position)
	Effects.safe_look_at(actor.beam_root, actor.beam_aim)
	actor.beam_root.scale = Vector3(1.0 if not locked else 2.0, 1.0 if not locked else 2.0, maxf(len, 0.1))
	actor.beam_mat.albedo_color = Color(3.0, 0.2, 0.1, 0.35 + 0.4 * absf(sin(Time.get_ticks_msec() * 0.03))) if not locked else Color(4.0, 1.5, 1.0, 0.9)


static func fire_beam(actor: Enemy) -> void:
	actor.beam_root.visible = false
	var from := actor.beam_root.global_position
	var dir := (actor.beam_aim - from).normalized()
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * 120.0, ProjectileScript.ENEMY_FIRE_MASK)
	var hit := actor.get_world_3d().direct_space_state.intersect_ray(q)
	var end := from + dir * 120.0
	if not hit.is_empty():
		end = hit.position
		var c: Object = hit.collider
		if c != null and c.has_method("take_damage"):
			c.take_damage(38.0 * actor.dmg_mult, "plasma", actor.global_position, end)
		end = Contact.impact(actor, from, hit)
		Effects.impact(actor, end, hit.normal, Color(1, 0.3, 0.1))
	Effects.tracer(actor, from, end, Color(1.0, 0.35, 0.2), 0.08)
	Effects.flash(actor, from, Color(1, 0.3, 0.2), 4.0, 6.0, 0.2)
	Sfx.play_at(actor, "lancer_fire", from, 4.0)
	actor._anim_action("shoot", 0.4)
