extends RefCounted
## Meridian's blocks: everything between the zone's open ground (streets,
## squares, the wound, the buildings you go into) filled with buildings whose
## walls follow it. A warped grid of cells, turned off the compass, is clipped
## by the open polygons, so no street has to be straight and no lot square.
## Lots that border the wound are cut open: floors and party walls stand bare
## for CUT_DEPTH metres and the prism starts behind them.
##
## Everything is merged by material in 64 m chunks; windows and shop fronts are
## the city level's own (levels/city/buildings.gd).

const Buildings = preload("res://scripts/levels/city/buildings.gd")
const CELL := 21.0
const TURN := 0.31          # of the cells, off the compass
const CHUNK := 64.0
const DEEP := -13.0         # how far down the walls go: below the wound's floor
const CUT_DEPTH := 3.4
const REACH := 236.0
## Rooms' paint, faded.
const PAINT := [Color(0.62, 0.6, 0.52), Color(0.42, 0.5, 0.5), Color(0.62, 0.48, 0.4), Color(0.5, 0.54, 0.42), Color(0.66, 0.6, 0.46), Color(0.4, 0.42, 0.5), Color(0.58, 0.56, 0.55)]

var city: Node
var rng := RandomNumberGenerator.new()
## {poly, h, mat, body: bottom y, near}
var lots: Array = []
var _cells := {}
var _st := {}
var _bodies := {}


func _init(c: Node) -> void:
	city = c
	rng.seed = 77123


static func box_of(p: PackedVector2Array) -> Rect2:
	var r := Rect2(p[0], Vector2.ZERO)
	for v in p:
		r = r.expand(v)
	return r


static func area_of(p: PackedVector2Array) -> float:
	var a := 0.0
	for i in p.size():
		a += p[i].cross(p[(i + 1) % p.size()])
	return a * 0.5


## `poly` less every polygon of `open` it meets. A hole (an open polygon wholly
## inside) can't happen: the open ground's parts are all larger than a cell.
static func less(poly: PackedVector2Array, open: Array) -> Array:
	var parts: Array = [poly]
	var r := box_of(poly)
	for o: Dictionary in open:
		if not (o.box as Rect2).intersects(r):
			continue
		var next: Array = []
		for p: PackedVector2Array in parts:
			for q: PackedVector2Array in Geometry2D.clip_polygons(p, o.poly):
				if not Geometry2D.is_polygon_clockwise(q):
					next.append(q)
		parts = next
	return parts


