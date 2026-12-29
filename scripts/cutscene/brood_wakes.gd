extends "res://scripts/cutscene/scene.gd"
## The Brood Mother wakes, seen through the player's own eyes in one take: they
## creep up on her behind Okafor, she opens her eyes, drags Command's crate in
## beside her, rears up and roars, charges and puts them on their back. He
## draws her off, and she knocks him across the clearing.
##
## Her performance is one clip (docs/art/thorn/brood_scene.py). Its beats time
## everything here. Marks are in metres from where she sleeps, x toward the
## player and y to her left.

const LINES := [
	"OKAFOR: She's asleep. Don't breathe.",
	"OKAFOR: That crate... that's one of ours.",
	"OKAFOR: Back up. Slowly.",
	"OKAFOR: Hey! Over here! Look at me!",
	"OKAFOR: I'm fine! Shoot it!",
]
const Dust := preload("res://scripts/cutscene/dust.gd")
const Vk9 := preload("res://scripts/firstperson/vk9.gd")
const Marine := preload("res://scripts/cutscene/marine.gd")
const CLIP := "res://assets/cutscene/brood_wakes.res"

var boss: Node3D
var crate: Node3D
## The feet of the pillars round the clearing.
var pillars: Array[Vector3] = []

var _anim: AnimationPlayer
var _rig: Skeleton3D
var _model: Node3D
var _beat: Dictionary
var _mark := 13.0
var _floor := 15.4
var _dust: Node3D
var _gun: Node3D
var _gun_rest := Transform3D.IDENTITY
var _held := 0.0
var _skull := -1
## Where the player stood and looked when it began.
var _from := Transform3D.IDENTITY
var _from_fov := 75.0
var _path: Array = []
var _gaze := Vector3.ZERO
var _gaze_v := Vector3.ZERO
var _bob := 0.0
var _last := Vector3.ZERO
var _crate_path: Array = []
var _knock := 0.0
## [sac or light, its bone, where it sits in that bone at rest, its transform]
var _riders: Array = []
var _env: Environment
var _sun: DirectionalLight3D
var _day := {}
var _okafor: Node3D
## The player's own arms, without the gun, while they are down.
var _arms: Node3D
## Where he stands: [time, x, y, what he faces, x and y].
var _his: Array = []
## Holds a little light on him.
var _fill := SpotLight3D.new()
var _rim := SpotLight3D.new()
## What light there is on her face, from over the player's left shoulder.
var _key := SpotLight3D.new()
## What little day gets down to the trees behind her: they stand in the cliff's shade.
var _glade: Array[OmniLight3D] = []
## Lightning: [beat, seconds after it, strength]. The thunder is in the sound.
const STRIKES := [["roar", 0.1, 1.0], ["rear", 0.22, 1.3]]


func _build() -> void:
	bars = false
	var clip: Animation = load(CLIP)
	_beat = clip.get_meta("beats")
	_mark = clip.get_meta("mark")
	_floor = clip.get_meta("floor")
	length = clip.length
	_from = player.camera.global_transform
	_from_fov = player.camera.fov
	# she sleeps facing whoever is coming
	var home: Vector3 = boss.home
	var to := player.global_position - home
	boss.global_position = Vector3(home.x, ground(home.x, home.z), home.z)
	boss.rotation = Vector3(0, atan2(-to.x, -to.z), 0)
	if boss._art:
		_model = boss._art.model
		_rig = boss._art.rig
		_skull = _rig.find_bone("Skull")
		boss._visual.process_mode = Node.PROCESS_MODE_ALWAYS
		_anim = boss._art.player
		_anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		var lib := AnimationLibrary.new()
		lib.add_animation("wakes", clip)
		if _anim.has_animation_library("scene"):
			_anim.remove_animation_library("scene")
		_anim.add_animation_library("scene", lib)
		_anim.play("scene/wakes", 0.0)
		_anim.speed_scale = 1.0
		for s in boss.sacs:
			_ride(s, s.socket)
		_ride(boss._light, "Thorax")
	_crate_path = clip.get_meta("crate")
	_dust = Dust.new()
	stage.add_child(_dust)
	_mood()
	_eyes_path()
	# the gun comes along, held low
	_gun = player.viewmodel
	_gun_rest = Transform3D(Basis.IDENTITY, _gun.HIP_POS)
	_gun.reparent(cam, false)
	if Vk9.available():
		_arms = Vk9.build()
		cam.add_child(_arms)
		_arms.gun.visible = false
		_arms.visible = false
	_gaze = _from.origin - _from.basis.z * 12.0
	_sergeant()
	fade_to(0.0, 0.0, 0.01)
	fade_to(0.0, length - 0.1, length)
	_effects()


