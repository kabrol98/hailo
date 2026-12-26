extends RefCounted
## City blocks, facades and rooftop details.

const City = preload("res://scripts/levels/city/district.gd")


static func build_blocks(city: City) -> void:
	var regions: Array = []
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			regions.append([city._rect_signed(sx, sz, City.RC + City.ROAD + City.WALK, City.FAR, City.RC + City.ROAD + City.WALK, City.FAR), sx, sz, true])
		regions.append([city._rect_signed(1.0, sx, -14, 14, City.EDGE, City.FAR).abs(), 0.0, sx, false])
		regions.append([city._rect_signed(sx, 1.0, City.EDGE, City.FAR, -14, 14).abs(), sx, 0.0, false])
	city.solid_rects.append(City.RUIN)
	var new_lots: Array = []
	for reg in regions:
		var r: Rect2 = reg[0]
		var xs := cuts(city, r.position.x, r.end.x, reg[1], reg[3])
		var zs := cuts(city, r.position.y, r.end.y, reg[2], reg[3])
		for i in xs.size() - 1:
			for k in zs.size() - 1:
				var lot := Rect2(xs[i], zs[k], xs[i + 1] - xs[i], zs[k + 1] - zs[k])
				if lot.intersects(City.RUIN):
					continue
				new_lots.append(lot)
				city.solid_rects.append(lot)
	for lot in new_lots:
		var near: bool = (lot as Rect2).intersects(Rect2(-61, -61, 122, 122))
		var d := maxf(absf(lot.get_center().x), absf(lot.get_center().y))
		var h := city.rng.randf_range(12.0, 26.0) if d < 70.0 else city.rng.randf_range(18.0, 46.0)
		if lot.has_point(Vector2(City.EDGE + 1.0, -3.0)):
			h = maxf(h, 21.0)   # the tower the pod's spine went into
		city._building(lot, h, city.facade_mats[city.rng.randi() % city.facade_mats.size()], near)


## Cut points from `a` to `b`. Lots start at the end nearest the centre; the
## corner blocks' first lot is always 16 m so the collapsed one fits.
static func cuts(city: City, a: float, b: float, sgn: float, corner: bool) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	if sgn < 0.0:
		# build from b down to a
		var v := b
		out.append(v)
		var first := true
		while v - a > 0.5:
			var w := 16.0 if (first and corner) else city.rng.randf_range(10.0, 17.0)
			first = false
			v = maxf(v - w, a)
			if v - a < 7.0:
				v = a
			out.append(v)
		out.reverse()
		return out
	var u := a
	out.append(u)
	var first2 := true
	while b - u > 0.5:
		var w2 := 16.0 if (first2 and corner and sgn > 0.0) else city.rng.randf_range(10.0, 17.0)
		first2 = false
		u = minf(u + w2, b)
		if b - u < 7.0:
			u = b
		out.append(u)
	return out


