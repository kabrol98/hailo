extends RefCounted
## The player's weapon handling: firing (hitscan, bolts, the Spitter's charged
## shot, lobs, beams), ammo / battery / heat, reloading and switching, picking
## up and dropping weapons, frag grenades and melee. Weapon stats are in
## weapons.gd. The campaign's own modes (the Incinerator's flame, the
## Railgun's piercing slug, the Mauler's spin-up, the Hive Lance's chain and
## Plasma Rounds' shield multiplier) only run for weapons that carry them.
##
## The loadout itself (weapons, current, reloading, grenades, ...) stays on the
## player, where the HUD and tests read it; this works on it through `player`.
## player.gd calls update_interact(), update() and update_aim_probe() each
## physics frame.

const Effects = preload("res://scripts/effects.gd")
const Sfx = preload("res://scripts/sfx.gd")
const Shot = preload("res://scripts/thorn/shot.gd")
const ProjectileScript = preload("res://scripts/projectile.gd")
const GrenadeScript = preload("res://scripts/grenade.gd")
const Decals = preload("res://scripts/decals.gd")
const Gamepad = preload("res://scripts/gamepad.gd")
const Weapons = preload("res://scripts/weapons.gd")
const WeaponPickup = preload("res://scripts/weapon_pickup.gd")
const Fire = preload("res://scripts/campaign/fire.gd")
const Contact = preload("res://scripts/contact/contact.gd")

var player: CharacterBody3D
var fire_cd := 0.0
var grenade_cd := 0.0
var melee_cd := 0.0
## Rounds still to come from this pull of a "burst" gun, and when.
var _burst := 0
var _burst_t := 0.0
## The reload sound while it lasts, so a weapon switch can cut it short.
var _reload_clip: AudioStreamPlayer
## The Incinerator's flame particles (made on its first shot) and how long
## they keep spraying.
var _jet: CPUParticles3D
var _jet_t := 0.0
var _flame_snd := 0.0


func _init(p: CharacterBody3D) -> void:
	player = p


func select_weapon(i: int, instant := false) -> void:
	if i >= player.weapons.size() or (i == player.current and not instant):
		return
	if player.current >= 0 and player.current < player.weapons.size():
		player.weapons[player.current].charge = 0.0
		player.weapons[player.current].charging = false
	_burst = 0
	player.current = i
	if player.reloading > 0.0 and is_instance_valid(_reload_clip):
		_reload_clip.queue_free()
	player.reloading = 0.0
	player.viewmodel.show_slot(i)
	if not instant:
		player.switching = 0.45
		Sfx.play_ui(player, "switch", -4.0)


## Rebuilds the viewmodels after picking up or dropping a weapon.
func refresh_viewmodels() -> void:
	player.current = clampi(player.current, 0, player.weapons.size() - 1)
	player.viewmodel.refresh(player.weapons, player.current)


# ---------------------------------------------------------------- weapons

