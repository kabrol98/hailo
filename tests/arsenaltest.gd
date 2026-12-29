extends Node
## Who carries what and how each gun fights: the draw of a Thorn's gun, every
## gun of every kind fired at the player, and the player's burst, missile,
## quills, splinters and heavy orb.
##   godot --headless --fixed-fps 60 -- --test=arsenaltest [--models=procedural]
## Prints PASS / FAIL per check, then "ARSENALTEST DONE: N failure(s)".

const Weapons = preload("res://scripts/weapons.gd")
const Factory = preload("res://scripts/enemy_factory.gd")
const Combat = preload("res://scripts/enemy/combat.gd")
const Quills = preload("res://scripts/thorn/quills.gd")
const Projectile = preload("res://scripts/projectile.gd")
const Dummy = preload("res://tests/arsenal_dummy.gd")

## Above every level, on a floor of its own.
const FIELD := Vector3(0, 260, 0)

var main: Node
var p: Node
var fails := 0


func _ready() -> void:
	_run.call_deferred()


func _check(label: String, ok: bool, detail := "") -> void:
	print("%s  %s%s" % ["PASS" if ok else "FAIL", label, ("  (" + detail + ")") if detail != "" else ""])
	if not ok:
		fails += 1


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _run() -> void:
	await _frames(3)
	p = main.player
	main.waves.set_process(false)
	main.waves.set_physics_process(false)
	_floor()
	p.global_position = FIELD + Vector3.UP * 0.2
	p.rotation.y = 0.0
	p.head.rotation = Vector3.ZERO
	await _frames(20)
	_draw()
	for kind: String in Weapons.LOADOUT:
		for gun: Array in Weapons.LOADOUT[kind]:
			await _fights(kind, gun[0])
	await _burst()
	await _quills()
	await _splinters()
	await _missile()
	await _heave()
	await _melee()
	print("ARSENALTEST DONE: %d failure(s)" % fails)
	main.test_finished(fails)


func _floor() -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(160, 1, 160)
	body.add_child(shape)
	main.world.add_child(body)
	body.global_position = FIELD + Vector3.DOWN * 0.5


func _draw() -> void:
	for kind: String in Weapons.LOADOUT:
		var counts := {}
		var same := true
		for squad in 40:
			for i in 4:
				var id := Factory.loadout(kind, 6, "squad%d" % squad, i)
				counts[id] = counts.get(id, 0) + 1
				same = same and id == Factory.loadout(kind, 6, "squad%d" % squad, i)
		var ok := same
		var total := 0.0
		for gun: Array in Weapons.LOADOUT[kind]:
			total += gun[1]
		for gun: Array in Weapons.LOADOUT[kind]:
			ok = ok and absf(counts.get(gun[0], 0) / 160.0 - gun[1] / total) < 0.07
		_check(kind + " carries its guns in the shares given", ok, str(counts))
		var early := 0
		for i in 160:
			early += int(Factory.loadout(kind, 1, "wave1", i) == Weapons.standard(kind))
		_check(kind + " mostly has its standard gun in wave 1", early / 160.0 > 0.68, str(early))
		seed(5)
		var after := randi()
		seed(5)
		Factory.loadout(kind, 6, "x", 2)
		_check(kind + " draws it from no random stream", randi() == after)
	var mixed := {}
	for i in 5:
		mixed[Factory.loadout("trooper", 6, "camp", i)] = true
	_check("five troopers of one squad don't all carry the same", mixed.size() >= 2, str(mixed.keys()))


func _shots() -> Array:
	return main.world.get_children().filter(func(n): return n.get_script() == Projectile and not n.is_queued_for_deletion())


func _fights(kind: String, id: String) -> void:
	var name_ := "%s with %s" % [kind, id]
	var e := Factory.create(kind, 1)
	e.carry(id)
	e.player = p
	main.world.add_child(e)
	var keep: Vector2 = Combat.KEEP.get(kind, {}).get(id, Vector2(8, 14))
	var far := 5.0 if id == "maw" else clampf((keep.x + keep.y) * 0.5, 8.0, 16.0)
	e.global_position = FIELD + Vector3(0, 0.1, -far)
	e.rotation.y = 0.0
	e.set_physics_process(false)
	p.shield = p.max_shield
	p.health = p.max_health
	p.godmode = false
	var before: float = p.shield + p.health
	var warned := false
	var fired := 0
	var seen := {}
	for t in 540:
		await get_tree().physics_frame
		e.los = true
		Combat.attack(e, 1.0 / 60.0, far)
		warned = warned or e.wind_t > 0.0
		for s in _shots():
			if s.shooter == e and not seen.has(s):
				seen[s] = true
				fired += 1
		if p.shield + p.health < before - 1.0 and (id != "quillcaster" or fired >= 7):
			break
	var hurt: float = before - p.shield - p.health
	_check(name_ + " hurts who it aims at", hurt > 1.0, "%d shots, %.0f damage" % [fired, hurt])
	if id != Weapons.standard(kind):
		_check(name_ + " gives warning", warned)
	_check(name_ + " drops it", e.weapon_id == id)
	for s in _shots():
		s.free()
	e.free()
	p.shield = p.max_shield
	p.health = p.max_health
	p.velocity = Vector3.ZERO
	p.global_position = FIELD + Vector3.UP * 0.1
	await _frames(2)


