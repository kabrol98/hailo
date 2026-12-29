extends Node3D
## The people the Thorn carried off, alive at the bottom of the Hulk. They are
## only there if you played Lin's recording in Meridian (campaign.intel_read):
## nobody sends you, and nothing on the map says so. Finding them sets
## flags.found_lin, which decides how the campaign ends (cutscene/after.gd).
## Once you've gone on, they go too.
##
## The room comes from the zone's survivors(): {at: Vector3, yaw: float}, `at`
## in the middle of the floor and `yaw` turning -Z to the way in.

const Civilian = preload("res://scripts/cutscene/civilian.gd")
const Recordings = preload("res://scripts/campaign/recordings.gd")
const HEARD := "meridian.intel.square"
const NEAR := 9.0        # they've seen you
const SHOWN := 45.0      # drawn and moving
const GONE := 60.0       # and left, once found

## [who, where in the room, clip, how far into it]. Nineteen, with Lin in front.
const PEOPLE := [
	["paramedic", Vector3(0.4, 0, -1.6), "stand"], ["girl", Vector3(-0.5, 0, -0.9), "stand"], ["boy", Vector3(1.5, 0, -0.5), "stand"],
	["elder", Vector3(-2.0, 0, 0.4), "stand"], ["coat", Vector3(2.7, 0, 0.3), "nervous"], ["cardigan", Vector3(-1.1, 0, 0.7), "nervous"],
	["sweater", Vector3(0.6, 0, 1.1), "look"], ["hoodie", Vector3(3.5, 0, 1.5), "crouch"], ["doctor", Vector3(-3.3, 0, 1.4), "crouch"],
	["jacket", Vector3(-4.2, 0, 0.3), "nervous"], ["blazer", Vector3(1.9, 0, 2.2), "stand"], ["coat", Vector3(-2.2, 0, 2.5), "look"],
	["girl", Vector3(-1.5, 0, 2.1), "crouch"], ["sweater", Vector3(4.5, 0, 2.6), "stand"], ["cardigan", Vector3(3.1, 0, 3.1), "crouch"],
	["elder", Vector3(0.3, 0, 3.3), "crouch"], ["hoodie", Vector3(-4.6, 0, 2.7), "stand"], ["jacket", Vector3(-3.3, 0, 3.5), "crouch"],
	["boy", Vector3(1.2, 0, 3.7), "crouch"],
]

var campaign: Node
var _people: Array = []
var _t := 0.0


## Put them in `campaign`'s zone, if they belong there.
static func place(campaign_: Node) -> Node3D:
	if not campaign_.arena.has_method("survivors") or not campaign_.intel_read.has(HEARD) or campaign_.flags.has("found_lin"):
		return null
	var s: Node3D = load("res://scripts/campaign/survivors.gd").new()
	var room: Dictionary = campaign_.arena.survivors()
	s.campaign = campaign_
	s.name = "Survivors"
	campaign_.add_child(s)
	s.global_position = room.at
	s.rotation.y = float(room.yaw)
	return s


func _process(delta: float) -> void:
	var off := global_position.distance_to(campaign.player.global_position)
	visible = off < SHOWN
	if found() and off > GONE:
		queue_free()
	if not visible:
		return
	if _people.is_empty():
		_gather()
	_t += delta
	for c in _people:
		c.act(_t, delta)
	if not found() and off < NEAR and _seen():
		campaign.flags["found_lin"] = true
		for c in _people:
			c.gaze = [[0.0, func() -> Vector3: return campaign.player.global_position + Vector3.UP * 1.6, 1.0]]
		campaign.transmission.enqueue(Recordings.LINES["hulk.survivors"], true)
		campaign.save()


func found() -> bool:
	return campaign.flags.has("found_lin")


func _seen() -> bool:
	var from := global_position + Vector3.UP * 1.6
	var to: Vector3 = campaign.player.global_position + Vector3.UP * 1.5
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1)).is_empty()


func _gather() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 19
	for p: Array in PEOPLE:
		var c := Civilian.build(self, p[0])
		c.position = p[1]
		c.rotation.y = rng.randf_range(-0.5, 0.5) + 0.12 * (p[1] as Vector3).x
		c.cue(0.0, p[2], rng.randf_range(0.0, 5.0), 0.3, rng.randf_range(0.9, 1.05))
		_people.append(c)
