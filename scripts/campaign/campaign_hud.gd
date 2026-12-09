extends Control
## The campaign's HUD layer, drawn over hud.gd (design doc "HUD"): the compass
## under the shield and health bars with the clock beside it, objective and
## outpost markers on it, the interaction prompt, intel radio lines, the boss
## bar during an apex fight and the fast-travel / respawn fade. The objective
## tracker lives in hud.gd's top-left panel (it's the wave readout during
## holdouts).

const Gamepad = preload("res://scripts/gamepad.gd")

const C_TEXT := Color(0.9, 0.97, 0.88)
const C_DIM := Color(0.75, 0.85, 0.72, 0.75)
const C_ACCENT := Color(1.0, 0.75, 0.25)
const C_TRACK := Color(1.0, 0.85, 0.3)
const COMPASS_W := 520.0
const COMPASS_FOV := PI * 0.75   # half the strip's span each side: 135 deg in all
const MARKER_RANGE := 260.0

## Marker colours by objective kind.
const KIND_COLORS := {
	"hive": Color(1.0, 0.3, 0.6), "holdout": Color(1.0, 0.6, 0.2), "uplink": Color(0.35, 0.85, 1.0),
	"nest": Color(1.0, 0.45, 0.3), "pod": Color(0.6, 1.0, 0.3), "cache": Color(1.0, 0.8, 0.35),
	"intel": Color(0.95, 0.95, 0.9), "outpost": Color(0.45, 1.0, 0.55), "case": Color(1.0, 0.85, 0.3),
	"apex": Color(1.0, 0.2, 0.25), "sabotage": Color(1.0, 0.5, 0.15), "escort": Color(0.45, 0.95, 0.85),
	# world events (events.gd alerts())
	"alert": Color(1.0, 0.25, 0.2), "fallen": Color(1.0, 0.35, 0.3), "hunt": Color(1.0, 0.7, 0.2),
}
const C_BOSS := Color(0.95, 0.22, 0.4)
const C_BOSS_ARMOUR := Color(0.62, 0.6, 0.56)
const BOSS_BAR_W := 560.0

var campaign: Node
var player: Node3D
var main: Node
var font: Font


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	font = ThemeDB.fallback_font


func _process(_delta: float) -> void:
	size = get_viewport_rect().size
	queue_redraw()


func _text(pos: Vector2, t: String, sz := 16, col := C_TEXT, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	draw_string(font, pos + Vector2(2, 2), t, align, width, sz, Color(0, 0, 0, col.a * 0.6))
	draw_string(font, pos, t, align, width, sz, col)


func _draw() -> void:
	if campaign == null or player == null or not main.game_started:
		return
	if main.state != "map":
		_draw_compass()
		_draw_prompt()
		_draw_radio()
		_draw_economy()
		_draw_marked()
		_draw_boss_bar()
	if campaign.fade > 0.001:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, campaign.fade))


## The player's heading, radians clockwise from north (-z).
func heading() -> float:
	var f: Vector3 = -player.global_transform.basis.z
	return atan2(f.x, -f.z)


static func bearing(from: Vector3, to: Vector3) -> float:
	return atan2(to.x - from.x, -(to.z - from.z))


