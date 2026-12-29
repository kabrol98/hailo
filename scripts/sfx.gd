extends RefCounted
## Timber one-shots. Mono sources keep world cues spatializable.

static var _shot := 0
static var _cache: Dictionary = {}

const ALL := ["rifle", "plasma", "enemy_bolt", "mortar", "lancer_charge", "lancer_fire",
	"explosion", "hit", "kill", "shield_hit", "shield_break", "shield_charge", "reload",
	"empty", "switch", "pickup", "wave", "throw", "bounce", "screech", "enemy_die",
	"melee", "overheat", "hurt", "beep", "roar", "howl",
	"rifle1", "rifle2", "rifle3", "die_stalker", "die_bulwark", "die_lancer", "die_howler",
	"die_sentry", "brood_mother", "lancer_spire", "rime", "spine", "colossus",
	"rattler", "triad", "sidearm", "breacher", "marksman", "mauler", "railgun", "mauler_spin", "rail_charge", "arc", "flame", "shrike",
	"reload_sidearm", "reload_rattler", "reload_triad", "reload_breacher", "reload_marksman", "reload_railgun",
	"reload_mauler", "reload_shrike", "shell_in", "quill", "quill_stick", "quill_burst", "quillcaster_ready",
	"maw", "maw_ready", "gall", "gall_cannon_ready", "repeater_ready",
	"brood_launcher", "hive_lance"]


## Boots and bullets by surface (assets/audio/contact, scripts/contact/), and
## how many takes each has.
const CONTACT := {"earth": 6, "deck": 5, "metal": 4, "stone": 4, "wood": 4, "snow": 6, "ice": 5,
	"splash": 5, "wade": 5, "hit_dirt": 5, "hit_metal": 5, "hit_stone": 4, "hit_wood": 4, "hit_snow": 4, "hit_ice": 4,
	"hit_water": 5}


static func preload_all() -> void:
	for n in ALL:
		get_stream(n)
	for family: String in CONTACT:
		for i: int in CONTACT[family]:
			contact_clip(family, i)


static func contact_clip(family: String, take: int) -> AudioStreamWAV:
	var key := "%s_%d" % [family, take]
	if not _cache.has(key):
		_cache[key] = load("res://assets/audio/contact/%s.wav" % key)
	return _cache[key]


static func get_stream(sname: String) -> AudioStreamWAV:
	if not _cache.has(sname):
		_cache[sname] = load("res://assets/audio/effects/%s.wav" % sname)
	return _cache[sname]


static func _next_clip(sname: String) -> AudioStreamWAV:
	if sname == "rifle":
		var variant := _shot
		_shot = (_shot + 1) % 4
		if variant > 0:
			return get_stream("rifle%d" % variant)
	return get_stream(sname)


# Preserve the pitch RNG draws in headless simulations.
static func play_at(node: Node, sname: String, pos: Vector3, vol_db := 0.0, pitch := 1.0) -> void:
	if node == null or not node.is_inside_tree():
		return
	var scale := pitch * randf_range(0.94, 1.06)
	if DisplayServer.get_name() == "headless":
		return
	var p := AudioStreamPlayer3D.new()
	p.stream = _next_clip(sname)
	p.bus = "Effects"
	p.add_to_group("game_audio")
	p.volume_db = vol_db
	p.pitch_scale = scale
	p.unit_size = 10.0
	p.max_db = -2.0
	p.attenuation_filter_cutoff_hz = 6500.0
	p.max_distance = 150.0
	p.finished.connect(p.queue_free)
	node.get_tree().current_scene.add_child(p)
	p.global_position = pos
	p.play()


## Returns the voice, or null when there is none to hear it.
static func play_ui(node: Node, sname: String, vol_db := 0.0, pitch := 1.0) -> AudioStreamPlayer:
	if node == null or not node.is_inside_tree():
		return null
	var scale := pitch * randf_range(0.96, 1.04)
	if DisplayServer.get_name() == "headless":
		return null
	return play_local(node, sname, vol_db, scale)


static func play_local(node: Node, sname: String, vol_db: float, scale: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = _next_clip(sname)
	p.bus = "Effects"
	p.add_to_group("game_audio")
	p.volume_db = vol_db
	p.pitch_scale = scale
	p.finished.connect(p.queue_free)
	node.get_tree().current_scene.add_child(p)
	p.play()
	return p
