## Field guide for the actual game scenes, including the separate damage targets.
## Share Shearjaw's light rig, material inspector and transport controls.
extends "res://scripts/field_guide/viewer.gd"

const Voices = preload("res://scripts/thorn_audio.gd")
const Colony = preload("res://scripts/thorn/creature.gd")
const CAST := [
	{
		"kind": "trooper", "name": "Cleftcrest", "role": "Trooper", "weapon": "Repeater",
		"note": "It backs away to recharge.\nClose the gap before the\nshield comes back.",
		"extent": 1.88, "center": Vector3(0.06, 0.917, 0), "face": Vector3(0.282, 1.567, 0),
	},
	{
		"kind": "stalker", "name": "Shearjaw", "role": "Stalker", "weapon": "Spitter",
		"note": "Watch the shoulders. When\nthey drop, step sideways to\ndodge the leap.",
		"extent": 1.27, "center": Vector3(0.055, 0.636, 0), "face": Vector3(0.516, 0.865, 0),
	},
	{
		"kind": "bulwark", "name": "Cragback", "role": "Bulwark", "weapon": "Spore Launcher",
		"note": "Stay clear of its fists. Move\nbetween volleys to keep the\nmortar off your trail.",
		"extent": 2.74, "center": Vector3(0.04, 1.31, 0), "face": Vector3(0.43, 2.255, 0),
	},
	{
		"kind": "lancer", "name": "Needlewing", "role": "Lancer", "weapon": "Lance",
		"note": "The beam steadies at the\nsecond tone. Break sight\nbefore the shot.",
		"extent": 2.13, "center": Vector3(0, 1.295, 0), "face": Vector3(0.28, 1.703, 0),
	},
	{
		"kind": "howler", "name": "Reedcall", "role": "Howler", "weapon": "Alarm",
		"note": "Cut it off on the way to the\nalarm spore. One call can\nwake the entire hive.",
		"extent": 1.73, "center": Vector3(0.06, 0.825, 0), "face": Vector3(0.433, 1.36, 0),
	},
	{
		"kind": "sentry", "name": "Bellmaw", "role": "Sentry", "weapon": "Spore burst",
		"note": "Circle behind its firing arc.\nThe bright growth on its\nback is vulnerable.",
		"extent": 2.49, "center": Vector3(0, 1.176, 0), "face": Vector3(0.336, 1.816, 0),
	},
	{
		"kind": "brood_mother", "name": "Brood Mother", "role": "Jungle", "weapon": "Egg sacs",
		"note": "Strip the four sacs along\nher flanks. Each intact sac\nprotects the body.",
		"extent": 7.48, "center": Vector3(-0.245, 2.42, 0), "face": Vector3(3.15, 2.52, 0),
	},
	{
		"kind": "rime", "name": "Rime", "role": "Frost", "weapon": "Shockwave",
		"note": "Crack a plate and fire into\nthe glowing core. Jump as\nthe ring crosses the ice.",
		"extent": 3.10, "center": Vector3(0.04, 1.45, 0), "face": Vector3(0.427, 2.28, 0),
	},
	{
		"kind": "lancer_spire", "name": "Lancer Spire", "role": "Desert", "weapon": "Pylons",
		"note": "Break the three pylons,\nthen shoot the core when\nthe petals open.",
		"extent": 16.5, "center": Vector3(0, 7.82, 0), "face": Vector3(0, 6.77, 0),
	},
	{
		"kind": "spine", "name": "The Spine", "role": "Meridian", "weapon": "Roots",
		"note": "Sever one root per floor.\nDodge the lash and climb\nto the exposed crown.",
		"extent": 26.6, "center": Vector3(-0.81, 12.64, 7.5), "face": Vector3(-3, 21.8, 4),
	},
	{
		"kind": "colossus", "name": "Thorn Colossus", "role": "The Hulk", "weapon": "Knees",
		"note": "Shoot all four knees to\nbring it down. Destroy the\npylons around the chamber.",
		"extent": 21.1, "center": Vector3(-0.45, 7.25, 0), "face": Vector3(7.15, 9.84, 0),
	},
]
const ACTION_ORDER := [
	"Idle", "Guard", "Walk", "Run", "Glide", "StrafeLeft", "StrafeRight", "Backstep", "Gather",
	"Leap", "Land", "Rake", "Shoot", "Charge", "Fire", "Lob", "Slam", "Stomp", "Howl", "Spit", "Open",
	"Focus", "Lash", "Stagger", "Hit", "Topple", "Death",
]
const SUPPORT := ["Walk", "Run", "StrafeLeft", "StrafeRight", "Backstep"]
# Keep toe tips, hovering fins and shoulder guns clear of both control bars.
const FIT_BODY := {
	"trooper": 1.09, "stalker": 1.17, "bulwark": 1.18, "lancer": 1.01, "howler": 1.09,
	"sentry": 1.18, "brood_mother": 1.11, "rime": 1.18, "lancer_spire": 1.19,
	"spine": 1.21, "colossus": 1.21,
}
const DETAIL := {
	"trooper": 1.70, "stalker": 1.69, "bulwark": 1.92, "lancer": 1.97, "howler": 1.82,
	"sentry": 1.88, "brood_mother": 1.51, "rime": 1.99, "lancer_spire": 1.08,
	"spine": 0.98, "colossus": 1.13,
}
const MIST := Color("889ca2")
const MINT := Color("b3edc9")
const RULE := Color(0.72, 0.85, 0.85, 0.21)
var number := 0
var kind := ""
var entry: Dictionary
var pieces: Dictionary
var exposed := false
var skull := -1
var face_point := Vector3.ZERO
var light_level := 1.0
var foley_events := []
var impact := AudioStreamPlayer.new()


