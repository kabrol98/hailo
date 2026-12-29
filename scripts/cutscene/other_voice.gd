extends "res://scripts/cutscene/eyes.gd"
## In the hold of the Heron. A channel nobody uses opens, and somebody who is
## supposed to be dead asks them to look at what they are standing among. Then
## the Spire looks in, past the two of them, at the same thing.

const LINES := [
	"CPT. HALE: Don't answer this. They're listening to you, not to me. Look in the hold.",
	"CPT. HALE: Six ships down in this canyon. Every one was carrying that.",
	"CPT. HALE: Now ask yourself what the tower's been shooting at.",
]
const Watch = preload("res://scripts/campaign/spire_watch.gd")
const DECK := 0.95
## A crate that has split open, in the light of the torn side.
const PRIZE := Vector3(2.3, 0.45, -1.95)

var _pose := Transform3D.IDENTITY
var _see := 0.0
var _aim_at: Array = []
var _beam: MeshInstance3D
var _hot: ShaderMaterial
var _pool: OmniLight3D
var _through: SpotLight3D
## The recorder they have just played stands where they walk.
var _lantern: Node3D


func _stage() -> void:
	enter = 0.0
	stride = 0.7
	main.atmosphere.apply_time_of_day("dusk")
	_pose = Transform3D(Basis(Vector3.UP, arena.HERON_YAW), Vector3(arena.HERON.x, arena.height_at(arena.HERON.x, arena.HERON.z), arena.HERON.z))
	score("other_voice_music", &"Music", 0.0)
	score("other_voice_sound", &"Effects", 3.0)
	fade_to(1.0, 0.0, 0.02)
	fade_to(0.0, 0.2, 1.4)
	var one := 3.4
	var a := say(one, LINES[0])
	var two := a + 3.6
	var b := say(two, LINES[1])
	var three := b + 1.5
	var c := say(three, LINES[2])
	_see = c + 0.5
	length = _see + 6.9
	fade_to(1.0, length - 0.06, length)
	beats = {"hiss": one - 1.0, "one": one, "oned": a, "two": two, "twod": b, "three": three, "threed": c, "see": _see, "past": _see + 2.0, "still": _see + 3.6, "hot": _see + 5.2, "end": length}

	var eye := Vector3(0, 1.62, 0)
	path = [[0.0, _in(0.5, 0, -2.9) + eye], [a - 1.6, _in(0.35, 0, -2.5) + eye], [a + 1.2, _in(0.1, 0, -1.9) + eye], [two + 0.4, _in(-0.5, 0, 0.35) + eye], [b, _in(-0.45, 0, 0.7) + eye + Vector3(0, -0.25, 0)], [three + 1.2, _in(-0.55, 0, 1.75) + eye], [_see + 2.0, _in(-0.65, 0, 1.55) + eye], [_see + 4.0, _in(-0.55, 0, 1.2) + eye], [length, _in(-0.5, 0, 1.05) + eye]]
	var ok := person()
	var door := _in(-0.75, 0, -4.55)
	var by := _in(-0.95, 0, 1.95)
	var sprout := _in(-2.45, 0.7, 1.5)
	var back := _in(1.0, 0, -3.15)
	var bay := _in(-3.2, 2.2, -3.2)
	ok.way = [[0.0, door, _in(-0.4, 0, -6.4)], [one + 0.8, door, _in(-0.4, 0, -6.4)], [one + 1.7, door, _in(0.4, 0, -2.5)], [a - 0.9, door, _in(0.4, 0, -2.5)], [a - 0.2, door, _in(0.2, 0, 4.0)], [two + 0.3, by, sprout], [three - 0.4, by, sprout], [three + 0.5, by, back], [three + 2.2, back, _in(-0.4, 0, 1.0)], [_see + 0.4, back, _in(-0.4, 0, 1.0)], [_see + 1.1, back, bay], [_see + 2.6, back, bay], [_see + 3.5, back, _in(2.4, 0, -1.9)], [length, back, _in(2.4, 0, -1.9)]]
	ok.cue(0.0, "Look", 0.0)
	ok.cue(one - 0.5, "Radio", 0.0, 0.5)
	ok.cue(a - 0.4, "Walk", 0.0, 0.3)
	ok.cue(two + 0.2, "Examine", 0.0, 0.4)
	ok.cue(three - 0.1, "Walk", 0.0, 0.5)
	ok.cue(three + 2.1, "Idle", 0.0, 0.5)
	ok.cue(_see + 0.7, "Hold", 0.0, 0.25)
	var me := func() -> Vector3: return cam.global_position
	ok.gaze = [[0.0, _in(-0.4, 1.4, -6.4), 0.4], [one + 1.6, me, 0.9], [a - 0.8, _in(-1.0, 1.0, 3.0), 0.8], [two, sprout, 0.6], [two + 2.6, me, 0.8], [three + 0.2, back + Vector3(0, 1.5, 0), 0.5], [three + 2.2, me, 0.9], [_see + 0.6, bay, 1.0], [_see + 3.0, _in(PRIZE.x, PRIZE.y, PRIZE.z), 1.0]]
	var head := func() -> Vector3: return (ok.bone("Head") as Vector3) + Vector3(0, -0.12, 0)
	look = [[0.0, _in(-0.6, 1.9, -6.4), 60.0], [one - 0.5, head, 52.0], [a - 0.9, _in(2.2, 0.7, -1.2), 58.0], [a + 0.5, _in(0.4, 0.8, 6.0), 64.0], [two - 0.2, sprout, 54.0], [two + 2.4, sprout + Vector3(0, -0.05, 0), 42.0],
		[three + 0.1, _in(1.9, 0.7, -0.6), 60.0], [three + 2.2, head, 54.0], [_see + 0.6, _in(0.2, 1.1, -2.9), 62.0], [_see + 2.6, _in(1.9, 0.6, -2.1), 52.0], [_see + 4.0, _in(PRIZE.x, PRIZE.y, PRIZE.z), 38.0]]
	carry = [[0.0, 0.8], [a, 1.0], [two, 1.6], [three, 1.0], [length, 0.8]]
	quick = 1.05
	_look_in()
	_lantern = campaign.by_id.get("desert.intel.wreck")
	if _lantern != null:
		_lantern.visible = false
	# the light that is still in there, and dust hanging in it
	lamp(_in(3.0, 2.6, 0.9), _in(-2.6, 0.2, 1.5), Color(1.0, 0.74, 0.46), 3.4, 34.0, 9.0, true)
	lamp(_in(-0.4, 3.2, -1.2), _in(0.2, 0.0, -1.0), Color(1.0, 0.72, 0.44), 2.2, 30.0, 6.0, true)


