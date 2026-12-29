extends "res://scripts/hud_layer.gd"
## All HUD + menu drawing, done immediate-mode in _draw().

const Weapons = preload("res://scripts/weapons.gd")
const WeaponIcons = preload("res://scripts/weapon_icons.gd")
const Gamepad = preload("res://scripts/gamepad.gd")
const Gadgets = preload("res://scripts/campaign/gadgets.gd")

var player: Node3D
var waves: Node
var main: Node
## campaign.gd in a campaign zone, else null.
var campaign: Node
var banner := ""
var banner_sub := ""
var banner_t := 0.0
var _last_shield := 100.0
var _shield_flash := 0.0
var _wave_stats := OS.get_cmdline_user_args().has("--wave-stats")

const C_DIM := Color(0.76, 0.86, 0.91, 0.92)
const C_SHIELD := Color(0.35, 0.85, 1.0)
const C_HEALTH := Color(0.48, 0.94, 0.71)
const C_WARN := Color(1.0, 0.3, 0.2)
const C_ACCENT := Color(1.0, 0.72, 0.32)
const C_HEAD := Color(1.0, 0.85, 0.2)


func _ready() -> void:
	super()
	add_child(WeaponIcons.new())


func show_banner(t: String, sub := "", dur := 3.0) -> void:
	banner = t
	banner_sub = sub
	banner_t = dur


func _process(delta: float) -> void:
	banner_t = maxf(banner_t - delta, 0.0)
	_shield_flash = maxf(_shield_flash - delta, 0.0)
	if player != null and player.shield < _last_shield - 0.5:
		_shield_flash = 0.25
	if player != null:
		_last_shield = player.shield
	_redraw()


func _ctext(y: float, t: String, sz := 18, col := C_TEXT) -> void:
	_text(Vector2(0, y), t, sz, col, HORIZONTAL_ALIGNMENT_CENTER, size.x)


