extends RefCounted
## Automated test mode (README "Automated test mode"): the --test runner, the
## autotest progress lines and time limit, and the debug drivers behind
## --shots, --showcase, --gallery and --card. main.gd owns one and calls it
## from _ready() / _process(); everything here acts on the running game
## through `main`.

const Levels = preload("res://scripts/levels.gd")
const EnemyFactory = preload("res://scripts/enemy_factory.gd")
const SettingsScript = preload("res://scripts/settings.gd")
const Showcase = preload("res://scripts/showcase.gd")

var main: Node

## --shots=<dir>: where the timed screenshot helper writes ("" = off).
var shot_dir := ""
var _shot_i := 0
## --card=<level>: render that level's mission-screen card image and quit.
var card_level := ""
var _card_t := 0.0
var showcase: Array = []
var _sc_t := 0.0
## Test scripts still to run (--test=a,b or the older --padtest style flags),
## one after another, and the failures counted so far. See start_tests().
## Static, so a test may reload the scene (leave a run, deploy another level)
## and carry on: the queue and the count survive, and the new scene's hooks
## don't start the tests over.
static var _tests: Array = []
static var _test_fails := 0
static var _tests_started := false


## The seed of this process's game RNG (--seed=N, else a random one), or -1
## outside a test or bot run.
static var run_seed := -1


## Seed the global RNG once per process, before anything draws from it, and
## say which seed it was. With one worker thread and synchronous navigation
## maps (tools/godot.py sets both), a --fixed-fps run is then a pure function
## of the code and the seed: the same seed replays a failure tick for tick.
static func seed_run(args: PackedStringArray) -> void:
	if run_seed >= 0:
		return   # a test reloading the scene carries on with the same sequence
	var wanted := ""
	var testing := false
	for a in args:
		if a.begins_with("--seed="):
			wanted = a.get_slice("=", 1)
		elif a in ["--autotest", "--thorn-practice", "--padtest", "--weapontest", "--navtest"] or a.begins_with("--test="):
			testing = true
	if wanted == "" and not testing:
		return
	run_seed = int(wanted) if wanted != "" else randi() % 1000000
	seed(run_seed)
	print("SEED %d" % run_seed)


## Folds the fighters' state into one number each AUTOTEST line, so two runs
## can be compared: equal sim= up to t means the same game up to t.
var _sim := 0


func _fingerprint() -> int:
	var p: Node3D = main.player
	_sim = hash([_sim, p.global_position, p.health, p.shield, p.kills, p.score])
	for e in main.get_tree().get_nodes_in_group("enemy"):
		_sim = hash([_sim, e.global_position, e.health])
	return _sim


func _init(m: Node) -> void:
	main = m
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			shot_dir = a.get_slice("=", 1)
		elif a.begins_with("--showcase="):
			showcase = Array(a.get_slice("=", 1).split(","))
		elif a.begins_with("--card="):
			card_level = a.get_slice("=", 1)


# ---------------------------------------------------------------- test runner

## Test hooks: `--test=<name>[,<name>...]` loads res://tests/<name>.gd (the
## older `--padtest`, `--weapontest`, `--views` and `--navtest` flags still
## work). Tests run one after another; each ends by calling
## main.test_finished().
func start_tests() -> void:
	if _tests_started:
		return
	_tests_started = true
	var args := OS.get_cmdline_user_args()
	for a in args:
		if a.begins_with("--test="):
			for n in a.get_slice("=", 1).split(",", false):
				if not _tests.has(n):
					_tests.append(n)
	for n in ["padtest", "weapontest", "views", "navtest"]:
		if args.has("--" + n) and not _tests.has(n):
			_tests.append(n)
	if not _tests.is_empty():
		_next_test.call_deferred()


## A test is done, with its failure count. Starts the next test, or quits
## with the total failures once every test has run.
func test_finished(fails: int) -> void:
	_test_fails += fails
	if _tests.is_empty():
		main.finish(_test_fails)
	else:
		_next_test.call_deferred()


func _next_test() -> void:
	var n: String = _tests.pop_front()
	# a path of its own is a probe (tools/probe.py)
	var path := n if n.is_absolute_path() else "res://tests/%s.gd" % n
	if not ResourceLoader.exists(path):
		push_error("unknown test '%s': no %s" % [n, path])
		test_finished(1)
		return
	var script: Script = load(path)
	if script == null or not script.can_instantiate():
		push_error("test '%s' failed to load (%s)" % [n, path])
		test_finished(1)
		return
	print("TEST %s" % n)
	var t: Node = script.new()
	t.main = main
	main.add_child(t)


# ---------------------------------------------------------------- autotest

