extends RefCounted
## Level registry. Each entry describes one map: the script that builds it
## (extends scripts/arena.gd), the text and card image the mission screen
## shows, where the menu camera circles, and any atmosphere overrides.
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
		"resupply": "Resupply at the bunker cache",
		"fallen": "THE OUTPOST HAS FALLEN",
		# menu camera circles `center` at `radius`, `height` metres up
		"menu_orbit": {"center": Vector3(0, 2.5, -2), "radius": 46.0, "height": 20.0},
		# camera [position, look target] and time of day for the card image
		"card_shot": [Vector3(-15, 8, 21), Vector3(3, 1.5, -5)],
		"card_tod": "day",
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
		"resupply": "Resupply at the relay station cache",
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
			"dusk": {"sun_color": Color(1.0, 0.52, 0.26), "top": Color(0.16, 0.17, 0.36), "horizon": Color(1.0, 0.52, 0.26),
				"cloud_cover": 0.22, "ambient": Color(0.62, 0.46, 0.42), "fog": Color(0.82, 0.5, 0.3), "fog_density": 0.0035,
				"fog_height_density": 0.06, "vfog_density": 0.007, "vfog_albedo": Color(1.0, 0.75, 0.55)},
			"night": {"ambient": Color(0.2, 0.24, 0.36), "cloud_cover": 0.15},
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
			"dusk": {"sun_color": Color(1.0, 0.5, 0.24), "top": Color(0.2, 0.2, 0.34), "horizon": Color(1.0, 0.5, 0.25),
				"cloud": Color(0.95, 0.55, 0.4), "cloud_cover": 0.55, "ambient": Color(0.42, 0.42, 0.52),
				"fog": Color(0.5, 0.4, 0.38), "fog_density": 0.0028, "fog_height_density": 0.05, "vfog_density": 0.006,
				"vfog_albedo": Color(0.95, 0.75, 0.6), "exposure": 1.0, "pollen": false},
			"night": {"ambient": Color(0.16, 0.19, 0.28), "fog": Color(0.07, 0.07, 0.09), "fog_density": 0.006,
				"fog_height_density": 0.1, "vfog_density": 0.012, "stars": 0.35, "horizon": Color(0.12, 0.09, 0.08),
				"cloud": Color(0.09, 0.08, 0.09)},
		},
	},
}

## Display order on the mission screen.
const ORDER := ["jungle", "desert", "city"]


static func ids() -> Array:
	return ORDER


static func has(id: String) -> bool:
	return LEVELS.has(id)


static func info(id: String = "") -> Dictionary:
	if id == "":
		id = current
	return LEVELS.get(id, LEVELS.jungle)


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
