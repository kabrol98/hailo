extends Node
## Exercise the real mixer and campaign triggers with the dummy audio driver.
const Soundscape = preload("res://scripts/soundscape.gd")
const Radio = preload("res://scripts/campaign/radio.gd")
const Tutorial = preload("res://scripts/campaign/tutorial.gd")
const Sfx = preload("res://scripts/sfx.gd")


class Scout extends Node3D:
	var alive := true
	var awareness := "search"


var main: Node
var fails := 0


func _check(label: String, ok: bool) -> void:
	if not ok:
		fails += 1
	print("PASS " if ok else "FAIL ", label)


func _ready() -> void:
	var audio: Soundscape = main.soundscape
	audio.start()
	await get_tree().create_timer(0.25).timeout
	_check("four transports", audio.tracks.size() == 4)
	for track in audio.tracks:
		_check(track.stream.resource_path, track.playing and track.stream.loop
			and track.stream.resource_path.contains("jungle_") and track.bus == &"Music")
	for level in Soundscape.ROOMS:
		var bed: AudioStreamOggVorbis = load("res://assets/audio/ambience/%s.ogg" % level)
		_check(level, bed.loop and absf(bed.get_length() - 32.0) < 0.05)
		for side in 2:
			_check("%s step %d" % [level, side], Sfx.get_stream("step_%s_%d" % [level, side]).get_length() > 0.0)
	for key in Sfx.ALL:
		var clip := Sfx.get_stream(key)
		_check(key, not clip.stereo and clip.get_length() > 0.0)
	for bus in Soundscape.BUSES:
		var key: String = Soundscape.BUSES[bus]
		var volume: float = main.settings.get_v(key)
		main.settings.set_v(key, 0.0, false)
		_check(bus + " mute", AudioServer.is_bus_mute(AudioServer.get_bus_index(bus)))
		main.settings.set_v(key, volume, false)
		_check(bus + " restore", not AudioServer.is_bus_mute(AudioServer.get_bus_index(bus)))
	_check("home", audio.intensity() == Soundscape.THEME)
	main.game_started = true
	main.state = "playing"
	_check("exploration", audio.intensity() == Soundscape.EXPLORE)
	var scout := Scout.new()
	add_child(scout)
	scout.add_to_group("enemy")
	scout.global_position = main.player.global_position + Vector3.RIGHT * 20
	_check("search", audio.intensity() == Soundscape.THEME)
	scout.awareness = "combat"
	_check("nearby combat", audio.intensity() == Soundscape.COMBAT)
	scout.global_position += Vector3.RIGHT * 100
	_check("distant combat", audio.intensity() == Soundscape.EXPLORE)
	scout.free()
	var previous_wave: int = main.waves.wave
	main.waves.in_wave = true
	main.waves.wave = 3
	audio._process(0.5)
	_check("combat", audio.target == Soundscape.COMBAT and audio.tracks[Soundscape.COMBAT].volume_linear > 0.5)
	main.waves.wave = 5
	_check("swarm", audio.intensity() == Soundscape.CLIMAX)
	main.waves.in_wave = false
	audio._process(0.5)
	_check("brief lull", audio.target == Soundscape.COMBAT)
	main.state = "pause"
	audio._process(1.0)
	_check("pause ducks music", audio.tracks[Soundscape.COMBAT].volume_linear < 0.4)
	main.state = "playing"
	audio._process(4.0)
	_check("contact lost", audio.target == Soundscape.EXPLORE)
	var found := false
	for objective in main.campaign.objectives:
		if objective.kind == "apex":
			var prev: String = objective.state
			objective.state = "active"
			found = audio.intensity() == Soundscape.CLIMAX
			objective.state = prev
	_check("apex", found)
	main.state = "dead"
	audio._process(0.5)
	_check("death", audio.target == Soundscape.EXPLORE)
	main.waves.wave = previous_wave
	main.state = "home"
	main.game_started = false
	_campaign_audio(audio)
	print("AUDIOTEST DONE: %d failure(s)" % fails)
	main.test_finished(fails)


