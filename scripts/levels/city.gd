extends "res://scripts/levels/city/district.gd"
## Level: Meridian Block. An evacuated city district on a three-by-three street
## grid. A fortified police precinct holds the centre block. Around it are a
## paved square with a monument and fountain (north), a park (south), a
## construction site with a tower crane (west) and a crater where a Thorn pod
## came down and drove a spike into a tower block (east). A corner building
## north-east of the precinct has collapsed into the street. The Thorn come in
## along the eight streets that run out of the district.

## Builders share this level’s materials, batches and RNG. Keep the layout
## sequence here and the overridable steps available to campaign Meridian.

const CivicKit = preload("res://scripts/environment/civic_kit.gd")
const Wreckage = preload("res://scripts/levels/city/wreckage.gd")
const Construction = preload("res://scripts/levels/city/construction.gd")
const PublicSpace = preload("res://scripts/levels/city/public_space.gd")
const Streets = preload("res://scripts/levels/city/streets.gd")
const Precinct = preload("res://scripts/levels/city/precinct.gd")
const Buildings = preload("res://scripts/levels/city/buildings.gd")


func _init() -> void:
	level_seed = 5521
	cover_color = Color(0.33, 0.31, 0.28)   # soot and dust instead of moss
	player_spawn = Vector3(0, 0.5, 9)


## Drop isolated patches smaller than a square metre. The two crates
## west of the precinct otherwise bake a tiny island that traps enemies
## knocked onto them. They should path from the pavement below.
func _nav_mesh(agent: Dictionary) -> NavigationMesh:
	var nm := super(agent)
	nm.region_min_size = 1.0 / nm.cell_size
	return nm


func _layout() -> void:
	_define_ground()
	_terrain()
	_bounds()
	_pavements()
	_markings()
	_city()
	Streets.spawn_markers(self)
	_precinct()
	_plaza()
	_park()
	_site()
	_crash()
	_ruin()
	_streets()
	_streetlights()
	_barrels()
	_debris()
	_flush_batches()