func update(delta: float) -> void:
	fire_cd -= delta
	grenade_cd -= delta
	melee_cd -= delta
	for i in player.weapons.size():
		_cool(player.weapons[i], delta, i == player.current)
	var w: Dictionary = player.weapons[player.current]
	if w.id == "arc_caster":
		player.viewmodel.set_heat(w.heat)
	if player.reloading > 0.0:
		player.reloading -= delta
		if player.reloading <= 0.0 and Weapons.uses_mag(w):
			var need: int = w.mag - w.ammo
			var take: int = mini(need, w.reserve)
			w.ammo += take
			w.reserve -= take
	if player.switching > 0.0:
		player.switching -= delta
	player.aiming = player.in_aim and player.switching <= 0.0 and player.reloading <= 0.0
	var target_fov: float = w.zoom * player.base_fov / player.BASE_FOV if player.aiming else player.base_fov
	player.camera.fov = lerpf(player.camera.fov, target_fov, 14.0 * delta)
	if player.in_select >= 0:
		select_weapon(player.in_select)
	elif player.in_switch and player.weapons.size() > 1:
		select_weapon(1 - player.current)
	if player.in_interact and player.interact_target != null and is_instance_valid(player.interact_target):
		take(player.interact_target)
	w = player.weapons[player.current]
	if player.in_reload and Weapons.uses_mag(w) and player.reloading <= 0.0 and w.ammo < w.mag and w.reserve > 0:
		_start_reload()
	if player.in_grenade and player.grenades > 0 and grenade_cd <= 0.0 and player.switching <= 0.0:
		_throw_grenade()
	if player.in_melee and melee_cd <= 0.0:
		_melee()
	if _jet != null:
		_update_jet(delta)
	var ready: bool = fire_cd <= 0.0 and player.reloading <= 0.0 and player.switching <= 0.0 and melee_cd < 0.35
	var in_fire: bool = player.in_fire
	var in_fire_just: bool = player.in_fire_just
	if _burst > 0:
		_burst_t -= delta
		if _burst_t <= 0.0:
			_burst = _burst - 1 if _has_shot(w) and player.reloading <= 0.0 else 0
			_burst_t += float(w.get("burst_gap", 0.0))
			if _burst > 0:
				_fire(w)
	match w.mode:
		"charge_bolt":
			# tap: quick bolt; keep holding: charge a heavy shot, fired on release
			if in_fire_just and ready and _has_shot(w):
				_fire(w)
				w.charging = true
				w.charge = 0.0
			elif in_fire and w.get("charging", false):
				var before: float = w.charge
				w.charge += delta
				if before < 0.2 and w.charge >= 0.2:
					Sfx.play_ui(player, "shield_charge", -8.0, 1.6)
			elif w.get("charging", false):
				if w.charge >= w.charge_time and w.overheated <= 0.0 and _has_shot(w):
					_fire(w, true)
				w.charging = false
				w.charge = 0.0
			elif in_fire_just and not _has_shot(w):
				_dry_fire(w)
		"beam", "rail", "heave":
			# hold to charge, release to fire; releasing early cancels
			if in_fire and ready and _has_shot(w):
				if w.charge <= 0.0:
					if w.mode == "heave":
						Sfx.play_ui(player, "gall_cannon_ready", -4.0)
					elif w.mode == "rail":
						Sfx.play_ui(player, "rail_charge", -4.0)
					else:
						Sfx.play_ui(player, "lancer_charge", -6.0, 1.4)
				w.charge += delta
			elif w.charge > 0.0:
				if w.charge >= w.charge_time:
					_fire(w)
				w.charge = 0.0
			elif in_fire_just and not _has_shot(w):
				_dry_fire(w)
		"flame":
			if in_fire and ready and _has_shot(w):
				_fire(w)
			elif in_fire_just and ready and not _has_shot(w):
				_dry_fire(w)
		_:
			var want: bool = in_fire if w.auto else in_fire_just
			if w.has("spin_up"):
				# the Mauler's barrels spin up before it fires, and spin down
				# when you let go
				if in_fire and player.reloading <= 0.0 and player.switching <= 0.0:
					if w.charge <= 0.0:
						Sfx.play_ui(player, "shield_charge", -6.0, 0.6)
					w.charge = minf(w.charge + delta, float(w.charge_time))
				else:
					w.charge = maxf(w.charge - delta * 1.5, 0.0)
				want = want and w.charge >= float(w.charge_time)
			if want and ready:
				if _has_shot(w):
					_burst = int(w.get("burst", 1))
					_burst_t = float(w.get("burst_gap", 0.0))
					_fire(w)
				elif in_fire_just or w.auto:
					_dry_fire(w)


func _cool(st: Dictionary, delta: float, in_hand: bool) -> void:
	if not st.has("heat_per_shot"):
		return
	if st.overheated > 0.0:
		st.overheated -= delta
		st.heat = maxf(st.heat - delta * 0.45, 0.0)
		if st.overheated <= 0.0:
			st.heat = 0.0
	elif fire_cd < -0.1 or not in_hand:
		st.heat = maxf(st.heat - float(st.cool_rate) * delta, 0.0)


