## The player's two gloves on a Thorn gun, and how that gun moves in the hands.
## One pair serves them all: every Thorn gun is grown round the same post and,
## but for the Spitter, the same keel ahead of it, where the left hand's fingers
## are solved for each body (docs/art/vk9/holds.py). The gloves are the VK-9's.
##
## Every pose is a function of the weapon's state: the switch and melee timers,
## charge, heat, battery and the age of the last few shots. Nothing here
## touches the rules or draws a random number, and Viewmodel keeps the point
## that shots leave from off the moving gun, so they fly as they always did.
extends Node3D

const Vk9 = preload("res://scripts/firstperson/vk9.gd")
const Grasps = preload("res://scripts/firstperson/grasps.gd")

const SWITCH := 0.45   # player_combat.gd's switching time
const MELEE := 0.8     # and its melee cooldown
const DIGITS := 15
const SHOTS := 5
## "weight" 1 is the VK-9's. "back" (m), "rise" and "roll" (rad) are one shot's
## recoil; "swing" (Hz) and "settle" say how it dies away. A gun held in one
## hand turns about the wrist, one held in two about the shoulder.
const FEEL := {
	"spitter": {"weight": 0.7, "one": true, "back": 0.010, "rise": 0.050, "roll": 0.016, "swing": 3.6, "settle": 10.0},
	"repeater": {"weight": 1.0, "one": false, "back": 0.012, "rise": 0.022, "roll": 0.015, "swing": 4.8, "settle": 11.0},
	"spore_launcher": {"weight": 1.7, "one": false, "back": 0.060, "rise": 0.170, "roll": 0.060, "swing": 1.9, "settle": 5.5},
	"lance": {"weight": 1.2, "one": false, "back": 0.060, "rise": 0.085, "roll": 0.020, "swing": 2.4, "settle": 7.0},
	"quillcaster": {"weight": 0.9, "one": false, "back": 0.010, "rise": 0.018, "roll": 0.020, "swing": 5.2, "settle": 12.0},
	"maw": {"weight": 1.2, "one": false, "back": 0.075, "rise": 0.130, "roll": 0.050, "swing": 2.6, "settle": 7.5},
	"gall_cannon": {"weight": 1.9, "one": false, "back": 0.080, "rise": 0.185, "roll": 0.050, "swing": 1.7, "settle": 5.0},
	"brood_launcher": {"weight": 1.8, "one": false, "back": 0.055, "rise": 0.155, "roll": -0.065, "swing": 1.8, "settle": 5.0},
	"hive_lance": {"weight": 1.3, "one": false, "back": 0.055, "rise": 0.075, "roll": 0.030, "swing": 2.2, "settle": 6.5},
}

## At the hip the gun is canted round its own bore, which swings the hands out
## from under a body wider than a rifle's and leaves the muzzle where it was.
const CANT := Vector3(-0.03, 0.0, -0.17)
const CANT_ONE := Vector3(-0.060, 0.0, -0.42)

var arms: Skeleton3D
## What it is holding: the model Weapons.model() built, moved as a whole.
var gun: Node3D
var _feel: Dictionary
var _bore := Vector3.ZERO
## Where the support hand goes on this gun, and its fingers there.
var keel: Transform3D
var _keel: Array[Quaternion]
var _bone := {}
var _age := PackedFloat32Array()    # of the last shots, newest first
var _force := PackedFloat32Array()
var _side := 1.0
var _clock := 0.0
var _aim := 0.0
var _run := 0.0
var _load := 0.0
var _limp := 0.0
var _pull := 0.0
var _since_draw := 9.0
var _since_run := 9.0
var _left := Vector3.INF   # where a shot that ended a run started, in camera space
var _lean := Vector2.ZERO
var _drop := 0.0        # a sprung weight for jumps and landings: metres and m/s
var _drop_speed := 0.0
var _fall := 0.0
var _grenade := -1.0


static func wanted(id: String) -> bool:
	return FEEL.has(id) and Vk9.wanted() and Vk9.available()


func _init() -> void:
	var kit: Node3D = Vk9._asset.instantiate()
	arms = kit.get_node("Arms")
	kit.remove_child(arms)
	arms.owner = null
	for n in arms.get_children():
		n.owner = null
	kit.free()
	add_child(arms)
	for side in ["l", "r"]:
		var list := PackedInt32Array()
		for d in ["index", "middle", "ring", "pinky", "thumb"]:
			for j in 3:
				list.append(arms.find_bone("%s%d_%s" % [d, j + 1, side]))
		_bone[side] = list
		_bone["hand_" + side] = arms.find_bone("hand_" + side)
		_bone["fore_" + side] = arms.find_bone("fore_" + side)
	_age.resize(SHOTS)
	_force.resize(SHOTS)
	visible = false


