extends Node
## The campaign's gadget and med-injector (design doc "The stash and loadout",
## "New controls"): Z / D-pad right uses the equipped gadget, H / D-pad left a
## med-injector. campaign.gd owns one; the loadout picks the gadget.
##
## - Motion sensor: marks enemies within SENSOR_RANGE through walls for
##   SENSOR_TIME s (the radar shows them and campaign_hud.gd outlines them).
## - Dash: a DASH_DIST m burst along the move direction; DASH_CHARGES charges,
##   each back after DASH_RECHARGE s.
## - Shield dome: a dome (dome.gd) over where the player stands that stops
##   enemy fire for DOME_TIME s; DOME_COOLDOWN s.
## - Sentry turret: a turret (turret.gd) set down in front of the player for
##   TURRET_TIME s or until its 200 HP are gone; TURRET_COOLDOWN s.
## - Grapple-dash (the Spine's signature): a hook to the surface under the
##   crosshair, up to GRAPPLE_RANGE m away, and a pull to it at GRAPPLE_SPEED.
## The Shatter Core isn't equipped: owning it is enough. When the player's
## shield breaks, enemies within SHATTER_RANGE m are stunned for SHATTER_TIME s.

const Sfx = preload("res://scripts/sfx.gd")
const Effects = preload("res://scripts/effects.gd")
const Progression = preload("res://scripts/campaign/progression.gd")
const DomeScript = preload("res://scripts/campaign/dome.gd")
const TurretScript = preload("res://scripts/campaign/turret.gd")

const SENSOR_RANGE := 40.0
const SENSOR_TIME := 6.0
const SENSOR_COOLDOWN := 20.0
const DASH_DIST := 6.0
const DASH_TIME := 0.18
const DASH_CHARGES := 2
const DASH_RECHARGE := 6.0
const DOME_TIME := 6.0
const DOME_COOLDOWN := 45.0
const TURRET_TIME := 30.0
const TURRET_COOLDOWN := 60.0
const GRAPPLE_RANGE := 25.0
const GRAPPLE_SPEED := 26.0
const GRAPPLE_COOLDOWN := 8.0
## The pull ends this far short of the hook (m), off the surface.
const GRAPPLE_STOP := 0.8
const SHATTER_RANGE := 6.0
const SHATTER_TIME := 1.5
const COOLDOWNS := {"motion_sensor": SENSOR_COOLDOWN, "shield_dome": DOME_COOLDOWN,
	"sentry_turret": TURRET_COOLDOWN, "grapple": GRAPPLE_COOLDOWN}

var campaign: Node
var player: Node3D
var gadget := ""
## Seconds until the gadget can be used again (sensor), or until the next
## dash charge comes back.
var cooldown := 0.0
var charges := DASH_CHARGES
var _dash_t := 0.0
var _dash_v := Vector3.ZERO
## The deployed dome / turret (or null).
var dome: Node3D = null
var turret: Node3D = null
## Grapple: where the pull ends, and how long it may still take.
var hook := Vector3.ZERO
var _hook_t := 0.0
var _cable: MeshInstance3D


func _ready() -> void:
	if player != null and player.has_signal("shield_broken"):
		player.connect("shield_broken", _on_shield_broken)


## Seconds of unpaused play, the clock the marks run on (it stops with the
## world, so a mark doesn't run out behind the pause menu).
static var _clock := 0.0


## True while the motion sensor's mark on e lasts; both HUD layers read it.
static func is_marked(e: Node) -> bool:
	return float(e.get_meta(&"marked_until", -1.0)) > _clock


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
	if COOLDOWNS.has(gadget):
		return clampf(1.0 - cooldown / float(COOLDOWNS[gadget]), 0.0, 1.0)
	return 0.0


func hud_text() -> String:
	if gadget == "":
		return ""
	var nm := str(Progression.ITEMS[gadget].name).to_upper()
	match gadget:
		"dash":
			return "%s  %d/%d" % [nm, charges, DASH_CHARGES]
		"shield_dome":
			if _live(dome):
				return "%s  UP %ds" % [nm, ceili(dome.life)]
		"sentry_turret":
			if _live(turret):
				return "%s  %ds  %d HP" % [nm, ceili(turret.life), ceili(turret.health)]
	match gadget:
		_:
			return nm if cooldown <= 0.0 else "%s  %ds" % [nm, ceili(cooldown)]


func _physics_process(delta: float) -> void:
	_clock += delta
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
	if _hook_t > 0.0:
		_pull(delta)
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
		"shield_dome":
			if cooldown > 0.0:
				return false
			cooldown = DOME_COOLDOWN
			deploy_dome()
			player.notify("SHIELD DOME  ·  %d s" % int(DOME_TIME))
			return true
		"sentry_turret":
			if cooldown > 0.0:
				return false
			if deploy_turret() == null:
				player.notify("NO ROOM FOR THE TURRET")
				return false
			cooldown = TURRET_COOLDOWN
			player.notify("SENTRY TURRET DEPLOYED")
			return true
		"grapple":
			if cooldown > 0.0:
				return false
			if not grapple():
				player.notify("GRAPPLE  ·  NOTHING IN REACH")
				return false
			cooldown = GRAPPLE_COOLDOWN
			return true
	return false


