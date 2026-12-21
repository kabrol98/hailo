extends Node
## Performance benchmark harness. Wraps main.tscn and measures it.
## Run it through tools/bench.sh (isolated HOME, GPU lock, repeats, frozen
## checkouts). Direct use:
##
##   godot --disable-vsync res://tools/bench/bench.tscn -- --autotest --godmode \
##       --bench=views --bench-fs --bench-screen=0 --bench-out=/tmp/x.json [game flags]
##
## Modes (--bench=MODE):
##   views    the world is paused, then each fixed camera is drawn N frames and
##            timed. Views come from the level's `views` entry in
##            scripts/levels.gd ([name, position, target(, fov)]); without one,
##            the card shot plus three orbit views from `menu_orbit`. "fps" (the
##            player camera at spawn) is always included.
##   bot      the autotest bot plays for --bench-secs seconds; every frame is
##            recorded: percentiles, 1% low, hitches, spikes, first frame each
##            enemy type appears.
##   restart  plays --bench-warm seconds, calls main.restart(), then times the
##            scene reload, the first frame after it and the 3 s that follow.
##   fp       scene fingerprint, then quits (runs headless): hashes of every
##            arena node transform (ordered and sorted), MultiMesh instances,
##            the heightfield and spawn points, plus per-batch triangle counts.
##            Two builds with equal `set_hash` built the same scene.
##
## Flags (after the engine's `--`):
##   --bench-out=FILE      write the result JSON there (also printed as BENCH RESULT)
##   --bench-sha=SHA       recorded in the JSON (else $BENCH_SHA)
##   --bench-label=L       recorded in the JSON
##   --bench-screen=N      move the window to screen N first (0 = 4K, 1 = ultrawide on the dev Mac)
##   --bench-fs            fullscreen. Windowed mode is capped at the display refresh
##   --bench-size=WxH      window size (windowed runs)
##   --bench-frames=N      timed frames per view (views; default 150)
##   --bench-settle=N      untimed frames after each camera cut (views; default 20)
##   --bench-warm=S        seconds of play before measuring (views, restart; default 4)
##   --bench-secs=S        bot run length (bot; default 40)
##   --bench-seed=N        seed the game RNG before loading the level
##   --bench-hold          bot: stand still without shooting so the wave fills
##   --bench-lineup        bot: 18 animated Stalkers, fixed in the Jungle courtyard
##   --bench-roster        bot: same camera and slots, all four wave enemies
##   --bench-enemies       views: keep the waves running during warm-up
##                         (default: waves are stopped so every run sees the same scene)
##   --bench-shots=DIR     save each view or the last bot frame after timing
##   --bench-phys          print the wall time of the first physics ticks
##   --only=a,b            views: only these view names
##   --set=k:v,...         settings overrides (settings.gd keys), applied after load
##   --exp=a,b             render experiments, see EXPS below / `--bench-exps`
##   --bench-exps          print the experiment table and quit
##
## Measurement notes: Metal GPU timestamps read 0 on Apple Silicon, so
## `gpu_*` fields are kept for other drivers but frame times are the number to
## trust. vsync is forced off; Engine.max_fps is forced to 0.

const Levels = preload("res://scripts/levels.gd")
## Campaign zones, when the benched tree has them (--ref trees from before
## the campaign don't, and a preload would fail to parse there).
const ZONES_PATH := "res://scripts/campaign/zones.gd"

const VERSION := 2

