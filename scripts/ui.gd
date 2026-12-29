extends Control
## Menus: home, mission select, loading, settings, controls, pause and death
## screens. The settings screen is generated from Settings.OPTIONS and the
## mission screen from Levels.ORDER.

const SettingsScript = preload("res://scripts/settings.gd")
const Gamepad = preload("res://scripts/gamepad.gd")
const Levels = preload("res://scripts/levels.gd")
const Difficulty = preload("res://scripts/difficulty.gd")
const SaveData = preload("res://scripts/save_data.gd")
const Zones = preload("res://scripts/campaign/zones.gd")
const CampaignUi = preload("res://scripts/campaign/campaign_ui.gd")

const ACCENT := Color(1.0, 0.72, 0.32)
const TEXT := Color(0.92, 0.97, 1.0)
const DIM := Color(0.72, 0.83, 0.88, 0.95)
const PANEL := Color(0.025, 0.059, 0.081, 0.96)

## [action, keyboard / mouse, controller]
const CONTROLS := [
	["Move", "WASD / arrows", "Left stick"], ["Look", "Mouse", "Right stick"],
	["Fire", "Left click", "RT"], ["Aim / zoom", "Right click", "LT"],
	["Jump", "Space", "A"], ["Sprint", "Shift (hold)", "Click left stick"],
	["Crouch", "C / Ctrl", "B"], ["Reload", "R", "X (tap)"], ["Pick up weapon", "E", "X (hold)"],
	["Switch weapon", "Q / wheel / 1-2", "Y or LB"], ["Throw frag", "G", "RB"],
	["Melee", "F / V", "Click right stick"], ["Flashlight", "T", "D-pad up"],
	["Pause menu", "Esc", "Menu"], ["Mouse sensitivity", "[  ]", "Settings → Controller"],
]

var main: Node
var settings: Node
var screens := {}
var current := ""
var back_target := "home"
var rows := {}
var _syncing := false
var best_label: Label
var gfx_label: Label
var dead_stats: Label
var dead_best: Label
var tabs: TabContainer
var redeploy_btn: Button
var dead_title: Label
var home_tagline: Label
var home_blurb: Label
var loading_name: Label
var loading_kicker: Label
var loading_brief: Label
var loading_art: TextureRect
# mission screen
var mission_level := "jungle"
var mission_diff := "normal"
var level_cards := {}       # id -> {"btn": Button, "best": Label}
var diff_buttons := {}      # id -> Button
var diff_desc: Label
var graphics_info: Label
var hint_labels: Array = []   # [Label, keyboard text, controller text]
## Campaign screens (campaign/campaign_ui.gd).
var cui: CampaignUi
## The outpost the campaign death screen respawns at ("" in wave mode).
var respawn_name := ""


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = _make_theme()
	screens["home"] = _build_home()
	screens["mission"] = _build_mission()
	screens["loading"] = _build_loading()
	screens["settings"] = _build_settings()
	screens["controls"] = _build_controls()
	screens["pause"] = _build_pause()
	screens["dead"] = _build_dead()
	cui = CampaignUi.new(self)
	screens["campaign"] = cui.build_menu()
	screens["map"] = cui.build_map()
	screens["terminal"] = cui.build_terminal()
	screens["log"] = cui.build_log()
	screens["ending"] = cui.build_ending()
	for k in screens:
		add_child(screens[k])
		screens[k].visible = false
	settings.changed.connect(_on_settings_changed)
	_sync_controls()
	on_device_changed(Gamepad.active)


func _process(_d: float) -> void:
	size = get_viewport_rect().size


func _input(event: InputEvent) -> void:
	if current != "settings" or tabs == null or event.is_echo():
		return
	# LB / RB flip settings tabs
	var step := 0
	if event.is_action_pressed("tab_prev"):
		step = -1
	elif event.is_action_pressed("tab_next"):
		step = 1
	if step != 0:
		tabs.current_tab = wrapi(tabs.current_tab + step, 0, tabs.get_tab_count())
		# the new tab only becomes visible this frame, so focus it afterwards
		_focus_first.call_deferred(tabs.get_current_tab_control())
		get_viewport().set_input_as_handled()