func _has_shot(w: Dictionary) -> bool:
	if w.overheated > 0.0:
		return false
	if Weapons.uses_mag(w):
		return w.ammo > 0
	return w.battery > 0.0005


func _dry_fire(w: Dictionary) -> void:
	fire_cd = 0.25
	if w.overheated > 0.0:
		return
	Sfx.play_ui(player, "empty", -2.0)
	if Weapons.uses_mag(w):
		if w.reserve > 0:
			_start_reload()
	elif w.family == "alien":
		player.notify("%s IS SPENT - swap it for another weapon" % w.short)
	else:
		player.notify("%s BATTERY EMPTY - recharge at a human cache" % w.short)


func _start_reload() -> void:
	var w: Dictionary = player.weapons[player.current]
	player.reloading = w.reload
	_reload_clip = Sfx.play_ui(player, "reload" if w.id == "carbine" else "reload_" + w.id, -3.0)
	if _reload_clip != null:
		_reload_clip.process_mode = Node.PROCESS_MODE_PAUSABLE   # the hands stop too


func _aim_ray(spread: float) -> Dictionary:
	var camera: Camera3D = player.camera
	var b := camera.global_transform.basis
	var dir := -b.z
	dir = (dir + b.x * randf_range(-spread, spread) + b.y * randf_range(-spread, spread)).normalized()
	var from := camera.global_position
	var to := from + dir * 250.0
	var q := PhysicsRayQueryParameters3D.create(from, to, 1 | 4, [player.get_rid()])
	var hit := player.get_world_3d().direct_space_state.intersect_ray(q)
	hit["from"] = from
	hit["end"] = hit.position if hit.has("position") else to
	return hit


## Where a projectile fired from `point` (the muzzle, ~0.8 m ahead) can safely
## start: if a wall or enemy is between the eye and that point, start just in
## front of it instead, so shots and grenades can't spawn on the far side of
## cover you're standing against.
func _clear_spawn(point: Vector3, back := 0.08) -> Vector3:
	var from: Vector3 = player.camera.global_position
	var q := PhysicsRayQueryParameters3D.create(from, point, 1 | 4, [player.get_rid()])
	var hit := player.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return point
	var dir := (point - from).normalized()
	var p: Vector3 = hit.position - dir * back
	# never behind the eye
	return p if (p - from).dot(dir) > 0.0 else from


## Shot spread right now (radians-ish): wider from the hip, in the air and on
## the move. The HUD sizes the crosshair from it.
func current_spread(w: Dictionary) -> float:
	var s: float = w.aim_spread if player.aiming else w.spread
	if not player.is_on_floor():
		s += 0.03
	if not w.get("steady", false):
		s += Vector2(player.velocity.x, player.velocity.z).length() * 0.0018
	return s


