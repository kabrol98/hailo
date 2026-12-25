extends Node
## Exercise the shipping scene through both directors. No art tools, external
## packs or build/ assets are required. Also run with --models=procedural.
const Weapons = preload("res://scripts/weapons.gd")
const Shearjaw = preload("res://scripts/shearjaw/stalker.gd")
const Thorn = preload("res://scripts/thorn/creature.gd")
const Body = preload("res://scripts/thorn/body.gd")
const Squad = preload("res://scripts/campaign/squad.gd")
const Enemy = preload("res://scripts/enemy.gd")
const Levels = preload("res://scripts/levels.gd")

var main: Node
var failures := 0


func _check(label: String, ok: bool) -> void:
	print("PASS " if ok else "FAIL ", label)
	if not ok:
		failures += 1


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


func _run() -> void:
	if OS.get_cmdline_user_args().has("--deploy"):
		_check("wave 10 playtest opens with player control and damage enabled",
			main.game_started and main.state == "playing" and main.waves.wave == 9
			and not main.player.autobot and not main.player.godmode)
	else:
		main.start_game()
	main.player.scripted = true
	main.player.godmode = true
	var waves: Node = main.waves
	waves.set_physics_process(false)
	while NavigationServer3D.map_get_iteration_id(main.world.get_world_3d().navigation_map) == 0:
		await get_tree().physics_frame
	waves.wave = 9
	waves._start_wave()
	waves.to_spawn.clear()
	for i in waves.max_alive:
		waves._spawn("stalker")
	var actors := get_tree().get_nodes_in_group("enemy")
	_check("wave 10 fills every slot", waves.alive_count == 18 and actors.size() == 18)
	var animated: bool = main.settings.get_v("models") == "kit"
	_check("model setting applies to the whole wave", actors.all(func(e): return (e is Shearjaw) == animated))
	var a := actors.front() as Shearjaw
	var b := actors.back() as Shearjaw
	if animated and a and b:
		# A loose weapon may be removed from a scratch viewport and freed
		# immediately. This used to log a dead material RID on the dummy renderer.
		var gun := Weapons.model("spitter")
		main.world.add_child(gun)
		var prop := gun.get_child(0) as MeshInstance3D
		main.world.remove_child(gun)
		_check("detached Spitter releases its local material", prop and range(prop.mesh.get_surface_count()).all(
			func(i: int) -> bool: return prop.get_surface_override_material(i) == null))
		gun.free()
		for small in [false, true]:
			_check("same random sequence after spawning and dropping as %s" % ("offspring" if small else "a Stalker"),
				_after_spawn(Enemy.new(), small) == _after_spawn(Shearjaw.new(), small))
		_check("first-party scene has the rig, sound bank and all combat clips",
			a.asset.resource_path == Shearjaw.GAME_PATH and a.posture.get_skeleton().get_bone_count() == 64
			and ResourceLoader.get_dependencies(Shearjaw.GAME_PATH).is_empty()
			and a.sounds.size() == 11 and a.sounds.values().all(func(s): return s is AudioStreamWAV and not s.stereo)
			and (Shearjaw.CLIPS.values() + ["Land"]).all(func(n): return a.anim.has_animation(n)))
		_check("shared meshes, maps, audio and animation tracks",
			a.near_mesh == b.near_mesh and a.range_mesh == b.range_mesh and a.sounds.step == b.sounds.step
			and a.slide.get_animation("Recoil") == b.slide.get_animation("Recoil")
			and a.skin_mat.get_shader_parameter("pigment") == b.skin_mat.get_shader_parameter("pigment"))
		_check("independent poses, hit flashes and charge cues",
			a.anim != b.anim and a.posture != b.posture and a.skin_mat != b.skin_mat and a.charge != b.charge)
		var shadow := a.body.get_parent().get_node("Shadow") as MeshInstance3D
		_check("one untextured shadow surface follows the same bones",
			shadow.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
			and a.body.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			and shadow.mesh.get_surface_count() == 1 and shadow.mesh.surface_get_material(0) == null
			and shadow.mesh.surface_get_array_index_len(0) <= 30000 and shadow.skin == a.body.skin
			and shadow.get_node(shadow.skeleton) == a.posture.get_skeleton()
			and shadow.transform.is_equal_approx(a.body.transform))
		var collider := a.collider.shape as CapsuleShape3D
		_check("Stalker capsule, weak point and score",
			is_equal_approx(collider.radius, 0.4) and is_equal_approx(collider.height, 1.25)
			and a.head_y == 0.85 and a.score_value == 50)
		a.update_mesh(10000.0)
		_check("distant skin keeps the same materials and rig", a.body.mesh == a.range_mesh
			and a.range_mesh.surface_get_array_len(0) * 2 < a.near_mesh.surface_get_array_len(0)
			and a.body.get_active_material(0) == a.skin_mat and a.body.get_active_material(2) == a.charge)
		a.update_mesh(1.0)
		_check("melee skin restores cleanly", a.body.mesh == a.near_mesh and a.body.get_active_material(0) == a.skin_mat)
		var sky: Node = main.atmosphere
		var was: String = sky.tod
		sky.tod = "dusk" if was != "dusk" else "night"
		a._animate_kit(0.0)
		_check("the Stalker follows the time of day", a.tod == sky.tod and a._sky_ease != null)
		sky.tod = was
		a._animate_kit(0.0)
		a._anim_loop("gather")
		a._animate_kit(1.0 / 60.0)
		var plates: Vector3 = a.skin_mat.get_shader_parameter("signal_light")
		a._anim_loop("run")
		a._animate_kit(0.1)
		_check("Gather lights the plates and an interrupted run clears them",
			plates.y > 0.0 and a.skin_mat.get_shader_parameter("signal_light") == Vector3.ZERO)
		a._shoot_bolt()
		_check("one moving muzzle and independent recoil", a.shots == 1 and a.slide.is_playing()
			and a._muzzle().is_equal_approx(a.gun_muzzle.global_position) and b.shots == 0 and not b.slide.is_playing())
		a.take_damage(1.0, "ballistic", main.player.global_position)
		_check("local hit response", a.flash_t > 0.0 and b.flash_t == 0.0)
		a.take_damage(999.0, "ballistic", main.player.global_position, a.global_position + Vector3.UP * a.head_y)
		_check("one headshot, one Spitter, one free slot", a.headshot_kill and waves.kills == 1 and waves.alive_count == 17
			and a.released and not a.gun.visible and a.spent.pickup.state.id == "spitter"
			and a.spent.pickup.is_in_group("weapon_pickup") and a.spent.mesh.has_meta("support_points")
			and a.spent.pickup._model == a.spent and a.spent.mesh == Weapons.released("spitter"))
	elif not animated:
		_check("procedural mode loads no hero scene", Shearjaw.game_asset == null and Weapons.spitter_mesh == null
			and actors.front().model.is_empty())
	waves.abort()
	await get_tree().process_frame
	if animated:
		_dusk_light()
	if animated and failures == 0:
		await _squad()
	print("SHEARJAWTEST DONE: %d failure(s)" % failures)
	main.test_finished(failures)


