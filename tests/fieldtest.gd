extends Node
## Open the real paused campaign screens. Optional --field-shots=<dir>
## also captures each tab and the zone boss in a windowed run.
const Save = preload("res://scripts/campaign/save.gd")
const WeaponIcons = preload("res://scripts/weapon_icons.gd")
const EnemyScript = preload("res://scripts/enemy.gd")
var main: Node
var fails := 0
var shots := ""


func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	_run.call_deferred()


func _check(title: String, ok: bool) -> void:
	print(("PASS  " if ok else "FAIL  ") + title)
	if not ok:
		fails += 1


func _capture(title: String) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	if shots == "":
		return
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	print("FIELD ", title, " ", img.get_size())
	_check("capture " + title, img.save_png(shots.path_join(title + ".png")) == OK)


func _run() -> void:
	Save.path = "user://fieldtest.cfg"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--field-shots=") and DisplayServer.get_name() != "headless":
			shots = arg.trim_prefix("--field-shots=")
			DirAccess.make_dir_recursive_absolute(shots)
	if DisplayServer.get_name() == "headless":
		get_window().size = Vector2i(1600, 900)
		await get_tree().process_frame
	var c: Node = main.campaign
	c.director.disable()
	main.start_game()
	main.player.godmode = true
	main.open_map()
	var map: Control = main.ui.cui.map_screen
	await _capture("map")
	_check("map fills the available height", map.frame.size.y >= minf(map.size.y * 0.9, map.size.x * 0.58) - 1)
	_check("map has a terrain projection", map.land.size.x > 0 and map.overlay.size == map.land.size)
	if shots == "":
		for extent in [Vector2(3820, 2067), Vector2(1280, 720)]:
			map.size = extent
			_check("map fits " + str(extent), map.frame.size.y > extent.y * 0.9 and Rect2(Vector2.ZERO, extent).encloses(map.frame.get_rect()))
		map.size = main.ui.size
	var cursor: Vector2 = map.overlay.size * 0.4
	var before: Vector2 = (cursor - map.overlay.size * 0.5) / map._scale()
	map._zoom_at(2.0, cursor)
	_check("zoom anchors the world under the cursor", map._point(before).distance_to(cursor) < 0.1)
	await _capture("zoom")
	map._zoom_at(1.0, cursor)
	_check("reset recentres", map.center.is_zero_approx())
	var open: Array = c.open_objectives()
	if not open.is_empty():
		var item: Node = open.back()
		map.rows[item.id].pressed.emit()
		_check("sidebar tracks an objective", c.tracked == item)
		await get_tree().process_frame
		if shots != "" and open.size() > 1:
			await RenderingServer.frame_post_draw
			map._pick(map._point(map._xz(open.front().center)))
			_check("marker tracks an objective", c.tracked == open.front())
	main.resume_game()
	while shots != "" and WeaponIcons.icons.size() < WeaponIcons.Weapons.DEFS.size():
		await get_tree().process_frame   # one is drawn per frame or two
	main.open_terminal()
	var t: Control = main.ui.cui.terminal
	await _capture("loadout")
	_check("terminal fits the viewport", t.get_rect().encloses(t.frame.get_rect()))
	_check("terminal uses the available height", t.frame.size.y >= minf(t.size.y * 0.9, t.size.x * 0.58) - 1)
	if shots == "":
		for extent in [Vector2(3820, 2067), Vector2(1280, 720)]:
			t.size = extent
			_check("loadout fits " + str(extent), t.frame.size.y > extent.y * 0.9 and Rect2(Vector2.ZERO, extent).encloses(t.frame.get_rect()))
		t.size = main.ui.size
	var original: Dictionary = c.loadout.duplicate(true)
	c.unlocks["breacher"] = 1
	t.open()
	t.actions.slot0.pressed.emit()
	_check("a slot opens a picker on what it holds", t.picking == "slot0" and t.actions["pick_carbine"].has_focus()
		and t.actions.has("pick_railgun") and t.actions["pick_railgun"].disabled)
	await _capture("picker")
	t.actions["pick_sidearm"].pressed.emit()
	_check("picking the other hand's gun swaps them", t.picking == "" and t.draft.weapons == ["sidearm", "carbine"]
		and t.actions.slot0.has_focus())
	t.actions.slot0.pressed.emit()
	var esc := InputEventAction.new()
	esc.action = "ui_cancel"
	esc.pressed = true
	t._input(esc)
	_check("back closes the picker, not the terminal", t.picking == "" and main.state == "terminal")
	t.actions.slot0.pressed.emit()
	t.actions["pick_breacher"].pressed.emit()
	_check("draft changes stay local", c.loadout == original and t.draft.weapons != original.weapons)
	t.actions.equip.pressed.emit()
	_check("equip commits the draft", c.loadout.weapons == t.draft.weapons)
	for tab in ["upgrades", "defense", "wait", "fly"]:
		t.actions[tab].pressed.emit()
		await _capture(tab)
		_check("terminal switches to " + tab, t.tab == tab and t.actions[tab].has_focus())
		if tab == "upgrades":
			var last: Button = t.actions.values().back()
			last.grab_focus()
			await get_tree().process_frame
			_check("locked catalogue entries are reachable", last.has_focus() and t.catalogue.get_parent().scroll_vertical > 0)
	main.resume_game()
	for id in main.Zones.ZONES:
		var z: Dictionary = main.Zones.info(id)
		main.ui.show_loading(z.level, z.name, "DROPSHIP INBOUND", z.brief)
		await _capture("loading-" + id)
		_check("%s has its own loading picture" % id, main.ui.loading_art.texture != null
			and main.ui.loading_art.texture.resource_path.ends_with("_wide.jpg"))
	main.resume_game()
	if c.zone == "jungle":
		for i in 600:
			if c.director.nav_ready and c.events._routes_ready():
				break
			await get_tree().physics_frame
		var original_pos: Vector3 = main.player.global_position
		c.events.start_first_night()
		main.player.global_position = c.outpost("home").at
		main.open_terminal()
		await _capture("volunteer")
		_check("the local terminal offers First Night", t.tab == "defense" and t.actions.defense.has_focus() and not t.actions.volunteer.disabled)
		t.actions.volunteer.pressed.emit()
		_check("volunteering resumes play without a wave", main.state == "playing" and c.events.raid != null and not main.waves.auto_start)
		main.open_map()
		await _capture("raid")
		main.resume_game()
		c.events._stand_down()
		main.player.global_position = original_pos
	if shots != "":
		main.player.scripted = true
		main.player.set_process_unhandled_input(false)
		if c.zone == "jungle":
			await _contact_view()
			await _cache_view()
			await _fight(c.by_id["jungle.apex.brood"])
		else:
			for o in c.objectives:
				if o.kind == "apex":
					await _other_boss(o)
	print("FIELDTEST DONE: %d failure(s)" % fails)
	main.test_finished(fails)


