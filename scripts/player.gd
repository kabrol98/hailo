extends CharacterBody3D
## First-person player: movement, input (keyboard / mouse, controller look and
## aim assist), recharging shield + health, damage, score and pickups. Weapon
## handling, grenades and melee are in player_combat.gd, the weapon in hand in
## viewmodel.gd and the autotest bot in player_bot.gd.

signal died
## The shield just went down (campaign: the Shatter Core listens).
signal shield_broken

const Sfx = preload("res://scripts/sfx.gd")
const Gamepad = preload("res://scripts/gamepad.gd")
const Weapons = preload("res://scripts/weapons.gd")
const Difficulty = preload("res://scripts/difficulty.gd")
const Viewmodel = preload("res://scripts/viewmodel.gd")
const PlayerCombat = preload("res://scripts/player_combat.gd")
const PlayerBot = preload("res://scripts/player_bot.gd")

const WALK_SPEED := 6.2
const SPRINT_SPEED := 9.6
const CROUCH_SPEED := 3.2
const JUMP_VELOCITY := 5.8
const GRAVITY := 15.5
const STAND_HEIGHT := 1.8
const CROUCH_HEIGHT := 1.15
const SHIELD_DELAY := 4.5
const SHIELD_RATE := 34.0
const BASE_FOV := 78.0
## Ammo caches only spend a refill once a weapon is at or below this share of
## its full load (or you're out of frags).
const REFILL_BELOW := 0.5

var max_health := 100.0
var health := 100.0
var max_shield := 100.0
var shield := 100.0
var shield_delay := 0.0
var shield_charging := false
var alive := true
var godmode := false

var mouse_sens := 0.0025
# controller (set from settings by main.gd)
var pad_look_speed := 4.5      # x 40 deg/s at full tilt
var pad_invert_y := false
var pad_deadzone := 0.15
var aim_assist := true
var crouch_toggle := false
var aim_toggle := false
var _crouch_latch := false
var _aim_latch := false
var _sprint_latch := false
var _edge_t := 0.0             # how long the look stick has been held at full tilt
var _ads_t := 0.0              # time since aiming down sights started
var _was_aiming := false
## Current aim-assist candidate (debug / tests): {"enemy", "err": Vector2(yaw, pitch), "friction": bool}
var assist := {}
var base_fov := BASE_FOV
var invert_y := false
var flashlight: SpotLight3D
var in_flashlight := false
var head: Node3D
var camera: Camera3D
var viewmodel: Viewmodel
var muzzle_light: OmniLight3D
var collider: CollisionShape3D
var capsule: CapsuleShape3D

## Weapon handling, grenades and melee (player_combat.gd).
var combat: PlayerCombat
## The two carried weapons (state dicts, see weapons.gd); `current` is the one in hand.
var weapons: Array = []
## Nearest weapon on the ground / rack within reach, or null.
var interact_target: Node = null
## Campaign autotest: where the bot heads (the tracked objective), or null.
var bot_goal = null
## Campaign autotest: bot_goal is an outpost to restock at (walk, don't fight).
var bot_restock := false
var in_interact := false
var _x_hold := 0.0
var _x_used := false
var _interact_prev := false
var current := 0
var reloading := 0.0
var switching := 0.0
var aiming := false
var sprinting := false
var crouching := false
var grenades := 2
var max_grenades := 4
## Campaign unlocks (campaign/progression.gd sets these; wave mode keeps the
## defaults): the shield recharge delay, damage taken per kind, the grenade
## type thrown and med-injectors carried.
var shield_delay_base := SHIELD_DELAY
## Campaign hazards scale the shield's recharge rate (Frost's cold: 0.7).
var shield_rate_mult := 1.0
var resist := {}
var grenade_type := "frag"
var injectors := 0
var max_injectors := 0
var recoil_pitch := 0.0
var shake := 0.0
var hitmarker := 0.0
var hit_kill := false
var hit_head := false
## Last score gain, shown briefly under the crosshair.
var score_pop := 0
var score_pop_head := false
var score_pop_t := 0.0
var aim_enemy := false
var kills := 0
var score := 0
var damage_dirs: Array = []
var msg := ""
var msg_t := 0.0
var low_beep_t := 0.0
var knock := Vector3.ZERO

# input intents (filled from devices or from the autotest bot)
var in_move := Vector2.ZERO
var in_fire := false
var in_fire_just := false
var in_aim := false
var in_jump := false
var in_sprint := false
var in_crouch := false
var in_reload := false
var in_switch := false
var in_select := -1
var in_grenade := false
var in_melee := false
var _wheel_switch := false