## Fires one shot of the weapon in hand. `charged` = the Spitter's held shot.
func _fire(w: Dictionary, charged := false) -> void:
	fire_cd = w.rate
	# spend ammo / charge / heat
	if Weapons.uses_mag(w):
		w.ammo -= 1
	else:
		var cost: float = float(w.get("charge_drain", w.drain)) if charged else float(w.drain)
		w.battery = maxf(w.battery - cost, 0.0)
	if w.has("heat_per_shot"):
		w.heat += float(w.get("charge_heat", w.heat_per_shot)) if charged else float(w.heat_per_shot)
		if w.heat >= 1.0:
			w.heat = 1.0
			w.overheated = w.overheat_time
			Sfx.play_ui(player, "overheat", -2.0)
			player.notify("%s OVERHEATED" % w.short)
	var camera: Camera3D = player.camera
	var mz: Vector3 = player.viewmodel.muzzle(player.current).global_position
	if w.family == "alien":
		player.viewmodel.fire_thorn(w.id)
	var contact := player.get_tree().get_first_node_in_group("contact") as Contact
	match w.mode:
		"hitscan":
			var pellets := int(w.get("pellets", 1))
			for i in pellets:
				var hit := _aim_ray(current_spread(w))
				var end: Vector3 = hit.end
				if hit.has("collider"):
					var dmg: float = w.damage
					if w.has("falloff"):
						var d: float = (hit.from as Vector3).distance_to(end)
						dmg *= clampf(1.0 - (d - w.falloff.x) / (w.falloff.y - w.falloff.x), 0.15, 1.0)
					var c: Object = hit.collider
					if c != null and c.has_method("take_damage"):
						player.register_hit(_hurt(c, dmg, "ballistic", end, w))
					var struck: Dictionary = contact.strike(hit.from, hit) if contact != null else {}
					# no bullet holes on enemies or a (moving) campaign boss
					if not (c is Node and ((c as Node).is_in_group("enemy") or (c as Node).is_in_group("boss"))):
						_bullet_hole(struck, end, hit.normal)
					if not struck.is_empty():
						end = struck.at
					if i < 4:
						if struck.is_empty():
							Effects.impact(player, end, hit.normal, Color(1.0, 0.7, 0.3))
						else:
							# Effects.impact() takes one draw from the global stream.
							# Spend the same one.
							randi()
							contact.land(struck, 1.0 if pellets == 1 else 0.5)
				if randf() < float(w.get("tracer", 0.5)):
					Effects.tracer(player, mz, end)
			if contact != null:
				contact.settle()
			player.viewmodel.flash()
			Gamepad.rumble(0.18 + 0.1 * pellets / 9.0, 0.25 if pellets > 1 else 0.0, 0.06)
		"bolt", "charge_bolt":
			var hit := _aim_ray(current_spread(w) * (0.3 if charged else 1.0))
			var end: Vector3 = hit.end
			var dir := (end - mz).normalized()
			if mz.distance_to(end) < 1.0:
				dir = -camera.global_transform.basis.z
			var p := ProjectileScript.new()
			p.vel = dir * float(w.speed) * (0.8 if charged else 1.0)
			p.damage = float(w.charge_damage) if charged else float(w.damage)
			p.kind = w.kind
			p.color = w.color
			p.size = 0.16 if charged else 0.08
			p.with_light = charged
			p.from_player = true
			p.shooter = player
			p.source_pos = player.global_position
			if charged:
				_seek(p, hit, 3.0)
			player.get_parent().add_child(p)
			p.global_position = _clear_spawn(mz)
			Gamepad.rumble(0.25, 0.3 if charged else 0.05, 0.12 if charged else 0.07)
		"quill", "scatter", "heave", "missile":
			for i in int(w.get("pellets", 1)):
				_hurl(w, mz)
			if w.mode == "scatter":
				Shot.splash(player, mz, (_aim_ray(0.0).end - mz).normalized(), w.color, 14, 9.0, 0.22, 0.05)
				Effects.flash(player, mz, w.color, 4.0, 5.0, 0.12)
			var heavy: bool = w.has("blast")
			Gamepad.rumble(0.5 if heavy else 0.2, 0.7 if heavy else 0.1, 0.2 if heavy else 0.05)
			if w.mode == "missile":
				player.viewmodel.flash()
				Effects.smoke(player, mz + camera.global_transform.basis.z * 1.0, 8, 0.5, 0.7)
		"lob", "sticky_lob":
			var b := camera.global_transform.basis
			var dir := (-b.z + b.y * 0.12).normalized()
			var p := ProjectileScript.new()
			p.vel = dir * float(w.speed) + player.velocity * 0.3
			p.grav = w.grav
			p.damage = w.damage
			p.kind = "explosive"
			p.blast_radius = w.blast
			p.color = w.color
			p.size = 0.2
			p.stretch = 1.3
			p.with_light = true
			p.life = 6.0
			p.from_player = true
			p.shooter = player
			p.source_pos = player.global_position
			if w.mode == "sticky_lob":
				p.sticky = true
				p.fuse = float(w.fuse)
				p.stretch = 1.0
			player.get_parent().add_child(p)
			p.global_position = _clear_spawn(mz)
			Gamepad.rumble(0.3, 0.5, 0.15)
		"beam":
			var hit := _aim_ray(current_spread(w))
			var end: Vector3 = hit.end
			if hit.has("collider"):
				var c: Object = hit.collider
				var chain := int(w.get("chain", 0)) > 0 and c is Node and (c as Node).is_in_group("enemy")
				if c != null and c.has_method("take_damage"):
					player.register_hit(c.take_damage(w.damage, w.kind, player.global_position, end))
				end = Contact.impact(player, hit.from, hit)
				Effects.impact(player, end, hit.normal, w.color)
				if chain:
					_chain(w, c as Node3D, end)
			Effects.tracer(player, mz, end, w.color, 0.12)
			Effects.flash(player, mz, w.color, 3.0, 4.0, 0.15)
			Gamepad.rumble(0.4, 0.6, 0.2)
		"flame":
			_flame(w)
		"rail":
			_rail(w, mz)
	# campaign: enemies within earshot come looking (enemy.hear())
	player.get_tree().call_group("aware", "hear", player.global_position, noise_radius(w))
	_kick(float(w.recoil) * (2.5 if charged else 1.0))
	player.muzzle_light.light_color = w.flash
	player.muzzle_light.light_energy = 3.0 if w.mode == "hitscan" else 2.5
	if w.mode == "flame":
		# one roar every few ticks, not one per tick
		if _flame_snd > 0.0:
			return
		_flame_snd = 0.3
	Sfx.play_ui(player, w.sfx, float(w.get("sfx_vol", 0.0)) - 5.0 + (3.0 if charged else 0.0),
		float(w.get("sfx_pitch", 1.0)) * (0.7 if charged else 1.0))
	if Weapons.uses_mag(w) and w.ammo == 0 and w.reserve > 0:
		_start_reload()


