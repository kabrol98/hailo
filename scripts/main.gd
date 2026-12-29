extends Node3D
## Entry point: world assembly, settings application and game states. The
## input map is in input_map.gd, the save file in save_data.gd and the
## command-line test / debug hooks in test_hooks.gd.
## States: home, mission, campaign, loading, settings, controls, playing,
## pause, map (campaign), dead (and "card" while rendering a level card with
## --card=<level>)

const ModelKit = preload("res://scripts/model_kit.gd")
const EnemyFactory = preload("res://scripts/enemy_factory.gd")
const Growth = preload("res://scripts/environment/growth.gd")
const Levels = preload("res://scripts/levels.gd")
const PlayerScript = preload("res://scripts/player.gd")
const WavesScript = preload("res://scripts/waves.gd")
const HudScript = preload("res://scripts/hud.gd")
const UiScript = preload("res://scripts/ui.gd")
const SettingsScript = preload("res://scripts/settings.gd")
const AtmosphereScript = preload("res://scripts/atmosphere.gd")
const Shaders = preload("res://scripts/shaders.gd")
const Decals = preload("res://scripts/decals.gd")
const Soundscape = preload("res://scripts/soundscape.gd")
const Sfx = preload("res://scripts/sfx.gd")
const Gamepad = preload("res://scripts/gamepad.gd")
const Difficulty = preload("res://scripts/difficulty.gd")
const WeaponPickup = preload("res://scripts/weapon_pickup.gd")
const InputMapSetup = preload("res://scripts/input_map.gd")
const SaveData = preload("res://scripts/save_data.gd")
const TestHooks = preload("res://scripts/test_hooks.gd")
const Zones = preload("res://scripts/campaign/zones.gd")
const CampaignScript = preload("res://scripts/campaign/campaign.gd")
const CampaignHud = preload("res://scripts/campaign/campaign_hud.gd")
const CampaignSave = preload("res://scripts/campaign/save.gd")
const HUNT_SLOT := "user://thorn-rehearsal.cfg"

var _quitting := false
var soundscape: Soundscape
var settings: Node
var gamepad: Node
var world: Node3D
var atmosphere: Node3D
var arena: Node3D
var player: CharacterBody3D
var waves: Node
var hud: Control
var ui: Control
var menu_cam: Camera3D
var state := "home"
var game_started := false
var best_wave := 0
var best_score := 0
var new_best := false
## The easiest difficulty this run has been played on; the run's score counts
## toward that difficulty's best.
var run_difficulty := ""
var _run_recorded := false
var _prev_best := Vector2i.ZERO
var _orbit_t := 0.0

