extends RefCounted
## The Thorn's roots in the ground (campaign/blight.gd): one mesh of wet, half
## buried vessels along the paths it is given, with the light of the hive's
## heart running out through them (vessel.gdshader). Each path is a smooth
## curve through its points, thick near the heart and thinning out, both ends
## under the soil. Every vertex lies on the ground as it is drawn, paving
## included; the shader raises the middle row. Where one runs up to a kerb it
## goes under it and breaks out of the paving behind.

const Growth = preload("res://scripts/environment/growth.gd")
const SHADER = preload("res://scripts/environment/vessel.gdshader")

## Radius of a trunk for a path of width 1: at the heart, and FAR m from it.
const THICK := 0.66
const THIN := 0.46
const FAR := 55.0
## A short one is no stouter than this share of its length.
const STOUT := 0.034
## Half the width of the strip, in radii of the trunk: what the relief
## (assets/environment/vessel.png) is drawn on.
const REACH := 3.2
enum {LONE, FULL, KERBED}
## How near a kerb (m) the shader needs to know of it.
const KERB := 1.0
## A street breaks where they come up, and shows other earth than the rubble a
## growth stands in.
const DIRT := {"meridian": Color("6b655c")}

var arena: Node
var heights: PackedFloat32Array
var half := 0
## The paved slabs near the paths, those near the one at hand, and how high
## they lie.
var paving: Array[Rect2] = []
var slabs: Array[Rect2] = []
var paved := 0.0
var verts := PackedVector3Array()
var norms := PackedVector3Array()
var sides := PackedVector4Array()
var uv := PackedVector2Array()
var uv2 := PackedVector2Array()
var form := PackedVector4Array()
var bend := PackedVector4Array()
var over_a := PackedVector4Array()
var over_b := PackedVector4Array()
var index := PackedInt32Array()


## `paths`: [{points: PackedVector2Array (on the ground plane), width}].
## `heart`: where their light comes from, or Vector3.INF.
static func mesh(paths: Array, on: Node, heart: Vector3) -> ArrayMesh:
	var bed := new()
	bed.arena = on
	bed.heights = on.heights
	bed.half = on.grid_half
	bed._find_slabs(paths)
	var laid: Array = []
	for path in paths:
		laid.append(bed._lay(path, Vector2(heart.x, heart.z)))
	_cross(laid)
	for i in laid.size():
		bed._vessel(laid[i], fposmod(i * 0.618034, 1.0))
	return bed._mesh()


func _mesh() -> ArrayMesh:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_TANGENT] = _floats(sides)
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_TEX_UV2] = uv2
	arr[Mesh.ARRAY_CUSTOM0] = _floats(form)
	arr[Mesh.ARRAY_CUSTOM1] = _floats(bend)
	arr[Mesh.ARRAY_CUSTOM2] = _floats(over_a)
	arr[Mesh.ARRAY_CUSTOM3] = _floats(over_b)
	arr[Mesh.ARRAY_INDEX] = index
	var m := ArrayMesh.new()
	var four := Mesh.ARRAY_CUSTOM_RGBA_FLOAT
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, four << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
			| four << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT | four << Mesh.ARRAY_FORMAT_CUSTOM2_SHIFT | four << Mesh.ARRAY_FORMAT_CUSTOM3_SHIFT)
	return m


static func _floats(a: PackedVector4Array) -> PackedFloat32Array:
	return a.to_byte_array().to_float32_array()


static func material(on: Node) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	mat.set_shader_parameter("relief", load("res://assets/environment/vessel.png"))
	mat.set_shader_parameter("grain", load("res://assets/environment/cuticle.png"))
	mat.set_shader_parameter("crumb", load("res://assets/environment/silt.png"))
	var where: String = on.get_script().resource_path.get_file().get_basename()
	mat.set_shader_parameter("soil", DIRT.get(where, Growth.SOIL.get(where, Growth.EARTH)))
	mat.set_shader_parameter("brittle", 1.0 if DIRT.has(where) else 0.0)
	return mat