## Clean a clipped outline: no doubled points, no spikes.
static func tidy(p: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in p.size():
		var a := p[(i - 1 + p.size()) % p.size()]
		var b := p[i]
		var c := p[(i + 1) % p.size()]
		if b.distance_to(a) < 0.05:
			continue
		if absf((b - a).normalized().cross((c - b).normalized())) < 0.004 and (b - a).dot(c - b) > 0.0:
			continue
		out.append(b)
	return out


## `open`: [{poly, box}]. `caps`: [{poly, box, h}] areas whose lots stay under
## h (bridges and rails go over them). `floors`: [{poly, box, y}] where lots
## stand on something at y instead of reaching down.
func plan(open: Array, caps: Array, floors: Array) -> void:
	var n := int(REACH / CELL) + 5
	var pts := {}
	for j in range(-n, n + 1):
		for i in range(-n, n + 1):
			var p := Vector2(i + rng.randf_range(-0.17, 0.17), j + rng.randf_range(-0.17, 0.17)) * CELL
			p += Vector2(sin(p.y * 0.021) * 7.0, cos(p.x * 0.017) * 8.0)
			pts[Vector2i(i, j)] = p.rotated(TURN)
	var frame := PackedVector2Array([Vector2(-REACH, -REACH), Vector2(REACH, -REACH), Vector2(REACH, REACH), Vector2(-REACH, REACH)])
	for j in range(-n, n):
		for i in range(-n, n):
			var quad := PackedVector2Array([pts[Vector2i(i, j)], pts[Vector2i(i + 1, j)], pts[Vector2i(i + 1, j + 1)], pts[Vector2i(i, j + 1)]])
			var h: float = city.lot_height((quad[0] + quad[1] + quad[2] + quad[3]) * 0.25, rng.randf())
			var mat: Material = city.facade_mats[rng.randi() % city.facade_mats.size()]
			if not box_of(quad).intersects(box_of(frame)):
				continue
			for c: PackedVector2Array in Geometry2D.intersect_polygons(quad, frame):
				for p: PackedVector2Array in less(c, open):
					_split(p, h, mat, caps, floors)
	for i in lots.size():
		var b: Rect2 = lots[i].box
		for cz in range(floori(b.position.y / 16.0), floori(b.end.y / 16.0) + 1):
			for cx in range(floori(b.position.x / 16.0), floori(b.end.x / 16.0) + 1):
				var key := Vector2i(cx, cz)
				if not _cells.has(key):
					_cells[key] = PackedInt32Array()
				_cells[key].append(i)


func _split(p: PackedVector2Array, h: float, mat: Material, caps: Array, floors: Array) -> void:
	var r := box_of(p)
	for list: Array in [caps, floors]:
		for c: Dictionary in list:
			if not (c.box as Rect2).intersects(r):
				continue
			var inside := Geometry2D.intersect_polygons(p, c.poly)
			if inside.is_empty():
				continue
			var rest: Array = []
			for q: PackedVector2Array in Geometry2D.clip_polygons(p, c.poly):
				if not Geometry2D.is_polygon_clockwise(q):
					rest.append(q)
			for q: PackedVector2Array in inside:
				if c.has("h"):
					_lot(q, minf(h, c.h), mat, DEEP)
				else:
					_lot(q, h, mat, c.y)
			for q: PackedVector2Array in rest:
				_split(q, h, mat, caps, floors)
			return
	_lot(p, h, mat, DEEP)


func _lot(raw: PackedVector2Array, h: float, mat: Material, bottom: float) -> void:
	var p := tidy(raw)
	if p.size() < 3 or absf(area_of(p)) < 0.4:
		return
	lots.append({"poly": p, "box": box_of(p), "h": h, "mat": mat, "bottom": bottom, "size": absf(area_of(p))})


## The lot over `p`, or -1.
func lot_at(p: Vector2) -> int:
	for i: int in _cells.get(Vector2i(floori(p.x / 16.0), floori(p.y / 16.0)), PackedInt32Array()):
		if (lots[i].box as Rect2).has_point(p) and Geometry2D.is_point_in_polygon(p, lots[i].poly):
			return i
	return -1


func _tool(mat: Material, at: Vector2) -> SurfaceTool:
	var key := [mat, Vector2i(floori(at.x / CHUNK), floori(at.y / CHUNK))]
	if not _st.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_st[key] = st
	return _st[key]


static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, n: Vector3) -> void:
	st.set_normal(n)
	var flip := (b - a).cross(c - a).dot(n) > 0.0
	st.add_vertex(a)
	st.add_vertex(c if flip else b)
	st.add_vertex(b if flip else c)


static func _quad(st: SurfaceTool, a: Vector2, b: Vector2, y0: float, y1: float, n: Vector3) -> void:
	_tri(st, Vector3(a.x, y0, a.y), Vector3(b.x, y0, b.y), Vector3(b.x, y1, b.y), n)
	_tri(st, Vector3(a.x, y0, a.y), Vector3(b.x, y1, b.y), Vector3(a.x, y1, a.y), n)


## A solid upright block over any outline, its convex parts as colliders.
func block(poly: PackedVector2Array, y0: float, y1: float, mat: Material, collide := true, top: Material = null) -> void:
	var mid := box_of(poly).get_center()
	var st := _tool(mat, mid)
	for i in poly.size():
		var a := poly[i]
		var b := poly[(i + 1) % poly.size()]
		var n := outward(poly, i)
		_quad(st, a, b, y0, y1, Vector3(n.x, 0, n.y))
	var cap := _tool(top if top != null else mat, mid)
	var idx := Geometry2D.triangulate_polygon(poly)
	for k in range(0, idx.size(), 3):
		var q := [poly[idx[k]], poly[idx[k + 1]], poly[idx[k + 2]]]
		_tri(cap, Vector3(q[0].x, y1, q[0].y), Vector3(q[1].x, y1, q[1].y), Vector3(q[2].x, y1, q[2].y), Vector3.UP)
		if y0 > DEEP + 0.1:
			_tri(st, Vector3(q[0].x, y0, q[0].y), Vector3(q[1].x, y0, q[1].y), Vector3(q[2].x, y0, q[2].y), Vector3.DOWN)
	if not collide:
		return
	var key := Vector2i(floori(mid.x / CHUNK), floori(mid.y / CHUNK))
	if not _bodies.has(key):
		var body := StaticBody3D.new()
		body.set_meta(&"surface", &"stone")
		city.nav_region.add_child(body)
		_bodies[key] = body
	for part: PackedVector2Array in Geometry2D.decompose_polygon_in_convex(poly):
		var hull := PackedVector3Array()
		for v in part:
			hull.append(Vector3(v.x, y0, v.y))
			hull.append(Vector3(v.x, y1, v.y))
		var sh := ConvexPolygonShape3D.new()
		sh.points = hull
		var cs := CollisionShape3D.new()
		cs.shape = sh
		_bodies[key].add_child(cs)