## Render experiments for --exp. Each one tweaks the running scene after load.
## Node-filter experiments rely on the MultiMesh layer convention in arena.gd
## (_multimesh(..., layer)): 1 = default, 2 = small props / grass / plants;
## 4 and 8 are reserved for trees (not split out on main yet, so `notrees` and
## `treerange80` may match nothing and say so).
const EXPS := {
	"sky_incr": "Sky radiance process mode: incremental",
	"sky_quality": "Sky radiance process mode: quality",
	"sky_rt": "Sky radiance process mode: realtime",
	"sky_128": "Sky radiance size 128",
	"nosky": "Background = flat colour (no sky shader)",
	"gi_half": "GI (SDFGI/VoxelGI) at half resolution",
	"sdfgi3": "SDFGI cascades = 3",
	"ssr_half": "SSR half size",
	"ssao_low": "SSAO quality low, half size",
	"ssil_low": "SSIL quality low, half size",
	"atlas4k": "Directional shadow atlas 4096",
	"atlas2k": "Directional shadow atlas 2048",
	"softmed": "Directional soft shadow filter: medium",
	"softlow": "Directional soft shadow filter: low",
	"hard": "Directional shadows: hard",
	"dist100": "Sun shadow max distance 100 m",
	"blur0": "Sun shadow blur 0",
	"nosplitblend": "Sun shadow split blending off",
	"fog64": "Volumetric fog volume 64x64",
	"nofog": "Volumetric fog off",
	"noglow": "Glow off",
	"lod0": "Mesh LOD threshold 0 (always full detail)",
	"lod4": "Mesh LOD threshold 4",
	"lod16": "Mesh LOD threshold 16",
	"nosmall": "Hide layer-2 MultiMeshes (small props, grass, plants)",
	"smallrange40": "Layer-2 MultiMesh visibility range end 40 m",
	"smallrange60": "Layer-2 MultiMesh visibility range end 60 m",
	"notrees": "Hide layer-4/8 MultiMeshes (trees)",
	"treerange80": "Layer-4/8 MultiMesh visibility range end 80 m",
	"noterrain": "Hide the terrain mesh (single-surface ArrayMesh wider than 200 m)",
}

## Survive the scene reload in restart mode (the bench node is re-created).
static var _restart_stage := 0
static var _restart_t0 := 0
static var _carry := {}
static var _last_usec := 0

var main: Node
var mode := "views"
var out := ""
var secs := 40.0
var warm := 4.0
## [t, delta_ms, gpu_ms, cpu_ms, proc_ms, phys_ms, draws, prims, pipe_draw, pipe_all,
##  live enemies, live Stalkers, at wave cap]
var frames: Array = []
var t := 0.0
var vp_rid: RID
var result := {}
var seen := {}
var _done := false
var _pd_last := 0.0
var _pa_last := 0.0
var _first_after_restart := false


func _args() -> PackedStringArray:
	return OS.get_cmdline_user_args()


func _arg(name: String, def: String) -> String:
	for a in _args():
		if a.begins_with("--" + name + "="):
			return a.substr(name.length() + 3)
	return def


func _flag(name: String) -> bool:
	return _args().has("--" + name)


## Reads a property that may not exist on this branch.
func _get_or(obj: Object, prop: String, def: Variant = null) -> Variant:
	if obj == null:
		return def
	var v: Variant = obj.get(prop)
	return def if v == null else v


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 1000
	if _flag("bench-exps"):
		for k in EXPS:
			print("%-14s %s" % [k, EXPS[k]])
		get_tree().quit()
		return
	mode = _arg("bench", "views")
	if not mode in ["views", "bot", "restart", "fp"]:
		print("BENCH FATAL unknown --bench=%s (views|bot|restart|fp)" % mode)
		get_tree().quit(2)
		return
	for e in _arg("exp", "").split(",", false):
		if not EXPS.has(e):
			print("BENCH FATAL unknown --exp=%s (see --bench-exps)" % e)
			get_tree().quit(2)
			return
	out = _arg("bench-out", "")
	secs = float(_arg("bench-secs", "40"))
	warm = float(_arg("bench-warm", "4"))
	_setup_window()
	vp_rid = get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp_rid, true)
	if _arg("bench-seed", "") != "":
		seed(int(_arg("bench-seed", "")))
	if _flag("bench-phys"):
		_add_phys_probe()
	var t0 := Time.get_ticks_usec()
	main = load("res://main.tscn").instantiate()
	add_child(main)
	var ready_ms := (Time.get_ticks_usec() - t0) / 1000
	# keep the game's autotest timer from quitting under us
	if "autotest_limit" in main:
		main.autotest_limit = 1e9
	var lineup := _flag("bench-lineup") or _flag("bench-roster")
	if mode == "bot" and (_flag("bench-hold") or lineup):
		main.player.autobot = false
		main.player.scripted = true
		if lineup:
			if Levels.current != "jungle" or _get_or(main, "campaign") != null:
				print("BENCH FATAL crowd lineup needs Jungle Outpost wave mode")
				get_tree().quit(2)
				return
			main.player.position = Vector3(0, 0.2, 5.5)
			main.player.rotation.y = PI
			main.player.head.rotation.x = -0.2
			main.waves.wave = 9
			main.waves.wave_started.connect(_lineup, CONNECT_ONE_SHOT)
	# autotest skips the vsync / fps-cap settings; make sure nothing caps us
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	if _restart_stage == 0:
		_carry = {"main_ready_ms": ready_ms, "engine_to_ready_ms": Time.get_ticks_msec()}
	else:
		_carry["restart_reload_ms"] = (Time.get_ticks_usec() - _restart_t0) / 1000
		_carry["restart_main_ready_ms"] = ready_ms
	result.merge(_carry, true)
	if mode == "views":
		_views.call_deferred()
	elif mode == "fp":
		_fingerprint.call_deferred()
	else:
		# bot / restart (after a restart reload too: the new main re-reads settings)
		_apply_sets()
		_apply_exps()