func _contact_view() -> void:
	var p: Node3D = main.player
	p.rotation.y = 0
	p.head.rotation.x = -0.08
	var e := EnemyScript.new()
	e.setup("stalker", 1)
	e.player = p
	e.aware = true
	e.post = p.global_position + Vector3(-1, 0, -9)
	e.post.y = main.arena.height_at(e.post.x, e.post.z)
	e.leash_home = e.post
	e.known_pos = p.global_position
	main.world.add_child(e)
	e.global_position = e.post + Vector3.UP * 0.2
	e.rotation.y = PI
	for i in 16:
		await get_tree().physics_frame
	await _capture("contact")
	_check("visible alert cue is projected by the HUD", main.hud._contacts.has(e))
	e.queue_free()


func _cache_view() -> void:
	var p: Node3D = main.player
	for box in get_tree().get_nodes_in_group("ammo_cache"):
		if box.family != "human":
			continue
		p.global_position = box.global_position + Vector3(-3.2, 0.2, 0.7)
		p.rotation.y = atan2(-3.2, 0.7)
		p.head.rotation.x = -0.3
		for i in 22:
			await get_tree().physics_frame
		await _capture("cache")
		_check("focused cache has a HUD readout", main.hud._cache == box)
		return


func _other_boss(apex: Node) -> void:
	var p: Node3D = main.player
	var b: Node = apex.boss
	var zone: String = main.campaign.zone
	var at: Vector3 = apex.center
	if zone == "hulk":
		apex.stage = "approach"
		at = apex.heart
	var pos := at + Vector3(0, 0, 18)
	p.global_position = Vector3(pos.x, main.arena.height_at(pos.x, pos.z) + 0.3, pos.z)
	p.rotation.y = 0
	p.head.rotation.x = 0.2
	apex._engage()
	for i in 22:
		await get_tree().physics_frame
	main.hud.banner_t = 0
	var part: Node = b.hud_parts()[0]
	part.take_damage(70, "ballistic", p.global_position)
	await _capture("boss")
	_check("active boss feedback", apex.fighting() and b.feedback.index == 0)


func _fight(apex: Node) -> void:
	var p: Node3D = main.player
	p.global_position = apex.center + Vector3(0, 0.45, 15)
	p.rotation.y = 0
	p.head.rotation.x = 0.06
	for i in 45:
		await get_tree().physics_frame
	var b: Node = apex.boss
	main.hud.banner_t = 0
	p.register_hit(b.take_damage(13.0, "ballistic", p.global_position))
	await _capture("armour")
	p.register_hit(b.sacs[0].take_damage(75.0, "ballistic", p.global_position))
	await _capture("sac")
	for s in b.sacs.duplicate():
		s.take_damage(1e6, "ballistic", p.global_position)
	for i in 55:
		await get_tree().physics_frame
	p.register_hit(b.take_damage(420.0, "ballistic", p.global_position))
	await _capture("exposed")
