extends Node
## The campaign's guided opening (design doc "Start of the campaign"): radio
## lines that teach the new verbs the first time each comes up, in the order
## a player meets them: the compass and tracker, a patrol that hasn't seen
## you, salvage, the outpost terminal, the first upgrade, a captured hive.
## Each step fires once per campaign (campaign.flags["tut_<step>"], saved).
## Bot runs skip it.

const STEPS := {
	"start": [
		"COMMAND: Verdant Hold, Command. You're at the {where}, the last position we hold.",
		"COMMAND: The compass up top marks what we know about. The tracker says what to do next; N or D-pad down picks another.",
		"COMMAND: M or View opens the map. Start with the landing zone recorder and the uplinks.",
	],
	"spotted": [
		"COMMAND: Contact. Out here the Thorn don't know where you are until they see or hear you.",
		"COMMAND: The marker over their heads fills as they notice you. Crouch, keep to the undergrowth, and pick your fight.",
	],
	"salvage": [
		"COMMAND: That's salvage. You carry it until you reach an outpost, where it's banked.",
		"COMMAND: Go down out there and you drop it. Walk back to the case to get it.",
	],
	"terminal": [
		"COMMAND: Every outpost has a terminal. Hold E or X at it to swap weapons from the stash and buy upgrades.",
	],
	"upgrade": [
		"COMMAND: Upgrades take effect at once. Thorn cores buy the heavy stuff, and you never lose them.",
	],
	"outpost": [
		"COMMAND: Hive's down and the ground is ours. It's an outpost now: ammo, a terminal, and a fast-travel beacon.",
		"COMMAND: The Thorn will want it back. Keep an eye on it after dark.",
	],
}

## Tests: run even in an autotest.
static var force := false

var campaign: Node
var _t := 0.0


func _ready() -> void:
	campaign.economy_changed.connect(_on_economy)
	campaign.objective_changed.connect(_on_objective)


func _physics_process(delta: float) -> void:
	_t -= delta
	if _t > 0.0:
		return
	_t = 0.5
	if not _live():
		return
	if not _done("start") and campaign.main.game_started:
		_fire("start")
		return
	if not _done("spotted"):
		for e in get_tree().get_nodes_in_group("aware"):
			if is_instance_valid(e) and e.alive and e.awareness in ["investigate", "combat"] \
					and (e as Node3D).global_position.distance_to(campaign.player.global_position) < 60.0:
				_fire("spotted")
				return
	if _done("salvage") and not _done("terminal") and campaign.salvage_banked > 0 and campaign.at_outpost():
		_fire("terminal")


func _live() -> bool:
	return campaign != null and (force or not campaign.main.autotest) and campaign.player != null \
		and is_instance_valid(campaign.player) and campaign.player.is_alive()


func _done(step: String) -> bool:
	return bool(campaign.flags.get("tut_" + step, false))


## Play a step's lines on the radio (after any already playing) and mark it.
func _fire(step: String) -> void:
	campaign.flags["tut_" + step] = true
	var lines: Array = []
	for l in STEPS[step]:
		lines.append(str(l).replace("{where}", _where()))
	campaign.say(lines)


## The captured outpost nearest the player (the start may be in any zone).
func _where() -> String:
	var best := "%s landing zone" % str(campaign.main.Zones.info().name).trim_prefix("The ")
	var bd := 1e9
	var pp: Vector3 = campaign.player.global_position
	for o in campaign.outposts:
		var d := Vector2(o.at.x - pp.x, o.at.z - pp.z).length()
		if o.captured and d < bd and d < 60.0:
			bd = d
			# (`said`: what Command calls it, where no line has its name)
			best = str(o.get("said", o.name))
	return best


func _on_economy() -> void:
	if not _live():
		return
	if not _done("salvage") and campaign.salvage_carried > 0:
		_fire("salvage")
	elif not _done("upgrade") and campaign.unlocks.keys().any(func(k): return k not in campaign.Progression.START_UNLOCKS \
			and k not in ["breacher", "marksman"]):
		_fire("upgrade")


func _on_objective(o: Node) -> void:
	if _live() and not _done("outpost") and o.is_complete() and not o.outpost.is_empty() and o.kind == "hive":
		_fire("outpost")
