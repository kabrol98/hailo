## The player's two armoured hands on every human gun but the VK-9, which has
## its own rig (vk9.gd). The guns (assets/arsenal, built by docs/art/arsenal) share
## the VK-9's grip and fore end, so its solved holds fit them as they are.
##
## Every pose is a function of the weapon's state: the reload's progress, heat,
## spin and the age of the last few shots. Nothing here touches the rules or
## draws a random number.
extends Node3D

const Sfx = preload("res://scripts/sfx.gd")
const Vk9 = preload("res://scripts/firstperson/vk9.gd")

## feed: how it's loaded. "mag" comes out of the well along "out", "coil" lifts
## off its cradle, "box" hangs on the left flank, "pod" slides off the front
## with the hand that holds it, "shells" go in one by one, "vent" only opens.
## tilt / raise: how the gun is turned and moved to show that. Recoil as in
## held.gd: back (m) and rise, roll (rad) for one shot, swing (Hz) and settle.
const GUNS := {
	"sidearm": {"feed": "mag", "out": Vector3(0, -1, 0), "tilt": Vector3(0.20, 0.22, -0.42), "raise": Vector3(-0.05, 0.045, -0.02),
		"back": 0.012, "rise": 0.095, "roll": 0.018, "swing": 4.4, "settle": 13.0},
	"rattler": {"feed": "coil", "out": Vector3(0, 1, 0), "tilt": Vector3(-0.20, 0.10, 0.10), "raise": Vector3(-0.045, -0.015, -0.03),
		"back": 0.006, "rise": 0.012, "roll": 0.012, "swing": 6.5, "settle": 14.0},
	"triad": {"feed": "mag", "out": Vector3(0, -1, 0), "tilt": Vector3(0.16, 0.38, -0.55), "raise": Vector3(-0.11, 0.075, -0.20),
		"back": 0.012, "rise": 0.024, "roll": 0.008, "swing": 4.0, "settle": 11.0},
	"breacher": {"feed": "shells", "out": Vector3(0, -1, 0), "tilt": Vector3(-0.06, 0.16, -0.62), "raise": Vector3(-0.04, 0.045, -0.02),
		"back": 0.040, "rise": 0.135, "roll": 0.030, "swing": 2.4, "settle": 7.5},
	"marksman": {"feed": "mag", "out": Vector3(0, -1, 0), "tilt": Vector3(-0.10, 0.10, -0.55), "raise": Vector3(-0.03, 0.04, -0.01),
		"back": 0.050, "rise": 0.110, "roll": 0.020, "swing": 2.2, "settle": 7.0},
	"arc_caster": {"feed": "vent", "out": Vector3(0, 1, 0), "tilt": Vector3(0.10, 0.08, 0.16), "raise": Vector3(-0.03, -0.01, 0.01),
		"back": 0.008, "rise": 0.016, "roll": 0.008, "swing": 5.0, "settle": 11.0},
	"incinerator": {"feed": "none", "out": Vector3.ZERO, "tilt": Vector3.ZERO, "raise": Vector3.ZERO,
		"back": 0.0015, "rise": 0.002, "roll": 0.004, "swing": 7.0, "settle": 9.0},
	"railgun": {"feed": "mag", "out": Vector3(0, -1, 0), "tilt": Vector3(-0.10, 0.10, -0.55), "raise": Vector3(-0.03, 0.04, -0.01),
		"back": 0.075, "rise": 0.120, "roll": 0.025, "swing": 1.8, "settle": 5.5},
	"mauler": {"feed": "box", "out": Vector3(-0.45, -1, 0), "tilt": Vector3(0.05, 0.22, -0.30), "raise": Vector3(-0.05, 0.05, -0.05),
		"back": 0.007, "rise": 0.006, "roll": 0.010, "swing": 7.5, "settle": 12.0},
	"shrike": {"feed": "pod", "out": Vector3(0, 0, -1), "tilt": Vector3(0.10, 0.42, -0.12), "raise": Vector3(-0.02, -0.03, 0.05),
		"back": 0.070, "rise": 0.150, "roll": -0.050, "swing": 1.7, "settle": 5.0},
}
## Contacts of a magazine change, as a share of the reload.
const GRAB := 0.20
const OUT := 0.235
const GONE := 0.40
const LIP := 0.55
const SEAT := 0.64
const HOME := 0.86
## The middle of what the fore end hold is wrapped round.
const FORE := Vector3(0, 0.006, -0.250)
const SHOTS := 5
const NEVER := 9.0

