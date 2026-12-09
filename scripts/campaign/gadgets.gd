extends Node
## The campaign's gadget and med-injector (design doc "The stash and loadout",
## "New controls"): Z / D-pad right uses the equipped gadget, H / D-pad left a
## med-injector. campaign.gd owns one; the loadout picks the gadget.
##
## - Motion sensor: marks enemies within SENSOR_RANGE through walls for
##   SENSOR_TIME s (the radar shows them and campaign_hud.gd outlines them).
## - Dash: a DASH_DIST m burst along the move direction; DASH_CHARGES charges,
##   each back after DASH_RECHARGE s.
## Desert and Frost gadgets (shield dome, sentry turret) come with Phase 3.

const Sfx = preload("res://scripts/sfx.gd")
const Effects = preload("res://scripts/effects.gd")
const Progression = preload("res://scripts/campaign/progression.gd")

const SENSOR_RANGE := 40.0
const SENSOR_TIME := 6.0
const SENSOR_COOLDOWN := 20.0
const DASH_DIST := 6.0
const DASH_TIME := 0.18
const DASH_CHARGES := 2
const DASH_RECHARGE := 6.0

var campaign: Node
var player: Node3D
var gadget := ""
## Seconds until the gadget can be used again (sensor), or until the next
## dash charge comes back.
var cooldown := 0.0
var charges := DASH_CHARGES
var _dash_t := 0.0
var _dash_v := Vector3.ZERO


## When a marked enemy's mark runs out (game time, s); the radar reads it.
static func is_marked(e: Node) -> bool:
	return float(e.get_meta(&"marked_until", -1.0)) > Time.get_ticks_msec() / 1000.0


func equip(id: String) -> void:
	if id == gadget:
		return
	gadget = id
	cooldown = 0.0
	charges = DASH_CHARGES


## 0..1 readiness for the HUD (1 = ready).
func ready_frac() -> float:
	match gadget:
		"motion_sensor":
			return 1.0 - cooldown / SENSOR_COOLDOWN
		"dash":
			return (charges + (1.0 - cooldown / DASH_RECHARGE if charges < DASH_CHARGES else 0.0)) / float(DASH_CHARGES)
	return 0.0


func hud_text() -> String:
	if gadget == "":
		return ""
	var nm := str(Progression.ITEMS[gadget].name).to_upper()
	match gadget:
		"dash":
			return "%s  %d/%d" % [nm, charges, DASH_CHARGES]
		_:
			return nm if cooldown <= 0.0 else "%s  %ds" % [nm, ceili(cooldown)]


func _physics_process(delta: float) -> void:
	if gadget == "dash":
		if charges < DASH_CHARGES:
			cooldown -= delta
			if cooldown <= 0.0:
				charges += 1
				cooldown = DASH_RECHARGE if charges < DASH_CHARGES else 0.0
	else:
		cooldown = maxf(cooldown - delta, 0.0)
	if _dash_t > 0.0 and is_instance_valid(player):
		_dash_t -= delta
		# the last frame of the burst hands back a walking pace, so the dash
		# covers DASH_DIST and doesn't coast on
		var v: Vector3 = _dash_v if _dash_t > 0.0 else _dash_v.normalized() * 2.0
		player.velocity.x = v.x
		player.velocity.z = v.z
	if player == null or not is_instance_valid(player) or not player.is_alive() or player.autobot:
		return
	if campaign.main.state != "playing":
		return
	if Input.is_action_just_pressed("gadget"):
		use_gadget()
	if Input.is_action_just_pressed("injector"):
		use_injector()


func use_gadget() -> bool:
	match gadget:
		"motion_sensor":
			if cooldown > 0.0:
				return false
			cooldown = SENSOR_COOLDOWN
			var n := sensor_pulse()
			player.notify("MOTION SENSOR  ·  %d CONTACT%s" % [n, "" if n == 1 else "S"])
			return true
		"dash":
			if charges <= 0:
				return false
			var dir := Vector3(player.velocity.x, 0, player.velocity.z)
			if dir.length() < 0.5:
				dir = -player.global_transform.basis.z
			dir = Vector3(dir.x, 0, dir.z).normalized()
			_dash_v = dir * (DASH_DIST / DASH_TIME)
			_dash_t = DASH_TIME
			if charges == DASH_CHARGES:
				cooldown = DASH_RECHARGE
			charges -= 1
			Sfx.play_ui(player, "throw", -2.0, 0.6)
			return true
	return false


## Mark every enemy within SENSOR_RANGE. Returns how many.
func sensor_pulse() -> int:
	var until := Time.get_ticks_msec() / 1000.0 + SENSOR_TIME
	var n := 0
	for e in get_tree().get_nodes_in_group("enemy"):
		if not is_instance_valid(e) or not e.alive:
			continue
		if (e as Node3D).global_position.distance_to(player.global_position) <= SENSOR_RANGE:
			e.set_meta(&"marked_until", until)
			n += 1
	Sfx.play_ui(player, "beep", -2.0, 0.7)
	Effects.burst(player, player.global_position + Vector3.UP, Vector3.UP, Color(0.4, 1.0, 0.6), 24, 12.0, 0.4, 0.05, 0.0, 180.0)
	return n


func use_injector() -> bool:
	if player.injectors <= 0 or player.health >= player.max_health - 0.5:
		return false
	player.injectors -= 1
	player.health = minf(player.max_health, player.health + Progression.INJECTOR_HEAL)
	player.notify("MED-INJECTOR  ·  +%d HEALTH  ·  %d LEFT" % [int(Progression.INJECTOR_HEAL), player.injectors])
	Sfx.play_ui(player, "pickup", -2.0, 1.2)
	return true
