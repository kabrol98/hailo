extends Node
## The campaign's guided opening (design doc "Start of the campaign"): radio
## lines that teach the new verbs the first time each comes up, in the order
## a player meets them: the compass and tracker, a patrol that hasn't seen
## you, salvage, the outpost terminal, the first upgrade, a captured hive.
## Each step fires once per campaign (campaign.flags["tut_<step>"], saved).
## Bot runs skip it.

const STEPS := {
	"start": [
		"OKAFOR: Compass marks what we know about. Press N, or down on the pad, if you'd sooner do another job first.",
		"OKAFOR: Map's on M, or View. I'd start with that recorder, and then the uplinks.",
	],
	"spotted": [
		"OKAFOR: Thorn. They don't know we're here till they see us or hear us.",
		"OKAFOR: If one of them starts to look your way, get down and stay down. Pick your fight.",
	],
	"salvage": [
		"OKAFOR: Hang on to that. It's scrap till we get it to an outpost. Then it's money.",
		"OKAFOR: Go down out there and you'll drop the lot. It'll still be lying where you fell.",
	],
	"terminal": [
		"OKAFOR: Terminal's yours. Hold E, or X, to change guns and spend what you've banked.",
	],
	"upgrade": [
		"OKAFOR: That works straight away. The heavy stuff costs cores, and nobody can take those off you.",
	],
	"outpost": [
		"OKAFOR: Nest's down, so it's ours. Ammo, a terminal, and a beacon to fly from.",
		"OKAFOR: They'll want it back. Look in on it after dark.",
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
	campaign.say(STEPS[step])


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