func _draw() -> void:
	if player == null or not main.game_started:
		return
	_draw_vignette()
	if player.alive:
		_draw_crosshair()
		_draw_contacts()
		_draw_damage_dirs()
	_draw_bars()
	_draw_weapon()
	_draw_pickup_prompt()
	_draw_wave_info()
	_draw_radar()
	if banner_t > 0.0:
		_announcement()
	if player.msg_t > 0.0:
		var alpha := clampf(player.msg_t * 2.0, 0.0, 1.0)
		var w := minf(font.get_string_size(player.msg, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x + 32, size.x - 48)
		draw_rect(Rect2(24, 120, w, 34), Color(0.01, 0.028, 0.046, alpha * 0.8))
		draw_rect(Rect2(24, 120, 3, 34), Color(C_SHIELD, alpha))
		_text(Vector2(38, 142), player.msg, 15, Color(C_TEXT, alpha))
	if _wave_stats and campaign == null and waves.in_wave:
		_draw_wave_stats()
	elif main.settings.get_v("show_fps"):
		_text(Vector2(size.x - 120, 30), "%d FPS" % Engine.get_frames_per_second(), 16, C_DIM)


## The wave total includes queued reinforcements. For a playtest, show the
## actual crowd as well. Fixed-step bot recordings have no live FPS readout.
func _draw_wave_stats() -> void:
	var enemies := get_tree().get_nodes_in_group("enemy")
	var count := 0
	for enemy in enemies:
		if enemy.type == "stalker":
			count += 1
	var live := enemies.size()
	var slots: int = waves.max_alive
	var r := Rect2(size.x - 284, 20 if size.x >= 1040 else 68, 260, 92)
	_panel(r)
	var p := r.position + Vector2(14, 31)
	_text(p, "%d / %d ACTIVE" % [live, slots], 20, C_TEXT)
	if not main.autotest:
		_text(p, "%d FPS" % Engine.get_frames_per_second(), 17, C_SHIELD, HORIZONTAL_ALIGNMENT_RIGHT, 232)
	var step := 232.0 / slots
	for i in slots:
		var col := C_ACCENT if i < count else C_SHIELD if i < live else Color(0.7, 0.83, 0.9, 0.2)
		draw_rect(Rect2(p + Vector2(i * step, 11), Vector2(step - 2.0, 9.0)), col)
	_text(p + Vector2(0, 46), "Stalkers  %d" % count, 16, C_ACCENT)
	_text(p + Vector2(0, 46), "Others  %d" % (live - count), 16, C_SHIELD, HORIZONTAL_ALIGNMENT_RIGHT, 232)


func _announcement() -> void:
	var a := clampf(banner_t * 1.6, 0.0, 1.0)
	var lines := banner_sub.split("\n", false)
	var w := font.get_string_size(banner, HORIZONTAL_ALIGNMENT_LEFT, -1, 27).x
	for line in lines:
		w = maxf(w, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x)
	w = minf(w + 48.0, size.x - 48)
	var p := Vector2((size.x - w) * 0.5, maxf(178, size.y * 0.2))
	draw_rect(Rect2(p, Vector2(w, 50 + 22 * lines.size())), Color(0.01, 0.027, 0.04, a * 0.77))
	draw_line(p, p + Vector2(w, 0), Color(C_ACCENT, a * 0.75), 1.5)
	_ctext(p.y + 34, banner, 27, Color(C_ACCENT, a))
	for i in lines.size():
		_ctext(p.y + 57 + i * 22, lines[i], 16, Color(C_TEXT, a))


func _panel(r: Rect2, a := 0.55) -> void:
	var p := r.position
	var e := r.end
	var outline := PackedVector2Array([p, Vector2(e.x-14, p.y), Vector2(e.x, p.y+14),
		e, Vector2(p.x+10, e.y), Vector2(p.x, e.y-10), p])
	draw_colored_polygon(outline, Color(0.012, 0.044, 0.065, a + 0.12))
	draw_polyline(outline, Color(0.39, 0.83, 0.92, 0.32), 1.15, true)
	draw_line(p, p+Vector2(48, 0), C_SHIELD, 2.0)


func _draw_vignette() -> void:
	var hp: float = player.health / player.max_health
	var a := 0.0
	if hp < 0.5:
		a = (0.5 - hp) * 1.2 * (0.75 + 0.25 * sin(Time.get_ticks_msec() * 0.006))
	if not player.alive:
		a = 0.5
	if a <= 0.01:
		return
	var c := Color(0.6, 0.0, 0.0, a)
	var t := 90.0
	for i in 6:
		var k := float(i) / 6.0
		var cc := Color(c.r, c.g, c.b, c.a * (1.0 - k))
		var w := t * (1.0 - k) / 6.0 + 4.0
		var off := t * k
		draw_rect(Rect2(off, off, size.x - off * 2, w), cc)
		draw_rect(Rect2(off, size.y - off - w, size.x - off * 2, w), cc)
		draw_rect(Rect2(off, off, w, size.y - off * 2), cc)
		draw_rect(Rect2(size.x - off - w, off, w, size.y - off * 2), cc)


func _draw_crosshair() -> void:
	var c := size * 0.5
	var w: Dictionary = player.weapons[player.current]
	var spread: float = player.combat.current_spread(w)
	var gap := 6.0 + spread * 600.0
	var col := C_WARN if player.aim_enemy else Color(1, 1, 1, 0.85)
	if player.sprinting:
		col.a = 0.25
	var l := 9.0
	if player.aiming and w.id == "carbine" and player.viewmodel.vk9 != null:
		pass  # The front post is the reticle. Keep hit and score feedback below.
	elif w.family == "alien" or w.mode != "hitscan":
		draw_arc(c, gap + 4.0, 0, TAU, 28, col, 1.5, true)
		draw_circle(c, 1.8, col)
	else:
		draw_line(c + Vector2(gap, 0), c + Vector2(gap + l, 0), col, 2.0)
		draw_line(c - Vector2(gap, 0), c - Vector2(gap + l, 0), col, 2.0)
		draw_line(c + Vector2(0, gap), c + Vector2(0, gap + l), col, 2.0)
		draw_line(c - Vector2(0, gap), c - Vector2(0, gap + l), col, 2.0)
		draw_circle(c, 1.5, col)
	if player.hitmarker > 0.0:
		# white hit, red kill, gold and bigger for a headshot
		var hc := C_HEAD if player.hit_head else (C_WARN if player.hit_kill else Color(1, 1, 1))
		hc.a = clampf(player.hitmarker * 6.0, 0.0, 1.0)
		var s := 8.0 if player.hit_head else 7.0
		var o := 18.0 if player.hit_head else 14.0
		for d in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			draw_line(c + d * s, c + d * o, hc, 3.0 if player.hit_head else 2.5)
	if player.score_pop_t > 0.0:
		var pc := C_HEAD if player.score_pop_head else C_TEXT
		pc.a = clampf(player.score_pop_t * 3.0, 0.0, 0.9)
		var rise: float = (1.2 - player.score_pop_t) * 10.0
		_ctext(c.y + 46.0 - rise, ("HEADSHOT  +%d" if player.score_pop_head else "+%d") % player.score_pop, 16, pc)


func _local_dir(world_pos: Vector3) -> Vector2:
	var rel: Vector3 = world_pos - player.global_position
	var local: Vector3 = player.global_transform.basis.inverse() * rel
	return Vector2(local.x, local.z)


func _draw_damage_dirs() -> void:
	var c := size * 0.5
	for d in player.damage_dirs:
		var v := _local_dir(d.pos)
		if v.length() < 0.5:
			continue
		var ang := v.angle()
		var a: float = clampf(d.t, 0.0, 1.0)
		draw_arc(c, 110.0, ang - 0.32, ang + 0.32, 16, Color(1.0, 0.15, 0.1, a * 0.85), 7.0, true)


func _draw_bars() -> void:
	var w := 392.0
	var x := size.x * 0.5 - w * 0.5
	var y := 25.0
	# Narrow, tapered surround keeps the centre of the visor clear.
	var cap := PackedVector2Array([Vector2(x-29,y-6), Vector2(x+w+29,y-6),
		Vector2(x+w+8,y+31), Vector2(x-8,y+31)])
	draw_colored_polygon(cap, Color(0.01,0.035,0.065,0.77))
	draw_polyline(cap, Color(0.48,0.83,0.96,0.53),1.0,true)
	# shield: segmented
	var segs := 10
	var sf: float = player.shield / player.max_shield
	var sw := (w - (segs - 1) * 3.0) / segs
	for i in segs:
		var fill := clampf(sf * segs - i, 0.0, 1.0)
		var r := Rect2(x + i * (sw + 3.0), y, sw, 16)
		draw_rect(r, Color(0.2, 0.3, 0.35, 0.5))
		if fill > 0.0:
			var col := C_SHIELD
			if _shield_flash > 0.0:
				col = Color(1, 1, 1)
			elif player.shield_charging:
				col = C_SHIELD.lerp(Color(1, 1, 1), 0.3 + 0.3 * sin(Time.get_ticks_msec() * 0.02))
			var dx := r.size.x * fill
			draw_colored_polygon(PackedVector2Array([r.position+Vector2(4,0), r.position+Vector2(dx+4,0),
				r.position+Vector2(dx,16), r.position+Vector2(0,16)]), col)
			draw_line(r.position+Vector2(4,1),r.position+Vector2(dx+4,1),Color(1,1,1,0.65),1.5)
	if player.shield <= 0.0 and player.alive and fmod(Time.get_ticks_msec() * 0.001, 0.6) < 0.35:
		draw_rect(Rect2(x, y, w, 16), Color(1, 0.2, 0.15, 0.5), false, 2.0)
		_text(Vector2(x, y + 13), "SHIELDS DOWN", 14, C_WARN, HORIZONTAL_ALIGNMENT_CENTER, w)
	# health: blocks
	var hf: float = player.health / player.max_health
	var blocks := 10
	var bw := (w - (blocks - 1) * 4.0) / blocks
	for i in blocks:
		var fill := clampf(hf * blocks - i, 0.0, 1.0)
		var r := Rect2(x + i * (bw + 4.0), y + 21, bw, 4)
		draw_rect(r, Color(0.2, 0.3, 0.2, 0.5))
		if fill > 0.0:
			draw_rect(Rect2(r.position, Vector2(r.size.x * fill, r.size.y)), C_HEALTH if hf > 0.35 else C_WARN)


func _draw_icon(id: String, r: Rect2, col: Color) -> bool:
	var tex: Texture2D = WeaponIcons.icon(id)
	if tex == null:
		return false
	draw_texture_rect(tex, r, false, col)
	return true


## Ammo readout for a weapon state: magazine "12 / 60" or battery %, plus heat.
func _ammo_text(w: Dictionary) -> String:
	if Weapons.uses_mag(w):
		return "%d / %d" % [w.ammo, w.reserve]
	return "%d%%" % int(round(w.battery * 100.0))


func _draw_weapon() -> void:
	var w: Dictionary = player.weapons[player.current]
	var fam_col := C_ACCENT if w.family == "human" else Color(1.0, 0.45, 0.85)
	var r := Rect2(size.x - 380, size.y - 168, 350, 138)
	_panel(r)
	# current weapon: big icon, name, ammo
	var icon_r := Rect2(r.position + Vector2(10, 8), Vector2(176, 66))
	if not _draw_icon(w.id, icon_r, Color(1, 1, 1, 0.95)):
		_text(icon_r.position + Vector2(0, 40), w.short, 22, C_TEXT)
	_text(r.position + Vector2(12, 92), w.name, 15, fam_col)
	if Weapons.uses_mag(w):
		var col := C_TEXT if w.ammo > int(w.mag) / 4 else C_WARN
		_text(r.position + Vector2(196, 50), str(w.ammo), 40, col)
		_text(r.position + Vector2(196 + 26 * str(w.ammo).length(), 50), "/ %d" % w.reserve, 20, C_DIM)
		if player.reloading > 0.0:
			_text(r.position + Vector2(196, 74), "RELOADING", 13, C_DIM)
		elif w.ammo == 0 and w.reserve == 0:
			_text(r.position + Vector2(196, 74), "NO AMMO", 13, C_WARN)
	else:
		# battery bar
		var bar := Rect2(r.position + Vector2(196, 24), Vector2(140, 12))
		draw_rect(bar, Color(0.2, 0.25, 0.3, 0.6))
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * w.battery, bar.size.y)), fam_col if w.battery > 0.2 else C_WARN)
		_text(bar.position + Vector2(0, 30), "CHARGE %d%%" % int(round(w.battery * 100.0)), 15, C_TEXT if w.battery > 0.0 else C_WARN)
	if w.has("heat_per_shot"):
		var hb := Rect2(r.position + Vector2(196, 64), Vector2(140, 8))
		draw_rect(hb, Color(0.2, 0.25, 0.3, 0.6))
		draw_rect(Rect2(hb.position, Vector2(hb.size.x * w.heat, hb.size.y)), C_SHIELD.lerp(C_WARN, w.heat))
		if w.overheated > 0.0:
			_text(hb.position + Vector2(0, 22), "OVERHEATED", 13, C_WARN)
	if w.get("charge", 0.0) > 0.0 and w.has("charge_time"):
		var cf: float = clampf(w.charge / w.charge_time, 0.0, 1.0)
		var c := size * 0.5
		draw_arc(c, 22.0, -PI / 2, -PI / 2 + TAU * cf, 32, fam_col if cf < 1.0 else Color(1, 1, 1), 3.0, true)
	# grenades
	for i in player.max_grenades:
		var gc := C_HEALTH if i < player.grenades else Color(0.3, 0.35, 0.3, 0.6)
		draw_circle(r.position + Vector2(240 + i * 20, 118), 6, gc)
	# right-aligned up to the pips, so a longer name (INCENDIARY) doesn't run into them
	_text(r.position + Vector2(110, 123), "FRAG" if player.grenade_type == "frag" else str(player.grenade_type).to_upper(), 11, C_DIM,
		HORIZONTAL_ALIGNMENT_RIGHT, 118.0)
	# carried weapon: smaller, above
	if player.weapons.size() > 1:
		var o: Dictionary = player.weapons[1 - player.current]
		var r2 := Rect2(size.x - 380, size.y - 228, 350, 54)
		_panel(r2, 0.4)
		if not _draw_icon(o.id, Rect2(r2.position + Vector2(10, 4), Vector2(122, 46)), Color(1, 1, 1, 0.55)):
			_text(r2.position + Vector2(10, 32), o.short, 16, C_DIM)
		_text(r2.position + Vector2(142, 22), o.name, 13, C_DIM)
		_text(r2.position + Vector2(142, 42), _ammo_text(o), 15, C_DIM if not Weapons.is_empty(o) else C_WARN)
		var sw := "Y" if Gamepad.active else "Q"
		_text(r2.position + Vector2(312, 34), sw, 18, C_ACCENT)


