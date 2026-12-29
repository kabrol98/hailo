extends "res://scripts/campaign/field_screen.gd"
## North-up campaign map. Terrain, buildings and icons all share the same
## world-to-screen transform. Marker sizes stay legible at every zoom.
const Gamepad = preload("res://scripts/gamepad.gd")
const Relief = preload("res://scripts/campaign/relief.gdshader")
const SIDE := 700.0
const PALETTES := {
	"jungle": ["1e443e", "709367", "15507a"],
	"desert": ["684736", "c9965a", "326879"],
	"frost": ["304757", "a4c2ce", "22648a"],
	"meridian": ["162837", "435564", "214758"],
	"hulk": ["322437", "79516b", "79364d"],
}
var relief: ShaderMaterial
var land: ColorRect
var overlay: Control
var span: float
var zoom := 1.0
var center := Vector2.ZERO
var drag := false
var press_at := Vector2.ZERO
var origin := Vector2.ZERO
var structures: Array[PackedVector2Array] = []
var hits: Array = []
var occupied: Array[Rect2] = []
var rows := {}
var details: Control
var hint: Label


func open() -> void:
	campaign = ui.main.campaign
	zoom = 1.0
	center = Vector2.ZERO
	drag = false
	var arena: Node = campaign.arena
	span = (arena.half + 8.0) * 2.0
	var n: int = arena.grid_half * 2 + 1
	var city: bool = campaign.zone == "meridian"
	relief = ShaderMaterial.new()
	relief.shader = Relief
	relief.set_shader_parameter("span", span)
	relief.set_shader_parameter("city", city)
	relief.set_shader_parameter("arid", campaign.zone == "desert")
	# a zone that climbs: its shades run over its own heights, and ground out
	# of the player's reach (`beyond`, see Frost) falls back into the dark
	if arena.get("relief_range") != null:
		relief.set_shader_parameter("rise", arena.relief_range)
		relief.set_shader_parameter("beyond", _field(roundi(sqrt(arena.beyond.size())), arena.beyond))
	relief.set_shader_parameter("elevation", _field(n, arena.heights))
	relief.set_shader_parameter("trail", _field(n, arena.wet_mask if city else arena.path_mask))
	relief.set_shader_parameter("water", _field(n, arena.path_mask if city else arena.wet_mask))
	for i in 3:
		var c := Color(PALETTES[campaign.zone][i])
		relief.set_shader_parameter(["low", "high", "basin"][i], Vector3(c.r, c.g, c.b))
	_footprints(arena, city)
	_layout()


func _field(n: int, values: PackedFloat32Array) -> ImageTexture:
	return ImageTexture.create_from_image(Image.create_from_data(n, n, false, Image.FORMAT_RF, values.to_byte_array()))


static func _xz(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z)


func _footprints(arena: Node, city: bool) -> void:
	structures.clear()
	if city and arena.get("footprints") != null:   # blocks that aren't squared to the map
		structures.assign(arena.footprints)
		return
	if city:
		for r: Rect2 in arena.solid_rects:
			structures.append(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]))
		return
	for body in arena.nav_region.get_children():
		if not body is StaticBody3D or body.get_child_count() == 0:
			continue
		var shape := body.get_child(0) as CollisionShape3D
		if shape == null or not shape.shape is BoxShape3D:
			continue
		var d: Vector3 = shape.shape.size
		if d.x * d.z < 1.5 or maxf(d.x, d.z) > 70:
			continue
		var poly := PackedVector2Array()
		for v in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			poly.append(_xz(shape.to_global(Vector3(v.x * d.x, 0, v.y * d.z) * 0.5)))
		if absf((poly[1] - poly[0]).cross(poly[3] - poly[0])) > 0.1:
			structures.append(poly)