## Parts the fight keeps on her actor go with the skeleton while it acts.
func _ride(part: Node3D, bone: String) -> void:
	var i := _rig.find_bone(bone)
	var rest := _rig.global_transform * _rig.get_bone_global_rest(i)
	_riders.append([part, i, rest.affine_inverse() * part.global_transform, part.transform])


## Okafor: ahead on the left on the way in, down on one knee when she stirs,
## away from her as she gets up, and at her when she has the player.
func _sergeant() -> void:
	var b := _beat
	_okafor = Marine.build(stage)
	const KNEEL := 5.7
	const BACK := 14.1
	const AWAY := 2.75
	var stop := Vector2(7.4, -2.5)
	var way := Vector2(1.0, 0.0)   # from her, back along his path
	var from := stop + way * 1.4 * (KNEEL + 1.0)
	var post := Vector2(12.35, -5.75)
	_his = [
		[-1.0, from.x, from.y, 3.0, -1.2], [KNEEL, stop.x, stop.y, 3.0, -1.2], [BACK, stop.x, stop.y, 4.0, 0.0],
		[BACK + AWAY, 11.4, -5.4, 5.0, 0.0], [b.slam, 12.0, -5.7, 11.0, 0.0], [b.loom, post.x, post.y, 13.0, -0.4],
		# the claw turns him as it takes him
		[b.hit - 0.1, post.x, post.y, 13.0, -0.4], [b.hit + 0.2, post.x, post.y, 10.5, -0.5], [length, post.x, post.y, 10.5, -0.5],
	]
	_okafor.cue(-1.0, "Creep", fposmod(0.509 - KNEEL - 1.0, 0.96))
	_okafor.cue(KNEEL, "Hold", 0.0, 0.1)
	_okafor.cue(b.rise - 0.95, "Look", 0.0, 0.1)
	_okafor.cue(BACK, "Backpedal", 0.0, 0.35)
	_okafor.cue(BACK + AWAY, "Idle", 0.0, 0.3)
	_okafor.cue(b.shot - 0.3, "Fire", 0.84, 0.25)
	_okafor.cue(b.hit - 0.1, "Thrown", 0.0, 0.06)
	for i in int((b.hit - 0.1 - b.shot) / Marine.ROUND):
		at(b.shot + Marine.ROUND * i, func():
			var mark := _bone(_skull) + Vector3(sin(i * 2.1) * 0.35, 0.1 + cos(i * 3.7) * 0.25, cos(i * 1.3) * 0.3)
			_okafor.fire(t, mark, float(i)))
	_fill.light_color = Color(0.8, 0.9, 1.0)
	_fill.spot_range = 16.0
	_fill.spot_angle = 24.0
	_fill.light_volumetric_fog_energy = 0.0
	stage.add_child(_fill)


