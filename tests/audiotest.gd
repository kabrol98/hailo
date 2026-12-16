extends Node
## Exercise the real mixer and campaign triggers with the dummy audio driver.
const Soundscape = preload("res://scripts/soundscape.gd")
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
			and absf(track.stream.get_length() - 96.0) < 0.05 and track.bus == &"Music")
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
	print("AUDIOTEST DONE: %d failure(s)" % fails)
	main.test_finished(fails)