var autotest := false
var practice := false
## --zone and --deploy only apply at launch. Menu changes and flights reload the scene.
static var _launch_args_used := false
var autotest_time := 0.0
var autotest_limit := 90.0
## --test runner, autotest reporting, --shots / --showcase / --gallery / --card.
var hooks: TestHooks
## Autotest only: reports enemies that stop making progress (STUCK lines).
## Campaign zones only: the mode controller (campaign/campaign.gd) and its
## enemy population (campaign/director.gd).
var campaign: Node
var director: Node
var stuck_watch: Node


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var args := OS.get_cmdline_user_args()
	# Release templates ignore the editor's --script option. Start the guide
	# without building a level, loading settings or touching player saves.
	if args.has("--thorn-guide"):
		process_mode = Node.PROCESS_MODE_DISABLED
		var guide: Node = load("res://scripts/field_guide/inspect.gd").new()
		guide.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(guide)
		return
	practice = not _launch_args_used and args.has("--thorn-practice")
	autotest = args.has("--autotest")
	TestHooks.seed_run(args)
	for a in args:
		if a.begins_with("--seconds="):
			autotest_limit = float(a.get_slice("=", 1))
	hooks = TestHooks.new(self)
	settings = SettingsScript.new()
	settings.name = "Settings"
	add_child(settings)
	gamepad = Gamepad.new()
	gamepad.name = "Gamepad"
	add_child(gamepad)
	gamepad.device_changed.connect(_on_device_changed)
	gamepad.lost.connect(func():
		if state == "playing":
			pause_game())
	for a in args:
		if a.begins_with("--tod="):
			settings.values["time_of_day"] = a.get_slice("=", 1)
		elif a.begins_with("--veg="):
			settings.values["vegetation"] = a.get_slice("=", 1)
		elif a.begins_with("--models="):
			settings.values["models"] = a.get_slice("=", 1)
		elif a.begins_with("--materials="):
			settings.values["materials"] = a.get_slice("=", 1)
		elif a.begins_with("--difficulty="):
			settings.values["difficulty"] = a.get_slice("=", 1)
		elif a.begins_with("--level="):
			settings.values["level"] = a.get_slice("=", 1)
		elif a == "--deploy" and not _launch_args_used:
			# Jump into a playable run once. Returning home stays in the menu.
			SettingsScript.quick_start = true
		elif a.begins_with("--zone=") and not _launch_args_used:
			# straight into a campaign zone (its save, if there is one); only
			# at launch, so a dropship flight's reload keeps its destination
			Zones.current = a.get_slice("=", 1)
		elif a.begins_with("--campaign-save="):
			CampaignSave.path = a.get_slice("=", 1)
		elif a == "--campaign-menu":
			Zones.menu = true
		elif a.begins_with("--preset="):
			var pn := a.get_slice("=", 1)
			settings.values["preset"] = pn
			for k in SettingsScript.PRESETS[pn].keys():
				settings.values[k] = SettingsScript.PRESETS[pn][k]
	_launch_args_used = true
	if practice and Zones.current != "":
		# Always start fresh, even when the last rehearsal used the same zone.
		# Retain the slot across flights, then release it on return to Home.
		CampaignSave.path = HUNT_SLOT
		CampaignScript.start_new = true
	if hooks.card_level != "":
		hooks.setup_card_render()
	InputMapSetup.setup()
	Difficulty.level = settings.get_v("difficulty")
	if not Levels.has(str(settings.get_v("level"))):
		settings.values["level"] = "jungle"
	Levels.current = settings.get_v("level")
	if Zones.current != "":
		if not Zones.has(Zones.current):
			push_error("unknown zone '%s'" % Zones.current)
			Zones.current = "jungle"
		Levels.current = Zones.info().level
	WeaponPickup.current_wave = 0
	_load_stats()
	Sfx.preload_all()
	soundscape = Soundscape.new()
	soundscape.name = "Soundscape"
	add_child(soundscape)
	if DisplayServer.get_name() != "headless":
		get_tree().auto_accept_quit = false
	Decals.clear()
	world = Node3D.new()
	world.name = "World"
	world.process_mode = Node.PROCESS_MODE_PAUSABLE
	world.add_to_group("world")
	add_child(world)
	atmosphere = AtmosphereScript.new()
	atmosphere.name = "Atmosphere"
	atmosphere.overrides = Levels.info().atmosphere
	if Zones.current != "" and Zones.info().has("atmosphere"):
		# a zone's own tweaks over its level's (Meridian's thinner smog at 400 m)
		var ov: Dictionary = (atmosphere.overrides as Dictionary).duplicate(true)
		var zov: Dictionary = Zones.info().atmosphere
		for k in zov:
			var d: Dictionary = ov.get(k, {})
			d.merge(zov[k], true)
			ov[k] = d
		atmosphere.overrides = ov
	world.add_child(atmosphere)
	var t0 := Time.get_ticks_msec()
	arena = load(Zones.info().script if Zones.current != "" else Levels.info().script).new()
	arena.name = "Arena"
	arena.biome = Levels.current
	arena.vegetation_style = settings.get_v("vegetation")
	ModelKit.enabled = settings.get_v("models") == "kit" and ModelKit.available()
	EnemyFactory.configure(settings.get_v("models") == "kit", atmosphere)
	Shaders.use_hd = settings.get_v("materials") == "hd" and Shaders.hd_available()
	world.add_child(arena)
	arena.build()
	if Zones.current != "":
		print("Zone '%s' built in %d ms" % [Zones.current, Time.get_ticks_msec() - t0])
	else:
		print("Level '%s' built in %d ms" % [Levels.current, Time.get_ticks_msec() - t0])
	if Zones.current != "":
		_zone_spawn_point(args)
	player = PlayerScript.new()
	player.name = "Player"
	world.add_child(player)
	player.global_position = arena.player_spawn + Vector3.UP * arena.height_at(arena.player_spawn.x, arena.player_spawn.z)
	player.rotation.y = arena.player_yaw
	player.autobot = autotest
	if autotest:
		stuck_watch = load("res://scripts/stuck_watch.gd").new()
		stuck_watch.player = player
		stuck_watch.arena = arena
		world.add_child(stuck_watch)
	player.godmode = args.has("--godmode")
	player.died.connect(_on_player_died)
	waves = WavesScript.new()
	waves.name = "Waves"
	waves.spawn_points = arena.spawn_points
	waves.player = player
	# campaign: holdouts start waves when they're triggered
	waves.auto_start = Zones.current == ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--wave="):
			# debug: start later in the escalation so every enemy type appears
			waves.wave = maxi(int(a.get_slice("=", 1)) - 1, 0)
	world.add_child(waves)
	if stuck_watch:
		stuck_watch.waves = waves
	if Zones.current != "":
		campaign = CampaignScript.new()
		campaign.name = "Campaign"
		campaign.main = self
		campaign.arena = arena
		campaign.player = player
		campaign.waves = waves
		world.add_child(campaign)
	menu_cam = Camera3D.new()
	menu_cam.fov = 60.0
	menu_cam.far = 920.0
	menu_cam.process_mode = Node.PROCESS_MODE_ALWAYS
	world.add_child(menu_cam)
	var hud_layer := CanvasLayer.new()
	add_child(hud_layer)
	hud = HudScript.new()
	hud.player = player
	hud.waves = waves
	hud.main = self
	hud.campaign = campaign
	hud_layer.add_child(hud)
	if campaign:
		var ch := CampaignHud.new()
		ch.campaign = campaign
		ch.player = player
		ch.main = self
		hud_layer.add_child(ch)
	var ui_layer := CanvasLayer.new()
	ui_layer.layer = 5
	add_child(ui_layer)
	ui = UiScript.new()
	ui.main = self
	ui.settings = settings
	ui_layer.add_child(ui)
	if campaign:
		campaign.setup()
		director = campaign.director
	waves.wave_started.connect(func(n):
		if waves.defense != null:
			var h: Node = waves.defense
			hud.show_banner("WAVE %d / %d" % [h.waves_done + 1, h.wave_count], "%d hostiles inbound" % waves.remaining(), 2.0)
		else:
			hud.show_banner("WAVE %d" % n, _wave_subtitle(n), 3.5 if n == 1 else 3.0))
	waves.wave_started.connect(_on_wave_started)
	waves.wave_cleared.connect(_on_wave_cleared)
	waves.announce.connect(func(t): hud.show_banner("WARNING", t, 4.0))
	settings.changed.connect(apply_settings)
	get_viewport().size_changed.connect(_apply_render_scale)
	apply_settings("*")
	EnemyFactory.warm_up(self)
	Growth.warm_up(self, Growth.KINDS if campaign else ["cache", "cell"])
	hooks.start_tests()
	if not hooks.showcase.is_empty():
		autotest_limit = 0.0
		for c in hooks.showcase:
			autotest_limit += float(TestHooks.Showcase.clip(c).dur)
		waves.intermission = 2.0
	if hooks.card_level != "":
		state = "card"
		get_tree().paused = true
		menu_cam.current = true
		hud.visible = false
	elif autotest or SettingsScript.quick_start or practice:
		SettingsScript.quick_start = false
		start_game()
		if practice:
			add_child(load("res://scripts/field_guide/practice.gd").new())
	else:
		go_home_screen()


