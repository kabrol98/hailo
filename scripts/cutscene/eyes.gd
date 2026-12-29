extends "res://scripts/cutscene/scene.gd"
## A scene through the player's own eyes. It fills in where the head is
## (`path`), what it looks at (`look`) and how the gun is carried (`carry`); this
## walks, breathes and turns it, and puts the player down where it ends.

const Dust := preload("res://scripts/cutscene/dust.gd")
const Marine := preload("res://scripts/cutscene/marine.gd")
const Vk9 := preload("res://scripts/firstperson/vk9.gd")

## Head: [seconds, where].
var path: Array = []
## [seconds, a place or a Callable that returns one, field of view].
var look: Array = []
## The gun: [seconds, 0 ready .. 1 low .. 2 put away].
var carry: Array = [[0.0, 0.0]]
## Head roll: [seconds, radians], and how far it is pitched back.
var roll: Array = [[0.0, 0.0]]
var pitch: Array = [[0.0, 0.0]]
## Seconds spent getting from the player's own view into the scene's, 0 for a
## cut, and out again at the end.
var enter := 0.9
var leave := 0.0
## How fast the head follows what it looks at.
var quick := 1.4
## Something that moves with everybody in it. `path` and `look` stay written as
## it stood when the scene began.
var mount: Node3D
## Once aboard: `look` gives places in the world, not as they stood.
var worldly := false
var _moored := Transform3D.IDENTITY
## Footfalls show in the picture.
var stride := 1.0
var people: Array[Node3D] = []
## Where the scene leaves the player: feet and what they face. Unset: where
## they were.
var lands := Vector3.INF
var facing := Vector3.INF
var dust: Node3D

var _from := Transform3D.IDENTITY
var _from_fov := 75.0
var _gun: Node3D
var _gun_rest := Transform3D.IDENTITY
var _gaze := Vector3.INF
var _gaze_v := Vector3.ZERO
var _bob := 0.0
var _last := Vector3.INF
## [object, property, its value before, what it becomes]
var _mood: Array = []
var _mood_keys: Array = [[0.0, 0.0]]
var _arms: Node3D


var _held := 0.0


func _build() -> void:
	bars = false
	_from = player.camera.global_transform
	_from_fov = player.camera.fov
	dust = Dust.new()
	stage.add_child(dust)
	_gun = player.viewmodel
	# as it is carried at the hip, not wherever a draw or a reload had it
	_gun_rest = Transform3D(Basis.IDENTITY, _gun.HIP_POS)
	_gun.reparent(cam, false)
	if Vk9.available():
		_arms = Vk9.build()
		cam.add_child(_arms)
		_arms.gun.visible = false
		_arms.visible = false
	fade_to(0.0, 0.0, 0.01)
	_stage()
	if enter > 0.0:
		_gaze = _from.origin - _from.basis.z * 8.0


## The scene itself.
func _stage() -> void:
	pass


## Somebody on the set. `tint` colours the armour, so that two of them can be told apart.
func person(who := "Okafor", tint := Color.WHITE) -> Node3D:
	var m := Marine.build(stage, tint)
	m.name = who
	people.append(m)
	return m


## Change `what`'s `prop` to `value` while the mood is on.
func grade(what: Object, prop: String, value: Variant) -> void:
	_mood.append([what, prop, what.get(prop), value])


## How much of the mood there is: [seconds, 0..1] ...
func mood(keys: Array) -> void:
	_mood_keys = keys


## A cone of light that casts no fog of its own.
func lamp(at: Vector3, to: Vector3, c: Color, energy: float, angle := 40.0, reach := 14.0, shadow := false) -> SpotLight3D:
	var l := SpotLight3D.new()
	l.light_color = c
	l.light_energy = energy
	l.spot_angle = angle
	l.spot_range = reach
	l.shadow_enabled = shadow
	l.light_volumetric_fog_energy = 0.0
	stage.add_child(l)
	if not at.is_equal_approx(to):
		l.look_at_from_position(at, to, Vector3.UP if absf((to - at).normalized().y) < 0.98 else Vector3.RIGHT)
	return l