func _stand(dt: float) -> void:
	var i := 0
	while i < _his.size() - 2 and t >= float(_his[i + 1][0]):
		i += 1
	var a: Array = _his[i]
	var c: Array = _his[i + 1]
	var u := clampf((t - float(a[0])) / (float(c[0]) - float(a[0])), 0.0, 1.0)
	var p := spot(lerpf(a[1], c[1], u), lerpf(a[2], c[2], u), 0.0)
	var facing := spot(lerpf(a[3], c[3], u), lerpf(a[4], c[4], u), 0.0) - p
	_okafor.global_position = p
	_okafor.rotation.y = atan2(-facing.x, -facing.z)
	_okafor.act(t, dt)
	var chest: Vector3 = _okafor.bone("Chest")
	_fill.look_at_from_position(chest + (spot(4.0, 3.0, 3.6) - spot(0.0, 0.0, 0.0)), chest)
	_fill.light_energy = 6.0 * smoothstep(0.0, 2.0, t)


## A cloud over the sun, and ground mist round the nest. It lifts as they get up.
func _mood() -> void:
	_env = main.atmosphere.env
	_sun = main.atmosphere.sun
	_day = {"sun": _sun.light_energy, "amb": _env.ambient_light_energy, "sat": _env.adjustment_saturation,
		"con": _env.adjustment_contrast, "adj": _env.adjustment_enabled, "bri": _env.adjustment_brightness,
		"fog": _env.volumetric_fog_density, "sky": _env.background_energy_multiplier,
		"haze": _env.fog_light_color, "mist": _env.volumetric_fog_albedo}
	# a cold edge on her from behind, out of the gap in the trees
	_rim.light_color = Color(0.62, 0.8, 1.0)
	_rim.spot_range = 46.0
	_rim.spot_angle = 38.0
	_rim.shadow_enabled = true
	_rim.light_volumetric_fog_energy = 0.35
	stage.add_child(_rim)
	_key.light_color = Color(0.86, 0.95, 0.88)
	_key.spot_range = 24.0
	_key.spot_angle = 34.0
	_key.spot_angle_attenuation = 0.6
	_key.light_volumetric_fog_energy = 0.0
	_key.light_specular = 0.35
	stage.add_child(_key)
	for y: float in [-30.0, -11.0, 9.0, 29.0]:
		var l := OmniLight3D.new()
		l.light_color = Color(0.66, 0.86, 0.72)
		l.omni_range = 27.0
		l.omni_attenuation = 0.8
		l.light_specular = 0.0
		l.light_volumetric_fog_energy = 0.0
		l.light_energy = 0.0
		stage.add_child(l)
		l.position = spot(-25.0 + absf(y) * 0.25, y, 8.5)
		_glade.append(l)
	_rim.look_at_from_position(spot(-14.0, 11.0, 13.0), spot(5.0, 0.0, 1.5))
	_env.adjustment_enabled = true
	_dust.mist(spot(3.5, 0.0, 0.25), 15.0, 90)


func _weather() -> void:
	var k := smoothstep(-1.5, 4.0, t) * (1.0 - smoothstep(_beat.back - 0.5, length, t))
	_sun.light_energy = lerpf(_day.sun, _day.sun * 0.6, k)
	_env.ambient_light_energy = lerpf(_day.amb, _day.amb * 0.95, k)
	_env.background_energy_multiplier = lerpf(_day.sky, _day.sky * 0.42, k)
	_env.adjustment_saturation = lerpf(_day.sat, _day.sat * 0.8, k)
	_env.adjustment_contrast = lerpf(_day.con, _day.con * 1.1, k)
	_env.volumetric_fog_density = lerpf(_day.fog, _day.fog * 1.7 + 0.003, k)
	_env.fog_light_color = _day.haze.lerp(_day.haze * Color(0.4, 0.5, 0.55), k)
	_env.volumetric_fog_albedo = _day.mist.lerp(_day.mist * Color(0.5, 0.6, 0.64), k)
	_sky(k)
	# it goes along with her head
	var face := _bone(_rig.find_bone("Skull")) if _rig != null else spot(3.0, 0.0, 1.5)
	_key.look_at_from_position(face + (spot(7.0, -4.5, 5.0) - spot(0.0, 0.0, 0.0)), face)
	_key.light_energy = 5.0 * k
	_rim.light_energy = 16.0 * k + 60.0 * _flash()
	for l in _glade:
		l.light_energy = 6.5 * k + 9.0 * _flash()
	_env.background_energy_multiplier += _flash() * 1.6


