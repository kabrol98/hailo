extends Node
## The ways into and out of a run that no other test takes: dying in the waves,
## home, a new campaign from the menu, dying in it and getting up again,
## leaving, and Continue; and the map under the mouse.
##   godot --headless --fixed-fps 60 -- --test=menutest --level=jungle
## Prints PASS / FAIL per check, then "MENUTEST DONE: N failure(s)".
##
## The test reparents itself to the root so it outlives each reload.

const Save = preload("res://scripts/campaign/save.gd")

var main: Node
var fails := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


func _check(name: String, ok: bool, detail := "") -> void:
	print("%s  %s%s" % ["PASS" if ok else "FAIL", name, ("  (" + detail + ")") if detail != "" else ""])
	if not ok:
		fails += 1


func _secs(t: float) -> void:
	for i in int(ceil(t * Engine.physics_ticks_per_second)):
		await get_tree().physics_frame


## Wait for the scene that replaces this one.
func _reloaded(what: String) -> bool:
	var old := main.get_instance_id()
	for i in 1200:
		await get_tree().process_frame
		var cs := get_tree().current_scene
		if cs != null and cs.get_instance_id() != old and cs.is_node_ready():
			main = cs
			await get_tree().process_frame
			return true
	_check(what, false, "no new scene after 1200 frames")
	return false


func _die() -> void:
	main.player.godmode = false
	main.player.take_damage(1e6, "ballistic", main.player.global_position + Vector3.FORWARD)
	_check("a dead player stops the run", main.state == "dead" and not main.run_active())
	await _secs(1.5)


func _run() -> void:
	reparent(get_tree().root)
	Save.path = "user://menutest.cfg"
	Save.delete()
	await _paths()
	Save.delete()
	print("MENUTEST DONE: %d failure(s)" % fails)
	main.test_finished(fails)


func _paths() -> void:
	# --- waves: die, and the screen says how far you got
	main.start_game()
	await _secs(0.5)
	main.player.score = 40
	await _die()
	var ui: Control = main.ui
	_check("the waves' death screen", ui.current == "dead" and ui.dead_title.text == main.Levels.info().fallen
		and ui.dead_stats.text.contains("40 pts"), "%s: %s / %s" % [ui.current, ui.dead_title.text, ui.dead_stats.text])

	# --- home, and a new campaign on another difficulty than the settings'
	main.go_home()
	if not await _reloaded("home from the death screen"):
		return
	ui = main.ui
	_check("home shows the menu", main.state == "home" and main.campaign == null)
	ui.show_screen("campaign")
	_check("with no save there is nothing to continue", not ui.cui.menu_continue.visible and ui.cui.menu_new_box.visible)
	ui.cui.menu_diff_buttons["hard"].pressed.emit()
	main.start_campaign(true, ui.cui.menu_diff)
	if not await _reloaded("a new campaign loads"):
		return
	var camp: Node = main.campaign
	_check("the new campaign is running in the jungle", camp != null and camp.zone == "jungle" and main.state == "playing", main.state)
	if camp == null:
		return
	_check("on the difficulty picked in the menu", camp.difficulty == "hard", camp.difficulty)
	camp.director.disable()

	# --- die in it, and get up again
	await _secs(1.0)
	await _die()
	ui = main.ui
	_check("the campaign's death screen", ui.current == "dead" and ui.dead_title.text == "YOU WENT DOWN", "%s: %s" % [ui.current, ui.dead_title.text])
	main.restart()
	await _secs(1.0)
	_check("respawned", main.state == "playing" and main.player.is_alive() and ui.current == "", "%s, %s" % [main.state, ui.current])

	# --- the map under the mouse
	main.open_map()
	await get_tree().process_frame
	var map: Control = ui.cui.map_screen
	var at: Vector2 = map.overlay.size * 0.5
	map._map_input(_mouse(MOUSE_BUTTON_WHEEL_UP, true, at))
	_check("the wheel zooms in", map.zoom > 1.0, "%.2f" % map.zoom)
	var before: Vector2 = map.center
	map._map_input(_mouse(MOUSE_BUTTON_LEFT, true, at))
	var move := InputEventMouseMotion.new()
	move.position = at + Vector2(30, 0)
	map._map_input(move)
	map._map_input(_mouse(MOUSE_BUTTON_LEFT, false, move.position))
	_check("dragging pans it", map.center.x < before.x, "%s to %s" % [before, map.center])
	map._map_input(_mouse(MOUSE_BUTTON_WHEEL_DOWN, true, at))
	_check("and out again", is_equal_approx(map.zoom, 1.0), "%.2f" % map.zoom)
	main.resume_game()

	# --- leave it and come back
	camp.salvage_banked = 77
	main.go_home()
	if not await _reloaded("home from the campaign"):
		return
	ui = main.ui
	ui.show_screen("campaign")
	_check("Continue offers the save", ui.cui.menu_continue.visible and ui.cui.menu_summary.text.contains("Hard"), ui.cui.menu_summary.text)
	main.start_campaign(false, "easy")
	if not await _reloaded("the campaign continues"):
		return
	camp = main.campaign
	_check("with what was banked, on its own difficulty", camp != null and camp.salvage_banked == 77 and camp.difficulty == "hard",
		"%d, %s" % [camp.salvage_banked, camp.difficulty] if camp else "no campaign")


func _mouse(button: int, pressed: bool, at: Vector2) -> InputEventMouseButton:
	var e := InputEventMouseButton.new()
	e.button_index = button as MouseButton
	e.pressed = pressed
	e.position = at
	return e
