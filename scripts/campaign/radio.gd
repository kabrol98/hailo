extends AudioStreamPlayer
## One channel per context. Field transmissions inherit the world's pause,
## while log playback belongs to the menu and stops as soon as it closes.
signal drained

const FALLBACK_TIME := 4.5
var lines: Array = []
var remaining := 0.0
var simulate := false


func _ready() -> void:
	bus = &"Dialogue"
	add_to_group("game_audio")
	add_to_group("radios")


static func clip(line: String) -> AudioStreamOggVorbis:
	var path := "res://assets/audio/dialogue/%s.ogg" % line.md5_text()
	return load(path) if ResourceLoader.exists(path) else null


func clear() -> void:
	stop()
	lines.clear()
	remaining = 0.0


func enqueue(batch: Array, interrupt := false) -> void:
	if interrupt:
		clear()
	var start := lines.is_empty()
	for line in batch:
		var parts := str(line).split(":", true, 1)
		lines.append([parts[0].strip_edges(), parts[1].strip_edges()] if parts.size() == 2 else ["", str(line)])
	if start and not lines.is_empty():
		_begin()


func _begin() -> void:
	stream = clip("%s: %s" % lines[0])
	if stream == null:
		remaining = FALLBACK_TIME
		return
	remaining = stream.get_length() + 0.18
	if not simulate:
		play()


func _process(delta: float) -> void:
	if lines.is_empty():
		return
	remaining -= delta
	# Fixed-FPS simulations have no audio clock. Live speech must also have
	# finished on the mixer before the next line can replace it.
	if remaining <= 0.0 and not playing:
		lines.pop_front()
		if lines.is_empty():
			drained.emit()
		else:
			_begin()