## Draws a pocket's veins and a spore once, out of sight, so that the first step
## into the blight doesn't wait for their shaders (see Growth.warm_up()).
static func warm_up(parent: Node, veins: MeshInstance3D, spore: Mesh) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var view := SubViewport.new()
	view.size = Vector2i(48, 24)
	view.own_world_3d = true
	view.render_target_update_mode = SubViewport.UPDATE_ONCE
	view.msaa_3d = parent.get_viewport().msaa_3d
	parent.add_child(view)
	var sun := DirectionalLight3D.new()
	sun.shadow_enabled = true
	view.add_child(sun)
	var camera := Camera3D.new()
	camera.position = Vector3(0, 0, 9.0)
	view.add_child(camera)
	if veins != null:
		var box := veins.mesh.get_aabb()
		var bed := MeshInstance3D.new()
		bed.mesh = veins.mesh
		bed.material_override = veins.material_override
		# a long way off and seen from above
		bed.rotation.x = PI / 2
		bed.position = Vector3(-box.get_center().x, box.get_center().z, -box.size.length() - box.end.y)
		view.add_child(bed)
		camera.far = 4.0 * box.size.length()
	var cloud := MultiMesh.new()
	cloud.transform_format = MultiMesh.TRANSFORM_3D
	cloud.use_colors = true
	cloud.mesh = spore
	cloud.instance_count = 1
	cloud.set_instance_transform(0, Transform3D())
	cloud.set_instance_color(0, Color.WHITE)
	var drift := MultiMeshInstance3D.new()
	drift.multimesh = cloud
	view.add_child(drift)
	RenderingServer.frame_post_draw.connect(view.queue_free, CONNECT_ONE_SHOT)


## A path as rows of the strip: every half step of it, and both sides of every
## kerb it crosses. Turned round if need be, so that it runs from the heart.
func _lay(path: Dictionary, heart: Vector2) -> Dictionary:
	var pts: PackedVector2Array = path.points
	var away := 0.0
	if heart.is_finite():
		away = heart.distance_to(pts[0])
		if heart.distance_to(pts[-1]) < away:
			pts = pts.duplicate()
			pts.reverse()
			away = heart.distance_to(pts[0])
	var n := pts.size() - 1
	var length := 0.0
	for i in n:
		length += pts[i].distance_to(pts[i + 1])
	var thick := minf(path.width * lerpf(THICK, THIN, clampf(away / FAR, 0.0, 1.0)), length * STOUT)
	var bounds := Rect2(pts[0], Vector2.ZERO)
	for p in pts:
		bounds = bounds.expand(p)
	slabs = paving.filter(bounds.grow(2.0).intersects)
	# its rows, how far along the path each is, and what it is made of: only
	# its middle, that and both edges, or its middle at a kerb
	var line := PackedVector2Array()
	var steps := PackedFloat32Array()
	var kind := PackedByteArray()
	for i in n * 2 + 1:
		var at := i * 0.5
		var p := _curve(pts, at)
		if i > 0 and not slabs.is_empty() and _on_slab(line[-1]) != _on_slab(p):
			var before := steps[-1]
			var a := before
			var b := at
			for k in 12:
				var m := (a + b) * 0.5
				if _on_slab(_curve(pts, m)) == _on_slab(line[-1]):
					a = m
				else:
					b = m
			for m: float in [maxf(a - 0.01, before), minf(b + 0.01, at)]:
				line.append(_curve(pts, m))
				steps.append(m)
				kind.append(KERBED)
		line.append(p)
		steps.append(at)
		kind.append(FULL if i % 2 == 0 and i > 0 and i < n * 2 else LONE)
	var radius := PackedFloat32Array()
	var out := PackedFloat32Array()
	for at in steps:
		var t := at / n
		radius.append(thick * lerpf(0.18, 1.0, smoothstep(0.0, 0.38, t)) * lerpf(1.0, 0.34, smoothstep(0.3, 1.0, t)))
		out.append(smoothstep(0.0, 0.28, t) * smoothstep(1.0, 0.72, t))
	return {"line": line, "kind": kind, "radius": radius, "out": out, "away": away, "over": [], "slabs": slabs, "box": bounds.grow(thick * (REACH + 1.0) + 0.1)}