## Paved areas, craters and rubble mounds are rasterised onto the terrain grid
## up front, so `_raw_height` is a lookup.
func _define_ground() -> void:
	var n := GRID_HALF * 2 + 1
	g_h.resize(n * n)
	g_rub.resize(n * n)
	g_lawn.resize(n * n)
	g_h.fill(0.0)
	g_rub.fill(0.0)
	g_lawn.fill(0.0)
	# centre block: precinct yard; north: plaza; park: a sidewalk ring round
	# the lawn; site and crash block: sidewalks on their street sides
	slabs.append([Rect2(-17, -17, 34, 3), mats.sidewalk])
	slabs.append([Rect2(-17, 14, 34, 3), mats.sidewalk])
	slabs.append([Rect2(-17, -14, 3, 28), mats.sidewalk])
	slabs.append([Rect2(14, -14, 3, 28), mats.sidewalk])
	slabs.append([Rect2(-12.5, -10, 22, 20), mats.plaza])   # the precinct's forecourt
	slabs.append([Rect2(-17, -EDGE, 34, EDGE - 27), mats.plaza])
	slabs.append([Rect2(-17, 27, 34, 3), mats.sidewalk])
	slabs.append([Rect2(-17, 30, 3, EDGE - 30), mats.sidewalk])
	slabs.append([Rect2(14, 30, 3, EDGE - 30), mats.sidewalk])
	slabs.append([Rect2(-30, -17, 3, 34), mats.sidewalk])          # site, street side
	slabs.append([Rect2(-EDGE, -17, EDGE - 30, 3), mats.sidewalk])
	slabs.append([Rect2(-EDGE, 14, EDGE - 30, 3), mats.sidewalk])
	slabs.append([Rect2(27, -17, 3, 34), mats.sidewalk])           # crash block
	slabs.append([Rect2(30, -17, EDGE - 30, 3), mats.sidewalk])
	slabs.append([Rect2(30, 14, EDGE - 30, 3), mats.sidewalk])
	# along the outer city's street fronts, out to the horizon
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			# corner blocks (the north-east one has collapsed into the street)
			var x0 := RC + ROAD
			var ruin: bool = sx > 0 and sz < 0
			var zs := 46.0 if ruin else 27.0
			slabs.append([_rect_signed(sx, sz, x0, x0 + WALK, zs, FAR), mats.sidewalk])
			slabs.append([_rect_signed(sx, sz, (46.0 if ruin else x0 + WALK), FAR, x0, x0 + WALK), mats.sidewalk])
		# side blocks beyond the landmark blocks
		slabs.append([_rect_signed(sx, 1.0, 14, 17, EDGE, FAR), mats.sidewalk])
		slabs.append([_rect_signed(sx, -1.0, 14, 17, EDGE, FAR), mats.sidewalk])
		slabs.append([_rect_signed(1.0, sx, EDGE, FAR, 14, 17), mats.sidewalk])
		slabs.append([_rect_signed(-1.0, sx, EDGE, FAR, 14, 17), mats.sidewalk])
	for sl in slabs:
		var r: Rect2 = sl[0]
		for z in range(int(ceil(r.position.y)), int(floor(r.end.y)) + 1):
			for x in range(int(ceil(r.position.x)), int(floor(r.end.x)) + 1):
				if absi(x) > GRID_HALF or absi(z) > GRID_HALF:
					continue
				var d := minf(minf(x - r.position.x, r.end.x - x), minf(z - r.position.y, r.end.y - z))
				var i := _gi(x, z)
				g_h[i] = maxf(g_h[i], FLOOR_Y * clampf(d, 0.0, 1.0))
	# bomb craters in the roads, the pod's crater, and rubble where buildings fell
	craters = [[Vector2(RC, 6), 3.0, 0.7], [Vector2(-6, RC), 3.0, 0.6], [Vector2(-RC, -36), 3.2, 0.75],
		[Vector2(41, RC), 3.0, 0.65], [Vector2(CRASH.x, CRASH.z), 6.5, 1.7]]
	mounds = [[Vector2(38, -38), 8.5, 2.4], [Vector2(33, -29), 3.5, 0.8], [Vector2(-43, 10), 2.6, 1.1],
		[Vector2(51, -5), 3.5, 1.3], [Vector2(-RC - 1, 50), 2.5, 0.7]]
	for c in craters:
		var ctr: Vector2 = c[0]
		var r: float = c[1]
		var dep: float = c[2]
		for z in range(int(ctr.y - r * 1.6), int(ctr.y + r * 1.6) + 2):
			for x in range(int(ctr.x - r * 1.6), int(ctr.x + r * 1.6) + 2):
				var d := Vector2(x, z).distance_to(ctr)
				var i := _gi(x, z)
				var bowl := -dep * (1.0 - pow(minf(d / r, 1.0), 2.0))
				var rim := dep * 0.3 * exp(-pow((d - r) / (r * 0.3), 2.0))
				g_h[i] += bowl + rim
				g_rub[i] = maxf(g_rub[i], 1.0 - smoothstep(r * 0.7, r * 1.5, d))
	var mn := FastNoiseLite.new()
	mn.seed = 13
	mn.frequency = 0.3
	for m in mounds:
		var ctr: Vector2 = m[0]
		var r: float = m[1]
		var ht: float = m[2]
		for z in range(int(ctr.y - r), int(ctr.y + r) + 2):
			for x in range(int(ctr.x - r), int(ctr.x + r) + 2):
				var d := Vector2(x, z).distance_to(ctr)
				if d > r:
					continue
				var i := _gi(x, z)
				var k := 0.5 + 0.5 * cos(PI * d / r)
				g_h[i] += ht * k * (1.0 + mn.get_noise_2d(x, z) * 0.35)
				g_rub[i] = maxf(g_rub[i], 1.0 - smoothstep(r * 0.75, r * 1.05, d))
	# park lawn, cut by two crossing paths
	for z in range(30, int(EDGE) + 1):
		for x in range(-14, 15):
			var p := Vector2(x, z)
			var path := minf(absf(x), absf(z - PARK.z))
			path = minf(path, absf(p.distance_to(Vector2(PARK.x, PARK.z)) - 7.5))
			g_lawn[_gi(x, z)] = smoothstep(1.0, 2.2, path)
	# grit and debris in the construction site
	for z in range(-14, 15):
		for x in range(-50, -29):
			var i := _gi(x, z)
			g_rub[i] = maxf(g_rub[i], 0.55 + mn.get_noise_2d(x * 0.5, z * 0.5) * 0.4)
	# spawn points: the ends of the streets leaving the district
	for p in [Vector3(RC, 0, -57), Vector3(-RC, 0, -57), Vector3(RC, 0, 57), Vector3(-RC, 0, 57),
			Vector3(57, 0, RC), Vector3(57, 0, -RC), Vector3(-57, 0, RC), Vector3(-57, 0, -RC)]:
		spawn_points.append(p)