## "Hold X to pick up ..." when standing at a weapon.
func _draw_pickup_prompt() -> void:
	var t = player.interact_target
	if t == null or not is_instance_valid(t) or t.state.is_empty():
		return
	var st: Dictionary = t.state
	var key := "Hold X" if Gamepad.active else "E"
	var verb := "Pick up" if player.weapons.size() < 2 else "Swap %s for" % player.weapons[player.current].short
	var line := "%s  ·  %s %s" % [key, verb, st.name]
	var y := size.y * 0.74
	var tw := font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
	var ir := Rect2(size.x * 0.5 - 60, y - 64, 120, 45)
	_panel(Rect2(size.x * 0.5 - tw * 0.5 - 18, y - 70, tw + 36, 104), 0.5)
	_draw_icon(st.id, ir, Color(1, 1, 1, 0.9))
	_ctext(y, line, 20, C_TEXT)
	_ctext(y + 22, _ammo_text(st) + ("" if st.family == "human" else "  ·  alien weapon, no reload"), 14, C_DIM)


func _draw_wave_info() -> void:
	var r := Rect2(24, 20, 260 if campaign == null else 360, 92)
	_panel(r)
	if waves.defense != null:
		var h: Node = waves.defense
		_text(r.position + Vector2(14, 30), h.title.to_upper(), 21, C_ACCENT, HORIZONTAL_ALIGNMENT_LEFT, 334)
		var status := "%d hostiles left" % waves.remaining() if waves.in_wave else "Incoming in %d s" % ceili(waves.intermission)
		_text(r.position + Vector2(14, 56), "Wave %d / %d   ·   %s" % [h.waves_done + 1, h.wave_count, status], 16, C_TEXT)
	elif waves.in_wave:
		_text(r.position + Vector2(14, 32), "WAVE %d" % waves.wave, 28, C_ACCENT)
		_text(r.position + Vector2(14, 58), "Hostiles remaining: %d" % waves.remaining(), 16, C_TEXT)
	elif campaign != null:
		_draw_tracker(r)
	else:
		_text(r.position + Vector2(14, 32), "WAVE %d" % (waves.wave + 1), 28, C_DIM)
		_text(r.position + Vector2(14, 58), "Incoming in %d s" % ceili(maxf(waves.intermission, 0.0)), 16, C_TEXT)
	_text(r.position + Vector2(14, 82), "Score %d   ·   Kills %d" % [player.score, player.kills], 15, C_DIM)