## Switches button prompts between keyboard and controller.
func on_device_changed(using_pad: bool) -> void:
	for h in hint_labels:
		(h[0] as Label).text = h[2] if using_pad else h[1]
	if redeploy_btn:
		var verb := "REDEPLOY" if respawn_name == "" else "RESPAWN AT " + respawn_name.to_upper()
		redeploy_btn.text = verb if using_pad else verb + "  (R)"
	if using_pad and current != "" and get_viewport().gui_get_focus_owner() == null:
		_focus_first(screens[current])


## Gives keyboard / controller focus to the first focusable control under `n`.
func _focus_first(n: Node) -> bool:
	if n == null:
		return false
	if n is Control and (n as Control).focus_mode == Control.FOCUS_ALL and (n as Control).is_visible_in_tree():
		(n as Control).grab_focus()
		return true
	for c in n.get_children():
		if _focus_first(c):
			return true
	return false


func _hint(kbm: String, pad: String, sz := 15) -> Label:
	var l := _label(kbm, sz, DIM)
	hint_labels.append([l, kbm, pad])
	return l


func show_screen(name: String) -> void:
	current = name
	for k in screens:
		screens[k].visible = k == name
	mouse_filter = Control.MOUSE_FILTER_STOP if name != "" else Control.MOUSE_FILTER_IGNORE
	if name == "home":
		_refresh_home()
	elif name == "mission":
		_refresh_mission()
	elif name == "settings":
		_sync_controls()
	elif name == "campaign":
		cui.refresh_menu()
	elif name == "map":
		cui.refresh_map()
	elif name == "terminal":
		cui.refresh_terminal()
	elif name == "log":
		cui.refresh_log()
	elif name == "ending":
		cui.refresh_ending()
	if name == "":
		get_viewport().gui_release_focus()
	elif name == "terminal":
		_focus_first.call_deferred(cui.terminal.actions[cui.terminal.tab])
	elif screens.has(name):
		# focus the first button so a controller (or arrow keys) can drive the menu
		_focus_first.call_deferred(screens[name])


# ---------------------------------------------------------------- theme

func _flat(bg: Color, border: Color, bw := 1, radius := 3) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(0)
	sb.corner_radius_top_right = radius * 3
	sb.corner_radius_bottom_left = radius * 3
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	return sb


func _make_theme() -> Theme:
	var t := Theme.new()
	t.default_font_size = 18
	t.set_color("font_color", "Label", TEXT)
	for cls in ["Button", "OptionButton", "CheckButton"]:
		t.set_stylebox("normal", cls, _flat(Color(0.047, 0.104, 0.14, 0.84), Color(0.42, 0.71, 0.81, 0.35)))
		t.set_stylebox("hover", cls, _flat(Color(0.09, 0.24, 0.29, 0.95), ACCENT))
		t.set_stylebox("pressed", cls, _flat(Color(0.25, 0.2, 0.08, 0.95), ACCENT))
		t.set_stylebox("hover_pressed", cls, _flat(Color(0.3, 0.24, 0.1, 0.95), ACCENT))
		t.set_stylebox("focus", cls, _flat(Color(0, 0, 0, 0), Color(ACCENT.r, ACCENT.g, ACCENT.b, 0.6)))
		t.set_color("font_color", cls, TEXT)
		t.set_color("font_hover_color", cls, ACCENT)
		t.set_color("font_pressed_color", cls, ACCENT)
		t.set_color("font_hover_pressed_color", cls, ACCENT)
	t.set_stylebox("panel", "PanelContainer", _flat(PANEL, Color(0.42, 0.71, 0.81, 0.3), 1, 4))
	t.set_stylebox("panel", "TabContainer", _flat(Color(0, 0, 0, 0.25), Color(0.42, 0.71, 0.81, 0.2)))
	t.set_stylebox("tab_selected", "TabContainer", _flat(Color(0.09, 0.24, 0.29, 0.95), ACCENT))
	t.set_stylebox("tab_unselected", "TabContainer", _flat(Color(0.04, 0.09, 0.12, 0.8), Color(0.42, 0.71, 0.81, 0.25)))
	t.set_stylebox("tab_hovered", "TabContainer", _flat(Color(0.06, 0.16, 0.21, 0.9), ACCENT))
	t.set_color("font_selected_color", "TabContainer", ACCENT)
	t.set_color("font_unselected_color", "TabContainer", TEXT)
	t.set_stylebox("slider", "HSlider", _flat(Color(0.09, 0.18, 0.22), Color(0, 0, 0, 0), 0, 2))
	t.set_stylebox("grabber_area", "HSlider", _flat(Color(0.6, 0.48, 0.15), Color(0, 0, 0, 0), 0, 2))
	t.set_stylebox("grabber_area_highlight", "HSlider", _flat(ACCENT, Color(0, 0, 0, 0), 0, 2))
	return t