func _raw_height(x: float, z: float) -> Array:
	var i := _gi(int(x), int(z))
	return [g_h[i], g_rub[i], g_lawn[i]]


## The paved slabs over the raised ground, with a concrete curb on each edge.
func _pavements() -> void:
	Streets.pavements(self)


## Lane dashes, crossings and stop lines (worn paint).
func _markings() -> void:
	Streets.markings(self)


func _city() -> void:
	Buildings.build_blocks(self)


## One city building: a box with a parapet, cornices, a window grid and shop
## fronts on the walls that face a street; some get a setback top, a fire
## escape or a burning floor.
func _building(r: Rect2, h: float, mat: Material, collide: bool) -> void:
	Buildings.building(self, r, h, mat, collide)


## Windows (glass, broken, boarded, lit at night) and shop fronts on one wall.
## `fc` is the wall's centre at ground level, `n` its outward normal.
func _facade(fc: Vector3, n: Vector3, length: float, h: float, style: Dictionary, shops: bool) -> void:
	Buildings.facade(self, fc, n, length, h, style, shops)


## Scorch a tapering plume into the wall above a burning window.
func _soot(p: Vector3, normal: Vector3, w: float, h: float) -> void:
	Buildings.soot(self, p, normal, w, h)


## A light with no visible bulb (dimmed by day like the lamps).
func _glow(pos: Vector3, color: Color, energy: float, range_m: float, can_shadow := false) -> void:
	Streets.glow(self, pos, color, energy, range_m, can_shadow)


## Striped police barrier on trestles; knocked over it lies on its side.
func _sawhorse(p: Vector3, yaw: float, fallen: bool) -> void:
	Streets.sawhorse(self, p, yaw, fallen)


func _precinct() -> void:
	Precinct.build(self)


## Row of concrete jersey barriers from `a` to `b`.
func _jersey(a: Vector3, b: Vector3) -> void:
	Precinct.jersey(self, a, b)


## An abandoned car. kind: "car", "police", "taxi"; "burnt" leaves a charred
## shell; `roll` turns it onto its side or roof.
func _car(pos: Vector3, yaw: float, paint: Color, kind := "car", roll := 0.0) -> void:
	Streets.car(self, pos, yaw, paint, kind, roll)


## City bus slewed across a junction.
func _bus(pos: Vector3, yaw: float) -> void:
	Streets.bus(self, pos, yaw)


## Abandoned traffic in the streets, a bus in the south-east junction, a
## crashed police roadblock and traffic lights.
func _streets() -> void:
	Streets.place_traffic(self)


## Sodium streetlights down every street, some broken.
func _streetlights() -> void:
	Streets.streetlights(self)


func _streetlight(p: Vector3, inward: Vector3, broken: bool) -> void:
	Streets.streetlight(self, p, inward, broken)


func _barrels() -> void:
	Streets.barrels(self)


## Meridian Square: paved, with a dry fountain round an obelisk, planters,
## benches, a news kiosk, a bus shelter and the shuttered metro entrance.
func _plaza(o := Vector3.ZERO) -> void:
	PublicSpace.plaza(self, o)


## Mercer Park: lawn, trees, a bandstand, benches and a fallen tree.
func _park(o := Vector3.ZERO) -> void:
	PublicSpace.park(self, o)


## Construction site: hoarding, a two-storey concrete frame with scaffold
## ramps, a tower crane, a site cabin and stacked materials.
func _site(o := Vector3.ZERO) -> void:
	Construction.site(self, o)


## The Thorn pod: a glowing seed half-buried in its crater, one spine driven
## into the tower block behind it. The alien cache grows at the crater rim.
func _crash(o := Vector3.ZERO) -> void:
	Wreckage.crash(self, o)


## The north-east corner building came down into the junction: a rubble slope
## up to what is left of its first floor, wall stubs and burning wreckage.
func _ruin() -> void:
	Wreckage.ruin(self)


## Rubble chunks around craters, mounds and the ruin; litter on the streets.
func _debris() -> void:
	Wreckage.debris(self)