## Takes hold of `model`, or of nothing.
func hold(id: String, model: Node3D) -> void:
	visible = model != null
	if model == gun:
		return
	gun = model
	if gun == null:
		return
	_feel = FEEL[id]
	_bore = gun.get_meta("muzzle")
	keel = Grasps.keels[id].hold if Grasps.keels.has(id) else Grasps.saddle_hold
	_keel = Grasps.keels[id].joints if Grasps.keels.has(id) else Grasps.saddle
	_age.fill(9.0)
	_load = 0.0
	_limp = 0.0
	_pull = 0.0
	_since_draw = 9.0
	_left = Vector3.INF


## A round left the gun (Viewmodel.fire_thorn()). The Spitter's held shot goes
## off with the charge still on it.
func shot() -> void:
	for i in range(SHOTS - 1, 0, -1):
		_age[i] = _age[i - 1]
		_force[i] = _force[i - 1]
	_age[0] = 0.0
	_force[0] = 1.0 + 1.6 * _load if _feel.one else 1.0
	_side = -_side
	_pull = 1.0
	_left = (get_parent() as Node3D).transform * _bore if _since_run < 0.3 else Vector3.INF


## One tick of the real weapon state. `sway` is the viewmodel's lag behind the
## mouse, `stride` its walking phase.
func animate(p: CharacterBody3D, w: Dictionary, sway: Vector2, stride: float, delta: float) -> void:
	_clock += delta
	for i in SHOTS:
		_age[i] += delta
	_aim = move_toward(_aim, 1.0 if p.aiming else 0.0, delta * 9.0)
	_run = move_toward(_run, 1.0 if p.sprinting else 0.0, delta * 5.0)
	_since_run = 0.0 if p.sprinting else _since_run + delta
	var spent: bool = w.battery <= 0.0005
	var hot: float = w.overheated
	var full: float = clampf(w.charge / float(w.charge_time), 0.0, 1.0) if w.has("charge_time") else 0.0
	# up with the charge, but a cancelled one is let go of, not cut
	_load = full if full > _load else move_toward(_load, full, delta * 5.0)
	_limp = move_toward(_limp, 1.0 if spent else 0.0, delta * 2.5)
	_pull = move_toward(_pull, 1.0 if p.in_fire and p.switching <= 0.0 else 0.0, delta * 11.0)
	_lean = _lean.lerp(sway, minf(9.0 * delta / float(_feel.weight), 1.0))
	_weigh(p, delta)
	_since_draw = 0.0 if p.switching > 0.0 else _since_draw + delta
	var gcd: float = float(p.combat.get("grenade_cd", 0.0)) if p.combat is Dictionary else float(p.combat.grenade_cd)
	_grenade = 0.9 - gcd if gcd > 0.45 and p.switching <= 0.0 else -1.0
	pose(maxf(p.switching, 0.0) / SWITCH, MELEE - p.combat.melee_cd, hot,
		float(w.overheat_time) - hot if hot > 0.0 else -1.0, stride)


## The gun hangs back when the player leaves the ground and sinks into the
## hands when they land.
func _weigh(p: CharacterBody3D, delta: float) -> void:
	var speed: float = p.velocity.y
	if p.is_on_floor():
		if _fall < -2.0:
			_drop_speed += maxf(_fall, -12.0) * 0.075 * float(_feel.weight)
		_fall = 0.0
	else:
		_fall = speed
	var toward := clampf(-_fall * 0.0024, -0.012, 0.016) * float(_feel.weight)
	_drop_speed += ((toward - _drop) * 190.0 - _drop_speed * 17.0) * delta
	_drop = clampf(_drop + _drop_speed * delta, -0.05, 0.02)


# ---------------------------------------------------------------- the pose