func _dummy(at: Vector3) -> Node3D:
	var d := Dummy.new()
	d.setup("trooper", 1)
	d.player = p
	main.world.add_child(d)
	d.set_physics_process(false)
	d.global_position = FIELD + at
	return d


func _give(id: String) -> Dictionary:
	var w := Weapons.new_state(id)
	p.weapons = [w, Weapons.new_state("sidearm")]
	p.current = 0
	p.viewmodel.refresh(p.weapons, 0)
	p.switching = 0.0
	p.reloading = 0.0
	p.combat.fire_cd = 0.0
	p.rotation.y = 0.0
	p.head.rotation = Vector3.ZERO
	return w


## Ticks the gun with the trigger held for `held` ticks of `ticks`.
func _pull(held: int, ticks: int) -> void:
	for t in ticks:
		p.in_fire = t < held
		p.in_fire_just = t == 0
		p.combat.update(1.0 / 60.0)
		await get_tree().physics_frame
	p.in_fire = false
	p.in_fire_just = false


func _burst() -> void:
	# back from wherever the last blasts threw them
	p.global_position = FIELD
	p.velocity = Vector3.ZERO
	p.rotation.y = 0.0
	p.head.rotation = Vector3.ZERO
	await _frames(2)
	p.set_physics_process(false)
	var w := _give("triad")
	var mag: int = w.ammo
	await _pull(1, 40)
	_check("triad: one pull is three rounds", mag - int(w.ammo) == 3, str(mag - int(w.ammo)))
	w = _give("triad")
	w.ammo = 2
	await _pull(1, 15)
	_check("triad: a burst stops when the magazine is out", w.ammo == 0)
	w = _give("triad")
	p.in_fire_just = true
	p.in_fire = true
	p.combat.update(1.0 / 60.0)
	p.combat.select_weapon(1)
	var left: int = w.ammo
	await _pull(0, 30)
	_check("triad: putting it away ends the burst", w.ammo == left)


func _quills() -> void:
	var d := _dummy(Vector3(1.2, 0, -14))
	_give("quillcaster")
	await _pull(70, 130)
	_check("quillcaster: quills curve onto what is near the sight", d.hits.size() >= Quills.FULL, "%d hits" % d.hits.size())
	_check("quillcaster: the seventh sets them off", d.hits.max() > 60.0 and d.hits.count(d.hits.max()) >= 1, str(d.hits.slice(0, 9)))
	d.free()
	d = _dummy(Vector3(0, 0, -8))
	for i in Quills.FULL - 1:
		Quills.stick(d, d.global_position, Vector3.FORWARD, Color.RED)
	await _frames(int(Quills.LAST * 60) + 10)
	_check("quillcaster: quills left alone fall out", d.get_node_or_null(Quills.NAME) == null)
	d.free()


func _splinters() -> void:
	var near := _dummy(Vector3(0, 0, -3.5))
	_give("maw")
	await _pull(1, 40)
	_check("maw: most of a blast lands up close", near.hits.size() >= 6, str(near.hits.size()))
	near.free()
	var far := _dummy(Vector3(0, 0, -45))
	_give("maw")
	await _pull(1, 80)
	_check("maw: and none of it far off", far.hits.is_empty())
	far.free()


func _missile() -> void:
	var d := _dummy(Vector3(9, 0, -40))
	_give("shrike")
	await _pull(1, 12)
	# fired straight ahead, then looked aside
	p.camera.look_at(d.global_position + Vector3.UP)
	await _frames(160)
	_check("shrike: the missile goes where the player looks", d.hits.size() == 1, str(d.hits))
	p.camera.rotation = Vector3.ZERO
	d.free()


func _heave() -> void:
	var d := _dummy(Vector3(0, 0, -18))
	_give("gall_cannon")
	p.head.rotation.x = -0.05
	await _pull(8, 30)
	_check("gall cannon: a tap throws nothing", _shots().is_empty() and d.hits.is_empty())
	await _pull(150, 260)
	_check("gall cannon: held, it does", d.hits.size() >= 1 and d.hits[0] > 60.0, str(d.hits))
	d.free()


func _melee() -> void:
	_check("maw bites harder than a rifle butt", float(Weapons.DEFS.maw.bite) > 75.0)
	p.set_physics_process(true)
