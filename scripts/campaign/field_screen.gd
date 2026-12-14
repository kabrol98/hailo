extends Control
## Shared paused campaign screens. Lay out in design units, then rasterize
## text at the actual display size, independently of the 3D render scale.
const INK := Color("07141d")
const PANEL := Color("102630")
const LINE := Color("30505b")
const TEXT := Color("edf8fa")
const MUTED := Color("a3bcc4")
const CYAN := Color("7ce6db")
const GOLD := Color("ffcb73")
const PINK := Color("ff95c1")
const EXTENT := Vector2(1200, 760)

var ui: Control
var campaign: Node
var frame := Control.new()
var u := 1.0


func _ready() -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	add_child(frame)
	resized.connect(_layout)


func _layout() -> void:
	if not visible or campaign == null or size.x < 1 or size.y < 1:
		return
	u = minf(size.x / (EXTENT.x + 60), size.y / (EXTENT.y + 52))
	frame.size = (EXTENT * u).round()
	frame.position = ((size - frame.size) * 0.5).round()
	_build()
	queue_redraw()


func _build() -> void:
	pass


func _clear(parent: Node) -> void:
	for child in parent.get_children():
		parent.remove_child(child)
		child.queue_free()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.009, 0.032, 0.05, 0.94))
	draw_rect(frame.get_rect(), INK)
	draw_rect(frame.get_rect(), LINE, false, maxf(1, u))
	draw_line(frame.position, frame.position + Vector2(110 * u, 0), CYAN, 3 * u)


func _place(item: Control, x: float, y: float, w: float, h: float) -> void:
	item.position = (Vector2(x, y) * u).round()
	item.size = (Vector2(w, h) * u).round()


func _label(parent: Control, title: String, x: float, y: float, w: float, h: float,
		font_size: int, color := TEXT, align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.text = title
	l.mouse_filter = MOUSE_FILTER_IGNORE
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.horizontal_alignment = align
	l.clip_text = true
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.add_theme_font_size_override("font_size", maxi(9, roundi(font_size * u)))
	l.add_theme_color_override("font_color", color)
	parent.add_child(l)
	_place(l, x, y, w, h)
	return l


func _box(parent: Control, x: float, y: float, w: float, h: float, color: Color) -> ColorRect:
	var bg := ColorRect.new()
	bg.mouse_filter = MOUSE_FILTER_IGNORE
	bg.color = color
	parent.add_child(bg)
	_place(bg, x, y, w, h)
	return bg


func _style(bg: Color, edge: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = edge
	s.set_border_width_all(maxi(1, roundi(u)))
	s.set_corner_radius_all(roundi(u * 4))
	return s


func _button(parent: Control, title: String, cb: Callable, w: float, h: float,
		primary := false, disabled := false, font_size := 16) -> Button:
	var b := Button.new()
	b.text = title
	b.clip_text = true
	b.custom_minimum_size = (Vector2(w, h) * u).round()
	b.size = b.custom_minimum_size
	b.add_theme_font_size_override("font_size", maxi(9, roundi(font_size * u)))
	b.add_theme_stylebox_override("normal", _style(CYAN if primary else PANEL, CYAN if primary else LINE))
	b.add_theme_stylebox_override("hover", _style(Color("a2f5ea") if primary else Color("193c47"), CYAN))
	b.add_theme_stylebox_override("disabled", _style(Color("0b1d27"), Color("19333e")))
	b.add_theme_stylebox_override("focus", _style(Color.TRANSPARENT, GOLD))
	b.add_theme_color_override("font_color", INK if primary else TEXT)
	b.add_theme_color_override("font_hover_color", INK if primary else CYAN)
	b.add_theme_color_override("font_focus_color", INK if primary else GOLD)
	b.disabled = disabled
	if disabled:
		b.focus_mode = FOCUS_NONE
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


func _scroll(x: float, y: float, w: float, h: float) -> VBoxContainer:
	var sc := ScrollContainer.new()
	sc.follow_focus = true
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	frame.add_child(sc)
	_place(sc, x, y, w, h)
	var rows := VBoxContainer.new()
	rows.size_flags_horizontal = SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", roundi(u * 7))
	sc.add_child(rows)
	return rows