## The outward normal of edge i.
static func outward(poly: PackedVector2Array, i: int) -> Vector2:
	var a := poly[i]
	var b := poly[(i + 1) % poly.size()]
	var d := (b - a).normalized()
	var n := Vector2(d.y, -d.x)
	return n if area_of(poly) > 0.0 else -n


## Put the buildings up. `wound`: {poly, box}: its edge lots are cut open.
func build(wound: Dictionary) -> void:
	var bite: Array = Geometry2D.offset_polygon(wound.poly, CUT_DEPTH)
	for l: Dictionary in lots:
		var solid: Array = [l.poly]
		var shown: Array = []
		if (wound.box as Rect2).grow(CUT_DEPTH + 1.0).intersects(l.box) and l.h > 6.0 and l.bottom < -5.0:
			shown = Geometry2D.intersect_polygons(l.poly, bite[0])
			if not shown.is_empty():
				solid = Geometry2D.clip_polygons(l.poly, bite[0]).filter(func(q: PackedVector2Array) -> bool: return not Geometry2D.is_polygon_clockwise(q))
		for s: PackedVector2Array in solid:
			var p := tidy(s)
			if p.size() >= 3 and absf(area_of(p)) > 0.3:
				block(p, l.bottom, l.h, l.mat, true, city.mats.roofing)
		for s: PackedVector2Array in shown:
			var p := tidy(s)
			if p.size() >= 3 and absf(area_of(p)) > 0.3:
				_cutaway(p, l, wound.poly)
		_dress(l, not shown.is_empty())
	for key: Array in _st:
		var st: SurfaceTool = _st[key]
		st.index()
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = key[0]
		city.deco.add_child(mi)
	_st.clear()


## A building sliced through: its foundation, then bare floors with the rooms'
## paint on the wall behind, party walls, and what hangs out of it.
func _cutaway(p: PackedVector2Array, l: Dictionary, wound: PackedVector2Array) -> void:
	block(p, DEEP, -5.4, city.mats.rubble)   # made ground, then the cellars
	block(p, -5.4, -2.9, city.mats.brick)
	block(p, -2.9, -2.45, city.mats.concrete)
	block(p, -2.45, 0.0, l.mat if rng.randf() < 0.5 else city.mats.concrete)
	for i in p.size():
		var a := p[i]
		var b := p[(i + 1) % p.size()]
		var n := outward(p, i)
		if a.distance_to(b) < 3.0 or not Geometry2D.is_point_in_polygon((a + b) * 0.5 + n * 0.4, wound):
			continue
		var out := Vector3(n.x, 0, n.y)
		var t := Vector3.UP.cross(out)
		for k in int(a.distance_to(b) / 3.4):   # what ran under the street, sheared
			var q := a.lerp(b, rng.randf_range(0.06, 0.94))
			var y := rng.randf_range(-6.8, -0.8)
			var at := Vector3(q.x, y, q.y)
			match rng.randi() % 4:
				0:
					city._rod(at - out * 0.4, at + out * rng.randf_range(0.5, 1.6), rng.randf_range(0.14, 0.34), city.mats.rust, false)
				1:
					city._batch(city.m_box, city.mats.fabric_dark, city._fxf(Vector3(rng.randf_range(0.9, 1.8), 1.7, 0.1), Vector3(q.x, -1.3, q.y) + out * 0.02, t, out), Color.WHITE, false)
				2:
					city._batch(city.m_box, city.mats.concrete, city._fxf(Vector3(0.7, 6.0, 0.5), Vector3(q.x, -6.2, q.y) + out * 0.2, t, out))
				_:
					for j in 3:
						city._rod(at + t * (j * 0.16), at + t * (j * 0.16) + out * rng.randf_range(0.3, 1.0) + Vector3.DOWN * rng.randf_range(0.6, 2.2), 0.022, city.mats.fabric_dark, false)
	var y := 3.9
	while y < l.h - 1.0:
		var q := p
		var bitten := Geometry2D.offset_polygon(wound, rng.randf_range(0.1, 1.9))
		if not bitten.is_empty():
			var kept: Array = Geometry2D.clip_polygons(p, bitten[0]).filter(func(k: PackedVector2Array) -> bool: return not Geometry2D.is_polygon_clockwise(k))
			if not kept.is_empty():
				q = tidy(kept[0])
		if q.size() >= 3 and absf(area_of(q)) > 0.5:
			block(q, y - 0.34, y, city.mats.concrete)
		y += 3.3
	_rooms(p, l, wound)
	# the party walls, where this lot meets the next
	for i in p.size():
		var a := p[i]
		var b := p[(i + 1) % p.size()]
		var mid := (a + b) * 0.5
		var n := outward(p, i)
		if a.distance_to(b) < 1.0 or Geometry2D.is_point_in_polygon(mid + n * 0.4, wound):
			if a.distance_to(b) > 1.5:
				_hang(a, b, n, l.h)
			continue
		if lot_at(mid + n * 0.4) >= 0 and lot_at(mid + n * 0.4) != lot_at(mid - n * 0.4):
			var wall := PackedVector2Array([a, b, b - n * 0.3, a - n * 0.3])
			block(wall, 0.0, l.h * rng.randf_range(0.6, 0.98), l.mat)