## Lightning: a stutter, then it dies away.
func _flash() -> float:
	var e := 0.0
	for s in STRIKES:
		var d: float = t - _beat[s[0]] - float(s[1])
		if d >= 0.0:
			e += float(s[2]) * (exp(-d * 16.0) + (0.7 * exp(-(d - 0.13) * 7.0) if d > 0.13 else 0.0))
	return e


## Cloud shuts over the clearing.
func _sky(k: float) -> void:
	var now: Dictionary = main.atmosphere._cur
	var sky: ShaderMaterial = main.atmosphere.sky_mat
	for part in [["top_color", "top", 0.4], ["horizon_color", "horizon", 0.34], ["cloud_color", "cloud", 0.3]]:
		var c: Color = now[part[1]]
		var grey := c.lerp(Color(0.8, 0.95, 0.9) * c.get_luminance(), 0.5) * float(part[2])
		grey.a = 1.0
		sky.set_shader_parameter(part[0], c.lerp(grey, k))
	sky.set_shader_parameter("cloud_cover", lerpf(now.cloud_cover, 0.9, k))
	sky.set_shader_parameter("disk_energy", lerpf(now.disk, 0.0, k))


## The player's head: [time, x, y, height].
func _eyes_path() -> void:
	var b := _beat
	var d: float = boss.home.distance_to(Vector3(_from.origin.x, boss.home.y, _from.origin.z))
	_path = [
		[0.0, d, 0.0, 1.62], [0.7, d - 0.3, 0.0, 1.6], [5.0, _mark + 0.35, 0.25, 1.42], [5.9, _mark, 0.25, 1.12],
		[b.lift, _mark, 0.22, 1.08], [b.drag, _mark + 0.1, 0.22, 1.1], [b.rise + 0.4, _mark + 0.35, 0.25, 1.15], [b.inhale, _mark + 0.9, 0.3, 1.4],
		[b.roar + 0.25, _mark + 0.5, 0.35, 1.2], [b.hush, _mark + 2.0, 0.35, 1.45], [b.charge + 0.3, _mark + 4.2, 0.3, 1.6],
		[b.slam - 0.05, _floor - 0.75, 0.3, 1.5], [b.slam + 0.12, _floor - 0.35, 0.3, 1.42], [b.slam + 0.5, _floor + 0.35, 0.25, 0.42],
		[b.slam + 0.62, _floor + 0.5, 0.25, 0.5], [b.slam + 0.85, _floor + 0.62, 0.25, 0.36], [b.loom, _floor + 0.65, 0.22, 0.42],
		[b.breath, _floor + 0.85, 0.2, 0.46], [b.shot, _floor + 0.9, 0.2, 0.46], [b.swipe, _floor + 1.15, -0.5, 0.6],
		[b.hit + 0.35, _floor + 1.25, -1.1, 0.75], [b.back, _floor + 1.25, -1.0, 0.85], [b.back + 0.55, _floor + 1.15, -0.5, 1.05], [b.back + 1.2, _floor + 1.0, 0.1, 1.5],
		[length, _floor + 1.0, 0.25, 1.62],
	]


## Rig space (Blender's x, y) to the world, `h` above the ground there.
func spot(x: float, y: float, h: float) -> Vector3:
	var p := boss.global_transform * Vector3(-y, 0.0, -x)
	return Vector3(p.x, ground(p.x, p.z) + h, p.z)


func _bone(i: int, off := Vector3.ZERO) -> Vector3:
	return _rig.global_transform * (_rig.get_bone_global_pose(i) * off)