## Campaign: the tracked objective and its next step, in the wave panel.
func _draw_tracker(r: Rect2) -> void:
	var o: Node = campaign.tracked
	if o == null or not is_instance_valid(o):
		_text(r.position + Vector2(14, 30), "NO OBJECTIVE", 22, C_DIM)
		_text(r.position + Vector2(14, 56), "Open the map (%s) to pick one" % ("Back" if Gamepad.active else "M"), 15, C_TEXT)
		return
	var at: Vector3 = o.nav_point()
	var d := Vector2(at.x - player.global_position.x, at.z - player.global_position.z).length()
	_text(r.position + Vector2(14, 30), o.title.to_upper(), 22, C_ACCENT, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 20)
	_text(r.position + Vector2(14, 56), "%s  ·  %d m" % [o.step_text(), int(d)], 15, C_TEXT, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 20)


func _draw_radar() -> void:
	var rad := 74.0
	var c := Vector2(24 + rad, size.y - 24 - rad)
	draw_circle(c, rad, Color(0.012, 0.044, 0.065, 0.6))
	draw_arc(c, rad, 0, TAU, 48, Color(0.39, 0.83, 0.92, 0.35), 1.5, true)
	draw_arc(c, rad * 0.5, 0, TAU, 32, Color(0.39, 0.83, 0.92, 0.15), 1.0, true)
	draw_line(c - Vector2(rad, 0), c + Vector2(rad, 0), Color(0.39, 0.83, 0.92, 0.12))
	draw_line(c - Vector2(0, rad), c + Vector2(0, rad), Color(0.39, 0.83, 0.92, 0.12))
	for i in 36:
		var dir := Vector2.from_angle(i * TAU / 36)
		draw_line(c + dir*(rad-3), c + dir*(rad-(11 if i%9 == 0 else 6)), Color(0.56,0.9,1,0.7),1.4,true)
	draw_arc(c, rad+2, -PI*0.75, -PI*0.25, 32, C_SHIELD, 2.0, true)
	var rng := 35.0
	for e in get_tree().get_nodes_in_group("enemy"):
		if e.aware and e.awareness != "combat" and not Gadgets.is_marked(e):
			continue   # campaign: only enemies fighting you (or marked by the motion sensor) show up
		var v := _local_dir((e as Node3D).global_position)
		var dist := v.length()
		var p := c + v / rng * rad
		if dist > rng:
			if waves.remaining() > 3 or e.aware:
				continue
			p = c + v.normalized() * rad  # last stragglers pinned to the radar edge
		var big: bool = e.type == "bulwark"
		draw_circle(p, 6.0 if big else 4.0, Color(1.0, 0.25, 0.2, 0.9))
	draw_colored_polygon(PackedVector2Array([c + Vector2(0, -7), c + Vector2(5, 5), c + Vector2(-5, 5)]), C_ACCENT)
	_text(Vector2(c.x - rad, c.y + rad + 18), "35 m", 12, C_DIM, HORIZONTAL_ALIGNMENT_CENTER, rad * 2)


