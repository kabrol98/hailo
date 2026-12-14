extends Node
## Campaign save test (design doc "New test jobs"): saving then loading gives
## the same state; the v1 fixture (tests/fixtures/campaign_v1.cfg) still
## loads; a damaged file falls back to the backup; writes leave no temporary
## file. Runs in the jungle zone:
##   godot --headless --fixed-fps 60 -- --test=savetest --zone=jungle
## Prints PASS / FAIL per check, then "SAVETEST DONE: N failure(s)".
##
## Loading is checked by building a second campaign controller from the saved
## file next to the first and comparing what each would save.

const Save = preload("res://scripts/campaign/save.gd")
const CampaignScript = preload("res://scripts/campaign/campaign.gd")

const FIXTURE := "res://tests/fixtures/campaign_v1.cfg"

var main: Node
var fails := 0
var camp: Node


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


func _check(name: String, ok: bool, detail := "") -> void:
	print("%s  %s%s" % ["PASS" if ok else "FAIL", name, ("  (" + detail + ")") if detail != "" else ""])
	if not ok:
		fails += 1


## Deep equality with a tolerance for floats (they go through text).
static func same(a, b, path := "") -> String:
	if (a is float or a is int) and (b is float or b is int):
		return "" if absf(float(a) - float(b)) < 1e-3 else "%s: %s != %s" % [path, a, b]
	if a is Vector3 and b is Vector3:
		return "" if (a as Vector3).distance_to(b) < 1e-3 else "%s: %s != %s" % [path, a, b]
	if a is Dictionary and b is Dictionary:
		for k in a:
			if not b.has(k):
				return "%s.%s missing" % [path, k]
			var r := same(a[k], b[k], "%s.%s" % [path, k])
			if r != "":
				return r
		for k in b:
			if not a.has(k):
				return "%s.%s extra" % [path, k]
		return ""
	if a is Array and b is Array:
		if a.size() != b.size():
			return "%s: %d items != %d" % [path, a.size(), b.size()]
		for i in a.size():
			var r := same(a[i], b[i], "%s[%d]" % [path, i])
			if r != "":
				return r
		return ""
	return "" if typeof(a) == typeof(b) and a == b else "%s: %s != %s" % [path, a, b]


## A second campaign controller that loads the current save file.
func _load_copy() -> Node:
	var c := CampaignScript.new()
	c.main = main
	c.arena = main.arena
	c.player = main.player
	c.waves = main.waves
	main.world.add_child(c)
	c.setup()
	c.director.disable()
	return c


func _run() -> void:
	camp = main.campaign
	_check("a campaign zone is loaded", camp != null)
	if camp == null:
		main.test_finished(fails)
		return
	camp.director.disable()
	Save.path = "user://savetest.cfg"
	Save.delete()
	var player: Node3D = main.player
	# make some progress to save
	camp.by_id["jungle.cache.west"].complete()
	camp.by_id["jungle.intel.landing"].complete()
	camp.intel_read.append("jungle.intel.landing")
	var sq = camp.director.by_id["west_camp"]
	sq.roster.remove_at(0)
	sq.roster[0]["hp"] = 31.0
	sq.roster[1]["elite"] = "cloaked"   # as if it had rolled one
	var hive: Node = camp.by_id["jungle.hive.ruins"]
	hive.pods[1].take_damage(1e6, "explosive", Vector3.ZERO, null)
	hive.alarms[0].take_damage(1e6, "explosive", Vector3.ZERO, null)
	camp.clock.set_time(0.37)
	camp.track(camp.by_id["jungle.uplink.east"])
	player.health = 63.0
	player.grenades = 1
	player.weapons[0].reserve = 17
	await get_tree().physics_frame
	var d1: Dictionary = camp.state_dict()
	_check("save writes", Save.write(d1) and FileAccess.file_exists(Save.path))
	_check("no temporary file is left", not FileAccess.file_exists(Save.path + ".tmp"))
	var d2 := Save.read()
	var diff := same(d1, d2)
	_check("read gives back what was written", diff == "", diff)

	var c2 := _load_copy()
	var d3: Dictionary = c2.state_dict()
	d3.meta.play_time = d1.meta.play_time
	d3.meta.created = d1.meta.created
	diff = same(d1, d3)
	_check("loading reproduces the saved state", diff == "", diff)
	_check("loaded: completed objectives stay complete", c2.by_id["jungle.cache.west"].is_complete())
	_check("loaded: kills stand and survivors keep their health", c2.director.by_id["west_camp"].size() == 2
		and float(c2.director.by_id["west_camp"].roster[0].hp) == 31.0)
	_check("loaded: a broken pod stays broken", c2.by_id["jungle.hive.ruins"].pods.size() == 2)
	_check("loaded: a broken alarm spore stays broken", c2.by_id["jungle.hive.ruins"].live_alarms().size() == 1)
	_check("loaded: elites stay elite (rolled or forced)", c2.director.by_id["west_camp"].roster[1].elite == "cloaked"
		and c2.director.by_id["hive_core"].roster[1].elite == "warden")
	c2.queue_free()
	await get_tree().physics_frame

	# a damaged file falls back to the backup
	Save.write(d1)   # the first file is now the .bak
	# (a crash mid-write leaves an empty file; garbage would make ConfigFile
	# log a parse ERROR, which fails the run)
	var f := FileAccess.open(Save.path, FileAccess.WRITE)
	f.close()
	var d4 := Save.read()
	diff = same(d1, d4)
	_check("a damaged save falls back to its backup", not d4.is_empty() and diff == "", diff)

	# the v1 fixture
	Save.path = FIXTURE
	var fx := Save.read()
	_check("the v1 fixture reads", not fx.is_empty() and str(fx.meta.difficulty) == "hard")
	_check("migration fills in what v1 left out", int(fx.meta.version) == Save.VERSION and fx.has("log")
		and (fx.log.intel as Array).is_empty() and fx.meta.has("day"))
	var c3 := _load_copy()
	_check("the fixture loads into a campaign", c3.by_id["jungle.cache.west"].is_complete()
		and c3.by_id["jungle.uplink.west"].is_complete() and c3.difficulty == "hard"
		and absf(c3.clock.t - 0.7) < 0.01 and c3.director.by_id["west_camp"].size() == 1
		and c3.tracked == c3.by_id["jungle.hive.ruins"])
	c3.queue_free()
	Save.path = "user://savetest.cfg"
	Save.delete()
	print("SAVETEST DONE: %d failure(s)" % fails)
	main.test_finished(fails)
