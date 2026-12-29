## The VK-9 in the player's hands: gun, magazine, charging handle and two
## gloves (assets/vk9, built by docs/art/vk9). Every pose is a function of the
## reload's progress, the magazine count, the switch timer and the age of the
## last few shots, so it can't drift from the rules in player_combat.gd,
## holds still while paused and lands on the same frame at any tick rate.
##
## Weapons.model uses the same scene without Arms for world models and icons.
extends Node3D

const Sfx = preload("res://scripts/sfx.gd")
const Weapons = preload("res://scripts/weapons.gd")
const ModelKit = preload("res://scripts/model_kit.gd")
const PATH := Weapons.VK9_PATH

## The keys below are seconds of a reload this long, whatever the weapon's
## own "reload" says.
const RELOAD := 1.8
const DIGITS := 15
## Contacts. OUT and LIP sit on the clicks already in the "reload" clip
## (0.44 / 0.49 s and 0.90 s); SEAT, CATCH and HOME have cues of their own.
const GRAB := 0.40
const OUT := 0.44
const LIP := 0.90
const SEAT := 1.05
const CATCH := 1.29
const SLAM := 0.034
const HOME := 1.47
const HOME_EMPTY := 1.56
## Its own sounds and their levels; the reload clip plays at -3 dB.
const CUES := {"vk9_seat": -6.0, "vk9_bolt": -6.0, "vk9_grip": -4.0}
## How far down its own axis the magazine is with its lips at the well's mouth.
const WELL := 0.053

static var _asset: PackedScene
static var _warmed := false

var gun: Node3D
var arms: Skeleton3D
var magazine: MeshInstance3D
var handle: MeshInstance3D
var cartridge: MeshInstance3D
var poses: Dictionary
var travel := 0.0
## Seconds since each of the last few shots, newest first.
var shots := PackedFloat32Array()

var _mag_rest: Transform3D
var _bone := {}
var _dry := 0.0
var _aim := 0.0
var _count := 0
var _t := -1.0
## Cues of the reload under way, in order.
var heard: Array[String] = []
var _breath := 0.0
var _grenade := -1.0


## The models setting asked for the animated arsenal. main.gd fills these from
## it before it builds the player, with or without the optional packs.
static func wanted() -> bool:
	return ModelKit.enabled or Weapons.spitter_mesh != null or not Weapons.thorn_meshes.is_empty()


static func available() -> bool:
	if _asset == null and Weapons.has_vk9():
		_asset = Weapons.vk9_scene
	return _asset != null


static func build() -> Node3D:
	var n: Node3D = _asset.instantiate()
	n.set_script(load("res://scripts/firstperson/vk9.gd"))
	n._setup()
	for cue in CUES:
		Sfx.get_stream(cue)
	return n


## Draws the materials once, too small to see, before the gun first comes up (as
## Thorn.warm_up() does). A precaution that costs one 48 x 24 draw at the start:
## leaving it out has not been measured to cause a hitch.
static func warm_up(parent: Node) -> void:
	if _warmed or not wanted() or not available() or DisplayServer.get_name() == "headless":
		return
	_warmed = true
	var view := SubViewport.new()
	view.size = Vector2i(48, 24)
	view.own_world_3d = true
	view.render_target_update_mode = SubViewport.UPDATE_ONCE
	view.msaa_3d = parent.get_viewport().msaa_3d
	parent.add_child(view)
	var camera := Camera3D.new()
	camera.position = Vector3(0, 0, 0.8)
	view.add_child(camera)
	view.add_child(_asset.instantiate())
	RenderingServer.frame_post_draw.connect(view.queue_free, CONNECT_ONE_SHOT)


func _setup() -> void:
	gun = $Gun
	arms = $Arms
	magazine = $Gun/Magazine
	handle = $Gun/Handle
	cartridge = $Gun/Magazine/Round
	poses = get_meta("poses")
	travel = get_meta("travel")
	_mag_rest = get_meta("mag")
	for side in ["l", "r"]:
		var list := PackedInt32Array()
		for d in ["index", "middle", "ring", "pinky", "thumb"]:
			for j in 3:
				list.append(arms.find_bone("%s%d_%s" % [d, j + 1, side]))
		_bone[side] = list
		_bone["hand_" + side] = arms.find_bone("hand_" + side)
		_bone["fore_" + side] = arms.find_bone("fore_" + side)
	_fingers("r", poses.grip.joints, poses.grip.joints, 0.0)