## Rendering control for the live wave runs. Use the director and its actual
## cap, then stop steering and attacks. Animation and skinning stay live.
func _lineup(_wave: int) -> void:
	var waves: Node = main.waves
	if waves.max_alive != 18:
		print("BENCH FATAL use the Nightmare wave 10 cap for the lineup, got ", waves.max_alive)
		get_tree().quit(2)
		return
	waves.to_spawn.clear()
	# Fixed slots across model generations, independent of wave RNG. Keep
	# the broadest shoulders clear of both front corners of the frustum.
	var mixed := _flag("bench-roster")
	var roster := [
		"trooper", "stalker", "stalker", "trooper",
		"trooper", "bulwark", "lancer", "stalker", "bulwark", "trooper",
		"lancer", "stalker", "trooper", "bulwark", "trooper", "lancer", "stalker", "lancer",
	]
	for i in waves.max_alive:
		waves._spawn(roster[i] if mixed else "stalker")
	var actors := get_tree().get_nodes_in_group("enemy")
	if actors.size() != 18:
		print("BENCH FATAL expected 18 enemies at the wave 10 cap, got ", actors.size())
		get_tree().quit(2)
		return
	var index := 0
	for row in 3:
		var count := 4 + row * 2
		for col in count:
			var e: CharacterBody3D = actors[index]
			var x := (col - (count - 1) * 0.5) * (1.68 + row * 0.1)
			var z := 8.35 + row * 2.65
			e.global_position = Vector3(x, main.arena.height_at(x, z), z)
			e.look_at(Vector3(0, e.global_position.y, 5.5))
			e.set_physics_process(false)
			e.velocity = Vector3.DOWN
			e.move_and_slide()
			e.los = true
			if e.anim:
				e.anim.play(e.model.anims.idle)
				e.anim.seek(fposmod(index * 0.618, 1.0) * e.anim.current_animation_length, true)
			if not main.player.camera.is_position_in_frustum(e.global_position + Vector3.UP * e.head_y):
				print("BENCH FATAL ", e.type, " outside lineup camera: ", e.global_position)
			index += 1


func _setup_window() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var w := get_window()
	var scr := int(_arg("bench-screen", "-1"))
	if scr >= DisplayServer.get_screen_count():
		print("BENCH WARN --bench-screen=%d but only %d screen(s); using 0" % [scr, DisplayServer.get_screen_count()])
		scr = 0
	if scr >= 0 and w.current_screen != scr:
		w.current_screen = scr
	var sz := _arg("bench-size", "")
	if sz != "" and "x" in sz:
		w.size = Vector2i(int(sz.get_slice("x", 0)), int(sz.get_slice("x", 1)))
	if _flag("bench-fs") and w.mode != Window.MODE_FULLSCREEN:
		w.mode = Window.MODE_FULLSCREEN
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)


## Logs the wall time of the first physics ticks: from the start to the end of
## all _physics_process callbacks (Jolt's own step runs after these).
func _add_phys_probe() -> void:
	var src := GDScript.new()
	src.source_code = """extends Node
var first := true
var n := 0
static var t0 := 0
func _physics_process(_d):
	if first:
		t0 = Time.get_ticks_usec()
	else:
		n += 1
		if n < 14:
			print('BENCH tick %d scripts %.1f ms at %d' % [Engine.get_physics_frames(), (Time.get_ticks_usec() - t0) / 1000.0, Time.get_ticks_msec()])
"""
	src.reload()
	var a: Node = src.new()
	a.process_physics_priority = -100000
	add_child(a)
	var b: Node = src.new()
	b.set("first", false)
	b.process_physics_priority = 100000
	add_child(b)


# ---------------------------------------------------------------- per-frame sampling

