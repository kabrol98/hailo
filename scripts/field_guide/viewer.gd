## Orbit the packed Godot model. Every preview reads the exported tracks.
extends Control

const Filaments = preload("res://scripts/shearjaw/filaments.gd")
const Discharge = preload("res://scripts/shearjaw/discharge.gd")
const Ordnance = preload("res://scripts/thorn/ordnance.gd")
const CLIPS := [
	"Idle", "Alert", "Walk", "Run", "Gather", "Ambush", "Pounce", "Leap", "Land",
	"Guard", "Rake", "Swipe", "Shoot", "Hit", "Death"
]
const VIEWS := ["Orbit", "Head", "Front", "Profile", "Back"]
const PASSES := ["Lit", "Clay", "Color", "Normals", "Roughness"]
const RATES := [0.25, 0.5, 1.0]
const FIT := {"Guard": 1.17, "Rake": 1.26, "Death": 1.14, "Pounce": 1.206, "Ambush": 1.206, "Leap": 1.206, "Swipe": 1.13}
const GOLD := Color("efb566")
const WHITE := Color("f2f3ef")
const SMOKE := Color("adbabf")
const MAPS := """shader_type spatial;
render_mode unshaded;
uniform sampler2D pigment : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D orm : filter_linear_mipmap_anisotropic;
uniform int channel;
// the guns of docs/art/ordnance: normals in their own space, roughness first
uniform bool ordnance = false;
void fragment() {
	if (ordnance && channel == 3) {
		vec3 n = normalize(texture(normal_map, UV).rgb * 2.0 - 1.0);
		ALBEDO = pow(0.5 + 0.5 * normalize(mat3(VIEW_MATRIX * MODEL_MATRIX) * n), vec3(2.2));
	} else if (ordnance && channel > 3) {
		ALBEDO = vec3(pow(texture(orm, UV).r, 2.2));
	} else if (channel == 2) {
		ALBEDO = texture(pigment, UV).rgb;
	} else if (channel == 3) {
		vec2 xy = texture(normal_map, UV).rg * 2.0 - 1.0;
		vec3 n = vec3(xy, sqrt(max(0., 1.0 - dot(xy, xy))));
		vec3 normal = normalize(mat3(TANGENT, BINORMAL, NORMAL) * n);
		ALBEDO = pow(0.5 + 0.5 * normal, vec3(2.2));
	} else {
		ALBEDO = vec3(pow(texture(orm, UV).g, 2.2));
	}
}
"""
const DECK := """shader_type spatial;
render_mode cull_disabled;
varying vec3 point;
void vertex() {
	point = VERTEX;
}
void fragment() {
	float r = length(point.xz);
	float rim = smoothstep(1.3, 4.9, r);
	float edge = smoothstep(0.2, 3.15, point.y);
	float ring = 1.0 - smoothstep(0.0007, 0.001 + fwidth(r), abs(r - 1.24));
	vec3 surface = vec3(0.021,0.028,0.036) + 0.019 * ring;
	ALBEDO = surface * (1.0 - rim);
	EMISSION = mix(vec3(0.010,0.018,0.027),vec3(0.002,0.004,0.007),edge) * rim;
	ROUGHNESS = 1.0;
	SPECULAR = 0.12;
}
"""

var model: Node3D
var player: AnimationPlayer
var rig: Skeleton3D
var camera := Camera3D.new()
var set_root := Node3D.new()
var mesh: MeshInstance3D
var gun: MeshInstance3D
var gun_id := ""
var gun_maps: ShaderMaterial
var filaments: MeshInstance3D
var discharge: Discharge
var clips := CLIPS
var charge: StandardMaterial3D
var clay := StandardMaterial3D.new()
var maps := ShaderMaterial.new()
var finish := "Lit"
var foley := AudioStreamPlayer.new()
var audible := false
var index := 0
var duration := 1.0
var playhead := 0.0
var rate := 1.0
var running := true
var hold := 0.0
var turning := false
var chrome := true
var angle := 0.0
var elevation := 0.0
var distance := 4.0
var pan := Vector3.ZERO
var view := "Orbit"
var drag := ""
var hover := ""
var controls := {}
var sans := SystemFont.new()
var bold := SystemFont.new()
var mono := SystemFont.new()