## One tick of the real weapon state.
func animate(p: CharacterBody3D, w: Dictionary, delta: float) -> void:
	for i in shots.size():
		shots[i] += delta
	_breath += delta
	_aim = move_toward(_aim, 1.0 if p.aiming else 0.0, delta * 9.0)
	var t := -1.0
	if p.reloading > 0.0:
		t = (1.0 - p.reloading / float(w.reload)) * RELOAD
	# A cache can fill the magazine halfway through a dry reload. Ease over.
	var dry := 1.0 if w.ammo == 0 else 0.0
	_dry = dry if t < 0.2 else move_toward(_dry, dry, delta * 8.0)
	if p.switching > 0.0:
		shots.clear()
	var gcd: float = float(p.combat.get("grenade_cd", 0.0)) if p.combat is Dictionary else float(p.combat.grenade_cd)
	_grenade = 0.9 - gcd if gcd > 0.45 and t < 0.0 and p.switching <= 0.0 else -1.0
	_cues(t)
	pose(t, _dry, p.switching / 0.45 if p.switching > 0.0 else 0.0)


## A round went off (Viewmodel.flash()).
func shot() -> void:
	shots.insert(0, 0.0)
	if shots.size() > 7:
		shots.resize(7)
	_count += 1


## The contacts the reload clip has no click for, on the tick they happen.
func _cues(t: float) -> void:
	if _t < 0.0:
		if t >= 0.0:
			heard.clear()
	else:
		_cue("vk9_seat", SEAT, t)
		if _dry > 0.5:
			_cue("vk9_bolt", CATCH, t)
		_cue("vk9_grip", lerpf(HOME, HOME_EMPTY, _dry), t)
	_t = t


func _cue(cue: String, at: float, t: float) -> void:
	if _t >= at or t < at:
		return
	heard.append(cue)
	# play_local() because play_ui() takes a gameplay random number for its pitch
	if DisplayServer.get_name() != "headless":
		Sfx.play_local(self, cue, CUES[cue], 1.0)


# ---------------------------------------------------------------- curves

static func _ramp(t: float, a: float, b: float) -> float:
	return clampf((t - a) / (b - a), 0.0, 1.0)


static func _ease(t: float, a: float, b: float) -> float:
	return smoothstep(a, b, t)


## Speeds up into b: whatever it moves arrives hard.
static func _drive(t: float, a: float, b: float) -> float:
	var x := _ramp(t, a, b)
	return x * x


## Slows into b.
static func _land(t: float, a: float, b: float) -> float:
	var x := 1.0 - _ramp(t, a, b)
	return 1.0 - x * x * x


## What a knock at `at` does to a sprung mass: nothing before it, a kick, then
## a couple of dying swings.
static func _knock(t: float, at: float, freq := 5.5, damp := 13.0) -> float:
	var s := t - at
	if s <= 0.0 or s > 0.6:
		return 0.0
	return exp(-damp * s) * sin(TAU * freq * s) * 1.6


## Analytic two-bone shoulder-to-elbow solver in camera space.
## Keeps the elbow out beside the ribs and moves smoothly through rest, aim,
## reload, draw, sprint, melee and grenade throws with no pops or cut ends.
static func solve_elbow(side: String, hand_cam: Vector3) -> Vector3:
	var left := side == "l"
	var shoulder := Vector3(-0.30, -0.24, 0.14) if left else Vector3(0.30, -0.24, 0.14)
	var pole := Vector3(-0.76, -0.64, 0.22) if left else Vector3(0.74, -0.66, 0.22)
	var l1 := 0.28
	var l2 := 0.70 if left else 0.44
	var dvec := hand_cam - shoulder
	var d := dvec.length()
	if d < 0.001:
		return shoulder + Vector3(-0.08 if left else 0.08, -l1, 0.0)
	# Keep a comfortable bend even when an FPS viewmodel pushes the hand far forward.
	var reach := (l1 + l2) * 0.94
	if d > reach:
		var k := d / reach
		l1 *= k
		l2 *= k
	var d_eff := maxf(d, absf(l1 - l2) + 0.04)
	var a := (l1 * l1 + d_eff * d_eff - l2 * l2) / (2.0 * d_eff)
	var h := sqrt(maxf(l1 * l1 - a * a, 0.0))
	var u := dvec / d
	var p := pole - u * pole.dot(u)
	p = p.normalized() if p.length_squared() > 1e-6 else Vector3.DOWN
	return shoulder + u * a + p * h