var autobot := false
## Intents are set from outside (gallery / showcase); no device input.
var scripted := false
var _bot: PlayerBot


func _ready() -> void:
	add_to_group("player")
	add_to_group("damageable")
	collision_layer = 2
	collision_mask = 1 | 4
	floor_max_angle = deg_to_rad(46)
	floor_snap_length = 0.45
	capsule = CapsuleShape3D.new()
	capsule.radius = 0.4
	capsule.height = STAND_HEIGHT
	collider = CollisionShape3D.new()
	collider.shape = capsule
	collider.position.y = STAND_HEIGHT * 0.5
	add_child(collider)
	head = Node3D.new()
	head.position.y = 1.62
	add_child(head)
	camera = Camera3D.new()
	camera.fov = BASE_FOV
	camera.near = 0.03
	camera.far = 450.0
	head.add_child(camera)
	camera.current = true
	viewmodel = Viewmodel.new()
	camera.add_child(viewmodel)
	muzzle_light = OmniLight3D.new()
	muzzle_light.light_energy = 0.0
	muzzle_light.omni_range = 5.0
	muzzle_light.light_color = Color(1.0, 0.75, 0.4)
	camera.add_child(muzzle_light)
	muzzle_light.position = Vector3(0.2, -0.1, -0.9)
	flashlight = SpotLight3D.new()
	flashlight.light_color = Color(1.0, 0.95, 0.85)
	flashlight.light_energy = 3.0
	flashlight.spot_range = 32.0
	flashlight.spot_angle = 24.0
	flashlight.spot_angle_attenuation = 1.6
	flashlight.light_volumetric_fog_energy = 0.6
	flashlight.position = Vector3(0.25, -0.15, -0.2)
	flashlight.visible = false
	camera.add_child(flashlight)
	weapons = [Weapons.new_state(Weapons.START[0]), Weapons.new_state(Weapons.START[1])]
	combat = PlayerCombat.new(self)
	_bot = PlayerBot.new(self)
	combat.refresh_viewmodels()
	combat.select_weapon(0, true)


func is_alive() -> bool:
	return alive


func set_flashlight(on: bool) -> void:
	flashlight.visible = on


# ---------------------------------------------------------------- input

func _unhandled_input(event: InputEvent) -> void:
	if not alive:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var m := event as InputEventMouseMotion
		var sens := mouse_sens * (0.55 if aiming else 1.0)
		rotate_y(-m.relative.x * sens)
		head.rotation.x = clampf(head.rotation.x - m.relative.y * sens * (-1.0 if invert_y else 1.0), deg_to_rad(-88), deg_to_rad(88))
		viewmodel.sway += Vector2(m.relative.x, m.relative.y) * 0.0004
	elif event is InputEventMouseButton and event.pressed:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_wheel_switch = true


func _process(delta: float) -> void:
	if alive and not autobot and not scripted and not get_tree().paused:
		_pad_look(delta)


## Right-stick look: dead zone + response curve, a turn boost when held at the
## edge, slower while aiming, plus aim assist (slowdown over enemies and a
## gentle pull while aiming down sights).
func _pad_look(delta: float) -> void:
	var raw := Vector2(
		Input.get_action_raw_strength("look_right") - Input.get_action_raw_strength("look_left"),
		Input.get_action_raw_strength("look_down") - Input.get_action_raw_strength("look_up"))
	var stick := Gamepad.shape_stick(raw, pad_deadzone)
	var tilt := stick.length()
	_edge_t = _edge_t + delta if tilt > 0.92 else 0.0
	var boost := 1.0 + 0.6 * clampf((_edge_t - 0.2) / 0.4, 0.0, 1.0)
	var rate := deg_to_rad(pad_look_speed * 40.0) * boost
	if aiming:
		rate *= 0.5
	_ads_t = _ads_t + delta if aiming else 0.0
	assist = {}
	if aim_assist and Gamepad.active:
		assist = assist_target()
		if not assist.is_empty() and assist.friction:
			rate *= 0.5
	if tilt > 0.0:
		rotate_y(-stick.x * rate * delta)
		var pitch_sign := -1.0 if pad_invert_y else 1.0
		head.rotation.x = clampf(head.rotation.x - stick.y * rate * 0.7 * pitch_sign * delta, deg_to_rad(-88), deg_to_rad(88))
		viewmodel.sway += stick * 0.01
	# magnetism: ease onto the target when aiming down sights, then track gently
	if not assist.is_empty() and (aiming or in_fire):
		var err: Vector2 = assist.err
		var k := 9.0 if (aiming and _ads_t < 0.25) else 2.5
		var f := clampf(k * delta, 0.0, 1.0)
		rotate_y(err.x * f)
		head.rotation.x = clampf(head.rotation.x + err.y * f, deg_to_rad(-88), deg_to_rad(88))


