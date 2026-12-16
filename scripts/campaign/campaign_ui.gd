extends RefCounted
## Campaign screens for ui.gd (design doc "Menus" and "Map screen"):
##   - the Campaign menu from the home screen: Continue (zone, play time,
##     completion) and New campaign (pick a difficulty; asks before
##     overwriting a save);
##   - the interactive zone map (campaign_map.gd).

const Radio = preload("res://scripts/campaign/radio.gd")
const Save = preload("res://scripts/campaign/save.gd")
const Difficulty = preload("res://scripts/difficulty.gd")
const CampaignMap = preload("res://scripts/campaign/campaign_map.gd")

var ui: Control
var main: Node
var menu_summary: Label
var menu_continue: Button
var menu_new_box: VBoxContainer
var menu_warn: Label
var menu_diff := "normal"
var menu_diff_buttons := {}
var map_screen: CampaignMap
var replay: Radio
var replay_button: Button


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
	map_screen = CampaignMap.new()
	map_screen.ui = ui
	return map_screen


func refresh_map() -> void:
	map_screen.open()


# ---------------------------------------------------------------- outpost terminal
const Progression = preload("res://scripts/campaign/progression.gd")
const Terminal = preload("res://scripts/campaign/terminal.gd")
var terminal: Terminal
var log_body: VBoxContainer


func build_terminal() -> Control:
	terminal = Terminal.new()
	terminal.ui = ui
	return terminal


func refresh_terminal() -> void:
	terminal.open()


# ---------------------------------------------------------------- campaign log
# design doc "Menus": objectives by zone, intel logs read, unlocks.

func build_log() -> Control:
	var r: Array = ui._center_panel(Vector2(820, 600))
	var vb: VBoxContainer = r[1]
	vb.add_child(ui._label("CAMPAIGN LOG", 34, ui.ACCENT))
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(800, 520)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.follow_focus = true
	replay = Radio.new()
	replay.process_mode = Node.PROCESS_MODE_ALWAYS
	sc.add_child(replay)
	replay.drained.connect(_stop_replay)
	sc.hidden.connect(_stop_replay)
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
		log_body.remove_child(n)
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
			var button: Button = ui._button("PLAY   ·   " + site.title, _toggle_replay.bind(site), 16)
			button.set_meta("site", site.id)
			log_body.add_child(button)
			for line in site.text:
				_log_line("    " + str(line), 14, ui.DIM)
	_log_line("UNLOCKS", 15, ui.ACCENT)
	var names: Array = []
	for id in c.unlocks:
		if Progression.ITEMS.has(id) and int(c.unlocks[id]) > 0:
			var mx := Progression.max_level(id)
			names.append(str(Progression.ITEMS[id].name) + (" %d/%d" % [int(c.unlocks[id]), mx] if mx > 1 else ""))
	_log_line(", ".join(PackedStringArray(names)), 16, ui.TEXT)


func _stop_replay() -> void:
	replay.clear()
	if is_instance_valid(replay_button):
		replay_button.text = replay_button.text.replace("STOP   ·   ", "PLAY   ·   ")
	replay_button = null


func _toggle_replay(site: Node) -> void:
	var same: bool = is_instance_valid(replay_button) and replay_button.get_meta("site") == site.id
	_stop_replay()
	if same:
		return
	for button in log_body.get_children():
		if button.get_meta("site", "") == site.id:
			replay_button = button
			replay_button.text = "STOP   ·   " + site.title
			replay.enqueue(site.text)
			return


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
