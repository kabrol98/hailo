extends Node3D
## One of the Thorn acting in a cutscene: the game's own body and clips, on the
## scene's clock, with no mind and no collider.

const Body = preload("res://scripts/thorn/body.gd")
const Shearjaw = preload("res://scripts/shearjaw/stalker.gd")

var anim: AnimationPlayer
var rig: Skeleton3D


## Null when the game runs without the creature's model.
static func build(parent: Node, kind: String, tod := "night") -> Node3D:
	var path: String = Shearjaw.GAME_PATH if kind == "stalker" else "res://assets/thorn/%s.scn" % kind
	if not ResourceLoader.exists(path):
		return null
	var b: Node3D = load("res://scripts/cutscene/beast.gd").new()
	parent.add_child(b)
	var body: Node3D = (load(path) as PackedScene).instantiate()
	body.rotation.y = PI / 2
	b.add_child(body)
	if kind == "stalker":
		Shearjaw.dress(body, tod)
	else:
		Body.coat_skin(body, tod)
	b.anim = body.find_child("AnimationPlayer", true, false)
	b.rig = body.find_children("*", "Skeleton3D", true, false)[0]
	b.anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	return b


## Hold `clip` at `t` seconds, round and round if it is a gait.
func pose(clip: String, t: float, blend := 0.0) -> void:
	if anim.current_animation != clip:
		anim.play(clip, blend)
	var n := anim.get_animation(clip).length
	anim.seek(fposmod(t, n) if anim.get_animation(clip).loop_mode != Animation.LOOP_NONE else clampf(t, 0.0, n), true)