## Curves `p` onto whatever the player is aiming near.
func _seek(p: Node3D, hit: Dictionary, turn: float) -> void:
	var t: Dictionary = player.assist_target()
	if t.is_empty() and player.aim_enemy and hit.has("collider"):
		t = {"enemy": hit.collider}
	if not t.is_empty():
		p.homing_target = t.enemy
		p.homing = turn


## One quill, splinter, burning orb or missile.
func _hurl(w: Dictionary, mz: Vector3) -> void:
	var hit := _aim_ray(current_spread(w))
	var end: Vector3 = hit.end
	var dir := (end - mz).normalized()
	if mz.distance_to(end) < 1.0:
		dir = -player.camera.global_transform.basis.z
	var p := ProjectileScript.new()
	p.vel = dir * float(w.speed)
	p.damage = w.damage
	p.kind = w.kind
	p.color = w.color
	p.look = {"quill": "quill", "scatter": "shard", "heave": "orb", "missile": "missile"}[w.mode]
	p.from_player = true
	p.shooter = player
	p.source_pos = player.global_position
	match w.mode:
		"quill":
			p.burst = float(w.burst_damage)
			p.life = 2.0
			_seek(p, hit, float(w.homing))
		"scatter":
			p.life = float(w.reach) / float(w.speed)
		"heave":
			p.kind = "explosive"
			p.blast_radius = w.blast
			p.size = 0.24
			p.with_light = true
			p.life = 6.0
		"missile":
			p.blast_radius = w.blast
			p.homing = w.steer
			p.with_light = true
			p.life = 6.0
	player.get_parent().add_child(p)
	p.global_position = _clear_spawn(mz)


## A hole on whatever the shot met first. Under the ford it still takes its
## place in the pool and its two random draws, sunk where nothing shows it.
func _bullet_hole(struck: Dictionary, end: Vector3, normal: Vector3) -> void:
	if struck.is_empty():
		Decals.bullet_hole(player, end, normal)
	elif struck.id == &"water":
		Decals.bullet_hole(player, end + Vector3.DOWN * 0.6, normal)
	else:
		Decals.bullet_hole(player, struck.at, struck.normal)