func _label(text: String, sz := 18, col := TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", col)
	return l


func _button(text: String, cb: Callable, sz := 22) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", sz)
	b.custom_minimum_size = Vector2(300, 48)
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	b.pressed.connect(cb)
	return b


func _center_panel(min_size: Vector2) -> Array:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.45)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(dim)
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(cc)
	var pc := PanelContainer.new()
	pc.custom_minimum_size = min_size
	cc.add_child(pc)
	var m := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + side, 24)
	pc.add_child(m)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	m.add_child(vb)
	return [root, vb]


# ---------------------------------------------------------------- home

func _build_home() -> Control:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	var shade := TextureRect.new()
	var g := Gradient.new()
	g.set_color(0, Color(0.013, 0.035, 0.049, 0.92))
	g.set_color(1, Color(0.013, 0.035, 0.049, 0.0))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.width = 256
	gt.height = 8
	shade.texture = gt
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	shade.anchor_bottom = 1.0
	shade.anchor_right = 0.68
	root.add_child(shade)
	var m := MarginContainer.new()
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	m.add_theme_constant_override("margin_left", 80)
	m.add_theme_constant_override("margin_top", 70)
	m.add_theme_constant_override("margin_bottom", 50)
	root.add_child(m)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	m.add_child(vb)
	var heading := HBoxContainer.new()
	heading.add_theme_constant_override("separation", 20)
	var crest := Control.new()
	crest.custom_minimum_size = Vector2(64, 88)
	crest.draw.connect(_crest.bind(crest))
	heading.add_child(crest)
	var title := _label("VERDANT HOLD", 68, TEXT)
	var display := FontVariation.new()
	display.base_font = ThemeDB.fallback_font
	display.variation_embolden = 0.6
	display.spacing_glyph = 4
	title.add_theme_font_override("font", display)
	heading.add_child(title)
	vb.add_child(heading)
	home_tagline = _label("", 17, ACCENT)
	vb.add_child(home_tagline)
	home_blurb = _label("", 18, TEXT)
	vb.add_child(home_blurb)
	var sp := Control.new()
	sp.custom_minimum_size.y = 30
	vb.add_child(sp)
	var deploy_button := _button("DEPLOY", open_mission)
	deploy_button.add_theme_color_override("font_color", Color("8cf0e9"))
	vb.add_child(deploy_button)
	if Zones.menu:
		vb.add_child(_button("CAMPAIGN", open_campaign))
	vb.add_child(_button("SETTINGS", func(): open_settings("home")))
	vb.add_child(_button("CONTROLS", func(): open_controls("home")))
	vb.add_child(_button("QUIT", func(): main.quit_game()))
	var fill := Control.new()
	fill.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(fill)
	best_label = _label("", 18, DIM)
	vb.add_child(best_label)
	vb.add_child(_hint("Controller supported: plug in or pair one any time.", "D-pad / left stick to choose  ·  A to select  ·  B back"))
	gfx_label = _label("", 16, DIM)
	vb.add_child(gfx_label)
	return root


func _crest(icon: Control) -> void:
	# Twin leaves folded into the V of the field-service insignia.
	var c := icon.size * 0.5
	for s in [-1, 1]:
		icon.draw_colored_polygon(PackedVector2Array([c + Vector2(32*s,-31), c + Vector2(27*s,8),
			c + Vector2(2*s,33), c + Vector2(2*s,12)]), Color("7de4de"))
		icon.draw_line(c + Vector2(24*s,-31), c + Vector2(2*s,0), ACCENT, 4.0, true)