func _build() -> void:
	_clear(frame)
	drag = false
	var area := Control.new()
	area.clip_contents = true
	area.gui_input.connect(_map_input)
	frame.add_child(area)
	_place(area, 20, 20, SIDE, SIDE)
	land = _box(area, 0, 0, SIDE, SIDE, Color.WHITE)
	land.material = relief
	relief.set_shader_parameter("unit", u)
	overlay = Control.new()
	overlay.mouse_filter = MOUSE_FILTER_IGNORE
	area.add_child(overlay)
	overlay.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	overlay.draw.connect(_draw_overlay)
	_project()
	_label(frame, "◆  Objective", 22, 721, 132, 37, 15, CYAN)
	_label(frame, "■  Fast travel", 160, 721, 138, 37, 15)
	_label(frame, "●  Blight", 302, 721, 108, 37, 15, PINK)
	hint = _label(frame, "Scroll to zoom    /    Drag to pan", 430, 721, 290, 37, 15, MUTED, HORIZONTAL_ALIGNMENT_RIGHT)
	_label(frame, "ZONE MAP", 757, 24, 164, 28, 15, CYAN)
	_label(frame, campaign.clock.text(), 900, 24, 265, 28, 15, MUTED, HORIZONTAL_ALIGNMENT_RIGHT)
	_label(frame, ui.main.Zones.info().name, 754, 55, 310, 54, 35)
	var pct: int = campaign.completion()
	_label(frame, "%d%% cleared" % pct, 1026, 66, 140, 36, 16, MUTED, HORIZONTAL_ALIGNMENT_RIGHT)
	_box(frame, 758, 121, 408, 4, LINE)
	_box(frame, 758, 121, 408 * pct / 100.0, 4, CYAN)
	details = Control.new()
	frame.add_child(details)
	_sidebar()
	var back := _button(frame, "Close map", ui.main.resume_game, 408, 52)
	back.position = Vector2(758, 682) * u
	for i in 3:
		var factor: float = [0.8, 1.25, 0.0][i]
		var b := _button(area, ["−", "+", "Reset"][i], func():
			_zoom_at(zoom * factor, _point(_xz(campaign.player.global_position))), 76 if i == 2 else 42, 42, false, false, 16 if i == 2 else 23)
		b.position = Vector2(512 + 48 * i, 640) * u


func _sidebar() -> void:
	_clear(details)
	rows.clear()
	var o: Node = campaign.tracked
	_box(details, 758, 146, 408, 117, PANEL)
	_box(details, 758, 146, 3, 117, GOLD)
	_label(details, "TRACKING", 776, 157, 260, 22, 13, GOLD)
	_label(details, o.title if o else "No objective selected", 775, 181, 376, 31, 21)
	if o:
		_label(details, _distance(o.center), 1040, 157, 108, 22, 16, GOLD, HORIZONTAL_ALIGNMENT_RIGHT)
		var step := _label(details, o.step_text(), 776, 212, 377, 45, 15, MUTED)
		step.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var list := _scroll(758, 279, 416, 382)
	list.get_parent().reparent(details, false)
	var ev: Node = campaign.events
	if ev.raid != null:
		_section(list, "DEFEND   /   " + str(campaign.outpost(ev.raid.outpost).name), GOLD)
		_section(list, ev.raid.status(), TEXT)
		_section(list, "Incoming from " + ev.raid.source_name, PINK)
		_section(list, "Stop all three scouts" if ev.raid.training else "Garrison can stop two raiders", CYAN)
		_section(list, ev.stakes(ev.raid.outpost), TEXT)
	elif ev.first_night == "pending":
		_section(list, "FIRST NIGHT   /   Optional until dawn", CYAN)
		_section(list, "Join at %s terminal" % ev.first_night_base(), TEXT)
		_section(list, "No penalty for skipping", MUTED)
	_section(list, "OBJECTIVES", CYAN)
	var objectives: Array = campaign.open_objectives()
	if objectives.is_empty():
		_section(list, "No open objectives", MUTED)
	for item in objectives:
		var active: bool = item == o
		var b := _button(list, "", _track.bind(item), 0, 48, active)
		rows[item.id] = b
		_label(b, "◆   " + item.title, 13, 0, 291, 48, 16, INK if active else TEXT)
		_label(b, _distance(item.center), 302, 0, 80, 48, 15, INK if active else CYAN, HORIZONTAL_ALIGNMENT_RIGHT)
	_section(list, "FAST TRAVEL", CYAN)
	var reason: String = campaign.travel_blocked()
	if reason != "":
		_section(list, reason, GOLD)
	for p in campaign.travel_points():
		var status := ""
		if campaign.outpost_state(p.id) == "damaged":
			status = "   ·   Damaged, reserve" if ev.reserves.has(p.id) else "   ·   Damaged"
		elif ev.reserves.has(p.id):
			status = "   ·   Reserve"
		var b := _button(list, "   ■   " + p.name + status, _travel.bind(p.id), 0, 48, false, reason != "")
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		rows[p.id] = b


func _section(list: Control, title: String, color: Color) -> void:
	var l := _label(list, title, 0, 0, 380, 31, 15, color)
	l.custom_minimum_size.y = 31 * u


func _distance(at: Vector3) -> String:
	return "%d m" % roundi(_xz(at - campaign.player.global_position).length())


func _track(o: Node) -> void:
	campaign.track(o)
	if zoom > 1.0:
		center = _xz(o.center)
	_project()
	_sidebar()
	rows[o.id].grab_focus()


func _travel(id: String) -> void:
	if campaign.travel_blocked() == "":
		ui.main.resume_game()
		campaign.travel(id)