## --at=<poi>: start a zone at one of its points of interest (zone.pois();
## underscores stand for spaces, as in --at=pass_0).
func _zone_spawn_point(args: PackedStringArray) -> void:
	for a in args:
		if not a.begins_with("--at="):
			continue
		var at := a.get_slice("=", 1).replace("_", " ")
		var pois: Dictionary = arena.pois()
		if pois.has(at):
			arena.player_spawn = pois[at]
			if arena.player_spawn.y < 0.0:   # start_game() adds the ground's height to this
				arena.player_spawn.y = maxf(arena.player_spawn.y - arena.height_at(arena.player_spawn.x, arena.player_spawn.z), 0.0)
			arena.player_yaw = 0.0
		else:
			push_error("zone '%s' has no point '%s' (it has: %s)" % [Zones.current, at, ", ".join(pois.keys())])


## Called by a test (res://tests/<name>.gd) when it is done, with its failure
## count; see TestHooks.test_finished().
func test_finished(fails: int) -> void:
	hooks.test_finished(fails)


func _on_device_changed(using_pad: bool) -> void:
	# controllers drive the menus by focus, so hide the pointer
	if state != "playing":
		Input.mouse_mode = Input.MOUSE_MODE_HIDDEN if using_pad else Input.MOUSE_MODE_VISIBLE
	ui.on_device_changed(using_pad)


