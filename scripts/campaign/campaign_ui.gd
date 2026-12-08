extends RefCounted
## Campaign screens for ui.gd (design doc "Menus" and "Map screen"):
##   - the Campaign menu from the home screen: Continue (zone, play time,
##     completion) and New campaign (pick a difficulty; asks before
##     overwriting a save);
##   - the map screen (M / View): the zone from above with outposts,
##     objectives ("?" until revealed), the tracked one and the player; a list
##     of fast-travel points and one of objectives to track, so a controller
##     drives it with the D-pad.
## The map image is drawn from the terrain heights, trails and water once,
## the first time the map opens (render_map()), so it works headless too.

const Save = preload("res://scripts/campaign/save.gd")
const Difficulty = preload("res://scripts/difficulty.gd")
const CampaignHud = preload("res://scripts/campaign/campaign_hud.gd")

var ui: Control
var main: Node
var menu_summary: Label
var menu_continue: Button
var menu_new_box: VBoxContainer
var menu_warn: Label
var menu_diff := "normal"
var menu_diff_buttons := {}
var map_view: Control
var map_travel: VBoxContainer
var map_objs: VBoxContainer
var map_status: Label


func _init(u: Control) -> void:
	ui = u
	main = u.main


# ---------------------------------------------------------------- menu

func build_menu() -> Control:
	var r: Array = ui._center_panel(Vector2(640, 0))
	var vb: VBoxContainer = r[1]
	vb.add_child(ui._label("CAMPAIGN", 40, ui.ACCENT))
	vb.add_child(ui._label("Retake the jungle hive by hive. Objectives stay cleared, outposts stay yours,\nand the day turns to night while you play.", 17, ui.DIM))
	menu_summary = ui._label("", 18, ui.TEXT)
	vb.add_child(menu_summary)
	menu_continue = ui._button("CONTINUE", func(): main.start_campaign(false, menu_diff))
	vb.add_child(menu_continue)
	vb.add_child(ui._button("NEW CAMPAIGN", _show_new))
	menu_new_box = VBoxContainer.new()
	menu_new_box.add_theme_constant_override("separation", 8)
	vb.add_child(menu_new_box)
	menu_new_box.add_child(ui._label("DIFFICULTY", 14, ui.DIM))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	menu_new_box.add_child(row)
	var group := ButtonGroup.new()
	for d in Difficulty.ORDER:
		var b := Button.new()
		b.text = str(d).to_upper()
		b.toggle_mode = true
		b.button_group = group
		b.custom_minimum_size = Vector2(130, 42)
		b.pressed.connect(func(): menu_diff = d)
		row.add_child(b)
		menu_diff_buttons[d] = b
	menu_warn = ui._label("This replaces your current campaign.", 16, Color(1.0, 0.45, 0.3))
	menu_new_box.add_child(menu_warn)
	menu_new_box.add_child(ui._button("START NEW CAMPAIGN", func(): main.start_campaign(true, menu_diff)))
	vb.add_child(ui._button("BACK", func(): ui.go_back()))
	return r[0]


func refresh_menu() -> void:
	var d := Save.read()
	menu_continue.visible = not d.is_empty()
	menu_summary.text = Save.summary(d) if not d.is_empty() else "No campaign yet."
	menu_new_box.visible = d.is_empty()
	menu_warn.visible = not d.is_empty()
	menu_diff = str(ui.settings.get_v("difficulty"))
	if menu_diff_buttons.has(menu_diff):
		menu_diff_buttons[menu_diff].button_pressed = true


func _show_new() -> void:
	menu_new_box.visible = true
	ui._focus_first.call_deferred(menu_new_box)


# ---------------------------------------------------------------- map

func build_map() -> Control:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	var dim := ColorRect.new()
	dim.color = Color(0.01, 0.03, 0.02, 0.96)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(dim)
	var hb := HBoxContainer.new()
	hb.set_anchors_preset(Control.PRESET_FULL_RECT)
	hb.offset_left = 40
	hb.offset_top = 30
	hb.offset_right = -40
	hb.offset_bottom = -30
	hb.add_theme_constant_override("separation", 24)
	root.add_child(hb)
	map_view = MapView.new()
	map_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	hb.add_child(map_view)
	var side := VBoxContainer.new()
	side.custom_minimum_size.x = 380
	side.add_theme_constant_override("separation", 8)
	hb.add_child(side)
	side.add_child(ui._label("MAP", 34, ui.ACCENT))
	map_status = ui._label("", 15, ui.DIM)
	map_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	side.add_child(map_status)
	side.add_child(ui._label("FAST TRAVEL", 14, ui.DIM))
	map_travel = VBoxContainer.new()
	side.add_child(map_travel)
	side.add_child(ui._label("TRACK AN OBJECTIVE", 14, ui.DIM))
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	side.add_child(sc)
	map_objs = VBoxContainer.new()
	map_objs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(map_objs)
	side.add_child(ui._button("CLOSE", func(): main.resume_game()))
	side.add_child(ui._hint("M or Esc to close", "View or B to close"))
	return root