## Damages `c` with a shot from `w`. Plasma Rounds (shield_mult /
## health_mult) reach enemies through take_damage's multipliers and scale
## the damage to anything else (a boss, a hive growth) by health_mult.
func _hurt(c: Object, dmg: float, kind: String, at: Vector3, w: Dictionary):
	var sm := float(w.get("shield_mult", 1.0))
	var hm := float(w.get("health_mult", 1.0))
	if sm == 1.0 and hm == 1.0:
		return c.take_damage(dmg, kind, player.global_position, at)
	if c is Node and (c as Node).is_in_group("enemy"):
		return c.take_damage(dmg, kind, player.global_position, at, sm, hm)
	return c.take_damage(dmg * hm, kind, player.global_position, at)


## The Hive Lance's arc: on from `first` to up to `chain` more enemies, each
## the nearest unhit one within chain_range of the last that it can see.
## Returns the enemies it jumped to.
func _chain(w: Dictionary, first: Node3D, at: Vector3) -> Array:
	var done: Array = [first]
	var hops: Array = []
	var dmg := float(w.damage)
	var space := player.get_world_3d().direct_space_state
	for k in int(w.chain):
		dmg *= float(w.get("chain_mult", 0.7))
		var best: Node3D = null
		var best_at := Vector3.ZERO
		var best_d := float(w.get("chain_range", 12.0))
		for e in player.get_tree().get_nodes_in_group("enemy"):
			if e in done or not e.alive:
				continue
			var p: Vector3 = (e as Node3D).global_position + Vector3.UP * float(e.height) * 0.55
			var d := p.distance_to(at)
			if d >= best_d:
				continue
			if not space.intersect_ray(PhysicsRayQueryParameters3D.create(at, p, 1)).is_empty():
				continue
			best = e
			best_d = d
			best_at = p
		if best == null:
			break
		done.append(best)
		hops.append(best)
		player.register_hit(best.take_damage(dmg, w.kind, player.global_position, best_at))
		Effects.tracer(player, at, best_at, w.color, 0.06)
		Effects.impact(player, best_at, Vector3.UP, w.color)
		at = best_at
	return hops


## The Incinerator: everything flammable in the cone takes a tick of fire
## and starts (or keeps) burning. Walls and cover block it. Returns what it
## hit. `from` / `fwd` default to the camera (tests aim it themselves).
func _flame(w: Dictionary, from := Vector3.INF, fwd := Vector3.ZERO) -> Array:
	var camera: Camera3D = player.camera
	if from == Vector3.INF:
		from = camera.global_position
		fwd = -camera.global_transform.basis.z
	var reach := float(w.range)
	var cone := deg_to_rad(float(w.cone))
	var space := player.get_world_3d().direct_space_state
	var hit_list: Array = []
	for n in player.get_tree().get_nodes_in_group("damageable"):
		if not Fire.flammable(n):
			continue
		var at: Vector3 = Fire.center(n as Node3D)
		var rad = n.get("radius")
		var r: float = float(rad) if rad != null else 0.5
		var to := at - from
		var d := to.length()
		if d > reach + r:
			continue
		# within the cone, counting the target's width
		if d > r + 0.6 and to.normalized().dot(fwd) < cos(cone + atan(r / d)):
			continue
		var q := PhysicsRayQueryParameters3D.create(from, at, 1, [player.get_rid()])
		if n is CollisionObject3D:
			q.exclude = [player.get_rid(), (n as CollisionObject3D).get_rid()]
		if not space.intersect_ray(q).is_empty():
			continue
		var res = _hurt(n, float(w.damage), str(w.kind), at, w)
		if res in ["kill", "headshot_kill"]:
			player.register_hit(res)
		Fire.ignite(n, float(w.burn_dps), float(w.burn_time), player)
		hit_list.append(n)
	if _jet == null:
		_jet = Fire.jet()
		player.get_parent().add_child(_jet)
	_jet_t = 0.15
	_update_jet(0.0)
	return hit_list


func _update_jet(delta: float) -> void:
	_jet_t -= delta
	_flame_snd -= delta
	if not is_instance_valid(_jet):
		_jet = null
		return
	var on: bool = _jet_t > 0.0 and player.alive
	# put in place before it is lit: the first flames leave from where it is then
	if on and player.current < player.viewmodel.muzzles.size():
		var camera: Camera3D = player.camera
		_jet.global_position = player.viewmodel.muzzle(player.current).global_position
		Effects.safe_look_at(_jet, camera.global_position - camera.global_transform.basis.z * 8.0)
	_jet.emitting = on