## One city building: a box with a parapet, cornices, a window grid and shop
## fronts on the walls that face a street; some get a setback top, a fire
## escape or a burning floor.
static func building(city: City, r: Rect2, h: float, mat: Material, collide: bool) -> void:
	var ctr := r.get_center()
	var size := Vector3(r.size.x, h, r.size.y)
	var pos := Vector3(ctr.x, h * 0.5 - 0.3, ctr.y)
	if collide:
		city._box(size + Vector3(0, 0.6, 0), pos, mat)
	else:
		city._batch(city.m_box, mat, city._bxf(size + Vector3(0, 0.6, 0), pos))
	var top := h
	var near := city._near_lot(ctr)
	# parapet and coping
	var pt := 0.3
	for e in [[Vector3(r.size.x, 0.9, pt), Vector3(ctr.x, top + 0.45, r.position.y + pt * 0.5)], [Vector3(r.size.x, 0.9, pt), Vector3(ctr.x, top + 0.45, r.end.y - pt * 0.5)],
			[Vector3(pt, 0.9, r.size.y), Vector3(r.position.x + pt * 0.5, top + 0.45, ctr.y)], [Vector3(pt, 0.9, r.size.y), Vector3(r.end.x - pt * 0.5, top + 0.45, ctr.y)]]:
		city._batch(city.m_box, mat, city._bxf(e[0], e[1]))
	city._batch(city.m_box, city.mats.concrete, city._bxf(Vector3(r.size.x + 0.5, 0.3, r.size.y + 0.5), Vector3(ctr.x, top + 0.1, ctr.y)))
	# a setback storey or plant room on the taller ones
	if h > 22.0 and city.rng.randf() < 0.55 and r.size.x > 9.0 and r.size.y > 9.0:
		var inset := city.rng.randf_range(1.8, 3.0)
		var sh := city.rng.randf_range(3.5, 9.0)
		city._batch(city.m_box, mat if city.rng.randf() < 0.6 else city.mats.concrete, city._bxf(Vector3(r.size.x - inset * 2, sh, r.size.y - inset * 2), Vector3(ctr.x, top + sh * 0.5, ctr.y)))
		city._batch(city.m_box, city.mats.concrete, city._bxf(Vector3(r.size.x - inset * 2 + 0.4, 0.25, r.size.y - inset * 2 + 0.4), Vector3(ctr.x, top + sh, ctr.y)))
	# roof clutter
	if near:
		for i in city.rng.randi_range(1, 3):
			var rp := Vector3(city.rng.randf_range(r.position.x + 2, r.end.x - 2), top, city.rng.randf_range(r.position.y + 2, r.end.y - 2))
			city._batch(city.m_box, city.mats.metal_dark, city._bxf(Vector3(city.rng.randf_range(1.2, 2.4), 1.1, city.rng.randf_range(1.0, 2.0)), rp + Vector3.UP * 0.55, city.rng.randf() * 0.3))
		if city.rng.randf() < 0.3:
			water_tower(city, Vector3(city.rng.randf_range(r.position.x + 3, r.end.x - 3), top, city.rng.randf_range(r.position.y + 3, r.end.y - 3)))
		if city.rng.randf() < 0.3:
			var ap := Vector3(city.rng.randf_range(r.position.x + 1, r.end.x - 1), top, city.rng.randf_range(r.position.y + 1, r.end.y - 1))
			city._rod(ap, ap + Vector3.UP * city.rng.randf_range(4.0, 8.0), 0.05, city.mats.pole, false)
	var style := {
		"lit": city.rng.randf_range(0.05, 0.4) if city.rng.randf() < 0.8 else 0.0,
		"broken": city.rng.randf_range(0.02, 0.2),
		"ribbon": (mat == city.mats.concrete or mat == city.mats.plaster_b) and city.rng.randf() < 0.6,
		"ww": city.rng.randf_range(1.1, 1.6), "wh": city.rng.randf_range(1.5, 2.1), "pitch": city.rng.randf_range(2.6, 3.5),
		"escape": near and city.rng.randf() < 0.3,
		"burning": near and city.fires_left > 0 and city.rng.randf() < 0.25 and collide,
	}
	var shops := city.rng.randf() < 0.85
	for f in [[Vector3(1, 0, 0), r.end.x, r.size.y, ctr.y], [Vector3(-1, 0, 0), r.position.x, r.size.y, ctr.y],
			[Vector3(0, 0, 1), r.end.y, r.size.x, ctr.x], [Vector3(0, 0, -1), r.position.y, r.size.x, ctr.x]]:
		var n: Vector3 = f[0]
		var plane: float = f[1]
		var length: float = f[2]
		var mid: float = f[3]
		var fc := Vector3(plane, 0, mid) if n.x != 0.0 else Vector3(mid, 0, plane)
		if city._covered(Vector2(fc.x, fc.z) + Vector2(n.x, n.z) * 1.0):
			continue
		# far walls facing away from the district are never seen
		if city._unseen_wall(fc, n):
			continue
		city._facade(fc, n, length, h, style, shops and near)
		style.escape = false