## Left-hand grenade throw blend weight (0..1) and camera-space hand pose
## during the 0.45 s follow-through after releasing a grenade.
static func throw_weight(g: float) -> float:
	if g < 0.0 or g > 0.44:
		return 0.0
	return smoothstep(0.0, 0.07, g) * (1.0 - smoothstep(0.18, 0.44, g))


static func throw_hand(g: float) -> Transform3D:
	var sweep := smoothstep(0.0, 0.16, g)
	var pos := Vector3(-0.30, -0.14, -0.34).lerp(Vector3(-0.08, -0.20, -0.50), sweep)
	var y := Vector3(0.32, 0.12, -0.94).lerp(Vector3(0.24, -0.22, -0.95), sweep).normalized()
	var z := Vector3(-0.55, 0.80, -0.22).lerp(Vector3(-0.38, 0.90, -0.20), sweep).normalized()
	z = (z - y * z.dot(y)).normalized()
	return Transform3D(Basis(y.cross(z), y, z), pos)


# ---------------------------------------------------------------- the pose

## `t`: seconds into the reload, or -1. `dry`: 1 when it began on an empty
## chamber. `draw`: 1 at the start of a weapon switch, 0 once it's over.
func pose(t: float, dry: float, draw := 0.0) -> void:
	var here: Node3D = get_parent()
	var to_camera: Transform3D = here.transform if here is Node3D else Transform3D.IDENTITY
	var from_camera := to_camera.affine_inverse()
	gun.transform = _gun(t, dry, draw)
	handle.position.z = travel * _slide(t, dry)
	var mag := _magazine(t, from_camera)
	magazine.transform = gun.transform.affine_inverse() * mag
	cartridge.visible = dry < 0.5 or t >= 0.70
	# Support hand. Each hold is entered and left along the back of the hand
	# (its local +Z), so the fingers never sweep through what they grip.
	var fore: Transform3D = gun.transform * poses.fore.hold
	var hand := fore
	var reach := 0.0
	if t >= 0.0:
		var on_mag: Transform3D = mag * poses.mag.hold
		var home := lerpf(HOME, HOME_EMPTY, dry)
		if t <= SEAT + 0.03:
			reach = _ease(t, 0.04, GRAB - 0.09)
			hand = _back(fore, 0.050 * _ease(t, 0.0, 0.12)).interpolate_with(
				_back(on_mag, 0.105 * (1.0 - _ease(t, GRAB - 0.17, GRAB - 0.03))), reach)
		else:
			reach = 1.0 - _ease(t, SEAT + 0.07, home)
			var off_mag := _back(on_mag, lerpf(0.085, 0.120, dry) * _ease(t, SEAT + 0.03, SEAT + 0.13))
			hand = off_mag.interpolate_with(_back(fore, 0.050 * (1.0 - _ease(t, HOME - 0.13, HOME))), _ease(t, SEAT + 0.07, HOME - 0.02))
			if dry > 0.0:
				hand = hand.interpolate_with(_catch(t, off_mag, fore), dry)
	if draw > 0.0:
		var off := _ease(draw, 0.15, 0.95)
		hand = hand.translated(Vector3(-0.09, -0.12, 0.07) * off)
	_grip(t, dry, draw)
	if _grenade >= 0.0:
		var gw := throw_weight(_grenade)
		hand = hand.interpolate_with(from_camera * throw_hand(_grenade), gw)
		_fingers("l", poses.fore.joints, poses.open.joints, gw)
	var r_hand: Transform3D = gun.transform * poses.grip.hold
	_place("l", hand, from_camera * solve_elbow("l", to_camera * hand.origin), from_camera.basis)
	_place("r", r_hand, from_camera * solve_elbow("r", to_camera * r_hand.origin), from_camera.basis)


static func _back(hold: Transform3D, by: float) -> Transform3D:
	return hold.translated_local(Vector3(0, 0, by))


