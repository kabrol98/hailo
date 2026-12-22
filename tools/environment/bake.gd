extends SceneTree
## Source for the expedition's linear surface tiles. Heights are in texels.
## Store the floating point relief in build/ for inspection, then derive the
## slopes, horizon occlusion and pigment at the final sampling density.
const DIR := "res://assets/environment/"
const MASTER := "res://build/environment/"
const N := 1024
const LAST := N - 1
var failed := false
var rng := RandomNumberGenerator.new()
var height := PackedFloat32Array()
var tone := PackedFloat32Array()
var mask := PackedFloat32Array()


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(MASTER))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	var args := OS.get_cmdline_user_args()
	for key in ["bark", "silt", "blade", "spray", "sand", "strata"]:
		if not args.is_empty() and not args.has(key):
			continue
		rng.seed = 71485 + key.hash()
		height.resize(N * N)
		tone.resize(N * N)
		mask.resize(N * N)
		mask.fill(0.0)
		print("Baking ", key)
		match key:
			"bark": _bark()
			"silt": _silt()
			"blade": _blade()
			"sand": _sand()
			"strata": _strata()
			"spray":
				_spray()
				continue
		_bake(key)
	if failed:
		quit(1)
	else:
		print("TILES DONE")
		quit()


func _noise(frequency: float, octaves := 4) -> Image:
	var fn := FastNoiseLite.new()
	fn.seed = rng.randi_range(0, 1000000)
	fn.frequency = frequency
	fn.fractal_octaves = octaves
	return fn.get_seamless_image(N, N, false, false, 0.12)


func _bark() -> void:
	# Deep, meandering splits in the old cambium. Smaller scales break
	# the edges into plates. Lichen grows across the grain in soft islands.
	var broad := _noise(0.007)
	var seam := _noise(0.029)
	var grain := _noise(0.135, 3)
	for y in N:
		for x in N:
			var k := y * N + x
			var a := broad.get_pixel(x, y).r - 0.5
			var b := seam.get_pixel(x, y).r - 0.5
			var c := grain.get_pixel(x, y).r - 0.5
			var u := x + a * 45 + b * 12 + c * 3
			var split := broad.get_pixel(roundi(u * 6.0) & LAST, y).r
			var fiber := seam.get_pixel(roundi(u * 5.0) & LAST, y).r - 0.5
			var chip := grain.get_pixel(roundi(u * 3.0) & LAST, y).r - 0.5
			var v := split + fiber * 0.35 + c * 0.12
			var plate := smoothstep(0.31, 0.52, v)
			var cuts := smoothstep(0.03, 0.17, absf(fiber + chip * 0.24))
			var lichen := smoothstep(0.16, 0.25, a + b * 0.47 + c * 0.37)
			height[k] = plate * 4.7 + split * 6.5 + cuts * 0.85 + chip + b * 1.6 + c * 1.3 + lichen
			tone[k] = 0.22 + plate * 0.27 + (v - 0.5) * 0.29 + cuts * 0.09 + chip * 0.19 + a * 0.31 + c * 0.31
			mask[k] = clampf(lichen * 0.75 + b * 0.48 + 0.13 + c * 0.26, 0.0, 1.0)


func _blade() -> void:
	# Whole leaf, base at V=0. Pennate threads sweep back from the midrib.
	var age := _noise(0.014)
	var grain := _noise(0.11)
	for y in N:
		var t := float(y) / N
		for x in N:
			var k := y * N + x
			var a := age.get_pixel(x, y).r - 0.5
			var b := grain.get_pixel(x, y).r - 0.5
			var r := absf(float(x) * 2 / N - 1.0)
			var wave := TAU * (t * 18 - r * 2.1 + r * r * 0.84 + a * 0.095 + (0.21 if x < N / 2 else 0.0))
			var vein := pow((1.0 + cos(wave)) * 0.5, 12.0) * (1.0 - r * 0.76)
			var spine := exp(-r * (40.0 + t * 60.0))
			height[k] = 6.2 * spine + vein * 2.4 + cos(wave) * 2.6 + sin(wave * 6 + a * 3) * 0.21 + b * 0.68
			tone[k] = 0.46 + a * 0.28 + b * 0.1 + spine * 0.64 + vein * 0.24 + cos(wave) * 0.038 + r * 0.07
			mask[k] = smoothstep(0.94, 1.0, maxf(r, t) + a * 0.12 + b * 0.04) + smoothstep(0.38, 0.5, a + b * 0.33)


