extends Node
## Four arrangements on one timeline per zone. Keep all transports running
## so even an interrupted fade stays in time with the orchestra.
const ThornAudio = preload("res://scripts/thorn_audio.gd")
const Levels = preload("res://scripts/levels.gd")
const Sfx = preload("res://scripts/sfx.gd")
const Zones = preload("res://scripts/campaign/zones.gd")
const STATES := ["explore", "search", "combat", "apex"]
const TRACKS := ["snowfall", "first_light", "summit", "vanguard"]
const BUSES := {"Master": "master_volume", "Music": "music_volume",
	"Dialogue": "dialogue_volume", "Effects": "effects_volume", "Ambience": "ambience_volume"}
const ROOMS := {"desert": 0.05, "jungle": 0.11, "arctic": 0.16, "city": 0.19, "ship": 0.24}
const SCAN_INTERVAL := 0.25
enum { EXPLORE, THEME, COMBAT, CLIMAX }

var main: Node
var tracks: Array[AudioStreamPlayer] = []
var bed: AudioStreamPlayer
var target := THEME
var _scan := 0.0
var _hold := 0.0
var _stride := 0.0
var _foot := 0
var _duck := 1.0
var _speech_eq: AudioEffectEQ6


func _ready() -> void:
	main = get_parent()
	process_mode = Node.PROCESS_MODE_ALWAYS
	# AudioServer survives dropship flights and restarts.
	for bus in BUSES:
		if AudioServer.get_bus_index(bus) < 0:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, bus)
	ThornAudio.install_bus()
	if AudioServer.get_bus_effect_count(0) == 0:
		AudioServer.add_bus_effect(0, AudioEffectHardLimiter.new())
	var fx := AudioServer.get_bus_index("Effects")
	if AudioServer.get_bus_effect_count(fx) == 0:
		AudioServer.add_bus_effect(fx, AudioEffectReverb.new())
	# Effects keep their bass and attack. Carve out the middle only while a
	# transmission is audible. Reuse the same EQ after a scene reload.
	if AudioServer.get_bus_effect_count(fx) == 1:
		AudioServer.add_bus_effect(fx, AudioEffectEQ6.new())
	_speech_eq = AudioServer.get_bus_effect(fx, 1) as AudioEffectEQ6
	_speech_eq.set_band_gain_db(3, 0.0)
	_speech_eq.set_band_gain_db(4, 0.0)
	var room := AudioServer.get_bus_effect(fx, 0) as AudioEffectReverb
	room.wet = ROOMS.get(Levels.current, 0.11)
	room.room_size = 0.48 if Levels.current == "ship" else 0.72
	if DisplayServer.get_name() == "headless" or main.hooks.card_level != "" or OS.get_cmdline_user_args().has("--views"):
		set_process(false)
		return
	start()


func start() -> void:
	if not tracks.is_empty():
		return
	for i in TRACKS.size():
		var track: String = TRACKS[i] if Zones.current.is_empty() else Zones.current + "_" + STATES[i]
		tracks.append(_loop("music", track, "Music"))
	bed = _loop("ambience", Levels.current if Levels.current in ROOMS else "jungle", "Ambience")


func _loop(folder: String, id: String, bus: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = load("res://assets/audio/%s/%s.ogg" % [folder, id])
	p.bus = bus
	p.volume_linear = 0.0
	p.add_to_group("game_audio")
	add_child(p)
	p.play()
	return p


func apply_settings(settings: Node) -> void:
	for bus in BUSES:
		var idx := AudioServer.get_bus_index(bus)
		var level: float = settings.get_v(BUSES[bus])
		AudioServer.set_bus_mute(idx, level <= 0.0)
		AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(level, 0.0001)))


func intensity() -> int:
	if main.state == "dead":
		return EXPLORE
	if not main.game_started or main.state == "ending":
		return THEME
	var waves: Node = main.waves
	if main.campaign:
		for objective in main.campaign.objectives:
			if objective.kind == "apex" and objective.state == "active":
				return CLIMAX
	if waves.in_wave:
		return CLIMAX if waves.is_swarm(waves.wave) or waves.waiting_for_finale() else COMBAT
	if not main.campaign:
		return THEME
	var danger := EXPLORE
	for enemy in get_tree().get_nodes_in_group("enemy"):
		if not enemy.alive or enemy.global_position.distance_squared_to(main.player.global_position) > 75.0 * 75.0:
			continue
		if enemy.awareness == "combat":
			return COMBAT
		if enemy.awareness in ["search", "investigate"]:
			danger = THEME
	return danger


func _process(delta: float) -> void:
	var paused: bool = main.game_started and main.state not in ["playing", "dead", "ending"]
	if not paused:
		_scan -= delta
		_hold -= delta
		if _scan <= 0.0:
			_scan = SCAN_INTERVAL
			var desired := intensity()
			# Let a phrase finish across short breaks in contact.
			if desired >= target or _hold <= 0.0 or main.state != "playing":
				target = desired
				_hold = 4.0 if target >= COMBAT else 0.0
		if main.state == "playing":
			_steps(delta)
	var blend := 1.0 - exp(-delta * (2.4 if target >= COMBAT else 1.25))
	var speaking := false
	if not AudioServer.is_bus_mute(AudioServer.get_bus_index("Dialogue")):
		for radio in get_tree().get_nodes_in_group("radios"):
			if radio.playing and not radio.stream_paused:
				speaking = true
				break
	_duck = lerpf(_duck, 0.43 if speaking else 1.0, 1.0 - exp(-delta * (12.0 if speaking else 1.6)))
	# EQ6 bands 3 and 4 cover 1 and 3.2 kHz. Follow the same envelope as music.
	var reduction := (1.0 - _duck) / 0.57
	_speech_eq.set_band_gain_db(3, -4.0 * reduction)
	_speech_eq.set_band_gain_db(4, -5.5 * reduction)
	for i in tracks.size():
		var gain := (0.32 if paused else _duck) if i == target else 0.0
		tracks[i].volume_linear = lerpf(tracks[i].volume_linear, gain, blend)
	bed.volume_linear = lerpf(bed.volume_linear, 1.0 if main.state == "playing" else 0.35, blend)


func _steps(delta: float) -> void:
	var player: CharacterBody3D = main.player
	if not player.is_on_floor() or not player.alive:
		return
	var speed := Vector2(player.velocity.x, player.velocity.z).length()
	_stride += speed * delta
	if _stride < (2.15 if player.sprinting else 1.8):
		return
	_stride = 0.0
	_foot = 1 - _foot
	var biome: String = Levels.current if Levels.current in ROOMS else "jungle"
	# Steps have their own cadence and never draw from gameplay's random stream.
	Sfx.play_local(player, "step_%s_%d" % [biome, _foot], -18.0 if player.crouching else -9.0,
		1.08 if player.sprinting else 1.0)