## Dry reload: from the magazine up behind the handle, a knock forward that
## drops it off its catch, and on to the handguard in the same movement.
func _catch(t: float, off_mag: Transform3D, fore: Transform3D) -> Transform3D:
	var hold: Transform3D = poses.catch.hold
	var follow := -travel * 0.8 * _land(t, CATCH, CATCH + 0.07)
	var windup := 0.045 * (1.0 - _drive(t, CATCH - 0.09, CATCH))
	var knob: Transform3D = _back(gun.transform * hold.translated(Vector3(0, 0, follow + windup)), 0.100 * (1.0 - _ease(t, CATCH - 0.10, CATCH - 0.02)))
	if t < CATCH + 0.04:
		# wide of the firing hand's knuckles
		return _bowed(off_mag, knob, _ease(t, SEAT + 0.05, CATCH - 0.05), Vector3(-0.022, -0.012, 0.0))
	return _back(knob, 0.055 * _ease(t, CATCH + 0.04, CATCH + 0.14)).interpolate_with(
		_back(fore, 0.050 * (1.0 - _ease(t, HOME_EMPTY - 0.10, HOME_EMPTY))), _ease(t, CATCH + 0.06, HOME_EMPTY - 0.02))


## Bolt carrier and handle, 0 forward to 1 fully back.
func _slide(t: float, dry: float) -> float:
	var x := 0.0
	if not shots.is_empty():
		var s: float = shots[0]
		x = _land(s, 0.0, 0.026) * (1.0 - _drive(s, 0.032, 0.070))
	# held open on an empty magazine until the hand knocks it off the catch
	var held := dry * 0.94
	if t >= CATCH:
		held *= 1.0 - _drive(t, CATCH, CATCH + SLAM)
		held += dry * 0.05 * maxf(_knock(t, CATCH + SLAM, 16.0, 40.0), 0.0)
	return maxf(x, held)


func _gun(t: float, dry: float, draw: float) -> Transform3D:
	var at := Vector3.ZERO
	var r := Vector3.ZERO
	if t >= 0.0:
		var up := _ease(t, 0.0, 0.30)
		var low := up * (1.0 - _ease(t, lerpf(1.12, 1.26, dry), lerpf(1.56, 1.68, dry)))
		# receiver up and muzzle down: the swap stays on screen, but no part of
		# the gun rises over the ground where something could be closing in.
		# The lift lags the turn so it doesn't on the way there or back either.
		at += Vector3(-0.010, 0.040 * low, 0.0) * low
		r += Vector3(-0.13, 0.0, -0.60) * low
		# breaks the tilt halfway to show the handle
		var show := dry * _ease(t, SEAT, CATCH) * low
		at += Vector3(0.0, -0.045, 0) * show
		r += Vector3(-0.02, 0.04, 0.24) * show
		# knocks
		at += Vector3(0, -0.006, 0) * _knock(t, OUT) + Vector3(0, 0.004, 0) * _knock(t, LIP, 7.0, 18.0) \
			+ Vector3(-0.001, 0.010, 0.002) * _knock(t, SEAT)
		r += Vector3(-0.022, 0, 0.03) * _knock(t, OUT) + Vector3(0.03, 0.0, -0.03) * _knock(t, SEAT)
		at += Vector3(0, -0.002, -0.009) * _knock(t, CATCH + SLAM) * dry
		r += Vector3(-0.045, 0.015, 0.02) * _knock(t, CATCH + SLAM) * dry
		# the support hand takes the weight again
		at += Vector3(0, 0.0035, 0) * _knock(t, lerpf(HOME, HOME_EMPTY, dry), 4.0, 12.0)
	# recoil: up and back about the shoulder, then settle
	var hip := lerpf(1.0, 0.16, _aim)
	for i in shots.size():
		var s := shots[i]
		var side := 1.0 if (_count - i) % 2 == 0 else -1.0
		at += Vector3(0, 0.0, 0.010) * _knock(s, 0.0, 4.6, 12.0) * lerpf(1.0, 0.7, _aim)
		r += Vector3(0.016, 0.0035 * side, 0.010 * side) * _knock(s, 0.0, 4.6, 10.0) * hip
	if t < 0.0:
		at += Vector3(sin(_breath * 1.3) * 0.0008, sin(_breath * 1.9) * 0.0013, 0) * (1.0 - _aim)
	if draw > 0.0:
		r += Vector3(-0.30, 0.12, 0.30) * draw * draw
	# turn about the shoulder, not the grip
	var pivot := Vector3(0, 0.02, 0.20)
	var b := Basis.from_euler(r)
	return Transform3D(b, at + pivot - b * pivot)