func _process(d: float) -> void:
	if _done or main == null:
		return
	var now := Time.get_ticks_usec()
	var delta := (now - _last_usec) / 1e6 if _last_usec > 0 else d
	_last_usec = now
	if _restart_stage == 1 and not _first_after_restart:
		_first_after_restart = true
		result["restart_to_first_frame_ms"] = (now - _restart_t0) / 1000
		result["restart_first_frame_delta_ms"] = snappedf(delta * 1000.0, 0.1)
		print("BENCH restart -> first frame %d ms" % result["restart_to_first_frame_ms"])
	t += delta
	if mode != "bot" and mode != "restart":
		return
	var gpu := RenderingServer.viewport_get_measured_render_time_gpu(vp_rid)
	var cpu := RenderingServer.viewport_get_measured_render_time_cpu(vp_rid)
	# pipelines compiled while drawing (= stalls) and in total, this frame
	var pd := Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_DRAW)
	var pa := pd + Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SURFACE) \
		+ Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_MESH) \
		+ Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SPECIALIZATION)
	frames.append([t, delta * 1000.0, gpu, cpu,
		Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
		Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
		pd - _pd_last, pa - _pa_last])
	_pd_last = pd
	_pa_last = pa
	var enemies := get_tree().get_nodes_in_group("enemy")
	var stalkers := 0
	for e in enemies:
		var ty := str(_get_or(e, "type", e.name))
		if ty == "stalker":
			stalkers += 1
		if not seen.has(ty):
			seen[ty] = snappedf(t, 0.01)
			if ty == "stalker":
				var model: Dictionary = _get_or(e, "model", {})
				var body: Node = model.get("root")
				if body and body.scene_file_path.is_empty() and body.get_child_count() > 0:
					body = body.get_child(0)  # the model pack uses a pivot
				result["stalker_model"] = body.scene_file_path if body else "procedural"
			print("BENCH first %s at t=%.2f (frame %.1f ms)" % [ty, t, delta * 1000.0])
	var waves: Node = _get_or(main, "waves")
	var full: bool = waves != null and waves.in_wave and waves.alive_count >= waves.max_alive
	frames.back().append_array([enemies.size(), stalkers, full])
	if mode == "bot" and t >= secs:
		_finish()
	elif mode == "restart":
		if _restart_stage == 0 and t >= warm:
			_restart_stage = 1
			_restart_t0 = Time.get_ticks_usec()
			if main.has_method("restart"):
				main.restart()
			else:
				get_tree().reload_current_scene()
		elif _restart_stage == 1 and t >= 3.0:
			_restart_stage = 2
			_finish()


# ---------------------------------------------------------------- settings / experiments

func _apply_sets() -> void:
	var sets := _arg("set", "")
	if sets == "":
		return
	var s: Node = _get_or(main, "settings")
	if s == null or not "values" in s:
		print("BENCH FATAL --set needs main.settings.values")
		get_tree().quit(2)
		return
	for kv in sets.split(",", false):
		var k := kv.get_slice(":", 0)
		var v := kv.get_slice(":", 1)
		var cur: Variant = s.get_v(k) if s.has_method("get_v") else s.values.get(k)
		var val: Variant = v
		if cur is bool:
			val = v == "true" or v == "1"
		elif cur is int:
			val = int(v)
		elif cur is float:
			val = float(v)
		elif cur == null:
			print("BENCH WARN --set %s: not a known setting" % k)
		s.values[k] = val
	if main.has_method("apply_settings"):
		main.apply_settings("*")
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	print("BENCH set ", sets)


func _mmis(layer_mask: int) -> Array:
	var arena: Node = _get_or(main, "arena")
	if arena == null:
		return []
	return arena.find_children("*", "MultiMeshInstance3D", true, false).filter(
		func(n: Node) -> bool: return ((n as VisualInstance3D).layers & layer_mask) != 0)


