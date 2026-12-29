## One set of VK-9 gloves follows the equipped human weapon. Coordinates
## below are in the model's grip frame, independent of camera bob and sway.
extends Node3D

const Vk9 = preload("res://scripts/firstperson/vk9.gd")
const GRIP := {
	"sidearm": Vector3(0, 0.003, -0.135),
	"breacher": Vector3(0, -0.042, -0.064),
	"marksman": Vector3(0, -0.04, 0.012),
	"arc_caster": Vector3(0, -0.018, -0.106),
	"incinerator": Vector3(0, -0.028, -0.032),
	"railgun": Vector3(0, -0.028, -0.052),
	"mauler": Vector3(0, -0.036, -0.032),
}
const SUPPORT := {
	"sidearm": Vector3(0, -0.078, 0.043),
	"breacher": Vector3(0, -0.079, -0.108),
	"marksman": Vector3(0, -0.061, -0.040),
	"arc_caster": Vector3(0, -0.057, 0.0),
	"incinerator": Vector3(-0.004, -0.062, -0.132),
	"railgun": Vector3(-0.012, -0.048, -0.068),
	"mauler": Vector3(-0.038, -0.058, -0.025),
}

var rig: Vk9
var gun: Node3D
var action: Node3D
var rest: Transform3D
var age := 10.0
var shells := 1
var _grenade := -1.0


func _init() -> void:
	rig = Vk9.build()
	rig.gun.free()
	add_child(rig)
	visible = false


func hold(model: Node3D) -> void:
	if gun == model:
		return
	if gun:
		gun.transform = Transform3D.IDENTITY
		action.transform = rest
	gun = model
	visible = gun != null
	age = 10.0
	_grenade = -1.0
	if gun:
		action = gun.get_node("Action")
		rest = action.transform
		pose(-1.0, 0.0)


func animate(p: CharacterBody3D, w: Dictionary, delta: float) -> void:
	age += delta
	var t: float = 1.0 - p.reloading / w.reload if p.reloading > 0.0 and w.has("reload") else -1.0
	if w.id == "breacher" and t >= 0.0:
		shells = maxi(1, mini(w.mag - w.ammo, w.reserve))
	if w.id == "arc_caster" and w.overheated > 0.0:
		t = 1.0 - w.overheated / w.overheat_time
	var gcd: float = float(p.combat.get("grenade_cd", 0.0)) if p.combat is Dictionary else float(p.combat.grenade_cd)
	_grenade = 0.9 - gcd if gcd > 0.45 and t < 0.0 and p.switching <= 0.0 else -1.0
	pose(t, p.switching / 0.45)


func pose(t: float, draw: float) -> void:
	var id := String(gun.name)
	var lift := smoothstep(0.0, 0.22, t) * (1.0 - smoothstep(0.76, 1.0, t))
	var reach := smoothstep(0.04, 0.27, t) * (1.0 - smoothstep(0.72, 0.94, t))
	var pull := smoothstep(0.28, 0.46, t) * (1.0 - smoothstep(0.51, 0.70, t))
	var seat := Vk9._knock(t, 0.70, 8.0, 18.0)
	var cycle := smoothstep(0.08, 0.23, age) * (1.0 - smoothstep(0.26, 0.42, age))
	gun.transform = Transform3D(Basis.from_euler(Vector3(-0.16, 0.12, -0.68) * lift),
		Vector3(-0.045, 0.035, 0.022) * lift + Vector3.UP * seat * 0.008)
	var right: Transform3D = rig.poses.grip.hold.translated(GRIP[id])
	var left: Transform3D = rig.poses.fore.hold.translated(SUPPORT[id])
	var target: Transform3D = rig.poses.mag.hold
	action.transform = rest
	match id:
		"sidearm", "marksman", "railgun":
			# Short pistol magazine through the heel, box magazine ahead
			# of the trigger on the rifles. Withdraw before swinging out.
			action.position += Vector3(-0.07 * pull * pull, -0.26 * pull, 0.045 * pull)
			target = target.translated(action.position + Vector3(0, 0.058, 0))
			if id == "marksman":
				cycle = maxf(cycle, smoothstep(0.72, 0.81, t) * (1.0 - smoothstep(0.83, 0.93, t)))
				var bolt := gun.get_node("Bolt") as Node3D
				bolt.position.z = 0.08 + cycle * 0.074
				right.origin += Vector3(0.035, 0.055, 0.074) * cycle
		"mauler":
			# Detach the left-side 100-round ammo box outward and down, then slam a fresh box home.
			action.position += Vector3(-0.14 * pull, -0.20 * pull, 0.04 * pull)
			target = target.translated(action.position + Vector3(-0.015, 0.030, 0.020))
		"breacher":
			# Thumb a shell into the loading port, then rack the pump.
			var rack := smoothstep(0.79, 0.86, t) * (1.0 - smoothstep(0.86, 0.97, t))
			var pump := Vector3.BACK * 0.078 * maxf(cycle, rack)
			action.position += pump
			left.origin += pump
			var shell := gun.get_node("Shell") as Node3D
			# Keep the reload timer authoritative even on a partial refill.
			var phase := fposmod(clampf((t - 0.18) / 0.53, 0.0, 1.0) * shells, 1.0)
			var feed := 1.0 - smoothstep(0.05, 0.74, phase)
			feed += smoothstep(0.8, 1.0, phase)
			shell.visible = t > 0.18 and t < 0.71 and phase < 0.8
			reach = smoothstep(0.02, 0.18, t) * (1.0 - smoothstep(0.71, 0.82, t))
			shell.position = Vector3(0, -0.077, -0.15) + Vector3(-0.062, -0.20, 0.09) * feed
			target = target.translated(shell.position + Vector3(0, 0.083, 0))
		"arc_caster":
			# Open the hot cell rack and let the palm clear the vents.
			action.position.x -= 0.045 * lift
			action.rotation.z = 0.42 * lift
			target = Vk9._back(left, 0.13).translated(Vector3.DOWN * 0.055)
	var hand := Vk9._bowed(left, target, reach, Vector3(-0.068, -0.038, 0))
	hand.origin += Vector3(-0.06, -0.13, 0.06) * draw
	var poses := rig.poses
	var grip: Array = poses.open.joints if id == "arc_caster" else poses.mag.joints
	var to_camera := (get_parent() as Node3D).transform
	var camera := to_camera.affine_inverse()
	var l_hand := gun.transform * hand
	var r_hand := gun.transform * right
	if _grenade >= 0.0:
		var gw := Vk9.throw_weight(_grenade)
		l_hand = l_hand.interpolate_with(camera * Vk9.throw_hand(_grenade), gw)
		rig._fingers("l", poses.fore.joints, poses.open.joints, gw)
	else:
		rig._fingers("l", poses.fore.joints, grip, reach)
	rig._place("r", r_hand, camera * Vk9.solve_elbow("r", to_camera * r_hand.origin), camera.basis)
	rig._place("l", l_hand, camera * Vk9.solve_elbow("l", to_camera * l_hand.origin), camera.basis)