## The enemy the controller's aim assist works on: the one nearest the
## crosshair inside a cone that narrows with distance, in line of sight.
## {} when there is none. Also steers the Spitter's charged shot.
func assist_target() -> Dictionary:
	var cam := camera.global_transform
	var best := {}
	var best_score := INF
	var space := get_world_3d().direct_space_state
	for e in get_tree().get_nodes_in_group("enemy"):
		var en := e as Node3D
		var p: Vector3 = en.global_position + Vector3.UP * float(e.head_y) * 0.8
		var to := p - cam.origin
		var dist := to.length()
		if dist < 1.0 or dist > 70.0:
			continue
		var local := cam.basis.inverse() * (to / dist)
		if local.z > 0.0:
			continue
		var yaw_err := atan2(-local.x, -local.z)
		var pitch_err := atan2(local.y, sqrt(local.x * local.x + local.z * local.z))
		var ang := Vector2(yaw_err, pitch_err).length()
		var cone := clampf(atan(2.2 / dist), deg_to_rad(2.5), deg_to_rad(9.0))
		if ang > cone:
			continue
		var score := ang / cone
		if score >= best_score:
			continue
		var q := PhysicsRayQueryParameters3D.create(cam.origin, p, 1)
		if not space.intersect_ray(q).is_empty():
			continue
		best_score = score
		best = {"enemy": e, "err": Vector2(yaw_err, pitch_err),
			"friction": ang < atan((float(e.radius) + 0.5) / dist)}
	return best


func _read_input() -> void:
	in_move = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	in_fire = Input.is_action_pressed("fire")
	in_fire_just = Input.is_action_just_pressed("fire")
	in_jump = Input.is_action_just_pressed("jump")
	# sprint: hold Shift, or click the left stick (stays on until you stop moving forward)
	if Input.is_action_just_pressed("sprint_toggle"):
		_sprint_latch = not _sprint_latch
	if in_move.y > -0.3:
		_sprint_latch = false
	in_sprint = Input.is_action_pressed("sprint") or _sprint_latch
	if crouch_toggle:
		if Input.is_action_just_pressed("crouch"):
			_crouch_latch = not _crouch_latch
		if in_sprint or in_jump:
			_crouch_latch = false
		in_crouch = _crouch_latch
	else:
		in_crouch = Input.is_action_pressed("crouch")
	if aim_toggle:
		if Input.is_action_just_pressed("aim"):
			_aim_latch = not _aim_latch
		if in_sprint or reloading > 0.0 or switching > 0.0:
			_aim_latch = false
		in_aim = _aim_latch
	else:
		in_aim = Input.is_action_pressed("aim")
	in_reload = Input.is_action_just_pressed("reload")
	# edge-detect by hand: a press between physics frames still counts once
	var e_down := Input.is_action_pressed("interact")
	in_interact = e_down and not _interact_prev
	_interact_prev = e_down
	# controller X: tap = reload, hold = pick up the weapon you're standing at
	if Input.is_action_pressed("pad_x"):
		if Input.is_action_just_pressed("pad_x") and interact_target == null:
			in_reload = true
			_x_used = true
		_x_hold += get_physics_process_delta_time()
		if _x_hold >= 0.35 and not _x_used and interact_target != null:
			in_interact = true
			_x_used = true
	elif _x_hold > 0.0:
		if not _x_used:
			in_reload = true
		_x_hold = 0.0
		_x_used = false
	in_switch = Input.is_action_just_pressed("switch_weapon") or _wheel_switch
	_wheel_switch = false
	in_select = -1
	if Input.is_action_just_pressed("weapon_1"):
		in_select = 0
	elif Input.is_action_just_pressed("weapon_2"):
		in_select = 1
	in_grenade = Input.is_action_just_pressed("grenade")
	in_melee = Input.is_action_just_pressed("melee")
	in_flashlight = Input.is_action_just_pressed("flashlight")


# ---------------------------------------------------------------- main loop

