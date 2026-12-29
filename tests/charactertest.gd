extends Node
## Sergeant Okafor, the cutscenes' marine (docs/art/okafor): his bones, his clips
## and their lengths, what he costs to draw, that a planted foot stays where it is
## and that a hand on the gun stays on it.
const SCENE := "res://assets/characters/okafor.scn"
const LENGTHS := {
	"Idle": 4.0, "Creep": 0.96, "Hold": 3.0, "Look": 3.0, "Fire": 1.14, "Backpedal": 0.76,
	"Thrown": 2.2, "Hurt": 3.6, "Help": 2.4,
	"Walk": 1.06, "Run": 0.68, "Examine": 9.0, "Radio": 4.0, "Wave": 1.5, "Sit": 6.0, "Reach": 3.2,
}
const LOOPS := ["Idle", "Creep", "Fire", "Backpedal", "Hurt", "Walk", "Run", "Radio", "Wave", "Sit"]
## Metres a second along his -Z. The floor has to pass under him at exactly this.
const SPEEDS := {"Creep": 1.4, "Backpedal": -1.8, "Walk": 1.35, "Run": 4.2}
const STEP := 1.0 / 60.0

var main: Node
var failures := 0
var body: Node3D
var skeleton: Skeleton3D
var player: AnimationPlayer


func _check(label: String, ok: bool) -> void:
	print("PASS " if ok else "FAIL ", label)
	if not ok:
		failures += 1


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


func _run() -> void:
	body = (load(SCENE) as PackedScene).instantiate()
	add_child(body)
	skeleton = body.get_node("Skeleton3D")
	player = body.get_node("AnimationPlayer")
	_bones()
	_budget()
	_clips()
	for clip: String in LENGTHS:
		_feet(clip)
		_hands(clip)
	_joins()
	body.queue_free()
	await get_tree().process_frame
	print("CHARACTERTEST DONE: %d failure%s" % [failures, "" if failures == 1 else "s"])
	main.finish(1 if failures else 0)


func _bones() -> void:
	var want: Array[String] = ["Root", "Hips", "Spine", "Chest", "Neck", "Head", "Weapon"]
	for side: String in [".L", ".R"]:
		for bone: String in ["Clavicle", "UpperArm", "Forearm", "Hand", "Thigh", "Shin", "Foot", "Toe"]:
			want.append(bone + side)
		for digit: String in ["Thumb", "Index", "Middle", "Ring", "Little"]:
			for joint in 3:
				want.append(digit + str(joint + 1) + side)
	var have: Array[String] = []
	for i in skeleton.get_bone_count():
		have.append(skeleton.get_bone_name(i))
	want.sort()
	have.sort()
	_check("exactly the %d bones the clips are written for" % want.size(), have == want)
	_check("the gun hangs from the right hand",
			skeleton.get_bone_parent(skeleton.find_bone("Weapon")) == skeleton.find_bone("Hand.R"))


func _budget() -> void:
	var suit: MeshInstance3D = skeleton.get_node("Body")
	var mesh: ArrayMesh = suit.mesh
	var triangles := 0
	var coarse := 0
	for i in mesh.get_surface_count():
		triangles += mesh.surface_get_array_index_len(i) / 3
		var last := mesh.surface_get_array_index_len(i)
		var lods: Dictionary = RenderingServer.mesh_get_surface(mesh.get_rid(), i).get("lods", [{}])[-1] if i == 0 else {}
		if lods.has("index_data"):
			last = (lods.index_data as PackedByteArray).size() / 4
		coarse += last / 3
	print("CHARACTERTEST triangles=%d far=%d materials=%d" % [triangles, coarse, mesh.get_surface_count()])
	_check("40 to 70 thousand triangles up close (%d)" % triangles, triangles >= 40000 and triangles <= 70000)
	_check("and a few thousand far away (%d)" % coarse, coarse < 4000)
	_check("no more than four materials", mesh.get_surface_count() <= 4)
	var box := mesh.get_aabb()
	_check("about 1.95 m tall, standing on the ground", absf(box.position.y) < 0.03 and box.size.y > 1.85 and box.size.y < 2.1)