func _effects() -> void:
	var b := _beat
	say(0.7, LINES[0])
	say(3.4, LINES[1])
	say(b.rise + 0.15, LINES[2])
	say(b.shot - 1.5, LINES[3])
	say(b.hit + 0.6, LINES[4])
	# tools/audio/brood_wakes.py writes both to the beats of her performance
	score("brood_wakes_music", &"Music", 1.0)
	score("brood_wakes_sound", &"Effects", 4.0)
	at(b.drag, func(): _dust.puff(spot(3.9, -2.85, 0.1), 1.6, 10))
	at(b.drag + 0.5, func(): _dust.puff(spot(2.6, -3.05, 0.1), 1.8, 12))
	at(b.rise + 0.5, func():
		_dust.puff(spot(2.8, 0.0, 0.1), 3.5, 18))
	at(b.roar + 0.05, func():
		_dust.wave(spot(1.5, 0.0, 0.15), 15.0, 46))
	for s in [[0.52, 5.3, -1.5], [0.44, 4.8, 1.5], [0.62, 1.7, -2.0], [1.12, 9.1, -1.5], [1.04, 8.6, 1.5], [1.2, 5.2, -2.1], [1.44, 6.4, 2.4]]:
		at(b.charge + float(s[0]), func():
			_dust.puff(spot(s[1], s[2], 0.1), 2.0, 9)
			shake = maxf(shake, 0.45))
	at(b.slam, func():
		_dust.wave(spot(12.4, 0.2, 0.1), 9.0, 40)
		_dust.puff(spot(12.6, -1.1, 0.2), 3.2, 26)
		_dust.clods(spot(12.7, -0.9, 0.2), 60)
		shake = 1.9
		_knock = 1.0)
	at(b.slam + 0.5, func():
		shake = maxf(shake, 0.9))
	at(b.hit, func():
		shake = maxf(shake, 0.5)
		_dust.puff(spot(12.2, -5.3, 0.1), 1.2, 7))
	at(b.hit + 0.74, func():
		_dust.puff(_okafor.bone("Hips"), 1.1, 7)
		_dust.clods(_okafor.bone("Hips"), 24))


func _ease(keys: Array, k: int) -> float:
	# monotone cubic, as in brood_scene.py: no stop at each key
	var n := keys.size()
	var i := 0
	while i < n - 2 and t >= float(keys[i + 1][0]):
		i += 1
	var h := float(keys[i + 1][0]) - float(keys[i][0])
	var s := clampf((t - float(keys[i][0])) / h, 0.0, 1.0)
	var slope := func(j: int) -> float:
		if j <= 0 or j >= n - 1:
			return 0.0
		var a := (float(keys[j][k]) - float(keys[j - 1][k])) / (float(keys[j][0]) - float(keys[j - 1][0]))
		var c := (float(keys[j + 1][k]) - float(keys[j][k])) / (float(keys[j + 1][0]) - float(keys[j][0]))
		return 0.0 if a * c <= 0.0 else 2.0 * a * c / (a + c)
	return (2 * s * s * s - 3 * s * s + 1) * float(keys[i][k]) + (s * s * s - 2 * s * s + s) * h * float(slope.call(i)) \
		+ (3 * s * s - 2 * s * s * s) * float(keys[i + 1][k]) + (s * s * s - s * s) * h * float(slope.call(i + 1))


func _step(dt: float) -> void:
	if _anim != null:
		_anim.seek(minf(t, length), true)
		_glow()
		for r in _riders:
			if is_instance_valid(r[0]):
				r[0].global_transform = _rig.global_transform * _rig.get_bone_global_pose(r[1]) * r[2]
	_move_crate()
	_stand(dt)
	_weather()


func _glow() -> void:
	var b := _beat
	var e := 0.15 + 2.6 * smoothstep(b.eye, b.eye + 0.5, t) + 5.0 * smoothstep(b.roar - 0.3, b.roar + 0.1, t) * (1.0 - smoothstep(b.hush, b.charge, t))
	e += 3.0 * smoothstep(b.charge, b.rear, t) * (1.0 - smoothstep(b.slam, b.loom, t))
	boss._art.eyes.emission_energy_multiplier = e


