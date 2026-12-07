extends RefCounted
## The save file: best wave / score per level and difficulty, kept in
## user://verdant_hold.cfg. Static, so menus and tests can call it without a
## running game: SaveData.best_for("desert", "hard").

const STATS_PATH := "user://verdant_hold.cfg"


## Best wave / score are kept per level and difficulty. The jungle keeps the
## keys from before there were levels ("best_wave_hard"), and older saves
## without any suffix count as jungle on Normal.
static func _stat_key(kind: String, level: String, diff: String) -> String:
	if level == "jungle":
		return "%s_%s" % [kind, diff]
	return "%s_%s_%s" % [kind, level, diff]


## [best wave, best score] for a level on a difficulty.
static func best_for(level: String, diff: String) -> Array:
	var cf := ConfigFile.new()
	if cf.load(STATS_PATH) != OK:
		return [0, 0]
	var legacy := level == "jungle" and diff == "normal"
	return [cf.get_value("stats", _stat_key("best_wave", level, diff), cf.get_value("stats", "best_wave", 0) if legacy else 0),
		cf.get_value("stats", _stat_key("best_score", level, diff), cf.get_value("stats", "best_score", 0) if legacy else 0)]


## Saves `wave` and `score` as the best for a level on a difficulty if they
## beat it (a later wave, or the same wave with more points). Returns true
## when they did.
static func record_best(level: String, diff: String, wave: int, score: int) -> bool:
	var b := best_for(level, diff)
	if wave < b[0] or (wave == b[0] and score <= b[1]):
		return false
	var cf := ConfigFile.new()
	cf.load(STATS_PATH)
	cf.set_value("stats", _stat_key("best_wave", level, diff), wave)
	cf.set_value("stats", _stat_key("best_score", level, diff), score)
	cf.save(STATS_PATH)
	return true