func refresh_map() -> void:
	var c: Node = main.campaign
	if c == null:
		return
	if c.map_image == null:
		c.map_image = render_map(main.arena)
	map_view.campaign = c
	map_view.tex = ImageTexture.create_from_image(c.map_image)
	var blocked: String = c.travel_blocked()
	map_status.text = "%s  ·  %d%% complete  ·  %s" % [main.Zones.info().name, c.completion(), c.clock.text()]
	if blocked != "":
		map_status.text += "\nFast travel unavailable: " + blocked
	for n in map_travel.get_children():
		n.queue_free()
	for n in map_objs.get_children():
		n.queue_free()
	for p in c.travel_points():
		var b: Button = ui._button(str(p.name).to_upper(), func(): _travel(p.id), 18)
		b.custom_minimum_size = Vector2(360, 40)
		b.disabled = blocked != ""
		map_travel.add_child(b)
	for o in c.open_objectives():
		var d := Vector2(o.center.x - c.player.global_position.x, o.center.z - c.player.global_position.z).length()
		var b: Button = ui._button("%s%s  ·  %d m" % ["▸ " if o == c.tracked else "", o.title, int(d)], func(): _track(o), 17)
		b.custom_minimum_size = Vector2(360, 38)
		map_objs.add_child(b)
	map_view.queue_redraw()


func _travel(id: String) -> void:
	main.resume_game()
	main.campaign.travel(id)


func _track(o: Node) -> void:
	main.campaign.track(o)
	refresh_map()


## The zone from above: terrain shaded by height and slope, water, trails.
static func render_map(arena: Node, px := 256) -> Image:
	var img := Image.create(px, px, false, Image.FORMAT_RGB8)
	var n: int = arena.grid_half * 2 + 1
	var span: float = arena.half + 8.0
	var heights: PackedFloat32Array = arena.heights
	var path: PackedFloat32Array = arena.path_mask
	var wet: PackedFloat32Array = arena.wet_mask
	for py in px:
		for pxx in px:
			var x := -span + (pxx + 0.5) / px * span * 2.0
			var z := -span + (py + 0.5) / px * span * 2.0
			var ix := clampi(int(round(x + arena.grid_half)), 1, n - 2)
			var iz := clampi(int(round(z + arena.grid_half)), 1, n - 2)
			var i := iz * n + ix
			var h := heights[i]
			var gx := heights[i + 1] - heights[i - 1]
			var gz := heights[i + n] - heights[i - n]
			# light from the north-west
			var shade := clampf(1.0 - (gx * 0.35 + gz * 0.35) * 0.5, 0.55, 1.3)
			var col := Color(0.16, 0.3, 0.15).lerp(Color(0.42, 0.42, 0.3), clampf(h / 14.0, 0.0, 1.0))
			col = col.lerp(Color(0.55, 0.48, 0.32), clampf(path[i], 0.0, 1.0) * 0.6)
			if wet[i] > 0.5 and h < -0.3:
				col = Color(0.14, 0.3, 0.36)
			col = col * shade
			if absf(x) > arena.half or absf(z) > arena.half:
				col = col * 0.45
			img.set_pixel(pxx, py, Color(col.r, col.g, col.b))
	return img


class MapView extends Control:
	var campaign: Node
	var tex: Texture2D
	var font: Font = ThemeDB.fallback_font

	func _map_rect() -> Rect2:
		var s := minf(size.x, size.y)
		return Rect2((size.x - s) * 0.5, (size.y - s) * 0.5, s, s)

	func _to_map(p: Vector3, r: Rect2) -> Vector2:
		var span: float = campaign.arena.half + 8.0
		return r.position + Vector2((p.x + span) / (span * 2.0), (p.z + span) / (span * 2.0)) * r.size

	func _draw() -> void:
		if campaign == null or tex == null:
			return
		var r := _map_rect()
		draw_texture_rect(tex, r, false)
		draw_rect(r, Color(0.6, 0.8, 0.5, 0.4), false, 2.0)
		if campaign.get("blight") != null:
			campaign.blight.draw_map(self, r, _to_map)
		for o in campaign.outposts:
			if not o.captured:
				continue
			var c := _to_map(o.at, r)
			draw_rect(Rect2(c - Vector2(7, 7), Vector2(14, 14)), CampaignHud.KIND_COLORS.outpost)
			_label(c + Vector2(10, 5), o.name, CampaignHud.KIND_COLORS.outpost)
		for o in campaign.objectives:
			var c := _to_map(o.center, r)
			if not o.revealed:
				# something's out there; an uplink or a log will say what
				_label(c - Vector2(4, -6), "?", Color(0.85, 0.85, 0.8, 0.55), 18)
				continue
			var col: Color = CampaignHud.KIND_COLORS.get(o.kind, Color.WHITE)
			if o.is_complete():
				col = Color(col.r, col.g, col.b, 0.4)
			draw_colored_polygon(PackedVector2Array([c + Vector2(0, -8), c + Vector2(8, 0), c + Vector2(0, 8), c + Vector2(-8, 0)]), col)
			if o == campaign.tracked:
				draw_arc(c, 14.0, 0, TAU, 24, CampaignHud.C_TRACK, 2.5, true)
			if not o.is_complete() or o.kind in ["hive", "holdout", "uplink"]:
				_label(c + Vector2(11, 5), o.title + ("  ✓" if o.is_complete() else ""), col)
		var pp: Vector3 = campaign.player.global_position
		var pc := _to_map(pp, r)
		var f: Vector3 = -campaign.player.global_transform.basis.z
		var dir := Vector2(f.x, f.z).normalized()
		var side := Vector2(-dir.y, dir.x)
		draw_colored_polygon(PackedVector2Array([pc + dir * 11, pc - dir * 7 + side * 7, pc - dir * 7 - side * 7]), Color(1.0, 0.85, 0.3))
		draw_string(font, r.position + Vector2(10, r.size.y - 12), "N ↑", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(1, 1, 1, 0.7))

	func _label(p: Vector2, t: String, col: Color, sz := 14) -> void:
		draw_string(font, p + Vector2(1, 1), t, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, Color(0, 0, 0, 0.7))
		draw_string(font, p, t, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, col)
