extends SceneTree
## Offline source for the two seamless linear data maps. Run with
## godot --headless --script tools/bake_surfaces.gd, then reimport.
## RG = XZ relief, B = cavity / value, A (deck only) = exposed metal.

const N := 1024
const MASK := N - 1
var rng := RandomNumberGenerator.new()


func _init() -> void:
	rng.seed = 4501
	var turf := Image.create(N, N, false, Image.FORMAT_RGB8)
	turf.fill(Color(0.5, 0.5, 0.17))
	# Layer fallen stems and tufts. A common direction within each tuft
	# creates little fans with dark roots, a folded spine and sunlit tips.
	for i in 1550:
		var center := Vector2(rng.randf(), rng.randf()) * N
		var angle := rng.randf() * TAU
		for j in 10:
			var start := center + Vector2(rng.randfn(), rng.randfn()) * 9.0
			var dir := Vector2.from_angle(angle + rng.randfn() * 0.92)
			var length_px := rng.randf_range(26.0, 90.0)
			var bend := rng.randf_range(-0.52, 0.52)
			var width := rng.randf_range(1.4, 4.6)
			var value := rng.randf_range(0.38, 0.93)
			for s in int(length_px):
				var t := s / length_px
				var point := start + (dir + dir.orthogonal() * bend * t) * s
				var side := (dir.orthogonal() - dir * bend * 2.0 * t).normalized()
				var w := width * (1.0 - t * t)
				for k in range(-ceili(w), ceili(w) + 1):
					var p := point + side * k
					var f := clampf(k / maxf(w, 0.5), -1.0, 1.0)
					var slope := side * (f * 0.34 - signf(f) * 0.12)
					var tone := value * (0.52 + t * 0.65) - absf(f) * 0.08
					turf.set_pixel(roundi(p.x) & MASK, roundi(p.y) & MASK, Color(0.5 + slope.x, 0.5 + slope.y, tone))
	var deck := _deck()
	var err := turf.save_png("res://assets/surfaces/thatch.png")
	if err == OK:
		err = deck.save_png("res://assets/surfaces/deck.png")
	print("Surface bake ", error_string(err))
	quit(err)


## A two-metre plate. Recessed rail, inset corner locks, milled edges,
## grit and scoring are baked once so distant detail filters out with mipmaps.
func _deck() -> Image:
	var h := Image.create(N, N, false, Image.FORMAT_RF)
	var img := Image.create(N, N, false, Image.FORMAT_RGBA8)
	var noise := FastNoiseLite.new()
	noise.frequency = 0.037
	noise.fractal_octaves = 4
	var pits := noise.get_seamless_image(N, N)
	for y in N:
		for x in N:
			var a := minf(x, MASK - x)
			var b := minf(y, MASK - y)
			var d := minf(minf(a, b), (a + b - 26.0) * 0.707)
			var grit := rng.randf() - 0.5
			var wear := pits.get_pixel(x, y).r
			var edge := d + (wear - 0.5) * 5.0 + grit
			var face := smoothstep(2.0, 9.0, edge)
			var steel := 1.0 - smoothstep(19.0, 22.0, d)
			var rail := 1.0 - smoothstep(0.0, 2.5, absf(d - 20.0))
			var z := face * 5.0 - rail * 1.6
			var lum := 0.12 + face * 0.39 - rail * 0.29
			if a < 85 and b < 85:
				var r := Vector2(a - 48, b - 48)
				var rad := r.length()
				var rim := smoothstep(15, 19, rad)
				var head := 1.0 - smoothstep(10, 13, rad)
				var socket := 1.0 - smoothstep(4, 5, maxf(absf(r.x), absf(r.x * 0.5) + absf(r.y * 0.866)))
				z += (rim - 1.0) * 5.0 + head * 3.8 - socket * 3.0
				lum += (rim - 1.0) * 0.39 + head * 0.49 - socket * 0.47
				steel = maxf(steel, 1.0 - rim)
			# Twin grip slots at opposing ends.
			var slot := Vector2(maxf(0, 434 - a), absf(b - 54) - 5).length()
			var recess := 1.0 - smoothstep(2.0, 6.0, slot)
			z -= recess * 3.0
			lum -= recess * 0.32
			var pit := maxf(0, wear + grit * 0.28 - 0.74)
			h.set_pixel(x, y, Color(z + grit * 0.22 - pit * 5.0, 0, 0))
			img.set_pixel(x, y, Color(0, 0, lum + grit * 0.085 + (wear - 0.5) * 0.25 - pit, steel))
	for i in 620:
		var start := Vector2(rng.randf(), rng.randf()) * N
		var dir := Vector2.from_angle(rng.randfn() * 0.3 + (PI / 2 if i % 3 == 0 else 0.0))
		var length_px := rng.randi_range(8, 160)
		for j in length_px:
			var p := start + dir * j
			var x := roundi(p.x) & MASK
			var y := roundi(p.y) & MASK
			var c := img.get_pixel(x, y)
			var scratch := sin(PI * j / length_px) * rng.randf()
			c.b += scratch * 0.36
			c.a = maxf(c.a, scratch)
			img.set_pixel(x, y, c)
			h.set_pixel(x, y, Color(h.get_pixel(x, y).r - scratch, 0, 0))
	for y in N:
		for x in N:
			var c := img.get_pixel(x, y)
			var dx := h.get_pixel((x - 1) & MASK, y).r - h.get_pixel((x + 1) & MASK, y).r
			var dz := h.get_pixel(x, (y - 1) & MASK).r - h.get_pixel(x, (y + 1) & MASK).r
			var n := Vector3(dx, 2.0, dz).normalized()
			c.r = n.x * 0.5 + 0.5
			c.g = n.z * 0.5 + 0.5
			img.set_pixel(x, y, c)
	return img
