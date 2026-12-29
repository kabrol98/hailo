extends Node3D
## Shared level builder. Each level is a script in scripts/levels/ that extends
## this one and overrides `_layout()` (and usually `_raw_height()`); this file
## holds the terrain mesh, navigation bake, material library, asset-pack
## batching and the props every outpost reuses (armory, ammo caches, towers,
## sandbags, barrels).
##
## A level must, inside `_layout()`:
##   - fill `spawn_points` (enemy entrances) and set `player_spawn`
##   - call `_terrain()` (after setting up whatever `_raw_height()` reads)
##   - place the armory (`_armory`) and both ammo caches (`_ammo_cache`)
## `build()` then flushes asset-pack batches and bakes the navigation mesh.

const BarrelScript = preload("res://scripts/barrel.gd")
const PickupScript = preload("res://scripts/pickup.gd")
const AmmoCache = preload("res://scripts/ammo_cache.gd")
const WeaponPickup = preload("res://scripts/weapon_pickup.gd")
const Weapons = preload("res://scripts/weapons.gd")
const Shaders = preload("res://scripts/shaders.gd")
const Horizon = preload("res://scripts/horizon.gd")
const FieldKit = preload("res://scripts/field_kit.gd")
const NatureKit = preload("res://scripts/nature_kit.gd")
const BuildCache = preload("res://scripts/build_cache.gd")

## [sway, sway_height, leaf tint, casts shadows, visual layer, follows grass density]
const KIT_CFG := {
	"tree": [0.5, 5.0, Color(0.78, 1.0, 0.72), true, 1, false],
	"twisted": [0.45, 10.0, Color(0.85, 1.0, 0.78), true, 1, false],
	"bush": [0.8, 1.2, Color(0.85, 1.0, 0.8), true, 2, false],
	"plant": [1.0, 0.8, Color(0.9, 1.0, 0.85), false, 2, false],
	"grass": [1.6, 1.5, Color(0.85, 1.0, 0.75), false, 2, true],
	"flower": [1.2, 1.5, Color(1, 1, 1), false, 2, true],
	"rock": [0.0, 0.0, Color(1, 1, 1), true, 1, false],
	"small": [0.0, 0.0, Color(1, 1, 1), false, 2, false],
}

const HALF := 60.0
const GRID_HALF := 120
const GRASS_MAX_DENSITY := 2.0
const GRASS_BASE_COUNT := 20000

## Playable half-size in metres and terrain half-size in grid points (1 m
## apart). Wave levels keep HALF / GRID_HALF; campaign zones are larger.
var half := HALF
var grid_half := GRID_HALF
## Height range (min, max) the navmesh bake covers.
var nav_y := Vector2(-2.0, 12.0)
## Campaign zones set this (metres): terrain and MultiMeshes are split into
## square cells of this size and props and lights get visibility ranges, so
## the camera culls what it can't see. 0 (wave levels) keeps one terrain mesh
## and one MultiMesh per call.
var chunk_size := 0.0
## Optional cell size in metres while flushing a group of MultiMeshes.
## Keep shadow bounds local without changing the campaign's terrain cells,
## light ranges, visibility dependencies or navigation.
var batch_cell := 0.0
## [[MultiMesh, instance count], ...] made by the last _multimesh() call (one
## per cell when chunked).
var last_mms: Array = []
## Grass MultiMeshes set_grass_density() thins, as [[MultiMesh, count], ...].
## Levels set grass_mm / grass_total instead; chunked zones use this.
var grass_mms: Array = []
## Multiplies the grass count (zones thin it out).
var grass_scale := 1.0
var grass_clumping := 0.0
const OCC_CELL := 8.0
var _occ_cells := {}
## Zones only: COVER_CELL m cells holding a fern, big plant or bush, where the
## player is harder to spot (in_foliage(), enemy.detect_rate()).
const COVER_CELL := 1.5
var cover_cells := {}
## Zones only: per-chunk build costs for the option A (streaming) decision:
## {chunks, heights_ms, mesh_ms: [per chunk]}; tests/zonetest.gd adds per-chunk
## navmesh bakes from `nav_source` (the parsed geometry, kept for zones).
var chunk_stats := {}
var nav_source: NavigationMeshSourceGeometryData3D

var nav_region: NavigationRegion3D
var deco: Node3D
var spawn_points: Array = []
var player_spawn := Vector3(0, 0.5, 10)
## Which way the player faces there (0: -z).
var player_yaw := 0.0
var rng := RandomNumberGenerator.new()
## Fixed so a level is laid out the same way every run.
var level_seed := 7741
var occupied: Array = []
var mats := {}
var tree_spots: Array = []
var grass_mm: MultiMesh
var grass_total := 0
var biome := "jungle"
## "kit" uses the stylized asset pack when it has been fetched; "procedural" never does.
var vegetation_style := "kit"
var use_kit := false
var kit = null
var kit_batches := {}
var density_mms: Array = []
## Asset-pack category -> material used instead of the model's own (e.g. the
## desert puts its photoscanned rock on the pack's boulders).
var kit_mat_override := {}
var fuel_finish: Material
## What creeps up structures from the ground: moss here, sand in the desert.
var cover_color := Shaders.MOSS

# terrain
var flat_zones: Array = []
var heights := PackedFloat32Array()
var path_mask := PackedFloat32Array()
var wet_mask := PackedFloat32Array()
var hnoise := FastNoiseLite.new()
var hnoise2 := FastNoiseLite.new()

# shared unit meshes
var bag_mesh: ArrayMesh
var cargo_trim: Array = []
var freight_trim: Array = []
var lamp_trim: Array = []
var m_box := BoxMesh.new()
var m_sph: SphereMesh
var m_rock: SphereMesh
var m_trunk: CylinderMesh
var m_cyl: CylinderMesh


func build() -> void:
	rng.seed = level_seed
	m_sph = SphereMesh.new()
	m_sph.radius = 1.0
	m_sph.height = 2.0
	m_sph.radial_segments = 14
	m_sph.rings = 7
	m_rock = SphereMesh.new()
	m_rock.radius = 1.0
	m_rock.height = 2.0
	m_rock.radial_segments = 7
	m_rock.rings = 4
	m_trunk = CylinderMesh.new()
	m_trunk.top_radius = 0.55
	m_trunk.bottom_radius = 1.0
	m_trunk.height = 1.0
	m_trunk.radial_segments = 10
	m_cyl = CylinderMesh.new()
	m_cyl.top_radius = 1.0
	m_cyl.bottom_radius = 1.0
	m_cyl.height = 1.0
	m_cyl.radial_segments = 12
	use_kit = vegetation_style == "kit" and NatureKit.available()
	if use_kit:
		kit = NatureKit.new()
		kit.frost = biome == "arctic"
	print("Vegetation: %s" % ("stylized asset pack" if use_kit else "procedural"))
	_make_materials()
	nav_region = NavigationRegion3D.new()
	nav_region.name = "Nav"
	add_child(nav_region)
	deco = Node3D.new()
	deco.name = "Deco"
	add_child(deco)
	var t0 := Time.get_ticks_msec()
	_layout()
	var t1 := Time.get_ticks_msec()
	_kit_flush()
	NatureKit.ground_cover(self, biome)
	if biome in ["jungle", "city"]:
		Shaders.understory(self, biome == "city")
	Horizon.build(self, biome)
	if not cargo_trim.is_empty():
		_multimesh(FieldKit.new().cargo_mesh(), null, cargo_trim, [], false)
		cargo_trim.clear()
	if not freight_trim.is_empty():
		_multimesh(FieldKit.new().freight_mesh(), null, freight_trim, [], false)
		freight_trim.clear()
	if not lamp_trim.is_empty():
		_multimesh(FieldKit.new().lamp_mesh(), null, lamp_trim, [], false)
		lamp_trim.clear()
	var t2 := Time.get_ticks_msec()
	if chunk_size > 0.0:
		_apply_draw_ranges()
	var t3 := Time.get_ticks_msec()
	_bake_nav()
	if chunk_size > 0.0:
		print("Zone build: layout %d ms, asset batches %d ms, draw ranges %d ms, navmesh %d ms" % [
			t1 - t0, t2 - t1, t3 - t2, Time.get_ticks_msec() - t3])
		var ms: Array = chunk_stats.mesh_ms
		var c: int = chunk_stats.chunks
		print("Zone chunks: %d of %d m; terrain heights %.0f ms (%.1f ms/chunk), terrain mesh avg %.1f ms max %.1f ms, layout %.0f ms/chunk" % [
			c, int(chunk_size), chunk_stats.heights_ms, chunk_stats.heights_ms / c,
			ms.reduce(func(a, b): return a + b, 0.0) / c, ms.max(), float(t1 - t0) / c])


