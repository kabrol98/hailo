## Presentation contracts shared by the five encounters. The campaign tests
## exercise the fights on their maps. Here we can stop on an exact pose and
## check the rig against the damageable nodes in both model settings.
extends Node

const APEX := {
	"brood_mother": [54, 8, 4],
	"rime": [59, 6, 8],
	"lancer_spire": [22, 4, 2],
	"spine": [35, 4, 4],
	"colossus": [42, 5, 4],
}
const ApexSkin = preload("res://scripts/thorn/apex_skin.gd")
var main: Node
var failures := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


func _check(label: String, ok: bool) -> void:
	print("PASS " if ok else "FAIL ", label)
	if not ok:
		failures += 1


func _run() -> void:
	main.start_game()
	main.player.scripted = true
	main.player.godmode = true
	main.waves.set_physics_process(false)
	var animated: bool = main.settings.get_v("models") == "kit"
	var tod: String = main.atmosphere.tod
	for kind: String in APEX:
		var stage := Node3D.new()
		main.world.add_child(stage)
		var boss: Node3D = load("res://scripts/campaign/bosses/" + kind + ".gd").new()
		boss.player = main.player
		boss.home = Vector3(18, 0, -22)
		boss.position = boss.home
		boss.home_yaw = 1.1
		if kind == "lancer_spire":
			boss.configure({"pylons": [boss.home + Vector3.RIGHT * 12]})
		stage.add_child(boss)
		boss.set_physics_process(false)
		await get_tree().physics_frame
		await get_tree().physics_frame
		var art: ApexSkin = boss._art
		_check(kind + " follows model setting", (art != null) == animated)
		if art:
			_inspect(art)
			_check(kind + " eases into the light of the next time of day", _follows_clock(art))
			# Sample explicitly. In normal play the modifier runs after the mixer
			# and Godot restores the pre-modifier pose at the end of each frame.
			art.active = false
			art.player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
			match kind:
				"brood_mother":
					_brood(boss, art)
				"rime":
					_rime(boss, art)
				"lancer_spire":
					_spire(boss, art)
				"spine":
					_spine(boss, art)
				"colossus":
					_colossus(boss, art)
		else:
			_check(kind + " procedural body", boss.find_children("*", "MeshInstance3D", true, false).size() > 8)
		boss.reset_fight()
		await get_tree().physics_frame
		await get_tree().physics_frame
		if art:
			_check(kind + " restores sealed idle", not art.dead and art.open == 0.0 and art.player.assigned_animation == "Idle")
			if kind == "brood_mother":
				for i in 4:
					_target(art, boss.sacs[i], "Sac%d" % i)
			art.death()
			_check(kind + " independent final pose", art.dead and art.player.assigned_animation == "Death"
					and art.eyes.emission_energy_multiplier < 0.1)
			main.atmosphere.tod = "dusk"
			art._light(0, 0, 0)
		var ease_: Tween = art._sky_ease if art else null
		stage.free()
		main.atmosphere.tod = tod
		if ease_:
			await get_tree().process_frame
			await get_tree().process_frame
			_check(kind + " freed while its light is changing", not ease_.is_valid())
	print("APEXARTTEST DONE: %d failure(s)" % failures)
	main.test_finished(failures)


func _inspect(art: ApexSkin) -> void:
	var spec: Array = APEX[art.kind]
	_check(art.kind + " skeleton, library and detachable parts", art.rig.get_bone_count() == spec[0]
			and art.player.get_animation_list().size() == spec[1] and art.parts.size() == spec[2])
	var body := art.rig.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var shadow: MeshInstance3D = art.rig.get_node("Shadow")
	_check(art.kind + " compact shadow", shadow.mesh.get_surface_count() == 1 and shadow.skin == body.skin)
	var isolated := true
	for mesh: Mesh in [body.mesh, art.model.get_meta("range_mesh"), shadow.mesh]:
		isolated = isolated and _clean_mesh(mesh, body.skin, art)
	_check(art.kind + " no extra copy of weak points in any skinned mesh", isolated)


## Same crossing as the rest of the Thorn (rostertest), with a reset of the
## fight in the middle: dusk, night before that is over, then a jump to day.
func _follows_clock(art: ApexSkin) -> bool:
	var sky: Node = main.atmosphere
	var before: String = sky.tod
	var ok := true
	var eases: Array[Tween] = []
	for step: Array in [["dusk", 0.0, 0.0], ["dusk", 0.5, 0.14], ["night", 0.5, 0.57], ["day", 0.0, 0.0]]:
		sky.tod = step[0]
		art._light(0, 1, 1)
		art.reset()
		if art._sky_ease:
			art._sky_ease.custom_step(ApexSkin.Body.SKY_EASE * step[1])
			eases.append(art._sky_ease)
		ok = ok and is_equal_approx(art.coat.get_shader_parameter("moon"), step[2])
	for old in eases:
		old.custom_step(ApexSkin.Body.SKY_EASE)
	ok = ok and art.coat.get_shader_parameter("moon") == 0.0 and eases.size() == 3
	sky.tod = before
	art._light(0, 1, 1)
	return ok