## Magazine space (lips at the origin, +Y into the gun) in viewmodel space.
func _magazine(t: float, from_camera: Transform3D) -> Transform3D:
	var seated := gun.transform * _mag_rest
	if t < OUT or t >= SEAT:
		return seated
	var pouch := from_camera * Transform3D(Basis.from_euler(Vector3(0.35, 0.3, -0.35)), Vector3(-0.06, -0.60, -0.34))
	if t < 0.70:
		var drop := 0.007 * _ramp(t, OUT, OUT + 0.017) + 0.125 * _drive(t, OUT + 0.05, 0.60)
		var out := seated.translated_local(Vector3(0, -drop, 0))
		return _bowed(out, pouch, _ease(t, 0.53, 0.70), Vector3(-0.03, 0.0, 0.0))
	# the fresh one comes up, meets the mouth of the well, then is driven home
	var up := WELL
	up -= 0.030 * _ease(t, LIP, LIP + 0.075)
	up -= 0.023 * _drive(t, LIP + 0.09, SEAT)
	up += 0.035 * (1.0 - _land(t, 0.80, LIP))
	var tilt := 0.16 * (1.0 - _ease(t, 0.84, LIP + 0.05))
	var into := seated.translated_local(Vector3(0, -up, 0.012 * tilt / 0.16)).rotated_local(Vector3.RIGHT, tilt)
	return _bowed(pouch, into, _ease(t, 0.70, 0.885), Vector3(-0.03, -0.02, 0.0))


static func _bowed(a: Transform3D, b: Transform3D, w: float, arc: Vector3) -> Transform3D:
	var m := a.interpolate_with(b, w)
	m.origin += arc * sin(w * PI)
	return m


func _grip(t: float, dry: float, draw: float) -> void:
	var a := "fore"
	var b := "fore"
	var w := 0.0
	if t >= 0.0:
		var home := lerpf(HOME, HOME_EMPTY, dry)
		var steps := [["fore", 0.0], ["open", 0.10], ["claw", GRAB - 0.20], ["claw", GRAB - 0.05], ["mag", GRAB + 0.02],
			["mag", SEAT + 0.02], ["claw", SEAT + 0.07], ["claw", SEAT + 0.11], ["open", SEAT + 0.22], ["open", home - 0.15], ["fore", home - 0.01]]
		if dry > 0.5:
			steps[8] = ["catch", SEAT + 0.19]
			steps[9] = ["catch", CATCH + 0.06]
			steps.insert(10, ["open", home - 0.14])
		for i in steps.size():
			if t >= steps[i][1]:
				a = steps[i][0]
				b = steps[i + 1][0] if i + 1 < steps.size() else a
				w = _ease(t, steps[i][1], steps[i + 1][1]) if i + 1 < steps.size() else 0.0
	elif draw > 0.0:
		b = "open"
		w = _ease(draw, 0.20, 0.7)
	_fingers("l", poses[a].joints, poses[b].joints, w)
	# The thumb clears the magazine in one sweep. The claw intermediate
	# curls it back towards the palm while the wrist is already retreating.
	if t >= SEAT and t < SEAT + (0.19 if dry > 0.5 else 0.22):
		var dest: Array = poses["catch" if dry > 0.5 else "open"].joints
		var release := _ease(t, SEAT, SEAT + 0.15)
		for j in range(12, DIGITS):
			arms.set_bone_pose_rotation(_bone.l[j], (poses.mag.joints[j] as Quaternion).slerp(dest[j], release))


func _fingers(side: String, a: Array, b: Array, w: float) -> void:
	var list: PackedInt32Array = _bone[side]
	for j in DIGITS:
		arms.set_bone_pose_rotation(list[j], (a[j] as Quaternion).slerp(b[j], w))


func _place(side: String, hand: Transform3D, elbow: Vector3, from_cam := Basis.IDENTITY) -> void:
	hand = hand.orthonormalized()
	var i: int = _bone["hand_" + side]
	arms.set_bone_pose_position(i, hand.origin)
	arms.set_bone_pose_rotation(i, hand.basis.get_rotation_quaternion())
	# Forearm aims from the solved elbow and twists halfway with the wrist so
	# the layered radial armour flank stays naturally oriented to the camera.
	var y := (hand.origin - elbow).normalized()
	var natural := (from_cam * Vector3(-0.92 if side == "l" else 0.92, 0.28, 0.28)).normalized()
	var z := hand.basis.z.lerp(natural, 0.38)
	z = (z - y * z.dot(y)).normalized()
	var fore := Basis(y.cross(z), y, z)
	i = _bone["fore_" + side]
	arms.set_bone_pose_position(i, hand.origin)
	arms.set_bone_pose_rotation(i, fore.get_rotation_quaternion())
