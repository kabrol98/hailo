extends Node
## Weapon-system test: armory rack, swapping and dropping, ammo scavenging,
## enemy weapon drops, alien weapons (battery, overheat, charged shot),
## ground-weapon expiry, rack restock, ammo caches and difficulty scaling.
## Run headless:  godot --headless -- --weapontest
## Prints PASS / FAIL per check and exits with the number of failures.

const EnemyScript = preload("res://scripts/enemy.gd")
const Factory = preload("res://scripts/enemy_factory.gd")
const Weapons = preload("res://scripts/weapons.gd")
const WeaponPickup = preload("res://scripts/weapon_pickup.gd")
const Difficulty = preload("res://scripts/difficulty.gd")
const WavesScript = preload("res://scripts/waves.gd")
const ModelKit = preload("res://scripts/model_kit.gd")
const Vk9 = preload("res://scripts/firstperson/vk9.gd")
const Held = preload("res://scripts/firstperson/held.gd")
const Grasps = preload("res://scripts/firstperson/grasps.gd")

var main: Node
var p: Node
var fails := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _secs(t: float) -> void:
	await get_tree().create_timer(t, true, false, true).timeout


func _check(name: String, ok: bool, detail := "") -> void:
	print("%s  %s%s" % ["PASS" if ok else "FAIL", name, ("  (" + detail + ")") if detail != "" else ""])
	if not ok:
		fails += 1


func _key(k: int) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = k
	e.pressed = true
	Input.parse_input_event(e)
	await _frames(2)
	e = e.duplicate()
	e.pressed = false
	Input.parse_input_event(e)
	await _frames(2)