func _apply_exps() -> void:
	var exps := _arg("exp", "")
	if exps == "":
		return
	var atmo: Node = _get_or(main, "atmosphere")
	var env: Environment = _get_or(atmo, "env")
	var sun: DirectionalLight3D = _get_or(atmo, "sun")
	for e in exps.split(",", false):
		var hit := -1   # nodes touched, for node-filter experiments
		match e:
			"sky_incr", "sky_quality", "sky_rt", "sky_128":
				if env and env.sky:
					match e:
						"sky_incr": env.sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
						"sky_quality": env.sky.process_mode = Sky.PROCESS_MODE_QUALITY
						"sky_rt": env.sky.process_mode = Sky.PROCESS_MODE_REALTIME
						"sky_128": env.sky.radiance_size = Sky.RADIANCE_SIZE_128
				else:
					hit = 0
			"nosky":
				if env:
					env.background_mode = Environment.BG_COLOR
			"gi_half": RenderingServer.gi_set_use_half_resolution(true)
			"sdfgi3":
				if env:
					env.sdfgi_cascades = 3
			"ssr_half": RenderingServer.environment_set_ssr_half_size(true)
			"ssao_low": RenderingServer.environment_set_ssao_quality(RenderingServer.ENV_SSAO_QUALITY_LOW, true, 0.5, 2, 50, 300)
			"ssil_low": RenderingServer.environment_set_ssil_quality(RenderingServer.ENV_SSIL_QUALITY_LOW, true, 0.5, 2, 50, 300)
			"atlas4k": RenderingServer.directional_shadow_atlas_set_size(4096, true)
			"atlas2k": RenderingServer.directional_shadow_atlas_set_size(2048, true)
			"softmed": RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM)
			"softlow": RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_LOW)
			"hard": RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_HARD)
			"dist100":
				if sun:
					sun.directional_shadow_max_distance = 100.0
			"blur0":
				if sun:
					sun.shadow_blur = 0.0
			"nosplitblend":
				if sun:
					sun.directional_shadow_blend_splits = false
			"fog64": RenderingServer.environment_set_volumetric_fog_volume_size(64, 64)
			"nofog":
				if env:
					env.volumetric_fog_enabled = false
			"noglow":
				if env:
					env.glow_enabled = false
			"lod0": get_viewport().mesh_lod_threshold = 0.0
			"lod4": get_viewport().mesh_lod_threshold = 4.0
			"lod16": get_viewport().mesh_lod_threshold = 16.0
			"nosmall", "smallrange40", "smallrange60":
				var ns := _mmis(2)
				hit = ns.size()
				for n: MultiMeshInstance3D in ns:
					if e == "nosmall":
						n.visible = false
					else:
						n.visibility_range_end = 40.0 if e == "smallrange40" else 60.0
			"notrees", "treerange80":
				var nt := _mmis(4 | 8)
				hit = nt.size()
				for n: MultiMeshInstance3D in nt:
					if e == "notrees":
						n.visible = false
					else:
						n.visibility_range_end = 80.0
			"noterrain":
				hit = 0
				var arena: Node = _get_or(main, "arena")
				if arena:
					for n: MeshInstance3D in arena.find_children("*", "MeshInstance3D", true, false):
						if n.mesh is ArrayMesh and n.mesh.get_surface_count() == 1 and n.mesh.get_aabb().size.x > 200:
							n.visible = false
							hit += 1
		if (e in ["nosky", "sdfgi3", "nofog", "noglow"] and env == null) \
				or (e in ["dist100", "blur0", "nosplitblend"] and sun == null):
			hit = 0
		if hit == 0:
			print("BENCH WARN exp %s matched nothing on this build" % e)
	print("BENCH exp ", exps)


# ---------------------------------------------------------------- views

func _zones() -> Script:
	return load(ZONES_PATH) if ResourceLoader.exists(ZONES_PATH) else null


## [name, position-or-null, target, fov]; null position = the player camera.
func _view_list() -> Array:
	var info: Dictionary = Levels.LEVELS.get(Levels.current, {})
	var vs: Array = [["fps", null, null, 0.0]]
	var zones: Script = _zones()
	if zones != null and str(zones.get("current")) != "":
		# a campaign zone (--zone=<id>): its views' heights are above the ground
		var arena: Node = _get_or(main, "arena")
		var zinfo: Dictionary = zones.call("info")
		for v: Array in zinfo.get("views", []):
			var at := func(p: Vector3) -> Vector3: return p + Vector3.UP * float(arena.height_at(p.x, p.z))
			vs.append([v[0], at.call(v[1]), at.call(v[2]), float(v[3]) if v.size() > 3 else 62.0])
		return vs
	if info.has("views"):
		for v: Array in info["views"]:
			vs.append([v[0], v[1], v[2], float(v[3]) if v.size() > 3 else 62.0])
		return vs
	if info.has("card_shot"):
		vs.append(["card", info["card_shot"][0], info["card_shot"][1], 55.0])
	if info.has("menu_orbit"):
		var o: Dictionary = info["menu_orbit"]
		var c: Vector3 = o["center"]
		var r: float = o["radius"]
		var h: float = o["height"]
		for i in 3:
			var a := TAU * i / 3.0
			vs.append(["orbit%d" % i, Vector3(c.x + sin(a) * r, h, c.z + cos(a) * r), c, 60.0])
	return vs