func _clean_mesh(mesh: Mesh, skin: Skin, art: ApexSkin) -> bool:
	var cut := {}
	for i in skin.get_bind_count():
		var key := skin.get_bind_name(i)
		if key.is_empty():
			key = art.rig.get_bone_name(skin.get_bind_bone(i))
		if art.parts.has(String(key)):
			cut[i] = true
	if cut.size() != art.parts.size():
		return false
	for i in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(i)
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		for j in bones.size():
			if weights[j] > 0.001 and cut.has(bones[j]):
				return false
	return true


func _target(art: ApexSkin, part: Node3D, key: String) -> void:
	var mesh: MeshInstance3D = part._mesh
	var shape: CollisionShape3D = part.find_children("*", "CollisionShape3D", false, false)[0]
	_check(art.kind + " target " + key, mesh.mesh == art.parts[key]
			and mesh.global_position.distance_to(shape.global_position) < 0.002
			and mesh.material_override == null)


func _point(art: ApexSkin, key: String) -> Vector3:
	return art.rig.to_global(art.rig.get_bone_global_pose(art.rig.find_bone(key)).origin)


func _brood(b: Node3D, art: ApexSkin) -> void:
	for i in 4:
		_target(art, b.sacs[i], "Sac%d" % i)
		_check("resting nest %d matches the game socket" % i, b.sacs[i]._mesh.global_position.distance_to(
				art.rig.to_global(art.rig.get_bone_global_rest(art.rig.find_bone("Sac%d" % i)).origin)) < 0.002)
	b.mode = "charge_windup"
	b.mode_t = 0.33
	b._animate(0.2, 0)
	_check("windup follows the clock", art.player.assigned_animation == "Gather"
			and is_equal_approx(art.player.current_animation_position, 0.77))
	b.mode = "charge"
	b._animate(0.1, b.CHARGE_SPEED)
	_check("15 m/s charge", art.player.assigned_animation == "Run" and art.player.speed_scale == 1.0)
	b._set_exposed(true)
	b._animate(0.5, b.CHARGE_SPEED)
	_check("wing cases spread when the sacs break", art.open > 0.99)


func _rime(b: Node3D, art: ApexSkin) -> void:
	for i in 4:
		_target(art, b.plates[i], "Plate%d" % i)
		_target(art, b.weak_points[i], "Core%d" % i)
	var high := 0.0
	var low := 0.0
	var drift := 0.0
	for j in 89:
		b.mode = "slam_windup" if j < 66 else "slam_recover"
		b.mode_t = (66 - j if j < 66 else 120 - j) / 60.0
		b._animate(1.0 / 60.0, 0)
		art.player.advance(1.0 / 60.0)
		art._process_modification()
		for i in 4:
			drift = maxf(drift, _point(art, "Plate%d" % i).distance_to(b.plates[i]._mesh.global_position))
		for side in [".L", ".R"]:
			var palm := _point(art, "Palm" + side).y - b.global_position.y
			if j == 42:
				high += palm * 0.5
			elif j == 66:
				low += palm * 0.5
	_check("plate movement matches the original damage bodies (%.4f m)" % drift, drift < 0.003)
	_check("both palms on the shockwave beat (%.2f to %.2f m)" % [high, low], high > 3.2 and absf(low - 0.7424) < 0.012)


func _spire(b: Node3D, art: ApexSkin) -> void:
	_check("pylon inherits the floating crystal", b.pylons[0]._crystal.mesh == art.parts.Crystal)
	b._set_open(true)
	b._animate(1.0)
	var id := art.rig.find_bone("Petal0")
	var tip := art.rig.get_bone_global_rest(id).basis.y
	art._process_modification()
	var actual := art.rig.get_bone_global_pose(id).basis.y
	_check("open cage clears the core from below", art.open > 0.99 and actual.angle_to(tip) > 1.85)
	_check("beam emitter stays on the eye", b._eye().distance_to(_point(art, "Lens")) < 0.13)


func _spine(b: Node3D, art: ApexSkin) -> void:
	for i in 3:
		_target(art, b.roots[i], "Node%d" % i)
		_check("tethered to landing %d" % (i + 1), _point(art, "Node%d" % i).distance_to(b.roots[i]._mesh.global_position) < 0.25)
	_target(art, b.core, "Pearl")
	art.cut_root(1)
	art.spine(0.8, true, 0)
	art.lash()
	_check("only broken tendon retracts", art._cut == Vector3.UP and art.open > 0.99)
	_check("lash animation", art.player.assigned_animation == "Lash")


func _colossus(b: Node3D, art: ApexSkin) -> void:
	for i in 4:
		_target(art, b.knees[i], "Knee%d" % i)
	var error := 0.0
	for state in ["walk", "toppled", "exposed"]:
		b.mode = state
		b._body_y = b.BODY_Y if state == "walk" else b.DOWN_Y
		b._broken[0] = true
		b._feet[1] += Vector3(0.5, 0.25, -0.2)
		b._animate(1.0)
		art._process_modification()
		for i in 4:
			var center: Vector3 = b.knees[i]._mesh.global_position
			error = maxf(error, _point(art, "Lower%d" % i).distance_to(center))
			error = maxf(error, _point(art, "Knee%d" % i).distance_to(center))
			error = maxf(error, _point(art, "Foot%d" % i).distance_to(b._feet[i] + Vector3.UP * 1.2))
	_check("knees and feet follow the hull through collapse (%.4f m)" % error, error < 0.003)