func _ready() -> void:
	_setup_studio()
	_attach_subject(true)
	change_view("Orbit")
	select_clip(0)


func _setup_studio() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sans.font_names = PackedStringArray(["Avenir Next", "Inter", "Arial"])
	bold.font_names = sans.font_names
	bold.font_weight = 700
	mono.font_names = PackedStringArray(["Menlo", "Consolas", "DejaVu Sans Mono"])
	add_child(foley)
	foley.volume_db = -5.5
	add_child(camera)
	camera.fov = 25.0
	camera.near = 0.015
	camera.far = 36.0
	_build_set()


func _attach_subject(threads: bool) -> void:
	add_child(model)
	player = model.find_child("AnimationPlayer", true, false)
	rig = model.find_children("*", "Skeleton3D", true, false)[0]
	mesh = model.find_children("*", "MeshInstance3D", true, false)[0]
	var skin: StandardMaterial3D = mesh.mesh.surface_get_material(0)
	clay.albedo_color = Color("796d62")
	clay.roughness = 0.73
	charge = mesh.mesh.surface_get_material(2).duplicate()
	mesh.set_surface_override_material(2, charge)
	mesh.tree_exiting.connect(mesh.set_surface_override_material.bind(2, null))
	var muzzle := model.find_child("Muzzle", true, false)
	discharge = null
	if muzzle:
		discharge = Discharge.new()
		muzzle.add_child(discharge)
	maps.shader = Shader.new()
	maps.shader.code = MAPS
	maps.set_shader_parameter("pigment", skin.albedo_texture)
	maps.set_shader_parameter("normal_map", skin.normal_texture)
	maps.set_shader_parameter("orm", skin.roughness_texture)
	filaments = null
	if threads and DisplayServer.get_name() != "headless":
		filaments = Filaments.new()
		rig.add_child(filaments)
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL


func _build_set() -> void:
	add_child(set_root)
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	var sky := ProceduralSkyMaterial.new()
	sky.sky_top_color = Color("506e89")
	sky.sky_horizon_color = Color("aebdc8")
	sky.ground_horizon_color = Color("605248")
	sky.ground_bottom_color = Color("231e1c")
	sky.sun_angle_max = 0.0
	env.sky.sky_material = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.58
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.ssao_enabled = true
	env.ssao_radius = 0.25
	env.ssao_intensity = 2.3
	env.ssao_power = 1.5
	env.ssao_light_affect = 0.26
	env.ssao_detail = 0.7
	env.glow_enabled = true
	env.glow_intensity = 0.35
	env.glow_bloom = 0.0
	camera.environment = env
	RenderingServer.directional_shadow_atlas_set_size(4096, true)
	RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_HIGH)
	RenderingServer.positional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_HIGH)
	get_viewport().positional_shadow_atlas_size = 4096
	RenderingServer.environment_set_ssao_quality(RenderingServer.ENV_SSAO_QUALITY_HIGH, false, 0.5, 2, 20, 32)
	var key := DirectionalLight3D.new()
	set_root.add_child(key)
	key.light_color = Color("ffe2c3")
	key.light_energy = 1.35
	key.light_specular = 0.65
	key.light_angular_distance = 2.85
	key.shadow_enabled = true
	key.shadow_bias = 0.018
	key.shadow_normal_bias = 0.75
	key.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	key.directional_shadow_max_distance = 11.0
	key.look_at_from_position(Vector3(1.4, 3.03, 1.92), Vector3(0, 0.53, 0))
	for light in [
		[Vector3(-1.3, 2.0, -1.45), Color("a1e2ff"), 3.3, 3.9, 0.18],
		[Vector3(1.89, 1.5, -0.61), Color("ffdfa1"), 0.84, 2.7, 0.05],
		[Vector3(-1.7, 1.15, 1.2), Color("adccff"), 0.96, 3.1, 0.24]
	]:
		var lamp := SpotLight3D.new()
		lamp.light_specular = 0.30
		lamp.light_color = light[1]
		lamp.light_energy = light[2]
		lamp.spot_range = light[3]
		lamp.spot_angle = 48
		lamp.spot_angle_attenuation = 0.43
		lamp.light_size = light[4]
		lamp.shadow_enabled = true
		lamp.shadow_normal_bias = 0.59
		lamp.shadow_bias = 0.012
		set_root.add_child(lamp)
		lamp.look_at_from_position(light[0], Vector3(0, 0.72, 0))
	# A seamless curved floor in all directions. Its shadow follows the skinned mesh.
	var cove := MeshInstance3D.new()
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var section := [Vector2(0, -0.001), Vector2(4.8, -0.001), Vector2(5.4, 0.17),
		Vector2(5.8, 0.64), Vector2(6.0, 1.3), Vector2(6.0, 32.0)]
	for i in 96:
		var a := Vector3.RIGHT.rotated(Vector3.UP, i * TAU / 96.0)
		var b := Vector3.RIGHT.rotated(Vector3.UP, (i + 1) * TAU / 96.0)
		for j in section.size() - 1:
			var p: Vector2 = section[j]
			var q: Vector2 = section[j + 1]
			var v0 := a * p.x + Vector3.UP * p.y
			var v1 := b * p.x + Vector3.UP * p.y
			var v2 := b * q.x + Vector3.UP * q.y
			var v3 := a * q.x + Vector3.UP * q.y
			if j > 0:
				for v in [v0, v2, v1]:
					surface.add_vertex(v)
			for v in [v0, v3, v2]:
				surface.add_vertex(v)
	surface.generate_normals()
	cove.mesh = surface.commit()
	cove.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var deck := ShaderMaterial.new()
	deck.shader = Shader.new()
	deck.shader.code = DECK
	cove.material_override = deck
	set_root.add_child(cove)