# Scan at 10 Hz, then project the selected objects at display rate. The
# motion sensor is the only overlay that deliberately sees through cover.
var _scan_cd := 0.0
var _contacts: Array[Node3D] = []
var _cache: Node3D


func _physics_process(delta: float) -> void:
	if not visible or not main.game_started or main.state != "playing" or not player.alive:
		return
	_scan_cd -= delta
	if _scan_cd > 0:
		return
	_scan_cd = 0.1
	_contacts.clear()
	_cache = null
	var cam: Camera3D = player.camera
	var eye := cam.global_position
	var space := cam.get_world_3d().direct_space_state
	var ray := PhysicsRayQueryParameters3D.create(eye, eye, 1)
	for e in get_tree().get_nodes_in_group("enemy"):
		if not e.alive or (not e.aware and e.elite == "") or e.hud_cue() == "":
			continue
		if e.awareness == "combat" and e.aware_t > 1.5 and e.elite == "":
			continue
		ray.to = e.global_position + Vector3.UP * e.height * 0.8
		if eye.distance_squared_to(ray.to) > 38 * 38 or not cam.is_position_in_frustum(ray.to):
			continue
		if space.intersect_ray(ray).is_empty():
			_contacts.append(e)
	var best := 12.0 * 12.0
	for box in get_tree().get_nodes_in_group("ammo_cache"):
		ray.to = box.global_position + Vector3.UP * 0.7
		var d := eye.distance_squared_to(ray.to)
		if d >= best or not cam.is_position_in_frustum(ray.to):
			continue
		if d > 9.0 and (-cam.global_basis.z).dot(eye.direction_to(ray.to)) < 0.965:
			continue
		if space.intersect_ray(ray).is_empty():
			best = d
			_cache = box