## Finds, for every path, up to two of those drawn before it whose vessels its
## strip runs over: its soil must not hide them.
static func _cross(laid: Array) -> void:
	const CELL := 8.0
	var cells := {}
	for j in laid.size():
		var line: PackedVector2Array = laid[j].line
		var c := Vector2i((line[line.size() / 2] / CELL).floor())
		for near in 9:
			for i: int in cells.get(c + Vector2i(near % 3 - 1, near / 3 - 1), []):
				if laid[j].over.size() < 2:
					_meet(laid[i], laid[j])
		if not cells.has(c):
			cells[c] = []
		cells[c].append(j)


static func _meet(below: Dictionary, above: Dictionary) -> void:
	if not below.box.intersects(above.box):
		return
	var a: PackedVector2Array = below.line
	var b: PackedVector2Array = above.line
	var known: int = above.over.size()
	var best := INF
	var near: Array = []
	for i in a.size() - 1:
		if maxf(below.out[i], below.out[i + 1]) < 0.2 or not Rect2(a[i], Vector2.ZERO).expand(a[i + 1]).grow(1.0).intersects(above.box):
			continue
		for k in b.size() - 1:
			var p := Geometry2D.get_closest_points_between_segments(a[i], a[i + 1], b[k], b[k + 1])
			var d := p[0].distance_to(p[1])
			if d >= best and d > 0.001:
				continue
			best = d
			near = [p[0], (a[i + 1] - a[i]).normalized(), below.radius[i]]
			if d <= 0.001:
				above.over.append(near)
			elif d > above.radius[k] * REACH + below.radius[i]:
				near = []
	if above.over.size() == known and not near.is_empty():
		above.over.append(near)


## Its triangles: fans between the rows that have edges, and at its ends.
func _vessel(laid: Dictionary, number: float) -> void:
	var line: PackedVector2Array = laid.line
	var kind: PackedByteArray = laid.kind
	slabs = laid.slabs
	var last := line.size() - 1
	var middle := PackedVector3Array()
	for p in line:
		middle.append(ground(p))
	var run := 0.0
	var drawn := 0.0
	var edge := [-1, -1]
	var from := 0
	var at := PackedInt32Array()
	for i in last + 1:
		var a := line[maxi(i - 1, 0)]
		var b := line[mini(i + 1, last)]
		var side := (b - a).normalized().orthogonal() * -1.0
		# how sharply it turns here, and how long its spans are: the shader
		# rounds each span off with them
		var inside := i > 0 and i < last
		var span := maxf((line[i].distance_to(a) + line[i].distance_to(b)) * (0.5 if inside else 1.0), 0.01)
		var turn := (line[i] - a).angle_to(b - line[i]) / span if inside else 0.0
		var radius: float = laid.radius[i]
		if i > 0:
			var step := middle[i].distance_to(middle[i - 1])
			run += step
			drawn += step / maxf((radius + laid.radius[i - 1]) * 0.5, 0.01)
		var wide := radius * REACH
		var l := ground(line[i] - side * wide)
		var r := ground(line[i] + side * wide)
		var across := (r - l).normalized()
		var up := Vector3.UP
		if kind[i] != KERBED:
			up = across.cross(middle[mini(i + 1, last)] - middle[maxi(i - 1, 0)]).normalized()
			up = -up if up.y < 0.0 else up
		at.append(verts.size())
		for k in (3 if kind[i] == FULL else 1):
			var p := middle[i] if k == 0 else (l if k == 1 else r)
			var q := Vector2(p.x, p.z)
			verts.append(p)
			norms.append(up)
			sides.append(Vector4(across.x, across.y, across.z, 1.0))
			uv.append(Vector2(0.0 if k == 0 else (-1.0 if k == 1 else 1.0), run))
			uv2.append(Vector2(wide, i))
			form.append(Vector4(laid.away + run, radius, laid.out[i], number))
			bend.append(Vector4(turn, span, drawn, _kerb(q) if not slabs.is_empty() else KERB))
			over_a.append(_beside(laid.over, 0, q))
			over_b.append(_beside(laid.over, 1, q))
		if kind[i] == FULL or i == last:
			for s in 2:
				var next := at[i] + 1 + s if kind[i] == FULL else -1
				var split := from if edge[s] < 0 else (i if next < 0 else (from + i) / 2)
				for k in range(from, i):
					_triangle(at[k], at[k + 1], edge[s] if k < split else next, s == 0)
				if edge[s] >= 0 and next >= 0:
					_triangle(edge[s], at[split], next, s == 0)
				edge[s] = next
			from = i