func _move_crate() -> void:
	if crate == null:
		return
	var a: Array = _crate_path[1]
	var c: Array = _crate_path[2]
	var u := clampf((t - float(a[0])) / (float(c[0]) - float(a[0])), 0.0, 1.0)
	# it sticks, gives and slides, as her hand does
	var e := 0.05 * smoothstep(0.0, 0.22, u) + 0.45 * smoothstep(0.2, 0.52, u) + 0.5 * smoothstep(0.55, 1.0, u)
	var p := spot(lerpf(a[1], c[1], e), lerpf(a[2], c[2], e), -0.05)
	crate.global_position = p
	crate.rotation.y = boss.rotation.y + PI * 0.5 + deg_to_rad(lerpf(a[3], c[3], e))


## The player's eyes.
func _aim(dt: float) -> void:
	var b := _beat
	var pos := spot(_ease(_path, 1), _ease(_path, 2), _ease(_path, 3))
	# footsteps while they still walk
	var gone := Vector2(pos.x - _last.x, pos.z - _last.z).length() if _last != Vector3.ZERO else 0.0
	_last = pos
	var walking := 1.0 - smoothstep(4.6, 5.8, t)
	_bob += gone * 2.1
	pos += Vector3(0, absf(sin(_bob)) * -0.045 + 0.02, 0) * walking
	# breath, held when she opens her eye
	var held := smoothstep(b.eye, b.eye + 0.3, t) * (1.0 - smoothstep(b.lift, b.drag, t))
	pos.y += sin(t * 1.9) * 0.011 * (1.0 - held)
	pos.y += sin(t * 4.6) * 0.018 * smoothstep(b.loom, b.breath, t) * (1.0 - smoothstep(b.end - 1.0, b.end, t))
	var want := _look()
	# the head follows what it sees with a little lag, and faster in a fright
	var hz := 1.5 if t < b.roar else 2.6
	var w := TAU * hz
	for i in 4:
		var h := dt / 4.0
		_gaze_v += (w * w * (want - _gaze) - 1.7 * w * _gaze_v) * h
		_gaze += _gaze_v * h
	var intro := smoothstep(0.0, 0.9, t)
	pos = _from.origin.lerp(pos, intro)
	var up := Vector3.UP
	cam.look_at_from_position(pos, _gaze, up)
	# the fall: over backwards, a hard stop, and back up to look at her
	_knock = maxf(_knock - dt * 0.9, 0.0) if t > b.slam + 0.6 else _knock
	var over := smoothstep(b.slam, b.slam + 0.34, t) * (1.0 - smoothstep(b.slam + 0.62, b.loom + 0.15, t))
	cam.rotate_object_local(Vector3.RIGHT, 0.85 * over)
	var roll := 0.32 * over + 0.09 * smoothstep(b.slam, b.loom, t) * (1.0 - smoothstep(b.back, b.end - 0.6, t))
	roll += 0.012 * sin(_bob) * walking
	cam.rotate_object_local(Vector3.BACK, roll)
	shake = maxf(shake - dt * (1.1 + shake), 0.0)
	var roar := smoothstep(b.roar, b.roar + 0.15, t) * (1.0 - smoothstep(b.hush - 0.5, b.hush, t))
	var s := shake * shake * 0.05 + roar * 0.011
	cam.rotation += Vector3(sin(t * 41.0) + 0.6 * sin(t * 67.0), sin(t * 53.0) + 0.5 * sin(t * 71.0), 0.8 * sin(t * 37.0)) * s
	var lens := lerpf(_from_fov, 60.0, smoothstep(0.4, 4.0, t))
	# everything else falls away while she roars
	lens -= 21.0 * smoothstep(b.inhale, b.roar + 0.2, t) * (1.0 - smoothstep(b.hush, b.charge + 0.3, t))
	lens = lerpf(lens, 46.0, smoothstep(5.0, b.eyes, t))
	lens = lerpf(lens, 66.0, smoothstep(b.rise, b.inhale, t))
	lens = lerpf(lens, 74.0, smoothstep(b.charge, b.slam, t))
	lens = lerpf(lens, 64.0, smoothstep(b.loom - 0.2, b.breath, t))
	cam.fov = lerpf(lens, _from_fov, smoothstep(b.back, b.end - 0.2, t))
	_carry()
	_shield()