## The rooms' paint on the wall behind, the partitions between them, and some
## of what was in them.
func _rooms(p: PackedVector2Array, l: Dictionary, wound: PackedVector2Array) -> void:
	for i in p.size():
		var a := p[i]
		var b := p[(i + 1) % p.size()]
		var n := outward(p, i)
		var mid := (a + b) * 0.5
		if a.distance_to(b) < 2.4 or lot_at(mid + n * 0.4) < 0 or lot_at(mid + n * 0.4) != lot_at(mid - n * 0.4):
			continue
		var length := a.distance_to(b)
		var d := (b - a) / length
		var out := Vector3(n.x, 0, n.y)
		var t := Vector3.UP.cross(out)
		var y := 0.0
		while y < l.h - 2.0:
			var tall := minf(3.9 if y == 0.0 else 3.3, l.h - y) - 0.34
			var u := 0.0
			while u < length - 0.6:
				var w := minf(rng.randf_range(2.6, 4.6), length - u)
				if length - u - w < 1.6:
					w = length - u
				var at := a + d * (u + w * 0.5)
				var paint: Color = PAINT[rng.randi() % PAINT.size()]
				if rng.randf() < 0.88:
					city._batch(city.m_box, city.mats.plaster_a, city._fxf(Vector3(w, tall, 0.12), Vector3(at.x, y + tall * 0.5, at.y) - out * 0.04, t, out), paint, false)
				# the partition on its far side, bitten back
				var far := a + d * (u + w)
				var deep := rng.randf_range(0.8, 3.0)
				var c := far - n * deep * 0.5
				if u + w < length - 0.3:
					city._batch(city.m_box, city.mats.plaster_a, city._fxf(Vector3(0.14, tall * rng.randf_range(0.7, 1.0), deep), Vector3(c.x, y + tall * 0.5, c.y), t, out), PAINT[rng.randi() % PAINT.size()])
				if rng.randf() < 0.45:   # a doorway into the dark
					city._batch(city.m_box, city.mats.fabric_dark, city._fxf(Vector3(0.95, 2.1, 0.16), Vector3(at.x, y + 1.05, at.y) - out * 0.06, t, out), Color.WHITE, false)
				if y > 0.0 and rng.randf() < 0.6 and not Geometry2D.is_point_in_polygon(at - n * 1.4, wound):
					var s := Vector3(rng.randf_range(0.5, 1.9), rng.randf_range(0.4, 1.7), rng.randf_range(0.4, 0.8))
					var q := at - n * rng.randf_range(0.5, 0.9) + d * rng.randf_range(-0.6, 0.6)
					city._batch(city.m_box, city.mats.wood if rng.randf() < 0.6 else city.mats.concrete, city._fxf(s, Vector3(q.x, y + s.y * 0.5, q.y), t, out), Color.WHITE, false)
				u += w
			y += 3.9 if y == 0.0 else 3.3


## Bars, pipes and cables off a cut face.
func _hang(a: Vector2, b: Vector2, n: Vector2, h: float) -> void:
	for k in int(a.distance_to(b) * 0.9):
		var p := a.lerp(b, rng.randf()) - n * rng.randf_range(0.2, 1.6)
		var y := 3.6 + 3.3 * rng.randi_range(0, maxi(int((h - 5.0) / 3.3), 0))
		var root := Vector3(p.x, y, p.y)
		var out := Vector3(n.x, 0, n.y) * rng.randf_range(0.4, 1.7)
		city._rod(root, root + out + Vector3.DOWN * rng.randf_range(-0.2, 1.4), 0.02, city.mats.rust, false)
		if rng.randf() < 0.3:
			city._rod(root + out, root + out + Vector3.DOWN * rng.randf_range(1.0, 3.0), 0.02, city.mats.pole, false)