## One autotest frame: the debug drivers, a progress line every 300 frames,
## and the DONE line + quit at the time limit (or soon after dying).
func process_autotest(delta: float) -> void:
	var waves: Node = main.waves
	var player: Node = main.player
	main.autotest_time += delta
	_take_shots()
	_run_showcase(delta)
	_run_gallery()
	if Engine.get_process_frames() % 300 == 0:
		print("AUTOTEST t=%.1f wave=%d alive_enemies=%d remaining=%d kills=%d hp=%.0f sh=%.0f fps=%d sim=%08x" % [
			main.autotest_time, waves.wave, main.get_tree().get_nodes_in_group("enemy").size(), waves.remaining(),
			player.kills, player.health, player.shield, Engine.get_frames_per_second(), _fingerprint()])
		if OS.get_cmdline_user_args().has("--debug") and waves.remaining() <= 2:
			for e in main.get_tree().get_nodes_in_group("enemy"):
				print("   %s pos=%s vel=%s state=%s los=%s navfin=%s goal=%s next=%s floor=%s" % [e.type, e.global_position.snapped(Vector3.ONE * 0.1), e.velocity.snapped(Vector3.ONE * 0.1), e.state, e.los, e.agent.is_navigation_finished(), e.goal.snapped(Vector3.ONE * 0.1), e.agent.get_next_path_position().snapped(Vector3.ONE * 0.1), e.is_on_floor()])
			print("   player=%s" % player.global_position.snapped(Vector3.ONE * 0.1))
	var zone_done: bool = main.campaign != null and main.campaign.objectives.all(func(o): return o.is_complete())
	if main.autotest_time >= main.autotest_limit or zone_done \
			or (main.state == "dead" and main.campaign == null and main.autotest_time > 3.0 and not player.godmode):
		var camp := ""
		if main.campaign:
			var n: int = main.campaign.objectives.filter(func(o): return o.is_complete()).size()
			camp = " objectives=%d deaths=%d zone_done=%s" % [n, main.campaign.deaths, n == main.campaign.objectives.size()]
		print("AUTOTEST DONE: wave=%d kills=%d score=%d alive=%s nodes=%d stuck=%d stalls=%d%s" % [waves.wave, player.kills, player.score, player.alive,
			main.get_tree().get_node_count(), main.stuck_watch.reported.size() if main.stuck_watch else 0,
			main.stuck_watch.stalls if main.stuck_watch else 0, camp])
		main.finish()


func _run_showcase(delta: float) -> void:
	if showcase.is_empty():
		return
	_sc_t += delta
	var t := _sc_t
	for name in showcase:
		var c := Showcase.clip(name)
		if t <= float(c.dur) or name == showcase[-1]:
			if name == "fps":
				main.player.camera.current = true
				main.hud.visible = true
			else:
				var s := Showcase.sample(c, t)
				var menu_cam: Camera3D = main.menu_cam
				menu_cam.current = true
				main.hud.visible = false
				menu_cam.fov = 62.0
				menu_cam.global_position = s[0]
				menu_cam.look_at(s[1], Vector3.UP)
			return
		t -= float(c.dur)


## Debug: --gallery lines up one of each enemy type in front of a frozen
## player and steps through hip fire / aim on both weapons (pair with --shots).
var _gallery_step := -1


func _run_gallery() -> void:
	if not OS.get_cmdline_user_args().has("--gallery"):
		return
	var player: CharacterBody3D = main.player
	var arena: Node3D = main.arena
	var live := OS.get_cmdline_user_args().has("--live")
	if _gallery_step < 0:
		_gallery_step = 0
		main.waves.set_physics_process(false)
		player.autobot = false
		player.scripted = true
		player.rotation.y += PI
		var p: Vector3 = arena.player_spawn
		var spots := [[-2.6, 5.5, "stalker"], [-0.6, 8.5, "trooper"], [1.6, 7.0, "trooper"], [-3.8, 12.0, "bulwark"], [3.8, 11.0, "lancer"], [0.8, 14.5, "trooper"]]
		var fwd := -player.global_transform.basis.z
		var right := player.global_transform.basis.x
		for sp in spots:
			var e := EnemyFactory.create(sp[2], 4, "lineup", spots.find(sp))
			main.world.add_child(e)
			var q: Vector3 = p + right * float(sp[0]) + fwd * float(sp[1])
			q.y = arena.height_at(q.x, q.z) + 0.2
			e.global_position = q
			e.rotation.y = player.rotation.y
			if live:
				e.player = player
		return
	var t: float = main.autotest_time
	if live:
		# enemies close in on a frozen player for a few seconds, then the bot fights back
		if t >= 7.0 and not player.autobot:
			player.scripted = false
			player.autobot = true
		return
	var steps := [[3.0, false, 0], [5.0, true, 0], [7.0, false, 1], [9.0, true, 1]]
	for st in steps:
		if t >= st[0]:
			player.in_aim = st[1]
			player.in_select = st[2]
	# then visit the armory (pick up the Breacher) and the alien cache
	if t >= 10.0 and _gallery_step == 0:
		_gallery_step = 1
		player.in_aim = false
		for r in main.get_tree().get_nodes_in_group("weapon_rack"):
			if r.rack_id == "breacher":
				_gallery_face(r.global_position, 1.3, 0.25)
	elif t >= 12.0 and _gallery_step == 1:
		_gallery_step = 2
		if player.interact_target:
			player.combat.take(player.interact_target)
		player.rotation.y += PI * 0.85
	elif t >= 14.0 and _gallery_step == 2:
		_gallery_step = 3
		for c in main.get_tree().get_nodes_in_group("ammo_cache"):
			if c.family == "alien":
				_gallery_face(c.global_position, 4.0, -0.15)


