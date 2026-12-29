## The guns at work in the game: each fired in turn at Thorns that don't die, or
## a fight against squads that carry a mixture.
##   python3 tools/godot.py --name=reel --timeout=900 --expect='REEL OK' -- --embedded --debug --resolution 1280x720 \
##     --write-movie build/reel/fire.avi --fixed-fps 30 --script docs/art/arsenal/reel.gd -- \
##     --autotest --godmode --level=desert --tod=day --models=kit --seconds=300 --reel=fire [--guns=a,b] [--line]
## --reel=fight for the fight, --reel=line for the enemies side by side with each of their guns (no movie needed:
## stills go to build/reel/line).
extends SceneTree

const Weapons = preload("res://scripts/weapons.gd")
const Factory = preload("res://scripts/enemy_factory.gd")

var main: Node
var p: CharacterBody3D
var foes: Array = []
var origin: Transform3D


func _initialize() -> void:
	_run.call_deferred()


func _arg(key: String, other: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % key):
			return a.get_slice("=", 1)
	return other


func _run() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	main.waves.process_mode = Node.PROCESS_MODE_DISABLED
	p = main.player
	p.autobot = false
	p.scripted = true
	for i in 30:
		await physics_frame
	while NavigationServer3D.map_get_iteration_id(main.world.get_world_3d().navigation_map) == 0:
		await physics_frame
	_face(float(_arg("yaw", "0")))
	match _arg("reel", "fire"):
		"fire":
			await _fire(_arg("guns", "rattler,triad,shrike,breacher,railgun,quillcaster,maw,gall_cannon").split(","))
		"fight":
			await _fight()
		"line":
			await _line()
	print("REEL OK")
	main.finish()


## Turns the player to the view with most room, or to `yaw` degrees from it.
func _face(yaw: float) -> void:
	var space := p.get_world_3d().direct_space_state
	var best := -1.0
	var at := 0.0
	for i in 24:
		var a := TAU * i / 24.0
		var clear := 60.0
		for side in [-0.18, 0.0, 0.18]:
			var from := p.global_position + Vector3.UP * 1.0
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3.FORWARD.rotated(Vector3.UP, a + side) * 60.0, 1, [p.get_rid()]))
			if not hit.is_empty():
				clear = minf(clear, from.distance_to(hit.position))
		if clear > best:
			best = clear
			at = a
	p.rotation.y = at + deg_to_rad(yaw)
	p.head.rotation = Vector3.ZERO
	origin = p.global_transform
	print("REEL clear for ", best, " m")


func _foe(kind: String, gun: String, x: float, z: float, live := false) -> Node3D:
	var e := Factory.create(kind, 4)
	e.carry(gun)
	e.player = p
	var q := origin * Vector3(x, 0, -z)
	q.y = main.arena.height_at(q.x, q.z) + 0.1
	main.world.add_child(e)
	e.global_position = q
	e.rotation.y = origin.basis.get_euler().y + PI
	if live:
		main.waves.alive_count += 1
		e.died.connect(main.waves._on_enemy_died)
	else:
		e.max_health = 1e6
		e.health = 1e6
		e.shield = 0.0
	return e


func _wait(seconds: float) -> void:
	for i in roundi(seconds * 60.0):
		await physics_frame


func _aim_at(e: Node3D, smooth := 1.0) -> void:
	if not is_instance_valid(e):
		return
	var to: Vector3 = e.global_position + Vector3.UP * 1.1 - p.camera.global_position
	p.rotation.y = lerp_angle(p.rotation.y, atan2(-to.x, -to.z), smooth)
	p.head.rotation.x = lerpf(p.head.rotation.x, atan2(to.y, Vector2(to.x, to.z).length()), smooth)