func _ready() -> void:
	_setup_studio()
	add_child(impact)
	impact.volume_db = -8.0
	select_species(0)


func select_species(i: int) -> void:
	number = wrapi(i, 0, CAST.size())
	entry = CAST[number]
	kind = entry.kind
	if model:
		model.free()
		pieces.clear()
	exposed = false
	var path := "res://assets/thorn/%s.scn" % kind
	if kind == "stalker":
		path = "res://assets/shearjaw/Shearjaw.scn"
	var scene: PackedScene = load(path)
	model = scene.instantiate()
	# Normalize the framing only. The specimen's proportions, anchors and
	# attachments stay in the same units as the game.
	model.scale = Vector3.ONE * (1.27 / float(entry.extent))
	model.position = -Vector3(entry.center.x, 0, entry.center.z) * model.scale.x
	_attach_subject(kind == "stalker")
	_mount_gun(Colony.Weapons.ENEMY_WEAPON.get(kind, ""))
	if discharge and Colony.COLORS.has(kind):
		discharge.tint(Colony.COLORS[kind], 1.46 if kind == "bulwark" else 0.85)
	elif discharge and kind == "brood_mother":
		discharge.tint(Color("ffaa44"), 2.5)
	light_level = charge.emission_energy_multiplier
	var components: Dictionary = scene.get_meta("parts", {})
	for key: String in components:
		var attachment := BoneAttachment3D.new()
		var bone := rig.find_bone(key)
		attachment.bone_name = key
		rig.add_child(attachment)
		var piece := MeshInstance3D.new()
		piece.mesh = components[key]
		piece.basis = rig.get_bone_global_rest(bone).basis.inverse()
		attachment.add_child(piece)
		pieces[key] = piece
	skull = rig.find_bone("Skull")
	if skull >= 0:
		face_point = rig.get_bone_global_rest(skull).affine_inverse() * Vector3(entry.face)
	clips = []
	for key in ACTION_ORDER:
		if player.has_animation(key):
			clips.append(key)
	select_clip(0)
	change_view("Orbit")
	set_finish(finish)
	_show_parts()