func _triangle(a: int, b: int, c: int, turned: bool) -> void:
	index.append(a)
	index.append(c if turned else b)
	index.append(b if turned else c)


## Where `p` lies beside the `i`th vessel this one runs over (CUSTOM2, 3).
static func _beside(others: Array, i: int, p: Vector2) -> Vector4:
	if i >= others.size():
		return Vector4(0.0, 0.0, 9.0, 9.0)
	var way: Vector2 = others[i][1]
	var off: Vector2 = p - others[i][0]
	var across: Vector2 = way.orthogonal() / float(others[i][2])
	return Vector4(across.x, across.y, across.dot(off), way.dot(off))


## The curve through `pts` (Catmull-Rom), `at` steps along it.
static func _curve(pts: PackedVector2Array, at: float) -> Vector2:
	var i := mini(int(at), pts.size() - 2)
	var a := pts[i]
	var b := pts[i + 1]
	var before := pts[i - 1] if i > 0 else a * 2.0 - b
	var after := pts[i + 2] if i + 2 < pts.size() else b * 2.0 - a
	return a.cubic_interpolate(b, before, after, at - i)


## The city's pavements and squares lie over the terrain as slabs.
func _find_slabs(paths: Array) -> void:
	if arena.get("slabs") == null:
		return
	paved = arena.PAVE
	var bounds := Rect2(paths[0].points[0], Vector2.ZERO)
	for path in paths:
		for p: Vector2 in path.points:
			bounds = bounds.expand(p)
	for slab in arena.slabs:
		if bounds.grow(2.0).intersects(slab[0]):
			paving.append(slab[0])


func _on_slab(p: Vector2) -> bool:
	for slab in slabs:
		if slab.has_point(p):
			return true
	return false


## How far `p` is from the nearest kerb: above 0 on the paving, below 0 beside
## it. Where two slabs meet there is none.
func _kerb(p: Vector2) -> float:
	var near := KERB
	var on := false
	for slab in slabs:
		if not slab.grow(KERB).has_point(p):
			continue
		if not slab.has_point(p):
			near = minf(near, p.distance_to(p.clamp(slab.position, slab.end)))
			continue
		if not on:
			on = true
			near = KERB
		for beyond: Vector2 in [Vector2(slab.position.x - p.x, 0.0), Vector2(slab.end.x - p.x, 0.0), Vector2(0.0, slab.position.y - p.y), Vector2(0.0, slab.end.y - p.y)]:
			var d := beyond.length()
			if d < near and not _on_slab(p + beyond * (1.0 + 0.02 / maxf(d, 0.001))):
				near = d
	return near if on or near == KERB else -near


## The point of the drawn ground at `p`: on the triangles of
## arena._terrain_mesh(), where height_at() bends between the corners, or on
## the slab that lies over them.
func ground(p: Vector2) -> Vector3:
	var n := half * 2 + 1
	var x := clampf(p.x + half, 0.0, n - 1.001)
	var z := clampf(p.y + half, 0.0, n - 1.001)
	var i := int(z) * n + int(x)
	var u := x - int(x)
	var v := z - int(z)
	var y: float
	if u + v < 1.0:
		y = heights[i] + u * (heights[i + 1] - heights[i]) + v * (heights[i + n] - heights[i])
	else:
		y = heights[i + n + 1] + (1.0 - u) * (heights[i + n] - heights[i + n + 1]) + (1.0 - v) * (heights[i + 1] - heights[i + n + 1])
	if not slabs.is_empty() and _on_slab(p):
		y = maxf(y, paved)
	return Vector3(p.x, y, p.y)
