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
		# a zone whose terrain doesn't show its layout (Meridian's streets
		# and buildings) draws its own
		c.map_image = main.arena.render_map(256) if main.arena.has_method("render_map") else render_map(main.arena)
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
			if o.get("road") is Array and not o.road.is_empty():
				# an escort's road
				var line := PackedVector2Array()
				for p in o.road:
					line.append(_to_map(p, r))
				draw_polyline(line, Color(col.r, col.g, col.b, col.a * 0.6), 2.0, true)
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


# ---------------------------------------------------------------- outpost terminal
# design doc "Outpost terminal": Loadout (2 stash weapons, a mod each, a
# gadget, a grenade type), Upgrades (the catalogue), Wait (skip to the next
# dawn / dusk / night). Fly comes with the second zone. Every choice is a
# button, so the D-pad drives it.

const Progression = preload("res://scripts/campaign/progression.gd")
const TYPE_ORDER := ["weapon", "mod", "armour", "gadget", "grenade", "utility", "signature"]
const TYPE_NAMES := {"weapon": "WEAPONS", "mod": "WEAPON MODS", "armour": "ARMOUR", "gadget": "GADGETS",
	"grenade": "GRENADES", "utility": "UTILITY", "signature": "SIGNATURE ITEMS"}

var term_tab := "loadout"
var term_head: Label
var term_body: VBoxContainer
var term_note: Label
## The loadout being edited (applied by EQUIP).
var term_lo := {}
var log_body: VBoxContainer


func build_terminal() -> Control:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	var dim := ColorRect.new()
	dim.color = Color(0.01, 0.03, 0.02, 0.96)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(dim)
	var vb := VBoxContainer.new()
	vb.set_anchors_preset(Control.PRESET_FULL_RECT)
	vb.offset_left = 80
	vb.offset_top = 40
	vb.offset_right = -80
	vb.offset_bottom = -30
	vb.add_theme_constant_override("separation", 10)
	root.add_child(vb)
	vb.add_child(ui._label("OUTPOST TERMINAL", 34, ui.ACCENT))
	term_head = ui._label("", 18, ui.TEXT)
	vb.add_child(term_head)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 10)
	vb.add_child(tabs)
	for t in [["LOADOUT", "loadout"], ["UPGRADES", "upgrades"], ["WAIT", "wait"], ["FLY", "fly"]]:
		var tab: String = t[1]
		tabs.add_child(ui._button(t[0], func(): _term_show(tab), 20))
	tabs.add_child(ui._button("CLOSE", func(): main.resume_game(), 20))
	term_note = ui._label("", 16, ui.DIM)
	term_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(term_note)
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(sc)
	term_body = VBoxContainer.new()
	term_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	term_body.add_theme_constant_override("separation", 6)
	sc.add_child(term_body)
	vb.add_child(ui._hint("Esc to close", "B to close"))
	return root


func refresh_terminal() -> void:
	var c: Node = main.campaign
	if c == null:
		return
	term_lo = c.loadout.duplicate(true)
	_term_show(term_tab)


func _term_show(tab: String) -> void:
	term_tab = tab
	var c: Node = main.campaign
	term_head.text = "Salvage  %d banked%s  ·  Thorn cores  %d%s" % [c.salvage_banked,
		("  (+%d carried)" % c.salvage_carried) if c.salvage_carried > 0 else "", c.cores,
		("  ·  Keys: " + ", ".join(PackedStringArray(c.keys.map(func(k): return str(k).capitalize())))) if not c.keys.is_empty() else ""]
	term_note.text = ""
	for n in term_body.get_children():
		n.queue_free()
	match tab:
		"loadout":
			_term_loadout(c)
		"upgrades":
			_term_upgrades(c)
		"wait":
			_term_wait(c)
		"fly":
			_term_fly(c)


func _row_button(text: String, cb: Callable, disabled := false, sz := 18) -> Button:
	var b: Button = ui._button(text, cb, sz)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(760, 38)
	b.disabled = disabled
	term_body.add_child(b)
	return b


static func _cycle(list: Array, cur, step := 1):
	if list.is_empty():
		return cur
	var i := list.find(cur)
	return list[(i + step + list.size()) % list.size()]


func _iname(id: String) -> String:
	if id == "":
		return "None"
	if Progression.ITEMS.has(id):
		return str(Progression.ITEMS[id].name)
	return id