## Windows (glass, broken, boarded, lit at night) and shop fronts on one wall.
## `fc` is the wall's centre at ground level, `n` its outward normal.
static func facade(city: City, fc: Vector3, n: Vector3, length: float, h: float, style: Dictionary, shops: bool) -> void:
	var t := Vector3.UP.cross(n)
	var gf := 4.4
	var fh := 3.3
	var floors := int((h - gf - 0.6) / fh)
	var lit_p: float = style.lit
	var broken_p: float = style.broken
	var ww: float = style.ww
	var wh: float = style.wh
	# string course over the shop floor and a cornice under the parapet
	city._batch(city.m_box, city.mats.concrete, city._fxf(Vector3(length + 0.2, 0.3, 0.3), fc + Vector3.UP * (gf - 0.1) + n * 0.15, t, n))
	city._batch(city.m_box, city.mats.concrete, city._fxf(Vector3(length + 0.4, 0.45, 0.45), fc + Vector3.UP * (h - 0.35) + n * 0.22, t, n))
	# one burning floor, smoke pouring out of it
	var fire_f := -1
	var fire_c := -1
	if style.burning and floors >= 2 and fc.dot(n) < 0.0:
		style.burning = false
		city.fires_left -= 1
		fire_f = city.rng.randi_range(1, mini(floors - 1, 3))
	if style.ribbon:
		for f in floors:
			var y := gf + fh * f + 1.5
			var c := fc + Vector3.UP * y
			city._batch(city.m_box, city.mats.window, city._fxf(Vector3(length - 1.2, 1.55, 0.04), c + n * 0.02, t, n), Color(1, 1, 1), false)
			var segs := int((length - 1.2) / 1.5)
			for k in segs + 1:
				var u := -(length - 1.2) * 0.5 + k * (length - 1.2) / segs
				city._batch(city.m_box, city.mats.metal_dark, city._fxf(Vector3(0.08, 1.55, 0.08), c + t * u + n * 0.05, t, n), Color(1, 1, 1), false)
			city._batch(city.m_box, city.mats.metal_dark, city._fxf(Vector3(length - 1.0, 0.1, 0.12), c + Vector3.DOWN * 0.8 + n * 0.06, t, n), Color(1, 1, 1), false)
			for k in segs:
				var u := -(length - 1.2) * 0.5 + (k + 0.5) * (length - 1.2) / segs
				var roll := city.rng.randf()
				if f == fire_f and absf(u) < 3.0:
					city._batch(city.m_box, city.mats.fire_glow, city._fxf(Vector3((length - 1.2) / segs - 0.1, 1.45, 0.02), c + t * u + n * 0.04, t, n), Color(1, 1, 1), false)
				elif roll < broken_p:
					city._batch(city.m_box, city.mats.hole, city._fxf(Vector3((length - 1.2) / segs - 0.1, 1.45, 0.02), c + t * u + n * 0.035, t, n), Color(1, 1, 1), false)
				elif roll < broken_p + lit_p:
					city._batch(city.m_box, city.mats.lit, city._fxf(Vector3((length - 1.2) / segs - 0.1, 1.45, 0.02), c + t * u + n * 0.04, t, n), window_color(city), false, "lamp_bulb")
			if f == fire_f:
				city._soot(c,n,5.116,1.45)
				burn(city, c, n, t)
	else:
		var cols := maxi(1, int((length - 2.0) / float(style.pitch)))
		var step := (length - 2.0) / cols
		fire_c = city.rng.randi_range(0, cols - 1)
		for i in cols:
			var u := -length * 0.5 + 1.0 + step * (i + 0.5)
			var base := fc + t * u
			for f in floors:
				var y := gf + fh * f + 1.45
				var p := base + Vector3.UP * y
				var roll := city.rng.randf()
				var on_fire := f == fire_f and absi(i - fire_c) <= 1
				if on_fire:
					city._batch(city.m_box, city.mats.fire_glow, city._fxf(Vector3(ww, wh, 0.04), p + n * 0.02, t, n), Color(1, 1, 1), false)
					city._soot(p, n, ww, wh)
				elif roll < broken_p:
					city._batch(city.m_box, city.mats.hole, city._fxf(Vector3(ww, wh, 0.04), p + n * 0.02, t, n), Color(1, 1, 1), false)
				elif roll < broken_p + 0.04:
					city._batch(city.m_box, city.mats.wood, city._fxf(Vector3(ww + 0.05, wh + 0.05, 0.05), p + n * 0.03, t, n), Color(1, 1, 1), false)
				else:
					city._batch(city.m_box, city.mats.window, city._fxf(Vector3(ww, wh, 0.04), p + n * 0.02, t, n), Color(1, 1, 1), false)
					if city.rng.randf() < lit_p:
						city._batch(city.m_box, city.mats.lit, city._fxf(Vector3(ww - 0.06, wh - 0.06, 0.02), p + n * 0.045, t, n), window_color(city), false, "lamp_bulb")
				city._batch(city.m_box, city.mats.concrete, city._fxf(Vector3(ww + 0.4, 0.14, 0.24), p + Vector3.DOWN * (wh * 0.5 + 0.07) + n * 0.08, t, n), Color(1, 1, 1), false)
				city._batch(city.m_box, city.mats.concrete, city._fxf(Vector3(ww + 0.3, 0.2, 0.16), p + Vector3.UP * (wh * 0.5 + 0.1) + n * 0.06, t, n), Color(1, 1, 1), false)
				if on_fire and i == fire_c:
					burn(city, p, n, t)
		# fire escape zig-zagging down between two window columns
		if style.escape and cols >= 3 and floors >= 2:
			var u0 := -length * 0.5 + 1.0 + step * (cols / 2)
			for f in floors:
				var py := gf + fh * f + 0.0
				var pc := fc + t * u0 + Vector3.UP * py + n * 0.7
				city._batch(city.m_box, city.mats.metal_dark, city._fxf(Vector3(step + 1.2, 0.08, 1.3), pc, t, n))
				city._rod(pc + n * 0.62 - t * (step * 0.5 + 0.6), pc + n * 0.62 + t * (step * 0.5 + 0.6), 0.025, city.mats.metal_dark, false)
				city._rod(pc + n * 0.62 + Vector3.UP * 0.95 - t * (step * 0.5 + 0.6), pc + n * 0.62 + Vector3.UP * 0.95 + t * (step * 0.5 + 0.6), 0.025, city.mats.metal_dark, false)
				for k in 4:
					var rp := pc + n * 0.62 + t * (-(step * 0.5 + 0.6) + k * (step + 1.2) / 3.0)
					city._rod(rp, rp + Vector3.UP * 0.95, 0.02, city.mats.metal_dark, false)
				if f > 0:
					var sgn := 1.0 if f % 2 == 0 else -1.0
					city._rod(pc + n * 0.3 + t * sgn * step * 0.45, pc + n * 0.3 - t * sgn * step * 0.45 + Vector3.DOWN * fh, 0.04, city.mats.metal_dark)
	if not shops:
		return
	# ground floor: shop windows and rusty shutters under a sign band
	var sc: Color = [Color(0.5, 0.1, 0.08), Color(0.1, 0.2, 0.35), Color(0.12, 0.28, 0.16), Color(0.55, 0.45, 0.12), Color(0.2, 0.2, 0.22), Color(0.6, 0.6, 0.58)][city.rng.randi() % 6]
	var street_facing := city._street_front(fc,n)
	if street_facing:
		# Hash only the address. Rebuilding a neighbouring block cannot
		# move the pipe or repaint this shop's lettering.
		var address := hash(Vector3i((fc + n*0.5)*8.0))
		sc.a = float(address % 16)/15.0
		city._batch(city.m_box, city.mats.shop, city._fxf(Vector3(length - 0.8, 0.75, 0.14), fc + Vector3.UP * 3.65 + n * 0.07, t, n), sc)
		if length > 6.0:
			downpipe(city, fc + t * (length*0.5 - 0.453)*(1 if address%2 else -1),n,t,h,address)
	var awning := city.rng.randf() < 0.45
	var ac: Color = [Color(0.55, 0.1, 0.08), Color(0.12, 0.3, 0.2), Color(0.2, 0.25, 0.45), Color(0.65, 0.55, 0.3)][city.rng.randi() % 4]
	var shop_cols := maxi(1, int((length - 1.0) / 3.4))
	var sstep := (length - 1.0) / shop_cols
	for i in shop_cols:
		var u := -length * 0.5 + 0.5 + sstep * (i + 0.5)
		var p := fc + t * u
		# Retain all the lot's draws, including shops where the
		# campaign sets a bespoke interior against the same wall.
		var shutter := city.rng.randf() < 0.45
		var broken := not shutter and city.rng.randf() < 0.3
		if not street_facing:
			continue
		if shutter:
			city._batch(city.m_box, city.mats.shutter, city._fxf(Vector3(sstep - 0.6, 2.9, 0.1), p + Vector3.UP * 1.6 + n * 0.05, t, n))
		else:
			var gm: Material = city.mats.hole if broken else city.mats.window
			city._batch(city.m_box, gm, city._fxf(Vector3(sstep - 0.7, 2.5, 0.04), p + Vector3.UP * 1.65 + n * 0.02, t, n), Color(1, 1, 1), false)
			city._batch(city.m_box, city.mats.metal_dark, city._fxf(Vector3(sstep - 0.5, 0.12, 0.12), p + Vector3.UP * 2.95 + n * 0.06, t, n), Color(1, 1, 1), false)
			if awning:
				var ab := Basis(t, Vector3.UP, n) * Basis(Vector3.RIGHT, 0.35)
				city._batch(city.m_box, city.mats.fabric, Transform3D(ab * Basis.from_scale(Vector3(sstep - 0.4, 0.04, 1.5)), p + Vector3.UP * 3.0 + n * 0.75), ac)
	if not street_facing:
		return
	# a pillar between each shop
	for i in shop_cols + 1:
		var u := -length * 0.5 + 0.5 + sstep * i
		city._batch(city.m_box, city.mats.concrete, city._fxf(Vector3(0.45, 3.3, 0.18), fc + t * u + Vector3.UP * 1.65 + n * 0.09, t, n), Color(1, 1, 1), false)