func _silt() -> void:
	var lumps := _noise(0.011)
	var grit := _noise(0.13, 3)
	for k in N * N:
		var soil := lumps.get_pixel(k & LAST, k >> 10).r - 0.5
		var sand := grit.get_pixel(k & LAST, k >> 10).r - 0.5
		var dust := rng.randf() - 0.5
		height[k] = soil * 8.0 + sand * 1.6 + dust * 0.35
		tone[k] = 0.48 + soil * 0.58 + sand * 0.26 + dust * 0.08
	# Broken stone, flakes and fallen leaves. Stamp through the tile edges.
	for i in 4100:
		var leaf := i >= 3660
		var p := Vector2(rng.randf(), rng.randf()) * N
		var d := Vector2.from_angle(rng.randf() * TAU)
		var length_px := rng.randf_range(16, 75) if leaf else 3.0 + pow(rng.randf(), 4) * 21.0
		var width := length_px * (rng.randf_range(0.09, 0.26) if leaf else rng.randf_range(0.23, 0.47))
		var color := rng.randf_range(0.23, 0.84)
		var curl := rng.randf_range(-1.3, 1.3)
		for j in ceili(length_px):
			var t := j / length_px
			var w := width * pow(maxf(0.0, sin(PI * t)), 0.76 if leaf else 0.32)
			var mid := p + d * j + d.orthogonal() * curl * width * t * (1.0 - t)
			for l in range(-ceili(w), ceili(w) + 1):
				var v := absf(l) / maxf(0.01, w)
				if v > 1.0 - rng.randf() * 0.1:
					continue
				var q := mid + d.orthogonal() * l
				var k := (roundi(q.y) & LAST) * N + (roundi(q.x) & LAST)
				if leaf:
					var rib := exp(-absf(l) * 1.8)
					height[k] += 0.68 + rib * 0.58 + v * 0.38
					mask[k] = 0.4 + color * 0.7
					tone[k] = color * 0.77 + t * 0.19 + rib * 0.14 - v * 0.08
				else:
					height[k] += (1.0 - v * v) * minf(width * 0.34, 2.8)
					tone[k] = color * 0.7 + tone[k] * 0.3


func _sand() -> void:
	# A 3.8 m wind bed. Interference between nearby frequencies splits the
	# crests. A long stoss slope and a steep return catch the low sun.
	var drift := _noise(0.004, 3)
	var trim := _noise(0.017, 3)
	var flint := _noise(0.11, 3)
	for y in N:
		for x in N:
			var k := y * N + x
			var a := drift.get_pixel(x, y).r - 0.5
			var b := trim.get_pixel(x, y).r - 0.5
			var c := flint.get_pixel(x, y).r - 0.5
			var dust := rng.randf() - 0.5
			var u := float(x) / N
			var v := (y + 31.0 * a + 4.4 * b + 0.68 * c) / N
			var primary := TAU * (v * 15.0 + 0.26 * sin(TAU * u))
			var secondary := TAU * (v * 19.0 - u * 2.0 + b * 0.17)
			var r := sin(primary - 0.62 * sin(primary + 0.81))
			var t := sin(secondary - 0.58 * sin(secondary + 0.75))
			var ripple := lerpf(r, t, smoothstep(-0.19, 0.25, a + b * 0.13))
			var lee := smoothstep(-0.09, 0.13, b * 0.14 + a * 0.38 - ripple * 0.22)
			height[k] = ripple * 2.33 + a * 4.3 + b * 0.7 + c * 0.34 + dust * 0.31
			tone[k] = 0.50 + ripple * 0.07 + b * 0.039 + dust * 0.1 - lee * 0.09
			mask[k] = lee * (0.5 + c * 0.44) + 0.1 + dust * 0.2


func _strata() -> void:
	# Mineral layers, recesses between beds, and fractures that divide a
	# layer into blocks. 6 m square on a sandstone face. Wrap every index.
	var wide := _noise(0.006, 3)
	var faults := _noise(0.022, 4)
	var grit := _noise(0.115, 3)
	var bands: Array[Vector4] = []
	for i in 26:
		bands.append(Vector4(rng.randf(), rng.randf(), rng.randf_range(0.45, 1.0), rng.randf_range(0.3, 1.4)))
	for y in N:
		for x in N:
			var k := y * N + x
			var a := wide.get_pixel(x, y).r - 0.5
			var b := faults.get_pixel(x, y).r - 0.5
			var c := grit.get_pixel(x, y).r - 0.5
			var row := (y + a * 55.0 + b * 9.0 + c * 4.0) / N * bands.size()
			var stratum := bands[posmod(floori(row), bands.size())]
			var t := row - floorf(row)
			var u := (x + a * 69.0 + b * 24.0 + c * 7.0) * 6.0 / N + stratum.y * 1.4
			var joint := absf(u - roundf(u))
			var ledge := smoothstep(0.0, stratum.w * 0.24, t) * smoothstep(0.0, 0.29, 1.0-t)
			var intact := smoothstep(0.0, 0.044, joint) * 0.82 + 0.18
			var notch := smoothstep(0.0, 0.064, absf(sin(row * TAU + b * 1.4)) + a)
			var lip := smoothstep(0.0, 0.15, 1.0-t) * (1.0 - t * 0.28)
			var pit := smoothstep(0.21, 0.38, b * 0.52 + c)
			var layer := ledge * stratum.z * intact * notch
			height[k] = (7.0 * layer + stratum.y * 4.8) * lip + a * 16.0 + b * 6.0 + c * 2.45 - pit * 2.4
			tone[k] = 0.33 + a * 0.26 + b * 0.43 + c * 0.29 + layer * 0.2 + stratum.y * 0.18 - pit * 0.19
			mask[k] = stratum.x * 0.63 + a * 0.37 + b * 0.25 + c * 0.13 + 0.16


