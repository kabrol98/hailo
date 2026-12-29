extends Node3D
## The people still waiting on Meridian's last roof: they stand about behind
## the barrier while the player is near, and are gone once the Spine is dead
## (cutscene/hulk_falls.gd takes the last of them off). For show only: no
## colliders, nothing the Thorn can see, nothing from the game's random stream.

const Civilian = preload("res://scripts/cutscene/civilian.gd")
## Who, where (local to the roof), facing, what they do, how far into it.
const PEOPLE := [
	["elder", Vector3(-8.0, 0, 4.4), 1.3, "stand", 1.0], ["coat", Vector3(-8.7, 0, 3.4), 1.6, "nervous", 0.0],
	["cardigan", Vector3(-6.0, 0, 6.6), 0.5, "stand", 2.6], ["boy", Vector3(-6.7, 0, 7.0), 0.4, "look", 0.7],
	["hoodie", Vector3(-10.3, 0, 8.6), 2.2, "nervous", 3.1], ["blazer", Vector3(-11.4, 0, 1.0), 1.4, "look", 1.9],
]
const NEAR := 42.0

var _people: Array = []
var _t := 0.0


static func build(roof: Node3D) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var e: Node3D = load("res://scripts/environment/evacuation.gd").new()
	e.name = "Evacuation"
	roof.add_child(e)
	for p: Array in PEOPLE:
		var c := Civilian.build(e, p[0])
		c.position = p[1]
		c.rotation.y = -PI / 2 + p[2] - PI / 2
		c.cue(0.0, p[3], p[4])
		c.act(0.0, 0.0)
		e._people.append(c)


func _process(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null or not is_visible_in_tree() or cam.global_position.distance_to(global_position) > NEAR:
		return
	if _gone():
		queue_free()
		return
	_t += delta
	for c: Node3D in _people:
		c.act(_t, delta)


func _gone() -> bool:
	var campaign: Node = get_tree().current_scene.get("campaign")
	if campaign == null:
		return false
	var spine: Node = campaign.by_id.get("meridian.apex.spine")
	return spine != null and spine.is_complete()