func _refresh_home() -> void:
	var lv := Levels.info()
	home_tagline.text = lv.tagline
	home_blurb.text = lv.blurb
	var where := "%s  ·  %s" % [lv.name, str(settings.get_v("difficulty")).capitalize()]
	best_label.text = ("%s  ·  best: wave %d  ·  %d pts" % [where, main.best_wave, main.best_score]) if main.best_wave > 0 else "%s  ·  no runs yet." % where
	gfx_label.text = "Graphics: %s   ·   Time of day: %s   ·   Recommended for %s: %s" % [
		str(settings.get_v("preset")).capitalize(), str(settings.get_v("time_of_day")).capitalize(),
		SettingsScript.chip_name(), SettingsScript.recommended_preset().capitalize()]


# ---------------------------------------------------------------- mission select

func open_campaign() -> void:
	back_target = "home"
	main.set_menu_state("campaign")
	show_screen("campaign")


func open_mission() -> void:
	back_target = "home"
	main.set_menu_state("mission")
	mission_level = Levels.current
	mission_diff = str(settings.get_v("difficulty"))
	show_screen("mission")
	# show_screen focuses the first card; land on the selected one instead
	(func(): level_cards[mission_level].btn.grab_focus()).call_deferred()


func _build_mission() -> Control:
	var r := _center_panel(Vector2(1180, 0))
	var vb: VBoxContainer = r[1]
	vb.add_theme_constant_override("separation", 10)
	vb.add_child(_label("SELECT MISSION", 34, ACCENT))
	vb.add_child(_label("LEVEL", 14, DIM))
	var sc := ScrollContainer.new()
	sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.follow_focus = true
	sc.custom_minimum_size.y = 318
	vb.add_child(sc)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	sc.add_child(row)
	var group := ButtonGroup.new()
	for id in Levels.ids():
		row.add_child(_level_card(id, group))
	vb.add_child(_label("DIFFICULTY", 14, DIM))
	var drow := HBoxContainer.new()
	drow.add_theme_constant_override("separation", 10)
	vb.add_child(drow)
	var dgroup := ButtonGroup.new()
	for d in Difficulty.ORDER:
		var b := Button.new()
		b.text = d.to_upper()
		b.toggle_mode = true
		b.button_group = dgroup
		b.custom_minimum_size = Vector2(180, 44)
		b.add_theme_font_size_override("font_size", 18)
		b.pressed.connect(func():
			mission_diff = d
			_refresh_mission())
		drow.add_child(b)
		diff_buttons[d] = b
	diff_desc = _label("", 15, DIM)
	diff_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	diff_desc.custom_minimum_size = Vector2(1100, 44)
	vb.add_child(diff_desc)
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 12)
	vb.add_child(foot)
	var go := _button("DEPLOY", func(): main.deploy(mission_level, mission_diff), 24)
	go.add_theme_color_override("font_color", ACCENT)
	foot.add_child(go)
	var back := _button("BACK", go_back, 20)
	back.custom_minimum_size = Vector2(180, 48)
	foot.add_child(back)
	vb.add_child(_hint("Click a level and a difficulty, then Deploy. Esc to go back.",
		"D-pad / left stick to move  ·  A to choose  ·  B back"))
	return r[0]


func _level_card(id: String, group: ButtonGroup) -> Button:
	var lv := Levels.info(id)
	var b := Button.new()
	b.toggle_mode = true
	b.button_group = group
	b.custom_minimum_size = Vector2(300, 310)
	b.pressed.connect(func():
		mission_level = id
		_refresh_mission())
	var m := MarginContainer.new()
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + side, 10)
	b.add_child(m)
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation", 6)
	m.add_child(v)
	var img := TextureRect.new()
	img.texture = Levels.card_texture(id)
	img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	img.custom_minimum_size = Vector2(280, 158)
	img.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(img)
	var name_l := _label(str(lv.name).to_upper(), 20, Color("91e6e2"))
	name_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(name_l)
	var blurb := _label(lv.card_blurb, 13, DIM)
	blurb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	blurb.custom_minimum_size.x = 280
	blurb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(blurb)
	var best := _label("", 14, ACCENT)
	best.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(best)
	level_cards[id] = {"btn": b, "best": best}
	return b