func _draw_contacts() -> void:
	var cam: Camera3D = player.camera
	var u := clampf(size.y / 960.0, 0.86, 2.0)
	var focused: Node3D
	var nearest := size.y * 0.085
	var ink := Color(0.01, 0.04, 0.06, 0.85)
	for e in _contacts:
		if not is_instance_valid(e) or e.hud_cue() == "":
			continue
		var top: Vector3 = e.global_position + Vector3.UP * e.height * (e.SPLIT_SCALE if e.minion else 1.0)
		if cam.is_position_behind(top):
			continue
		var at := cam.unproject_position(top) / scale - Vector2.DOWN * 14 * u
		if e.elite != "":
			var offset := (cam.unproject_position(top.lerp(e.global_position, 0.42)) / scale).distance_to(size * 0.5)
			if offset < nearest:
				nearest = offset
				focused = e
		var cue: String = e.hud_cue()
		if cue == "combat" or cue == "elite":
			var alpha := 1.0 if e.elite != "" else clampf((1.5 - e.aware_t) * 2, 0, 1)
			var points := PackedVector2Array([at - Vector2(7, 4) * u, at + Vector2.DOWN * 2 * u, at + Vector2(7, -4) * u])
			draw_polyline(points, Color(ink, alpha * 0.75), 4 * u, true)
			draw_polyline(points, Color(C_HEAD if e.elite != "" else C_WARN, alpha), 2 * u, true)
		else:
			var fill := 1.0 if cue == "search" else clampf(e.detect, 0, 1)
			draw_arc(at, 8 * u, PI * 1.12, PI * 1.88, 16, ink, 4 * u, true)
			draw_arc(at, 8 * u, PI * 1.12, PI * (1.12 + 0.76 * fill), 16, C_ACCENT if cue == "search" else C_TEXT, 2 * u, true)
	if is_instance_valid(focused):
		_readout(focused.elite_name(), C_HEAD, u)
	elif is_instance_valid(_cache) and player.interact_target == null and (campaign == null or campaign.current_prompt() == ""):
		var title := "Human ammo" if _cache.family == "human" else "Thorn ammo"
		var tint := C_SHIELD if _cache.family == "human" else Color("fa94db")
		_readout("%s    %d / %d" % [title, _cache.refills, _cache.max_refills], tint if _cache.refills > 0 else C_DIM, u)


func _readout(title: String, tint: Color, u: float) -> void:
	var fs := roundi(16 * u)
	var w := font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 42 * u
	var origin := Vector2((size.x - w) * 0.5, size.y * 0.61)
	_panel(Rect2(origin, Vector2(w, 34 * u)), 0.68)
	draw_rect(Rect2(origin + Vector2(10, 9) * u, Vector2(3, 16) * u), tint)
	_text(origin + Vector2(22, 23) * u, title, fs, tint)