func _show_parts() -> void:
	for key: String in pieces:
		var part: MeshInstance3D = pieces[key]
		if key.begins_with("Core"):
			part.visible = exposed
		elif key == "Pearl":
			part.visible = true
		else:
			part.visible = not exposed
	queue_redraw()


func set_finish(key: String) -> void:
	super.set_finish(key)
	for piece: MeshInstance3D in pieces.values():
		piece.material_override = mesh.material_override


func select_clip(i: int) -> void:
	index = wrapi(i, 0, clips.size())
	var clip: String = clips[index]
	player.play(clip, 0.0)
	duration = player.get_animation(clip).length
	_make_cues(clip)
	seek(0.0)


func _make_cues(clip: String) -> void:
	foley_events.clear()
	var jaw: Dictionary = model.get_meta("sounds", {})
	if clip in SUPPORT:
		var tread: AudioStream = jaw.get("step", Voices.sample(kind, "move"))
		for time in [0.0, 0.5]:
			foley_events.append([time * duration, tread, false])
	elif clip == "Shoot":
		foley_events = [[0.0, jaw.clack, false], [0.094, jaw.fire, true]]
	elif clip in ["Charge", "Fire", "Lob", "Spit", "Howl"] and Colony.ACTIONS.has(kind):
		var when := 0.19 if clip == "Howl" else 0.0
		if clip == "Fire" and kind == "lancer":
			foley_events.append([when, Voices.sample(kind, "ready"), false])
		else:
			foley_events.append([when, Colony.ACTIONS[kind], false])
	elif clip in ["Slam", "Stomp", "Topple", "Death"]:
		foley_events.append([0.0, Voices.sample(kind, "pain"), false])
		var hit: float = {"Slam": 0.50, "Stomp": 0.75}.get(clip, duration * 0.72)
		var sample := preload("res://assets/audio/thorn/shell_fall.wav") if clip == "Death" else preload("res://assets/audio/thorn/ground.wav")
		foley_events.append([hit, sample, true])
	elif kind == "stalker" and clip in ["Leap", "Land", "Rake", "Gather"]:
		var cue: String = {"Leap": "launch", "Land": "landing", "Rake": "slash", "Gather": "snarl"}[clip]
		foley_events.append([0.0, jaw[cue], false])
	else:
		var cue := "idle"
		if clip in ["Hit", "Stagger"]:
			cue = "pain"
		elif clip not in ["Idle", "Guard"]:
			cue = "move"
		foley_events.append([0.0, Voices.sample(kind, cue), false])


func _sync_sound() -> void:
	foley.stop()
	impact.stop()
	_play_cues(playhead - 0.001, playhead)


func _play_cues(start: float, stop: float) -> void:
	if not audible or not running or DisplayServer.get_name() == "headless":
		return
	for cue: Array in foley_events:
		if start < cue[0] and stop >= cue[0]:
			var voice := impact if cue[2] else foley
			voice.stream = cue[1]
			voice.pitch_scale = rate
			voice.play()


func seek(t: float, playback := false) -> void:
	if playback:
		if t < playhead:
			_play_cues(playhead, duration)
			_play_cues(-0.001, t)
		else:
			_play_cues(playhead, t)
	super.seek(t, playback)


func _pressure() -> void:
	if kind == "stalker":
		super._pressure()
		return
	var age := 1.0
	var signal_amount := 0.0
	if finish == "Lit":
		match clips[index]:
			"Charge", "Focus":
				signal_amount = smoothstep(0.0, duration, playhead)
			"Spit", "Lob", "Fire":
				age = playhead
				signal_amount = 1.0 - smoothstep(0.04, 0.19, age)
			"Howl":
				signal_amount = smoothstep(0.0, 0.19, playhead) * (1.0 - smoothstep(0.30, 0.92, playhead))
	charge.emission_energy_multiplier = light_level + 5.5 * signal_amount
	if discharge:
		discharge.expose(signal_amount, age)
	_work_gun(age if age < 1.0 else 9.0)