## The cool light on the shoulders belongs to dusk over warm ground. Headless
## runs draw nothing, so work out the shader's own weight at each time of day.
func _dusk_light() -> void:
	var weight := RegEx.create_from_string("(?m)^\\s*float dusk = (.+);").search(Shearjaw.HIDE)
	var glow := RegEx.create_from_string("(?m)^\\s*EMISSION \\+= [^;]*\\bdusk\\b[^;]*;").search(Shearjaw.HIDE)
	var formula := Expression.new()
	var found := weight != null and glow != null and Shearjaw.HIDE.contains("if (dusk > 0.0)") and formula.parse(weight.get_string(1), ["moon", "open_sky"]) == OK
	_check("the skin adds the dusk sheen to its own light", found)
	if found:
		var at := func(tod: String, open: float) -> float:
			return formula.execute([Shearjaw.MOON.get(tod, 0.0), open])
		_check("no dusk sheen by day, at night or on cold ground", at.call("day", 1.0) == 0.0
			and at.call("night", 1.0) == 0.0 and at.call("dusk", 0.0) == 0.0
			and is_equal_approx(at.call("dusk", 1.0), 0.28 * 0.72))
	var here := Levels.current
	var lit: Array = []
	for id: String in Levels.ORDER:
		Levels.current = id
		var sample: Node3D = Shearjaw.game_asset.instantiate()
		main.world.add_child(sample)
		var coat := Shearjaw.coat_skin(sample, "dusk").get_surface_override_material(0) as ShaderMaterial
		if coat.get_shader_parameter("open_sky") > 0.0:
			lit.append(id)
		sample.free()
	Levels.current = here
	_check("dusk sheen only where the ground matches the hide (%s)" % ", ".join(lit), lit == Levels.ORDER.filter(func(id: String): return id in Body.WARM_DUSK)
		and not lit.is_empty() and not "arctic" in lit)


