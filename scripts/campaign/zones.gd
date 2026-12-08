extends RefCounted
## Campaign zone registry. A zone is a level script sized for open-world play
## (scripts/campaign/zones/<id>.gd, usually extending the matching wave level
## so it reuses its set pieces); "level" names the wave level whose atmosphere
## and texts it borrows. See the campaign design doc for the zone plan.

## The zone being played this session, or "" in wave mode.
static var current := ""

const ZONES := {
	"jungle": {
		"name": "Jungle",
		"tier": 1,
		"level": "jungle",
		"script": "res://scripts/campaign/zones/jungle.gd",
	},
}


static func has(id: String) -> bool:
	return ZONES.has(id)


static func info(id := "") -> Dictionary:
	return ZONES[current if id == "" else id]