func _campaign_audio(audio: Soundscape) -> void:
	for id in Soundscape.TRACKS:
		var wave: AudioStreamOggVorbis = load("res://assets/audio/music/%s.ogg" % id)
		_check(id, wave.loop and absf(wave.get_length() - 96.0) < 0.05)
	for zone in main.Zones.ZONES:
		_check_voice(Tutorial.STEPS.start[0].replace("{where}", str(main.Zones.info(zone).name).trim_prefix("The ") + " landing zone"))
		var length := 0.0
		for state in Soundscape.STATES:
			var track: AudioStreamOggVorbis = load("res://assets/audio/music/%s_%s.ogg" % [zone, state])
			if length == 0.0:
				length = track.get_length()
			_check(zone + " " + state, track.loop and length > 90 and absf(track.get_length() - length) < 0.001)
		var arena: Node = load(main.Zones.info(zone).script).new()
		for site in arena.sites():
			if site.kind == "intel":
				for line in site.text:
					_check_voice(line)
		for place in arena.outposts() + arena.hives() + arena.holdouts():
			var post: Dictionary = place.get("outpost", place)
			var title: String = post.get("said", post.get("name", ""))
			if not title.is_empty():
				_check_voice(Tutorial.STEPS.start[0].replace("{where}", title))
		arena.free()
	for batch in Tutorial.STEPS.values():
		for line in batch:
			if not "{where}" in line:
				_check_voice(line)
	for f in DirAccess.get_files_at("res://scripts/cutscene"):
		if f.ends_with(".gd"):
			for line in load("res://scripts/cutscene/" + f).get_script_constant_map().get("LINES", []):
				_check_voice(line)
	for batch in main.campaign.Callouts.LINES.values():
		for line in batch:
			_check_voice(line)
	var c: Node = main.campaign
	var tx: Radio = c.transmission
	get_tree().paused = false
	tx.simulate = false
	tx.clear()
	c.say(Tutorial.STEPS.spotted)
	_check("live dialogue", tx.playing and tx.bus == &"Dialogue" and c.radio.size() == 2)
	c.play_intel(c.by_id["jungle.intel.landing"])
	_check("recorder replaces chatter", tx.stream == Radio.clip(c.by_id["jungle.intel.landing"].text[0])
		and c.radio_t > tx.stream.get_length())
	audio._process(0.5)
	_check("speech ducks score", audio._duck < 0.5)
	_check("speech clears effects mids but keeps bass", audio._speech_eq.get_band_gain_db(3) < -3.5
		and audio._speech_eq.get_band_gain_db(4) < -5.0 and audio._speech_eq.get_band_gain_db(1) == 0.0)
	var dialogue := AudioServer.get_bus_index("Dialogue")
	AudioServer.set_bus_mute(dialogue, true)
	audio._process(4.0)
	_check("muted speech restores effects", absf(audio._speech_eq.get_band_gain_db(4)) < 0.02)
	AudioServer.set_bus_mute(dialogue, false)
	get_tree().paused = true
	main.ui.show_screen("log")
	var menu: RefCounted = main.ui.cui
	menu._toggle_replay(c.by_id["jungle.intel.landing"])
	_check("log plays during pause", tx.stream_paused and menu.replay.playing and not menu.replay.stream_paused)
	main.ui.show_screen("")
	get_tree().paused = false
	_check("closing log stops replay", not menu.replay.playing and tx.playing)
	tx.clear()
	tx.simulate = true
	tx.enqueue(["UNKNOWN: Fallback", "COMMAND: Verdant Hold, this is Command. Come home."])
	_check("subtitle fallback", tx.remaining == Radio.FALLBACK_TIME)
	tx._process(5.0)
	_check("next line voiced", tx.stream != null and tx.lines.size() == 1)
	tx._process(10.0)
	_check("drains", tx.lines.is_empty())


func _check_voice(line: String) -> void:
	var clip := Radio.clip(line)
	_check(line, clip != null and not clip.loop and clip.get_length() > 0.5)
