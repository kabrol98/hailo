## Look development: growths on the jungle trail under the level's own light.
##   godot --embedded --debug --script docs/art/growths/look.gd -- --autotest --level=jungle
##     --tod=day --show=pod,heart --out=/abs/dir [--beat=0,1] [--dist=2.6] [--yaws=0,120,240] [--up=1.62]
extends SceneTree

const Growth = preload("res://scripts/environment/growth.gd")
const SIZE := {"pod": 0.8, "heart": 1.4, "alarm": 0.55, "seed": 1.1, "hatchery": 1.0, "conduit": 1.0, "cache": 1.0, "nest": 1.0,
	"egg_whole": 0.2, "egg_slack": 0.2, "egg_hatched": 0.2}
const TINT := {"pod": Color(0.5, 1.0, 0.3), "heart": Color(0.9, 0.2, 0.6), "alarm": Color(0.25, 0.95, 1.0), "seed": Color(0.6, 1.0, 0.25),
	"hatchery": Color(1.0, 0.45, 0.15), "conduit": Color(1.0, 0.45, 0.15), "cache": Color(1.0, 0.3, 0.85), "nest": Color(1.0, 0.3, 0.6),
	"egg_whole": Color(0.7, 1.0, 0.25), "egg_slack": Color(0.7, 1.0, 0.25), "egg_hatched": Color(0.7, 1.0, 0.25)}
var main: Node


func _arg(k: String, d: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % k):
			return a.get_slice("=", 1)
	return d


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(4129)
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	main.waves.process_mode = Node.PROCESS_MODE_DISABLED
	main.player.autobot = false
	main.player.scripted = true
	if not main.game_started:
		main.start_game()
	for i in 12:
		await physics_frame
	main.hud.visible = false
	main.player.process_mode = Node.PROCESS_MODE_DISABLED
	main.player.visible = false
	var cam: Camera3D = main.menu_cam
	cam.current = true
	var out := _arg("out", "")
	var spot := Vector3(float(_arg("x", "4")), 0, float(_arg("z", "-20")))
	for kind in _arg("show", "pod").split(","):
		var s: float = SIZE[kind]
		var hive := kind in ["pod", "heart", "alarm", "seed"]
		var stand := Node3D.new()
		main.world.add_child(stand)
		stand.position = Vector3(spot.x, main.arena.height_at(spot.x, spot.z) - (0.2 if hive else 0.0), spot.z)
		var mi := Growth.plant(stand, kind, TINT[kind], s)
		var l := OmniLight3D.new()
		l.light_color = TINT[kind]
		l.light_energy = 1.4 if kind == "heart" else 0.7
		l.omni_range = s * 6.0
		l.position.y = s * 1.4
		stand.add_child(l)
		var mid := stand.position + Vector3.UP * (s if hive else (1.4 if kind in ["hatchery", "conduit"] else 0.4 * (s if s < 0.5 else 1.0)))
		for d in _arg("dist", "2.6").split_floats(","):
			for yaw in _arg("yaws", "0,120,240").split_floats(","):
				var dir := Vector3(sin(deg_to_rad(yaw)), 0, cos(deg_to_rad(yaw)))
				var eye := stand.position + dir * d
				eye.y = main.arena.height_at(eye.x, eye.z) + float(_arg("up", "1.62"))
				cam.global_position = eye
				cam.look_at(mid)
				cam.fov = float(_arg("fov", "75"))
				for b in _arg("beat", "0").split_floats(","):
					mi.set_instance_shader_parameter("beat", b)
					for i in 10:
						await RenderingServer.frame_post_draw
					root.get_texture().get_image().save_png(out.path_join("%s_%s_%03d_%d.png" % [kind, d, int(yaw), int(b * 10)]))
		stand.queue_free()
	print("LOOK DONE")
	main.finish()