func _menu_mouse_mode() -> int:
	return Input.MOUSE_MODE_HIDDEN if Gamepad.active else Input.MOUSE_MODE_VISIBLE


# ---------------------------------------------------------------- settings

## Settings that rebuild the level. The settings screen locks them during a
## run, since rebuilding would end it.
const REBUILD_KEYS := ["vegetation", "models", "materials"]


func _apply_render_scale() -> void:
	var vp := get_viewport()
	var pixels := vp.get_visible_rect().get_area()
	vp.scaling_3d_scale = SettingsScript.scale_for(pixels, settings.get_v("render_scale"), settings.get_v("pixel_limit"))


func apply_settings(key: String = "*") -> void:
	var s := settings
	if key == "level":
		return   # takes effect through deploy(), which rebuilds the scene
	if key in REBUILD_KEYS:
		if run_active():
			return   # saved; the next deploy builds with it
		# the level is built once at load, so rebuild it
		SettingsScript.quick_start = false
		get_tree().paused = false
		get_tree().call_deferred("reload_current_scene")
		return
	atmosphere.apply_quality(s)
	if campaign:
		# the campaign's clock sets the time of day
		if key == "*" or key == "flashlight_auto":
			if s.get_v("flashlight_auto"):
				player.set_flashlight(campaign.clock.phase == "night")
	elif key == "*" or key == "time_of_day":
		var tod: String = s.get_v("time_of_day")
		atmosphere.apply_time_of_day(tod)
		if s.get_v("flashlight_auto"):
			player.set_flashlight(tod == "night")
	if key == "flashlight_auto" and s.get_v("flashlight_auto") and not campaign:
		player.set_flashlight(s.get_v("time_of_day") == "night")
	arena.set_grass_density(s.get_v("grass_density"))
	Shaders.set_wind(1.0 if s.get_v("wind") else 0.0)
	Decals.enabled = s.get_v("decals")
	# viewport / upscaling / anti-aliasing
	var vp := get_viewport()
	var up: int = s.get_v("upscaler")
	if up >= 3 and RenderingServer.get_current_rendering_driver_name() != "metal":
		up -= 2   # MetalFX needs the Metal renderer: use the matching FSR
	vp.scaling_3d_mode = [Viewport.SCALING_3D_MODE_BILINEAR, Viewport.SCALING_3D_MODE_FSR, Viewport.SCALING_3D_MODE_FSR2,
		Viewport.SCALING_3D_MODE_METALFX_SPATIAL, Viewport.SCALING_3D_MODE_METALFX_TEMPORAL][up]
	_apply_render_scale()
	vp.mesh_lod_threshold = 1.0 if s.get_v("fine_detail") else 4.0
	var aa: int = s.get_v("aa")
	# temporal upscalers do their own anti-aliasing
	var temporal := up == 2 or up == 4
	vp.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X, Viewport.MSAA_DISABLED, Viewport.MSAA_DISABLED][aa] if not temporal else Viewport.MSAA_DISABLED
	var ssaa := Viewport.SCREEN_SPACE_AA_DISABLED
	if not temporal and aa == 1:
		ssaa = Viewport.SCREEN_SPACE_AA_FXAA
	elif not temporal and aa == 5:
		ssaa = Viewport.SCREEN_SPACE_AA_SMAA
	vp.screen_space_aa = ssaa
	vp.use_taa = aa == 4 and not temporal
	vp.use_debanding = true
	vp.positional_shadow_atlas_size = 4096 if int(s.get_v("shadows")) >= 3 else 2048
	# display
	if not autotest:
		var want_fs: bool = s.get_v("fullscreen")
		var is_fs := DisplayServer.window_get_mode() in [DisplayServer.WINDOW_MODE_FULLSCREEN, DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN]
		if want_fs != is_fs:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if want_fs else DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if s.get_v("vsync") else DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = int(s.get_v("max_fps"))
	# gameplay
	player.base_fov = s.get_v("fov")
	player.mouse_sens = s.get_v("sensitivity")
	player.invert_y = s.get_v("invert_y")
	if key == "*" or key == "difficulty":
		# a campaign keeps the difficulty it was started on
		Difficulty.level = campaign.difficulty if campaign else s.get_v("difficulty")
		if run_active():
			run_difficulty = Difficulty.easier(run_difficulty, Difficulty.level)
		_load_stats()
		if ui and ui.current == "home":
			ui.show_screen("home")
	player.pad_look_speed = s.get_v("pad_look_speed")
	player.pad_invert_y = s.get_v("pad_invert_y")
	player.pad_deadzone = s.get_v("pad_deadzone")
	player.aim_assist = s.get_v("aim_assist")
	player.crouch_toggle = s.get_v("crouch_mode") == "toggle"
	player.aim_toggle = s.get_v("aim_mode") == "toggle"
	Gamepad.rumble_enabled = s.get_v("rumble")
	# audio
	soundscape.apply_settings(s)