## The Heron's own metres to the world's, from its deck.
func _in(x: float, y: float, z: float) -> Vector3:
	return _pose * Vector3(x, DECK + y, z)


## The Spire's own light, down through the hole its shot made. It goes along the
## floor, over him, and stops on what it was looking for.
func _look_in() -> void:
	_beam = MeshInstance3D.new()
	_beam.mesh = Watch._shaft()
	_hot = ShaderMaterial.new()
	_hot.shader = preload("res://scripts/campaign/spire_beam.gdshader")
	_beam.material_override = _hot
	_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_beam.custom_aabb = AABB(Vector3(-6, -6, -1), Vector3(12, 12, 2))
	stage.add_child(_beam)
	_pool = OmniLight3D.new()
	_pool.light_color = Watch.RED
	_pool.omni_range = 5.0
	_pool.shadow_enabled = true
	stage.add_child(_pool)
	_through = lamp(_in(-4.4, 2.4, -3.6), _in(0, 0, -3), Watch.RED, 0.0, 9.0, 14.0, true)
	_aim_at = [[_see, _in(-2.4, 0.0, -3.9)], [_see + 1.2, _in(0.1, 0.0, -3.2)], [_see + 2.0, _in(0.95, 1.15, -3.05)], [_see + 2.5, _in(1.05, 1.0, -2.95)], [_see + 3.6, _in(PRIZE.x, PRIZE.y, PRIZE.z)], [length, _in(PRIZE.x, PRIZE.y, PRIZE.z)]]


func _step(dt: float) -> void:
	super(dt)
	var on := smoothstep(_see, _see + 0.35, t)
	var heat := smoothstep(_see + 4.6, length, t)
	var to: Vector3 = ease_keys(_aim_at, t)
	var way := (_pose.basis * Vector3(-0.92, 0.25, -0.32)).normalized()
	# where it comes through the side
	var from := to + way * 24.0
	_beam.visible = on > 0.0
	_beam.look_at_from_position(from, to)
	var wide := lerpf(0.10, 0.26, heat)
	_beam.scale = Vector3(wide, wide, from.distance_to(to))
	var beat := 0.85 + 0.15 * sin(t * (9.0 + 26.0 * heat))
	_hot.set_shader_parameter("heat", heat * 1.6)
	_hot.set_shader_parameter("level", on * beat * (0.55 + 0.9 * heat))
	_pool.global_position = to + way * 0.55 + Vector3(0, 0.25, 0)
	_pool.light_energy = on * beat * (2.2 + 9.0 * heat)
	_through.look_at_from_position(to + way * 4.6, to)
	_through.light_energy = on * beat * (16.0 + 40.0 * heat)


func _restore() -> void:
	super()
	if _lantern != null:
		_lantern.visible = true
	main.atmosphere._clock_key = ""
	main.atmosphere.apply_clock(campaign.clock.t)
