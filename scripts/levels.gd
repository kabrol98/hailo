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
}

## Display order on the mission screen.
const ORDER := ["jungle"]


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