## `draw`: 1 at the start of a weapon switch, 0 once it's over. `swing`:
## seconds since the last melee. `hot`: seconds of overheat left, and
## `vented` those behind it, or -1.
func pose(draw: float, swing: float, hot: float, vented: float, stride: float) -> void:
	var to_camera := (get_parent() as Node3D).transform
	var from_camera := to_camera.affine_inverse()
	# how far the support hand is off a gun too hot to hold
	var off := 0.0
	if hot > 0.0:
		off = Vk9._ease(vented, 0.10, 0.26) * Vk9._ease(hot, 0.05, 0.40)
	gun.transform = _gun(draw, swing, hot, vented, stride)
	if _left.is_finite():
		# The viewmodel swings back from a run in the very tick the shot leaves.
		# Hold the muzzle in front of the shot, then let it catch up.
		var gap := to_camera * gun.transform * _bore - _left
		gap.z = 0.0
		gun.transform.origin -= from_camera.basis * gap * (1.0 - Vk9._ease(_age[0], 0.02, 0.09))
	var r_hand := gun.transform * Grasps.grip_hold
	_place("r", r_hand, from_camera * Vk9.solve_elbow("r", to_camera * r_hand.origin))
	_fingers("r", Grasps.grip, Grasps.pull, _pull)
	if _feel.one:
		var stowed := from_camera * Transform3D(Basis.IDENTITY, Vector3(-0.3, -1.1, 0.0))
		var stowed_elbow := Vector3(-0.3, -1.6, 0.2)
		if _grenade >= 0.0:
			var gw := Vk9.throw_weight(_grenade)
			stowed = stowed.interpolate_with(from_camera * Vk9.throw_hand(_grenade), gw)
			stowed_elbow = stowed_elbow.lerp(Vk9.solve_elbow("l", to_camera * stowed.origin), gw)
			_fingers("l", Grasps.loose, Grasps.loose, 0.0)
		_place("l", stowed, from_camera * stowed_elbow)
		return
	var hand := gun.transform * keel
	var loose := off
	if off > 0.0:
		# off along its own back, down out of the heat, and shaken once
		var shake := sin(_clock * 38.0) * 0.012 * exp(-4.5 * maxf(vented - 0.2, 0.0))
		# then held there in the air, opening and closing, till the gun has cooled
		var ache := sin(maxf(vented - 0.45, 0.0) * 4.2)
		loose -= 0.55 * ache * ache * off
		var drift := Vector3(sin(vented * 2.3) * 0.010, sin(vented * 3.1) * 0.013, 0)
		hand = Vk9._back(hand, 0.055 * off).translated((Vector3(-0.030 + shake, -0.035, 0.030) + drift) * off)
	if draw > 0.0:
		var late := Vk9._ease(draw, 0.10, 0.85)
		loose = maxf(loose, Vk9._ease(draw, 0.10, 0.60))
		hand = Vk9._back(hand, 0.045 * Vk9._ease(draw, 0.05, 0.40)).translated(Vector3(-0.08, -0.14, 0.08) * late)
	if _grenade >= 0.0:
		var gw := Vk9.throw_weight(_grenade)
		hand = hand.interpolate_with(from_camera * Vk9.throw_hand(_grenade), gw)
		loose = maxf(loose, gw)
	_fingers("l", _keel, Grasps.loose, loose)
	_place("l", hand, from_camera * Vk9.solve_elbow("l", to_camera * hand.origin))