func _clips() -> void:
	var names := Array(player.get_animation_list())
	names.sort()
	var want := LENGTHS.keys()
	want.sort()
	_check("the sixteen clips", names == want)
	for clip: String in LENGTHS:
		var a := player.get_animation(clip)
		_check("%s lasts %.2f s and %s" % [clip, LENGTHS[clip], "loops" if clip in LOOPS else "ends"],
				absf(a.length - float(LENGTHS[clip])) < 0.001 and (a.loop_mode == Animation.LOOP_LINEAR) == (clip in LOOPS))
	var speeds: Dictionary = _about("ground_speed")
	for clip: String in SPEEDS:
		_check("%s says how fast it goes" % clip, is_equal_approx(speeds.get(clip, 0.0), SPEEDS[clip]))


func _about(what: String) -> Dictionary:
	return player.get_animation_library("").get_meta(what)


func _pose(clip: String, t: float) -> void:
	player.play(clip)
	player.seek(t, true)
	player.pause()


func _at(bone: String) -> Transform3D:
	return skeleton.get_bone_global_pose(skeleton.find_bone(bone))


func _feet(clip: String) -> void:
	var contacts: Dictionary = _about("planted")[clip]
	var speed: float = SPEEDS.get(clip, 0.0)
	var worst := 0.0
	var frames := 0
	for side: String in contacts:
		for span: Array in contacts[side]:
			var start := Vector3.INF
			for i in floori((float(span[1]) - float(span[0])) / STEP) + 1:
				var t := float(span[0]) + i * STEP
				_pose(clip, t)
				var ball := _at("Toe." + side).origin - Vector3(0, 0, speed * i * STEP)
				if i == 0:
					start = ball
				worst = maxf(worst, Vector2(ball.x - start.x, ball.z - start.z).length())
				frames += 1
	if frames:
		_check("%s: a planted foot stays put (%.1f mm over %d frames)" % [clip, worst * 1000.0, frames], worst < 0.004)
	elif clip != "Thrown":
		_check("%s says when its feet are down" % clip, false)


func _hands(clip: String) -> void:
	var held: Dictionary = _about("held")[clip]
	var grip: Dictionary = _about("grip")
	var worst := 0.0
	var frames := 0
	for side: String in held:
		var place := Vector3(grip[side][0], grip[side][1], grip[side][2])
		for span: Array in held[side]:
			for i in floori((float(span[1]) - float(span[0])) / STEP) + 1:
				_pose(clip, float(span[0]) + i * STEP)
				worst = maxf(worst, (_at("Weapon").affine_inverse() * _at("Hand." + side).origin).distance_to(place))
				frames += 1
	if frames:
		_check("%s: the hands stay on the gun (%.1f mm over %d hand frames)" % [clip, worst * 1000.0, frames], worst < 0.004)
	elif clip != "Hurt":
		_check("%s has a hand on the gun" % clip, false)
	if clip in ["Idle", "Creep", "Fire", "Backpedal", "Walk", "Run", "Sit"]:
		_check("%s: both hands, all the time" % clip, frames >= int(2 * float(LENGTHS[clip]) / STEP))


## A loop's last frame is its first; Look starts where Hold stops.
func _joins() -> void:
	for clip: String in LOOPS:
		_check("%s closes" % clip, _apart(clip, 0.0, clip, LENGTHS[clip]) < 0.002)
	_check("Reach starts and ends as Sit does", _apart("Sit", 0.0, "Reach", 0.0) < 0.002 and _apart("Sit", 0.0, "Reach", LENGTHS["Reach"]) < 0.03)
	_check("Look carries on from Hold", _apart("Hold", LENGTHS["Hold"], "Look", 0.0) < 0.002)
	_pose("Thrown", LENGTHS["Thrown"])
	var rest := _at("Root").origin
	_check("Thrown ends 5 m to his left, on the ground", absf(rest.x + 5.0) < 0.1 and _at("Hips").origin.y < 0.35)


func _apart(a: String, ta: float, b: String, tb: float) -> float:
	var first: Array[Vector3] = []
	_pose(a, ta)
	for i in skeleton.get_bone_count():
		first.append(skeleton.get_bone_global_pose(i).origin)
	_pose(b, tb)
	var worst := 0.0
	for i in skeleton.get_bone_count():
		worst = maxf(worst, first[i].distance_to(skeleton.get_bone_global_pose(i).origin))
	return worst