## The Railgun: one slug through up to "pierce" enemies; anything else stops
## it. Returns the colliders it hit, in order. `from` / `dir` default to the
## camera with the weapon's spread (tests aim it themselves).
func _rail(w: Dictionary, mz: Vector3, from := Vector3.INF, dir := Vector3.ZERO) -> Array:
	if from == Vector3.INF:
		var camera: Camera3D = player.camera
		var b := camera.global_transform.basis
		var spread := current_spread(w)
		dir = (-b.z + b.x * randf_range(-spread, spread) + b.y * randf_range(-spread, spread)).normalized()
		from = camera.global_position
	var end := from + dir * 250.0
	var exclude: Array[RID] = [player.get_rid()]
	var pierced := 0
	var hits: Array = []
	var space := player.get_world_3d().direct_space_state
	for i in 16:
		var q := PhysicsRayQueryParameters3D.create(from, from + dir * 250.0, 1 | 4, exclude)
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			end = from + dir * 250.0
			break
		end = hit.position
		var c: Object = hit.collider
		hits.append(c)
		if c != null and c.has_method("take_damage"):
			player.register_hit(_hurt(c, float(w.damage), str(w.kind), end, w))
		Effects.impact(player, end, hit.normal, w.color)
		if c is CollisionObject3D and (c as Node).is_in_group("enemy"):
			pierced += 1
			if pierced < int(w.pierce):
				exclude.append((c as CollisionObject3D).get_rid())
				continue
		elif not (c is Node and (c as Node).is_in_group("boss")):
			var contact := player.get_tree().get_first_node_in_group("contact") as Contact
			var struck: Dictionary = contact.strike(from, hit) if contact != null else {}
			_bullet_hole(struck, end, hit.normal)
			if not struck.is_empty():
				end = struck.at
				contact.land(struck)
				contact.settle()
		break
	Effects.tracer(player, mz, end, w.color, 0.045)
	Effects.tracer(player, mz, end, Color(1, 1, 1), 0.015)
	Effects.flash(player, mz, w.color, 3.0, 5.0, 0.15)
	player.viewmodel.flash()
	Gamepad.rumble(0.5, 0.7, 0.2)
	return hits


## Walking pace while the weapon in hand fires (the Mauler slows you while
## its barrels spin); 1 for everything else.
func move_mult() -> float:
	if player.current < 0 or player.current >= player.weapons.size():
		return 1.0
	var w: Dictionary = player.weapons[player.current]
	if w.has("fire_slow") and float(w.get("charge", 0.0)) > 0.0:
		return float(w.fire_slow)
	return 1.0


func _kick(amount: float) -> void:
	player.recoil_pitch += amount * (0.5 if player.aiming else 1.0)
	player.rotate_y(randf_range(-amount, amount) * 0.25)
	player.viewmodel.kick = 0.04


# ---------------------------------------------------------------- weapon pickups

## Finds the weapon you can pick up, and quietly takes ammo from dropped copies
## of the guns you already carry.
func update_interact() -> void:
	player.interact_target = null
	var best := 1e9
	var look: Vector3 = -player.camera.global_transform.basis.z
	var eye: Vector3 = player.camera.global_position
	for p in player.get_tree().get_nodes_in_group("weapon_pickup"):
		var n := p as Node3D
		var d: Vector3 = n.global_position - player.global_position
		var flat := Vector2(d.x, d.z).length()
		if flat > 2.0 or d.y < -1.0 or d.y > 2.4:
			continue
		var carried := slot_of(p.state.id)
		if carried >= 0:
			if flat < 1.4 and Weapons.scavenge(player.weapons[carried], p.state):
				Sfx.play_ui(player, "pickup", -6.0)
				player.notify("+AMMO  %s" % player.weapons[carried].short)
				p.touched()
				if Weapons.is_empty(p.state) and not p.rack:
					p.queue_free()
			continue
		# prefer what you're looking at
		var score := flat - look.dot((n.global_position - eye).normalized()) * 0.8
		if score < best:
			best = score
			player.interact_target = p