func select_clip(i: int) -> void:
	index = wrapi(i, 0, clips.size())
	player.play(clips[index], 0.0)
	duration = player.get_animation(clips[index]).length
	var path := ProjectSettings.globalize_path("res://build/shearjaw/audition/" + clips[index] + ".wav")
	foley.stream = null
	if FileAccess.file_exists(path):
		var wav := AudioStreamWAV.load_from_file(path)
		if player.get_animation(clips[index]).loop_mode == Animation.LOOP_LINEAR:
			wav.loop_end = roundi(wav.get_length() * wav.mix_rate)
			wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		foley.stream = wav
	seek(0.0)


## The gun this one carries in the game, on the same mount. null: it has none.
func _mount_gun(id: String) -> void:
	gun_id = id
	gun = Ordnance.mount(model, id)
	if gun:
		discharge.reparent(gun.get_node("Mouth"), false)
		var own: ShaderMaterial = gun.mesh.surface_get_material(0)
		gun_maps = maps.duplicate()
		gun_maps.set_shader_parameter("ordnance", true)
		for pair in [["pigment", "skin"], ["normal_map", "form"], ["orm", "matter"]]:
			gun_maps.set_shader_parameter(pair[0], own.get_shader_parameter(pair[1]))


func set_finish(key: String) -> void:
	finish = key
	match key:
		"Lit": mesh.material_override = null
		"Clay": mesh.material_override = clay
		_:
			maps.set_shader_parameter("channel", PASSES.find(key))
			mesh.material_override = maps
	if gun:
		gun.material_override = mesh.material_override
		if gun.material_override == maps:
			gun_maps.set_shader_parameter("channel", PASSES.find(key))
			gun.material_override = gun_maps
	if filaments:
		filaments.visible = key == "Lit"
	_pressure()
	queue_redraw()


func _pressure() -> void:
	if clips[index] != "Shoot" or finish != "Lit":
		discharge.visible = false
		charge.emission_energy_multiplier = 3.25
		_work_gun(9.0)
		return
	var frame := playhead * 48
	var pressure := smoothstep(0.0, 5.0, frame) * (1 - smoothstep(5.0, 7.21, frame))
	charge.emission_energy_multiplier = 3.25 + 6.5 * pressure
	discharge.expose(pressure, (frame - 4.5) / 48.0)
	_work_gun((frame - 5.0) / 48.0)


func _work_gun(age: float) -> void:
	if gun:
		Ordnance.work(gun, gun_id, charge.emission_energy_multiplier, 0.0, age if age >= 0.0 else 9.0)
		Ordnance.recoil(gun, gun.get_instance_shader_parameter("recoil"))