func _draw_compass() -> void:
	var cx := size.x * 0.5
	var y := 86.0
	var x0 := cx - COMPASS_W * 0.5
	draw_rect(Rect2(x0, y, COMPASS_W, 26), Color(0.02, 0.05, 0.03, 0.5))
	draw_rect(Rect2(x0, y, COMPASS_W, 26), Color(0.6, 0.8, 0.5, 0.2), false, 1.0)
	var h := heading()
	# ticks every 15 degrees, letters on the cardinals
	for i in 24:
		var a := TAU * i / 24.0
		var dx := wrapf(a - h, -PI, PI)
		if absf(dx) > COMPASS_FOV * 0.5:
			continue
		var px := cx + dx / (COMPASS_FOV * 0.5) * COMPASS_W * 0.5
		if i % 6 == 0:
			_text(Vector2(px - 20, y + 19), ["N", "E", "S", "W"][int(i / 6.0)], 16, C_ACCENT if i == 0 else C_TEXT, HORIZONTAL_ALIGNMENT_CENTER, 40)
		else:
			draw_line(Vector2(px, y + 4), Vector2(px, y + (10 if i % 3 == 0 else 7)), Color(0.8, 0.9, 0.75, 0.5), 1.0)
	draw_line(Vector2(cx, y - 3), Vector2(cx, y + 2), C_ACCENT, 2.0)
	var pp := player.global_position
	for o in campaign.outposts:
		if o.captured:
			_marker(o.at, "outpost", false, pp, h, cx, y)
	for o in campaign.objectives:
		if o.revealed and not o.is_complete():
			_marker(o.center, o.kind, o == campaign.tracked, pp, h, cx, y)
	# the tracked sabotage's structures still to charge
	if campaign.tracked != null and campaign.tracked.has_method("markers"):
		for at in campaign.tracked.markers():
			_marker(at, campaign.tracked.kind, false, pp, h, cx, y)
	if not campaign.death_case.is_empty():
		_marker(campaign.death_case.position, "case", false, pp, h, cx, y)
	if campaign.get("events") != null:
		for a in campaign.events.alerts():
			_alert(a, pp, h, cx, y)
	# clock beside the compass
	_text(Vector2(cx + COMPASS_W * 0.5 + 26, y + 19), campaign.clock.text(), 15, C_DIM)
	if campaign.get("hazards") != null and campaign.hazards.has_method("storm_text") and campaign.hazards.storm_text() != "":
		_text(Vector2(cx + COMPASS_W * 0.5 + 26, y + 38), campaign.hazards.storm_text(), 14, Color(1.0, 0.78, 0.45))
	_draw_hazard(x0, y)


## The zone hazard's state left of the compass (Frost: COLD / WARM /
## BLIZZARD, with a snowflake or a flame mark).
func _draw_hazard(x0: float, y: float) -> void:
	if campaign.get("hazards") == null or not campaign.hazards.has_method("status"):
		return
	var st: Array = campaign.hazards.status()
	if st.is_empty():
		return
	var t: String = st[0]
	var col: Color = st[1]
	var tw := font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
	var right := x0 - 26.0
	_text(Vector2(right - tw, y + 19), t, 15, col)
	var c := Vector2(right - tw - 16, y + 13)
	if t.contains("COLD"):
		for i in 3:
			var a := PI * i / 3.0
			var d := Vector2(cos(a), sin(a)) * 7.0
			draw_line(c - d, c + d, col, 2.0, true)
	else:
		draw_colored_polygon(PackedVector2Array([c + Vector2(0, -8), c + Vector2(5, 3), c + Vector2(0, 7), c + Vector2(-5, 3)]), col)


func _marker(at: Vector3, kind: String, is_tracked: bool, pp: Vector3, h: float, cx: float, y: float) -> void:
	var d := Vector2(at.x - pp.x, at.z - pp.z).length()
	if d > MARKER_RANGE and not is_tracked:
		return
	var dx := wrapf(bearing(pp, at) - h, -PI, PI)
	var edge := absf(dx) > COMPASS_FOV * 0.5
	if edge and not is_tracked:
		return
	dx = clampf(dx, -COMPASS_FOV * 0.5, COMPASS_FOV * 0.5)
	var px := cx + dx / (COMPASS_FOV * 0.5) * COMPASS_W * 0.5
	var col: Color = KIND_COLORS.get(kind, C_TEXT)
	var c := Vector2(px, y + 13)
	if kind == "outpost":
		draw_rect(Rect2(c - Vector2(4, 4), Vector2(8, 8)), Color(col.r, col.g, col.b, 0.8))
	else:
		draw_colored_polygon(PackedVector2Array([c + Vector2(0, -6), c + Vector2(6, 0), c + Vector2(0, 6), c + Vector2(-6, 0)]), col)
	if is_tracked:
		draw_arc(c, 10.0, 0, TAU, 20, C_TRACK, 2.0, true)
		_text(Vector2(px - 40, y + 44), "%d m" % int(d), 14, C_TRACK, HORIZONTAL_ALIGNMENT_CENTER, 80)


