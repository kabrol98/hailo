extends RefCounted
## Campaign zone registry. A zone is a level script sized for open-world play
## (scripts/campaign/zones/<id>.gd, usually extending the matching wave level
## so it reuses its set pieces); "level" names the wave level whose atmosphere
## and texts it borrows. See the campaign design doc for the zone plan.

## The zone being played this session, or "" in wave mode.
static var current := ""
## The difficulty a campaign started from the menu plays on ("" = settings').
static var difficulty := ""
## The home screen's Campaign button stays hidden until Phase 1's gate (a
## playtest of the jungle loop); --campaign-menu shows it.
static var menu := false

const ZONES := {
	"jungle": {
		"name": "Jungle",
		"tier": 1,
		"level": "jungle",
		"script": "res://scripts/campaign/zones/jungle.gd",
		# QA / bench cameras: [name, camera, look target(, fov)], heights
		# measured from the ground under each point
		"views": [
			["home", Vector3(14, 2.0, 30), Vector3(0, 3.0, -6)],
			["overlook", Vector3(5, 3.0, -56), Vector3(0, 0.0, 60)],
			["ruins", Vector3(-102, 2.0, -92), Vector3(-120, 3.0, -112)],
			["creek", Vector3(-30, 1.8, 70), Vector3(60, 1.0, 68)],
			["crash", Vector3(100, 2.0, 140), Vector3(118, 2.5, 118)],
			["landing", Vector3(0, 2.0, 178), Vector3(0, 3.0, 60)],
			["aerial", Vector3(-150, 70.0, 150), Vector3(20, 0.0, -20), 60.0],
		],
	},
}


static func has(id: String) -> bool:
	return ZONES.has(id)


static func info(id := "") -> Dictionary:
	return ZONES[current if id == "" else id]