func step(direction: int) -> void:
	running = false
	var fps := 48.0 if kind == "stalker" else 60.0
	seek((roundf(playhead * fps) + direction) / fps)


func change_view(key: String) -> void:
	super.change_view(key)
	if key == "Head":
		distance = DETAIL[kind]
	if kind == "spine":
		angle -= PI / 2
	elif kind == "colossus" and key == "Orbit":
		elevation = 0.235
	_frame()


func _frame() -> void:
	if not is_instance_valid(model) or clips.is_empty():
		return
	var target := model.to_global(entry.center)
	var d := distance
	if view == "Head":
		target = model.to_global(entry.face)
		if skull >= 0:
			target = rig.to_global(rig.get_bone_global_pose(skull) * face_point)
	else:
		d *= maxf(1.0, 1.68 * size.y / maxf(1.0, size.x))
		d *= float(FIT_BODY[kind])
		target.y += float({"lancer": 0.092, "spine": 0.143, "brood_mother": -0.052,
			"bulwark": 0.029, "colossus": -0.038, "rime": 0.027}.get(kind, 0.0))
		match clips[index]:
			"Death", "Topple":
				d *= 1.10
				var descent := 0.083 if kind == "rime" else 0.165
				target.y -= descent * smoothstep(0.20, 0.77, playhead / duration)
			"Guard", "Rake", "Slam", "Stomp", "Leap":
				d *= 1.12
				target.y += 0.088
	var back := Vector3(cos(angle) * cos(elevation), sin(elevation), sin(angle) * cos(elevation))
	if chrome:
		target.y -= 0.012 * d
	target += pan
	camera.look_at_from_position(target + back * d, target)



func _timeline() -> Rect2:
	return Rect2(110, size.y - 119, size.x - 666, 32)


func _text_center(font: Font, label: String, at: Vector2, px: int, color: Color) -> void:
	var shift := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x * 0.5
	_text(font, label, at - Vector2(shift, 0), px, color)


func _draw() -> void:
	controls.clear()
	if not chrome:
		return
	var dark := Color(0.007, 0.029, 0.040, 0.94)
	var clear := Color(dark, 0.0)
	var w := size.x
	var h := size.y
	for pos: float in [0.0, w]:
		var a := Vector2(pos, 0)
		var b := Vector2(pos, h)
		var pad := Vector2(238 if pos == 0.0 else -216, 0)
		var fade := Vector2(470 if pos == 0.0 else -389, 0)
		var flank := Color(dark, 0.71 if view == "Head" or distance < 3.1 else 0.32)
		draw_polygon([a, a + pad, b + pad, b], [dark, flank, flank, dark])
		draw_polygon([a + pad, a + fade, b + fade, b + pad], [flank, clear, clear, flank])
	for pos: float in [0.0, h]:
		var a := Vector2(0, pos)
		var b := Vector2(w, pos)
		var fade := Vector2(0, 133 if pos == 0.0 else -213)
		draw_polygon([a, a + fade, b + fade, b], [dark, clear, clear, dark])
	# Split leaf insignia.
	var mark := Vector2(51, 37)
	for sign_x: int in [-1, 1]:
		var tip := mark + Vector2(18 * sign_x, -7)
		var stem := mark + Vector2(1.4 * sign_x, 18)
		var base := mark + Vector2(2 * sign_x, 5)
		draw_colored_polygon([tip, stem, base], MINT)
	draw_colored_polygon([mark + Vector2(0, -12), mark + Vector2(-4, -5),
		mark + Vector2(0, 3), mark + Vector2(4, -5)], MINT)
	_text(bold, "VERDANT HOLD", Vector2(86, 46), 18, WHITE)
	_text(mono, "/   FIELD GUIDE", Vector2(253, 45), 15, MINT)
	var middle := w * 0.5
	for i in VIEWS.size():
		var key: String = VIEWS[i]
		var x := middle + (i - 2) * 91
		var tint := _item(key, Rect2(x - 43, 19, 86, 41), view == key)
		_text_center(bold if view == key else sans, "Detail" if key == "Head" else key, Vector2(x, 46), 17, tint)
		if view == key:
			draw_line(Vector2(x - 18, 61), Vector2(x + 18, 61), GOLD, 2)
	for key: String in ["Spin", "Sound", "Hide"]:
		var x := w - float({"Spin": 254, "Sound": 167, "Hide": 80}[key])
		var active := (key == "Spin" and turning) or (key == "Sound" and audible)
		var tint := _item(key, Rect2(x - 41, 19, 82, 41), active)
		if key != "Hide":
			draw_circle(Vector2(x - 30, 40), 3.5, tint, active, -1.0 if active else 1.0, true)
		_text_center(sans, "Hide  H" if key == "Hide" else key, Vector2(x + 4, 46), 16, tint)
	draw_line(Vector2(41, 79), Vector2(w - 41, 79), RULE)
	_identification()
	_register()
	_transport()