func _mouse(pressed: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = pressed
	Input.parse_input_event(e)


func _click() -> void:
	_mouse(true)
	await _frames(2)
	_mouse(false)
	await _frames(2)


## Stand 1 m from a node, facing it.
func _stand_at(n: Node3D, dist := 1.0) -> void:
	var to: Vector3 = n.global_position - p.global_position
	to.y = 0.0
	var dir := to.normalized() if to.length() > 0.01 else Vector3.FORWARD
	var at: Vector3 = n.global_position - dir * dist
	at.y = main.arena.height_at(at.x, at.z) + 0.15
	if absf(n.global_position.y - at.y) > 2.5:
		at.y = n.global_position.y - 1.4
	p.global_position = at
	p.velocity = Vector3.ZERO
	p.rotation.y = atan2(-dir.x, -dir.z)
	p.head.rotation.x = 0.0
	await _frames(4)


func _ground(id: String) -> Array:
	return get_tree().get_nodes_in_group("weapon_pickup").filter(func(x): return not x.rack and x.state.get("id", "") == id)


func _rack(id: String) -> Node:
	for r in get_tree().get_nodes_in_group("weapon_rack"):
		if r.rack_id == id:
			return r
	return null


func _ids() -> Array:
	return p.weapons.map(func(w): return w.id)


## Drive intents without ticking combat. A perfectly lined up shot still
## needs acquisition time, and a lull is a chance to reload a partial mag.
func _bot_inputs() -> void:
	var bot := preload("res://scripts/player_bot.gd").new(p)
	var saved: Transform3D = p.global_transform
	var look: Vector3 = p.head.rotation
	var gun: Dictionary = p.weapons[p.current]
	var ammo: int = gun.ammo
	gun.ammo = 6
	for tick in 32:
		bot.drive(1.0 / 60.0)
	_check("bot reloads a short magazine during a lull", p.in_reload)
	var target := Factory.create("trooper", 1)
	main.world.add_child(target)
	target.global_position = p.camera.global_position - p.global_basis.z * 3.0 - Vector3.UP * target.head_y
	var early := false
	for tick in 10:
		bot.drive(1.0 / 60.0)
		early = early or p.in_fire
	_check("bot waits before firing at a new contact", not early)
	for tick in 15:
		bot.drive(1.0 / 60.0)
	_check("bot fires after tracking the exposed target", p.in_fire and not p.in_reload)
	target.free()
	# A campaign defense runs the wave scheduler too. Hold the marker
	# instead of sprinting toward an endless-mode patrol point.
	var campaign := Node.new()
	campaign.name = "Campaign"
	main.world.add_child(campaign)
	p.bot_goal = p.global_position
	bot = preload("res://scripts/player_bot.gd").new(p)
	gun.ammo = 0
	bot.drive(1.0 / 60.0)
	_check("campaign defense stays at its marker", main.waves.auto_start and not p.in_sprint and p.in_move.is_zero_approx())
	_check("campaign reloads an empty magazine before firing", p.in_reload and not p.in_fire and not p.in_fire_just)
	p.reloading = 0.4
	bot.drive(1.0 / 60.0)
	_check("campaign lets the reload finish", not p.in_reload and not p.in_switch)
	p.reloading = 0.0
	campaign.free()
	p.bot_goal = null
	gun.ammo = ammo
	p.global_transform = saved
	p.head.rotation = look
	p._read_input()


func _run() -> void:
	await _frames(5)
	main.start_game()
	main.waves.set_physics_process(false)   # no waves: the test drives wave numbers itself
	p = main.player
	await _secs(0.5)
	# ---- loadout and rack
	_check("starts with carbine + sidearm", _ids() == ["carbine", "sidearm"], str(_ids()))
	_bot_inputs()
	_reload_sound()
	await _vk9()
	_human_grips()
	await _hands()
	var racks := get_tree().get_nodes_in_group("weapon_rack")
	_check("every weapon of the armory is on its wall", racks.size() == Weapons.RACK.size() and racks.all(func(r): return r.is_in_group("weapon_pickup")), str(racks.size()))
	# ---- take the shotgun from the rack (E), carbine drops
	var rb: Node = _rack("breacher")
	await _stand_at(rb, 1.0)
	_check("rack weapon is the pickup target", p.interact_target == rb, str(p.interact_target))
	# headless: the first synthetic key event of a session is dropped, so
	# prime the input queue with a key the game doesn't use
	await _key(KEY_F12)
	await _key(KEY_E)
	await _frames(3)
	_check("E swaps the weapon in hand for the Breacher", p.weapons[p.current].id == "breacher", str(_ids()))
	_check("carbine dropped on the ground", _ground("carbine").size() == 1)
	_check("rack slot now empty", not rb.is_in_group("weapon_pickup"))
	await _secs(0.6)
	# ---- shotgun fires 1 shell, 9 pellets
	var a0: int = p.weapons[p.current].ammo
	await _click()
	_check("Breacher uses one shell per shot", p.weapons[p.current].ammo == a0 - 1, "%d -> %d" % [a0, p.weapons[p.current].ammo])
	# ---- scavenge sidearm ammo by walking over a dropped sidearm
	var si: int = p.combat.slot_of("sidearm")
	p.weapons[si].reserve = 0
	var gp := WeaponPickup.new()
	gp.state = Weapons.new_state("sidearm")
	main.world.add_child(gp)
	gp.global_position = p.global_position + Vector3(0.3, 0.4, 0)
	await _secs(0.4)
	_check("walking over a carried gun takes its ammo", p.weapons[si].reserve > 0, "reserve %d" % p.weapons[si].reserve)
	# ---- enemy drops its weapon
	var e := Factory.create("stalker", 1)
	main.world.add_child(e)
	var ep: Vector3 = p.global_position + Vector3(4, 0, 4)
	e.global_position = Vector3(ep.x, main.arena.height_at(ep.x, ep.z) + 0.3, ep.z)
	await _frames(3)
	_check("stalker carries a Spitter", e.weapon_id == "spitter" and e.gun != null)
	var before := _ground("spitter").size()
	e.take_damage(9999.0, "melee", p.global_position)
	await _secs(1.2)
	var drops := _ground("spitter")
	_check("killed stalker drops its Spitter", drops.size() == before + 1)
	if drops.is_empty():
		return _finish()
	var sp: Node = drops[-1]
	var bat: float = sp.state.battery
	_check("dropped alien weapon is partly charged", bat >= 0.35 and bat <= 0.85, "%.2f" % bat)
	# ---- pick up the Spitter (alien), fire it
	await _stand_at(sp, 0.8)
	await _key(KEY_E)
	var w: Dictionary = p.weapons[p.current]
	_check("picked up the Spitter", w.id == "spitter", str(_ids()))
	if Weapons.spitter_mesh:
		var held: Node3D = p.viewmodel.weapon_models[p.current]
		var barrel := held.get_child(0) as MeshInstance3D
		var origin: Vector3 = p.viewmodel.muzzle(p.current).position
		_check("carried Spitter matches the pickup and fires from its bore", barrel
			and barrel.mesh == Weapons.released("spitter") and (barrel.transform * Vector3(0.33, 0, 0)).is_equal_approx(origin))
	await _secs(0.6)
	var b0: float = w.battery
	await _click()
	_check("Spitter shot drains battery", w.battery < b0, "%.3f -> %.3f" % [b0, w.battery])
	# charged shot: hold, release
	await _secs(0.3)
	var b1: float = w.battery
	_mouse(true)
	await _secs(0.9)
	if Weapons.spitter_mesh:
		_check("held Spitter charge lights the cell and muzzle",
			p.viewmodel.cell_energy("spitter") >= 8.0 and p.viewmodel._emitters.spitter.jet.visible)
	_mouse(false)
	await _frames(3)
	_check("held Spitter fires a charged shot", b1 - w.battery >= w.charge_drain * 0.9, "%.3f -> %.3f" % [b1, w.battery])
	# overheat
	w.heat = 0.0
	w.overheated = 0.0
	for i in 20:
		await _click()
		await _secs(0.15)
		if w.overheated > 0.0:
			break
	_check("Spitter overheats under sustained fire", w.overheated > 0.0, "heat %.2f" % w.heat)
	if Weapons.spitter_mesh:
		_check("overheated Spitter stops glowing", p.viewmodel.cell_energy("spitter") < 0.2)
	# ---- expiry: untouched ground weapons vanish 5 waves later, rack restocks
	var carbine_drop: Array = _ground("carbine")
	var w0 := WeaponPickup.current_wave
	WeaponPickup.on_wave_started(get_tree(), w0 + 4)
	await _frames(2)
	_check("ground weapon survives 4 waves", _ground("carbine").size() == carbine_drop.size() and carbine_drop.size() > 0)
	main._on_wave_started(w0 + 5)
	await _secs(0.8)
	_check("ground weapon expires after 5 untouched waves", _ground("carbine").is_empty())
	_check("armory doesn't restock after an ordinary wave", not rb.is_in_group("weapon_pickup"))
	main._on_wave_cleared(4)
	await _frames(2)
	_check("armory restocks before the wave-5 swarm", rb.is_in_group("weapon_pickup") and rb.state.get("id", "") == "breacher")
	# ---- human ammo cache: limited refills, only spent when needed, reset every 5 waves
	var hc: Node = null
	var ac: Node = null
	for c in get_tree().get_nodes_in_group("ammo_cache"):
		if c.family == "human":
			hc = c
		else:
			ac = c
	_check("human + alien caches exist", hc != null and ac != null)
	if hc == null or ac == null:
		return _finish()
	var bi: int = p.combat.slot_of("breacher")
	p.weapons[bi].reserve = 0
	var r0: int = hc.refills
	_check("supply cases have no floating text", hc.find_children("*", "Label3D", true, false).is_empty())
	await _stand_at(hc, 0.3)
	await _secs(0.3)
	_check("human cache refills human weapons", p.weapons[bi].reserve == p.weapons[bi].max_reserve)
	_check("cache also fills the magazine", p.weapons[bi].ammo == p.weapons[bi].mag)
	_check("one refill spent", hc.refills == r0 - 1, "%d -> %d" % [r0, hc.refills])
	await _secs(1.2)
	_check("nothing to refill: no refill spent", hc.refills == r0 - 1)
	# a half-used magazine with plenty in reserve isn't worth a refill
	p.weapons[bi].ammo = 2
	await _secs(2.2)
	_check("partly used ammo doesn't spend a refill", hc.refills == r0 - 1 and p.weapons[bi].ammo == 2,
		"refills %d, ammo %d" % [hc.refills, p.weapons[bi].ammo])
	p.weapons[bi].reserve = 0
	await _secs(1.2)
	_check("low ammo spends exactly one refill", hc.refills == r0 - 2 and p.weapons[bi].ammo == p.weapons[bi].mag,
		"refills %d" % hc.refills)
	hc.refills = 0
	p.weapons[bi].reserve = 0
	await _secs(1.2)
	_check("empty cache gives nothing", p.weapons[bi].reserve == 0)
	main._on_wave_started(11)
	_check("caches don't refill at an ordinary wave start", hc.refills == 0)
	main._on_wave_cleared(9)
	_check("caches refill before every swarm wave", hc.refills == hc.max_refills)
	# ---- alien cache recharges alien weapons
	var spi: int = p.combat.slot_of("spitter")
	p.weapons[spi].battery = 0.1
	await _stand_at(ac, 0.3)
	await _secs(0.4)
	_check("alien cache recharges alien weapons", p.weapons[spi].battery > 0.99, "%.2f" % p.weapons[spi].battery)
	# ---- difficulty
	Difficulty.level = "easy"
	var easy: Node = EnemyScript.new()
	easy.setup("trooper", 1)
	Difficulty.level = "hard"
	var hard: Node = EnemyScript.new()
	hard.setup("trooper", 1)
	_check("hard enemies are tougher than easy", hard.max_health > easy.max_health and hard.max_shield > easy.max_shield,
		"%.0f vs %.0f hp" % [hard.max_health, easy.max_health])
	_check("hard enemies hit harder", hard.dmg_mult > easy.dmg_mult)
	var wv := WavesScript.new()
	var n_hard: int = wv._composition(6).size()
	Difficulty.level = "easy"
	var n_easy: int = wv._composition(6).size()
	_check("hard waves are bigger", n_hard > n_easy, "%d vs %d" % [n_hard, n_easy])
	_check("fewer cache refills on hard", Difficulty.LEVELS.hard.refills < Difficulty.LEVELS.easy.refills)
	# nightmare: above hard on every axis, plus the player-side levers
	Difficulty.level = "nightmare"
	var nm: Node = EnemyScript.new()
	nm.setup("trooper", 1)
	var n_nm: int = wv._composition(6).size()
	_check("nightmare enemies are tougher than hard", nm.max_health > hard.max_health and nm.dmg_mult > hard.dmg_mult,
		"%.0f vs %.0f hp" % [nm.max_health, hard.max_health])
	_check("nightmare waves are bigger than hard", n_nm > n_hard, "%d vs %d" % [n_nm, n_hard])
	p.shield_delay = 0.0
	p.take_damage(1.0, "bolt", p.global_position + Vector3.FORWARD)
	_check("nightmare delays shield recharge", p.shield_delay > p.SHIELD_DELAY, "%.1f s" % p.shield_delay)
	var hp0: float = 50.0
	p.health = hp0
	p.on_wave_cleared()
	_check("nightmare heals less between waves", is_equal_approx(p.health, hp0 + 15.0), "%.0f -> %.0f" % [hp0, p.health])
	for d in Difficulty.ORDER:
		_check("difficulty '%s' has a description" % d, Difficulty.DESCRIPTIONS.has(d) and Difficulty.LEVELS.has(d))
	nm.free()
	easy.free()
	hard.free()
	wv.free()
	Difficulty.level = "normal"
	_finish()


# ---- the gloves on the Thorn's guns (scripts/firstperson/held.gd)

func _hand(side: String) -> Transform3D:
	var arms: Skeleton3D = p.viewmodel.hands.arms
	return arms.get_bone_global_pose(arms.find_bone("hand_" + side))


## How far the hands are off the gun, worst of the two.
func _off_gun(one: bool) -> float:
	var gun: Transform3D = p.viewmodel.hands.gun.transform
	var off := _apart(_hand("r"), gun * Grasps.grip_hold)
	return off if one else maxf(off, _apart(_hand("l"), gun * p.viewmodel.hands.keel))


## The highest any knuckle or fingertip stands over the line of sight, in
## metres at its own depth. Below it is negative.
func _over_sight() -> float:
	var arms: Skeleton3D = p.viewmodel.hands.arms
	var top := -9.0
	for i in arms.get_bone_count():
		if not arms.get_bone_name(i).begins_with("fore"):
			var tip: Vector3 = p.viewmodel.transform * arms.get_bone_global_pose(i) * Vector3(0, 0.03, 0)
			if tip.z < -0.03:
				top = maxf(top, tip.y)
	return top


func _human_grips() -> void:
	var vm: Node3D = p.viewmodel
	var saved: Array = p.weapons
	for id in ["sidearm", "rattler", "triad", "breacher", "marksman", "arc_caster", "incinerator", "railgun", "mauler", "shrike"]:
		var w := Weapons.new_state(id)
		p.weapons = [w]
		vm.refresh(p.weapons, 0)
		var world := Weapons.model(id)
		var active := Vk9.wanted() and Vk9.available()
		_check(id + " world and held fittings match", world.has_node("Action") == active
			and world.find_children("*", "Skeleton3D", true, false).is_empty())
		world.free()
		if not active:
			_check(id + " procedural fallback", vm.human == null)
			continue
		var h = vm.human
		var bore: Transform3D = vm.muzzle(0).transform
		var home: Transform3D = h.action.transform
		h.pose(0.48, 0.0)
		var action_ok: bool = true if id == "incinerator" else (h.gun.get_node("Shell").visible if id == "breacher"
			else not h.action.transform.is_equal_approx(home))
		_check(id + " gloves and reload", h.rig.arms.is_visible_in_tree()
			and h.gun == vm.weapon_models[0] and action_ok)
		_check(id + " shot origin stays fixed", vm.muzzle(0).transform.is_equal_approx(bore) and vm.muzzle(0).get_parent() == vm)
		h.pose(-1.0, 0.0)
		_check(id + " returns to battery", h.action.transform.is_equal_approx(home))
	p.weapons = saved
	vm.refresh(saved, p.current)
	_check("human support hands stow on swap", vm.human == null or not vm.human.visible)


func _hands() -> void:
	var vm: Node3D = p.viewmodel
	var was: Dictionary = p.weapons[p.current]
	var animated := Vk9.wanted() and Vk9.available()
	_check("no hands on a human gun", vm.hands == null or not vm.hands.visible)
	for id: String in Held.FEEL:
		var one: bool = Held.FEEL[id].one
		var plain := Weapons.model(id)
		main.world.add_child(plain)   # it lets go of its material on leaving the tree
		var bore: Vector3 = plain.get_meta("muzzle")
		plain.free()
		var w := Weapons.new_state(id)
		p.weapons[p.current] = w
		p.combat.refresh_viewmodels()
		await _frames(50)
		_check("%s: shots leave from the model's bore" % id, vm.muzzle(p.current).position.is_equal_approx(bore))
		if not animated:
			_check("%s: no gloves with procedural models" % id, vm.hands == null)
			continue
		_check("%s is held, %s" % [id, "in one hand" if one else "in both"], vm.hands.visible and vm.hands.gun.name == id and _off_gun(one) < 0.0005
			and (not one or _hand("l").origin.y < -0.7), "%.2f mm off" % (_off_gun(one) * 1000.0))
		_check("%s: at rest the gun's own bore is where shots leave from" % id, (vm.hands.gun.transform * bore).distance_to(bore) < 0.012,
			"%.1f mm" % ((vm.hands.gun.transform * bore).distance_to(bore) * 1000.0))
		# ---- the worst of everything, one state after another. The hands stay
		# on, the shot's start stays put and the random stream is not touched.
		var rest: Transform3D = vm.hands.gun.transform
		var slip := 0.0
		var moved := 0.0
		var high := -9.0
		seed(77)
		for i in 240:
			if i % 40 == 5:
				vm.fire_thorn(id)
			if i < 90 and w.has("charge_time"):
				w.charge = w.charge_time * i / 90.0
			elif i == 90:
				w.charge = 0.0
			p.aiming = i >= 60 and i < 180
			vm.animate(p, 1.0 / 60.0)
			slip = maxf(slip, _off_gun(one))
			moved = maxf(moved, vm.hands.gun.transform.origin.distance_to(rest.origin))
			if i > 90 and i < 180:
				high = maxf(high, _over_sight())
		var next := randi()
		seed(77)
		_check("%s: moving it takes no random number" % id, next == randi())
		_check("%s: hands stay on through fire and charge, and the shot's start stays put" % id, slip < 0.0005 and moved > 0.008
			and vm.muzzle(p.current).position.is_equal_approx(bore), "gun moved %.0f mm" % (moved * 1000.0))
		_check("%s: no hand rises into the sights" % id, high < -0.05, "%.0f mm under them" % (-high * 1000.0))
		# ---- a shot can end a run on any tick and follows a melee by 0.45 s.
		# The bore has to be back where it starts by then.
		for after: String in ["a run", "a melee"]:
			var off := 0.0
			for i in 90:
				vm.animate(p, 1.0 / 60.0)
			for i in 60:
				p.sprinting = after == "a run"
				p.combat.melee_cd = 0.8 - i / 60.0 if after == "a melee" else 0.0
				vm.animate(p, 1.0 / 60.0)
				if after == "a run" and i > 20 or p.combat.melee_cd > 0.0 and p.combat.melee_cd < 0.35:
					off = maxf(off, (vm.hands.gun.transform * bore).distance_to(bore))
			p.sprinting = false
			p.combat.melee_cd = 0.0
			if after == "a run":
				# the whole viewmodel starts back in the tick the shot leaves
				var start: Vector3 = vm.transform * bore
				vm.fire_thorn(id)
				vm.animate(p, 1.0 / 60.0)
				var end: Vector3 = vm.transform * vm.hands.gun.transform * bore
				off = maxf(off, Vector2(end.x - start.x, end.y - start.y).length())
			_check("%s: right after %s, shots still leave from its bore" % [id, after], off < 0.025, "%.0f mm" % (off * 1000.0))
		if w.has("heat_per_shot"):
			w.overheated = w.overheat_time
			w.heat = 1.0
			await _frames(40)
			if not one:
				var gap: float = _hand("l").origin.distance_to((vm.hands.gun.transform * vm.hands.keel).origin)
				_check("%s: too hot, the support hand lets go" % id, gap > 0.04, "%.0f mm" % (gap * 1000.0))
			await _frames(110)
			_check("%s: cooled, it is held again" % id, w.overheated <= 0.0 and _off_gun(one) < 0.0005)
	p.weapons[p.current] = was
	p.combat.refresh_viewmodels()
	await _frames(20)
	_check("the hands put the Thorn gun away", vm.hands == null or not vm.hands.visible)


# ---- the VK-9 in hand (scripts/firstperson/vk9.gd): its poses follow the
# rules and never bend them

func _press(action: String) -> void:
	Input.action_press(action)
	await _frames(2)
	Input.action_release(action)


## Fires the carbine until it has spent `n` rounds.
func _shoot(n: int) -> void:
	var w: Dictionary = p.weapons[p.current]
	var left: int = w.ammo - n
	Input.action_press("fire")
	for i in 200:
		if w.ammo <= left:
			break
		await _frames(1)
	Input.action_release("fire")
	await _frames(1)


func _in_camera(n: Node3D, at := Vector3.ZERO) -> Vector3:
	return p.camera.global_transform.affine_inverse() * (n.global_transform * at)


## The support hand relative to what it should be holding.
func _hand_on(n: Node3D) -> Transform3D:
	var arms: Skeleton3D = p.viewmodel.vk9.arms
	return n.global_transform.affine_inverse() * arms.global_transform * arms.get_bone_global_pose(arms.find_bone("hand_l"))


func _apart(a: Transform3D, b: Transform3D) -> float:
	return maxf(a.origin.distance_to(b.origin), 0.08 * a.basis.get_rotation_quaternion().angle_to(b.basis.get_rotation_quaternion()))


## The outline of the VK-9 and its hands as the camera sees it: muzzle, both
## sights, stock, and every knuckle and fingertip. x and y over depth, y down.
func _outline() -> PackedVector2Array:
	var v: Vk9 = p.viewmodel.vk9
	var eye: Transform3D = p.camera.global_transform.affine_inverse()
	var at: Array[Vector3] = [_in_camera(p.viewmodel.muzzle(0))]
	for part in [Vector3(0, 0.1068, -0.375), Vector3(0, 0.116, 0.055), Vector3(0, 0.045, 0.255)]:
		at.append(eye * v.gun.global_transform * part)
	for i in v.arms.get_bone_count():
		if not v.arms.get_bone_name(i).begins_with("fore"):
			var bone: Transform3D = eye * v.arms.global_transform * v.arms.get_bone_global_pose(i)
			at.append(bone.origin)
			at.append(bone * Vector3(0, 0.03, 0))
	var out := PackedVector2Array()
	for q in at:
		if q.z < -0.03:
			out.append(Vector2(q.x, -q.y) / -q.z)
	return out


## Steps through a reload that has just begun.
func _watch() -> Dictionary:
	var vm: Node3D = p.viewmodel
	var v: Vk9 = vm.vk9
	var w: Dictionary = p.weapons[p.current]
	var out := {"ticks": 0, "early": false, "slide": 0.0, "locked": 0.0, "away": 0.0, "slip": 0.0,
		"near": 9.0, "top": 9.0, "swap_top": 9.0, "swap_low": 0.0, "dip": 0.0, "cues": []}
	var ammo: int = w.ammo
	var seat: Vector3 = v.get_meta("mag").origin
	while p.reloading > 0.0 and out.ticks < 300:
		var t: float = (1.0 - p.reloading / float(w.reload)) * Vk9.RELOAD
		out.ticks += 1
		if out.ticks > 1 and v.heard.size() > out.cues.size():
			out.cues.append(t)
		for q in _outline():
			out.near = minf(out.near, q.length())
			if q.x > 0.0:
				out.top = minf(out.top, q.y)
				if t > 0.35 and t < 1.05:
					out.swap_top = minf(out.swap_top, q.y)
		if t > 0.92 and t < 1.05:
			var lips := _in_camera(v.magazine, Vector3(0, -0.06, 0))
			out.swap_low = maxf(out.swap_low, lips.y / lips.z)
		if t > 0.35:
			out.dip = maxf(out.dip, absf(vm.position.y - vm.HIP_POS.y) + vm.rotation.length())
		out.early = out.early or w.ammo != ammo
		out.slide = maxf(out.slide, v.handle.position.z / v.travel)
		if t < Vk9.CATCH - 0.02:
			out.locked = v.handle.position.z / v.travel
		out.away = maxf(out.away, v.magazine.position.distance_to(seat))
		if t > Vk9.GRAB + 0.02 and t < Vk9.SEAT:
			out.slip = maxf(out.slip, _apart(_hand_on(v.magazine), v.poses.mag.hold))
		await _frames(1)
	return out


## A reload has to leave the player a view of what is coming. Pixels at 900
## lines, for the narrowest, the default and the widest field of view.
func _check_view(kind: String, a: Dictionary) -> void:
	for fov: float in [65.0, 78.0, 100.0]:
		var px := 450.0 / tan(deg_to_rad(fov) / 2.0)
		# the same three angles whatever the field of view: 100, 55 and 90 px at 78
		var least := px / (450.0 / tan(deg_to_rad(39.0)))
		_check("%s reload at FOV %d: clear of the crosshair, low on the right" % [kind, fov],
			a.near * px > 100.0 * least and a.top * px > 55.0 * least and a.swap_top * px > 90.0 * least,
			"%.0f px from the centre, top %.0f px below it, %.0f during the swap" % [a.near * px, a.top * px, a.swap_top * px])
	_check("%s reload: the fresh magazine goes in on screen" % kind, a.swap_low < tan(deg_to_rad(39.0)),
		"%.0f of 450 px down" % (a.swap_low * 450.0 / tan(deg_to_rad(39.0))))
	_check("%s reload: the viewmodel's own dip stays off" % kind, a.dip < 0.01, "%.3f" % a.dip)


## Sounds on the contacts, to the tick.
func _on_time(cues: Array, want: Array) -> bool:
	return cues.size() == want.size() and range(want.size()).all(func(i): return cues[i] >= want[i] - 0.001 and cues[i] < want[i] + 0.018)


## Headless runs play nothing, so hand the switch a voice to cut.
func _reload_sound() -> void:
	var clip := AudioStreamPlayer.new()
	main.add_child(clip)
	p.combat._reload_clip = clip
	p.reloading = 1.0
	var was: int = p.current
	p.combat.select_weapon(1 - was, true)
	_check("switching weapon cuts the reload and its sound", p.reloading == 0.0 and clip.is_queued_for_deletion())
	p.combat.select_weapon(was, true)


func _vk9() -> void:
	var vm: Node3D = p.viewmodel
	var w: Dictionary = p.weapons[0]
	var plain := Weapons.model("carbine")
	_check("world carbine has no gloves", plain.find_children("*", "Skeleton3D", true, false).is_empty())
	if vm.vk9:
		_check("world and icon use the held receiver and seated magazine", plain.has_node("Gun/Body")
			and plain.get_node("Gun/Body").mesh == vm.vk9.gun.get_node("Body").mesh
			and plain.get_node("Gun/Magazine").transform.is_equal_approx(vm.vk9.get_meta("mag")))
	var bore: Vector3 = plain.get_meta("muzzle")
	plain.free()
	_check("the VK-9 is in hand unless the models are set to procedural", (vm.vk9 != null) == (main.settings.get_v("models") == "kit"))
	if vm.vk9 == null:
		_check("the plain carbine is in hand when the models are off or missing", not (Vk9.wanted() and Vk9.available())
			and vm.muzzle(0).position.is_equal_approx(bore))
		return
	var v: Vk9 = vm.vk9
	var gun := v.gun
	var fore: Transform3D = v.poses.fore.hold
	await _frames(60)
	var rest := _in_camera(vm.muzzle(0))
	# the kit's carbine has its muzzle 0.502 m ahead; without the pack it is a shorter one
	_check("VK-9 in hand, muzzle where the kit's carbine has it", v.visible and v.arms.is_visible_in_tree()
		and (not ModelKit.enabled or absf(vm.muzzle(0).position.z - bore.z) < 0.002) and absf(vm.muzzle(0).position.z + 0.502) < 0.002
		and absf(vm.muzzle(0).position.x) < 0.001, "%s, plain %s" % [vm.muzzle(0).position, bore])
	_check("support hand holds the handguard", _apart(_hand_on(gun), fore) < 0.0005)
	# ---- fire and settle
	await _shoot(5)
	_check("a burst works the bolt", not v.shots.is_empty() and w.ammo == 27, "ammo %d" % w.ammo)
	var high := 0.0
	for i in 60:
		high = maxf(high, _in_camera(vm.muzzle(0)).distance_to(rest))
		await _frames(1)
	_check("the muzzle moves with a burst and settles where it was", high > 0.004 and _in_camera(vm.muzzle(0)).distance_to(rest) < 0.004,
		"%.1f mm, then %.1f" % [high * 1000.0, _in_camera(vm.muzzle(0)).distance_to(rest) * 1000.0])
	# ---- partial reload
	var reserve: int = w.reserve
	Input.action_press("reload")
	await _frames(2)
	Input.action_release("reload")
	var a := await _watch()
	_check("partial reload: 27 to 32 at the end of 1.8 s, 5 from the reserve", not a.early and w.ammo == 32 and w.reserve == reserve - 5
		and absi(a.ticks - 108) <= 2, "%d ticks, ammo %d, reserve %d" % [a.ticks, w.ammo, w.reserve])
	_check("partial reload leaves the bolt alone", a.slide < 0.001 and v.heard == ["vk9_seat", "vk9_grip"], str(v.heard))
	_check("partial reload: seat heard at 1.05 s, grip at 1.47", _on_time(a.cues, [1.05, 1.47]), str(a.cues))
	_check_view("partial", a)
	_check("the magazine leaves the gun in the hand's grip", a.away > 0.3 and a.slip < 0.001, "%.2f m away, hand slips %.2f mm" % [a.away, a.slip * 1000.0])
	_check("after the reload the hand and magazine are home", _apart(_hand_on(gun), fore) < 0.0005
		and v.magazine.transform.is_equal_approx(v.get_meta("mag")))
	# ---- the last round, a dry reload and the first shot after it
	w.ammo = 1
	reserve = w.reserve
	Input.action_press("fire")
	for i in 20:
		if w.ammo == 0:
			break
		await _frames(1)
	await _frames(1)
	a = await _watch()
	_check("empty reload fills the magazine", not a.early and w.reserve == reserve - 32, "%d ticks, reserve %d" % [a.ticks, w.reserve])
	_check("the first shot leaves on the tick the reload ends", w.ammo == 31, "ammo %d" % w.ammo)
	Input.action_release("fire")
	_check("empty reload finds the bolt locked back and drops it", a.locked > 0.9 and v.handle.position.z / v.travel < 1.01
		and v.heard == ["vk9_seat", "vk9_bolt", "vk9_grip"], "%.2f %s" % [a.locked, v.heard])
	_check("empty reload: seat heard at 1.05 s, bolt at 1.29, grip at 1.56", _on_time(a.cues, [1.05, 1.29, 1.56]), str(a.cues))
	_check_view("empty", a)
	await _frames(40)
	_check("the bolt is home with a round up", v.handle.position.z < 0.0001)
	# ---- a switch cancels the reload and takes the hands with it
	var ammo: int = w.ammo
	await _press("reload")
	await _frames(38)
	_check("the hand is off the gun mid-reload", _apart(_hand_on(gun), fore) > 0.05)
	await _press("weapon_2")
	_check("switching cancels the reload", p.reloading <= 0.0 and w.ammo == ammo and p.current == 1)
	_check("no VK-9 hands on the sidearm", not v.visible and not v.arms.is_visible_in_tree())
	await _frames(40)
	await _press("weapon_1")
	_check("the magazine is back in the well on the next draw", v.visible and v.magazine.transform.is_equal_approx(v.get_meta("mag")))
	await _frames(60)
	_check("the draw ends at rest", _apart(_hand_on(gun), fore) < 0.0005 and _in_camera(vm.muzzle(0)).distance_to(rest) < 0.004)
	# ---- pause
	await _press("reload")
	await _frames(50)
	get_tree().paused = true
	await _frames(2)
	var still := [gun.transform, v.magazine.transform, _hand_on(gun), p.reloading]
	await _frames(20)
	_check("a pause holds the pose", still == [gun.transform, v.magazine.transform, _hand_on(gun), p.reloading])
	get_tree().paused = false
	a = await _watch()
	_check("and the reload finishes from there", w.ammo == 32 and a.ticks < 62, "%d more ticks" % a.ticks)
	# ---- the pose is a function of the clock alone, and takes no random numbers
	var pure := true
	for t in [0.2, 0.55, 0.93, 1.2, 1.31, 1.5]:
		v.pose(t, 1.0)
		var once := [gun.transform, v.magazine.transform, v.handle.transform, _hand_on(gun)]
		v.pose(1.7, 0.0)
		v.pose(0.7, 0.0)
		v.pose(t, 1.0)
		pure = pure and once == [gun.transform, v.magazine.transform, v.handle.transform, _hand_on(gun)]
	_check("any frame rate lands on the same pose", pure)
	seed(11)
	var next := randi()
	seed(11)
	for i in 120:
		v.animate(p, w, 1.0 / 60.0)
	_check("animating takes no random numbers", randi() == next)
	randomize()
	# ---- sprint and melee keep the hand on the gun
	var from: Vector3 = p.global_position
	Input.action_press("move_forward")
	Input.action_press("sprint")
	var loose := 0.0
	var ran := false
	for i in 30:
		await _frames(1)
		ran = ran or p.sprinting
		loose = maxf(loose, _apart(_hand_on(gun), fore))
	Input.action_release("sprint")
	Input.action_release("move_forward")
	await _press("melee")
	for i in 30:
		await _frames(1)
		loose = maxf(loose, _apart(_hand_on(gun), fore))
	_check("sprint and melee keep the hand on the handguard", ran and loose < 0.0005, "%.2f mm" % (loose * 1000.0))
	# ---- aim: the post, the ring and the camera's axis in line, and the shot along it
	p.global_position = from + Vector3.UP * 40.0
	var walls: Array[Node3D] = []
	var bullseye := _target(Vector3(0, 0, -12), 3.0)
	walls.append(bullseye)
	walls.append(_target(Vector3(0, -2.1, 0), 4.0, 0.2, true))
	p.velocity = Vector3.ZERO
	p.head.rotation.x = 0.0
	Input.action_press("aim")
	await _frames(70)
	var off := 0.0
	for z in [-0.37225, 0.0579]:
		var at := _in_camera(gun, Vector3(0, v.get_meta("sight_y"), z))
		off = maxf(off, rad_to_deg(Vector2(at.x, at.y).length() / -at.z))
	_check("post and ring sit on the camera's axis", p.aiming and off < 0.05, "%.3f degrees off" % off)
	var bearing: Vector3 = -(p.camera.global_basis.inverse() * gun.global_basis.z)
	_check("the bore points where the shot goes", rad_to_deg(bearing.angle_to(Vector3.FORWARD)) < 0.1)
	ammo = w.ammo
	await _shoot(1)
	_check("an aimed shot hits what the sights are on", w.ammo == ammo - 1 and is_equal_approx(bullseye.hurt, w.damage), "%.1f damage" % bullseye.hurt)
	Input.action_release("aim")
	# ---- point blank: a wall half a metre away stops the shot
	bullseye.hurt = 0.0
	var wall := _target(Vector3(0, 0, -0.55), 3.0, 0.1)
	walls.append(wall)
	await _frames(20)
	await _shoot(1)
	_check("against a wall the shot stays on this side", is_equal_approx(wall.hurt, w.damage) and bullseye.hurt == 0.0, "%.1f" % wall.hurt)
	for n in walls:
		n.queue_free()
	p.global_position = from
	p.velocity = Vector3.ZERO
	# ---- another gun in its place, and the VK-9 back again
	var other := WeaponPickup.new()
	other.state = Weapons.new_state("marksman")
	main.world.add_child(other)
	other.global_position = from
	p.combat.take(other)
	await _frames(30)
	_check("picking up an LR-9 takes the VK-9 and its hands away", p.weapons[p.current].id == "marksman" and not v.is_visible_in_tree()
		and vm.weapon_models[0].is_visible_in_tree())
	var dropped := _ground("carbine")
	_check("the dropped VK-9 keeps its receiver without gloves", dropped.size() == 1 and dropped[0]._model.has_node("Gun/Body") and dropped[0].find_children("*", "Skeleton3D", true, false).is_empty())
	if dropped.size() == 1:
		p.combat.take(dropped[0])
	for n in _ground("marksman"):
		n.queue_free()
	await _frames(60)
	_check("picked up again it is ready", p.weapons[p.current].id == "carbine" and v.is_visible_in_tree()
		and _apart(_hand_on(gun), fore) < 0.0005 and _in_camera(vm.muzzle(p.current)).distance_to(rest) < 0.004)
	p.weapons[p.current].ammo = 32


## A slab that remembers what hit it, `at` in the player's camera space.
func _target(at: Vector3, size: float, deep := 0.2, floor := false) -> Node3D:
	var code := GDScript.new()
	code.source_code = "extends StaticBody3D\nvar hurt := 0.0\nfunc take_damage(d: float, _k := \"\", _f := Vector3.ZERO, _at := Vector3.ZERO) -> String:\n\thurt += d\n\treturn \"\"\n"
	code.reload()
	var body := StaticBody3D.new()
	body.set_script(code)
	var box := CollisionShape3D.new()
	box.shape = BoxShape3D.new()
	box.shape.size = Vector3(size, deep, size) if floor else Vector3(size, size, deep)
	body.add_child(box)
	main.world.add_child(body)
	body.global_transform = Transform3D(p.global_basis, p.camera.global_position + p.global_basis * at)
	return body


func _finish() -> void:
	print("WEAPONTEST DONE: %d failure(s)" % fails)
	main.test_finished(fails)
