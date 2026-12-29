extends "res://scripts/cutscene/scene.gd"
## The Brood Mother is dead. What she was lying on is ours.

const LINES := [
	"OKAFOR: That's ours. Why would she want something of ours?",
	"COMMAND: Good work, Hold. Take the key from the body. Leave the crate.",
	"OKAFOR: Director, what's in the crate?",
	"COMMAND: Fertiliser, Sergeant. Leave the crate.",
]

var crate: Node3D
var boss: Node3D


func _build() -> void:
	var c := crate.global_position
	var front := crate.global_basis.z
	front.y = 0.0
	front = front.normalized()
	var side := front.cross(Vector3.UP)
	if boss != null and is_instance_valid(boss):
		# She falls wherever the fight ended. Lay her behind the crate.
		var p := c - front * 6.5 + side * 1.5
		boss.global_position = Vector3(p.x, ground(p.x, p.z), p.z)
		# the world has stopped, maybe halfway through her fall
		if boss._art:
			var anim: AnimationPlayer = boss._art.player
			anim.play("Death")
			anim.seek(anim.current_animation_length, true)
	fade_to(1.0, 0.0, 0.01)
	fade_to(0.0, 0.3, 1.4)
	# down off the body, to the crate, to the shoots in the lid
	shot(0.0, 5.0, [c + front * 7.0 + side * 4.0 + Vector3.UP * 3.0, c - front * 5.0 + Vector3.UP * 1.6, 46.0],
		[c + front * 4.6 + side * 1.4 + Vector3.UP * 1.7, c + Vector3.UP * 0.7, 42.0])
	var e := say(4.4, LINES[0])
	shot(5.0, e + 0.6, [c + front * 4.6 + side * 1.4 + Vector3.UP * 1.7, c + Vector3.UP * 0.7, 42.0],
		[c + front * 2.7 + side * 0.2 + Vector3.UP * 1.0, c + Vector3.UP * 0.62, 38.0])
	var cut := e + 0.6
	e = say(cut + 0.5, LINES[1])
	e = say(e + 0.6, LINES[2])
	shot(cut, e + 0.4, [c + front * 1.9 - side * 1.7 + Vector3.UP * 1.9, c + Vector3.UP * 1.15, 40.0],
		[c + front * 1.5 - side * 1.2 + Vector3.UP * 1.7, c + Vector3.UP * 1.2, 34.0])
	cut = e + 0.4
	e = say(cut + 0.9, LINES[3])
	shot(cut, e + 1.6, [c + front * 2.1 + Vector3.UP * 0.75, c + Vector3.UP * 0.6, 34.0],
		[c + front * 2.4 + Vector3.UP * 0.8, c + Vector3.UP * 0.62, 36.0])
	fade_to(1.0, e + 0.7, e + 1.5)
	length = e + 1.7
