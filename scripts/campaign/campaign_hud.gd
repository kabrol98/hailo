extends Control
## The campaign's HUD layer, drawn over hud.gd (design doc "HUD"): the compass
## under the shield and health bars with the clock beside it, objective and
## outpost markers on it, the interaction prompt, intel radio lines and the
## fast-travel / respawn fade. The objective tracker lives in hud.gd's top-left
## panel (it's the wave readout during holdouts).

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
	"intel": Color(0.95, 0.95, 0.9), "outpost": Color(0.45, 1.0, 0.55),
	# world events (events.gd alerts())
	"alert": Color(1.0, 0.25, 0.2), "fallen": Color(1.0, 0.35, 0.3), "hunt": Color(1.0, 0.7, 0.2),
}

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
	if campaign.get("events") != null:
		for a in campaign.events.alerts():
			_alert(a, pp, h, cx, y)
	# clock beside the compass
	_text(Vector2(cx + COMPASS_W * 0.5 + 26, y + 19), campaign.clock.text(), 15, C_DIM)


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


func _draw_radio() -> void:
	if campaign.radio.is_empty():
		return
	var line: Array = campaign.radio[0]
	var y := size.y * 0.84
	var a := clampf(campaign.radio_t, 0.0, 1.0)
	var w := minf(size.x * 0.7, 900.0)
	draw_rect(Rect2(size.x * 0.5 - w * 0.5, y - 44, w, 64), Color(0.02, 0.05, 0.03, 0.6 * a))
	if str(line[0]) != "":
		_text(Vector2(0, y - 18), "RADIO  ·  " + str(line[0]).to_upper(), 14, Color(C_ACCENT.r, C_ACCENT.g, C_ACCENT.b, a), HORIZONTAL_ALIGNMENT_CENTER, size.x)
	_text(Vector2(0, y + 6), str(line[1]), 19, Color(C_TEXT.r, C_TEXT.g, C_TEXT.b, a), HORIZONTAL_ALIGNMENT_CENTER, size.x)