func _gun(draw: float, swing: float, hot: float, vented: float, stride: float) -> Transform3D:
	var weight: float = _feel.weight
	var one: bool = _feel.one
	var at := Vector3(0, _drop, 0)
	var r := Vector3.ZERO
	var hip := 1.0 - _aim
	# breath: slow and deep under a heavy gun, a beat of its own in every one
	var slow := _clock * 1.55 / sqrt(weight)
	var beat := pow(maxf(sin(_clock * 2.4), 0.0), 8.0)
	var ease := lerpf(1.0, 0.10, _aim) * (1.0 - 0.7 * _load)
	at += Vector3(sin(slow * 0.63) * 0.0011, sin(slow) * 0.0022 + beat * 0.0004, 0) * weight * ease
	r += Vector3(sin(slow - 0.7) * 0.0045, sin(slow * 0.63 - 0.5) * 0.0035, sin(slow * 0.5) * 0.006 + beat * 0.002) * weight * ease
	# lag: it rolls into a turn, further the more it weighs
	r += Vector3(-_lean.y * 0.35, -_lean.x * 0.30, _lean.x * 0.9) * weight * lerpf(1.0, 0.25, _aim)
	# recoil: driven straight back, then the muzzle climbs and swings down
	for i in SHOTS:
		var s := _age[i]
		if s > 1.6:
			continue
		var f := _force[i]
		var push := minf(s / 0.018, 1.0) * exp(-s * float(_feel.settle) * 0.9)
		var climb := exp(-s * float(_feel.settle)) * sin(TAU * float(_feel.swing) * s) * 1.6
		at.z += float(_feel.back) * f * push * lerpf(1.0, 0.65, _aim)
		r.x += float(_feel.rise) * f * climb * lerpf(1.0, 0.11, _aim)
		r.z += float(_feel.roll) * f * climb * (_side if i % 2 == 0 else -_side) * lerpf(1.0, 0.3, _aim)
	# charge: braced against the body, trembling harder the fuller it is
	if _load > 0.0:
		var brace := smoothstep(0.0, 0.6, _load)
		var strain := _load * _load * lerpf(1.0, 0.35, _aim)
		at += Vector3(0, -0.004 * hip, 0.014) * brace
		at += Vector3(sin(_clock * 97.0), sin(_clock * 113.0 + 1.0), 0) * 0.0007 * strain
		r += Vector3(-0.012 * hip, 0, 0.030 * hip) * brace + Vector3(sin(_clock * 89.0), 0, sin(_clock * 71.0)) * 0.0024 * strain
	# overheated: it bucks, then hangs muzzle down and rolled out to vent
	if hot > 0.0:
		var hang := Vk9._ease(vented, 0.05, 0.30) * Vk9._ease(hot, 0.0, 0.38)
		at += Vector3(-0.012, -0.020, 0.012) * hang * lerpf(1.0, 0.4, _aim)
		r += Vector3(-0.10, 0.05, 0.26) * hang * lerpf(1.0, 0.25, _aim)
		r += Vector3(0.05, 0, -0.05) * Vk9._knock(vented, 0.0, 5.0, 9.0) * lerpf(1.0, 0.2, _aim)
		r += Vector3(sin(_clock * 61.0), 0, sin(_clock * 47.0)) * 0.004 * exp(-2.2 * vented) * hang
	# spent: dead weight
	at.y -= 0.010 * _limp * hip * weight
	r += Vector3(-0.045, 0, 0.03) * _limp * hip
	# a run: rolled in and its tail up, and the weight swings with the stride.
	# All of it round the bore: a shot can end the run on any tick, and has to
	# leave from a muzzle that is already where shots start.
	var carry := Vector3.ZERO
	if _run > 0.0:
		carry = Vector3(-0.045, 0, -0.42) * _run
		carry += Vector3(cos(stride * 2.0) * 0.020, cos(stride) * 0.030, sin(stride) * 0.045) * _run * weight
	# melee: drawn back a moment, then driven through, flank first, and home
	# again by the time the rules let it fire (0.45 s)
	if swing >= 0.0 and swing < 0.45:
		var wind := Vk9._ease(swing, 0.0, 0.05) * (1.0 - Vk9._ease(swing, 0.05, 0.13))
		var drive := Vk9._land(swing, 0.05, 0.16) * (1.0 - Vk9._ease(swing, 0.20, 0.45))
		at += Vector3(0.02, 0, 0.03) * wind + Vector3(-0.02, 0.015, -0.035) * drive
		r += Vector3(-0.05, -0.12, 0.10) * wind + (Vector3(0.10, 0.10, -0.35) if one else Vector3(0.12, 0.22, -0.30)) * drive
	# up from the hip, the heavy ones hauled, with a sag when the hand takes over
	if draw > 0.0:
		r += Vector3(-0.30 - 0.10 * weight, 0.12, 0.34 if one else 0.24) * draw * draw
	elif _since_draw < 0.6:
		var land := Vk9._knock(_since_draw, 0.0, 3.6 / sqrt(weight), 9.0)
		at.y -= 0.006 * weight * land
		r.x -= 0.020 * weight * land
	var pivot := Vector3(0, -0.10, 0.12) if one else Vector3(0, 0.0, 0.20)
	var b := Basis.from_euler(r)
	var moved := Transform3D(b, at + pivot - b * pivot)
	var cant := Basis.from_euler((CANT_ONE if one else CANT) * hip * (1.0 - _run) + carry)
	return moved * Transform3D(cant, _bore - cant * _bore)


func _fingers(side: String, a: Array[Quaternion], b: Array[Quaternion], w: float) -> void:
	var list: PackedInt32Array = _bone[side]
	for j in DIGITS:
		arms.set_bone_pose_rotation(list[j], a[j].slerp(b[j], w))


## As the VK-9's: the forearm aims from the solved elbow and twists halfway
## with the wrist so the layered radial flank stays oriented to the camera.
func _place(side: String, hand: Transform3D, elbow: Vector3) -> void:
	hand = hand.orthonormalized()
	var i: int = _bone["hand_" + side]
	arms.set_bone_pose_position(i, hand.origin)
	arms.set_bone_pose_rotation(i, hand.basis.get_rotation_quaternion())
	var y := (hand.origin - elbow).normalized()
	var here := get_parent() as Node3D
	var natural := Vector3(-0.92 if side == "l" else 0.92, 0.28, 0.28).normalized()
	if here != null:
		natural = (here.transform.basis.inverse() * natural).normalized()
	var z := hand.basis.z.lerp(natural, 0.38)
	z = (z - y * z.dot(y)).normalized()
	i = _bone["fore_" + side]
	arms.set_bone_pose_position(i, hand.origin)
	arms.set_bone_pose_rotation(i, Basis(y.cross(z), y, z).get_rotation_quaternion())