## Value `k` of `keys` at `when`, smooth through every key (monotone cubic).
static func ease_keys(keys: Array, when: float, k := 1) -> Variant:
	var n := keys.size()
	if n == 1 or when <= float(keys[0][0]):
		return keys[0][k]
	if when >= float(keys[n - 1][0]):
		return keys[n - 1][k]
	var i := 0
	while i < n - 2 and when >= float(keys[i + 1][0]):
		i += 1
	if keys[0][k] is Vector3:
		return Vector3(_cubic(keys, i, when, k, 0), _cubic(keys, i, when, k, 1), _cubic(keys, i, when, k, 2))
	return _cubic(keys, i, when, k, -1)


static func _part(v: Variant, axis: int) -> float:
	return float(v) if axis < 0 else (v as Vector3)[axis]


static func _slope(keys: Array, j: int, k: int, axis: int) -> float:
	if j <= 0 or j >= keys.size() - 1:
		return 0.0
	var a := (_part(keys[j][k], axis) - _part(keys[j - 1][k], axis)) / (float(keys[j][0]) - float(keys[j - 1][0]))
	var c := (_part(keys[j + 1][k], axis) - _part(keys[j][k], axis)) / (float(keys[j + 1][0]) - float(keys[j][0]))
	return 0.0 if a * c <= 0.0 else 2.0 * a * c / (a + c)


static func _cubic(keys: Array, i: int, when: float, k: int, axis: int) -> float:
	var h := float(keys[i + 1][0]) - float(keys[i][0])
	var s := clampf((when - float(keys[i][0])) / h, 0.0, 1.0)
	var s2 := s * s
	var s3 := s2 * s
	return (2 * s3 - 3 * s2 + 1) * _part(keys[i][k], axis) + (s3 - 2 * s2 + s) * h * _slope(keys, i, k, axis) \
		+ (3 * s2 - 2 * s3) * _part(keys[i + 1][k], axis) + (s3 - s2) * h * _slope(keys, i + 1, k, axis)


func _step(dt: float) -> void:
	for m in people:
		m.act(t, dt)
	var k: float = ease_keys(_mood_keys, t)
	for g in _mood:
		if is_instance_valid(g[0]):
			g[0].set(g[1], lerp(g[2], g[3], k))