func _physics_process(delta: float) -> void:
	_update_feedback(delta)
	viewmodel.tick_flash(delta)
	if not alive:
		velocity.x = 0.0
		velocity.z = 0.0
		velocity.y -= GRAVITY * delta
		move_and_slide()
		return
	if autobot:
		_bot.drive(delta)
	elif not scripted:
		_read_input()
	if in_flashlight:
		set_flashlight(not flashlight.visible)
		Sfx.play_ui(self, "empty", -8.0, 1.5)
		in_flashlight = false
	crouching = in_crouch or (crouching and test_move(global_transform, Vector3.UP * 0.7))
	sprinting = in_sprint and in_move.y < -0.3 and not crouching and not in_aim and not in_fire and reloading <= 0.0
	var spd := WALK_SPEED
	if sprinting:
		spd = SPRINT_SPEED
	elif crouching:
		spd = CROUCH_SPEED
	if aiming:
		spd *= 0.65
	spd *= combat.move_mult()
	var wish := transform.basis * Vector3(in_move.x, 0, in_move.y)
	wish.y = 0.0
	if wish.length() > 1.0:
		wish = wish.normalized()
	var acc := 65.0 if is_on_floor() else 14.0
	velocity.x = move_toward(velocity.x, wish.x * spd, acc * delta)
	velocity.z = move_toward(velocity.z, wish.z * spd, acc * delta)
	if is_on_floor():
		if in_jump and not crouching:
			velocity.y = JUMP_VELOCITY
	else:
		velocity.y -= GRAVITY * delta
	velocity += knock
	knock = Vector3.ZERO
	move_and_slide()
	_update_crouch(delta)
	_update_shield(delta)
	combat.update_interact()
	combat.update(delta)
	viewmodel.animate(self, delta)
	combat.update_aim_probe()


func _update_crouch(delta: float) -> void:
	var target_h := CROUCH_HEIGHT if crouching else STAND_HEIGHT
	capsule.height = move_toward(capsule.height, target_h, 5.0 * delta)
	collider.position.y = capsule.height * 0.5
	head.position.y = capsule.height - 0.18


func _update_shield(delta: float) -> void:
	if shield_delay > 0.0:
		shield_delay -= delta
		return
	if shield < max_shield:
		if not shield_charging:
			shield_charging = true
			Sfx.play_ui(self, "shield_charge", -6.0)
		shield = minf(max_shield, shield + SHIELD_RATE * shield_rate_mult * delta)
	else:
		shield_charging = false


func _update_feedback(delta: float) -> void:
	hitmarker = maxf(hitmarker - delta, 0.0)
	score_pop_t = maxf(score_pop_t - delta, 0.0)
	msg_t = maxf(msg_t - delta, 0.0)
	for d in damage_dirs:
		d.t -= delta
	damage_dirs = damage_dirs.filter(func(d): return d.t > 0.0)
	shake = maxf(shake - delta * 2.5, 0.0)
	camera.h_offset = randf_range(-1.0, 1.0) * shake * 0.06
	camera.v_offset = randf_range(-1.0, 1.0) * shake * 0.06
	recoil_pitch = lerpf(recoil_pitch, 0.0, 9.0 * delta)
	camera.rotation.x = recoil_pitch
	muzzle_light.light_energy = maxf(muzzle_light.light_energy - delta * 40.0, 0.0)
	if alive and shield <= 0.0:
		low_beep_t -= delta
		if low_beep_t <= 0.0:
			low_beep_t = 0.55
			Sfx.play_ui(self, "beep", -12.0)


# ---------------------------------------------------------------- damage / pickups

func take_damage(amount: float, _kind: String, from: Vector3, _hit_pos = null) -> String:
	if not alive:
		return ""
	if godmode:
		amount *= 0.0
	amount *= float(resist.get(_kind, 1.0))
	shield_delay = shield_delay_base * Difficulty.v("shield_delay")
	shield_charging = false
	var had_shield := shield > 0.0
	if shield > 0.0:
		var s := minf(shield, amount)
		shield -= s
		amount -= s
		if shield <= 0.0 and had_shield:
			Sfx.play_ui(self, "shield_break", -2.0)
			Gamepad.rumble(0.5, 0.7, 0.3)
			shield_broken.emit()
	if amount > 0.0:
		health -= amount
		Sfx.play_ui(self, "hurt", -2.0)
	else:
		Sfx.play_ui(self, "shield_hit", -6.0)
	damage_dirs.append({"pos": from, "t": 1.3})
	add_shake(0.12)
	if health <= 0.0:
		health = 0.0
		_die()
		return "kill"
	return "hit"


func apply_knockback(v: Vector3) -> void:
	knock += v


func add_shake(a: float) -> void:
	shake = minf(shake + a, 1.2)
	Gamepad.rumble(a * 0.6, a, 0.12 + a * 0.3)