func _gallery_face(target: Vector3, dist: float, pitch: float) -> void:
	var player: CharacterBody3D = main.player
	var arena: Node3D = main.arena
	var dir := (target - player.global_position)
	dir.y = 0.0
	dir = dir.normalized()
	var at := target - dir * dist
	at.y = maxf(arena.height_at(at.x, at.z), target.y - 1.45 if target.y > 1.0 else arena.height_at(at.x, at.z)) + 0.05
	player.global_position = at
	player.velocity = Vector3.ZERO
	player.rotation.y = atan2(-dir.x, -dir.z)
	player.head.rotation.x = pitch


## Screenshot helper for automated visual checks: --shots=<dir>
func _take_shots() -> void:
	if shot_dir == "":
		return
	var times := [3.0, 6.0, 9.0, 11.0, 13.0, 15.0, 17.0]
	var menus := true
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot-times="):
			times = Array(a.get_slice("=", 1).split(",")).map(func(x): return float(x))
			menus = false
	if _shot_i < times.size() and main.autotest_time >= times[_shot_i]:
		var img: Image = main.get_viewport().get_texture().get_image()
		img.save_png("%s/shot_%d.png" % [shot_dir, _shot_i])
		print("saved shot %d" % _shot_i)
		_shot_i += 1
		if not menus:
			return
		var ui: Control = main.ui
		if _shot_i == 3:
			main.menu_cam.current = true
			main.game_started = false
			main.hud.visible = false
			ui.show_screen("home")
		elif _shot_i == 4:
			ui.show_screen("settings")
			if OS.get_cmdline_user_args().has("--shot-controls"):
				ui.tabs.current_tab = 3   # Controller
		elif _shot_i == 5:
			ui.show_screen("controls")
		elif _shot_i == 6:
			ui.open_mission()


# ---------------------------------------------------------------- level cards

## --card=<level>: Ultra graphics and the level's card time of day. Card runs
## never save settings, so this doesn't touch the player's own.
## While framing a new card, --card-shot=x,y,z,tx,ty,tz and --card-tod=dusk
## override the level's entry; --card-out=<path> writes somewhere else.
func setup_card_render() -> void:
	var settings: Node = main.settings
	settings.values["level"] = card_level
	settings.values["time_of_day"] = Levels.info(card_level).get("card_tod", "day")
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--card-tod="):
			settings.values["time_of_day"] = a.get_slice("=", 1)
	settings.values["preset"] = "ultra"
	for k in SettingsScript.PRESETS.ultra.keys():
		settings.values[k] = SettingsScript.PRESETS.ultra[k]
	settings.values["fullscreen"] = false
	settings.values["show_fps"] = false


## Holds the card camera while shaders compile and lighting settles, then
## saves a 960x540 JPEG to the level's `card` path and quits.
func run_card_render(delta: float) -> void:
	var shot: Array = Levels.info().card_shot
	var out := ProjectSettings.globalize_path(Levels.info().card)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--card-shot="):
			var f := a.get_slice("=", 1).split_floats(",")
			shot = [Vector3(f[0], f[1], f[2]), Vector3(f[3], f[4], f[5])]
		elif a.begins_with("--card-out="):
			out = a.get_slice("=", 1)
	var menu_cam: Camera3D = main.menu_cam
	menu_cam.fov = 55.0
	menu_cam.global_position = shot[0]
	menu_cam.look_at(shot[1], Vector3.UP)
	main.ui.visible = false
	_card_t += delta
	if _card_t < 6.0:
		return
	var img: Image = main.get_viewport().get_texture().get_image()
	img.resize(960, 540, Image.INTERPOLATE_LANCZOS)
	DirAccess.make_dir_recursive_absolute(out.get_base_dir())
	var err := img.save_jpg(out, 0.88)
	print("Card for '%s' saved to %s (%s)" % [Levels.current, out, error_string(err)])
	main.finish()