var rig: Vk9
var gun: Node3D
var action: Node3D
var rest: Transform3D
var age := NEVER       # since the last shot
var shells := 1
var _spec: Dictionary
var _bolt: Node3D
var _spin: Node3D
var _shell: Node3D
var _dot: Node3D
var _shell_rest := Vector3.ZERO
var _bolt_rest := Vector3.ZERO
var _ages := PackedFloat32Array()
var _side := 1.0
var _turn := 0.0
var _aim := 0.0
var _breath := 0.0
var _grenade := -1.0
var _pistol: Transform3D
var _pistol_joints: Array[Quaternion] = []


func _init() -> void:
	rig = Vk9.build()
	rig.gun.free()
	add_child(rig)
	_ages.resize(SHOTS)
	visible = false
	# The left hand on a pistol is the right one's mirror image, laid over its
	# fingers: a little further forward, and opened to go round them.
	var r: Transform3D = rig.poses.grip.hold
	var flip := Basis.from_scale(Vector3(-1, 1, 1))
	_pistol = Transform3D(flip * r.basis * flip, flip * r.origin)
	_pistol = _pistol.rotated(Vector3.RIGHT, 0.10).translated(Vector3(-0.012, -0.030, -0.030))
	for i in Vk9.DIGITS:
		var q: Quaternion = rig.poses.grip.joints[i]
		_pistol_joints.append(Quaternion(q.x, -q.y, -q.z, q.w).slerp(rig.poses.open.joints[i], 0.30))


func hold(model: Node3D) -> void:
	if gun == model:
		return
	if gun:
		gun.transform = Transform3D.IDENTITY
		action.transform = rest
	gun = model
	visible = gun != null
	_ages.fill(NEVER)
	age = NEVER
	_grenade = -1.0
	if gun:
		_spec = GUNS[gun.name]
		action = gun.get_node("Action")
		rest = action.transform
		_bolt = gun.get_node_or_null("Bolt")
		_spin = gun.get_node_or_null("Spin")
		_shell = gun.get_node_or_null("Shell")
		_dot = gun.get_node_or_null("Dot")
		if _bolt:
			_bolt_rest = _bolt.get_meta("rest", _bolt.position)
			_bolt.set_meta("rest", _bolt_rest)
		if _shell:
			_shell_rest = _shell.get_meta("rest", _shell.position)
			_shell.set_meta("rest", _shell_rest)
			_shell.visible = false
		pose(-1.0, 0.0)


## A round went off (Viewmodel.flash()).
func shot() -> void:
	for i in range(SHOTS - 1, 0, -1):
		_ages[i] = _ages[i - 1]
	_ages[0] = 0.0
	age = 0.0
	_side = -_side


func animate(p: CharacterBody3D, w: Dictionary, delta: float) -> void:
	age += delta
	_breath += delta
	for i in SHOTS:
		_ages[i] += delta
	_aim = move_toward(_aim, 1.0 if p.aiming else 0.0, delta * 9.0)
	var t: float = 1.0 - p.reloading / w.reload if p.reloading > 0.0 and w.has("reload") else -1.0
	if w.id == "breacher" and t >= 0.0:
		shells = maxi(1, mini(w.mag - w.ammo, w.reserve))
	if w.get("overheated", 0.0) > 0.0:
		t = 1.0 - w.overheated / w.overheat_time
	if _spin:
		_turn = fposmod(_turn + delta * 34.0 * clampf(w.charge / float(w.charge_time), 0.0, 1.0), TAU)
	var gcd: float = float(p.combat.get("grenade_cd", 0.0)) if p.combat is Dictionary else float(p.combat.grenade_cd)
	_grenade = 0.9 - gcd if gcd > 0.45 and t < 0.0 and p.switching <= 0.0 else -1.0
	pose(t, p.switching / 0.45)


