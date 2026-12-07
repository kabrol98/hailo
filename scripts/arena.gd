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
const NatureKit = preload("res://scripts/nature_kit.gd")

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

var nav_region: NavigationRegion3D
var deco: Node3D
var spawn_points: Array = []
var player_spawn := Vector3(0, 0.5, 10)
var rng := RandomNumberGenerator.new()
## Fixed so a level is laid out the same way every run.
var level_seed := 7741
var occupied: Array = []
var mats := {}
var tree_spots: Array = []
var grass_mm: MultiMesh
var grass_total := 0
## "kit" uses the stylized asset pack when it has been fetched; "procedural" never does.
var vegetation_style := "kit"
var use_kit := false
var kit = null
var kit_batches := {}
var density_mms: Array = []
## Asset-pack category -> material used instead of the model's own (e.g. the
## desert puts its photoscanned rock on the pack's boulders).
var kit_mat_override := {}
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
	print("Vegetation: %s" % ("stylized asset pack" if use_kit else "procedural"))
	_make_materials()
	nav_region = NavigationRegion3D.new()
	nav_region.name = "Nav"
	add_child(nav_region)
	deco = Node3D.new()
	deco.name = "Deco"
	add_child(deco)
	_layout()
	_kit_flush()
	_bake_nav()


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
	mats["concrete"] = Shaders.hd_structure_material("concrete_wall_004", 0.33, Color(1.25, 1.24, 1.18), 0.4, 1.0, 0.0, 0.22, 1.0, cover_color)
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


func _occupy(center: Vector2, half: Vector2) -> void:
	occupied.append(Rect2(center - half, half * 2.0))


func _is_free(p: Vector2, margin := 0.0) -> bool:
	for r in occupied:
		if (r as Rect2).grow(margin).has_point(p):
			return false
	return true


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
	mi.scale = size
	mi.material_override = mat
	root.add_child(mi)
	root.position = pos
	root.rotation = rot
	parent.add_child(root)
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
	_deco_mesh(m_sph, mats.lamp, pos + Vector3.UP * 0.1, Vector3.ONE * 0.12, Vector3.ZERO, null, false)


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
	var n := GRID_HALF * 2 + 1
	var fx := clampf(x + GRID_HALF, 0.0, n - 1.001)
	var fz := clampf(z + GRID_HALF, 0.0, n - 1.001)
	var ix := int(fx)
	var iz := int(fz)
	var tx := fx - ix
	var tz := fz - iz
	var h00 := heights[iz * n + ix]
	var h10 := heights[iz * n + ix + 1]
	var h01 := heights[(iz + 1) * n + ix]
	var h11 := heights[(iz + 1) * n + ix + 1]
	return lerpf(lerpf(h00, h10, tx), lerpf(h01, h11, tx), tz)


func _mask_at(arr: PackedFloat32Array, x: float, z: float) -> float:
	var n := GRID_HALF * 2 + 1
	var ix := clampi(int(round(x + GRID_HALF)), 0, n - 1)
	var iz := clampi(int(round(z + GRID_HALF)), 0, n - 1)
	return arr[iz * n + ix]


func _terrain() -> void:
	var n := GRID_HALF * 2 + 1
	heights.resize(n * n)
	path_mask.resize(n * n)
	wet_mask.resize(n * n)
	for iz in n:
		for ix in n:
			var r := _raw_height(ix - GRID_HALF, iz - GRID_HALF)
			var i := iz * n + ix
			heights[i] = r[0]
			path_mask[i] = r[1]
			wet_mask[i] = r[2]
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	verts.resize(n * n)
	norms.resize(n * n)
	cols.resize(n * n)
	for iz in n:
		for ix in n:
			var i := iz * n + ix
			verts[i] = Vector3(ix - GRID_HALF, heights[i], iz - GRID_HALF)
			var hl := heights[iz * n + maxi(ix - 1, 0)]
			var hr := heights[iz * n + mini(ix + 1, n - 1)]
			var hd := heights[maxi(iz - 1, 0) * n + ix]
			var hu := heights[mini(iz + 1, n - 1) * n + ix]
			norms[i] = Vector3(hl - hr, 2.0, hd - hu).normalized()
			cols[i] = Color(path_mask[i], wet_mask[i], 0.0)
	idx.resize((n - 1) * (n - 1) * 6)
	var k := 0
	for iz in n - 1:
		for ix in n - 1:
			var a := iz * n + ix
			var b := a + 1
			var c := a + n
			var d := c + 1
			idx[k] = a
			idx[k + 1] = b
			idx[k + 2] = c
			idx[k + 3] = b
			idx[k + 4] = d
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
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _terrain_material()
	deco.add_child(mi)
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var hm := HeightMapShape3D.new()
	hm.map_width = n
	hm.map_depth = n
	hm.map_data = heights
	cs.shape = hm
	body.add_child(cs)
	nav_region.add_child(body)


func _bounds() -> void:
	for s in [-1.0, 1.0]:
		var wall := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = Vector3(2, 40, HALF * 2 + 4)
		cs.shape = sh
		wall.add_child(cs)
		wall.position = Vector3(s * (HALF + 1.0), 20, 0)
		nav_region.add_child(wall)
		var wall2 := StaticBody3D.new()
		var cs2 := CollisionShape3D.new()
		var sh2 := BoxShape3D.new()
		sh2.size = Vector3(HALF * 2 + 4, 40, 2)
		cs2.shape = sh2
		wall2.add_child(cs2)
		wall2.position = Vector3(0, 20, s * (HALF + 1.0))
		nav_region.add_child(wall2)


# ---------------------------------------------------------------- shared outpost props

