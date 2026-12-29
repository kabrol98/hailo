extends Node
## Dropship flights between zones (design doc "Zones and travel"): fly from the
## jungle's landing pad to the Desert and back, through the real scene reloads,
## and check the save carries the campaign across: the destination zone loads
## with the player on its landing pad, banked salvage, cores, keys and unlocks
## come along, and the zone left behind keeps its objectives. Jungle zone:
##   godot --headless --fixed-fps 60 -- --test=flytest --zone=jungle
## Prints PASS / FAIL per check, then "FLYTEST DONE: N failure(s)".
##
## The test reparents itself to the root so it outlives each reload (as
## gamerules does for the home screen).

const Save = preload("res://scripts/campaign/save.gd")

var main: Node
var fails := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


func _check(name: String, ok: bool, detail := "") -> void:
	print("%s  %s%s" % ["PASS" if ok else "FAIL", name, ("  (" + detail + ")") if detail != "" else ""])
	if not ok:
		fails += 1


func _finish() -> void:
	Save.delete()
	print("FLYTEST DONE: %d failure(s)" % fails)
	main.test_finished(fails)


func _run() -> void:
	var camp: Node = main.campaign
	_check("a campaign zone is loaded", camp != null and camp.zone == "jungle")
	if camp == null:
		_finish()
		return
	Save.path = "user://flytest.cfg"
	Save.delete()
	camp.director.disable()
	reparent(get_tree().root)

	# Something to carry: banked salvage, cores, the jungle key, an unlock and
	# a finished jungle objective.
	camp.salvage_banked = 1234
	camp.cores = 3
	camp.keys = ["jungle"]
	camp.flags["flytest"] = true
	var up: Node = camp.by_id.get("jungle.uplink.west")
	_check("the jungle has its west uplink", up != null)
	if up != null and not up.is_complete():
		up.complete()
	# boarding banks what's carried (the uplink's reward)
	var bank: int = camp.salvage_banked + camp.salvage_carried

	# Off the pad, the flight is refused and nothing reloads.
	camp._place_player(camp.outpost("home").at)
	await _frames(5)
	_check("no flight away from a pad", not camp.fly("desert"))

	if not await _fly(camp, "desert"):
		_finish()
		return
	camp = main.campaign
	var sd: Dictionary = Save.read()
	_check("the flight saved the destination", str(sd.get("player", {}).get("zone", "")) == "desert",
		str(sd.get("player", {})))
	_check("the zone that loaded is the Desert", camp != null and camp.zone == "desert" and main.Zones.current == "desert",
		"zone=%s current=%s" % [camp.zone if camp else "-", main.Zones.current])
	if camp == null or camp.zone != "desert":
		_finish()
		return
	camp.director.disable()
	var land: Vector3 = camp.outpost("landing").at
	var pp: Vector3 = main.player.global_position
	_check("the player starts at the Desert's crash site", Vector2(pp.x - land.x, pp.z - land.z).length() < 6.0,
		"player %s, pad %s" % [pp.snapped(Vector3.ONE), land.snapped(Vector3.ONE)])
	_check("banked salvage, cores and keys came along", camp.salvage_banked == bank and camp.cores == 3 and camp.keys.has("jungle"),
		"salvage %d cores %d keys %s" % [camp.salvage_banked, camp.cores, camp.keys])
	_check("the log's flags came along", camp.flags.get("flytest", false))
	_check("the jungle's state rides along in the save", camp.state_dict().has("zone.jungle"))
	_check("a fresh zone starts with nothing done", camp.objectives.all(func(o): return not o.is_complete()))

	# No pad at a crash site: the relay's opens once it is taken.
	camp._place_player(land)
	await _frames(5)
	_check("no flight from the crash site", not camp.at_pad() and not camp.fly("jungle"))
	camp.by_id["desert.holdout.relay"].complete()
	bank = camp.salvage_banked + camp.salvage_carried
	_check("a flight in would now set down at the relay", camp._arrival() == "holdout.relay" or camp.outpost(camp._arrival()).get("pad", false),
		camp._arrival())

	# And back: the jungle loads as it was left.
	if not await _fly(camp, "jungle"):
		_finish()
		return
	camp = main.campaign
	_check("back in the jungle", camp != null and camp.zone == "jungle")
	if camp == null:
		_finish()
		return
	camp.director.disable()
	var up2: Node = camp.by_id.get("jungle.uplink.west")
	_check("the jungle kept its finished objective", up2 != null and up2.is_complete())
	_check("the Desert's state rides along too", camp.state_dict().has("zone.desert"))
	_check("salvage still banked", camp.salvage_banked == bank, "%d, expected %d" % [camp.salvage_banked, bank])
	_finish()


## Board at this zone's landing pad and fly to `dest`; wait for the new scene.
func _fly(camp: Node, dest: String) -> bool:
	camp._place_player(camp.outpost(camp._arrival()).at)
	await _frames(10)
	_check("at the %s dropship pad" % camp.zone, camp.at_pad())
	var why: String = camp.travel_blocked()
	var old := main.get_instance_id()
	var ok: bool = camp.fly(dest)
	_check("the dropship leaves %s for %s" % [camp.zone, dest], ok, why)
	if not ok:
		return false
	for i in 1200:
		await get_tree().process_frame
		var cs := get_tree().current_scene
		if cs != null and cs.get_instance_id() != old and cs.is_node_ready() and cs.get("campaign") != null:
			main = cs
			await _frames(10)
			return true
	_check("the next zone loaded", false, "no new scene after 1200 frames")
	return false


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame
