extends Node3D
## Blight (design doc "Blight"): the Thorn's hold on each pocket of a zone.
## The zone script's blight_pockets() lists the pockets (polygons on the
## ground plane) and the objective that owns each ("hive.ruins"). Every
## pocket starts at 100%; completing its owner makes it recede to 0 over
## RECEDE_TIME s. reduce() takes a share off (blight nodes, later).
##
## Effects: Thorn shields recharge SHIELD_BONUS times faster inside blight
## (director.gd sets enemy.shield_boost from shield_mult()). Visible as
## the hive's roots in the ground, with light running through them (one mesh per
## pocket, faded with its level: environment/vessels.gd), and spores in the air
## around the player instead of fireflies. The wreck has flat veins of ichor and
## spores of its own. The map screen draws each pocket's level (campaign_map.gd).
## Saved per pocket in zone.<id>.blight.

const Vessels = preload("res://scripts/environment/vessels.gd")
const HazardsScript = preload("res://scripts/campaign/hazards.gd")

const SHIELD_BONUS := 1.25
const RECEDE_TIME := 5.0
## Veins per pocket, at most, and the share drawn round the owner's centre.
const VEINS := 320
const VEIN_SQM := 180.0
const NEAR_SHARE := 0.6
const VEIN_COL := Color(0.95, 0.25, 0.8)
const SPORE_COL := Color(1.6, 0.6, 1.5, 0.8)

var campaign: Node
var arena: Node
var main: Node
## [{id, name, owner (objective id), poly: PackedVector2Array, level, target, mesh, mat}]
var pockets: Array = []
var spores: CPUParticles3D
var _spore_mat: Material
var _here := 0.0


func setup() -> void:
	main = campaign.main
	arena = campaign.arena
	process_priority = 10   # after the clock's atmosphere update, so the fireflies stay hidden
	if not arena.has_method("blight_pockets"):
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	for spec in arena.blight_pockets():
		var pk := {"id": str(spec.id), "name": str(spec.get("name", spec.id)),
			"owner": "%s.%s" % [campaign.zone, spec.hive], "poly": PackedVector2Array(spec.poly), "level": 1.0, "target": 1.0}
		var o = campaign.by_id.get(pk.owner)
		if o != null and o.is_complete():
			pk.level = 0.0
			pk.target = 0.0
		pk["label"] = o.center if o != null else Vector3(spec.poly[0].x, 0, spec.poly[0].y)
		if not HazardsScript.fx_off("veins"):
			_veins(pk, o.center if o != null else Vector3.INF, rng)
		pockets.append(pk)
		_show(pk)
	if not HazardsScript.fx_off("spores"):
		_spores()
		if arena.biome != "ship":
			var there := pockets.filter(func(pk: Dictionary) -> bool: return pk.has("mesh"))
			Vessels.warm_up(self, there[0].mesh if not there.is_empty() else null, spores.mesh)
	campaign.objective_changed.connect(_on_objective_changed)


func _on_objective_changed(o: Node) -> void:
	if not o.is_complete():
		return
	for pk in pockets:
		if pk.owner == o.id and pk.target > 0.0:
			pk.target = 0.0
			print("BLIGHT %s receding (%s cleared)" % [pk.id, o.id])


## Take `amount` (0..1) off a pocket's blight (blight nodes).
func reduce(id: String, amount: float) -> void:
	for pk in pockets:
		if pk.id == id:
			pk.target = maxf(float(pk.target) - amount, 0.0)


func pocket_at(p: Vector3) -> Dictionary:
	var q := Vector2(p.x, p.z)
	for pk in pockets:
		if Geometry2D.is_point_in_polygon(q, pk.poly):
			return pk
	return {}


## Blight 0..1 where `p` stands.
func level_at(p: Vector3) -> float:
	var pk := pocket_at(p)
	return float(pk.level) if not pk.is_empty() else 0.0


## Shield recharge multiplier for a Thorn enemy at `p`.
func shield_mult(p: Vector3) -> float:
	return SHIELD_BONUS if level_at(p) > 0.001 else 1.0