# ---------------------------------------------------------------- states

func go_home_screen() -> void:
	state = "home"
	get_tree().paused = true
	menu_cam.current = true
	Input.mouse_mode = _menu_mouse_mode()
	ui.show_screen("home")


func set_menu_state(s: String) -> void:
	state = s


## Mission screen: start `level_id` on `diff`. A level other than the one
## built behind the menu means reloading the scene with it.
func deploy(level_id: String, diff: String) -> void:
	settings.set_v("difficulty", diff)
	if level_id == Levels.current:
		for c in get_tree().get_nodes_in_group("ammo_cache"):
			c.reset_refills()
		start_game()
		return
	settings.set_v("level", level_id)
	state = "loading"
	var lv: Dictionary = Levels.info(level_id)
	ui.show_loading(level_id, lv.name, "WAVE DEFENSE", lv.blurb)
	# let the loading screen draw before the (blocking) level build
	await get_tree().process_frame
	await get_tree().process_frame
	SettingsScript.quick_start = true
	get_tree().paused = false
	get_tree().reload_current_scene()


func start_game() -> void:
	state = "playing"
	if not game_started:
		run_difficulty = Difficulty.level
	game_started = true
	player.camera.current = true
	get_tree().paused = false
	ui.show_screen("")
	if not autotest:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if campaign:
		campaign.play_opening()


func pause_game() -> void:
	if state != "playing":
		return
	state = "pause"
	get_tree().paused = true
	Input.mouse_mode = _menu_mouse_mode()
	ui.show_screen("pause")


func resume_game() -> void:
	state = "playing"
	get_tree().paused = false
	ui.show_screen("")
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## A run is in progress (it may be paused).
func run_active() -> bool:
	return game_started and state != "dead"


func restart() -> void:
	if campaign:
		campaign.respawn()
		return
	_record_run()
	SettingsScript.quick_start = true
	get_tree().paused = false
	get_tree().reload_current_scene()


func go_home() -> void:
	_record_run()
	if campaign:
		if player.is_alive():
			campaign.save()
		if CampaignSave.path == HUNT_SLOT:
			CampaignSave.path = CampaignSave.DEFAULT_PATH
		Zones.current = ""
	SettingsScript.quick_start = false
	get_tree().paused = false
	get_tree().reload_current_scene()


func _on_player_died() -> void:
	if campaign:
		state = "dead"
		Input.mouse_mode = _menu_mouse_mode()
		campaign.on_player_died()
		if not autotest:
			get_tree().create_timer(1.2).timeout.connect(func():
				if state == "dead":
					ui.show_campaign_dead(campaign.respawn_outpost().get("name", "outpost")))
		return
	state = "dead"
	Input.mouse_mode = _menu_mouse_mode()
	var prev := Vector2i(best_wave, best_score)
	new_best = _record_run()
	_prev_best = prev
	if autotest:
		print("AUTOTEST: player died at wave %d, kills %d, score %d, t=%.1f" % [waves.wave, player.kills, player.score, autotest_time])
	else:
		var t := get_tree().create_timer(1.2)
		t.timeout.connect(_show_dead_screen)


