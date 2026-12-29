extends RefCounted
## Campaign zone registry. A zone is a level script sized for open-world play
## (scripts/campaign/zones/<id>.gd, usually extending the matching wave level
## so it reuses its set pieces); "level" names the wave level whose atmosphere
## and texts it borrows. See the campaign design doc for the zone plan.

## The zone being played this session, or "" in wave mode.
static var current := ""
## The difficulty a campaign started from the menu plays on ("" = settings').
static var difficulty := ""
## The home screen's Campaign button (on since the Phase 4 release; the
## --campaign-menu flag is kept as a no-op for old scripts).
static var menu := true

const ZONES := {
	"jungle": {
		"name": "Jungle",
		"tier": 1,
		"level": "jungle",
		"brief": "The last position we hold. Nobody past the creek has answered the radio since the Thorn came out of the trees.",
		"script": "res://scripts/campaign/zones/jungle.gd",
		# QA / bench cameras: [name, camera, look target(, fov)], heights
		# measured from the ground under each point
		"views": [
			["landing", Vector3(1.5, 1.8, 174), Vector3(0, 3.0, 30)],
			["bridge", Vector3(-9, 2.2, 113), Vector3(0, 2.0, 0)],
			["home", Vector3(14, 2.0, 30), Vector3(0, 3.0, -6)],
			["falls", Vector3(41, 2.0, 5), Vector3(97, 10.0, 14)],
			["drowned", Vector3(-24, 2.0, 92), Vector3(30, 9.0, 40)],
			["temple", Vector3(-104, 2.2, -76), Vector3(-122, 6.0, -120)],
			["wreck", Vector3(74, 2.0, 136), Vector3(96, 13.0, 122)],
			["nest", Vector3(-24, 2.0, -104), Vector3(-46, 6.0, -90)],
			["relay", Vector3(56, 2.0, -106), Vector3(122, 5.0, -120)],
			["passage", Vector3(-73, 1.7, -51), Vector3(-90, 2.5, -66)],
			["overlook", Vector3(-6, 2.4, -88), Vector3(0, 0.0, 60)],
			["aerial", Vector3(-150, 60.0, 170), Vector3(10, 0.0, -10), 60.0],
		],
		# the river lies sixteen metres down: its mist starts there
		"atmosphere": {
			"*": {"fog_height": -13.0},
			"day": {"fog_density": 0.0026, "fog_height_density": 0.12},
			"dusk": {"fog_density": 0.0036, "fog_height_density": 0.16},
			"night": {"fog_density": 0.006, "fog_height_density": 0.2},
		},
	},
	"desert": {
		"name": "Desert",
		"tier": 2,
		"level": "desert",
		"brief": "One long canyon, and something at the far end that shoots down whatever flies over it. Six crews found out before you did.",
		"script": "res://scripts/campaign/zones/desert.gd",
		"views": [
			["landing", Vector3(-157, 12.6, 151), Vector3(142, 40.0, -142)],
			["crash", Vector3(-153, 13.2, 157), Vector3(-172, 12.0, 163)],
			["fork", Vector3(-58, 5.5, 130), Vector3(-20, 10.0, 136)],
			["pumps", Vector3(6, 4.4, 112), Vector3(28, 8.0, 140)],
			["cliff", Vector3(-60, 13.4, 144), Vector3(0, 9.0, 135)],
			["relay", Vector3(-26, 2.0, 24), Vector3(6, 4.0, -4)],
			["slot", Vector3(-31, 3.0, 40), Vector3(-34, 8.0, 64)],
			["ruins", Vector3(32, 4.0, -80), Vector3(12, 5.0, -108)],
			["heron", Vector3(112, 4.5, -42), Vector3(137, 4.0, -31)],
			["mesa", Vector3(165, 23.7, -155), Vector3(142, 30.0, -142)],
			["aerial", Vector3(-185, 95.0, 185), Vector3(0, 0.0, 0), 60.0],
		],
		# over the desert level's: a dusk that doesn't drown 300 m of sand in
		# orange haze (and dawn, its mirror)
		"atmosphere": {
			"dusk": {"sun_color": Color(1.0, 0.66, 0.44), "horizon": Color(0.92, 0.62, 0.44),
				"ambient": Color(0.56, 0.5, 0.54), "fog": Color(0.64, 0.52, 0.46), "fog_density": 0.0022,
				"fog_height_density": 0.05, "sun_scatter": 0.1, "vfog_density": 0.004, "vfog_albedo": Color(0.9, 0.8, 0.72)},
			"day": {"fog_density": 0.0019, "vfog_density": 0.0022},
		},
	},
	"frost": {
		"name": "Frost",
		"tier": 3,
		"level": "arctic",
		"brief": "The array went quiet four days ago. The last thing it sent was a weather report.",
		"script": "res://scripts/campaign/zones/frost.gd",
		"views": [
			["start", Vector3(104, 1.8, 168), Vector3(60, 3.6, 140)],
			["icefall", Vector3(44, 1.8, 140), Vector3(68, 0.0, 70)],
			["cave", Vector3(-36, 1.9, 156), Vector3(-10, 3.0, 178)],
			["depot", Vector3(-88, 3.1, 112), Vector3(-126, 2.0, 80)],
			["gorge", Vector3(-24, 1.8, 30), Vector3(-20, 11.0, 0)],
			["climb", Vector3(-40, 2.0, 8), Vector3(-34, 10.0, -122)],
			["overlook", Vector3(-62, 3.0, 54), Vector3(-10, 3.0, 130)],
			["rime", Vector3(40, 2.0, -14), Vector3(68, 5.6, 58)],
			["masts", Vector3(114, 3.0, -34), Vector3(134, 6.0, -58)],
			["seed", Vector3(-104, 1.8, -112), Vector3(-138, 2.9, -106)],
			["station", Vector3(-60, 2.0, -86), Vector3(-30, 9.0, -116), 70.0],
			["shaft", Vector3(-36, 1.8, -110), Vector3(-38, 2.0, -126), 80.0],
			["upper", Vector3(-24, 7.0, -112), Vector3(-40, 6.0, -126)],
			["roof", Vector3(-20, 17.6, -130), Vector3(-40, 16.0, -118)],
			["aerial", Vector3(150, 130.0, 230), Vector3(-10, 0.0, -20), 60.0],
		],
	},
	"meridian": {
		"name": "Meridian",
		"tier": 4,
		"level": "city",
		"brief": "The city emptied in a single night. Something has grown up through the middle of it since.",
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
	"hulk": {
		"name": "The Hulk",
		"tier": 5,
		"level": "ship",
		"brief": "The ship they came in. It has been lying here with its heart still beating, and everything out there answers to it.",
		"script": "res://scripts/campaign/zones/hulk.gd",
		"views": [
			["landing", Vector3(0, 2.0, 186), Vector3(0, 3.0, 90)],
			["base", Vector3(30, 3.0, 42), Vector3(0, 3.0, 0)],
			["hatchery", Vector3(-96, 3.0, 142), Vector3(-125, 2.0, 116)],
			["bulkhead", Vector3(-98, 3.0, -94), Vector3(-120, 4.0, -128)],
			["spine", Vector3(106, 3.0, -94), Vector3(125, 6.0, -126)],
			["corridor", Vector3(0, 2.0, -42), Vector3(0, 5.0, -110)],
			["heart", Vector3(26, 3.0, -114), Vector3(0, 9.0, -150)],
			["aerial", Vector3(-175, 85.0, 175), Vector3(10, 0.0, -30), 60.0],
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
