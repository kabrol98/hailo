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

## [who, how far from the light, which way round it, clip]. Nineteen, huddled in
## twos and threes, and Lin between them and the way in.
const LIGHT := Vector3(0, 0, 1.4)
const PEOPLE := [
	["paramedic", 2.9, 0.12, "stand"],
	["girl", 1.5, 0.75, "crouch"], ["boy", 1.35, 1.15, "crouch"], ["cardigan", 2.0, 0.95, "crouch"],
	["elder", 1.6, 1.95, "crouch"], ["coat", 2.3, 2.15, "nervous"], ["sweater", 2.9, 1.75, "stand"],
	["doctor", 1.45, 2.85, "crouch"], ["hoodie", 1.9, 3.2, "crouch"], ["jacket", 2.7, 2.95, "nervous"], ["blazer", 3.2, 3.35, "stand"],
	["girl", 1.4, 3.95, "crouch"], ["coat", 2.1, 4.15, "crouch"], ["cardigan", 3.0, 3.85, "stand"],
	["boy", 1.5, 4.85, "crouch"], ["elder", 2.0, 5.1, "crouch"], ["sweater", 2.8, 4.75, "nervous"],
	["jacket", 1.9, 5.65, "crouch"], ["hoodie", 3.3, 5.35, "look"],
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
		var a: float = p[2]
		c.position = LIGHT + Vector3(sin(a), 0, -cos(a)) * float(p[1])
		# in to the light, but not Lin
		c.rotation.y = -a + (PI if c.who != "paramedic" else 0.0) + rng.randf_range(-0.35, 0.35)
		c.cue(0.0, p[3], rng.randf_range(0.0, 5.0), 0.3, rng.randf_range(0.9, 1.05))
		_people.append(c)
	# what they've been burning: a lamp somebody carried all the way down
	var lamp := MeshInstance3D.new()
	var glass := CylinderMesh.new()
	glass.top_radius = 0.06
	glass.bottom_radius = 0.07
	glass.height = 0.2
	lamp.mesh = glass
	var lit := StandardMaterial3D.new()
	lit.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lit.albedo_color = Color(1.0, 0.68, 0.34) * 2.6
	lamp.material_override = lit
	lamp.position = LIGHT + Vector3(0, 0.14, 0)
	add_child(lamp)
	var glow := OmniLight3D.new()
	glow.light_color = Color(1.0, 0.66, 0.34)
	glow.light_energy = 2.4
	glow.omni_range = 7.0
	glow.position = LIGHT + Vector3(0, 0.7, 0)
	add_child(glow)