## campaign.respawn() put the player back on its feet.
func on_campaign_respawned() -> void:
	state = "playing"
	get_tree().paused = false
	ui.show_screen("")
	if not autotest:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


# ---------------------------------------------------------------- campaign

## Home screen > Campaign > Continue / New campaign: build the save's zone.
func start_campaign(new: bool, diff: String) -> void:
	var d: Dictionary = {} if new else CampaignSave.read()
	if new:
		CampaignSave.delete()
	Zones.current = str(d.get("player", {}).get("zone", "jungle")) if not d.is_empty() else "jungle"
	Zones.difficulty = diff if new else str(d.get("meta", {}).get("difficulty", diff))
	CampaignScript.start_new = new
	state = "loading"
	ui.show_loading(Zones.info().level, Zones.info().name, "CAMPAIGN", Zones.info().brief)
	await get_tree().process_frame
	await get_tree().process_frame
	SettingsScript.quick_start = true
	get_tree().paused = false
	get_tree().reload_current_scene()


## Campaign won: the ending summary (campaign.finish()).
func show_campaign_ending() -> void:
	state = "ending"
	get_tree().paused = true
	Input.mouse_mode = _menu_mouse_mode()
	ui.show_screen("ending")


## Campaign: the dropship to another zone (campaign.fly() saved first).
func fly_to(dest: String) -> void:
	Zones.current = dest
	state = "loading"
	ui.show_loading(Zones.info().level, Zones.info().name, "DROPSHIP INBOUND", Zones.info().brief)
	await get_tree().process_frame
	await get_tree().process_frame
	SettingsScript.quick_start = true
	get_tree().paused = false
	get_tree().reload_current_scene()


## Campaign: an outpost terminal (loadout, upgrades, wait).
func open_terminal() -> void:
	if state != "playing" or not campaign:
		return
	state = "terminal"
	get_tree().paused = true
	Input.mouse_mode = _menu_mouse_mode()
	ui.show_screen("terminal")


## Campaign log, from the pause menu.
func open_log() -> void:
	if state != "pause" or not campaign:
		return
	state = "log"
	ui.show_screen("log")


func open_map() -> void:
	if state != "playing" or not campaign:
		return
	state = "map"
	get_tree().paused = true
	Input.mouse_mode = _menu_mouse_mode()
	ui.show_screen("map")


func _show_dead_screen() -> void:
	if state == "dead":
		ui.show_dead(waves.wave, player.kills, player.score, new_best, _prev_best)


func _input(event: InputEvent) -> void:
	if autotest:
		return
	var key := event as InputEventKey
	var pressed_key := key != null and key.pressed and not key.echo
	if state == "playing" and event is InputEventMouseButton and event.pressed \
			and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if state != "playing" and event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_HIDDEN:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if pressed_key and key.physical_keycode in [KEY_BRACKETLEFT, KEY_BRACKETRIGHT] and state == "playing":
		var f := 1.12 if key.physical_keycode == KEY_BRACKETRIGHT else 1.0 / 1.12
		settings.set_v("sensitivity", clampf(float(settings.get_v("sensitivity")) * f, 0.0005, 0.008))
		player.notify("Mouse sensitivity: %.2f" % (float(settings.get_v("sensitivity")) * 400.0))


## Menu / pause navigation. Unhandled, so an open dropdown gets B / Esc first.
func _unhandled_input(event: InputEvent) -> void:
	if autotest or event.is_echo():
		return
	var pause := event.is_action_pressed("pause")
	var back := event.is_action_pressed("ui_cancel")
	match state:
		"playing":
			if pause:
				pause_game()
				get_viewport().set_input_as_handled()
			elif campaign and event.is_action_pressed("map"):
				open_map()
				get_viewport().set_input_as_handled()
			elif campaign and event.is_action_pressed("track_next"):
				campaign.track_next()
				get_viewport().set_input_as_handled()
		"cutscene":
			if pause or back:
				campaign.cutscene.end()
				get_viewport().set_input_as_handled()
		"map", "terminal":
			if pause or back or event.is_action_pressed("map"):
				resume_game()
				get_viewport().set_input_as_handled()
		"log":
			if pause or back:
				state = "pause"
				ui.show_screen("pause")
				get_viewport().set_input_as_handled()
		"pause":
			if pause or back:
				resume_game()
				get_viewport().set_input_as_handled()
		"settings", "controls", "mission", "campaign":
			if pause or back:
				ui.go_back()
				get_viewport().set_input_as_handled()
		"dead":
			if event is InputEventKey and event.pressed and (event as InputEventKey).physical_keycode == KEY_R:
				restart()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and state == "playing" and not autotest:
		pause_game()
	elif what == NOTIFICATION_WM_CLOSE_REQUEST:
		_record_run()
		_save_campaign()
		if not get_tree().auto_accept_quit:
			finish()