func _term_loadout(c: Node) -> void:
	var stash: Array = Progression.stash(c.unlocks)
	term_note.text = "Stash: %s. Press a line to change it, then EQUIP. Equipping refills you." % \
		", ".join(PackedStringArray(stash.map(func(w): return _iname(w))))
	var ws: Array = term_lo.weapons
	for slot in 2:
		var cur := str(ws[slot]) if slot < ws.size() else ""
		var s := slot
		_row_button("WEAPON %d:  %s" % [slot + 1, _iname(cur)], func():
			var other := str(term_lo.weapons[1 - s]) if term_lo.weapons.size() > 1 - s else ""
			var choices := stash.filter(func(w): return w != other)
			while term_lo.weapons.size() <= s:
				term_lo.weapons.append("")
			term_lo.weapons[s] = _cycle(choices, cur)
			_term_show("loadout"))
		if cur != "":
			var mods: Array = [""] + Progression.owned_of_type(c.unlocks, "mod").filter(func(m): return Progression.mod_fits(m, cur))
			var curmod := str((term_lo.mods as Dictionary).get(cur, ""))
			var w := cur
			_row_button("      mod:  %s" % _iname(curmod), func():
				term_lo.mods[w] = _cycle(mods, curmod)
				_term_show("loadout"), mods.size() <= 1, 16)
	var gadgets: Array = [""] + Progression.owned_of_type(c.unlocks, "gadget")
	var g := str(term_lo.get("gadget", ""))
	_row_button("GADGET (Z / D-pad right):  %s" % _iname(g), func():
		term_lo.gadget = _cycle(gadgets, g)
		_term_show("loadout"), gadgets.size() <= 1)
	var grens: Array = Progression.owned_of_type(c.unlocks, "grenade")
	var gr := str(term_lo.get("grenade", "frag"))
	_row_button("GRENADE:  %s" % _iname(gr), func():
		term_lo.grenade = _cycle(grens, gr)
		_term_show("loadout"), grens.size() <= 1)
	var b := _row_button("EQUIP", func():
		var ws2: Array = term_lo.weapons.filter(func(w): return str(w) != "")
		c.set_loadout(ws2, str(term_lo.gadget), str(term_lo.grenade), term_lo.mods)
		main.player.notify("LOADOUT EQUIPPED")
		_term_show("loadout"), false, 20)
	b.add_theme_color_override("font_color", ui.ACCENT)


func _term_upgrades(c: Node) -> void:
	term_note.text = "Salvage you carry is banked when you visit an outpost. Items from later zones unlock when you get there."
	for t in TYPE_ORDER:
		var ids: Array = Progression.ITEMS.keys().filter(func(k): return str(Progression.ITEMS[k].type) == t)
		if ids.is_empty():
			continue
		term_body.add_child(ui._label(TYPE_NAMES[t], 15, ui.DIM))
		for id in ids:
			var it: Dictionary = Progression.ITEMS[id]
			var lv := Progression.level(c.unlocks, id)
			var mx := Progression.max_level(id)
			var block: String = Progression.buy_block(c, id)
			var cost: Array = Progression.next_cost(c.unlocks, id)
			var lvl := ""
			if (it.levels as Array).size() > 1:
				lvl = "  (%d/%d)" % [lv, mx]
			var price := ""
			if not cost.is_empty():
				price = "%d salvage%s" % [int(cost[0]), ("  +%d cores" % int(cost[1])) if int(cost[1]) > 0 else ""]
			var status := "BUY  " + price if block == "" else (block if block in ["Owned", "Maxed"] else "%s  ·  %s" % [price, block] if price != "" else block)
			var item := str(id)
			_row_button("%s%s   —   %s   [%s]" % [it.name, lvl, it.desc, status], func():
				if c.buy(item):
					main.player.notify("BOUGHT  %s" % str(Progression.ITEMS[item].name).to_upper())
				_term_show("upgrades"), block != "", 16)


func _term_wait(c: Node) -> void:
	var cur := str(c.difficulty)
	_row_button("DIFFICULTY:  %s   (a completion is recorded at the easiest you play)" % cur.capitalize(), func():
		c.set_difficulty(_cycle(Difficulty.ORDER, cur))
		_term_show("wait"))
	var why: String = c.wait_blocked()
	var can_wait: bool = why == ""
	term_note.text = "Skip ahead. Enemies keep to their posts while you wait." if can_wait else "Can't wait: " + why
	for ph in ["dawn", "day", "dusk", "night"]:
		var p := str(ph)
		_row_button("WAIT UNTIL %s" % p.to_upper(), func():
			if c.wait_until(p):
				main.resume_game()
			else:
				term_note.text = "Can't wait now."
		, not can_wait)


