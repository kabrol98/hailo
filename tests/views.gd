extends Node
## Fixed-camera stills for comparing visual changes (before / after, presets,
## time of day), every view × time of day in one Godot launch. Needs a real
## renderer (not --headless):
##   godot -- --autotest --godmode --views --shots=<dir> [--level=<id>]
##          [--tod=day,dusk,night] [--only=fps,card] [--preset=ultra]
##          [--view=name:x,y,z,tx,ty,tz[,fov]]... [--views-file=views.json]
##          [--settle=N]
## tools/shots.sh wraps this and builds a contact sheet.
##
## Views: "fps" (first person, with the HUD), "card" (the level's card_shot),
## then the level's own "views" list from scripts/levels.gd, or, for a level
## without one, four orbit views around its menu_orbit. --view / --views-file
## replace those defaults (add --view=fps / --view=card to keep those two).
## --only=a,b filters by name.
##
## Files: view_<name>.png with one time of day, view_<tod>_<name>.png with
## several. Prints "saved view <name> [<tod>] <path>" per file.
##
## --zone-clock (in a zone): set each time of day through the campaign clock
## (atmosphere.apply_clock, as the campaign shows it) instead of the level's
## presets. Adds "dawn" and restores sandstorm or blizzard fog after each jump.
## In a campaign zone a time of day can also be a clock time, as the
## campaign's clock lights it: --tod=clock0.92,clock0.2 (dawn, day; 0.5 is
## dusk, 0.6 night).
##
## --views-file is JSON, either {"name": [x,y,z,tx,ty,tz(,fov)], ...} or
## [{"name": "n", "pos": [x,y,z], "target": [x,y,z], "fov": 62}, ...].

const Levels = preload("res://scripts/levels.gd")
const Zones = preload("res://scripts/campaign/zones.gd")

var main: Node

const DEFAULT_FOV := 62.0
const CARD_FOV := 55.0   # same as test_hooks.gd's card render
## frames to wait after moving the camera, and after changing time of day
## (volumetric fog, the sky's radiance map and SDFGI need a moment to settle)
var settle := 10
var tod_settle := 40
## --zone-clock: clock times for each time of day.
const ZONE_CLOCK := {"dawn": 0.95, "day": 0.2, "dusk": 0.55, "night": 0.75}
var zone_clock := false
## macOS stops drawing a window that is hidden or covered (by a fullscreen
## app, say) while the game keeps ticking, so a run can stall between shots.
## Raise the window after STALL_RAISE s without a frame; give up after STALL_QUIT.
const STALL_RAISE := 4.0
const STALL_QUIT := 45.0
var _last_draw := 0
var _raised := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_last_draw = Time.get_ticks_msec()
	RenderingServer.frame_post_draw.connect(func(): _last_draw = Time.get_ticks_msec())
	_run.call_deferred()


func _process(_delta: float) -> void:
	var idle := (Time.get_ticks_msec() - _last_draw) / 1000.0
	if idle > STALL_QUIT:
		push_error("views: no frame drawn for %d s; the Godot window is probably hidden or covered. Giving up." % int(idle))
		get_tree().quit(3)
	elif idle > STALL_RAISE and not _raised:
		_raised = true
		print("views: no frame drawn for %d s (window hidden or covered?); bringing it to the front" % int(idle))
		DisplayServer.window_move_to_foreground()
	elif idle < 1.0:
		_raised = false


