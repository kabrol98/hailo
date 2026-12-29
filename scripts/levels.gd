extends RefCounted
## Level registry. Each entry describes one map: the script that builds it
## (extends scripts/arena.gd), the text and card image the mission screen
## shows, the card and menu framing, and any atmosphere overrides.
##
## To add a level: write scripts/levels/<id>.gd, add an entry here, then
## render its card with `godot --path . -- --card=<id>` (see README).

## The level that is built this session. main.gd sets it from the settings.
static var current := "jungle"

const LEVELS := {
	"jungle": {
		"name": "Jungle Outpost",
		"tagline": "JUNGLE OUTPOST  //  WAVE DEFENSE",
		"blurb": "The Thorn are coming out of the trees. Hold the outpost as long as you can.",
		"card_blurb": "A bunker courtyard with two watchtowers, temple ruins and a crashed craft, ringed by jungle trails.",
		"script": "res://scripts/levels/jungle.gd",
		"card": "res://assets/levels/jungle.jpg",
		# shown on the card when the image hasn't been rendered
		"card_colors": [Color(0.05, 0.16, 0.06), Color(0.35, 0.5, 0.2)],
		# wave-cleared banner, and the extra line on the wave 1 banner
		"resupply": "Resupply: ammo caches · armory on the bunker's back wall",
		"intro": "Armory on the bunker's back wall · ammo caches by the east wall and at the crashed craft",
		"fallen": "THE OUTPOST HAS FALLEN",
		# QA views circle `center` at `radius`, `height` metres up
		"menu_orbit": {"center": Vector3(0, 2.5, -2), "radius": 46.0, "height": 20.0},
		# card and home camera [position, look target] and card time of day
		"card_shot": [Vector3(-15, 8, 21), Vector3(3, 1.5, -5)],
		"card_tod": "day",
		# optional QA stills for tests/views.gd / tools/shots.sh: [name, camera, look target(, fov)].
		# Without it, views.gd generates four orbit views around menu_orbit.
		"views": [
			["overview", Vector3(26.4, 27.0, 44.9), Vector3(0, 2, -2)],
			["bunker", Vector3(9.0, 2.2, 16.0), Vector3(0.0, 2.5, 0.0)],
			["trail", Vector3(-47, 1.9, 12), Vector3(-30, 2.5, 9)],
			["ruins", Vector3(-43, 3.0, -21), Vector3(-31, 2.5, -29)],
			["creek", Vector3(-22, 1.1, 40), Vector3(-5, 0.6, 45)],
			["crash", Vector3(18, 2.0, 22), Vector3(30, 2.5, 27)],
		],
		# per time-of-day overrides of atmosphere.gd's TOD table ("*" applies to all)
		"atmosphere": {},
	},
	"desert": {
		"name": "Desert Relay",
		"tagline": "DESERT RELAY  //  WAVE DEFENSE",
		"blurb": "The Thorn crossed the dunes overnight. Keep the relay station standing as long as you can.",
		"card_blurb": "A walled relay station in a canyon basin, with container cover, sandstone ruins and a buried dropship.",
		"script": "res://scripts/levels/desert.gd",
		"card": "res://assets/levels/desert.jpg",
		"card_colors": [Color(0.42, 0.22, 0.1), Color(0.9, 0.7, 0.42)],
		"resupply": "Resupply: ammo caches · armory on the relay station's back wall",
		"intro": "Armory on the station's back wall · ammo caches inside the station and by the buried dropship",
		"fallen": "THE RELAY HAS FALLEN",
		"menu_orbit": {"center": Vector3(0, 2.5, -3), "radius": 42.0, "height": 22.0},
		"card_shot": [Vector3(-16, 7, 22), Vector3(4, 2.5, -6)],
		"card_tod": "day",
		# hard sun, pale dusty sky, warm haze; no fireflies
		"atmosphere": {
			"*": {"fireflies": false},
			"day": {"sun_rot": Vector3(-58, -40, 0), "sun_color": Color(1.0, 0.93, 0.8), "sun_energy": 1.6,
				"top": Color(0.2, 0.4, 0.72), "horizon": Color(0.86, 0.78, 0.63), "ground": Color(0.4, 0.31, 0.2),
				"cloud_cover": 0.12, "ambient": Color(0.78, 0.7, 0.58), "ambient_energy": 0.9,
				"fog": Color(0.84, 0.74, 0.58), "fog_density": 0.003, "fog_height_density": 0.05, "sun_scatter": 0.2,
				"vfog_density": 0.007, "vfog_albedo": Color(1.0, 0.9, 0.75), "exposure": 0.92},
			"dusk": {"sun_color": Color(1.0, 0.65, 0.42), "top": Color(0.16, 0.17, 0.36), "horizon": Color(0.94, 0.59, 0.37),
				"cloud_cover": 0.22, "ambient": Color(0.62, 0.46, 0.42), "fog": Color(0.82, 0.5, 0.3), "fog_density": 0.0035,
				"fog_height_density": 0.06, "vfog_density": 0.007, "vfog_albedo": Color(1.0, 0.75, 0.55)},
			"night": {"ambient": Color(0.2, 0.24, 0.36), "cloud_cover": 0.15},
		},
	},
	"arctic": {
		"name": "Frost Array",
		"tagline": "FROST ARRAY  //  WAVE DEFENSE",
		"blurb": "The Thorn are coming down off the glacier. Keep the radar station on the air as long as you can.",
		"card_blurb": "A polar radar station on an ice shelf, with an icebreaker frozen in a lake, a fuel depot and a seed in the ice.",
		"script": "res://scripts/levels/arctic.gd",
		"card": "res://assets/levels/arctic.jpg",
		"card_colors": [Color(0.1, 0.16, 0.3), Color(0.75, 0.84, 0.94)],
		"resupply": "Resupply at the station cache",
		"intro": "Armory and human cache inside the station · alien cache by the frozen Thorn seed to the north-west",
		"fallen": "THE ARRAY HAS FALLEN",
		"menu_orbit": {"center": Vector3(0, 2.5, -3), "radius": 44.0, "height": 22.0},
		"card_shot": [Vector3(20, 9, 26), Vector3(-4, 2, -6)],
		"card_tod": "day",
		# low, cold sun; pink dusk; dark blue night with an aurora; blowing snow, no fireflies
		"atmosphere": {
			"*": {"fireflies": false, "pollen": false},
			"day": {"sun_rot": Vector3(-30, -35, 0), "sun_color": Color(1.0, 0.96, 0.92), "sun_energy": 1.2,
				"top": Color(0.14, 0.36, 0.74), "horizon": Color(0.74, 0.83, 0.93), "ground": Color(0.5, 0.55, 0.62),
				"cloud_cover": 0.3, "ambient": Color(0.62, 0.72, 0.88), "ambient_energy": 0.8,
				"fog": Color(0.78, 0.85, 0.93), "fog_density": 0.003, "fog_height_density": 0.05, "sun_scatter": 0.1,
				"vfog_density": 0.004, "vfog_albedo": Color(0.9, 0.95, 1.0), "exposure": 0.9},
			"dusk": {"sun_rot": Vector3(-7, -62, 0), "sun_color": Color(1.0, 0.58, 0.4), "sun_energy": 1.3,
				"top": Color(0.1, 0.13, 0.36), "horizon": Color(1.0, 0.55, 0.45), "ground": Color(0.14, 0.13, 0.2),
				"cloud": Color(1.0, 0.6, 0.6), "cloud_cover": 0.3, "ambient": Color(0.38, 0.44, 0.72), "ambient_energy": 0.5,
				"fog": Color(0.46, 0.44, 0.6), "fog_density": 0.003, "fog_height_density": 0.05, "sun_scatter": 0.3,
				"vfog_density": 0.005, "vfog_albedo": Color(0.8, 0.76, 0.88), "exposure": 1.0},
			"night": {"top": Color(0.006, 0.012, 0.04), "horizon": Color(0.03, 0.06, 0.1), "cloud_cover": 0.1,
				"ambient": Color(0.16, 0.22, 0.4), "ambient_energy": 0.4, "fog": Color(0.03, 0.05, 0.1),
				"fog_density": 0.006, "vfog_density": 0.012, "aurora": 1.0, "exposure": 1.25},
		},
	},
	"ship": {
		"name": "Thorn Hulk",
		"tagline": "THORN HULK  //  WAVE DEFENSE",
		"blurb": "A Thorn mothership came down and split open. We dug in inside the breach. Now they want their ship back.",
		"card_blurb": "A forward base dug into a crashed alien ship, under broken ribs, by a pulsing reactor heart and a hatchery.",
		"script": "res://scripts/levels/ship.gd",
		"card": "res://assets/levels/ship.jpg",
		"card_colors": [Color(0.08, 0.03, 0.1), Color(0.55, 0.2, 0.5)],
		"resupply": "Resupply at the command post cache",
		"intro": "Armory and human cache inside the command post · alien cache at the reactor heart to the north-east",
		"fallen": "THE BREACH HAS FALLEN",
		"menu_orbit": {"center": Vector3(0, 4.0, -4), "radius": 44.0, "height": 22.0},
		"card_shot": [Vector3(46, 4.5, -22), Vector3(2, 8, -4)],
		"card_tod": "dusk",
		# alien sky through the broken hull; drifting spores instead of fireflies
		"atmosphere": {
			"*": {"fireflies": true, "pollen_color": Color(1.25, 1.0, 1.3, 0.3), "firefly_color": Color(2.2, 0.6, 1.9, 0.9)},
			"day": {"sun_rot": Vector3(-56, -30, 0), "sun_color": Color(1.0, 0.95, 0.86), "sun_energy": 1.35,
				"top": Color(0.04, 0.26, 0.3), "horizon": Color(0.58, 0.68, 0.7), "ground": Color(0.08, 0.06, 0.08),
				"cloud": Color(0.88, 0.74, 0.86), "cloud_cover": 0.4, "sun_size": 0.05,
				"ambient": Color(0.56, 0.6, 0.66), "ambient_energy": 0.85,
				"fog": Color(0.5, 0.55, 0.6), "fog_density": 0.0035, "fog_height_density": 0.05, "sun_scatter": 0.15,
				"vfog_density": 0.008, "vfog_albedo": Color(0.88, 0.85, 0.88)},
			"dusk": {"sun_rot": Vector3(-14, -62, 0), "sun_color": Color(1.0, 0.6, 0.36), "top": Color(0.06, 0.07, 0.2),
				"horizon": Color(0.9, 0.5, 0.32), "cloud": Color(0.5, 0.32, 0.46), "cloud_cover": 0.45,
				"ambient": Color(0.38, 0.4, 0.56), "fog": Color(0.3, 0.27, 0.36), "fog_density": 0.0035,
				"sun_scatter": 0.1, "vfog_density": 0.01, "vfog_albedo": Color(0.75, 0.7, 0.85)},
			"night": {"top": Color(0.012, 0.006, 0.03), "horizon": Color(0.05, 0.025, 0.07), "cloud": Color(0.07, 0.045, 0.09),
				"ambient": Color(0.21, 0.21, 0.36), "fog": Color(0.04, 0.035, 0.07), "vfog_albedo": Color(0.62, 0.6, 0.85)},
		},
	},
	"city": {
		"name": "Meridian Block",
		"tagline": "MERIDIAN BLOCK  //  WAVE DEFENSE",
		"blurb": "The district was evacuated hours ago. The Thorn are coming up the streets. Hold the precinct as long as you can.",
		"card_blurb": "A fortified police precinct in an evacuated city district, with a plaza, a park, a building site and a Thorn pod speared into a tower block.",
		"script": "res://scripts/levels/city.gd",
		"card": "res://assets/levels/city.jpg",
		"card_colors": [Color(0.1, 0.1, 0.12), Color(0.78, 0.45, 0.24)],
		"resupply": "Resupply at the precinct cache",
		"intro": "Armory and human cache inside the precinct · alien cache at the crater's rim to the east",
		"fallen": "THE PRECINCT HAS FALLEN",
		"menu_orbit": {"center": Vector3(0, 3, -3), "radius": 34.0, "height": 22.0},
		"card_shot": [Vector3(-7, 7.5, 31), Vector3(14, 5, -5)],
		"card_tod": "dusk",
		# smoggy overcast day, orange dusk through smoke, sodium-lit night; no fireflies
		"atmosphere": {
			"*": {"fireflies": false},
			"day": {"sun_rot": Vector3(-55, -30, 0), "sun_color": Color(1.0, 0.95, 0.86), "sun_energy": 1.05,
				"top": Color(0.4, 0.45, 0.52), "horizon": Color(0.72, 0.71, 0.68), "ground": Color(0.16, 0.15, 0.14),
				"cloud": Color(0.86, 0.86, 0.85), "cloud_cover": 0.72, "ambient": Color(0.62, 0.64, 0.66), "ambient_energy": 0.95,
				"fog": Color(0.6, 0.6, 0.58), "fog_density": 0.004, "fog_height_density": 0.06, "sun_scatter": 0.1,
				"vfog_density": 0.01, "vfog_albedo": Color(0.85, 0.85, 0.82), "pollen": false},
			"dusk": {"sun_color": Color(1.0, 0.71, 0.53), "top": Color(0.18, 0.23, 0.38), "horizon": Color(0.82, 0.62, 0.51),
				"cloud": Color(0.78, 0.63, 0.57), "cloud_cover": 0.55, "ambient": Color(0.42, 0.42, 0.52),
				"fog": Color(0.5, 0.4, 0.38), "fog_density": 0.0028, "fog_height_density": 0.05, "vfog_density": 0.006,
				"vfog_albedo": Color(0.95, 0.75, 0.6), "exposure": 1.0, "pollen": false},
			"night": {"ambient": Color(0.16, 0.19, 0.28), "fog": Color(0.07, 0.07, 0.09), "fog_density": 0.006,
				"fog_height_density": 0.1, "vfog_density": 0.012, "stars": 0.35, "horizon": Color(0.12, 0.09, 0.08),
				"cloud": Color(0.09, 0.08, 0.09)},
		},
	},
}

## Display order on the mission screen.
const ORDER := ["jungle", "desert", "arctic", "ship", "city"]


static func ids() -> Array:
	return ORDER


static func has(id: String) -> bool:
	return LEVELS.has(id)


static func info(id: String = "") -> Dictionary:
	if id == "":
		id = current
	return LEVELS.get(id, LEVELS.jungle)


## The loading screen's picture: the campaign zone set in this biome, from its
## best side (1920 x 1080 stills off tools/shots.sh, see README "Loading
## screens").
static func wide_texture(id: String) -> Texture2D:
	var path := "res://assets/levels/%s_wide.jpg" % id
	return load(path) if ResourceLoader.exists(path) else card_texture(id)


static func card_texture(id: String) -> Texture2D:
	var path: String = info(id).card
	if ResourceLoader.exists(path):
		return load(path)
	# not rendered yet: a two-tone gradient in the level's colours
	var cols: Array = info(id).card_colors
	var g := Gradient.new()
	g.set_color(0, cols[0])
	g.set_color(1, cols[1])
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill_from = Vector2(0, 1)
	gt.fill_to = Vector2(1, 0)
	gt.width = 320
	gt.height = 180
	return gt