func _scale() -> float:
	return overlay.size.x * zoom / span


func _point(world: Vector2) -> Vector2:
	return overlay.size * 0.5 + (world - center) * _scale()


func _project() -> void:
	var bound := Vector2.ONE * span * 0.5 * (1.0 - 1.0 / zoom)
	center = center.clamp(-bound, bound)
	land.size = overlay.size * zoom
	land.position = _point(Vector2.ZERO) - land.size * 0.5
	overlay.queue_redraw()


func _zoom_at(value: float, pos: Vector2) -> void:
	var offset := pos - overlay.size * 0.5
	var target := center + offset / _scale()
	zoom = clampf(value, 1.0, 4.0)
	center = target - offset / _scale()
	_project()


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or campaign == null or event.is_echo():
		return
	var step := int(event.is_action_pressed("tab_next")) - int(event.is_action_pressed("tab_prev"))
	if step != 0:
		_zoom_at(zoom * (1.25 if step > 0 else 0.8), _point(_xz(campaign.player.global_position)))
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if not is_visible_in_tree() or campaign == null:
		return
	hint.text = "LB / RB zoom    /    Right stick pans" if Gamepad.active else "Scroll to zoom    /    Drag to pan"
	if zoom <= 1.0:
		return
	var stick := Input.get_vector("look_left", "look_right", "look_up", "look_down", 0.22)
	if not stick.is_zero_approx():
		center += stick * span * delta / zoom
		_project()


func _map_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion and drag:
		center = origin - (e.position - press_at) / _scale()
		_project()
	elif e is InputEventMouseButton:
		if e.pressed and e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			_zoom_at(zoom * (1.25 if e.button_index == MOUSE_BUTTON_WHEEL_UP else 0.8), e.position)
		elif e.button_index == MOUSE_BUTTON_LEFT:
			if e.pressed:
				press_at = e.position
				origin = center
			elif drag and press_at.distance_to(e.position) < 5 * u:
				_pick(e.position)
			drag = e.pressed


func _pick(p: Vector2) -> void:
	var best := INF
	var id := ""
	for h in hits:
		if h.rect.has_point(p) and p.distance_to(h.rect.get_center()) < best:
			best = p.distance_to(h.rect.get_center())
			id = h.id
	if rows.has(id) and not rows[id].disabled:
		# Travel always needs confirmation in the list.
		if campaign.by_id.has(id) and campaign.by_id[id] in campaign.open_objectives():
			_track(campaign.by_id[id])
		else:
			rows[id].grab_focus()