func _run() -> void:
	var dir: String = main.hooks.shot_dir
	var only: Array = []
	var tods: Array = []
	var custom: Array = []
	var bad := false
	for a in OS.get_cmdline_user_args():
		var val := a.get_slice("=", 1)
		if a.begins_with("--only="):
			only = Array(val.split(",", false))
		elif a.begins_with("--tod="):
			tods = Array(val.split(",", false))
		elif a.begins_with("--settle="):
			settle = maxi(int(val), 1)
			tod_settle = settle * 4
		elif a.begins_with("--view="):
			var v := _parse_view_arg(val)
			if v.is_empty():
				bad = true
			else:
				custom.append(v)
		elif a.begins_with("--level=") and not Levels.has(val):
			push_error("views: unknown level '%s' (%s)" % [val, ", ".join(PackedStringArray(Levels.ids()))])
			bad = true
		elif a == "--zone-clock":
			zone_clock = Zones.current != ""
		elif a.begins_with("--views-file="):
			var vs := _load_views_file(val)
			if vs.is_empty():
				bad = true
			custom.append_array(vs)
	if dir == "":
		push_error("views: --shots=<dir> is required")
		bad = true
	# frame_post_draw never fires without a renderer, so this would hang
	if DisplayServer.get_name() == "headless":
		push_error("views: needs a renderer; run it without --headless")
		bad = true
	if bad:
		get_tree().quit(2)
		return
	DirAccess.make_dir_recursive_absolute(dir)
	if tods.is_empty():
		tods = [str(main.settings.get_v("time_of_day"))]
	for t in tods:
		if str(t).begins_with("clock") and Zones.current != "":
			continue
		if not main.atmosphere.TOD.has(t) and not (zone_clock and ZONE_CLOCK.has(t)):
			push_error("views: unknown time of day '%s' (day, dusk, night)" % t)
			get_tree().quit(2)
			return
	var views: Array = custom
	if views.is_empty():
		views = zone_views(Zones.current, main.arena) if Zones.current != "" else default_views(Levels.current)
	if not only.is_empty():
		views = views.filter(func(v): return only.has(v[0]))
	print("views: level '%s'%s, %d view(s) x %d time(s) of day -> %s" % [Levels.current, (" zone '%s'" % Zones.current) if Zones.current != "" else "", views.size(), tods.size(), dir])

	main.hooks.shot_dir = ""   # disable the timed screenshot helper
	main.autotest_limit = 1e9
	if not main.game_started:
		main.start_game()   # without --autotest the menu camera would keep orbiting
	# World-space flakes would freeze around the spawn when we pause. Take
	# the same settled volume to each camera without advancing the game.
	var snow := main.arena.get("snow") as CPUParticles3D
	if snow != null:
		snow.local_coords = true
		snow.use_fixed_seed = true
		snow.seed = 6151
		snow.restart()
	for i in mini(30, settle * 3):
		await get_tree().process_frame
	get_tree().paused = true
	var wind_offset := Vector3.ZERO
	if snow != null:
		wind_offset = snow.global_position - get_viewport().get_camera_3d().global_position
	var cam: Camera3D = main.menu_cam
	for tod in tods:
		_set_tod(tod)
		var first := true
		for v in views:
			var n: int = tod_settle if first else settle
			first = false
			if v[0] == "fps":
				main.player.camera.current = true
				main.hud.visible = true
			else:
				main.hud.visible = false
				cam.current = true
				cam.fov = v[3]
				cam.global_position = v[1]
				cam.look_at(v[2], Vector3.UP)
			if main.arena.has_method("breathe"):
				main.arena.breathe()   # a zone whose air follows the camera, and is paused
			if snow != null:
				snow.global_position = get_viewport().get_camera_3d().global_position + wind_offset
			await _settle(n)
			var file := "view_%s.png" % v[0] if tods.size() == 1 else "view_%s_%s.png" % [tod, v[0]]
			_save(dir.path_join(file), v[0], tod)
	get_tree().quit(0)


## [name, position, target, fov] for every default view of a level.
static func default_views(level: String) -> Array:
	var info: Dictionary = Levels.info(level)
	var out: Array = [["fps", Vector3.ZERO, Vector3.ZERO, 0.0]]
	if info.has("card_shot"):
		out.append(["card", info.card_shot[0], info.card_shot[1], CARD_FOV])
	if info.has("views"):
		for v in info.views:
			out.append([v[0], v[1], v[2], float(v[3]) if v.size() > 3 else DEFAULT_FOV])
		return out
	# no hand-placed views: look in at the orbit centre from four sides
	var orbit: Dictionary = info.menu_orbit
	var c: Vector3 = orbit.center
	var r: float = float(orbit.radius) * 0.8
	var h: float = float(orbit.height) * 0.7
	for side in [["north", Vector3(0, 0, -1)], ["east", Vector3(1, 0, 0)], ["south", Vector3(0, 0, 1)], ["west", Vector3(-1, 0, 0)]]:
		out.append(["orbit_" + side[0], c + side[1] * r + Vector3.UP * h, c, DEFAULT_FOV])
	return out