func _look() -> Vector3:
	var b := _beat
	var head := boss.global_position + Vector3.UP * 1.5
	if _rig != null:
		head = _bone(_skull, Vector3(0.0, 0.55, 0.0))
	if t < b.hook:
		return head.lerp(spot(3.95, -2.85, 0.6), 0.4 * smoothstep(3.6, 5.2, t) * (1.0 - smoothstep(b.eye - 0.4, b.eye + 0.2, t)))
	if t < b.rise:
		return head.lerp(spot(2.9, -3.0, 0.5), smoothstep(b.hook, b.drag, t) * (1.0 - smoothstep(b.dragged - 0.2, b.rise, t)) * 0.8)
	# his voice, his fire, and where he comes down
	if t > b.breath:
		var him: Vector3 = _okafor.bone("Chest")
		var k := 0.55 * smoothstep(b.shot - 0.75, b.shot - 0.2, t) + 0.35 * smoothstep(b.swipe - 0.3, b.hit, t)
		return head.lerp(him, k * (1.0 - smoothstep(b.back + 0.05, b.back + 0.6, t)))
	return head


## The gun: carried low, gone when they fall, back in hand as they get up.
func _carry() -> void:
	var b := _beat
	var low := smoothstep(0.2, 1.4, t) * (1.0 - smoothstep(b.rise + 0.4, b.inhale, t))
	var lost := smoothstep(b.slam, b.slam + 0.22, t) * (1.0 - smoothstep(b.back + 0.3, b.end - 0.35, t))
	var sway := Vector3(sin(_bob) * 0.006, -absf(cos(_bob)) * 0.006, 0) * (1.0 - smoothstep(4.6, 5.8, t))
	_gun.carry(player, Transform3D(Basis.from_euler(_gun.LOW_TURN * low), _gun_rest.origin + sway + _gun.LOW * low),
		maxf(t - _held, 0.0), Transform3D(Basis.from_euler(Vector3(0.3, -0.3, -0.5) * lost), Vector3(0.3, -0.8, 0.1) * lost))
	_held = t


## A hand: where it is before the eyes, where the fingers point, where its back faces.
static func _hand(at: Vector3, along: Vector3, back: Vector3) -> Transform3D:
	var y := along.normalized()
	var z := (back - y * back.dot(y)).normalized()
	return Transform3D(Basis(y.cross(z), y, z), at)