func _aim(dt: float) -> void:
	if path.is_empty():
		return
	var pos: Vector3 = ease_keys(path, t)
	var gone := Vector2(pos.x - _last.x, pos.z - _last.z).length() if _last != Vector3.INF else 0.0
	_last = pos
	var pace := clampf(gone / maxf(dt, 0.001), 0.0, 1.6) / 1.4 if dt > 0.0 else 0.0
	_bob += minf(gone, 0.2) * 2.1
	pos.y += (absf(sin(_bob)) * -0.045 + 0.02) * minf(pace, 1.0) * stride
	pos.y += sin(t * 1.9) * 0.009
	var into := smoothstep(0.0, enter, t) if enter > 0.0 else 1.0
	var out := smoothstep(length - leave, length - 0.02, t) if leave > 0.0 else 0.0
	pos = _from.origin.lerp(pos, into).lerp(_home_eye(), out)
	var i := 0
	while i < look.size() - 1 and t >= float(look[i + 1][0]):
		i += 1
	var want: Vector3 = look[i][1].call() if look[i][1] is Callable else look[i][1]
	if out > 0.0:
		want = _home_look()
	if mount != null:
		if _moored == Transform3D.IDENTITY:
			_moored = mount.global_transform
		if worldly:
			want = _moored * mount.global_transform.affine_inverse() * want
	if _gaze == Vector3.INF:
		_gaze = want
	# the head follows what it sees with a little lag
	var w := TAU * (quick if out == 0.0 else 2.4)
	for n in 4:
		var h := dt / 4.0
		_gaze_v += (w * w * (want - _gaze) - 1.8 * w * _gaze_v) * h
		_gaze += _gaze_v * h
	var sight := _gaze.lerp(_home_look(), out)
	cam.look_at_from_position(pos, sight)
	cam.rotate_object_local(Vector3.RIGHT, float(ease_keys(pitch, t)))
	cam.rotate_object_local(Vector3.BACK, float(ease_keys(roll, t)) + 0.012 * sin(_bob) * minf(pace, 1.0) * stride)
	shake = maxf(shake - dt * (0.9 + shake), 0.0)
	var s := minf(shake, 2.0)
	s = s * s * 0.045
	cam.rotation += Vector3(sin(t * 41.0) + 0.6 * sin(t * 67.0), sin(t * 53.0) + 0.5 * sin(t * 71.0), 0.8 * sin(t * 37.0)) * s
	cam.rotation += Vector3(sin(t * 0.83), sin(t * 0.61 + 1.0), 0.0) * 0.0035
	if mount != null:
		cam.transform = mount.global_transform * _moored.affine_inverse() * cam.transform
	var lens: Array = []
	for l in look:
		lens.append([l[0], l[2] if l.size() > 2 else 66.0])
	cam.fov = lerpf(lerpf(_from_fov, ease_keys(lens, t), into), _from_fov, out)
	_hold(pace)


func _home_eye() -> Vector3:
	return lands + Vector3.UP * (_from.origin.y - player.global_position.y) if lands != Vector3.INF else _from.origin


func _home_look() -> Vector3:
	return facing if facing != Vector3.INF else _from.origin - _from.basis.z * 8.0


## The gun: up, carried low, or out of sight.
func _hold(pace: float) -> void:
	var c: float = ease_keys(carry, t)
	var low := minf(c, 1.0)
	var away := maxf(c - 1.0, 0.0)
	var sway := Vector3(sin(_bob) * 0.006, -absf(cos(_bob)) * 0.006, 0) * minf(pace, 1.0)
	var held := Transform3D(Basis.from_euler(_gun.LOW_TURN * low), _gun_rest.origin + sway + _gun.LOW * low)
	_gun.carry(player, held, maxf(t - _held, 0.0), Transform3D(Basis.IDENTITY, Vector3(0.12, -0.72, 0.05) * away))
	_held = t
	_gun.visible = away < 0.98


## A hand: where it is before the eyes, where the fingers point, where its back faces.
static func hand(at: Vector3, along: Vector3, back: Vector3) -> Transform3D:
	var y := along.normalized()
	var z := (back - y * back.dot(y)).normalized()
	return Transform3D(Basis(y.cross(z), y, z), at)


## The player's empty hands ({"l": Transform3D, "r": ...}), or none.
func hands(show: Dictionary) -> void:
	if _arms == null:
		return
	_arms.visible = not show.is_empty()
	for side: String in show:
		var h: Transform3D = show[side]
		_arms._place(side, h, Vk9.solve_elbow(side, h.origin))
		_arms._fingers(side, _arms.poses.open.joints, _arms.poses.open.joints, 0.0)


func _restore() -> void:
	_gun.reparent(player.camera, false)
	_gun.transform = _gun_rest
	_gun.visible = true
	for g in _mood:
		if is_instance_valid(g[0]):
			g[0].set(g[1], g[2])
	if lands != Vector3.INF:
		player.global_position = lands + Vector3.UP * 0.05
		player.velocity = Vector3.ZERO
		player.reset_physics_interpolation()
	if facing != Vector3.INF:
		var to := facing - (player.global_position + Vector3.UP * 1.6)
		player.rotation.y = atan2(-to.x, -to.z)
		player.head.rotation.x = atan2(to.y, Vector2(to.x, to.z).length())
