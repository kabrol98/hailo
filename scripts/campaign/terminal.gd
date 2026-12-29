extends "res://scripts/campaign/field_screen.gd"
## Keep draft choices local until Equip. Rebuilding a tab restores the
## activating row, including the scroll position in the catalogue.
const Progression = preload("res://scripts/campaign/progression.gd")
const Difficulty = preload("res://scripts/difficulty.gd")
const Icons = preload("res://scripts/weapon_icons.gd")
const Levels = preload("res://scripts/levels.gd")
const TABS := {"loadout": "Loadout", "upgrades": "Upgrades", "defense": "Defense", "wait": "Wait", "fly": "Fly"}
const TYPES := {"weapon": "Weapons", "mod": "Mods", "armour": "Armour", "gadget": "Gadgets",
	"grenade": "Grenades", "utility": "Utility", "signature": "Signature items"}
var tab := "loadout"
var draft := {}
var actions := {}
var notice := ""
## The slot whose choices are open ("slot0", "mod1", "gadget", "grenade"), or
## "" for the loadout itself.
var picking := ""
## Per slot: {title, id, items, none, change}.
var slots := {}
var catalogue: VBoxContainer


func open() -> void:
	campaign = ui.main.campaign
	draft = campaign.loadout.duplicate(true)
	if campaign.events.can_volunteer():
		tab = "defense"
	notice = ""
	picking = ""
	_layout()


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or event.is_echo():
		return
	if picking != "" and (event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause")):
		_show("loadout", picking)
		get_viewport().set_input_as_handled()
		return
	var step := int(event.is_action_pressed("tab_next")) - int(event.is_action_pressed("tab_prev"))
	if step != 0:
		_show(TABS.keys()[wrapi(TABS.keys().find(tab) + step, 0, TABS.size())])
		get_viewport().set_input_as_handled()


func _show(next: String, focus := "", message := "", pick := "") -> void:
	picking = pick
	var top := 0
	if tab == "upgrades" and next == tab and is_instance_valid(catalogue):
		top = (catalogue.get_parent() as ScrollContainer).scroll_vertical
	tab = next
	notice = message
	_build()
	if top > 0:
		catalogue.get_parent().set_deferred("scroll_vertical", top)
	var b: Button = actions.get(focus, actions[tab])
	if b.disabled:
		b = actions[tab]
	b.grab_focus()


func _build() -> void:
	_clear(frame)
	actions.clear()
	_box(frame, 0, 0, 292, 760, Color("0d212b"))
	_label(frame, "OUTPOST   /   " + ui.main.Zones.info().name.to_upper(), 28, 25, 245, 26, 14, CYAN)
	_label(frame, "Terminal", 26, 52, 240, 55, 39)
	var y := 133
	for key in TABS:
		var id := str(key)
		var b := _button(frame, "", func(): _show(id), 244, 60, tab == id)
		b.position = Vector2(24, y) * u
		_label(b, TABS[id], 20, 0, 182, 60, 20, INK if tab == id else TEXT)
		_label(b, "›", 210, -2, 26, 60, 27, INK if tab == id else CYAN)
		actions[id] = b
		y += 65
	_label(frame, "RESERVES", 28, 464, 210, 26, 14, MUTED)
	_box(frame, 28, 499, 235, 1, LINE)
	_stat("Salvage", str(campaign.salvage_banked), 512, GOLD)
	_stat("Thorn cores", str(campaign.cores), 554, PINK)
	if campaign.salvage_carried > 0:
		_stat("Carried", str(campaign.salvage_carried), 596, MUTED)
	var close := _button(frame, "Close", ui.main.resume_game, 244, 52)
	close.position = Vector2(24, 680) * u
	_label(frame, TABS[tab], 330, 36, 550, 50, 34)
	_label(frame, campaign.clock.text(), 863, 42, 295, 36, 16, MUTED, HORIZONTAL_ALIGNMENT_RIGHT)
	_box(frame, 332, 142, 828, 1, LINE)
	match tab:
		"loadout":
			if picking != "":
				_loadout_slots()
				_picker()
			else:
				_loadout()
		"upgrades": _upgrades()
		"defense": _defense()
		"wait": _wait_options()
		"fly": _flights()


func _stat(title: String, value: String, y: float, color: Color) -> void:
	_label(frame, title, 28, y, 158, 36, 18)
	_label(frame, value, 186, y, 76, 36, 21, color, HORIZONTAL_ALIGNMENT_RIGHT)


func _note(t: String) -> void:
	var l := _label(frame, notice if notice != "" else t, 332, 84, 828, 52, 16, CYAN if notice != "" else MUTED)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


static func _name_of(id: String) -> String:
	return str(Progression.ITEMS[id].name) if Progression.ITEMS.has(id) else "None"


## What each slot holds and could hold.
func _loadout_slots() -> void:
	slots.clear()
	var ws: Array = draft.weapons
	while ws.size() < 2:
		ws.append("")
	for i in 2:
		var slot := i
		slots["slot%d" % i] = {"title": "Primary weapon" if i == 0 else "Secondary weapon", "id": str(ws[i]), "none": false,
			"items": Progression.ITEMS.keys().filter(func(id): return Progression.Weapons.DEFS.has(id)),
			"change": _hold_in.bind(slot)}
		var gun := str(ws[i])
		slots["mod%d" % i] = {"title": "%s mod" % _name_of(gun), "id": str(draft.mods.get(gun, "")), "none": true,
			"items": Progression.ITEMS.keys().filter(func(id): return Progression.ITEMS[id].type == "mod" and Progression.mod_fits(id, gun)),
			"change": func(id): draft.mods[gun] = id}
	for type in ["gadget", "grenade"]:
		slots[type] = {"title": type.capitalize(), "id": str(draft.get(type, "")), "none": type == "gadget",
			"items": Progression.ITEMS.keys().filter(func(id): return Progression.ITEMS[id].type == type),
			"change": func(id): draft[type] = id}


## Put `id` in weapon slot `slot`. If the other one has it, they swap.
func _hold_in(id: String, slot: int) -> void:
	var ws: Array = draft.weapons
	if ws[1 - slot] == id:
		ws[1 - slot] = ws[slot]
	ws[slot] = id


## A slot on the loadout tab: what's in it; pressing it lays out everything
## that could be.
func _slot(key: String, heading: String, x: int, y: int, h: int, empty: String) -> Button:
	var s: Dictionary = slots[key]
	var button := _button(frame, "", func(): _show("loadout", "pick_" + s.id, "", key), 404, h, false, s.items.is_empty())
	button.position = Vector2(x, y) * u
	actions[key] = button
	_label(button, heading, 21, 13, 266, 23, 14, MUTED)
	_label(button, _name_of(s.id) if s.id != "" else empty, 20, 37, 360, 37, 22 if s.id != "" else 17, TEXT if s.id != "" else MUTED)
	if not s.items.is_empty():
		_label(button, "Choose  ›", 277, 11, 106, 26, 15, CYAN, HORIZONTAL_ALIGNMENT_RIGHT)
	return button


func _art(parent: Control, id: String, x: float, y: float, w: float, h: float) -> TextureRect:
	var art := TextureRect.new()
	art.texture = Icons.icon(id)
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.mouse_filter = MOUSE_FILTER_IGNORE
	parent.add_child(art)
	_place(art, x, y, w, h)
	return art


## Everything that fits the open slot, side by side: what's in it now, what
## could be, and what's still to earn.
func _picker() -> void:
	var s: Dictionary = slots[picking]
	var key := picking
	_label(frame, s.title, 332, 90, 560, 40, 22, CYAN)
	var back := _button(frame, "‹  Loadout", func(): _show("loadout", key), 160, 40)
	back.position = Vector2(1000, 88) * u
	actions["back"] = back
	var rows := _scroll(332, 157, 839, 575)
	var grid := GridContainer.new()
	grid.columns = 3
	for sep in ["h_separation", "v_separation"]:
		grid.add_theme_constant_override(sep, roundi(u * 12))
	rows.add_child(grid)
	var guns := key.begins_with("slot")
	var items: Array = s.items.duplicate()
	# what you own first, in the catalogue's order
	var owned := items.filter(func(id): return Progression.level(campaign.unlocks, id) > 0)
	items = ([""] if s.none else []) + owned + items.filter(func(id): return not owned.has(id))
	for item in items:
		var id := str(item)
		var have := id == "" or owned.has(id)
		var now: bool = id == s.id
		var tile := _button(grid, "", func():
			s.change.call(id)
			_show("loadout", key), 264, 172 if guns else 118, false, not have)
		tile.focus_mode = FOCUS_ALL   # the pad scrolls through the locked ones too
		actions["pick_" + id] = tile
		if now:
			tile.add_theme_stylebox_override("normal", _style(Color("173a44"), CYAN))
		var y := 12
		if guns:
			_art(tile, id, 14, 12, 236, 78).modulate.a = 1.0 if have else 0.3
			y = 92
		_label(tile, _name_of(id), 16, y, 232, 28, 18, TEXT if have else MUTED)
		var line: String = _numbers(id) if guns else ("Leave it empty" if id == "" else str(Progression.ITEMS[id].desc))
		var note := _label(tile, line, 16, y + 27, 234, 24 if guns else 44, 13, MUTED)
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var tag := "Equipped" if now else ""
		if guns and not now and draft.weapons.has(id):
			tag = "In your other slot   ·   swap"
		if not have:
			tag = Progression.buy_block(campaign, id)
			if tag == "" or tag.begins_with("Need "):
				tag = "Buy it in Upgrades"
		_label(tile, tag, 16, y + 50 if guns else 88, 234, 24, 13, CYAN if now else GOLD)


## A weapon in three figures.
static func _numbers(id: String) -> String:
	var d: Dictionary = Progression.Weapons.DEFS[id]
	var hit := "%d dmg" % int(d.damage)
	if d.has("pellets"):
		hit = "%d x %d dmg" % [d.pellets, int(d.damage)]
	return "%s   ·   %d rpm   ·   %s" % [hit, roundi(60.0 / float(d.rate)), "%d rounds" % d.mag if d.has("mag") else "battery"]


func _loadout() -> void:
	_loadout_slots()
	_note("Pick what you carry out of here. Equip applies it and refills your supplies.")
	for i in 2:
		var x := 332 + i * 424
		var card := _slot("slot%d" % i, "PRIMARY" if i == 0 else "SECONDARY", x, 165, 223, "Empty slot")
		_art(card, slots["slot%d" % i].id, 35, 83, 334, 118)
		_slot("mod%d" % i, "MOD", x, 397, 87, "No mod")
	_slot("gadget", "GADGET", 332, 505, 94, "No gadget")
	_slot("grenade", "GRENADE", 756, 505, 94, "None")
	_box(frame, 332, 630, 828, 1, LINE)
	_label(frame, "%d in stash" % Progression.stash(campaign.unlocks).size(), 332, 658, 370, 30, 18)
	var pending: bool = draft != campaign.loadout
	_label(frame, "Changes pending" if pending else "Current loadout", 332, 689, 490, 30, 15, GOLD if pending else MUTED)
	var equip := _button(frame, "Equip & refill", func():
		campaign.set_loadout(draft.weapons.filter(func(w): return str(w) != ""), draft.gadget, draft.grenade, draft.mods.duplicate())
		_show("loadout", "equip", "Loadout equipped. Supplies refilled."), 278, 62, true, false, 20)
	equip.position = Vector2(882, 656) * u
	actions.equip = equip


func _upgrades() -> void:
	_note("Spend banked salvage and Thorn cores. Visit an outpost to bank what you carry.")
	catalogue = _scroll(332, 157, 839, 575)
	for kind in TYPES:
		var heading := _label(catalogue, TYPES[kind].to_upper(), 0, 0, 790, 38, 14, CYAN)
		heading.custom_minimum_size.y = 38 * u
		for item in Progression.ITEMS:
			var it: Dictionary = Progression.ITEMS[item]
			if it.type != kind:
				continue
			var id := str(item)
			var level := Progression.level(campaign.unlocks, id)
			var mx := Progression.max_level(id)
			var block := Progression.buy_block(campaign, id)
			var cost := Progression.next_cost(campaign.unlocks, id)
			var price := ""
			if not cost.is_empty():
				price = "%d salvage" % cost[0] + (" + %d cores" % cost[1] if cost[1] else "")
			var b := _button(catalogue, "", func():
				if campaign.buy(id):
					_show("upgrades", id, "Purchased " + _name_of(id) + "."), 0, 82, false, block != "")
			# Locked entries still need D-pad focus to scroll through the
			# catalogue at the start of a campaign with no banked salvage.
			b.focus_mode = FOCUS_ALL
			actions[id] = b
			var title: String = it.name + ("   %d / %d" % [level, mx] if mx > 1 else "")
			_label(b, title, 16, 8, 512, 28, 18)
			var desc := _label(b, it.desc, 16, 34, 526, 42, 14, MUTED)
			desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			var status := block if block != "" else "Purchase"
			if status.begins_with("Need "):
				status = "Insufficient funds"
			var color := GOLD if block == "" else (CYAN if block in ["Owned", "Maxed"] else MUTED)
			_label(b, status, 550, 12 if price != "" else 26, 233, 30, 15, color, HORIZONTAL_ALIGNMENT_RIGHT)
			_label(b, price, 550, 42, 233, 25, 14, MUTED, HORIZONTAL_ALIGNMENT_RIGHT)


func _defense() -> void:
	var ev: Node = campaign.events
	_note("Protect travel and resupply at captured outposts. Winning a defense repairs damage.")
	var op: Dictionary = campaign.nearest_outpost(campaign.player.global_position)
	var id: String = op.id
	_label(frame, str(op.name).to_upper(), 332, 168, 790, 38, 22, CYAN)
	_label(frame, ev.stakes(id), 332, 216, 800, 32, 19)
	if ev.at_risk(op):
		_label(frame, "Post a reserve to cover one failed or unattended defense.", 332, 258, 805, 36, 17, MUTED)
		var ready: bool = ev.reserves.has(id)
		var b := _button(frame, "Reserve posted" if ready else "Post reserve   /   %d salvage" % ev.RESERVE_COST, func():
			if ev.reinforce(id):
				_show("defense", "", "Reserve posted at %s" % op.name), 380, 56, false, ready or campaign.salvage_banked < ev.RESERVE_COST)
		b.position = Vector2(332, 310) * u
		actions.reserve = b
	else:
		_label(frame, "Permanent base   /   Travel and supplies stay available.", 332, 258, 805, 36, 17, MUTED)
		_label(frame, "During raids, intercept the column or defend the perimeter.", 332, 312, 805, 36, 17, CYAN)
	_box(frame, 332, 399, 828, 1, LINE)
	if ev.first_night == "pending":
		_label(frame, "FIRST NIGHT    /    OPTIONAL", 332, 424, 812, 35, 20, GOLD)
		_label(frame, "Volunteer at %s before dawn." % ev.first_night_base(), 332, 470, 810, 31, 20)
		_label(frame, "3 scouts  ·  Intercept before they take the base  ·  +%d salvage and %d cores" % [
			ev.FN_SALVAGE, ev.FN_CORES], 332, 512, 820, 34, 17, CYAN)
		_label(frame, "Skip, withdraw or fall in battle and the garrison takes over. No outpost damage.", 332, 553, 825, 34, 16, MUTED)
		var join := _button(frame, "Volunteer", func():
			if ev.accept_first_night():
				ui.main.resume_game(), 242, 56, true, not ev.can_volunteer())
		join.position = Vector2(332, 625) * u
		actions.volunteer = join
	elif ev.raid != null:
		_label(frame, "COUNTERATTACK   /   " + str(campaign.outpost(ev.raid.outpost).name), 332, 425, 820, 40, 21, GOLD)
		_label(frame, ev.stakes(ev.raid.outpost), 332, 475, 820, 32, 18)
	else:
		_label(frame, "No defense requested", 332, 424, 800, 38, 20, MUTED)
		if not campaign.hives.is_empty():
			_label(frame, "Each hive you clear reduces the chance of a night attack.", 332, 470, 800, 32, 17, CYAN)


func _wait_options() -> void:
	var why: String = campaign.wait_blocked()
	_note("Choose when to resume. Enemies stay at their posts while you wait." if why == "" else "Wait unavailable · " + why)
	var colors := [Color("eca985"), GOLD, Color("db91aa"), Color("8ebafa")]
	for i in 4:
		var phase: String = ["dawn", "day", "dusk", "night"][i]
		var b := _button(frame, "", func():
			if campaign.wait_until(phase):
				ui.main.resume_game()
			else:
				_show("wait", phase, campaign.wait_blocked()), 195, 235, false, why != "")
		b.position = Vector2(332 + i * 211, 192) * u
		actions[phase] = b
		var tint: Color = colors[i]
		b.draw.connect(func():
			var p := Vector2(97, 93) * u
			var r := 30 * u
			b.draw_circle(p, r, tint, true, -1, true)
			if phase == "night":
				b.draw_circle(p + Vector2(10, -9) * u, r * 0.9, PANEL, true, -1, true)
			elif phase != "day":
				b.draw_rect(Rect2(p - Vector2(r, 0), Vector2(2 * r, r)), PANEL)
				for j in 3:
					var d := Vector2(0, j * 8) * u
					var w := Vector2(45 - j * 12, 0) * u
					b.draw_line(p + d - w, p + d + w, tint, 2 * u)
			else:
				for j in 12:
					var d := Vector2.from_angle(j * TAU / 12)
					b.draw_line(p + d * 38 * u, p + d * 46 * u, tint, 2 * u, true))
		_label(b, phase.capitalize(), 0, 161, 195, 39, 22, tint, HORIZONTAL_ALIGNMENT_CENTER)
	_box(frame, 332, 486, 828, 1, LINE)
	_label(frame, "Difficulty", 332, 525, 480, 39, 23)
	_label(frame, "Completion uses the easiest setting played.", 332, 570, 510, 30, 16, MUTED)
	var difficulty := _button(frame, campaign.difficulty.capitalize() + "   ›", func():
		var order := Difficulty.ORDER
		campaign.set_difficulty(order[(order.find(campaign.difficulty) + 1) % order.size()])
		_show("wait", "difficulty"), 258, 58)
	difficulty.position = Vector2(902, 535) * u
	actions.difficulty = difficulty


func _flights() -> void:
	var pad: bool = campaign.at_pad()
	_note("Choose a destination to board the dropship." if pad else "Go to the landing pad to board a dropship.")
	var i := 0
	for f in campaign.flights():
		var id := str(f.id)
		var locked: bool = f.block != "" or not pad
		var b := _button(frame, "", func():
			if not campaign.fly(id):
				_show("fly", id, "Flight unavailable."), 404, 219, false, locked)
		b.position = Vector2(332 + (i % 2) * 424, 166 + floori(i / 2.0) * 237) * u
		actions[id] = b
		var art := TextureRect.new()
		art.texture = Levels.card_texture(ui.main.Zones.info(id).level)
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		art.mouse_filter = MOUSE_FILTER_IGNORE
		art.modulate = Color("91a1ad") if locked else Color.WHITE
		b.add_child(art)
		_place(art, 2, 2, 400, 132)
		_label(b, f.name, 16, 140, 365, 32, 21)
		_label(b, f.block if f.block != "" else ("Board  ›" if pad else "Route open"), 16, 173, 374, 33, 15, MUTED if f.block != "" else CYAN)
		i += 1
	var keys := PackedStringArray(campaign.keys.map(func(k): return str(k).capitalize()))
	_label(frame, "Zone keys    " + (", ".join(keys) if keys.size() else "None collected"), 332, 665, 820, 38, 17, MUTED)