## How low ground may lie and still show its veins: just under the zone's water.
func shallows() -> float:
	return (arena.surfaces.sheet_y if arena.get("surfaces") != null and arena.surfaces.sheet == &"water" else -0.34) - 0.06


## The zone's blight, 0..1: the mean of its pockets.
func zone_level() -> float:
	if pockets.is_empty():
		return 0.0
	var s := 0.0
	for pk in pockets:
		s += float(pk.level)
	return s / pockets.size()


func _process(delta: float) -> void:
	for pk in pockets:
		if pk.level != pk.target:
			pk.level = move_toward(float(pk.level), float(pk.target), delta / RECEDE_TIME)
			_show(pk)
			if pk.level == pk.target and pk.target == 0.0:
				print("BLIGHT %s gone" % pk.id)
	var cam := get_viewport().get_camera_3d()
	if cam == null or spores == null:
		return
	var cp := cam.global_position
	_here = level_at(cp)
	spores.global_position = Vector3(cp.x, cp.y - 0.3, cp.z)
	var on := _here > 0.02
	if spores.visible != on:
		spores.visible = on
		spores.emitting = on
	if on:
		if _spore_mat is ShaderMaterial:
			_spore_mat.set_shader_parameter("strength", _here)
		else:
			_spore_mat.albedo_color = Color(1, 1, 1, _here)
	var at: Node = main.atmosphere if main != null else null
	if at != null and at.get("fireflies") != null and _here > 0.3:
		at.fireflies.visible = false


func _show(pk: Dictionary) -> void:
	var mi: MeshInstance3D = pk.get("mesh")
	if mi == null:
		return
	var lv := float(pk.level)
	mi.visible = lv > 0.005
	(pk.mat as ShaderMaterial).set_shader_parameter("strength", lv)


## The veins of a pocket's ground: short crooked paths, most of them spreading
## from the owner (its hive), the rest anywhere in the pocket. One mesh, one
## draw call.
func _veins(pk: Dictionary, near: Vector3, rng: RandomNumberGenerator) -> void:
	var poly: PackedVector2Array = pk.poly
	var lo := Vector2(1e9, 1e9)
	var hi := Vector2(-1e9, -1e9)
	for v in poly:
		lo = Vector2(minf(lo.x, v.x), minf(lo.y, v.y))
		hi = Vector2(maxf(hi.x, v.x), maxf(hi.y, v.y))
	var area := absf(_area(poly))
	var count := mini(VEINS, int(area / VEIN_SQM))
	var paths: Array = []
	var tries := 0
	while paths.size() < count and tries < count * 6:
		tries += 1
		var p: Vector2
		if near != Vector3.INF and rng.randf() < NEAR_SHARE:
			var a := rng.randf() * TAU
			var r := sqrt(rng.randf()) * 60.0
			p = Vector2(near.x, near.z) + Vector2(cos(a), sin(a)) * r
		else:
			p = Vector2(rng.randf_range(lo.x, hi.x), rng.randf_range(lo.y, hi.y))
		if absf(p.x) > arena.half - 2.0 or absf(p.y) > arena.half - 2.0 or not Geometry2D.is_point_in_polygon(p, poly):
			continue
		if arena.has_method("bare"):   # a city: only where there's no building on it
			if not arena.bare(p):
				continue
		elif arena.height_at(p.x, p.y) < shallows():
			continue   # not in the creek's water
		paths.append(_path(p, rng))
	if paths.is_empty():
		return
	var mi := MeshInstance3D.new()
	mi.name = "Blight_" + str(pk.id)
	var mat: ShaderMaterial
	if arena.biome == "ship":
		mi.mesh = _strips(paths)
		mat = ShaderMaterial.new()
		mat.shader = preload("res://scripts/environment/ichor.gdshader")
		mat.set_shader_parameter("cells", load("res://assets/environment/froth.png"))
	else:
		var heart: Variant = campaign.by_id[pk.owner].get("heart") if campaign.by_id.has(pk.owner) else null
		mi.mesh = Vessels.mesh(paths, arena, heart.global_position if is_instance_valid(heart) else near)
		mat = Vessels.material(arena)
	mat.set_shader_parameter("tint", VEIN_COL)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	pk["mesh"] = mi
	pk["mat"] = mat