func _after_spawn(enemy: Enemy, small: bool) -> Array:
	var stage := Node3D.new()
	main.world.add_child(stage)
	var prop := Weapons.spitter_mesh
	if enemy.get_script() == Enemy:
		Weapons.spitter_mesh = null
	seed(9241)
	enemy.setup("stalker", 10)
	if small:
		enemy.shrink()
	stage.add_child(enemy)
	var after_spawn := randi()
	enemy._drop_weapon()
	var after_drop := randi()
	Weapons.spitter_mesh = prop
	stage.free()
	return [after_spawn, after_drop]


func _squad() -> void:
	var post := Vector3(-2, 0, 12)
	var squad := Squad.new({"home": post, "tier": 3, "members": [
		{"type": "stalker", "post": post, "elite": "cloaked"},
		{"type": "stalker", "post": post + Vector3.RIGHT * 4.0, "elite": "splitter"},
		{"type": "trooper", "post": post + Vector3.RIGHT * 8.0, "elite": ""}]})
	squad.spawn(main.world, main.player, main.arena)
	var hidden := squad.members[0] as Shearjaw
	var parent := squad.members[1] as Shearjaw
	_check("campaign squad uses the same Stalker and keeps other species", hidden and parent
		and parent.wave == 5 and squad.members[2] is Thorn and squad.members[2].type == "trooper")
	if hidden and parent:
		_check("elite gold and cloak start on the skinned body", hidden.body.transparency > 0.8
			and not hidden.glow_light.visible and parent.skin_mat.get_shader_parameter("glow") == Enemy.ELITE_GOLD)
		hidden._cloak_update(1.0, 3.0)
		_check("near cloak reveals the body and cell", hidden.body.transparency == 0.0 and hidden.glow_light.visible)
		parent.take_damage(999.0, "melee", main.player.global_position)
		await get_tree().process_frame
		var spawn := get_tree().get_nodes_in_group("enemy").filter(func(e): return e.minion)
		_check("splitter children use small skins without guns", spawn.size() == Enemy.SPLIT_COUNT
			and spawn.all(func(e): return (e is Shearjaw and e.weapon_id == "" and not e.gun.visible
				and e.visual.scale.is_equal_approx(Vector3.ONE * Enemy.SPLIT_SCALE))))
		_check("offspring spit from the moving mouth at their own height", spawn.all(func(e):
			var local: Vector3 = e.to_local(e._muzzle())
			return (e.mouth and e.discharge.get_parent() == e.mouth and local.y > 0.2
				and local.y < e.height and local.z < -0.18)))
		var before := get_tree().get_node_count_in_group("weapon_pickup")
		for child in spawn:
			child.take_damage(999.0, "melee", main.player.global_position)
		_check("no pickup duplication from minions", before == get_tree().get_node_count_in_group("weapon_pickup"))
	squad.despawn()