func _views() -> void:
	_apply_sets()
	_apply_exps()
	var player: Node = _get_or(main, "player")
	if player:
		if "autobot" in player:
			player.autobot = false
		if "scripted" in player:
			player.scripted = true
	var waves: Node = _get_or(main, "waves")
	if waves and not _flag("bench-enemies"):
		waves.process_mode = Node.PROCESS_MODE_DISABLED
	await get_tree().create_timer(warm, true, false, true).timeout
	get_tree().paused = true
	var hud: CanvasItem = _get_or(main, "hud")
	if hud:
		hud.visible = false
	var per := int(_arg("bench-frames", "150"))
	var settle := int(_arg("bench-settle", "20"))
	var shots := _arg("bench-shots", "")
	if shots != "":
		DirAccess.make_dir_recursive_absolute(shots)
	var only := _arg("only", "").split(",", false)
	var views := {}
	for v: Array in _view_list():
		var vname: String = v[0]
		if not only.is_empty() and not only.has(vname):
			continue
		if v[1] == null:
			var pcam: Camera3D = _get_or(player, "camera")
			if pcam == null:
				continue
			pcam.current = true
		else:
			var cam: Camera3D = _get_or(main, "menu_cam")
			if cam == null:
				cam = Camera3D.new()
				cam.far = 450.0
				main.add_child(cam)
			cam.current = true
			cam.fov = v[3]
			cam.global_position = v[1]
			cam.look_at(v[2], Vector3.UP)
		for i in settle:
			await RenderingServer.frame_post_draw
		if shots != "":
			get_viewport().get_texture().get_image().save_png("%s/%s.png" % [shots, vname])
		var rows: Array = []
		var pd0 := Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_DRAW)
		var last := Time.get_ticks_usec()
		for i in per:
			await RenderingServer.frame_post_draw
			var now := Time.get_ticks_usec()
			rows.append([(now - last) / 1000.0, RenderingServer.viewport_get_measured_render_time_gpu(vp_rid),
				RenderingServer.viewport_get_measured_render_time_cpu(vp_rid),
				Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
				Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)])
			last = now
		var st := _stats_v(rows)
		st["pipeline_draw_compiles"] = int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_DRAW) - pd0)
		views[vname] = st
		print("BENCH view %-10s frame med %6.2f ms  p95 %6.2f  cpu med %5.2f  draws %5d  prims %9d" % [
			vname, st.frame_med, st.frame_p95, st.cpu_med, st.draws, st.prims])
	result["views"] = views
	_finish()


func _pct(a: Array, p: float) -> float:
	if a.is_empty():
		return 0.0
	var s := a.duplicate()
	s.sort()
	return float(s[clampi(int(round(p * (s.size() - 1))), 0, s.size() - 1)])


func _col(rows: Array, i: int) -> Array:
	return rows.map(func(r: Array) -> float: return float(r[i]))


func _stats_v(rows: Array) -> Dictionary:
	var fr := _col(rows, 0)
	return {"frame_med": _pct(fr, 0.5), "frame_p95": _pct(fr, 0.95), "frame_max": _pct(fr, 1.0),
		"gpu_med": _pct(_col(rows, 1), 0.5), "cpu_med": _pct(_col(rows, 2), 0.5),
		"draws": int(_pct(_col(rows, 3), 0.5)), "prims": int(_pct(_col(rows, 4), 0.5)), "frames": rows.size()}


# ---------------------------------------------------------------- fingerprint