func _live(n) -> bool:
	return n != null and is_instance_valid(n) and n.is_inside_tree() and n.is_alive()


## A dome over the player's feet (replacing one still up).
func deploy_dome() -> Node3D:
	if _live(dome):
		dome.queue_free()
	dome = DomeScript.new()
	dome.life = DOME_TIME
	Effects.world(player).add_child(dome)
	dome.global_position = _ground(player.global_position)
	return dome


## A turret on the ground in front of the player (replacing one still up),
## or null when a wall is in the way.
func deploy_turret() -> Node3D:
	var fwd := -player.global_transform.basis.z
	fwd = Vector3(fwd.x, 0, fwd.z).normalized()
	var at: Vector3 = player.global_position + fwd * 1.8
	var space := player.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(player.global_position + Vector3.UP * 0.9, at + Vector3.UP * 0.9, 1)
	if not space.intersect_ray(q).is_empty():
		at = player.global_position + fwd * 0.6
	if _live(turret):
		turret.queue_free()
	turret = TurretScript.new()
	turret.player = player
	turret.life = TURRET_TIME
	Effects.world(player).add_child(turret)
	turret.global_position = _ground(at)
	turret.rotation.y = player.rotation.y
	return turret


func _ground(p: Vector3) -> Vector3:
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 1.0, p + Vector3.DOWN * 4.0, 1)
	var hit := player.get_world_3d().direct_space_state.intersect_ray(q)
	return hit.position if not hit.is_empty() else p


## Fires the hook along the crosshair. Returns false when nothing is in reach.
func grapple() -> bool:
	var cam: Camera3D = player.camera
	var from := cam.global_position
	var to := from - cam.global_transform.basis.z * GRAPPLE_RANGE
	var q := PhysicsRayQueryParameters3D.create(from, to, 1, [player.get_rid()])
	var hit := player.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return false
	var at: Vector3 = hit.position
	var n: Vector3 = hit.normal
	# where the player's feet end up: on a floor, standing on it; on a wall,
	# off it with the hook at chest height
	if n.y >= 0.5:
		hook = at + n * 0.1
	else:
		hook = at + n * GRAPPLE_STOP + Vector3.DOWN * 0.9
	_hook_t = player.global_position.distance_to(hook) / GRAPPLE_SPEED + 0.5
	if _cable == null:
		_cable = MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.025, 0.025, 1.0)
		_cable.mesh = bm
		_cable.material_override = Effects.glow_mat(Color(0.6, 0.9, 1.0), 2.0)
		_cable.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		Effects.world(player).add_child(_cable)
	_cable.set_meta(&"anchor", at)
	_cable.visible = true
	Effects.impact(player, at, n, Color(0.6, 0.9, 1.0))
	Sfx.play_ui(player, "throw", 0.0, 0.5)
	return true


func _pull(delta: float) -> void:
	if not is_instance_valid(player) or not player.is_alive():
		_end_pull()
		return
	_hook_t -= delta
	var to: Vector3 = hook - player.global_position
	if to.length() < 0.6 or _hook_t <= 0.0:
		_end_pull()
		return
	player.velocity = to.normalized() * minf(GRAPPLE_SPEED, to.length() / maxf(delta, 0.001))
	if _cable != null:
		var a: Vector3 = _cable.get_meta(&"anchor")
		var hand: Vector3 = player.global_position + Vector3.UP * 1.3
		_cable.global_position = (a + hand) * 0.5
		_cable.scale = Vector3(1, 1, maxf(a.distance_to(hand), 0.05))
		Effects.safe_look_at(_cable, a)


func _end_pull() -> void:
	_hook_t = 0.0
	if is_instance_valid(player):
		player.velocity *= 0.15
	if _cable != null:
		_cable.visible = false


## Shatter Core: the shield just broke. Stuns enemies within SHATTER_RANGE.
## Returns how many.
func _on_shield_broken() -> int:
	if campaign == null or Progression.level(campaign.unlocks, "shatter_core") <= 0:
		return 0
	return shatter()


func shatter() -> int:
	var n := 0
	for e in get_tree().get_nodes_in_group("enemy"):
		if not is_instance_valid(e) or not e.alive or not e.has_method("stun"):
			continue
		if (e as Node3D).global_position.distance_to(player.global_position) <= SHATTER_RANGE:
			e.stun(SHATTER_TIME)
			n += 1
	Effects.burst(player, player.global_position + Vector3.UP, Vector3.UP, Color(0.6, 0.85, 1.0), 40, 10.0, 0.5, 0.07, 2.0, 180.0)
	Effects.flash(player, player.global_position + Vector3.UP, Color(0.6, 0.85, 1.0), 6.0, SHATTER_RANGE * 2.0, 0.3)
	Sfx.play_ui(player, "shield_break", 2.0, 0.6)
	return n


## Mark every enemy within SENSOR_RANGE. Returns how many.
func sensor_pulse() -> int:
	var until := _clock + SENSOR_TIME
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