func _sync_sound() -> void:
	if audible and running and foley.stream:
		foley.pitch_scale = rate
		foley.play(playhead)
	else:
		foley.stop()


func seek(t: float, playback := false) -> void:
	playhead = clampf(t, 0.0, duration)
	hold = 0.0
	player.seek(playhead, true)
	_pressure()
	if not playback:
		_sync_sound()
	_frame()
	queue_redraw()


func step(direction: int) -> void:
	running = false
	seek((roundf(playhead * 96.0) + direction) / 96.0)


func change_view(key: String) -> void:
	view = key
	turning = false
	pan = Vector3.ZERO
	var pose: Vector3 = {
		"Orbit": Vector3(0.76, 0.127, 3.98),
		"Head": Vector3(0.74, 0.065, 1.48),
		"Front": Vector3(0.0, 0.15, 4.18),
		"Profile": Vector3(PI / 2.0, 0.061, 4.08),
		"Back": Vector3(2.37, 0.25, 4.53)
	}[key]
	angle = pose.x
	elevation = pose.y
	distance = pose.z
	_frame()
	queue_redraw()


func toggle_turn() -> void:
	turning = not turning
	queue_redraw()


func _frame() -> void:
	var travel := 0.0
	var lift := 0.0
	var clip: String = clips[index]
	if clip == "Ambush" and playhead < 42.0 / 48.0:
		# Follow the full sprint and constant-deceleration stop from motion.py.
		var f := playhead * 48.0
		travel = -8.82625 + 6.0 * playhead if f < 36.0 else -4.0 - 0.32625 * pow(maxf(0, 1.0 - (f - 36.0) / 5.22), 2)
	elif clip in ["Pounce", "Ambush"]:
		var flight := clampf(playhead - (62.0 if clip == "Ambush" else 28.0) / 48.0, 0.0, 0.625)
		travel = (flight - 0.625) * 6.4
		lift = 5.0 * flight - 8.0 * flight * flight
	set_root.position.x = travel
	var target := Vector3(travel + 0.055, 0.636 + lift, 0)
	var d := distance
	if view == "Head":
		var eyes := rig.get_bone_global_pose(rig.find_bone("Eye0.R")).origin
		eyes += rig.get_bone_global_pose(rig.find_bone("Eye0.L")).origin
		target = rig.to_global(eyes * 0.5) + Vector3(0.018, -0.043, 0)
	else:
		# Frame the full swept silhouette, including the raised guard and the
		# outstretched claw. Keep the seek bar clear of the grounding foot.
		d *= float(FIT.get(clip, 1.08))
		target.y += float({"Profile": 0.039, "Back": -0.047}.get(view, 0.0))
		if clip in ["Guard", "Rake"]:
			target.y += 0.104
		elif clip in ["Gather", "Land"]:
			target.y -= 0.088
		elif clip == "Death":
			target.y += 0.025 - 0.19 * smoothstep(0.14, 0.68, playhead)
		d *= maxf(1.0, 1.69 * size.y / maxf(size.x, 1.0))
	var back := Vector3(cos(angle) * cos(elevation), sin(elevation), sin(angle) * cos(elevation))
	var right := Vector3.UP.cross(back).normalized()
	if chrome:
		var shift := 0.092 if view == "Head" else 0.046
		target -= (right * shift + Vector3.UP * 0.015) * d
	target += pan
	camera.look_at_from_position(target + back * d, target, Vector3.UP)


func _process(delta: float) -> void:
	if turning:
		angle = wrapf(angle + delta * 0.38, -PI, PI)
		_frame()
	if not running:
		return
	if playhead >= duration:
		hold += delta
		if hold >= 0.45:
			seek(0.0)
		return
	var t := playhead + delta * rate
	if player.get_animation(clips[index]).loop_mode == Animation.LOOP_LINEAR:
		t = fmod(t, duration)
	seek(t, true)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and is_node_ready():
		_frame()


func _text(face: Font, value: String, at: Vector2, px: int, tint: Color) -> void:
	draw_string(face, at.round(), value, HORIZONTAL_ALIGNMENT_LEFT, -1, px, tint)