## A world event on the compass (events.gd alerts()): pulsing ones (a
## counterattack, the First Night, a fresh pod) show at any range, clamped to
## the strip's edge, with their countdown under them.
func _alert(a: Dictionary, pp: Vector3, h: float, cx: float, y: float) -> void:
	var at: Vector3 = a.at
	var d := Vector2(at.x - pp.x, at.z - pp.z).length()
	var pulse: bool = a.get("pulse", false)
	if d > MARKER_RANGE and not pulse:
		return
	var dx := wrapf(bearing(pp, at) - h, -PI, PI)
	if absf(dx) > COMPASS_FOV * 0.5 and not pulse:
		return
	dx = clampf(dx, -COMPASS_FOV * 0.5, COMPASS_FOV * 0.5)
	var c := Vector2(cx + dx / (COMPASS_FOV * 0.5) * COMPASS_W * 0.5, y + 13)
	var col: Color = KIND_COLORS.get(str(a.kind), C_ACCENT)
	var s := 1.0
	if pulse:
		var beat := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.008)
		s = 1.0 + 0.35 * beat
		draw_arc(c, 9.0 + 6.0 * beat, 0, TAU, 20, Color(col.r, col.g, col.b, 0.9 - 0.6 * beat), 2.0, true)
	draw_colored_polygon(PackedVector2Array([c + Vector2(0, -7) * s, c + Vector2(6, 5) * s, c + Vector2(-6, 5) * s]), col)
	if pulse:
		_text(Vector2(c.x - 50, y + 44), "%s  %d m" % [str(a.get("text", "")), int(d)], 13, col, HORIZONTAL_ALIGNMENT_CENTER, 100)


func _draw_prompt() -> void:
	var t: String = campaign.current_prompt()
	if t == "":
		return
	var y := size.y * 0.68
	var tw := font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 19).x
	var r := Rect2(size.x * 0.5 - tw * 0.5 - 18, y - 26, tw + 36, 44)
	draw_rect(r, Color(0.02, 0.05, 0.03, 0.6))
	if campaign.prompt_fill > 0.0:
		draw_rect(Rect2(r.position + Vector2(0, r.size.y - 4), Vector2(r.size.x * campaign.prompt_fill, 4)), C_ACCENT)
	_text(Vector2(0, y), t, 19, C_TEXT, HORIZONTAL_ALIGNMENT_CENTER, size.x)


## The apex whose fight is running, or null.
func boss_fight() -> Node:
	for o in campaign.objectives:
		if o.kind == "apex" and o.fighting():
			return o
	return null


## Bottom centre while an apex fight runs: the boss's name, its health with
## markers where its phases start, and what to do about it (grey and
## "ARMOURED" while its weak points stand).
func _draw_boss_bar() -> void:
	var o := boss_fight()
	if o == null:
		return
	var boss: Node = o.boss
	var w := minf(BOSS_BAR_W, size.x - 40.0)
	var x0 := (size.x - w) * 0.5
	var y := size.y - 64.0
	var armour: bool = boss.armoured()
	_text(Vector2(0, y - 12), str(boss.boss_name), 18, C_TEXT, HORIZONTAL_ALIGNMENT_CENTER, size.x)
	draw_rect(Rect2(x0 - 2, y - 2, w + 4, 18), Color(0.02, 0.03, 0.03, 0.7))
	var f: float = boss.health_frac()
	draw_rect(Rect2(x0, y, w * f, 14), C_BOSS_ARMOUR if armour else C_BOSS)
	if armour:
		# plate segments over the bar while the armour holds
		for i in range(1, 12):
			var px := x0 + w * i / 12.0
			if px < x0 + w * f:
				draw_line(Vector2(px, y), Vector2(px, y + 14), Color(0.1, 0.1, 0.1, 0.6), 2.0)
	for m in (boss.phase_marks() if boss.has_method("phase_marks") else boss.PHASES):
		var px := x0 + w * float(m)
		var passed := f <= float(m)
		draw_line(Vector2(px, y - 5), Vector2(px, y + 19), C_ACCENT if not passed else Color(C_ACCENT.r, C_ACCENT.g, C_ACCENT.b, 0.35), 2.0)
		_text(Vector2(px - 20, y + 32), "%d%%" % int(float(m) * 100.0), 12, C_DIM, HORIZONTAL_ALIGNMENT_CENTER, 40)
	draw_rect(Rect2(x0 - 2, y - 2, w + 4, 18), Color(0.8, 0.85, 0.75, 0.35), false, 1.0)
	var st: String = boss.status_text()
	if st != "":
		_text(Vector2(0, y + 48), st, 14, C_ACCENT if armour else C_TEXT, HORIZONTAL_ALIGNMENT_CENTER, size.x)