static func downpipe(city: City, corner: Vector3, n: Vector3, t: Vector3, h: float, address: int) -> void:
	var mat: Material = city.mats.pole if address%5 < 3 else city.mats.metal_dark
	var p := corner + n*0.276
	var top := p+Vector3.UP*(h-0.332)
	city._rod(p+Vector3.UP*0.317,top,0.077,mat,false)
	city._rod(p+Vector3.UP*0.171,p+Vector3.UP*1.092,0.122,city.mats.metal_dark,false)
	city._batch(city.m_box,mat,city._fxf(Vector3(0.273,0.387,0.257),top+Vector3.DOWN*0.361,t,n),Color.WHITE,false)
	for i in range(1,ceili(h),4):
		city._batch(city.m_box,mat,city._fxf(Vector3(0.202,0.071,0.366),corner+Vector3.UP*i+n*0.186,t,n),Color.WHITE,false)


static func window_color(city: City) -> Color:
	var c: Color = [Color(1.0, 0.7, 0.4), Color(1.0, 0.8, 0.52), Color(0.65, 0.75, 1.0), Color(1.0, 0.6, 0.32), Color(1.0, 0.75, 0.45)][city.rng.randi() % 5]
	return c * city.rng.randf_range(0.45, 1.0)


## Scorch a tapering plume into the wall above a burning window.
static func soot(city: City, p: Vector3, normal: Vector3, w: float, h: float) -> void:
	var xf := city._fxf(Vector3(w*1.673, h*2.86, 1.0), p+Vector3.UP*h*1.52 + normal*0.024, Vector3.UP.cross(normal), normal)
	city._batch(city.m_quad,city.mats.plume,xf,Color.WHITE,false)


static func burn(city: City, p: Vector3, n: Vector3, _t: Vector3) -> void:
	city._wreck_fire(p + n * 0.8 + Vector3.DOWN * 0.4)


static func water_tower(city: City, p: Vector3) -> void:
	for k in 4:
		var a := TAU * k / 4.0 + 0.4
		city._rod(p + Vector3(sin(a), 0, cos(a)) * 1.3, p + Vector3(sin(a), 0, cos(a)) * 1.2 + Vector3.UP * 3.0, 0.08, city.mats.pole)
	city._batch(city.m_cyl, city.mats.wood, Transform3D(Basis.from_scale(Vector3(1.6, 3.0, 1.6)), p + Vector3.UP * 4.5))
	city._batch(city.m_cone, city.mats.metal_dark, Transform3D(Basis.from_scale(Vector3(1.75, 1.0, 1.75)), p + Vector3.UP * 6.5))
