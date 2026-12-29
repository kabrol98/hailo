extends Node3D
## Somebody who isn't a soldier (tools/people): the same cues, places and
## glances as marine.gd takes.

const FOLDER := "res://assets/characters/people/"
const WOMEN := ["jacket", "cardigan", "blazer", "girl", "paramedic"]
## Hips of the skeletons the clips were made on.
const HIPS := {"f": 0.919, "m": 0.895}
const PACE := {"walk_f": 1.214, "walk_m": 1.012, "run_f": 2.765, "run_m": 2.88}

var who := ""
var anim: AnimationPlayer
var rig: Skeleton3D
var way: Array = []
var gaze: Array = []
var scale_up := 1.0
var _cues: Array = []
var _next := 0
var _turn := Vector2.ZERO
var _heed := 0.0


static func build(parent: Node, person: String) -> Node3D:
	var c: Node3D = load("res://scripts/cutscene/civilian.gd").new()
	c.who = person
	c.name = person.capitalize()
	parent.add_child(c)
	c._make()
	return c


func _make() -> void:
	var body: Node3D = (load(FOLDER + who + ".scn") as PackedScene).instantiate()
	add_child(body)
	body.rotation.y = PI   # they face +Z, everybody else -Z
	rig = body.get_node("Skeleton3D")
	anim = body.get_node("AnimationPlayer")
	anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	scale_up = float(body.get_meta("hips")) / HIPS[sex()]
	rig.motion_scale = scale_up


func sex() -> String:
	return "f" if who in WOMEN else "m"


## `clip` without its _f or _m plays whichever suits.
func cue(when: float, clip: String, start := 0.0, blend := 0.3, speed := 1.0) -> void:
	if not anim.has_animation(clip):
		clip += "_" + sex()
	_cues.append([when, clip, start, blend, speed])


## Metres a second that suit a walk or a run, so that feet don't slide.
func pace(clip: String) -> float:
	return PACE[clip + "_" + sex()] * scale_up


func act(t: float, dt: float) -> void:
	while _next < _cues.size() and t >= float(_cues[_next][0]):
		var c: Array = _cues[_next]
		anim.play(c[1], c[3] if _next > 0 else 0.0, c[4])
		anim.seek(fposmod(float(c[2]) + t - float(c[0]) - dt, anim.current_animation_length))
		_next += 1
	anim.advance(dt)
	if not way.is_empty():
		_stand(t)
	if not gaze.is_empty():
		_look(t, dt)


func _stand(t: float) -> void:
	var i := 0
	while i < way.size() - 1 and t >= float(way[i + 1][0]):
		i += 1
	var a: Array = way[i]
	var c: Array = way[mini(i + 1, way.size() - 1)]
	var u := clampf((t - float(a[0])) / maxf(float(c[0]) - float(a[0]), 0.001), 0.0, 1.0)
	global_position = (a[1] as Vector3).lerp(c[1], u)
	var from: Vector3 = a[2] - a[1]
	var to: Vector3 = c[2] - c[1]
	rotation.y = lerp_angle(atan2(-from.x, -from.z), atan2(-to.x, -to.z), smoothstep(0.0, 1.0, u))


func bone(b: String) -> Vector3:
	return rig.global_transform * rig.get_bone_global_pose(rig.find_bone(b)).origin


func _look(t: float, dt: float) -> void:
	var i := 0
	while i < gaze.size() - 1 and t >= float(gaze[i + 1][0]):
		i += 1
	var soon := 1.0 if dt <= 0.0 else 1.0 - exp(-dt * 4.0)
	_heed = lerpf(_heed, gaze[i][2], soon)
	if _heed < 0.01:
		return
	var what: Vector3 = gaze[i][1].call() if gaze[i][1] is Callable else gaze[i][1]
	var d := rig.global_basis.orthonormalized().inverse() * (what - bone("Head"))
	var want := Vector2(clampf(atan2(d.x, d.z), -1.1, 1.1), clampf(atan2(d.y, Vector2(d.x, d.z).length()), -0.6, 0.6))
	_turn = _turn.lerp(want, soon)
	# turned on top of what the clip does, neck and head sharing it
	for part: Array in [["Neck", 0.4], ["Head", 0.6]]:
		var b := rig.find_bone(part[0])
		var pose := rig.get_bone_global_pose(b)
		var by := _turn * _heed * float(part[1])
		pose.basis = Basis(Vector3.UP, by.x) * Basis(Vector3.RIGHT.rotated(Vector3.UP, 0.0), -by.y) * pose.basis
		rig.set_bone_global_pose(b, pose)