## A campaign zone's views (scripts/campaign/zones.gd), whose heights are
## above the ground under each point.
static func zone_views(zone: String, arena: Node) -> Array:
	var out: Array = [["fps", Vector3.ZERO, Vector3.ZERO, 0.0]]
	for v in Zones.info(zone).get("views", []):
		var p: Vector3 = v[1]
		var t: Vector3 = v[2]
		out.append([v[0], p + Vector3.UP * float(arena.height_at(p.x, p.z)), t + Vector3.UP * float(arena.height_at(t.x, t.z)),
			float(v[3]) if v.size() > 3 else DEFAULT_FOV])
	return out


## "name:x,y,z,tx,ty,tz[,fov]", or a bare "fps" / "card".
func _parse_view_arg(s: String) -> Array:
	if s == "fps" or s == "card":
		for v in default_views(Levels.current):
			if v[0] == s:
				return v
	var name := s.get_slice(":", 0)
	var f := s.get_slice(":", 1).split_floats(",")
	if name == "" or s.find(":") < 0 or f.size() < 6:
		push_error("views: bad --view=%s (want name:x,y,z,tx,ty,tz[,fov])" % s)
		return []
	return [name, Vector3(f[0], f[1], f[2]), Vector3(f[3], f[4], f[5]), f[6] if f.size() > 6 else DEFAULT_FOV]


func _load_views_file(path: String) -> Array:
	var text := FileAccess.get_file_as_string(path)
	var data = JSON.parse_string(text)
	var out: Array = []
	if data is Dictionary:
		for k in data:
			var v := _parse_view_arg("%s:%s" % [k, ",".join(PackedStringArray(Array(data[k]).map(func(x): return str(x))))])
			if v.is_empty():
				return []
			out.append(v)
	elif data is Array:
		for d in data:
			if not (d is Dictionary and d.has("name") and d.has("pos") and d.has("target")):
				push_error("views: %s: each entry needs name, pos and target" % path)
				return []
			var p: Array = d.pos
			var t: Array = d.target
			out.append([str(d.name), Vector3(p[0], p[1], p[2]), Vector3(t[0], t[1], t[2]), float(d.get("fov", DEFAULT_FOV))])
	else:
		push_error("views: can't read views from %s" % path)
	return out


func _set_tod(tod: String) -> void:
	var camp = main.get("campaign")
	var dark := tod == "night"
	if tod.begins_with("clock"):
		var t := float(tod.trim_prefix("clock"))
		main.atmosphere.apply_clock(t)
		dark = t > 0.55 and t < 0.88
	elif zone_clock and camp != null:
		camp.clock.set_time(float(ZONE_CLOCK[tod]))
	else:
		main.settings.values["time_of_day"] = tod   # not saved
		main.atmosphere.apply_time_of_day(tod)
	# Changing time rewrites the fog. The weather processes which normally
	# layer their changes on top are paused along with the rest of the game.
	var hz = camp.get("hazards") if camp != null else null
	if hz != null:
		if hz.storm:
			hz._apply_storm()
		if hz.cold != null and hz.cold.blizzard > 0.0:
			hz.cold._apply_weather()
	if main.settings.get_v("flashlight_auto"):
		main.player.set_flashlight(dark)


func _settle(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw


func _save(path: String, name: String, tod: String) -> void:
	var img := get_viewport().get_texture().get_image()
	var err := img.save_png(path)
	if err != OK:
		push_error("views: couldn't save %s (%s)" % [path, error_string(err)])
		return
	print("saved view %s [%s] %s" % [name, tod, ProjectSettings.globalize_path(path)])