func _refresh_mission() -> void:
	for id in level_cards:
		var c: Dictionary = level_cards[id]
		(c.btn as Button).set_pressed_no_signal(id == mission_level)
		var b: Array = SaveData.best_for(id, mission_diff)
		(c.best as Label).text = ("Best on %s: wave %d  ·  %d pts" % [mission_diff.capitalize(), b[0], b[1]]) if int(b[0]) > 0 \
			else "No runs on %s yet" % mission_diff.capitalize()
	for d in diff_buttons:
		(diff_buttons[d] as Button).set_pressed_no_signal(d == mission_diff)
	diff_desc.text = Difficulty.DESCRIPTIONS.get(mission_diff, "")


## The biome ahead, edge to edge. The level build blocks, so this is the last
## frame drawn until the player is standing in it: nothing here can move.
func _build_loading() -> Control:
	var root := ColorRect.new()
	root.color = Color(0.013, 0.035, 0.049)
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	loading_art = TextureRect.new()
	loading_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	loading_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	loading_art.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(loading_art)
	var shade := Gradient.new()
	shade.set_color(0, Color(0.013, 0.035, 0.049, 0.0))
	shade.set_color(1, Color(0.013, 0.035, 0.049, 0.94))
	var ramp := GradientTexture2D.new()
	ramp.gradient = shade
	ramp.fill_from = Vector2(0, 0.42)
	ramp.fill_to = Vector2(0, 1)
	var foot := TextureRect.new()
	foot.texture = ramp
	foot.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	foot.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(foot)
	var pad := MarginContainer.new()
	pad.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "bottom"]:
		pad.add_theme_constant_override("margin_" + side, 72)
	root.add_child(pad)
	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_END
	vb.add_theme_constant_override("separation", 4)
	pad.add_child(vb)
	loading_kicker = _label("", 18, Color("91e6e2"))
	vb.add_child(loading_kicker)
	loading_name = _label("", 72, TEXT)
	vb.add_child(loading_name)
	loading_brief = _label("", 21, TEXT)
	loading_brief.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	loading_brief.custom_minimum_size.x = 760
	loading_brief.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	vb.add_child(loading_brief)
	return root


## `level` picks the picture (scripts/levels.gd).
func show_loading(level: String, title: String, kicker: String, brief: String) -> void:
	loading_art.texture = Levels.wide_texture(level)
	loading_name.text = title
	loading_kicker.text = kicker
	loading_brief.text = brief
	show_screen("loading")


# ---------------------------------------------------------------- settings

func open_settings(from: String) -> void:
	back_target = from
	_lock_rebuild_options(main.run_active())
	main.set_menu_state("settings")
	show_screen("settings")


## World options that rebuild the level can't change mid-run.
func _lock_rebuild_options(locked: bool) -> void:
	for key in main.REBUILD_KEYS:
		if not rows.has(key):
			continue
		var e: Dictionary = rows[key]
		(e.ctrl as OptionButton).disabled = locked
		e.lbl.text = e.opt.label + ("  (locked mid-run)" if locked else "")
		e.lbl.modulate.a = 0.5 if locked else 1.0


func open_controls(from: String) -> void:
	back_target = from
	main.set_menu_state("controls")
	show_screen("controls")


func go_back() -> void:
	main.set_menu_state(back_target)
	show_screen(back_target)


func _build_settings() -> Control:
	var r := _center_panel(Vector2(980, 660))
	var root: Control = r[0]
	var vb: VBoxContainer = r[1]
	vb.add_child(_label("SETTINGS", 34, ACCENT))
	graphics_info = _label("", 15, DIM)
	vb.add_child(graphics_info)
	get_viewport().size_changed.connect(_refresh_graphics_info)
	_refresh_graphics_info()
	vb.add_child(_hint("Hover an option's name for details.", "LB / RB switch tabs  ·  D-pad to move and change values  ·  A select  ·  B back"))
	tabs = TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tabs.custom_minimum_size.y = 470
	vb.add_child(tabs)
	var tab_boxes := {}
	for opt in SettingsScript.OPTIONS:
		var tname: String = opt.tab
		if not tab_boxes.has(tname):
			var sc := ScrollContainer.new()
			sc.name = tname
			sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
			sc.follow_focus = true
			tabs.add_child(sc)
			var m := MarginContainer.new()
			m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			for side in ["left", "right", "top", "bottom"]:
				m.add_theme_constant_override("margin_" + side, 14)
			sc.add_child(m)
			var box := VBoxContainer.new()
			box.add_theme_constant_override("separation", 6)
			m.add_child(box)
			tab_boxes[tname] = box
		tab_boxes[tname].add_child(_row(opt))
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 12)
	vb.add_child(foot)
	var back := _button("BACK", go_back, 20)
	back.custom_minimum_size = Vector2(180, 44)
	foot.add_child(back)
	var rec := _button("USE RECOMMENDED GRAPHICS", func(): settings.apply_preset(SettingsScript.recommended_preset()), 16)
	rec.custom_minimum_size = Vector2(300, 44)
	foot.add_child(rec)
	return root