## One vein's way over the ground: 3-5 steps wandering from `p`.
func _path(p: Vector2, rng: RandomNumberGenerator) -> Dictionary:
	var dir := rng.randf() * TAU
	var w := rng.randf_range(0.1, 0.22)
	var n := rng.randi_range(3, 5)
	var points := PackedVector2Array([p])
	var headings: Array[float] = []
	for i in n:
		dir += rng.randf_range(-0.6, 0.6)
		headings.append(dir)
		points.append(points[i] + Vector2(cos(dir), sin(dir)) * rng.randf_range(0.7, 1.4))
	return {"points": points, "headings": headings, "width": w}


## The wreck's ichor: flat strips along the paths, tapering, 6 cm over the deck.
func _strips(paths: Array) -> ArrayMesh:
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	for path in paths:
		var points: PackedVector2Array = path.points
		var w: float = path.width
		var n := points.size() - 1
		for i in n:
			var a := points[i]
			var b := points[i + 1]
			var dir: float = path.headings[i]
			var side := Vector2(-sin(dir), cos(dir))
			var wa := w * (1.0 - float(i) / n)
			var wb := w * (1.0 - float(i + 1) / n)
			var q := [_on_ground(a + side * wa), _on_ground(a - side * wa), _on_ground(b + side * wb), _on_ground(b - side * wb)]
			var ca := Color(1, 1, 1, 1.0 - 0.6 * float(i) / n)
			var cb := Color(1, 1, 1, 1.0 - 0.6 * float(i + 1) / n)
			for k in [0, 1, 2, 1, 3, 2]:
				verts.append(q[k])
				var col := ca if k < 2 else cb
				col.r = float(k % 2)
				cols.append(col)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_COLOR] = cols
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return mesh


func _on_ground(p: Vector2) -> Vector3:
	return Vector3(p.x, arena.height_at(p.x, p.y) + 0.06, p.y)


static func _area(poly: PackedVector2Array) -> float:
	var s := 0.0
	for i in poly.size():
		var a := poly[i]
		var b := poly[(i + 1) % poly.size()]
		s += a.x * b.y - b.x * a.y
	return s * 0.5


## Spores drifting round the camera while it's in blight (instead of the
## atmosphere's fireflies), as thick as the blight there.
func _spores() -> void:
	var p := CPUParticles3D.new()
	p.name = "Spores"
	p.amount = 90
	p.lifetime = 7.0
	p.preprocess = 7.0
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(18, 4, 18)
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = 0.05
	p.initial_velocity_max = 0.3
	p.gravity = Vector3(0.05, 0.08, 0.02)
	if arena.biome == "ship":
		var m := SphereMesh.new()
		m.radius = 0.04
		m.height = 0.08
		m.radial_segments = 6
		m.rings = 3
		var plain := StandardMaterial3D.new()
		plain.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		plain.vertex_color_use_as_albedo = true
		plain.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.material = plain
		p.mesh = m
		_spore_mat = plain
	else:
		var m := QuadMesh.new()
		m.size = Vector2(0.13, 0.13)
		var seed_mat := ShaderMaterial.new()
		seed_mat.shader = preload("res://scripts/environment/spore.gdshader")
		m.material = seed_mat
		p.mesh = m
		_spore_mat = seed_mat
	var g := Gradient.new()
	g.set_color(0, Color(SPORE_COL.r, SPORE_COL.g, SPORE_COL.b, 0.0))
	g.set_color(1, Color(SPORE_COL.r, SPORE_COL.g, SPORE_COL.b, 0.0))
	g.add_point(0.3, SPORE_COL)
	g.add_point(0.7, SPORE_COL)
	p.color_ramp = g
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visible = false
	p.emitting = false
	add_child(p)
	spores = p


# ---------------------------------------------------------------- save

func save_state() -> Dictionary:
	var d := {}
	for pk in pockets:
		d[pk.id] = float(pk.target)
	return d


func load_state(d: Dictionary) -> void:
	for pk in pockets:
		if d.has(pk.id):
			pk.target = minf(float(pk.target), clampf(float(d[pk.id]), 0.0, 1.0))
			pk.level = pk.target
			_show(pk)
