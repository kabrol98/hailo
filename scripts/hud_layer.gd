extends Control
## Shared coordinate system for the two in-game layers. Keep menus on their
## own canvas, and rasterize glyphs in viewport pixels even on a 4K display.
const C_TEXT := Color(0.92, 0.97, 1.0)
var font: Font


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	font = ThemeDB.fallback_font
	get_viewport().size_changed.connect(_fit)
	_fit()


func _fit() -> void:
	var pixels := get_viewport_rect().size
	scale = Vector2.ONE * clampf(minf(pixels.x / 1680, pixels.y / 960), 0.7, 2.5)
	size = pixels / scale


func _text(pos: Vector2, t: String, sz := 18, col := C_TEXT, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	var at := (pos * scale).round()
	var fs := maxi(9, roundi(sz * scale.y))
	var w := width * scale.x if width > 0 else -1.0
	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE / scale)
	draw_string(font, at + Vector2(2, 2), t, align, w, fs, Color(0, 0, 0, col.a * 0.6))
	draw_string(font, at, t, align, w, fs, col)
	draw_set_transform(Vector2.ZERO)