func _bake(key: String) -> void:
	var src := Image.create_from_data(N, N, false, Image.FORMAT_RF, height.to_byte_array())
	_save(src.save_exr(MASTER + key + ".exr", true))
	var out := Image.create(N, N, false, Image.FORMAT_RGBA8)
	var rays := [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP,
		Vector2i(1, 1), Vector2i(-1, 1), Vector2i(-1, -1), Vector2i(1, -1)]
	for y in N:
		for x in N:
			var k := y * N + x
			var left := height[y * N + ((x - 1) & LAST)]
			var right := height[y * N + ((x + 1) & LAST)]
			var up := height[((y - 1) & LAST) * N + x]
			var down := height[((y + 1) & LAST) * N + x]
			var h := height[k]
			var slope := Vector3(left - right, up - down, 2.0).normalized()
			var cavity := 0.0
			for d: Vector2i in rays:
				var rise := 0.0
				for step: int in [2, 6, 15, 32]:
					var neighbor := ((y + d.y * step) & LAST) * N + ((x + d.x * step) & LAST)
					rise = maxf(rise, (height[neighbor] - h) / step)
				cavity += rise / sqrt(d.length_squared() + rise * rise)
			var curvature := 4.0 * h - left - right - up - down
			var value := clampf(tone[k] + curvature * 0.055 - cavity * 0.053 + 0.08, 0.0, 1.0)
			out.set_pixel(x, y, Color(0.5 + slope.x * 0.5, 0.5 + slope.y * 0.5, value, clampf(mask[k], 0.0, 1.0)))
	_save(out.save_png(DIR + key + ".png"))


func _save(error: Error) -> void:
	if error != OK:
		push_error(error_string(error))
		failed = true


func _spray() -> void:
	# One metre-scale crown spray, not a billboard of a complete crown.
	# Fold each leaf and vary the angle along the twig. UV origin = stem.
	var img := Image.create(N, N, false, Image.FORMAT_RGBA8)
	img.fill(Color("50753e00"))
	var mid := Vector2(N * 0.5, 0)
	var tip := Vector2(N * 0.54, N * 0.77)
	_twig(img, mid, tip, 9.0)
	for i in 11:
		var root_pt := mid.lerp(tip, 0.045 + i * 0.078)
		var side := -1.0 if i % 2 else 1.0
		var end := root_pt + Vector2(side * rng.randf_range(240, 321) * (1.0 - i * 0.055), rng.randf_range(100, 196))
		_twig(img, root_pt, end, 4.2)
		var axis := root_pt.direction_to(end)
		for j in 7:
			var base := root_pt.lerp(end, 0.18 + j * 0.135)
			var angle := (0.97 - j * 0.12) * (-1 if j % 2 else 1) + rng.randf_range(-0.27, 0.27)
			var size := rng.randf_range(104, 192) * (1.0 - i * 0.02)
			var dir := axis.rotated(angle)
			var cross := dir.orthogonal()
			var width := size * rng.randf_range(0.15, 0.28)
			var bend := rng.randf_range(-0.6, 0.6)
			var leaf := Color("265944").lerp(Color("a9be55"), rng.randf() * 0.79 + i * 0.017)
			for k in ceili(size * 1.7):
				var t := k / (size * 1.7)
				var p := base + dir * size * t + cross * sin(t * PI) * width * bend
				var w := width * pow(sin(t * PI), 0.72) * (1.0 - t * 0.24)
				for l in range(-ceili(w * 1.6), ceili(w * 1.6) + 1):
					var q := Vector2i(p + cross * l / 1.6)
					if q.x < 0 or q.x >= N or q.y < 0 or q.y >= N:
						continue
					var s := l / 1.6
					var vein := 0.07 * cos(t * 52 - absf(s) * 0.32)
					var light := 0.81 + t * 0.22 + (0.12 if s > 0 else 0.0) + 0.42 * exp(-absf(s)) + vein
					img.set_pixelv(q, Color(leaf * light, 1.0))
	img.fix_alpha_edges()
	_save(img.save_png(DIR + "spray.png"))


func _twig(img: Image, a: Vector2, b: Vector2, width: float) -> void:
	var steps := ceili(a.distance_to(b) * 1.5)
	for i in steps:
		var p := a.lerp(b, float(i) / steps)
		var w := width * (1.0 - 0.76 * i / steps)
		for x in range(-ceili(w), ceili(w) + 1):
			img.set_pixelv(Vector2i(p + a.direction_to(b).orthogonal() * x), Color("625237"))