func _identification() -> void:
	_text(mono, "%02d   /   %s" % [number + 1, entry.role.to_upper()], Vector2(45, 130), 16, GOLD)
	var px := 50
	while bold.get_string_size(entry.name, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > 336 and px > 32:
		px -= 1
	_text(bold, entry.name, Vector2(42, 194), px, WHITE)
	_text(mono, entry.weapon.to_upper(), Vector2(46, 229), 15, MINT)
	var y := 270.0
	for line in entry.note.split("\n"):
		_text(sans, line, Vector2(45, y), 19, SMOKE)
		y += 26
	_text(mono, "MOTION", Vector2(46, 383), 14, MIST)
	draw_line(Vector2(125, 377), Vector2(275, 377), RULE)
	y = 418.0
	var bottom := size.y - (153.0 if pieces.is_empty() else 229.0)
	var step_y := minf(42, (bottom - y) / maxf(1.0, clips.size() - 1.0))
	for i in clips.size():
		var clip: String = clips[i]
		var key := clip
		if clip.begins_with("Strafe"):
			key = "Strafe " + clip.trim_prefix("Strafe").to_lower()
		var tint := _item(clip, Rect2(35, y - step_y * 0.5, 252, step_y), i == index)
		if i == index:
			draw_rect(Rect2(35, y - 10, 3, 20), GOLD)
		_text(bold if i == index else sans, key, Vector2(48, y + 6), 18, tint)
		_text(mono, "%4.2f s" % player.get_animation(clip).length, Vector2(211, y + 5), 14, tint * Color(1, 1, 1, 0.76))
		y += step_y
	if not pieces.is_empty():
		var label: String = {
			"brood_mother": "Egg sacs", "rime": "Plates", "lancer_spire": "Pylon",
			"colossus": "Knees", "spine": "Roots",
		}[kind]
		var action := "Restore " if exposed else "Remove "
		var area := Rect2(45, size.y - 190, 227, 40)
		var tint := _item("Break", area, exposed)
		draw_rect(area, Color(tint, 0.40), false)
		_text_center(sans, action + label.to_lower(), area.get_center() + Vector2(0, 6), 17, tint)


func _register() -> void:
	var x := size.x - 262.0
	var y := 125.0
	var gap := minf(60, (size.y - 376.0) / (CAST.size() - 1))
	for i in CAST.size():
		if i == 0 or i == 6:
			if i == 6:
				y += 21
			var label := "THE COLONY" if i == 0 else "APEX"
			_text(mono, label, Vector2(x + 7, y + 5), 14, MIST)
			draw_line(Vector2(x + (112 if i == 0 else 60), y), Vector2(size.x - 44, y), RULE)
			y += 45
		var key: String = CAST[i].kind
		var active := number == i
		var rect := Rect2(x - 6, y - gap * 0.45, 234, gap * 0.90)
		var tint := _item(key, rect, active)
		if active:
			draw_rect(rect, Color(GOLD, 0.096))
			draw_rect(Rect2(rect.end.x - 3, y - 13, 3, 26), GOLD)
		_text(mono, "%02d" % (i + 1), Vector2(x + 8, y + 5), 14, tint if active else MIST)
		_text(bold if active else sans, CAST[i].name, Vector2(x + 45, y + 6), 19, tint)
		y += gap


func _transport() -> void:
	var y := size.y - 103.0
	var bar := _timeline()
	var play_color := _item("Play", Rect2(31, y - 23, 60, 46), running)
	if running:
		for x in [52, 63]:
			draw_rect(Rect2(x, y - 10, 5, 20), play_color)
	else:
		draw_colored_polygon([Vector2(52, y - 11), Vector2(52, y + 11), Vector2(70, y)], play_color)
	_item("Seek", bar)
	draw_line(Vector2(bar.position.x, y), Vector2(bar.end.x, y), Color(SMOKE, 0.48), 2)
	var at := lerpf(bar.position.x, bar.end.x, playhead / duration)
	for i in 21:
		var x := lerpf(bar.position.x, bar.end.x, i / 20.0)
		var tick := 7 if i % 5 == 0 else 4
		draw_line(Vector2(x, y - tick), Vector2(x, y - 2), Color(SMOKE, 0.44))
	draw_line(Vector2(bar.position.x, y), Vector2(at, y), GOLD, 3)
	draw_circle(Vector2(at, y), 7 if hover == "Seek" or drag == "Seek" else 5, GOLD, true, -1, true)
	_text(mono, "%05.2f  /  %05.2f s" % [playhead, duration], Vector2(bar.end.x + 26, y + 5), 16, WHITE)
	for i in RATES.size():
		var x := size.x - 267.0 + i * 91
		var key := str(RATES[i])
		var tint := _item(key, Rect2(x - 38, y - 20, 76, 40), rate == RATES[i])
		_text_center(mono, key.trim_suffix(".0") + "×", Vector2(x, y + 5), 16, tint)
	draw_line(Vector2(41, y + 35), Vector2(size.x - 41, y + 35), RULE)
	_text(mono, "DRAG  Orbit     RIGHT DRAG  Pan     WHEEL  Zoom     SPACE  Play     ← →  Step     R  Reset", Vector2(44, size.y - 28), 14, MIST)
	var x := size.x - 480.0
	for key: String in PASSES:
		var width := 66.0 if key == "Lit" else (115.0 if key == "Roughness" else 89.0)
		var tint := _item(key, Rect2(x, size.y - 55, width, 43), key == finish)
		_text_center(sans, key, Vector2(x + width * 0.5, size.y - 28), 16, tint)
		x += width


func _activate(key: String, x: float) -> void:
	for i in CAST.size():
		if key == CAST[i].kind:
			if i != number:
				select_species(i)
			return
	match key:
		"Sound":
			audible = not audible
			if audible and running:
				seek(0.0)
			else:
				_sync_sound()
				queue_redraw()
		"Break":
			exposed = not exposed
			_show_parts()
		"Hide":
			chrome = false
			hover = ""
			mouse_default_cursor_shape = CURSOR_ARROW
			_frame()
			queue_redraw()
		_:
			super._activate(key, x)
			impact.pitch_scale = rate


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.is_pressed():
		return
	match event.keycode:
		KEY_BRACKETLEFT: select_species(number - 1)
		KEY_BRACKETRIGHT: select_species(number + 1)
		KEY_B: _activate("Break", 0)
		_:
			super._unhandled_key_input(event)
			return
	get_viewport().set_input_as_handled()