func _item(key: String, rect: Rect2, active := false) -> Color:
	controls[key] = rect
	if key == hover:
		draw_rect(rect, Color(1, 1, 1, 0.06))
		return WHITE
	return GOLD if active else SMOKE


func _timeline() -> Rect2:
	return Rect2(139, size.y - 96, size.x - 455, 38)


func _draw() -> void:
	controls.clear()
	if not chrome:
		return
	# Feather the edges under the labels when zoomed in on a moving plate.
	var dark := Color(0.012, 0.022, 0.033, 0.87)
	var faded := Color(dark, 0.0)
	var foot := Vector2(0, size.y)
	var fade := Vector2(0, 197)
	draw_polygon([Vector2.ZERO, Vector2(390, 0), Vector2(390, size.y), foot],
		[dark, faded, faded, dark])
	draw_polygon([foot, size, size - fade, foot - fade], [dark, dark, faded, faded])
	draw_polygon([Vector2.ZERO, Vector2(size.x, 0), Vector2(size.x, 125), Vector2(0, 125)],
		[Color(dark, 0.55), Color(dark, 0.55), faded, faded])
	_text(mono, "VERDANT HOLD   /   STALKER", Vector2(64, 63), 14, GOLD)
	_text(bold, "Shearjaw", Vector2(60, 127), 56, WHITE)
	draw_line(Vector2(64, 156), Vector2(234, 156), Color(1, 1, 1, 0.2))
	var spacing := minf(38.0, (size.y - 340.0) / clips.size())
	for i in clips.size():
		var y := 190 + i * spacing
		var key: String = clips[i]
		var tint := _item(key, Rect2(50, y - 0.5 * spacing, 184, spacing), i == index)
		if index == i:
			draw_rect(Rect2(50, y - 10, 3, 20), GOLD)
		_text(mono, "%02d" % (i + 1), Vector2(65, y + 5), 14, tint * Color(1, 1, 1, 0.76))
		_text(bold if i == index else sans, key, Vector2(104, y + 6), 19, tint)
	for i in VIEWS.size():
		var key: String = VIEWS[i]
		var x := size.x - 627.0 + i * 91.0
		var tint := _item(key, Rect2(x - 13, 35, 82, 44), view == key)
		_text(bold if view == key else sans, key, Vector2(x, 63), 17, tint)
	draw_line(Vector2(size.x - 191, 44), Vector2(size.x - 191, 69), Color(1, 1, 1, 0.21))
	var spin := _item("Spin", Rect2(size.x - 164, 35, 112, 44), turning)
	_text(sans, "Turntable", Vector2(size.x - 148, 63), 17, spin)
	var bar := _timeline()
	var c := Vector2(84, bar.get_center().y)
	draw_circle(c, 24, _item("Play", Rect2(c - Vector2.ONE * 25, Vector2.ONE * 50), true), true, -1, true)
	var ink := Color("15212a")
	if running:
		for side in [-1, 1]:
			draw_rect(Rect2(c.x + side * 4.5 - 1.9, c.y - 7.5, 3.8, 15), ink)
	else:
		draw_colored_polygon([c + Vector2(-5,-9), c + Vector2(9,0), c + Vector2(-5,9)], ink)
	controls["Seek"] = bar
	var left := Vector2(bar.position.x, c.y)
	var right := Vector2(bar.end.x, c.y)
	var point := left.lerp(right, playhead / duration)
	draw_line(left, right, Color(1, 1, 1, 0.30), 2.0)
	draw_line(left, point, GOLD, 3.0)
	draw_circle(point, 7.0 if hover == "Seek" else 5.0, GOLD, true, -1, true)
	_text(mono, "%05.2f / %05.2f s" % [playhead, duration], left - Vector2(0, 16), 15, WHITE)
	for i in RATES.size():
		var x := size.x - 265.0 + i * 75
		var tint := _item(str(RATES[i]), Rect2(x - 9, c.y - 21, 65, 42), rate == RATES[i])
		_text(mono, ["0.25×", "0.5×", "1×"][i], Vector2(x, c.y + 6), 17, tint)
	_text(sans, "Drag to orbit      Right drag to pan      Scroll to zoom      Space to play or pause      ← → to step      H to hide",
		Vector2(left.x, c.y + 39), 15, SMOKE)
	var row := c.y + 34
	var x_pos := size.x - 556.0
	for key in PASSES:
		var width := sans.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x + 26
		var tint := _item(key, Rect2(x_pos - 10, row - 14, width - 6, 30), key == finish)
		_text(sans, key, Vector2(x_pos, row + 5), 15, tint)
		x_pos += width
	if foley.stream:
		var at := Vector2(size.x - 150, row)
		var tint := _item("Sound", Rect2(at.x - 15, at.y - 14, 120, 30), audible)
		draw_colored_polygon([at + Vector2(-7, -3), at + Vector2(-3, -3), at + Vector2(2, -7),
			at + Vector2(2, 7), at + Vector2(-3, 3), at + Vector2(-7, 3)], tint)
		if audible:
			for radius in [6, 10]:
				draw_arc(at, radius, -0.69, 0.69, 14, tint, 1.6, true)
		else:
			draw_line(at + Vector2(6, -3), at + Vector2(12, 3), tint, 1.6, true)
			draw_line(at + Vector2(6, 3), at + Vector2(12, -3), tint, 1.6, true)
		_text(sans, "Sound", at + Vector2(22, 5), 15, tint)