## `t`: the reload's progress 0..1, or -1. `draw`: 1 at the start of a weapon
## switch, 0 once it's over.
func pose(t: float, draw: float) -> void:
	var to_camera := (get_parent() as Node3D).transform
	var camera := to_camera.affine_inverse()
	var poses := rig.poses
	var up := smoothstep(0.0, 0.18, t) * (1.0 - smoothstep(0.72, 0.98, t)) if t >= 0.0 else 0.0
	gun.transform = _gun(t, up, draw)
	action.transform = rest
	var right: Transform3D = gun.transform * (poses.grip.hold as Transform3D)
	var fore: Transform3D = gun.transform * (_pistol if gun.name == "sidearm" else poses.fore.hold)
	var fore_joints: Array = _pistol_joints if gun.name == "sidearm" else poses.fore.joints
	var hand := fore
	var joints := fore_joints
	var loose := 0.0
	var to: Array = poses.open.joints
	if _spin:
		_spin.rotation.z = _turn
	var cycle := 0.0
	match gun.name:
		"sidearm":
			cycle = Vk9._land(age, 0.0, 0.03) * (1.0 - Vk9._drive(age, 0.04, 0.09))
			_bolt.position = _bolt_rest + Vector3.BACK * 0.034 * cycle
			_dot.position.z = 0.034 * cycle
		"marksman":
			cycle = maxf(smoothstep(0.16, 0.30, age) * (1.0 - smoothstep(0.36, 0.52, age)),
				smoothstep(0.80, 0.86, t) * (1.0 - smoothstep(0.88, 0.96, t)))
			_bolt.position = _bolt_rest + Vector3.BACK * 0.066 * cycle
			_bolt.rotation.z = 0.9 * smoothstep(0.0, 0.35, cycle)
			right = right.translated(gun.transform.basis * Vector3(0.030, 0.050, 0.050) * cycle)
	if t >= 0.0 or _spec.feed == "shells":
		match _spec.feed:
			"mag", "coil", "box", "pod":
				var part := _swap(t, camera)
				action.transform = gun.transform.affine_inverse() * part
				var on := part * _on_part()
				if _spec.feed == "pod":
					hand = on      # it never lets go
				else:
					to = poses.mag.joints if _spec.feed == "mag" else (poses.fore.joints if _spec.feed == "coil" else poses.open.joints)
					var reach := smoothstep(0.03, GRAB - 0.03, t) * (1.0 - smoothstep(SEAT + 0.05, HOME, t))
					var clear := 0.075 * (1.0 - smoothstep(GRAB - 0.07, GRAB, t) + smoothstep(SEAT + 0.02, SEAT + 0.10, t))
					hand = Vk9._bowed(fore, Vk9._back(on, clear), reach, Vector3(-0.03, -0.03, 0.0))
					loose = reach
			"shells":
				hand = _shells(t, fore, camera)
				to = poses.mag.joints
				loose = smoothstep(0.02, 0.14, t) * (1.0 - smoothstep(0.76, 0.84, t)) if t >= 0.0 else 0.0
			"vent":
				# the top cover springs up and lets the heat out, then is palmed shut
				var open := Vk9._land(t, 0.02, 0.09) * (1.0 - Vk9._drive(t, 0.76, 0.84))
				action.transform = rest * Transform3D(Basis(Vector3.RIGHT, 0.42 * open), Vector3(0, 0.012, 0.012) * open)
				var palm := gun.transform * rest * _rolled(Vector3(0, 0.035, 0.02), -2.2)
				var press := smoothstep(0.52, 0.72, t) * (1.0 - smoothstep(0.85, 0.99, t))
				hand = Vk9._bowed(fore, Vk9._back(palm, 0.05 * (1.0 - smoothstep(0.76, 0.84, t))), press, Vector3(-0.07, 0.0, 0.0))
				loose = press
	hand.origin += camera.basis * Vector3(-0.08, -0.13, 0.07) * draw
	if _grenade >= 0.0:
		var gw := Vk9.throw_weight(_grenade)
		hand = hand.interpolate_with(camera * Vk9.throw_hand(_grenade), gw)
		to = poses.open.joints
		loose = gw
	rig._fingers("l", joints, to, loose)
	rig._place("r", right, camera * Vk9.solve_elbow("r", to_camera * right.origin), camera.basis)
	rig._place("l", hand, camera * Vk9.solve_elbow("l", to_camera * hand.origin), camera.basis)


## The fore end hold turned round what it holds and moved to `at`.
func _rolled(at: Vector3, roll: float) -> Transform3D:
	return Transform3D(Basis(Vector3.BACK, roll), at) * (rig.poses.fore.hold as Transform3D).translated(-FORE)


## Where the left hand takes hold of the part being changed, in its space.
func _on_part() -> Transform3D:
	match gun.name:
		"sidearm":
			return (rig.poses.mag.hold as Transform3D).translated(Vector3(0, -0.040, 0))
		"rattler":
			return _rolled(Vector3(0, 0, 0.0), -1.15)
		"mauler":
			return _rolled(Vector3(-0.004, -0.050, -0.01), -0.45)
		"shrike":
			return rest.affine_inverse() * (rig.poses.fore.hold as Transform3D)
	return rig.poses.mag.hold


