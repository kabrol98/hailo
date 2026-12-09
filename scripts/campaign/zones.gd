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
	"meridian": {
		"name": "Meridian",
		"tier": 4,
		"level": "city",
		"script": "res://scripts/campaign/zones/meridian.gd",
		# the wave city's smog is tuned for 120 m; thinner over 400 m of streets
		# (and its dusk, which fills a frame of sky and long streets here, less orange)
		"atmosphere": {"day": {"fog_density": 0.0022},
			"dusk": {"fog_density": 0.0018, "sun_color": Color(1.0, 0.66, 0.46), "horizon": Color(0.78, 0.55, 0.42),
				"cloud": Color(0.72, 0.56, 0.5), "fog": Color(0.46, 0.42, 0.42), "vfog_albedo": Color(0.82, 0.74, 0.7),
				"ambient": Color(0.42, 0.44, 0.54)},
			"night": {"fog_density": 0.0035}},
		"views": [
			["landing", Vector3(0, 2.0, 184), Vector3(0, 4.0, 120)],
			["precinct", Vector3(18, 2.0, 30), Vector3(0, 3.0, 0)],
			["square", Vector3(14, 4.5, -108), Vector3(0, 2.0, -136)],
			["site", Vector3(-104, 2.0, 14), Vector3(-130, 4.0, -4)],
			["crater", Vector3(104, 2.0, 18), Vector3(132, 3.0, -2)],
			["spine", Vector3(104, 2.0, -104), Vector3(132, 10.0, -132)],
			["growth", Vector3(156, 3.0, -104), Vector3(134, 12.0, -132)],
			["arcade", Vector3(44, 2.0, -62), Vector3(44, 2.5, -100)],
			["garage", Vector3(-20, 2.0, 112), Vector3(-44, 6.0, 136)],
			["aerial", Vector3(-170, 90.0, 170), Vector3(10, 0.0, -10), 60.0],
		],
	},
}


## Dropship routes (design doc "World structure"): what opens a flight to each
## zone. keys: apex keys needed; capstones: zones whose main installation
## must be captured. Once open, flights go both ways. Zones not registered in
## ZONES yet are listed so the terminal can show what's ahead.
const ROUTES := {
	"jungle": {"name": "Jungle", "keys": [], "capstones": []},
	"desert": {"name": "Desert", "keys": ["jungle"], "capstones": []},
	"frost": {"name": "Frost", "keys": ["jungle"], "capstones": []},
	"meridian": {"name": "Meridian", "keys": [], "capstones": ["desert", "frost"]},
	"hulk": {"name": "The Hulk", "keys": ["jungle", "desert", "frost", "meridian"], "capstones": []},
}


## Why a flight to `id` isn't open, or "" when it is. `keys`: apex keys held;
## `capstones`: zones whose capstone is captured.
static func route_block(id: String, keys: Array, capstones: Array) -> String:
	var r: Dictionary = ROUTES.get(id, {})
	if r.is_empty():
		return "Unknown zone"
	for k in r.keys:
		if not keys.has(k):
			return "Defeat the %s apex" % str(ROUTES[k].name)
	for c in r.capstones:
		if not capstones.has(c):
			return "Capture the %s's main installation" % str(ROUTES[c].name)
	if not ZONES.has(id):
		return "Not built yet"
	return ""


static func has(id: String) -> bool:
	return ZONES.has(id)


static func info(id := "") -> Dictionary:
	return ZONES[current if id == "" else id]