func register_hit(res) -> void:
	if res in ["hit", "kill", "headshot", "headshot_kill"]:
		hit_kill = res == "kill" or res == "headshot_kill"
		hit_head = res == "headshot" or res == "headshot_kill"
		hitmarker = 0.26 if hit_head else 0.18
		Sfx.play_ui(self, "kill" if hit_kill else "hit", (-6.0 if hit_kill else -10.0) + (2.0 if hit_head else 0.0),
			1.35 if hit_head else 1.0)


func add_score(v: int, headshot := false) -> void:
	score += v
	kills += 1
	# kills in quick succession stack into one "+N"
	score_pop = (score_pop if score_pop_t > 0.0 else 0) + v
	score_pop_head = headshot or (score_pop_head and score_pop_t > 0.0)
	score_pop_t = 1.2


func notify(t: String) -> void:
	msg = t
	msg_t = 2.5


func apply_pickup(kind: String) -> bool:
	match kind:
		"ammo":
			var got := false
			for st in weapons:
				if st.family != "human":
					continue
				if Weapons.uses_mag(st) and st.reserve < st.max_reserve:
					st.reserve = mini(st.reserve + int(ceil(st.max_reserve * 0.3)), st.max_reserve)
					got = true
				elif Weapons.uses_battery(st) and st.battery < 1.0:
					st.battery = minf(st.battery + 0.25, 1.0)
					got = true
			if got:
				notify("+AMMO")
			return got
		"grenade":
			if grenades >= max_grenades:
				return false
			grenades += 1
			notify("+1 FRAG")
			return true
		"health":
			if health >= max_health:
				return false
			health = minf(max_health, health + 40.0)
			notify("+40 HEALTH")
			return true
	return false


## Ammo caches: tops up every carried weapon of that family (and frags at a
## human cache): magazines, reserves and batteries. A refill is only worth
## spending once something is properly low, so walking past a cache with a
## half-used magazine doesn't waste one.
## Returns "full" (nothing missing), "low" (something missing, but not enough
## to be worth a refill) or "refilled".
func refill(family: String) -> String:
	var missing := false
	var worth := family == "human" and grenades == 0
	for st in weapons:
		if st.family != family:
			continue
		var frac := 1.0
		if Weapons.uses_mag(st):
			frac = float(st.ammo + st.reserve) / float(maxi(st.mag + st.max_reserve, 1))
		else:
			frac = st.battery
		if frac < 0.995:
			missing = true
		if frac <= REFILL_BELOW:
			worth = true
	if family == "human" and grenades < 3:
		missing = true
	if not missing:
		return "full"
	if not worth:
		return "low"
	for st in weapons:
		if st.family != family:
			continue
		if Weapons.uses_mag(st):
			st.ammo = st.mag
			st.reserve = st.max_reserve
		else:
			st.battery = 1.0
	if family == "human":
		grenades = maxi(grenades, 3)
	return "refilled"


func on_wave_cleared() -> void:
	var heal := int(Difficulty.v("wave_heal"))
	health = minf(max_health, health + heal)
	grenades = mini(grenades + 1, max_grenades)
	for st in weapons:
		if Weapons.uses_mag(st):
			st.reserve = mini(st.reserve + int(ceil(st.max_reserve * 0.2)), st.max_reserve)
	notify("WAVE CLEARED  +%d HEALTH  +1 FRAG  +AMMO" % heal)


func _die() -> void:
	alive = false
	Gamepad.rumble(0.8, 1.0, 0.6)
	died.emit()
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(head, "position:y", 0.35, 0.8).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	tw.tween_property(head, "rotation:z", 0.6, 0.8)
	tw.tween_property(viewmodel, "position:y", -0.8, 0.5)


## Campaign respawn: back on its feet with full health and shields, the death
## tweens undone (campaign.gd moves it to an outpost).
func revive() -> void:
	alive = true
	health = max_health
	shield = max_shield
	shield_delay = 0.0
	shield_charging = false
	knock = Vector3.ZERO
	velocity = Vector3.ZERO
	damage_dirs.clear()
	reloading = 0.0
	head.position.y = capsule.height - 0.18
	head.rotation.z = 0.0


## Every weapon full, grenades and med-injectors topped up (a campaign outpost
## visit, fast travel).
func restock_all() -> void:
	for st in weapons:
		if Weapons.uses_mag(st):
			st.ammo = st.mag
			st.reserve = st.max_reserve
		else:
			st.battery = 1.0
	grenades = maxi(grenades, max_grenades)
	injectors = max_injectors