## The part being changed, in viewmodel space: out of the gun, away to the
## belt, and a fresh one back.
func _swap(t: float, camera: Transform3D) -> Transform3D:
	var seated := gun.transform * rest
	if t < OUT or t >= SEAT:
		return seated
	var out: Vector3 = gun.transform.basis * (_spec.out as Vector3).normalized()
	var belt := camera * Transform3D(Basis.from_euler(Vector3(0.35, 0.3, -0.35)) * (camera.basis.inverse() * seated.basis), Vector3(-0.14, -0.62, -0.30))
	if t < GONE:
		var free := 0.010 * Vk9._ramp(t, OUT, OUT + 0.015) + 0.115 * Vk9._drive(t, OUT + 0.02, GONE - 0.05)
		return Vk9._bowed(seated.translated(out * free), belt, smoothstep(OUT + 0.075, GONE, t), Vector3(-0.05, 0.0, 0.0))
	var gap := 0.050 * (1.0 - Vk9._land(t, GONE + 0.05, LIP)) + 0.030 * (1.0 - 0.5 * smoothstep(LIP, LIP + 0.04, t))
	gap *= 1.0 - Vk9._drive(t, LIP + 0.045, SEAT)
	var tilt := 0.20 * (1.0 - smoothstep(LIP - 0.06, LIP + 0.02, t))
	return Vk9._bowed(belt, seated.translated(out * gap).rotated_local(Vector3.RIGHT, tilt), smoothstep(GONE, LIP - 0.02, t), Vector3(-0.05, 0.0, 0.0))


## Thumbs shells into the port under the receiver, then racks the pump. The
## rules fill the tube when the timer ends however many went in.
func _shells(t: float, fore: Transform3D, camera: Transform3D) -> Transform3D:
	var rack := maxf(smoothstep(0.10, 0.22, age) * (1.0 - smoothstep(0.27, 0.42, age)),
		smoothstep(0.85, 0.89, t) * (1.0 - smoothstep(0.90, 0.96, t)))
	var pump := Vector3.BACK * 0.074 * rack
	action.position = rest.origin + pump
	fore = fore.translated(gun.transform.basis * pump)
	if t < 0.0:
		_shell.visible = false
		return fore
	var phase := fposmod(clampf((t - 0.14) / 0.62, 0.0, 0.9999) * shells, 1.0)
	var showing := t > 0.14 and t < 0.76 and phase < 0.80
	if _shell.visible and not showing and is_visible_in_tree() and DisplayServer.get_name() != "headless":
		Sfx.play_local(self, "shell_in", -4.0, 1.0)
	_shell.visible = showing
	var far := 1.0 - smoothstep(0.05, 0.50, phase) + smoothstep(0.86, 1.0, phase)
	var push := smoothstep(0.55, 0.80, phase)
	_shell.position = _shell_rest + Vector3(-0.055, -0.15, 0.10) * far + Vector3(0, -0.028, 0.034) * (1.0 - push)
	var at: Transform3D = gun.transform * (rig.poses.mag.hold as Transform3D).translated(_shell.position + Vector3(0.004, 0.052, 0.012))
	return Vk9._bowed(fore, at, smoothstep(0.0, 0.14, t) * (1.0 - smoothstep(0.76, 0.85, t)), Vector3(-0.04, -0.04, 0))


func _gun(t: float, up: float, draw: float) -> Transform3D:
	var at: Vector3 = _spec.raise * up
	var r: Vector3 = _spec.tilt * up
	if t >= 0.0 and _spec.feed != "vent":
		at += Vector3(0, -0.006, 0) * Vk9._knock(t * 1.8, OUT * 1.8) + Vector3(0, 0.010, 0.002) * Vk9._knock(t * 1.8, SEAT * 1.8)
		r += Vector3(-0.022, 0, 0.03) * Vk9._knock(t * 1.8, OUT * 1.8) + Vector3(0.03, 0, -0.03) * Vk9._knock(t * 1.8, SEAT * 1.8)
	# recoil: driven straight back, then the muzzle climbs and swings down
	for i in SHOTS:
		var s := _ages[i]
		if s > 1.4:
			continue
		var climb := exp(-s * float(_spec.settle)) * sin(TAU * float(_spec.swing) * s) * 1.6
		at.z += float(_spec.back) * minf(s / 0.016, 1.0) * exp(-s * float(_spec.settle) * 0.9) * lerpf(1.0, 0.6, _aim)
		r.x += float(_spec.rise) * climb * lerpf(1.0, 0.12, _aim)
		r.z += float(_spec.roll) * climb * (_side if i % 2 == 0 else -_side) * lerpf(1.0, 0.25, _aim)
	at += Vector3(sin(_breath * 1.3) * 0.0008, sin(_breath * 1.9) * 0.0013, 0) * (1.0 - _aim)
	if draw > 0.0:
		r += Vector3(-0.32, 0.12, 0.28) * draw * draw
	var pivot := Vector3(0, -0.06, 0.05) if gun.name == "sidearm" else Vector3(0, 0.0, 0.18)
	var b := Basis.from_euler(r)
	return Transform3D(b, at + pivot - b * pivot)