func _row(opt: Dictionary) -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 0)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	box.add_child(row)
	var lbl := _label(opt.label, 18, TEXT)
	lbl.custom_minimum_size.x = 360
	lbl.mouse_filter = Control.MOUSE_FILTER_PASS
	lbl.tooltip_text = opt.get("hint", "")
	row.add_child(lbl)
	var key: String = opt.key
	var entry := {"opt": opt, "lbl": lbl}
	match opt.type:
		"choice":
			var ob := OptionButton.new()
			ob.custom_minimum_size.x = 300
			for i in opt.choices.size():
				ob.add_item(opt.choices[i][0], i)
			ob.item_selected.connect(func(i): _on_change(key, opt.choices[i][1]))
			row.add_child(ob)
			entry.ctrl = ob
		"toggle":
			var cb := CheckButton.new()
			cb.toggled.connect(func(v): _on_change(key, v))
			row.add_child(cb)
			entry.ctrl = cb
		"slider":
			var sl := HSlider.new()
			sl.min_value = opt.min
			sl.max_value = opt.max
			sl.step = opt.step
			sl.custom_minimum_size = Vector2(300, 28)
			sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			var vl := _label("", 18, ACCENT)
			vl.custom_minimum_size.x = 80
			sl.value_changed.connect(func(v):
				vl.text = _fmt(opt, v)
				_on_change(key, v))
			row.add_child(sl)
			row.add_child(vl)
			entry.ctrl = sl
			entry.val = vl
	if opt.has("hint"):
		var h := _label("      " + opt.hint, 13, DIM)
		h.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		h.custom_minimum_size.x = 860
		box.add_child(h)
	rows[key] = entry
	return box


func _fmt(opt: Dictionary, v: float) -> String:
	var x: float = v * float(opt.get("fmt_mul", 1.0))
	var f: String = opt.get("fmt", "%.2f")
	if f.contains("%d"):
		return f % int(round(x))
	return f % x


func _on_change(key: String, v) -> void:
	if _syncing:
		return
	settings.set_v(key, v)


func _refresh_graphics_info() -> void:
	var output := get_viewport_rect().size
	var scale_3d := SettingsScript.scale_for(output.x * output.y, settings.get_v("render_scale"), settings.get_v("pixel_limit"))
	var buffer := (output * scale_3d).round()
	graphics_info.text = "%s   ·   Recommended %s   ·   3D %d × %d   ·   Display %d × %d" % [
		SettingsScript.chip_name(), SettingsScript.recommended_preset().capitalize(),
		buffer.x, buffer.y, output.x, output.y]


func _on_settings_changed(key: String) -> void:
	if key in ["*", "render_scale", "pixel_limit"]:
		_refresh_graphics_info()
	if key == "*" or key == "preset":
		_sync_controls()


func _sync_controls() -> void:
	_syncing = true
	for key in rows:
		var e: Dictionary = rows[key]
		var v = settings.get_v(key)
		match e.opt.type:
			"choice":
				var ob: OptionButton = e.ctrl
				for i in e.opt.choices.size():
					if e.opt.choices[i][1] == v:
						ob.select(i)
			"toggle":
				(e.ctrl as CheckButton).set_pressed_no_signal(bool(v))
			"slider":
				(e.ctrl as HSlider).set_value_no_signal(float(v))
				(e.val as Label).text = _fmt(e.opt, float(v))
	_syncing = false


# ---------------------------------------------------------------- controls / pause / dead