func _save_campaign() -> void:
	if campaign and game_started and player.is_alive():
		campaign.save()


func quit_game() -> void:
	_record_run()
	_save_campaign()
	finish()


## Allow the mixer to release its references before the engine tears down
## the resource cache. Headless simulations have no transports to drain.
func finish(code := 0) -> void:
	if _quitting:
		return
	_quitting = true
	if not soundscape.tracks.is_empty():
		set_process(false)
		get_tree().paused = true
		soundscape.set_process(false)
		get_tree().call_group("game_audio", "stop")
		await get_tree().create_timer(0.25).timeout
	get_tree().quit(code)


func _process(delta: float) -> void:
	if hooks.card_level != "":
		hooks.run_card_render(delta)
		return
	if not game_started and menu_cam.current:
		# Drift along a short arc centred on the authored card composition.
		# A full orbit runs through trees, city blocks and the ship's ribs.
		_orbit_t += delta * 0.085
		var shot: Array = Levels.info().card_shot
		var focus: Vector3 = shot[1]
		var offset: Vector3 = shot[0] - focus
		menu_cam.global_position = focus + offset.rotated(Vector3.UP, sin(_orbit_t) * 0.105)
		menu_cam.look_at(focus, Vector3.UP)
		menu_cam.rotate_y(0.18)  # leave room for the menu on the left
	if not autotest:
		return
	hooks.process_autotest(delta)


# ---------------------------------------------------------------- stats

func _load_stats() -> void:
	var b := SaveData.best_for(Levels.current, Difficulty.level)
	best_wave = b[0]
	best_score = b[1]


## Saves this run's wave and score if they beat the best for this level on
## the run's difficulty. Called once per run: on death, and when leaving or
## quitting mid-run. Returns true for a new best.
func _record_run() -> bool:
	if not game_started or _run_recorded or autotest or practice or waves == null or waves.wave <= 0 or Zones.current != "":
		return false
	_run_recorded = true
	var diff := run_difficulty if run_difficulty != "" else Difficulty.level
	if not SaveData.record_best(Levels.current, diff, waves.wave, player.score):
		return false
	_load_stats()
	return true


# ---------------------------------------------------------------- waves

func _on_wave_started(n: int) -> void:
	WeaponPickup.on_wave_started(get_tree(), n)
	for c in get_tree().get_nodes_in_group("ammo_cache"):
		c.on_wave_started(n)


## Between waves. Before every stalker swarm (each 5th wave) the armory and
## ammo caches restock, so the break before it is the time to resupply.
func _on_wave_cleared(n: int) -> void:
	var restocked := WeaponPickup.restocks_before(n + 1)
	if restocked:
		WeaponPickup.restock_rack(get_tree())
		for c in get_tree().get_nodes_in_group("ammo_cache"):
			c.restock()
	if waves.defense != null:
		var h: Node = waves.defense
		if h.waves_done + 1 < h.wave_count:
			hud.show_banner("WAVE CLEARED", "Caches refilled · Swarm inbound" if restocked else "Regroup and resupply", 2.5)
		return
	if restocked:
		hud.show_banner("WAVE %d CLEARED" % n, "Armory restocked · ammo caches refilled\nStalker swarm next: resupply now", 5.0)
	else:
		hud.show_banner("WAVE %d CLEARED" % n, Levels.info().resupply, 3.5)


func _wave_subtitle(n: int) -> String:
	var s := "%d hostiles inbound" % waves.remaining()
	if n == 1 and Levels.info().get("intro", "") != "":
		s += "\n" + Levels.info().intro
	elif waves.is_swarm(n):
		s = "STALKER SWARM  ·  " + s + "\nThey're fast: hold high ground or a doorway"
	return s