## Weapon rack against a wall whose inner face is at z = `wall_z`. Taken
## weapons restock every few waves.
func _armory(wall_z: float) -> void:
	_box(Vector3(8.0, 1.5, 0.08), Vector3(0, 1.45, wall_z + 0.05), mats.metal_dark, Vector3.ZERO, false)
	_box(Vector3(8.0, 0.06, 0.25), Vector3(0, 0.72, wall_z + 0.14), mats.metal, Vector3.ZERO, false)
	_light(Vector3(0, 2.6, wall_z + 0.8), Color(1.0, 0.9, 0.75), 0.9, 5.0)
	var sign := Label3D.new()
	sign.text = "ARMORY\nrestocks before every %dth wave" % WeaponPickup.RESTOCK_EVERY
	sign.font_size = 44
	sign.pixel_size = 0.004
	sign.outline_size = 8
	sign.modulate = Color(1.0, 0.85, 0.55)
	sign.position = Vector3(0, 2.55, wall_z + 0.12)
	nav_region.add_child(sign)
	var n := Weapons.RACK.size()
	for i in n:
		var p := WeaponPickup.new()
		p.state = Weapons.new_state(Weapons.RACK[i])
		p.rack = true
		nav_region.add_child(p)
		p.position = Vector3((i - (n - 1) * 0.5) * 1.55, 1.45, wall_z + 0.22)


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


func _tower(base: Vector3, ramp_dir: Vector3) -> void:
	var ph := 5.0
	var s := 2.6
	_occupy(Vector2(base.x, base.z), Vector2(4, 4))
	for cx in [-1.0, 1.0]:
		for cz in [-1.0, 1.0]:
			_cyl(0.22, 8.4, base + Vector3(cx * (s - 0.3), 4.2, cz * (s - 0.3)), mats.wood)
	_box(Vector3(s * 2, 0.35, s * 2), base + Vector3(0, ph, 0), mats.wood)
	var top := ph + 0.175
	var ramp_side := Vector3(signf(ramp_dir.x) if absf(ramp_dir.x) > 0.5 else 0.0, 0, signf(ramp_dir.z) if absf(ramp_dir.z) > 0.5 else 0.0)
	for d in [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]:
		if d == -ramp_side:
			continue
		var size := Vector3(0.2, 1.0, s * 2) if d.x != 0.0 else Vector3(s * 2, 1.0, 0.2)
		_box(size, base + d * (s - 0.1) + Vector3.UP * (top + 0.5), mats.wood)
	_box(Vector3(s * 2 + 0.8, 0.25, s * 2 + 0.8), base + Vector3(0, 8.5, 0), mats.metal_dark)
	var run := 11.0
	var start: Vector3 = base - ramp_side * (s + run)
	_ramp(Vector3(start.x, 0, start.z), ramp_side, run, top, 2.4, mats.wood)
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
	sl.look_at(Vector3(0, 0, 0), Vector3.UP)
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
		nav_region.add_child(b)
		b.position = Vector3(p.x, height_at(p.x, p.z), p.z)


## Smoke column, embers and firelight rising from wreckage at `fire_pos`.
func _wreck_fire(fire_pos: Vector3) -> void:
	var p := CPUParticles3D.new()
	p.amount = 40
	p.lifetime = 5.0
	p.preprocess = 5.0
	var sm := SphereMesh.new()
	sm.radius = 0.8
	sm.height = 1.6
	sm.radial_segments = 8
	sm.rings = 4
	var smat := StandardMaterial3D.new()
	smat.albedo_color = Color(0.12, 0.12, 0.11, 0.35)
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.material = smat
	p.mesh = sm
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


# ---------------------------------------------------------------- batching

func _multimesh(mesh: Mesh, mat: Material, transforms: Array, colors: Array = [], shadows := true, layer := 1) -> MultiMesh:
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
	return mm


func set_grass_density(d: float) -> void:
	if grass_mm != null:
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
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nm.geometry_collision_mask = 1
	nm.filter_baking_aabb = AABB(Vector3(-HALF, -2, -HALF), Vector3(HALF * 2, 14, HALF * 2))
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
		NavigationServer3D.bake_from_source_geometry_data(nm, src)
		var region := nav_region
		var map := world_map
		if i > 0:
			map = NavigationServer3D.map_create()
			NavigationServer3D.map_set_up(map, Vector3.UP)
			NavigationServer3D.map_set_cell_size(map, nm.cell_size)
			NavigationServer3D.map_set_cell_height(map, nm.cell_height)
			NavigationServer3D.map_set_edge_connection_margin(map, NavigationServer3D.map_get_edge_connection_margin(world_map))
			NavigationServer3D.map_set_link_connection_radius(map, NavigationServer3D.map_get_link_connection_radius(world_map))
			NavigationServer3D.map_set_merge_rasterizer_cell_scale(map, NavigationServer3D.map_get_merge_rasterizer_cell_scale(world_map))
			NavigationServer3D.map_set_active(map, true)
			region = NavigationRegion3D.new()
			region.name = "Nav%d" % i
			# before it enters the tree, so it never joins the default map
			region.set_navigation_map(map)
			add_child(region)
		region.navigation_mesh = nm
		nav_maps.append({"map": map, "mesh": nm, "region": region})
	get_world_3d().set_meta(NAV_MAPS_META, nav_maps)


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
			var mm := _multimesh(part.mesh, kit_mat_override.get(b.cat), xfs, [], cfg[3], cfg[4])
			if cfg[5]:
				density_mms.append([mm, xfs.size()])
	kit_batches.clear()


## Override to retune a category (e.g. a drier leaf tint). See KIT_CFG.
func _kit_cfg(cat: String) -> Array:
	return KIT_CFG[cat]


func _ground_xf(p: Vector2, sc: float, sink := 0.1) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * sc), Vector3(p.x, height_at(p.x, p.y) - sink, p.y))
