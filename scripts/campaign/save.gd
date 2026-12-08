extends RefCounted
## The campaign save (design doc "Save format"): one ConfigFile at
## user://campaign.cfg, written to a temporary file and renamed over the old
## one, with the previous copy kept as campaign.cfg.bak. A file that won't
## parse falls back to the backup.
##
## In memory it's {section: {key: value}}:
##   meta       version, difficulty, play_time, clock, day, created
##   player     zone, position, health, shield, grenades, weapons
##   zone.<id>  objectives {id: state}, squads {id: roster}, tracked, visited
##   log        intel [ids], flags {}
##   bank       salvage, carried, cores, keys [zone ids]          (v2)
##   unlocks    catalogue item id -> level owned                   (v2)
## `migrate()` brings any older version up to VERSION; tests/fixtures holds a
## v1 file that every later version must keep loading (savetest).
##
## --campaign-save=<path> points it at another file (tests, bug reports).

const VERSION := 2
const DEFAULT_PATH := "user://campaign.cfg"

static var path := DEFAULT_PATH


static func exists() -> bool:
	return FileAccess.file_exists(path) or FileAccess.file_exists(path + ".bak")


## The save as {section: {key: value}}, migrated; {} when there's none.
static func read() -> Dictionary:
	var d := _read_file(path)
	if d.is_empty() and FileAccess.file_exists(path + ".bak"):
		d = _read_file(path + ".bak")
		if not d.is_empty():
			print("Campaign save: %s is damaged or missing, loaded the backup" % path)
	return migrate(d)


static func _read_file(p: String) -> Dictionary:
	if not FileAccess.file_exists(p):
		return {}
	var cf := ConfigFile.new()
	if cf.load(p) != OK or not cf.has_section("meta"):
		return {}
	var d := {}
	for sec in cf.get_sections():
		var sd := {}
		for k in cf.get_section_keys(sec):
			sd[k] = cf.get_value(sec, k)
		d[sec] = sd
	return d


## Write `d`; the old file becomes the backup. Returns false on failure.
static func write(d: Dictionary) -> bool:
	var cf := ConfigFile.new()
	for sec in d:
		var sd: Dictionary = d[sec]
		for k in sd:
			cf.set_value(sec, k, sd[k])
	var tmp := path + ".tmp"
	if cf.save(tmp) != OK:
		push_warning("Campaign save: couldn't write %s" % tmp)
		return false
	var live := ProjectSettings.globalize_path(path)
	if FileAccess.file_exists(path):
		if FileAccess.file_exists(path + ".bak"):
			DirAccess.remove_absolute(live + ".bak")
		DirAccess.rename_absolute(live, live + ".bak")
	return DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp), live) == OK


static func delete() -> void:
	for p in [path, path + ".bak", path + ".tmp"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


## Bring an older save up to VERSION and fill in anything missing.
static func migrate(d: Dictionary) -> Dictionary:
	if d.is_empty():
		return d
	var meta: Dictionary = d.get("meta", {})
	var v := int(meta.get("version", 1))
	if v > VERSION:
		push_warning("Campaign save is version %d, newer than this build's %d" % [v, VERSION])
	if v < 2:
		# v2: the economy (Phase 2). A v1 campaign starts it at zero.
		d["bank"] = {"salvage": 0, "carried": 0, "cores": 0, "keys": []}
		d["unlocks"] = {}
		v = 2
	# (later version steps go here: `if v < 3: ...; v = 3`)
	meta["version"] = VERSION
	for k in ["difficulty", "play_time", "clock", "day", "created"]:
		if not meta.has(k):
			meta[k] = {"difficulty": "normal", "play_time": 0.0, "clock": 0.12, "day": 0, "created": ""}[k]
	d["meta"] = meta
	if not d.has("player"):
		d["player"] = {}
	if not d.has("log"):
		d["log"] = {}
	if not d.has("bank"):
		d["bank"] = {"salvage": 0, "carried": 0, "cores": 0, "keys": []}
	if not d.has("unlocks"):
		d["unlocks"] = {}
	var lg: Dictionary = d["log"]
	if not lg.has("intel"):
		lg["intel"] = []
	if not lg.has("flags"):
		lg["flags"] = {}
	return d


## A one-line summary for the Continue button: zone, play time, completion.
static func summary(d: Dictionary) -> String:
	if d.is_empty():
		return ""
	var meta: Dictionary = d.meta
	var pl: Dictionary = d.player
	var mins := int(float(meta.get("play_time", 0.0)) / 60.0)
	var zone := str(pl.get("zone", "jungle")).capitalize()
	var pct := int(meta.get("completion", 0))
	return "%s  ·  %dh %02dm  ·  %d%% complete  ·  %s" % [zone, mins / 60, mins % 60, pct, str(meta.difficulty).capitalize()]