func _fingerprint() -> void:
	var arena: Node = _get_or(main, "arena")
	if arena == null:
		print("BENCH FATAL fp: main.arena missing")
		get_tree().quit(2)
		return
	var ordered := PackedStringArray()
	var sorted := PackedStringArray()
	var n := 0
	var mm_inst := 0
	var tris := {}
	var tri_total := 0
	for node in arena.find_children("*", "", true, false):
		n += 1
		var line := node.get_class()
		if node is Node3D:
			line += " " + str((node as Node3D).global_transform)
		if node is MeshInstance3D and (node as MeshInstance3D).mesh:
			line += " " + str((node as MeshInstance3D).mesh.get_aabb())
		ordered.append(line)
		sorted.append(line)
		if node is MultiMeshInstance3D and (node as MultiMeshInstance3D).multimesh:
			var mmi := node as MultiMeshInstance3D
			var mm := mmi.multimesh
			var aabb := str(mm.mesh.get_aabb()) if mm.mesh else "nomesh"
			for i in mm.instance_count:
				var it := str(mm.get_instance_transform(i))
				ordered.append(it)
				sorted.append("%s %d %d %s" % [aabb, mmi.layers, mmi.cast_shadow, it])
			mm_inst += mm.instance_count
			var per := mm.mesh.get_faces().size() / 3 if mm.mesh else 0
			var key := "L%d %s %s" % [mmi.layers, mm.mesh.resource_name if mm.mesh and mm.mesh.resource_name != "" else (mm.mesh.get_class() if mm.mesh else "none"),
				"cast" if mmi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF else "nocast"]
			if not tris.has(key):
				tris[key] = {"instances": 0, "tris": 0, "per": per}
			tris[key]["instances"] += mm.instance_count
			tris[key]["tris"] += mm.instance_count * per
			tri_total += mm.instance_count * per
	sorted.sort()
	var heights: Variant = _get_or(arena, "heights", [])
	var spawns: Variant = _get_or(arena, "spawn_points", [])
	var fp := {
		"nodes": n,
		"multimesh_instances": mm_inst,
		"multimesh_tris": tri_total,
		"ordered_hash": "\n".join(ordered).md5_text(),
		"set_hash": "\n".join(sorted).md5_text(),
		"heights_hash": str(heights).md5_text(),
		"spawn_hash": str(spawns).md5_text(),
		"tris": tris,
	}
	var ks := tris.keys()
	ks.sort_custom(func(a: String, b: String) -> bool: return tris[a]["tris"] > tris[b]["tris"])
	for k: String in ks.slice(0, 25):
		print("BENCH tris %-50s inst=%6d tris=%9d per=%d" % [k, tris[k]["instances"], tris[k]["tris"], tris[k]["per"]])
	print("BENCH fp nodes=%d mm_instances=%d set=%s ordered=%s heights=%s spawn=%s" % [
		n, mm_inst, fp.set_hash, fp.ordered_hash, fp.heights_hash, fp.spawn_hash])
	result["fp"] = fp
	_finish()


# ---------------------------------------------------------------- result

func _meta() -> Dictionary:
	var s: Node = _get_or(main, "settings")
	var gv := func(k: String) -> Variant: return s.get_v(k) if s and s.has_method("get_v") else null
	var m := {
		"version": VERSION,
		"mode": mode,
		"label": _arg("bench-label", ""),
		"sha": _arg("bench-sha", OS.get_environment("BENCH_SHA")),
		"level": Levels.current,
		"zone": str(_zones().get("current")) if _zones() != null else "",
		"preset": gv.call("preset"),
		"tod": gv.call("time_of_day"),
		"materials": gv.call("materials"),
		"models": gv.call("models"),
		"difficulty": gv.call("difficulty"),
		"set": _arg("set", ""),
		"exp": _arg("exp", ""),
		"args": " ".join(_args()),
		"godot": Engine.get_version_info().string,
		"driver": RenderingServer.get_current_rendering_driver_name(),
		"adapter": RenderingServer.get_video_adapter_name(),
		"time": Time.get_datetime_string_from_system(true),
	}
	if DisplayServer.get_name() != "headless":
		var w := get_window()
		m["screen"] = w.current_screen
		var ss := DisplayServer.screen_get_size(w.current_screen)
		var rs := Vector2i(get_viewport().get_texture().get_size())
		m["screen_size"] = "%dx%d" % [ss.x, ss.y]
		m["refresh"] = DisplayServer.screen_get_refresh_rate(w.current_screen)
		m["fullscreen"] = w.mode == Window.MODE_FULLSCREEN or w.mode == Window.MODE_EXCLUSIVE_FULLSCREEN
		m["window"] = "%dx%d" % [w.size.x, w.size.y]
		m["res"] = "%dx%d" % [rs.x, rs.y]
		m["render_scale"] = get_viewport().scaling_3d_scale
	return m