func _hit(at: Vector2) -> String:
	if chrome:
		for key in controls:
			if controls[key].has_point(at):
				return key
	return ""


func _scrub(x: float) -> void:
	var bar := _timeline()
	running = false
	seek(duration * (x - bar.position.x) / bar.size.x)


func _activate(key: String, x: float) -> void:
	if key in clips:
		select_clip(clips.find(key))
	elif key in VIEWS:
		change_view(key)
	elif key in PASSES:
		set_finish(key)
	elif key == "Sound":
		audible = not audible
		_sync_sound()
	elif key == "Play":
		running = not running
		_sync_sound()
	elif key == "Seek":
		drag = "Seek"
		_scrub(x)
	elif key == "Spin":
		toggle_turn()
	elif key == "":
		turning = false
		drag = "Orbit"
	else:
		rate = key.to_float()
		foley.pitch_scale = rate
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if not event.pressed:
			drag = ""
			return
		match event.button_index:
			MOUSE_BUTTON_LEFT:
				_activate(_hit(event.position), event.position.x)
			MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE:
				drag = "Pan"
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
				var amount := 1.0 if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1.0
				distance = clampf(distance * pow(1.1, amount * event.factor), 0.47, 7.0)
				_frame()
	elif event is InputEventMouseMotion:
		match drag:
			"Orbit":
				angle += event.relative.x * 0.006
				elevation = clampf(elevation + event.relative.y * 0.006, -0.08, 1.47)
				_frame()
			"Pan":
				var screen_delta := Vector3(-event.relative.x, event.relative.y, 0)
				pan += camera.basis * screen_delta * distance * (0.445 / size.y)
				_frame()
			"Seek":
				_scrub(event.position.x)
			_:
				var key := _hit(event.position)
				if key != hover:
					hover = key
					mouse_default_cursor_shape = CURSOR_ARROW if key == "" else CURSOR_POINTING_HAND
					queue_redraw()
	elif event is InputEventMagnifyGesture:
		distance = clampf(distance / event.factor, 0.47, 7.0)
		_frame()


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.is_pressed():
		return
	match event.keycode:
		KEY_ESCAPE: get_tree().quit()
		KEY_SPACE: _activate("Play", 0)
		KEY_M: _activate("Sound", 0)
		KEY_D: set_finish(PASSES[(PASSES.find(finish) + 1) % PASSES.size()])
		KEY_UP: select_clip(index - 1)
		KEY_DOWN: select_clip(index + 1)
		KEY_LEFT: step(-1)
		KEY_RIGHT: step(1)
		KEY_HOME: seek(0.0)
		KEY_R: change_view("Orbit")
		KEY_T: toggle_turn()
		KEY_H:
			chrome = not chrome
			hover = ""
			mouse_default_cursor_shape = CURSOR_ARROW
			_frame()
		_: return
	queue_redraw()
	get_viewport().set_input_as_handled()
