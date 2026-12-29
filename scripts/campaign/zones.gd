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
			["bridge", Vector3(5, 2.6, 114), Vector3(-2, 1.0, 0)],
			["home", Vector3(14, 2.0, 30), Vector3(0, 3.0, -6)],
			["falls", Vector3(41, 2.0, 5), Vector3(97, 10.0, 14)],
			["drowned", Vector3(-24, 2.0, 92), Vector3(30, 9.0, 40)],
			["temple", Vector3(-112, 2.6, -78), Vector3(-121, 4.0, -120)],
			["wreck", Vector3(74, 2.0, 136), Vector3(96, 13.0, 122)],
			["nest", Vector3(-24, 2.0, -104), Vector3(-46, 6.0, -90)],
			["relay", Vector3(62, 2.2, -112), Vector3(124, 4.0, -120)],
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
		"brief": "Canyon country. Six ships have tried to cross it this month. Something at the far end can see all of it.",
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
		"brief": "The station went quiet four days ago. Nobody there has asked for help.",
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
		"brief": "The last flights are leaving from the roofs. There are more people than seats.",
		"script": "res://scripts/campaign/zones/meridian.gd",
		# the wave city's smog is tuned for 120 m; thinner over 400 m of streets
		# (and its dusk, which fills a frame of sky and long streets here, less orange)
		"atmosphere": {"day": {"fog_density": 0.0022},
			"dusk": {"fog_density": 0.0018, "sun_scatter": 0.05, "sun_color": Color(1.0, 0.66, 0.46), "horizon": Color(0.78, 0.55, 0.42),
				"cloud": Color(0.72, 0.56, 0.5), "fog": Color(0.46, 0.42, 0.42), "vfog_albedo": Color(0.82, 0.74, 0.7),
				"ambient": Color(0.42, 0.44, 0.54)},
			"night": {"fog_density": 0.0035}},
		"views": [
			["landing", Vector3(13, 2.0, 161), Vector3(-9, 1.0, 138)],
			["overlook", Vector3(8, 2.6, 133.5), Vector3(50, 3.0, 20)],
			["park", Vector3(-46, 1.8, 160), Vector3(-76, 3.0, 128)],
			["galleria", Vector3(-74, 23.8, 92), Vector3(-58, 5.0, 76)],
			["atrium", Vector3(-57, 1.8, 76), Vector3(-70, 14.0, 90)],
			["fall", Vector3(-64, 1.8, 54), Vector3(-10, 12.0, 46)],
			["street", Vector3(-9, 1.8, 104), Vector3(-14, 6.0, 60)],
			["rail", Vector3(-134, 12.8, 56), Vector3(-131, 14.0, -10)],
			["site", Vector3(-103, 2.0, -4), Vector3(-130, 9.0, -28)],
			["precinct", Vector3(-6, 2.0, 24), Vector3(-24, 5.0, -4)],
			["square", Vector3(12, 1.8, -98), Vector3(-4, 6.0, -146)],
			["metro", Vector3(22, 1.7, -40), Vector3(-30, 1.5, -50)],
			["crater", Vector3(132, 2.0, -8), Vector3(84, 5.0, -32)],
			["spine", Vector3(88, 1.8, -28), Vector3(60, 17.0, 8)],
			["growth", Vector3(40, 23.8, 50), Vector3(62, 8.0, 8)],
			["garage", Vector3(46, 29.2, 150), Vector3(74, 2.0, 100)],
			["arcade", Vector3(-72, 1.8, 4), Vector3(-72, 2.2, -30)],
			["aerial", Vector3(-150, 100.0, 170), Vector3(10, 0.0, -10), 60.0],
		],
	},
	"hulk": {
		"name": "The Hulk",
		"tier": 5,
		"level": "ship",
		"brief": "It came down on the city, and it is still alive. Command has ordered you home.",
		"script": "res://scripts/campaign/zones/hulk.gd",
		"views": [
			["landing", Vector3(-160, 2.6, 176), Vector3(-112, 10.0, 160)],
			["plain", Vector3(-136, 2.4, 160), Vector3(-200, 8.0, 172)],
			["wound", Vector3(-76, 2.0, 162), Vector3(-116, 7.0, 164)],
			["hall", Vector3(-96, 2.0, 161), Vector3(-30, 5.0, 162)],
			["ledge", Vector3(-59, 2.0, 119), Vector3(-56, 1.0, 80), 70.0],
			["shaft", Vector3(17.5, 1.8, 158.5), Vector3(48, -6.0, 122), 80.0],
			["shaftfloor", Vector3(30, 1.8, 112), Vector3(40, 18.0, 150), 75.0],
			["hatchery", Vector3(-22, 2.0, 100), Vector3(-60, 2.0, 84)],
			["hold", Vector3(30, 2.0, 96), Vector3(30, 4.0, 30)],
			["bulkhead", Vector3(-41, 1.8, 2), Vector3(-74, -10.0, -36), 75.0],
			["cleft", Vector3(12, 2.0, -18), Vector3(-2, 10.0, -50), 70.0],
			["spine", Vector3(46, 14.0, -40), Vector3(84, 3.0, -56), 70.0],
			["vent", Vector3(-52, 2.0, -72), Vector3(-84, 2.0, -79)],
			["survivors", Vector3(-84, 1.8, -78.5), Vector3(-104, 1.0, -81), 75.0],
			["corridor", Vector3(0, 2.0, -44), Vector3(0, 0.0, -100)],
			["mouth", Vector3(0, 2.0, -105), Vector3(0, 10.0, -150)],
			["heart", Vector3(-1.4, 1.7, -136), Vector3(0, 9.0, -150), 75.0],
			["folded", Vector3(-14, 2.0, -130), Vector3(-25, 4.0, -177)],
		],
		# one evening, all day: what light there is inside doesn't come from the
		# sky. The air and the ambient light follow the camera (hulk.gd)
		"atmosphere": {
			"indoors": {"sun_energy": 0.0, "planet": 0.0, "stars": 0.0, "moon": 0.0, "disk": 0.0,
				"sun_rot": Vector3(-6, -80, 0), "sun_color": Color(1.0, 0.5, 0.25),
				"top": Color(0.15, 0.19, 0.28), "horizon": Color(0.78, 0.45, 0.25), "ground": Color(0.02, 0.014, 0.012),
				"cloud": Color(0.30, 0.25, 0.26), "cloud_cover": 0.75,
				"ambient": Color(0.44, 0.34, 0.36), "ambient_energy": 0.42, "sky_contrib": 0.0,
				"fog": Color(0.03, 0.013, 0.012), "fog_density": 0.0085, "fog_height_density": 0.0, "sun_scatter": 0.0,
				"vfog_density": 0.012, "vfog_albedo": Color(0.72, 0.74, 0.76), "vfog_emission": Color(0, 0, 0),
				"exposure": 1.15, "lamps": 1.0, "flood": 1.2, "pollen": true, "fireflies": true, "glow_threshold": 0.9,
				"pollen_color": Color(0.62, 0.62, 0.6, 0.25), "firefly_color": Color(1.5, 1.7, 1.2, 0.9)},
		},
	},
}


## Dropship routes (design doc "World structure"): what opens a flight to each
## zone. keys: apex keys needed; capstones: zones whose main installation
## must be captured. Once open, flights go both ways. Zones not registered in
## ZONES yet are listed so the terminal can show what's ahead.
const ROUTES := {
	"jungle": {"name": "Jungle", "keys": [], "capstones": []},
	"desert": {"name": "Desert", "keys": ["jungle"], "capstones": []},
	"frost": {"name": "Frost", "keys": ["jungle", "desert"], "capstones": []},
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