## Thrown up as they fall, held between them and her, then down to push away.
func _shield() -> void:
	if _arms == null:
		return
	var b := _beat
	_arms.visible = t > b.slam + 0.02 and t < b.back + 0.2
	if not _arms.visible:
		return
	var down := {"l": _hand(Vector3(-0.5, -0.75, -0.3), Vector3(0.2, 0.3, -1), Vector3(-0.4, 0.9, 0)),
		"r": _hand(Vector3(0.5, -0.75, -0.3), Vector3(-0.2, 0.3, -1), Vector3(0.4, 0.9, 0))}
	var flung := {"l": _hand(Vector3(-0.38, 0.02, -0.5), Vector3(-0.25, 0.8, -0.6), Vector3(-0.3, 0.5, 0.9)),
		"r": _hand(Vector3(0.42, -0.04, -0.52), Vector3(0.35, 0.7, -0.7), Vector3(0.3, 0.5, 0.9))}
	var guard := {"l": _hand(Vector3(-0.2, -0.13, -0.44), Vector3(0.5, 0.85, -0.15), Vector3(-0.25, 0.1, 1.0)),
		"r": _hand(Vector3(0.27, -0.24, -0.46), Vector3(-0.15, 0.9, -0.45), Vector3(0.25, 0.3, 1.0))}
	var fling := smoothstep(b.slam, b.slam + 0.16, t) * (1.0 - smoothstep(b.slam + 0.5, b.slam + 0.8, t))
	var fend := smoothstep(b.loom + 0.15, b.loom + 0.7, t) * (1.0 - smoothstep(b.shot - 0.55, b.shot + 0.05, t))
	# closer as she comes closer, and not steady
	var near := smoothstep(b.loom + 0.6, b.breath + 0.3, t)
	var shiver := Vector3(sin(t * 23.0), sin(t * 31.0 + 1.0), 0.0) * 0.0025 * fend
	for side: String in ["l", "r"]:
		var h: Transform3D = (down[side] as Transform3D).interpolate_with(flung[side], fling).interpolate_with(guard[side], fend)
		h.origin += shiver + Vector3(0.0, -0.03, 0.07) * near * fend
		_arms._place(side, h, Vk9.solve_elbow(side, h.origin))
		_arms._fingers(side, _arms.poses.open.joints, _arms.poses.open.joints, 0.0)


func _restore() -> void:
	_gun.reparent(player.camera, false)
	_gun.transform = _gun_rest
	for r in _riders:
		if is_instance_valid(r[0]):
			r[0].transform = r[3]
	_sun.light_energy = _day.sun
	_env.ambient_light_energy = _day.amb
	_env.background_energy_multiplier = _day.sky
	_env.adjustment_saturation = _day.sat
	_env.adjustment_contrast = _day.con
	_env.adjustment_enabled = _day.adj
	_env.volumetric_fog_density = _day.fog
	_env.fog_light_color = _day.haze
	_env.volumetric_fog_albedo = _day.mist
	_sky(0.0)
	if _anim != null:
		_anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_PHYSICS
		boss._visual.process_mode = Node.PROCESS_MODE_INHERIT
		boss._art.eyes.emission_energy_multiplier = 2.5
		_anim.play("Idle", 0.0)
		_anim.seek(0.0, true)
	if crate != null:
		t = float(_crate_path[2][0]) + 0.1
		_move_crate()
	_leave_him()
	# both go on from where the scene left them
	var me := spot(_floor + 1.0, 0.25, 0.0)
	var her := spot(5.6, 0.0, 0.0)
	boss.global_position = her
	player.global_position = me + Vector3.UP * 0.05
	player.velocity = Vector3.ZERO
	var to := her + Vector3.UP * 2.4 - (me + Vector3.UP * 1.6)
	player.rotation.y = atan2(-to.x, -to.z)
	player.head.rotation.x = atan2(to.y, Vector2(to.x, to.z).length())
	player.reset_physics_interpolation()


## He got himself to the edge of the clearing, sat up against a pillar.
func _leave_him() -> void:
	if pillars.is_empty():
		return
	var fell := spot(6.0, -14.0, 0.0)
	var best: Vector3 = pillars[0]
	for p in pillars:
		if p.distance_squared_to(fell) < best.distance_squared_to(fell):
			best = p
	# against the face of its square foot that looks into the clearing
	var into: Vector3 = boss.home - best
	var face := Vector3(signf(into.x), 0, 0) if absf(into.x) > absf(into.z) else Vector3(0, 0, signf(into.z))
	var sat := best + face * (0.65 + 0.70)
	_okafor.reparent(main.world)
	_okafor.global_position = Vector3(sat.x, ground(sat.x, sat.z), sat.z)
	_okafor.rotation = Vector3(0, atan2(-face.x, -face.z), 0)
	_okafor.stay("Hurt")