func _finish() -> void:
	if _done:
		return
	_done = true
	result["meta"] = _meta()
	if not frames.is_empty():
		_frame_stats()
	var txt := JSON.stringify(result, "  ")
	print("BENCH RESULT ", JSON.stringify(result))
	if out != "":
		var f := FileAccess.open(out, FileAccess.WRITE)
		if f == null:
			print("BENCH FATAL cannot write %s" % out)
			get_tree().quit(2)
			return
		f.store_string(txt)
		f.close()
	var shots := _arg("bench-shots", "")
	if mode == "bot" and shots != "" and DisplayServer.get_name() != "headless":
		DirAccess.make_dir_recursive_absolute(shots)
		var err := get_viewport().get_texture().get_image().save_png(shots.path_join("bot.png"))
		if err != OK:
			print("BENCH FATAL cannot save bot frame: ", error_string(err))
	print("BENCH DONE")
	if main.has_method("finish"):
		main.finish()
	else:
		get_tree().quit()


func _frame_stats() -> void:
	# bot: skip the first second (window / fullscreen transition, warm-up).
	# restart: everything after the reload stall frame (that one is
	# restart_to_first_frame_ms / restart_first_frame_delta_ms).
	var kept := frames.slice(1) if mode == "restart" \
		else frames.filter(func(r: Array) -> bool: return float(r[0]) > 1.0)
	var fr := _col(kept, 1)
	var mean := 0.0
	for x: float in fr:
		mean += x
	mean /= maxf(fr.size(), 1)
	var p50 := _pct(fr, 0.5)
	result["frames"] = fr.size()
	result["frame_mean"] = mean
	result["frame_p50"] = p50
	result["frame_p99"] = _pct(fr, 0.99)
	result["frame_p999"] = _pct(fr, 0.999)
	result["frame_max"] = _pct(fr, 1.0)
	if mode == "bot":
		result["peak_enemies"] = _pct(_col(kept, 10), 1.0)
		result["peak_stalkers"] = _pct(_col(kept, 11), 1.0)
		var full: Array = []
		var duration := 0.0
		# The measured delta covers the frame since the previous sample.
		# Exclude both the spawn that fills the last slot and the first kill.
		for i in range(1, kept.size()):
			if kept[i - 1][12] and kept[i][12]:
				full.append(kept[i])
				duration += float(kept[i][1]) / 1000.0
		result["cap_seconds"] = duration
		result["cap_frames"] = full.size()
		if not full.is_empty():
			result["cap_frame_mean"] = duration * 1000.0 / full.size()
			result["cap_frame_p50"] = _pct(_col(full, 1), 0.5)
			result["cap_frame_p99"] = _pct(_col(full, 1), 0.99)
			result["cap_frames_over_33ms"] = full.filter(func(r): return r[1] > 1000.0 / 30.0).size()
			result["cap_stalkers"] = _pct(_col(full, 11), 0.5)
			result["cap_draws"] = _pct(_col(full, 6), 0.5)
			result["cap_prims"] = _pct(_col(full, 7), 0.5)
	result["cpu_p50"] = _pct(_col(kept, 3), 0.5)
	result["gpu_p50"] = _pct(_col(kept, 2), 0.5)
	result["phys_p99"] = _pct(_col(kept, 5), 0.99)
	result["max_incl_start"] = _pct(_col(frames, 1), 1.0)
	var hitches := 0
	for x: float in fr:
		if x > 2.0 * p50 and x > 20.0:
			hitches += 1
	result["hitches"] = hitches
	# "1% low": mean of the slowest 1% of frames
	var srt := fr.duplicate()
	srt.sort()
	var k := maxi(1, srt.size() / 100)
	var acc := 0.0
	for i in mini(k, srt.size()):
		acc += float(srt[srt.size() - 1 - i])
	result["worst1pct_mean"] = acc / k
	# [t, frame ms, phys ms, pipelines compiled in draw, all pipelines]
	var spikes: Array = []
	for r: Array in frames:
		if float(r[0]) > 2.0 and float(r[1]) > maxf(2.0 * p50, p50 + 10.0):
			spikes.append([snappedf(r[0], 0.01), snappedf(r[1], 0.1), snappedf(r[5], 0.1), int(r[8]), int(r[9])])
	result["spikes"] = spikes
	result["first_seen"] = seen
	var pipe := 0
	for r: Array in frames:
		pipe += int(r[8])
	result["pipeline_draw_compiles"] = pipe
	result["head"] = frames.slice(0, 40).map(func(r: Array) -> Array:
		return [snappedf(r[0], 0.001), snappedf(r[1], 0.1), snappedf(r[4], 0.1), snappedf(r[5], 0.1), int(r[8]), int(r[9])])
