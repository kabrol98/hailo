extends "res://scripts/hud_layer.gd"
## A cutscene's black bars, captions, title cards and skip hint.

const Gamepad = preload("res://scripts/gamepad.gd")
const C_NAME := Color(1.0, 0.72, 0.32)
const BAR := 0.115   # of the height, each
const HINT_TIME := 4.0

## How the script's speakers are credited.
const NAMES := {"COMMAND": "DIRECTOR RENN", "OKAFOR": "SGT. OKAFOR"}

var scene: Node


func _draw() -> void:
	if scene.fade > 0.001:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, scene.fade))
	var bar := size.y * BAR
	if scene.bars:
		draw_rect(Rect2(0, 0, size.x, bar), Color.BLACK)
		draw_rect(Rect2(0, size.y - bar, size.x, bar), Color.BLACK)
	if scene.card != "":
		_text(Vector2(0, size.y * 0.52), scene.card, 30, C_TEXT, HORIZONTAL_ALIGNMENT_CENTER, size.x)
	if not scene.voice.lines.is_empty():
		var line: Array = scene.voice.lines[0]
		var who: String = NAMES.get(str(line[0]), str(line[0]))
		_text(Vector2(0, size.y - bar + 32), who, 14, C_NAME, HORIZONTAL_ALIGNMENT_CENTER, size.x)
		_text(Vector2(0, size.y - bar + 62), str(line[1]), 21, C_TEXT, HORIZONTAL_ALIGNMENT_CENTER, size.x)
	var a := clampf(HINT_TIME - scene.t, 0.0, 1.0)
	if scene.hold > 0.0:
		a = 1.0
	if a > 0.0:
		var at := Vector2(size.x - 190, bar * 0.5 + 6)
		_text(at, "Hold %s to skip" % ("X" if Gamepad.active else "E"), 15, Color(C_TEXT, 0.75 * a))
		draw_rect(Rect2(at + Vector2(0, 10), Vector2(120 * clampf(scene.hold / scene.SKIP_HOLD, 0.0, 1.0), 2)), C_NAME)