## Zones only (chunk_size > 0): small things stop drawing at a distance that
## grows with their size, small-vegetation cells (layer 2) at
## SMALL_VEG_RANGE, and lights fade out past LIGHT_RANGE. Large things
## (terrain cells, buildings, tree cells) always draw.
const SMALL_VEG_RANGE := 62.0
const LIGHT_RANGE := 70.0
const RANGE_PER_METRE := 60.0


func _apply_draw_ranges() -> void:
	var stack: Array = [self]
	while not stack.is_empty():
		var nd: Node = stack.pop_back()
		for c in nd.get_children():
			stack.append(c)
		if nd is Light3D:
			if not nd is DirectionalLight3D:
				var l := nd as Light3D
				l.distance_fade_enabled = true
				l.distance_fade_begin = LIGHT_RANGE
				l.distance_fade_length = 15.0
				l.distance_fade_shadow = 40.0
		elif nd is MultiMeshInstance3D:
			if (nd as MultiMeshInstance3D).layers & 2:
				(nd as GeometryInstance3D).visibility_range_end = SMALL_VEG_RANGE
		elif nd is GeometryInstance3D and nd is VisualInstance3D:
			var gi := nd as GeometryInstance3D
			if gi.visibility_range_end > 0.0:
				continue
			var sz := (gi as VisualInstance3D).get_aabb().size * gi.global_transform.basis.get_scale()
			var longest := maxf(sz.x, maxf(sz.y, sz.z))
			if longest < 20.0:
				gi.visibility_range_end = clampf(longest * RANGE_PER_METRE, 40.0, 400.0)
				gi.visibility_range_end_margin = 5.0


## Override: builds the level's terrain, structures and vegetation.
func _layout() -> void:
	push_error("%s does not override _layout()" % get_script().resource_path)