func _draw_overlay() -> void:
	var matrix := Transform2D(0, _point(Vector2.ZERO)).scaled_local(Vector2.ONE * _scale())
	for t in campaign.arena.tree_spots:
		var pt := _point(t)
		if overlay.get_rect().has_point(pt):
			overlay.draw_circle(pt, 1.5 * _scale(), Color(0.01, 0.09, 0.07, 0.4))
			overlay.draw_circle(pt - Vector2.ONE * 0.55 * _scale(), _scale(), Color(0.4, 0.64, 0.45, 0.3))
	for poly in structures:
		var points: PackedVector2Array = matrix * poly
		overlay.draw_colored_polygon(points, Color("172f37"))
		points.append(points[0])
		overlay.draw_polyline(points, Color("98aeaa"), maxf(1, u * 0.7), true)
	var badges := {}
	for pk in campaign.blight.pockets:
		if pk.level <= 0.01:
			continue
		var area: PackedVector2Array = matrix * pk.poly
		overlay.draw_colored_polygon(area, Color(0.85, 0.16, 0.32, 0.08 * pk.level))
		for i in area.size():
			overlay.draw_dashed_line(area[i-1], area[i], Color(PINK, 0.48 * pk.level), u, 5 * u)
		badges[pk.owner] = "Blight %d%%" % roundi(100 * pk.level)
	var me := _point(_xz(campaign.player.global_position))
	if campaign.tracked:
		overlay.draw_dashed_line(me, _point(_xz(campaign.tracked.center)), GOLD, 1.8 * u, 7 * u)
	hits.clear()
	occupied = [Rect2(me - Vector2.ONE * 17 * u, Vector2.ONE * 34 * u),
		Rect2(505 * u, 635 * u, 193 * u, 60 * u), Rect2(0, 0, 55 * u, 63 * u)]
	occupied.append(Rect2(0, 640 * u, 185 * u, 60 * u))
	var labels := []
	var raid = campaign.events.raid
	if raid != null and raid.route.size() >= 2:
		var trail := PackedVector2Array()
		for pos in raid.route:
			trail.append(_point(_xz(pos)))
		overlay.draw_polyline(trail, PINK, 2.5 * u, true)
		_pin(_point(_xz(raid.front)), "raid", "▲", PINK, "Raiding party", labels)
	var travel_ids := {}
	for p in campaign.travel_points():
		travel_ids[p.id] = true
		var ev: Node = campaign.events
		var color := TEXT
		if ev.raid != null and ev.raid.outpost == p.id:
			color = GOLD
		elif ev.first_night == "pending" and ev.cfg.first_night.outpost == p.id:
			color = CYAN
		_pin(_point(_xz(p.at)), p.id, "■", color, p.name, labels)
	for o in campaign.objectives:
		if travel_ids.has(o.id):
			continue
		if o.revealed and o.get("road") is Array:
			var road := PackedVector2Array()
			for pos in o.road:
				road.append(_point(_xz(pos)))
			if road.size() >= 2:
				overlay.draw_polyline(road, CYAN, 2 * u, true)
		var known: bool = o.revealed
		var done: bool = o.is_complete()
		var color := GOLD if o == campaign.tracked else (CYAN if known and not done else MUTED)
		var at := _point(_xz(o.center))
		_pin(at, o.id, "✓" if done else ("◆" if known else "?"), color, o.title if known and not done else "", labels)
		if badges.has(o.id):
			labels.append([at, "", badges[o.id], PINK])
	for entry in labels:
		_caption(entry[0], entry[1], entry[2], entry[3])
	var f := _xz(-campaign.player.global_transform.basis.z).normalized()
	var arrow := PackedVector2Array([me + f * 16 * u, me + f.rotated(2.4) * 14 * u, me - f * 4 * u, me + f.rotated(-2.4) * 14 * u])
	overlay.draw_circle(me, 18 * u, INK)
	overlay.draw_colored_polygon(arrow, GOLD)
	overlay.draw_circle(Vector2(30, 32) * u, 21 * u, INK)
	_text_at(Vector2(30, 32) * u, "N", 17, TEXT)
	var m := 50 if zoom < 2 else 20
	var w := m * _scale()
	overlay.draw_rect(Rect2(12 * u, 647 * u, w + 24 * u, 41 * u), Color(INK, 0.88))
	_text_at(Vector2(24 * u + w * 0.5, 662 * u), "%d m" % m, 14, TEXT)
	overlay.draw_line(Vector2(24, 678) * u, Vector2(24 * u + w, 678 * u), TEXT, u * 2)


func _text_at(at: Vector2, title: String, sz: int, color: Color) -> void:
	var font := ThemeDB.fallback_font
	var h := roundi(sz * u)
	var d := font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, h)
	overlay.draw_string(font, (at - d * 0.5 + Vector2.DOWN * font.get_ascent(h)).round(), title, HORIZONTAL_ALIGNMENT_LEFT, -1, h, color)


func _pin(at: Vector2, id: String, icon: String, color: Color, title: String, labels: Array) -> void:
	if not overlay.get_rect().grow(8 * u).has_point(at):
		return
	# A player standing on a travel point otherwise hides its icon.
	if color == TEXT and occupied[0].grow(10 * u).has_point(at):
		var shift := Vector2(-35 if at.x > overlay.size.x * 0.5 else 35, 0) * u
		overlay.draw_line(at, at + shift, TEXT, 1.5 * u)
		at += shift
	var r := 13.0 if color != MUTED else 10.0
	overlay.draw_circle(at, r * u, INK, true, -1, true)
	overlay.draw_circle(at, r * u, color, false, u, true)
	_text_at(at, icon, 16 if color != MUTED else 13, color)
	var rect := Rect2(at - Vector2.ONE * r * u, Vector2.ONE * r * u * 2)
	occupied.append(rect)
	if rows.has(id):
		hits.append({"id": id, "rect": rect.grow(3 * u)})
	if title != "":
		var entry := [at, id, title, color]
		if color == GOLD:
			labels.push_front(entry)
		else:
			labels.append(entry)


func _caption(at: Vector2, id: String, title: String, color: Color) -> void:
	var width := ThemeDB.fallback_font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(15 * u)).x + 16 * u
	var d := Vector2(width, 26 * u)
	for offset in [Vector2(0, -31 * u), Vector2(0, 31 * u), Vector2(width * 0.5 + 17 * u, 0), Vector2(-width * 0.5 - 17 * u, 0)]:
		var rect := Rect2(at + offset - d * 0.5, d)
		if not overlay.get_rect().encloses(rect) or occupied.any(func(other): return other.intersects(rect)):
			continue
		occupied.append(rect.grow(u * 2))
		overlay.draw_rect(rect, Color(INK, 0.92))
		_text_at(rect.get_center(), title, 15, color)
		if rows.has(id):
			hits.append({"id": id, "rect": rect})
		return
