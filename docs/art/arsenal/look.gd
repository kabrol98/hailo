## Contact stills of the guns, drawn by the game's own Viewmodel and models.
##   python3 tools/godot.py --name=look --expect='LOOK OK' -- --embedded --debug --script docs/art/arsenal/look.gd -- <out dir> <what> [ids]
## what: hand (at the hip), aim, reload (six steps), side (the model alone, both sides and three quarters)
extends SceneTree

const Viewmodel = preload("res://scripts/viewmodel.gd")
const Weapons = preload("res://scripts/weapons.gd")
const Factory = preload("res://scripts/enemy_factory.gd")
const DT := 1.0 / 60.0
const SIZE := Vector2i(960, 540)


class Stand extends CharacterBody3D:
	const WALK_SPEED := 6.2
	var weapons: Array = []
	var current := 0
	var aiming := false
	var sprinting := false
	var in_fire := false
	var reloading := 0.0
	var switching := 0.0
	var combat := {"melee_cd": 0.0}


class Day:
	extends Node
	var tod := "day"


var view: SubViewport
var out := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0]
	var what := args[1]
	var ids := Array(args.slice(2))
	DirAccess.make_dir_recursive_absolute(out)
	var sky := Day.new()
	root.add_child(sky)
	preload("res://scripts/model_kit.gd").enabled = true
	Factory.configure(true, sky)
	if ids.is_empty():
		ids = Weapons.DEFS.keys()
	view = SubViewport.new()
	view.size = SIZE
	view.own_world_3d = true
	view.msaa_3d = Viewport.MSAA_4X
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	_light()
	for id: String in ids:
		if what == "side":
			await _side(id)
		else:
			await _held(id, what)
	print("LOOK OK")
	quit()


func _light() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	var sky := Sky.new()
	var tone := ProceduralSkyMaterial.new()
	tone.sky_top_color = Color(0.32, 0.45, 0.62)
	tone.sky_horizon_color = Color(0.72, 0.74, 0.72)
	tone.ground_bottom_color = Color(0.12, 0.13, 0.10)
	tone.ground_horizon_color = Color(0.40, 0.42, 0.36)
	sky.sky_material = tone
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.36, 0.40, 0.38)
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_energy = 0.9
	e.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	e.tonemap_mode = Environment.TONE_MAPPER_AGX
	e.glow_enabled = true
	env.environment = e
	view.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.95, 0.86)
	sun.light_energy = 1.6
	sun.shadow_enabled = true
	sun.rotation = Vector3(-0.85, 0.7, 0)
	view.add_child(sun)


func _held(id: String, what: String) -> void:
	var p := Stand.new()
	p.weapons = [Weapons.new_state(id)]
	view.add_child(p)
	var camera := Camera3D.new()
	camera.fov = 75.0
	p.add_child(camera)
	camera.current = true
	var vm := Viewmodel.new()
	camera.add_child(vm)
	vm.refresh(p.weapons, 0)
	var w: Dictionary = p.weapons[0]
	p.aiming = what == "aim"
	_tick(vm, p, 80)
	if what == "reload" and (w.has("reload") or id == "arc_caster"):
		var long: float = w.get("reload", 2.3)
		w.ammo = 0
		for k in 8:
			p.reloading = long * (1.0 - (0.06 + 0.12 * k))
			vm.animate(p, 0.0001)
			for i in 14:
				vm.animate(p, 0.0)
			await _snap("%s_reload%d" % [id, k])
	elif what != "reload":
		if what == "aim":
			camera.fov = w.zoom
		await _snap("%s_%s" % [id, what])
	p.queue_free()
	await process_frame


func _tick(vm: Node3D, p: Stand, n: int) -> void:
	for i in n:
		vm.animate(p, DT)


func _side(id: String) -> void:
	var m := Weapons.model(id)
	view.add_child(m)
	var a := preload("res://scripts/weapon_icons.gd")._aabb(m)
	var c := a.get_center()
	var camera := Camera3D.new()
	camera.fov = 24.0
	view.add_child(camera)
	camera.current = true
	var wide := maxf(a.size.z, a.size.y * 1.7) * 1.45
	for at: Array in [["left", Vector3(-1, 0.12, 0.0)], ["right", Vector3(1, 0.12, 0)], ["quarter", Vector3(-0.75, 0.45, 0.8)], ["front", Vector3(0.7, 0.3, -0.9)]]:
		camera.look_at_from_position(c + (at[1] as Vector3).normalized() * wide / (2.0 * tan(deg_to_rad(12.0)) * 1.0) * 0.62, c, Vector3.UP)
		await _snap("%s_%s" % [id, at[0]])
	camera.queue_free()
	m.queue_free()
	await process_frame


func _snap(n: String) -> void:
	for i in 3:
		await RenderingServer.frame_post_draw
	view.get_texture().get_image().save_png("%s/%s.png" % [out, n])