func _std(key: String, color: Color, rough := 0.9, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metal
	mats[key] = m
	return m


## Photoscanned surfaces (Poly Haven): name, repeats per metre, albedo tint,
## moss, roughness scale, metalness scale.
func _make_hd_materials() -> void:
	mats["concrete"] = Shaders.hd_structure_material("concrete_wall_004", 0.33, Color(1.12, 1.13, 1.12), 0.25, 1.0, 0.0, 0.22, 1.0, cover_color)
	mats["stone"] = Shaders.hd_structure_material("mossy_stone_wall", 0.4, Color(0.95, 0.97, 0.9), 0.75, 1.0, 0.0, 0.3, 1.0, cover_color)
	mats["wood"] = Shaders.hd_structure_material("weathered_planks", 0.45, Color(0.95, 0.85, 0.75), 0.3, 1.0, 0.0, 0.3, 1.0, cover_color)
	mats["metal"] = Shaders.hd_structure_material("green_metal_rust", 0.4, Color(0.85, 0.9, 0.85), 0.2, 1.0, 1.0, 0.25, 1.0, cover_color)
	mats["metal_dark"] = Shaders.hd_structure_material("metal_plate", 0.5, Color(0.45, 0.47, 0.45), 0.2, 1.0, 1.0, 0.25, 1.0, cover_color)
	mats["olive"] = Shaders.hd_structure_material("green_metal_rust", 0.5, Color(0.75, 0.85, 0.6), 0.3, 1.0, 1.0, 0.25, 1.0, cover_color)
	mats["crate"] = Shaders.hd_structure_material("weathered_planks", 0.9, Color(0.55, 0.68, 0.38), 0.15, 1.0, 0.0, 0.2, 1.0, cover_color)
	mats["rock"] = Shaders.hd_structure_material("rock_face", 0.3, Color(0.85, 0.88, 0.82), 0.8, 1.0, 0.0, 0.2, 1.0, cover_color)
	# no photoscan for sandbags; the procedural one sits fine next to them
	mats["sandbag"] = Shaders.structure_material(Color(0.36, 0.31, 0.2), Color(0.52, 0.46, 0.32), 0.4, 1.4, 1.0, 0.0, 0.1, 9.0, cover_color)


func _make_procedural_materials() -> void:
	mats["concrete"] = Shaders.structure_material(Color(0.42, 0.42, 0.38), Color(0.53, 0.53, 0.48), 0.5, 0.12, 0.88, 0.0, 0.05, 3.0, cover_color)
	mats["stone"] = Shaders.structure_material(Color(0.3, 0.32, 0.26), Color(0.45, 0.45, 0.39), 0.85, 0.25, 0.95, 0.0, 0.06, 6.0, cover_color)
	mats["wood"] = Shaders.structure_material(Color(0.24, 0.15, 0.08), Color(0.42, 0.3, 0.17), 0.3, 0.7, 0.9, 0.0, 0.12, 6.0, cover_color)
	mats["metal"] = Shaders.structure_material(Color(0.24, 0.27, 0.24), Color(0.38, 0.41, 0.37), 0.2, 0.4, 0.5, 0.6, 0.1, 2.0, cover_color)
	mats["metal_dark"] = Shaders.structure_material(Color(0.1, 0.11, 0.1), Color(0.2, 0.21, 0.19), 0.2, 0.4, 0.55, 0.6, 0.1, 2.0, cover_color)
	mats["olive"] = Shaders.structure_material(Color(0.2, 0.23, 0.13), Color(0.32, 0.35, 0.2), 0.3, 0.5, 0.7, 0.3, 0.08, 2.5, cover_color)
	mats["sandbag"] = Shaders.structure_material(Color(0.36, 0.31, 0.2), Color(0.52, 0.46, 0.32), 0.4, 1.4, 1.0, 0.0, 0.1, 9.0, cover_color)
	mats["crate"] = Shaders.structure_material(Color(0.27, 0.31, 0.17), Color(0.34, 0.38, 0.21), 0.15, 0.5, 0.85, 0.0, 0.08, 4.0, cover_color)
	mats["rock"] = Shaders.structure_material(Color(0.24, 0.25, 0.22), Color(0.45, 0.45, 0.4), 0.9, 0.45, 1.0, 0.0, 0.07, 8.0, cover_color)


## Shared material library. Levels can override to add their own (call super first).
func _make_materials() -> void:
	if Shaders.use_hd:
		_make_hd_materials()
	else:
		_make_procedural_materials()
	mats["bark"] = Shaders.bark_material(Color(0.16, 0.12, 0.08), Color(0.34, 0.26, 0.18))
	mats["bark2"] = Shaders.bark_material(Color(0.3, 0.26, 0.19), Color(0.46, 0.41, 0.32))
	_std("leaf_dark", Color(0.05, 0.13, 0.04), 0.9)
	_std("moss", Color(0.16, 0.28, 0.08), 1.0)
	_std("scorch", Color(0.04, 0.04, 0.035), 1.0)
	var vine := _std("vine", Color(0.1, 0.22, 0.05), 0.9)
	vine.cull_mode = BaseMaterial3D.CULL_DISABLED
	var glyph := StandardMaterial3D.new()
	glyph.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glyph.albedo_color = Color(0.3, 2.2, 1.6)
	mats["glyph"] = glyph
	var lamp := StandardMaterial3D.new()
	lamp.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lamp.albedo_color = Color(3.0, 2.2, 1.2)
	mats["lamp"] = lamp
	mats["water"] = Shaders.water_material()
	mats["grass"] = Shaders.grass_material()


func _occupy(center: Vector2, extent: Vector2) -> void:
	var r := Rect2(center - extent, extent * 2.0)
	occupied.append(r)
	if chunk_size > 0.0:
		# zones place thousands of props; bucket the rects so _is_free() only
		# tests the ones near the point
		for cz in range(floori(r.position.y / OCC_CELL), floori(r.end.y / OCC_CELL) + 1):
			for cx in range(floori(r.position.x / OCC_CELL), floori(r.end.x / OCC_CELL) + 1):
				var key := Vector2i(cx, cz)
				if not _occ_cells.has(key):
					_occ_cells[key] = []
				_occ_cells[key].append(r)


func _is_free(p: Vector2, margin := 0.0) -> bool:
	if chunk_size > 0.0 and margin <= OCC_CELL:
		for cz in range(floori((p.y - margin) / OCC_CELL), floori((p.y + margin) / OCC_CELL) + 1):
			for cx in range(floori((p.x - margin) / OCC_CELL), floori((p.x + margin) / OCC_CELL) + 1):
				for r in _occ_cells.get(Vector2i(cx, cz), []):
					if (r as Rect2).grow(margin).has_point(p):
						return false
		return true
	for r in occupied:
		if (r as Rect2).grow(margin).has_point(p):
			return false
	return true


## Mark undergrowth at `p` as cover (zones only; wave levels skip it).
func _mark_cover(p: Vector2) -> void:
	if chunk_size > 0.0:
		cover_cells[Vector2i(floori(p.x / COVER_CELL), floori(p.y / COVER_CELL))] = true


## Whether `pos` stands in undergrowth (always false on a wave level).
func in_foliage(pos: Vector3) -> bool:
	return cover_cells.has(Vector2i(floori(pos.x / COVER_CELL), floori(pos.z / COVER_CELL)))


## `n` scaled by the playable area relative to a wave level's, for scatter
## counts (a wave level gets `n` back).
func _count(n: int) -> int:
	return int(round(n * (half / HALF) * (half / HALF)))


func _box(size: Vector3, pos: Vector3, mat: Material, rot := Vector3.ZERO, collide := true, parent: Node = null) -> Node3D:
	if parent == null:
		parent = nav_region if collide else deco
	var root: Node3D
	if collide:
		var body := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = size
		cs.shape = sh
		body.add_child(cs)
		root = body
	else:
		root = Node3D.new()
	var mi := MeshInstance3D.new()
	mi.mesh = m_box
	if mat == mats.sandbag and size.x > size.y:
		if bag_mesh == null:
			bag_mesh = FieldKit.bags()
		mi.mesh = bag_mesh
	mi.scale = size
	mi.material_override = mat
	root.add_child(mi)
	root.position = pos
	root.rotation = rot
	parent.add_child(root)
	if mat == mats.crate and parent == nav_region:
		cargo_trim.append(root.transform.scaled_local(size))
	return root


func _cyl(radius: float, h: float, pos: Vector3, mat: Material, collide := true, rot := Vector3.ZERO) -> Node3D:
	var root: Node3D
	if collide:
		var body := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var sh := CylinderShape3D.new()
		sh.radius = radius
		sh.height = h
		cs.shape = sh
		body.add_child(cs)
		root = body
	else:
		root = Node3D.new()
	var mi := MeshInstance3D.new()
	mi.mesh = m_cyl
	mi.scale = Vector3(radius, h, radius)
	mi.material_override = mat
	root.add_child(mi)
	root.position = pos
	root.rotation = rot
	(nav_region if collide else deco).add_child(root)
	return root


func _deco_mesh(mesh: Mesh, mat: Material, pos: Vector3, scl: Vector3, rot := Vector3.ZERO, parent: Node = null, shadows := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.scale = scl
	mi.rotation = rot
	if not shadows:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	(parent if parent != null else deco).add_child(mi)
	return mi


## A ramp from `bottom` rising `rise` metres over `run` metres along `dir`.
func _ramp(bottom: Vector3, dir: Vector3, run: float, rise: float, width: float, mat: Material) -> void:
	var length := sqrt(run * run + rise * rise)
	var angle := atan2(rise, run)
	var yaw := atan2(-dir.x, -dir.z)
	var thick := 0.4
	var mid := bottom + dir * run * 0.5 + Vector3.UP * (rise * 0.5 - thick * 0.5 / cos(angle))
	var b := _box(Vector3(width, thick, length), mid, mat)
	b.basis = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, angle)


func _light(pos: Vector3, color: Color, energy: float, rng_m: float, can_shadow := false) -> void:
	var l := OmniLight3D.new()
	l.light_color = color
	l.light_energy = energy
	l.omni_range = rng_m
	l.omni_attenuation = 1.4
	l.position = pos
	l.add_to_group("lamp")
	l.set_meta("base_energy", energy)
	l.set_meta("can_shadow", can_shadow)
	deco.add_child(l)
	_deco_mesh(m_sph, mats.lamp, pos + Vector3.UP * 0.1, Vector3.ONE * 0.07, Vector3.ZERO, null, false)


# ---------------------------------------------------------------- terrain

func _seg_dist(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
	return p.distance_to(a + ab * t)


## Override: terrain at (x, z) as [height, trail mask 0..1, wet mask 0..1].
## The masks drive the ground shader's dirt and mud layers.
func _raw_height(_x: float, _z: float) -> Array:
	return [0.0, 0.0, 0.0]


## Override to give a level its own ground textures.
func _terrain_material() -> Material:
	return Shaders.terrain_material()


func height_at(x: float, z: float) -> float:
	var n := grid_half * 2 + 1
	var fx := clampf(x + grid_half, 0.0, n - 1.001)
	var fz := clampf(z + grid_half, 0.0, n - 1.001)
	var ix := int(fx)
	var iz := int(fz)
	var tx := fx - ix
	var tz := fz - iz
	var h00 := heights[iz * n + ix]
	var h10 := heights[iz * n + ix + 1]
	var h01 := heights[(iz + 1) * n + ix]
	var h11 := heights[(iz + 1) * n + ix + 1]
	return lerpf(lerpf(h00, h10, tx), lerpf(h01, h11, tx), tz)


## Floors above the terrain (zones): upper storeys, balconies, bridges. Each is
## [centre with the floor's height, half size, yaw]; _deck() adds one. They
## only tell the campaign where to stand things: the geometry is the level's.
var decks: Array = []


func _deck(top: Vector3, size: Vector2, yaw := 0.0) -> void:
	decks.append([top, size * 0.5, yaw])


## The floor at `p`: the highest deck there no more than a step above p.y, or
## the terrain. So a spot written with y = 0 stands on the ground, under any
## bridge, and one written with a storey's height stands on that storey.
func floor_at(p: Vector3) -> float:
	var y := height_at(p.x, p.z)
	for d: Array in decks:
		var top: Vector3 = d[0]
		if top.y <= y or top.y > p.y + 1.0:
			continue
		var q := Vector2(p.x - top.x, p.z - top.z).rotated(d[2])
		var ext: Vector2 = d[1]
		if absf(q.x) <= ext.x and absf(q.y) <= ext.y:
			y = top.y
	return y


func _mask_at(arr: PackedFloat32Array, x: float, z: float) -> float:
	var n := grid_half * 2 + 1
	var ix := clampi(int(round(x + grid_half)), 0, n - 1)
	var iz := clampi(int(round(z + grid_half)), 0, n - 1)
	return arr[iz * n + ix]


## A level's last word on its height field, before it is built. True if it
## changed any of it.
func _settle_terrain() -> bool:
	return false


func _terrain() -> void:
	var n := grid_half * 2 + 1
	heights.resize(n * n)
	path_mask.resize(n * n)
	wet_mask.resize(n * n)
	var t0 := Time.get_ticks_usec()
	var key := BuildCache.terrain_key(get_script(), [biome, level_seed, grid_half]) if BuildCache.enabled() else ""
	var known = BuildCache.read(key) if key != "" else null
	if known is Array and _terrain_matches(known, n):
		heights = known[3] if known.size() > 3 else known[0]
		path_mask = known[1]
		wet_mask = known[2]
	else:
		for iz in n:
			for ix in n:
				var r := _raw_height(ix - grid_half, iz - grid_half)
				var i := iz * n + ix
				heights[i] = r[0]
				path_mask[i] = r[1]
				wet_mask[i] = r[2]
		var raw := heights.duplicate()
		var entry := [raw, path_mask, wet_mask]
		if _settle_terrain():
			entry.append(heights)
		if key != "":
			BuildCache.write(key, entry)
	var mat := _terrain_material()
	# one mesh for a wave level; one per cell for a zone, so cells off-screen
	# are culled
	var step := n - 1 if chunk_size <= 0.0 else maxi(int(chunk_size), 1)
	var heights_us := Time.get_ticks_usec() - t0
	var mesh_ms: Array = []
	for iz0 in range(0, n - 1, step):
		for ix0 in range(0, n - 1, step):
			var t1 := Time.get_ticks_usec()
			var mi := MeshInstance3D.new()
			mi.mesh = _terrain_mesh(ix0, iz0, mini(ix0 + step, n - 1), mini(iz0 + step, n - 1))
			mi.material_override = mat
			deco.add_child(mi)
			mesh_ms.append((Time.get_ticks_usec() - t1) / 1000.0)
	if chunk_size > 0.0:
		chunk_stats = {"chunks": mesh_ms.size(), "heights_ms": heights_us / 1000.0, "mesh_ms": mesh_ms}
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var hm := HeightMapShape3D.new()
	hm.map_width = n
	hm.map_depth = n
	hm.map_data = heights
	cs.shape = hm
	body.add_child(cs)
	nav_region.add_child(body)


## Whether a cached terrain is still what _raw_height() gives, on ~1000 cells
## spread over the whole grid. A mismatch is a bug in the cache's key: say so.
func _terrain_matches(known: Array, n: int) -> bool:
	for i in range(0, n * n, maxi(n * n / 1000, 1)):
		@warning_ignore("integer_division")
		var r := _raw_height(i % n - grid_half, i / n - grid_half)
		for k in 3:
			var was: float = known[k][i]
			if was != PackedFloat32Array([r[k]])[0]:
				push_error("build cache: the terrain at cell %d changed but its key didn't (scripts/build_cache.gd)" % i)
				return false
	return true


## The terrain between grid points (ix0, iz0) and (ix1, iz1), inclusive.
func _terrain_mesh(ix0: int, iz0: int, ix1: int, iz1: int) -> ArrayMesh:
	var n := grid_half * 2 + 1
	var w := ix1 - ix0 + 1
	var d := iz1 - iz0 + 1
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	verts.resize(w * d)
	norms.resize(w * d)
	cols.resize(w * d)
	for iz in range(iz0, iz1 + 1):
		for ix in range(ix0, ix1 + 1):
			var i := iz * n + ix
			var v := (iz - iz0) * w + ix - ix0
			verts[v] = Vector3(ix - grid_half, heights[i], iz - grid_half)
			var hl := heights[iz * n + maxi(ix - 1, 0)]
			var hr := heights[iz * n + mini(ix + 1, n - 1)]
			var hd := heights[maxi(iz - 1, 0) * n + ix]
			var hu := heights[mini(iz + 1, n - 1) * n + ix]
			norms[v] = Vector3(hl - hr, 2.0, hd - hu).normalized()
			cols[v] = Color(path_mask[i], wet_mask[i], 0.0)
	idx.resize((w - 1) * (d - 1) * 6)
	var k := 0
	for iz in d - 1:
		for ix in w - 1:
			var a := iz * w + ix
			var b := a + 1
			var c := a + w
			var e := c + 1
			idx[k] = a
			idx[k + 1] = b
			idx[k + 2] = c
			idx[k + 3] = b
			idx[k + 4] = e
			idx[k + 5] = c
			k += 6
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _bounds() -> void:
	for s in [-1.0, 1.0]:
		var wall := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = Vector3(2, 40, half * 2 + 4)
		cs.shape = sh
		wall.add_child(cs)
		wall.position = Vector3(s * (half + 1.0), 20, 0)
		nav_region.add_child(wall)
		var wall2 := StaticBody3D.new()
		var cs2 := CollisionShape3D.new()
		var sh2 := BoxShape3D.new()
		sh2.size = Vector3(half * 2 + 4, 40, 2)
		cs2.shape = sh2
		wall2.add_child(cs2)
		wall2.position = Vector3(0, 20, s * (half + 1.0))
		nav_region.add_child(wall2)


# ---------------------------------------------------------------- shared outpost props

## Weapon rack against a wall whose inner face is at z = `wall_z`. Taken
## weapons restock every few waves. `at` moves it along the wall and up a storey.
func _armory(wall_z: float, at := Vector3.ZERO) -> void:
	_box(Vector3(8.0, 1.5, 0.08), at + Vector3(0, 1.45, wall_z + 0.05), mats.metal_dark, Vector3.ZERO, false)
	_box(Vector3(8.0, 0.06, 0.25), at + Vector3(0, 0.72, wall_z + 0.14), mats.metal, Vector3.ZERO, false)
	_light(at + Vector3(0, 2.6, wall_z + 0.8), Color(1.0, 0.9, 0.75), 0.9, 5.0)
	FieldKit.new()._stencil(nav_region, at + Vector3(0, 2.08, wall_z + 0.096), "ARMORY", 0.14)
	for i in Weapons.RACK.size():
		var p := WeaponPickup.new()
		p.state = Weapons.new_state(Weapons.RACK[i])
		p.rack = true
		nav_region.add_child(p)
		var hook := Weapons.rack_at(i)
		p.position = at + Vector3(hook.x, hook.y, wall_z + 0.22)


## A limited ammo cache: "human" (magazines, Arc Caster, frags) or "alien"
## (Thorn weapon batteries).
func _ammo_cache(family: String, pos: Vector3, yaw := 0.0) -> Node3D:
	var cache := AmmoCache.new()
	cache.family = family
	nav_region.add_child(cache)
	cache.position = pos
	if yaw != 0.0:
		cache.rotation.y = yaw
	return cache


## A crate at each point, a second beside it 60 % of the time and, with
## `tall`, a smaller third on top 40 % of the time; each turned at random.
## `occupy` keeps trees and rocks off them. Draws from `rng`, so swapping an
## inline loop for this keeps the layout only if the call stays in place.
func _crate_stacks(points: Array, tall := false, occupy := true) -> void:
	for p in points:
		_box(Vector3(1.3, 1.3, 1.3), p + Vector3.UP * 0.65, mats.crate, Vector3(0, rng.randf() * 1.5, 0))
		if rng.randf() < 0.6:
			_box(Vector3(1.3, 1.3, 1.3), p + Vector3(0.7, 0.65, 0.9), mats.crate, Vector3(0, rng.randf() * 1.5, 0))
		if tall and rng.randf() < 0.4:
			_box(Vector3(1.2, 1.2, 1.2), p + Vector3(0.2, 1.9, 0.2), mats.crate, Vector3(0, rng.randf() * 1.5, 0))
		if occupy:
			_occupy(Vector2(p.x, p.z), Vector2(2.5, 2.5))


## A 4 m lamp post at each point, its lamp casting shadows.
func _lamp_posts(points: Array, color: Color) -> void:
	for lp in points:
		lamp_trim.append(Transform3D(Basis.IDENTITY, lp))
		_cyl(0.08, 4.0, lp + Vector3.UP * 2.0, mats.metal_dark, true)
		_light(lp + Vector3(0, 4.05, 0), color, 1.4, 12.0, true)


## 20-foot shipping container: one collider, corrugated sides and door bars.
func _container(pos: Vector3, yaw: float, mat: Material) -> void:
	var size := Vector3(6.1, 2.6, 2.45)
	var body := _box(size, pos + Vector3.UP * size.y * 0.5, mat, Vector3(0, yaw, 0))
	for i in 12:
		var x := -2.75 + i * 0.5
		for s in [-1.0, 1.0]:
			_box(Vector3(0.18, 2.3, 0.06), Vector3(x, 0, s * (size.z * 0.5 + 0.02)), mat, Vector3.ZERO, false, body)
	freight_trim.append(body.transform)
	_occupy(Vector2(pos.x, pos.z), Vector2(3.4, 3.4))


## A thin cylinder from `a` to `b` (decoration only). Ship and city override
## it to batch their rods into MultiMeshes.
func _rod(a: Vector3, b: Vector3, r: float, mat: Material) -> void:
	var y := b - a
	var length := y.length()
	y /= length
	var ref := Vector3.FORWARD if absf(y.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT
	var x := y.cross(ref).normalized()
	var z := x.cross(y)
	var mi := _deco_mesh(m_cyl, mat, (a + b) * 0.5, Vector3.ONE, Vector3.ZERO, null, false)
	mi.basis = Basis(x * r, y * length, z * r)


## Lattice radio mast `hgt` metres tall with a red beacon (mats.beacon) at the
## top. `guys` adds three guy wires down to the terrain; `band` paints every
## other rung.
func _radio_mast(base: Vector3, hgt := 14.0, guys := false, band: Material = null) -> void:
	var r := 0.45
	var legs: Array = []
	for i in 3:
		var a := TAU * i / 3.0
		legs.append(Vector3(sin(a) * r, 0, cos(a) * r))
	for l in legs:
		_rod(base + l, base + l * 0.3 + Vector3.UP * hgt, 0.05, mats.metal_dark)
	var rungs := int(hgt / 2.0)
	for k in range(1, rungs):
		var y := k * hgt / rungs
		var f := 1.0 - 0.7 * y / hgt
		for i in 3:
			_rod(base + legs[i] * f + Vector3.UP * y, base + legs[(i + 1) % 3] * f + Vector3.UP * y, 0.025,
				band if band != null and k % 2 == 0 else mats.metal_dark)
	_box(Vector3(1.2, 0.5, 1.2), base + Vector3.UP * 0.25, mats.metal_dark)
	if guys:
		for i in 3:
			var a := TAU * i / 3.0 + 0.5
			var anchor := base + Vector3(sin(a), 0, cos(a)) * hgt * 0.55
			anchor.y = height_at(anchor.x, anchor.z)
			_rod(base + Vector3.UP * hgt * 0.8, anchor, 0.012, mats.metal_dark)
	var tip := base + Vector3.UP * (hgt + 0.15)
	_deco_mesh(m_sph, mats.beacon, tip, Vector3.ONE * 0.16, Vector3.ZERO, null, false)
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.2, 0.1)
	l.light_energy = 1.5
	l.omni_range = 7.0
	l.position = tip
	l.add_to_group("lamp")
	l.set_meta("base_energy", 1.5)
	deco.add_child(l)


## Satellite dish on a post, tipped towards the sky, scaled by `sc`
## (needs mats.dish).
func _dish(base: Vector3, sc := 1.0, segments := 24) -> void:
	_box(Vector3(0.5, 1.4, 0.5) * sc, base + Vector3.UP * 0.7 * sc, mats.metal_dark)
	var dish := CylinderMesh.new()
	dish.top_radius = 1.7
	dish.bottom_radius = 0.25
	dish.height = 0.55
	dish.radial_segments = segments
	dish.cap_top = false
	var rot := Vector3(-0.85, 0.6, 0)
	var mi := _deco_mesh(dish, mats.dish, base + Vector3.UP * 1.9 * sc, Vector3.ONE * sc, rot)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
	_rod(base + Vector3.UP * 1.9 * sc, base + Vector3.UP * 1.9 * sc + Basis.from_euler(rot) * Vector3.UP * 1.4 * sc, 0.03 * sc, mats.metal_dark)


func _tower(base: Vector3, ramp_dir: Vector3, trim: FieldKit = null) -> void:
	var ph := 5.0
	var s := 2.6
	_occupy(Vector2(base.x, base.z), Vector2(4, 4))
	for cx in [-1.0, 1.0]:
		for cz in [-1.0, 1.0]:
			_cyl(0.22, 8.4, base + Vector3(cx * (s - 0.3), 4.2, cz * (s - 0.3)), mats.wood)
	_box(Vector3(s * 2, 0.35, s * 2), base + Vector3(0, ph, 0), mats.wood)
	var top := ph + 0.175
	var ramp_side := Vector3(signf(ramp_dir.x) if absf(ramp_dir.x) > 0.5 else 0.0, 0, signf(ramp_dir.z) if absf(ramp_dir.z) > 0.5 else 0.0)
	if trim == null:
		trim = FieldKit.new()
	trim.tower(deco, base, -ramp_side, biome)
	for d in [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]:
		if d == -ramp_side:
			continue
		var size := Vector3(0.2, 1.0, s * 2) if d.x != 0.0 else Vector3(s * 2, 1.0, 0.2)
		_box(size, base + d * (s - 0.1) + Vector3.UP * (top + 0.5), mats.wood)
	_box(Vector3(s * 2 + 0.8, 0.25, s * 2 + 0.8), base + Vector3(0, 8.5, 0), mats.metal_dark)
	var run := 11.0
	var start: Vector3 = base - ramp_side * (s + run)
	_ramp(start, ramp_side, run, top, 2.4, mats.wood)
	var mid: Vector3 = base - ramp_side * (s + run * 0.5)
	_occupy(Vector2(mid.x, mid.z), Vector2(2.5 + absf(ramp_side.x) * run * 0.5, 2.5 + absf(ramp_side.z) * run * 0.5))
	# floodlight (only lit at dusk/night)
	var sl := SpotLight3D.new()
	sl.light_color = Color(1.0, 0.92, 0.75)
	sl.light_energy = 3.0
	sl.set_meta("base_energy", 3.0)
	sl.spot_range = 45.0
	sl.spot_angle = 32.0
	sl.spot_attenuation = 0.8
	sl.light_volumetric_fog_energy = 2.0
	sl.position = base + Vector3(0, 8.2, 0)
	sl.add_to_group("flood")
	deco.add_child(sl)
	sl.look_at(Vector3(0, base.y, 0), Vector3.UP)
	_deco_mesh(m_sph, mats.lamp, sl.position, Vector3.ONE * 0.18, Vector3.ZERO, null, false)
	_light(base + Vector3(0, top + 1.8, 0), Color(1.0, 0.75, 0.45), 0.8, 6.0)
	_sandbag_arc(base, 5.0, 0.0, TAU * 0.35, 6)


func _sandbag_arc(center: Vector3, radius: float, a0: float, a1: float, count: int) -> void:
	for i in count:
		var a := lerpf(a0, a1, (float(i) + 0.5) / count)
		var p := center + Vector3(sin(a), 0, cos(a)) * radius
		_box(Vector3(1.5, 1.05, 0.7), p + Vector3.UP * 0.52, mats.sandbag, Vector3(0, a, 0))
	var mid := (a0 + a1) * 0.5
	var mp := center + Vector3(sin(mid), 0, cos(mid)) * radius
	_occupy(Vector2(mp.x, mp.z), Vector2(radius * 0.7, radius * 0.7))


func _barrels_at(points: Array) -> void:
	for p in points:
		var b := BarrelScript.new()
		b.shell = fuel_finish
		nav_region.add_child(b)
		b.position = Vector3(p.x, height_at(p.x, p.z), p.z)


## Smoke column, embers and firelight rising from wreckage at `fire_pos`.
func _wreck_fire(fire_pos: Vector3) -> void:
	var p := CPUParticles3D.new()
	p.amount = 40
	p.lifetime = 5.0
	p.preprocess = 5.0
	Shaders.smoke_cards(p, 2.6)
	p.direction = Vector3.UP
	p.spread = 12.0
	p.initial_velocity_min = 1.5
	p.initial_velocity_max = 2.5
	p.gravity = Vector3(0.4, 0.3, 0)
	p.scale_amount_min = 0.8
	p.scale_amount_max = 2.5
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.position = fire_pos
	deco.add_child(p)
	# flickering embers
	var em := CPUParticles3D.new()
	em.amount = 24
	em.lifetime = 1.4
	var emm := SphereMesh.new()
	emm.radius = 0.04
	emm.height = 0.08
	var emat := StandardMaterial3D.new()
	emat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	emat.albedo_color = Color(4.0, 1.6, 0.4)
	emm.material = emat
	em.mesh = emm
	em.direction = Vector3.UP
	em.spread = 25.0
	em.initial_velocity_min = 1.0
	em.initial_velocity_max = 3.0
	em.gravity = Vector3(0, 0.5, 0)
	em.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	em.emission_sphere_radius = 0.6
	em.position = fire_pos
	deco.add_child(em)
	_light(fire_pos + Vector3.UP * 0.3, Color(1.0, 0.5, 0.15), 2.5, 10.0)


# ---------------------------------------------------------------- buildings
#
# The outpost building every level defends (bunker, relay station, command
# post, precinct) is the same kit: a _shell() with doorways, a _parapet() round
# the roof, a _roof_ramp() up the back wall, and inside the _armory(), an
# _ammo_cache() and furniture such as _comms_desk(). Build a level's with these
# so the doorway rule below holds by default:
#
#   var b := {"z": -3.0, "hx": 8.0, "hz": 5.5, "mat": mats.concrete}
#   var top := _shell(b)
#   _parapet(b, top, 3.4, 6.6)                  # gap over the ramp
#   _roof_ramp(b, 5.0, top, mats.metal)         # x 3.5..6.5
#   _armory(b.z - b.hz + 0.25)                  # back wall's inner face
#   _ammo_cache("human", Vector3(6.4, 0.12, b.z + 3.2), PI / 2)

## Doorway rule. A door on the only way to a spawn, the player spawn or a cache
## must be at least DOOR_W wide with its header DOOR_CLEAR above the floor.
## The bulwark (2.7 m tall, 1.7 m wide) paths on its own navmesh, baked for a
## 1.0 m-radius, 2.75 m-tall agent (_bake_nav()); at 3.0 m wide or 2.9 m clear,
## voxel rounding leaves no path through and navtest fails on its map.
## Narrower doors (the 2.4 m side doors of the arctic station and the ship's
## command post) are fine as extra ways in for the smaller enemies.
const DOOR_W := 4.0
const DOOR_CLEAR := 3.1


## Builds a flat-roofed building facing +z and returns the height of its roof
## top. It has a solid back wall at z - hz, a front wall at z + hz with a doorway
## centred on x, side walls at x -/+ hx with a doorway centred on z, a header
## over every doorway, and a 0.4 m roof slab. The floor is left to the level.
## Keys of `b` (defaults in brackets):
##   z, hx, hz    centre z and half-sizes, measured to the wall centre lines
##   mat          wall material
##   x [0]        centre x
##   y0 [0]       height of the floor the walls stand on
##   h [3.4]      wall height
##   t [0.5]      wall thickness
##   door [DOOR_W]        front doorway width
##   side_door [DOOR_W]   both side doorways; "west_door" / "east_door" set
##                        one (-x / +x), and 0 makes that wall solid
##   header [h - DOOR_CLEAR]  depth of the door headers (their undersides are
##                            h - header up)
##   roof_mat [mat], roof_overhang [0.2] past the walls' outer faces
## The defaults meet the doorway rule above. Pass narrower doors or deeper
## headers only for doors the bulwark doesn't need, and say so in a comment.
func _shell(b: Dictionary) -> float:
	var mat: Material = b.mat
	var x: float = b.get("x", 0.0)
	var z: float = b.z
	var hx: float = b.hx
	var hz: float = b.hz
	var y0: float = b.get("y0", 0.0)
	var h: float = b.get("h", 3.4)
	var t: float = b.get("t", 0.5)
	var door: float = b.get("door", DOOR_W)
	var side_door: float = b.get("side_door", DOOR_W)
	var header: float = b.get("header", h - DOOR_CLEAR)
	var z0 := z - hz
	var z1 := z + hz
	_box(Vector3(hx * 2 + t, h, t), Vector3(x, y0 + h / 2, z0), mat)
	for s in [-1.0, 1.0]:
		# front wall either side of the doorway
		_box(Vector3(hx - door / 2, h, t), Vector3(x + s * (door / 2 + (hx - door / 2) / 2), y0 + h / 2, z1), mat)
		# side wall either side of its doorway, or solid
		var sd: float = b.get("west_door" if s < 0.0 else "east_door", side_door)
		if sd <= 0.0:
			_box(Vector3(t, h, hz * 2), Vector3(x + s * hx, y0 + h / 2, z), mat)
			continue
		var seg := (hz * 2 - sd) / 2
		_box(Vector3(t, h, seg), Vector3(x + s * hx, y0 + h / 2, z - sd / 2 - seg / 2), mat)
		_box(Vector3(t, h, seg), Vector3(x + s * hx, y0 + h / 2, z + sd / 2 + seg / 2), mat)
		_box(Vector3(t, header, sd), Vector3(x + s * hx, y0 + h - header / 2, z), mat)
	_box(Vector3(door, header, t), Vector3(x, y0 + h - header / 2, z1), mat)
	var over: float = b.get("roof_overhang", 0.2)
	_box(Vector3(hx * 2 + t + over * 2, 0.4, hz * 2 + t + over * 2), Vector3(x, y0 + h + 0.2, z), b.get("roof_mat", mat))
	return y0 + h + 0.4


## A 0.9 m parapet round the roof of a _shell() building whose roof top is at
## `top`, open on the back edge between x + gap0 and x + gap1, where a
## _roof_ramp() arrives (its width plus 0.1 m each side). Optional keys of `b`:
## parapet_t [0.35] thickness, parapet_off [0.2] how far its centre line sits
## outside the wall's, parapet_margin [0.45] how far it runs past the walls'
## centre lines at the corners.
func _parapet(b: Dictionary, top: float, gap0: float, gap1: float) -> void:
	var mat: Material = b.mat
	var x: float = b.get("x", 0.0)
	var z: float = b.z
	var hx: float = b.hx
	var hz: float = b.hz
	var pt: float = b.get("parapet_t", 0.35)
	var off: float = b.get("parapet_off", 0.2)
	var margin: float = b.get("parapet_margin", 0.45)
	var z0 := z - hz
	var z1 := z + hz
	var ex := hx + margin
	var y := top + 0.45
	_box(Vector3(ex * 2, 0.9, pt), Vector3(x, y, z1 + off), mat)
	for s in [-1.0, 1.0]:
		_box(Vector3(pt, 0.9, hz * 2 + margin * 2), Vector3(x + s * (hx + off), y, z), mat)
	_box(Vector3(gap0 + ex, 0.9, pt), Vector3(x + (gap0 - ex) / 2, y, z0 - off), mat)
	_box(Vector3(ex - gap1, 0.9, pt), Vector3(x + (gap1 + ex) / 2, y, z0 - off), mat)


## A ramp `width` wide and `run` long climbing the back wall of a _shell()
## building to its roof at `top`, centred on x = `ramp_x`, ending 0.3 m short
## of the wall. Keeps trees and props off its footprint.
func _roof_ramp(b: Dictionary, ramp_x: float, top: float, mat: Material, width := 3.0, run := 10.0) -> void:
	var y0: float = b.get("y0", 0.0)
	var z0: float = b.z - b.hz
	_ramp(Vector3(ramp_x, y0, z0 - 0.3 - run), Vector3(0, 0, 1), run, top - y0, width, mat)
	_occupy(Vector2(ramp_x, z0 - (run * 0.5 + 0.5)), Vector2(width / 2 + 1.0, run * 0.5 + 1.0))


## A canvas awning on two posts over the front door of a _shell() building,
## with a lamp under it. The cloth has no collider (one this low in front of a
## door would cut the bulwark's navmesh), so it stays at least DOOR_CLEAR above
## the floor, like the door header: it runs from just under the roof slab down
## to its front edge at about DOOR_CLEAR + 0.05. The lamp's bulb hangs just
## under it, above the bulwark's 2.7 m.
func _awning(b: Dictionary, cloth: Material, lamp: Color, energy: float) -> void:
	var x: float = b.get("x", 0.0)
	var y0: float = b.get("y0", 0.0)
	var h: float = b.get("h", 3.4)
	var z1: float = b.z + b.hz
	var depth := 2.6
	var thick := 0.04
	# the cloth's centre line where it meets the wall, and at its front edge
	var hi := y0 + maxf(h - 0.04, DOOR_CLEAR + 0.08)
	var lo := y0 + DOOR_CLEAR + 0.07
	var tilt := asin((hi - lo) / depth)
	var zc := z1 + 1.25
	_deco_mesh(m_box, cloth, Vector3(x, (hi + lo) * 0.5, zc), Vector3(5.4, thick, depth), Vector3(tilt, 0, 0), null, true)
	# posts up to the underside of the cloth
	var post_z := z1 + 2.4
	var top := lerpf(hi, lo, (post_z - (zc - depth * 0.5 * cos(tilt))) / (depth * cos(tilt))) - thick * 0.5 - y0
	for s in [-1.0, 1.0]:
		_cyl(0.07, top, Vector3(x + s * 2.4, y0 + top * 0.5, post_z), mats.metal_dark, true)
	# the bulb (0.12 m sphere, 0.1 m above the light) just under the cloth
	_light(Vector3(x, y0 + DOOR_CLEAR - 0.06, z1 + 0.7), lamp, energy, 9.0)


## A steel desk on the ground centred on (x, z), with three screens tilted up
## along its +z edge.
func _comms_desk(x: float, z: float, screen: Material, y0 := 0.0) -> void:
	_box(Vector3(3.2, 0.85, 0.9), Vector3(x, y0 + 0.43, z), mats.metal_dark)
	for i in 3:
		_deco_mesh(m_box, screen, Vector3(x - 1.0 + i * 1.0, y0 + 1.15, z + 0.3), Vector3(0.8, 0.5, 0.05), Vector3(-0.2, 0, 0), null, false)


# ---------------------------------------------------------------- batching

func _multimesh(mesh: Mesh, mat: Material, transforms: Array, colors: Array = [], shadows := true, layer := 1, proxy: Mesh = null) -> MultiMesh:
	last_mms = []
	var cell_size := batch_cell if batch_cell > 0.0 else chunk_size
	if cell_size <= 0.0:
		return _multimesh_one(mesh, mat, transforms, colors, shadows, layer, proxy)
	# one MultiMesh per cell, so the camera culls the cells it can't see
	var cells := {}
	for i in transforms.size():
		var o: Vector3 = (transforms[i] as Transform3D).origin
		var key := Vector2i(floori(o.x / cell_size), floori(o.z / cell_size))
		if not cells.has(key):
			cells[key] = [[], []]
		cells[key][0].append(transforms[i])
		if not colors.is_empty():
			cells[key][1].append(colors[i])
	var first: MultiMesh = null
	for key in cells:
		var mm := _multimesh_one(mesh, mat, cells[key][0], cells[key][1], shadows, layer, proxy)
		if first == null:
			first = mm
	return first


func _multimesh_one(mesh: Mesh, mat: Material, transforms: Array, colors: Array, shadows: bool, layer: int, proxy: Mesh) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = not colors.is_empty()
	mm.mesh = mesh
	mm.instance_count = transforms.size()
	for i in transforms.size():
		mm.set_instance_transform(i, transforms[i])
		if not colors.is_empty():
			mm.set_instance_color(i, colors[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.layers = layer
	if not shadows:
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	deco.add_child(mmi)
	if proxy != null:
		# The parent is only visible in the distance. Godot draws its
		# dependency (the original trees) when closer, with hysteresis.
		var stand := MultiMesh.new()
		stand.transform_format = MultiMesh.TRANSFORM_3D
		stand.mesh = proxy
		stand.instance_count = transforms.size()
		for i in transforms.size():
			stand.set_instance_transform(i, transforms[i])
		var far := MultiMeshInstance3D.new()
		far.multimesh = stand
		far.visibility_range_begin = 106.0
		far.visibility_range_begin_margin = 6.0
		far.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		deco.add_child(far)
		mmi.visibility_parent = mmi.get_path_to(far)
	last_mms.append([mm, transforms.size()])
	return mm


func set_grass_density(d: float) -> void:
	for e in grass_mms:
		var gm: MultiMesh = e[0]
		var count: int = e[1]
		gm.visible_instance_count = clampi(int(count * d * (0.6 if use_kit else 1.0) / GRASS_MAX_DENSITY), 0, count)
	if grass_mm != null and grass_mms.is_empty():
		var blades := d * (0.6 if use_kit else 1.0)
		grass_mm.visible_instance_count = clampi(int(grass_total * blades / GRASS_MAX_DENSITY), 0, grass_total)
	for e in density_mms:
		var mm: MultiMesh = e[0]
		var total: int = e[1]
		mm.visible_instance_count = clampi(int(total * minf(d, 1.6) / 1.6), 0, total)


# ---------------------------------------------------------------- navigation

## Two navmeshes, each on its own navigation map, baked from one parse of the
## level's static colliders. The small one (0.5 m x 2.0 m agent) is on the
## world's default map and serves stalkers, troopers and lancers, so they keep
## hugging walls and following the player into tight spots. The large one is
## sized for the bulwark (r 0.85 m, 2.7 m tall) and lives on a second map, so
## its paths never squeeze through a door or under a header it can't fit; on
## the small mesh it wedged in doorways on four levels. Each enemy picks the
## smallest map whose agent fits it (enemy.nav_map_for()). On the bulwark's
## map a door needs to be about 4 m wide with its header 3.1 m up (voxel
## rounding eats the rest), and every spawn, the player spawn and both ammo
## caches have to be reachable on both maps; tests/navtest.gd and
## tests/leveltest.gd check that.
const NAV_AGENTS := [
	{"radius": 0.5, "height": 2.0},
	# 0.85 m rounded up to whole 0.25 m cells (the bake ceils it anyway)
	{"radius": 1.0, "height": 2.75},
]
## World3D meta key: the `nav_maps` array, so enemies in this world can find
## their map without a reference to the arena.
const NAV_MAPS_META := &"nav_maps"
## [{"map": RID, "mesh": NavigationMesh, "region": NavigationRegion3D}],
## smallest agent first; [0] is the world's default map.
var nav_maps: Array = []


func _nav_mesh(agent: Dictionary) -> NavigationMesh:
	var nm := NavigationMesh.new()
	nm.agent_radius = agent.radius
	nm.agent_height = agent.height
	nm.agent_max_climb = 0.25
	nm.agent_max_slope = 42.0
	nm.cell_size = 0.25
	nm.cell_height = 0.25
	if chunk_size > 0.0:
		# A zone's bumpy 400 m terrain baked with the default 1.0 left a few
		# overlapping detail triangles ("edge errors" on sync) and ~16k
		# polygons; 2.0 bakes clean with ~11k. tests/zonetest.gd checks it.
		nm.detail_sample_max_error = 2.0
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nm.geometry_collision_mask = 1
	nm.filter_baking_aabb = AABB(Vector3(-half, nav_y.x, -half), Vector3(half * 2, nav_y.y - nav_y.x, half * 2))
	return nm


func _bake_nav() -> void:
	var world_map := get_world_3d().navigation_map
	var src := NavigationMeshSourceGeometryData3D.new()
	for i in NAV_AGENTS.size():
		var nm := _nav_mesh(NAV_AGENTS[i])
		if i == 0:
			# same parse settings for every mesh (the collision mask and type
			# live on the mesh), so the geometry is parsed once
			NavigationServer3D.parse_source_geometry_data(nm, src, nav_region)
			if chunk_size > 0.0:
				nav_source = src
				_extend_nav_source(src)
		BuildCache.bake(nm, src)
		_trim_nav(nm)
		var region := nav_region
		var map := world_map
		if i > 0:
			map = NavigationServer3D.map_create()
			NavigationServer3D.map_set_up(map, Vector3.UP)
			NavigationServer3D.map_set_cell_size(map, nm.cell_size)
			NavigationServer3D.map_set_cell_height(map, nm.cell_height)
			# Take these from the project settings, not from world_map: the
			# world map's own setters are queued until the next server sync, so
			# at build time its getters still return Godot's defaults. With
			# the default merge scale (0.1), every setter on this new map
			# matched NavMap3D's defaults, returned early, and left its merge
			# cell at the unscaled 0.25 m. That's 100x coarser than the
			# default map's 2.5 mm (0.25 m cell x the 0.01 scale), so sliver
			# triangles collapsed and Godot logged "Navigation region
			# synchronization had N edge error(s)" on arctic and desert.
			# tools/ci/godot_run.sh fails on that warning now.
			NavigationServer3D.map_set_edge_connection_margin(map, ProjectSettings.get_setting("navigation/3d/default_edge_connection_margin"))
			NavigationServer3D.map_set_link_connection_radius(map, ProjectSettings.get_setting("navigation/3d/default_link_connection_radius"))
			NavigationServer3D.map_set_merge_rasterizer_cell_scale(map, ProjectSettings.get_setting("navigation/3d/merge_rasterizer_cell_scale"))
			NavigationServer3D.map_set_active(map, true)
			region = NavigationRegion3D.new()
			region.name = "Nav%d" % i
			# before it enters the tree, so it never joins the default map
			region.set_navigation_map(map)
			add_child(region)
		region.navigation_mesh = nm
		nav_maps.append({"map": map, "mesh": nm, "region": region})
	get_world_3d().set_meta(NAV_MAPS_META, nav_maps)


## Zones only: add geometry the navmesh bakes from that isn't under nav_region
## (Meridian's weak floors, which have to come out of a rebake when they
## collapse). Called once, after the parse, before the bakes.
func _extend_nav_source(_src: NavigationMeshSourceGeometryData3D) -> void:
	pass


## Zones only: take what nobody can walk to out of a baked navmesh
## (Nav.trim()).
func _trim_nav(_nm: NavigationMesh) -> void:
	pass


func _exit_tree() -> void:
	var w := get_world_3d()
	if w and is_same(w.get_meta(NAV_MAPS_META, null), nav_maps):
		w.remove_meta(NAV_MAPS_META)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for i in range(1, nav_maps.size()):
			var region: NavigationRegion3D = nav_maps[i].region
			if is_instance_valid(region):
				NavigationServer3D.region_set_map(region.get_rid(), RID())
			NavigationServer3D.free_rid(nav_maps[i].map)


# ---------------------------------------------------------------- stylized asset pack

func _kit_add(model: String, xf: Transform3D, cat: String) -> void:
	var key := model + "|" + cat
	if not kit_batches.has(key):
		kit_batches[key] = {"model": model, "cat": cat, "xf": []}
	kit_batches[key].xf.append(xf)


func _kit_flush() -> void:
	if not use_kit:
		return
	for key in kit_batches:
		var b: Dictionary = kit_batches[key]
		var cfg: Array = _kit_cfg(b.cat)
		var pr: Dictionary = kit.proto(b.model, cfg[0], cfg[1], cfg[2])
		for part in pr.parts:
			var xfs: Array = []
			for x in b.xf:
				xfs.append((x as Transform3D) * (part.xform as Transform3D))
			var proxy: Mesh
			if chunk_size > 0 and biome == "jungle" and b.cat in ["tree", "twisted"]:
				proxy = kit.distant_tree(part.mesh)
			_multimesh(part.mesh, kit_mat_override.get(b.cat), xfs, [], cfg[3], cfg[4], proxy)
			if cfg[5]:
				density_mms.append_array(last_mms)
	kit_batches.clear()


## Override to retune a category (e.g. a drier leaf tint). See KIT_CFG.
func _kit_cfg(cat: String) -> Array:
	return KIT_CFG[cat]


func _ground_xf(p: Vector2, sc: float, sink := 0.1) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * sc), Vector3(p.x, height_at(p.x, p.y) - sink, p.y))