func _build_controls() -> Control:
	var r := _center_panel(Vector2(780, 0))
	var vb: VBoxContainer = r[1]
	vb.add_child(_label("CONTROLS", 34, ACCENT))
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 30)
	grid.add_theme_constant_override("v_separation", 6)
	for h in ["", "KEYBOARD / MOUSE", "CONTROLLER"]:
		grid.add_child(_label(h, 14, DIM))
	var rows_shown: Array = CONTROLS.duplicate()
	if Zones.menu or Zones.current != "":
		rows_shown.append_array([["Map (campaign)", "M", "View"], ["Track next objective", "N", "D-pad down"],
			["Hold to use (campaign)", "E (hold)", "X (hold)"], ["Gadget (campaign)", "Z", "D-pad right"],
			["Med-injector (campaign)", "H", "D-pad left"]])
	for c in rows_shown:
		var a := _label(c[0], 18, TEXT)
		a.custom_minimum_size.x = 200
		grid.add_child(a)
		var k := _label(c[1], 18, ACCENT)
		k.custom_minimum_size.x = 220
		grid.add_child(k)
		grid.add_child(_label(c[2], 18, ACCENT))
	vb.add_child(grid)
	vb.add_child(_label("Shields recharge when you avoid damage; health doesn't, so grab red med-packs.\nStrip shields with plasma (Arc Caster, Thorn weapons), finish with bullets: headshots do 2.5x once shields are down.\nArmory rack: human weapons. Ammo caches: a human crate and an alien Thorn pod.\nCaches have a few refills (fewer on harder difficulties), used once your ammo is below half.\nArmory and caches restock in the break before every 5th wave (a stalker swarm).", 15, DIM))
	vb.add_child(_button("BACK", go_back, 20))
	return r[0]


func _build_pause() -> Control:
	var r := _center_panel(Vector2(380, 0))
	var vb: VBoxContainer = r[1]
	vb.add_child(_label("PAUSED", 40, ACCENT))
	vb.add_child(_button("RESUME", func(): main.resume_game()))
	if Zones.current != "":
		vb.add_child(_button("CAMPAIGN LOG", func(): main.open_log()))
	vb.add_child(_button("SETTINGS", func(): open_settings("pause")))
	vb.add_child(_button("CONTROLS", func(): open_controls("pause")))
	vb.add_child(_button("QUIT TO HOME", func(): main.go_home()))
	vb.add_child(_button("QUIT GAME", func(): main.quit_game()))
	return r[0]


func _build_dead() -> Control:
	var r := _center_panel(Vector2(560, 0))
	var vb: VBoxContainer = r[1]
	dead_title = _label("", 38, Color(1.0, 0.35, 0.25))
	dead_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(dead_title)
	dead_stats = _label("", 22, TEXT)
	dead_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(dead_stats)
	dead_best = _label("NEW BEST", 20, ACCENT)
	dead_best.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(dead_best)
	redeploy_btn = _button("REDEPLOY  (R)", func(): main.restart())
	vb.add_child(redeploy_btn)
	vb.add_child(_button("HOME", func(): main.go_home()))
	return r[0]


## Campaign death: respawn at the nearest outpost (R / the button).
func show_campaign_dead(outpost_name: String) -> void:
	respawn_name = outpost_name
	dead_title.text = "YOU WENT DOWN"
	dead_stats.text = "The clock kept running. Respawn to regroup."
	if main.campaign.difficulty in ["easy", "normal"]:
		dead_stats.text = "Hive damage and defeated guards carry over."
	var salvage: String = main.campaign.death_text() if main.campaign != null else ""
	dead_best.text = salvage
	dead_best.modulate = Color(1.0, 0.85, 0.45)
	dead_best.visible = salvage != ""
	on_device_changed(Gamepad.active)
	show_screen("dead")


func show_dead(wave: int, kills: int, score: int, new_best: bool, prev_best: Vector2i) -> void:
	dead_title.text = Levels.info().fallen
	dead_stats.text = "Survived to wave %d  ·  %d kills  ·  %d pts" % [wave, kills, score]
	if new_best:
		dead_best.text = "NEW BEST" + ("  (was wave %d · %d pts)" % [prev_best.x, prev_best.y] if prev_best.x > 0 else "")
	else:
		dead_best.text = "Best: wave %d  ·  %d pts" % [main.best_wave, main.best_score]
	dead_best.modulate = Color.WHITE if new_best else Color(1, 1, 1, 0.6)
	dead_best.visible = true
	show_screen("dead")