func _term_fly(c: Node) -> void:
	var pad: bool = c.at_pad()
	term_note.text = "Dropship flights leave from outposts with a pad (the landing zone)." + ("" if pad else "  You're not at one.")
	for f in c.flights():
		var id := str(f.id)
		var block := str(f.block)
		_row_button("FLY TO %s%s" % [str(f.name).to_upper(), ("   [%s]" % block) if block != "" else ""], func():
			if c.fly(id):
				pass
			else:
				term_note.text = "Can't fly now."
		, block != "" or not pad)


# ---------------------------------------------------------------- campaign log
# design doc "Menus": objectives by zone, intel logs read, unlocks.

func build_log() -> Control:
	var r: Array = ui._center_panel(Vector2(820, 600))
	var vb: VBoxContainer = r[1]
	vb.add_child(ui._label("CAMPAIGN LOG", 34, ui.ACCENT))
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(800, 520)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(sc)
	log_body = VBoxContainer.new()
	log_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(log_body)
	vb.add_child(ui._button("BACK", func():
		main.state = "pause"
		ui.show_screen("pause")))
	return r[0]


func refresh_log() -> void:
	var c: Node = main.campaign
	if c == null:
		return
	for n in log_body.get_children():
		n.queue_free()
	var mins := int(c.play_time / 60.0)
	_log_line("%s  ·  %d%% complete  ·  %dh %02dm  ·  %s  ·  day %d" % [main.Zones.info().name, c.completion(), mins / 60, mins % 60,
		str(c.difficulty).capitalize(), c.clock.day + 1], 18, ui.TEXT)
	_log_line("Kills %d  ·  deaths %d  ·  salvage %d banked, %d carried  ·  cores %d" % [c.director.kills, c.deaths,
		c.salvage_banked, c.salvage_carried, c.cores], 16, ui.DIM)
	_log_line("OBJECTIVES", 15, ui.ACCENT)
	for o in c.objectives:
		var st := "done" if o.is_complete() else ("in progress" if o.state == "active" else ("known" if o.revealed else "unknown"))
		if o.has_method("locked") and o.locked():
			st = o.step_text()   # the finale's rule: what opens it
		_log_line("%s  %s  —  %s" % ["✓" if o.is_complete() else "·", o.title if o.revealed else "???", st], 16,
			ui.TEXT if o.revealed else ui.DIM)
	_log_line("INTEL", 15, ui.ACCENT)
	if c.intel_read.is_empty():
		_log_line("No recordings found yet.", 16, ui.DIM)
	for id in c.intel_read:
		if c.by_id.has(id):
			var site: Node = c.by_id[id]
			_log_line(site.title, 16, ui.TEXT)
			for line in site.text:
				_log_line("    " + str(line), 14, ui.DIM)
	_log_line("UNLOCKS", 15, ui.ACCENT)
	var names: Array = []
	for id in c.unlocks:
		if Progression.ITEMS.has(id) and int(c.unlocks[id]) > 0:
			var mx := Progression.max_level(id)
			names.append(str(Progression.ITEMS[id].name) + (" %d/%d" % [int(c.unlocks[id]), mx] if mx > 1 else ""))
	_log_line(", ".join(PackedStringArray(names)), 16, ui.TEXT)


func _log_line(t: String, sz: int, col: Color) -> void:
	var l: Label = ui._label(t, sz, col)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 780
	log_body.add_child(l)


# ---------------------------------------------------------------- ending
# design doc "Menus": a summary with play time, completion, difficulty, kills.

var ending_body: VBoxContainer


func build_ending() -> Control:
	var r: Array = ui._center_panel(Vector2(720, 0))
	var vb: VBoxContainer = r[1]
	var t: Label = ui._label("THE HULK HAS FALLEN", 40, ui.ACCENT)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(t)
	var sub: Label = ui._label("The Thorn Colossus is dead and the reactor heart is dark. The world is ours again.", 18, ui.TEXT)
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(sub)
	ending_body = VBoxContainer.new()
	vb.add_child(ending_body)
	vb.add_child(ui._button("KEEP PLAYING", func(): main.resume_game()))
	vb.add_child(ui._button("HOME", func(): main.go_home()))
	return r[0]


func refresh_ending() -> void:
	for n in ending_body.get_children():
		n.queue_free()
	if main.campaign == null:
		return
	for line in main.campaign.ending_lines():
		var l: Label = ui._label(str(line), 22, ui.TEXT)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		ending_body.add_child(l)