func _fire(guns: PackedStringArray) -> void:
	for id in guns:
		var far: float = {"maw": 5.0, "breacher": 5.5, "shrike": 19.0, "gall_cannon": 13.0, "railgun": 13.0, "incinerator": 5.0}.get(id, 9.0)
		var group := [_foe("trooper", "repeater", -1.6, far), _foe("bulwark", "spore_launcher", 1.8, far + 2.0)]
		for e: Node3D in group:
			e.set_physics_process(false)
		var w := Weapons.new_state(id)
		w.reserve = 200
		p.weapons = [w, Weapons.new_state("sidearm")]
		p.current = 0
		p.viewmodel.refresh(p.weapons, 0)
		p.switching = 0.45
		p.reloading = 0.0
		p.combat.fire_cd = 0.0
		_aim_at(group[0])
		await _wait(0.7)
		var hold: bool = w.has("charge_time") and w.mode != "hitscan"
		var long: float = {"shrike": 6.6, "gall_cannon": 5.0, "railgun": 5.0, "triad": 5.2, "rattler": 5.2, "mauler": 5.5}.get(id, 4.2)
		for t in roundi(long * 60.0):
			_aim_at(group[0] if t < long * 34.0 else group[1], 0.10)
			var s := t / 60.0
			if hold:
				p.in_fire = fmod(s, float(w.charge_time) + 0.6) < float(w.charge_time) + 0.05
			elif w.auto:
				p.in_fire = fmod(s, 1.5) < 1.0 or w.has("spin_up")
			else:
				p.in_fire = t % roundi(maxf(float(w.rate) * 60.0, 8.0) + 4.0) < 3
			p.in_fire_just = p.in_fire and (t == 0 or not get_meta("held", false))
			set_meta("held", p.in_fire)
			p.in_aim = id in ["triad", "railgun", "marksman"] and s > 1.6
			await physics_frame
		p.in_fire = false
		p.in_fire_just = false
		p.in_aim = false
		set_meta("held", false)
		if w.has("reload") and w.ammo < w.mag and id in ["rattler", "triad"]:
			p.in_reload = true
			await physics_frame
			p.in_reload = false
			await _wait(float(w.reload) + 0.2)
		for e: Node3D in group:
			e.queue_free()
		await _wait(0.15)


## The player holds their ground and shoots whoever is nearest, swapping between two guns.
func _fight() -> void:
	p.weapons = [Weapons.new_state("triad"), Weapons.new_state("rattler")]
	p.current = 0
	p.viewmodel.refresh(p.weapons, 0)
	var live: Array = []
	for s: Array in [["trooper", "repeater", -5, 13], ["trooper", "quillcaster", 0, 15], ["trooper", "maw", 4.5, 12]]:
		live.append(_foe(s[0], s[1], s[2], s[3], true))
	var more := [["bulwark", "gall_cannon", 3, 17], ["stalker", "maw", -5, 14], ["stalker", "quillcaster", 6, 14], ["bulwark", "repeater", -4, 18]]
	for t in 26 * 60:
		live = live.filter(func(e): return is_instance_valid(e) and e.is_alive())
		if live.size() < 3 and not more.is_empty() and t > 420:
			var s: Array = more.pop_front()
			live.append(_foe(s[0], s[1], s[2], s[3], true))
		var near: Node3D = null
		for e: Node3D in live:
			if near == null or e.global_position.distance_to(p.global_position) < near.global_position.distance_to(p.global_position):
				near = e
		if near:
			_aim_at(near, 0.09)
		# watch them for a few seconds before answering
		var on := near != null and t > 330
		p.in_aim = on and p.current == 0 and near.global_position.distance_to(p.global_position) > 9.0
		p.in_fire = on and t % 90 < 62
		p.in_fire_just = p.in_fire and t % 21 == 0
		p.in_switch = t in [840, 1260]
		p.in_move = Vector2(sin(t / 70.0) * 0.6, 0.0)
		await physics_frame
	p.in_fire = false


func _line() -> void:
	DirAccess.make_dir_recursive_absolute("res://build/reel/line")
	main.ui.visible = false
	for c in root.find_children("*", "CanvasLayer", true, false):
		c.visible = false
	var cam := Camera3D.new()
	cam.fov = 34.0
	main.world.add_child(cam)
	for kind: String in Weapons.LOADOUT:
		for gun: Array in Weapons.LOADOUT[kind]:
			var e := _foe(kind, gun[0], 0.0, 9.0)
			e.rotation.y += -0.45
			for i in 40:
				await physics_frame
				e.global_position = Vector3(origin.origin.x, e.global_position.y, origin.origin.z) - origin.basis.z * 9.0
				e.velocity = Vector3.ZERO
			var tall: float = e.head_y
			var gun_at: Vector3 = e._muzzle()
			var eye := (e.global_position + Vector3.UP * tall * 0.85).lerp(gun_at, 0.5)
			cam.look_at_from_position(eye + (origin.basis.z + origin.basis.x * 0.35).normalized() * (4.2 if kind != "bulwark" else 5.4) + Vector3.UP * 0.35, eye)
			cam.current = true
			p.visible = false
			for i in 3:
				await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("res://build/reel/line/%s_%s.png" % [kind, gun[0]])
			e.queue_free()
			await physics_frame