## Which slot carries weapon `id`, or -1.
func slot_of(id: String) -> int:
	for i in player.weapons.size():
		if player.weapons[i].id == id:
			return i
	return -1


## Picks up weapon pickup `p`: into the free slot, or swapped for the weapon
## in hand (which is dropped).
func take(p: Node) -> void:
	var st: Dictionary = p.take()
	var slot: int = player.current
	if player.weapons.size() < 2:
		player.weapons.append(st)
		slot = player.weapons.size() - 1
	else:
		_drop(player.weapons[player.current])
		player.weapons[player.current] = st
	player.interact_target = null
	refresh_viewmodels()
	player.current = -1
	select_weapon(slot)
	player.notify("PICKED UP %s" % st.name)
	Sfx.play_ui(player, "pickup", -3.0)


func _drop(st: Dictionary) -> void:
	st.charge = 0.0
	st.charging = false
	var p := WeaponPickup.new()
	p.state = st
	player.get_parent().add_child(p)
	var fwd := -player.global_transform.basis.z
	p.global_position = player.global_position + fwd * 0.9 + Vector3.UP * 0.6
	p.drop_velocity = fwd * 2.0 + Vector3.UP * 1.5


# ---------------------------------------------------------------- grenades / melee

## How far a shot from `w` is heard: ballistic 60 m, plasma 40 m, a lobbed
## round 25 m (its blast is heard on its own), or the weapon's "noise".
static func noise_radius(w: Dictionary) -> float:
	if w.has("noise"):
		return float(w.noise)
	if w.mode in ["lob", "heave"]:
		return 25.0
	return 60.0 if w.kind == "ballistic" else 40.0


func _throw_grenade() -> void:
	player.grenades -= 1
	grenade_cd = 0.9
	var g := GrenadeScript.new()
	g.thrower = player
	g.kind = player.grenade_type
	var camera: Camera3D = player.camera
	var fwd := -camera.global_transform.basis.z
	player.get_parent().add_child(g)
	g.global_position = _clear_spawn(camera.global_position + fwd * 0.6 + Vector3.DOWN * 0.1, 0.25)
	g.linear_velocity = fwd * 17.0 + Vector3.UP * 4.0 + player.velocity * 0.5
	g.angular_velocity = Vector3(randf_range(-8, 8), randf_range(-8, 8), randf_range(-8, 8))
	Sfx.play_ui(player, "throw", -2.0)


func _melee() -> void:
	melee_cd = 0.8
	player.viewmodel.kick = -0.15
	var fwd := -player.global_transform.basis.z
	var hit_any := false
	for e in player.get_tree().get_nodes_in_group("enemy"):
		var d: Vector3 = (e as Node3D).global_position - player.global_position
		var flat := Vector3(d.x, 0, d.z)
		if flat.length() < 2.6 + e.radius and absf(d.y) < 2.0 and fwd.dot(flat.normalized()) > 0.45:
			player.register_hit(e.take_damage(float(player.weapons[player.current].get("bite", 75.0)), "melee", player.global_position, null))
			e.apply_knockback(fwd * 6.0)
			hit_any = true
	if hit_any:
		player.velocity += fwd * 3.0
		player.add_shake(0.25)
	player.get_tree().call_group("aware", "hear", player.global_position, 8.0)
	Sfx.play_ui(player, "melee", -2.0 if hit_any else -10.0, 1.0 if hit_any else 1.6)


## Whether the crosshair is on an enemy (HUD crosshair colour, Spitter homing).
func update_aim_probe() -> void:
	var camera: Camera3D = player.camera
	var from := camera.global_position
	var to := from - camera.global_transform.basis.z * 120.0
	var q := PhysicsRayQueryParameters3D.create(from, to, 1 | 4, [player.get_rid()])
	var hit := player.get_world_3d().direct_space_state.intersect_ray(q)
	player.aim_enemy = not hit.is_empty() and hit.collider is Node and (hit.collider as Node).is_in_group("enemy")