## Fronts, cornices, parapets and roof plant.
func _dress(l: Dictionary, cut: bool) -> void:
	var p: PackedVector2Array = l.poly
	var h: float = l.h
	var ctr := box_of(p).get_center()
	var near: bool = city.near_open(ctr, 26.0)
	var style := {
		"lit": rng.randf_range(0.05, 0.4) * float(city.lived_in(ctr)) if rng.randf() < 0.8 else 0.0,
		"broken": rng.randf_range(0.03, 0.2) + 0.3 * (1.0 - float(city.lived_in(ctr))),
		"ribbon": l.mat in [city.mats.concrete, city.mats.plaster_b] and rng.randf() < 0.6,
		"ww": rng.randf_range(1.1, 1.6), "wh": rng.randf_range(1.5, 2.1), "pitch": rng.randf_range(2.6, 3.5),
		"escape": near and rng.randf() < 0.3, "burning": near and city.fires_left > 0 and rng.randf() < 0.12,
	}
	var shops := rng.randf() < 0.85
	for i in p.size():
		var a := p[i]
		var b := p[(i + 1) % p.size()]
		var length := a.distance_to(b)
		if length < 0.6:
			continue
		var n := outward(p, i)
		var mid := (a + b) * 0.5
		var look := mid + n * 1.2
		if absf(look.x) > REACH or absf(look.y) > REACH:
			continue
		var next := lot_at(look)
		var base := 0.0
		if next >= 0:
			base = lots[next].h
		else:
			base = maxf(city.height_at(look.x, look.y), 0.0)
			if base > 0.5 and base < 1.0:
				base = 0.0
		if h - base < 0.5:
			continue
		var out := Vector3(n.x, 0, n.y)
		var t := Vector3.UP.cross(out)
		var wound_side: bool = next < 0 and city.height_at(look.x, look.y) < -4.0
		if not (cut and wound_side):
			city._batch(city.m_box, l.mat, city._fxf(Vector3(length, 0.9, 0.3), Vector3(mid.x, h + 0.45, mid.y) - out * 0.15, t, out))
			city._batch(city.m_box, city.mats.concrete, city._fxf(Vector3(length + 0.2, 0.16, 0.5), Vector3(mid.x, h + 0.92, mid.y) - out * 0.12, t, out), Color.WHITE, false)
		if wound_side:
			continue
		# the backs of the outer ring are never seen
		if maxf(absf(ctr.x), absf(ctr.y)) > 176.0 and n.dot(ctr.normalized()) > 0.35:
			continue
		if h - base < 4.2 or length < 2.6:
			continue
		city._facade(Vector3(mid.x, base, mid.y), out, length, h - base, style, shops and near and base < 0.5)
		style.escape = false
	if l.size < 60.0 or not near:
		return
	for k in rng.randi_range(1, 3):
		var q := Vector2(rng.randf_range(l.box.position.x, l.box.end.x), rng.randf_range(l.box.position.y, l.box.end.y))
		if not _well_inside(q, p, 2.2):
			continue
		var at := Vector3(q.x, h, q.y)
		match rng.randi() % 5:
			0:
				Buildings.water_tower(city, at)
			1:
				city._rod(at, at + Vector3.UP * rng.randf_range(3.0, 7.0), 0.05, city.mats.pole, false)
			2:
				var tall := rng.randf_range(2.4, 3.4)
				city._batch(city.m_box, l.mat, city._bxf(Vector3(3.2, tall, 2.6), at + Vector3.UP * tall * 0.5, TURN))
				city._batch(city.m_box, city.mats.concrete, city._bxf(Vector3(3.6, 0.2, 3.0), at + Vector3.UP * (tall + 0.1), TURN))
			_:
				var turn := TURN + rng.randf() * 0.3
				city._batch(city.m_box, city.mats.metal_dark, city._bxf(Vector3(rng.randf_range(1.4, 2.6), 1.1, rng.randf_range(1.0, 2.0)), at + Vector3.UP * 0.6, turn))
				city._batch(city.m_box, city.mats.pole, city._bxf(Vector3(0.5, 0.4, 3.2), at + Vector3(1.4, 0.35, 0.6), turn), Color.WHITE, false)


func _well_inside(q: Vector2, p: PackedVector2Array, by: float) -> bool:
	if not Geometry2D.is_point_in_polygon(q, p):
		return false
	for i in p.size():
		if Geometry2D.get_closest_point_to_segment(q, p[i], p[(i + 1) % p.size()]).distance_to(q) < by:
			return false
	return true