func _draw_radio() -> void:
	if campaign.radio.is_empty():
		return
	var line: Array = campaign.radio[0]
	var a := clampf(campaign.radio_t, 0.0, 1.0)
	# between the radar and the weapon panel (each ~400 px from its edge);
	# long lines wrap instead of running under the weapon panel
	var w := clampf(size.x - 820.0, 420.0, 900.0)
	var rows := _wrap(str(line[1]), 19, w - 40.0)
	var bottom := size.y * 0.84 + 20.0
	var top := bottom - 40.0 - 24.0 * rows.size()
	draw_rect(Rect2(size.x * 0.5 - w * 0.5, top, w, bottom - top), Color(0.02, 0.05, 0.03, 0.6 * a))
	if str(line[0]) != "":
		_text(Vector2(0, top + 26), "RADIO  ·  " + str(line[0]).to_upper(), 14, Color(C_ACCENT.r, C_ACCENT.g, C_ACCENT.b, a), HORIZONTAL_ALIGNMENT_CENTER, size.x)
	for i in rows.size():
		_text(Vector2(0, top + 50 + 24 * i), rows[i], 19, Color(C_TEXT.r, C_TEXT.g, C_TEXT.b, a), HORIZONTAL_ALIGNMENT_CENTER, size.x)


## `t` split into lines no wider than `width` at font size `sz`.
func _wrap(t: String, sz: int, width: float) -> PackedStringArray:
	var out := PackedStringArray()
	var cur := ""
	for word in t.split(" ", false):
		var next := word if cur == "" else cur + " " + word
		if cur != "" and font.get_string_size(next, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x > width:
			out.append(cur)
			cur = word
		else:
			cur = next
	if cur != "":
		out.append(cur)
	return out


## Salvage (carried and banked) and cores above the weapon panel, then the
## gadget and med-injectors (design doc HUD "Salvage").
func _draw_economy() -> void:
	var x := size.x - 380.0
	var y := size.y - 244.0 - (60.0 if player.weapons.size() > 1 else 0.0)
	var carried: int = campaign.salvage_carried
	var t := "SALVAGE  %d%s   CORES  %d" % [campaign.salvage_banked, ("  +%d" % carried) if carried > 0 else "", campaign.cores]
	_text(Vector2(x + 4, y), t, 15, C_ACCENT)
	var bits: Array = []
	var g: String = campaign.gadgets.hud_text()
	if g != "":
		bits.append("%s [%s]" % [g, "D-pad right" if Gamepad.active else "Z"])
	if player.max_injectors > 0:
		bits.append("INJECTOR %d/%d [%s]" % [player.injectors, player.max_injectors, "D-pad left" if Gamepad.active else "H"])
	if not bits.is_empty():
		_text(Vector2(x + 4, y - 20), "   ".join(PackedStringArray(bits)), 14, C_DIM)


## Enemies the motion sensor marked: a red bracket on screen, through walls.
func _draw_marked() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var now := Time.get_ticks_msec() / 1000.0
	for e in get_tree().get_nodes_in_group("enemy"):
		if not is_instance_valid(e) or float(e.get_meta(&"marked_until", -1.0)) <= now:
			continue
		var p: Vector3 = (e as Node3D).global_position + Vector3.UP * float(e.height) * 0.6
		if cam.is_position_behind(p):
			continue
		var sp := cam.unproject_position(p)
		var r := clampf(600.0 / maxf(cam.global_position.distance_to(p), 1.0), 6.0, 26.0)
		var col := Color(1.0, 0.25, 0.2, 0.85)
		for corner in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			var c: Vector2 = sp + corner * r
			draw_line(c, c - Vector2(corner.x * r * 0.5, 0), col, 2.0)
			draw_line(c, c - Vector2(0, corner.y * r * 0.5), col, 2.0)
