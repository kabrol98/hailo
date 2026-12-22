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
	for key in ["bark", "silt", "blade", "spray", "sand", "strata", "snow", "brine", "fir", "binder", "spall", "signs", "scutes", "cuticle", "froth", "tracks"]:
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
			"snow": _snow()
			"brine": _brine()
			"binder": _binder()
			"spall": _spall()
			"scutes": _scutes()
			"cuticle": _cuticle()
			"froth": _froth()
			"tracks":
				var tracks := preload("res://tools/environment/tracks.gd").new().build()
				_save(tracks.save_png(DIR + "tracks.png"))
				continue
			"signs":
				var signs := preload("res://tools/environment/lettering.gd").new().build()
				_save(signs.save_png(DIR + "signs.png"))
				continue
			"fir":
				_fir()
				continue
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


func _snow() -> void:
	# Carve sharp lips on the windward side of long tongues of packed
	# snow. Crosswind grains and the brittle edge survive a close look.
	var wind := _noise(0.0053)
	var dust := _noise(0.055, 3)
	var crystal := _noise(0.224, 2)
	for y in N:
		for x in N:
			var k := y * N + x
			var a := wind.get_pixel(x, y).r - 0.5
			var b := dust.get_pixel(x, y).r - 0.5
			var c := crystal.get_pixel(x, y).r - 0.5
			var v := y + a * 16.0 + b * 2.3
			var bank := wind.get_pixel(x, roundi(v * 7.0) & LAST).r
			var grain := dust.get_pixel(x, roundi(v * 3.0) & LAST).r
			var flute := bank + grain * 0.21 + a * 0.32
			var cornice := smoothstep(0.54, 0.69, flute) - smoothstep(0.688, 0.74, flute) * 0.65
			var glass := smoothstep(0.29, 0.62, 0.56 - a + (bank - 0.5) * 0.53)
			var frost := c * (0.57 + glass * 0.51) + (rng.randf() - 0.5) * 0.31
			height[k] = a * 6.2 + cornice * 1.21 + flute * 2.9 + grain * 0.55 + frost * 0.68
			tone[k] = 0.474 + a * 0.23 + frost * 0.18 + (grain - 0.5) * 0.12 + cornice * 0.071
			mask[k] = clampf(glass + b * 0.18 - cornice * 0.33 + c * 0.09, 0, 1)


func _brine() -> void:
	# A ten-metre pressure sheet. Staggered fractures fork at acute angles
	# and trail off in tiny chips. Trapped air collects in chains of lenses.
	var depth := _noise(0.006)
	var inclusion := _noise(0.049, 3)
	for y in N:
		for x in N:
			var k := y * N + x
			var a := depth.get_pixel(x,y).r - 0.5
			var b := inclusion.get_pixel(x,y).r - 0.5
			height[k] = a * 1.76 + b * 0.24
			tone[k] = 0.245 + a * 0.24 + b * 0.12
			mask[k] = 0.0
	for i in 48:
		var center := Vector2(rng.randf(), rng.randf()) * N
		var drift := Vector2.from_angle(rng.randf() * TAU)
		for j in rng.randi_range(12, 32):
			var p := center + drift * j * 2.5 + Vector2(rng.randfn(), rng.randfn()) * 7.7
			var r := rng.randf_range(1.28, 4.9)
			var light := rng.randf_range(0.27, 0.66)
			for y in range(-6, 7):
				for x in range(-6, 7):
					var q := p.floor() + Vector2(x,y)
					var d := (q - p).length() / r
					if d > 1.0:
						continue
					var k := (int(q.y) & LAST) * N + (int(q.x) & LAST)
					var rim := smoothstep(0.47,0.8,d)
					tone[k] += (0.28 + rim * 0.41) * light
					mask[k] = maxf(mask[k], light * (0.78 + rim * 0.22))
	for i in 9:
		var start := Vector2(rng.randf(), rng.randf()) * N
		var vector := Vector2.from_angle(rng.randf() * TAU)
		_fracture(start, vector, rng.randf_range(398, 1160), rng.randf_range(1.18, 2.7), 2)


func _fracture(start: Vector2, dir: Vector2, length_px: float, width: float, forks: int) -> void:
	var p := start
	var distance := 0.0
	var kinks := 0
	while distance < length_px:
		var step := rng.randf_range(9.0, 46.0)
		dir = dir.rotated(rng.randf_range(-0.43,0.43))
		var side := dir.orthogonal()
		if forks > 0 and kinks > 0 and kinks % 5 == 0:
			var angle := (1 if rng.randf() < 0.5 else -1) * rng.randf_range(0.48, 1.29)
			_fracture(p, dir.rotated(angle), length_px * rng.randf_range(0.14,0.39), width * 0.56, forks - 1)
		for i in ceili(step * 1.5):
			var root_px := p + dir * i / 1.5
			var fade := 1.0 - smoothstep(0.57,1.0,(distance + i / 1.5) / length_px)
			var w := width * (0.34 + fade * 0.6) * rng.randf_range(0.77,1.33)
			for j in range(-9, 10):
				var at := root_px + side * j * 0.62
				var k := (roundi(at.y) & LAST) * N + (roundi(at.x) & LAST)
				var d := absf(j * 0.62) / maxf(0.31, w)
				var core := 1.0 - smoothstep(0.0, 1.0, d)
				var splinter := exp(-d) * rng.randf_range(0.4, 0.93)
				var fracture := maxf(core * 0.91, splinter) * fade
				mask[k] = maxf(mask[k], fracture)
				height[k] = lerpf(height[k], -0.73 - width * 0.32, fracture)
				tone[k] = maxf(tone[k], 0.17 + 0.81 * sqrt(fracture))
		p += dir * step
		distance += step
		kinks += 1


## Hot mix. The 1.8 m tile holds 2-22 mm chips in the binder. Alpha
## records exposed stone for the roughness and wetness passes.
func _binder() -> void:
	var wear := _noise(0.012)
	for y in N:
		for x in N:
			var k := y * N + x
			var p := wear.get_pixel(x,y).r
			var h := rng.randf() * 0.41 + p * 0.56
			height[k] = h
			tone[k] = 0.19 + h * 0.26 + 0.091 * rng.randf()
	for i in 55600:
		var center := Vector2(rng.randf() * N, rng.randf() * N)
		var radius: float = 0.73 + pow(rng.randf(), 3.3) * 5.92
		var axis := Vector2.from_angle(rng.randf() * PI)
		var squash := rng.randf_range(0.74, 1.96)
		var peak := rng.randf_range(0.63, 1.71)
		var value := rng.randf_range(0.348,0.811)
		var slope := rng.randf_range(-0.37, 0.37)
		var half_size := ceili(radius + 1.0)
		for y in range(-half_size,half_size+1):
			for x in range(-half_size,half_size+1):
				var p := center.floor() + Vector2(x,y)
				var v := (p-center) / radius
				var u := axis.dot(v)
				var w := axis.cross(v) * squash
				var r := maxf(maxf(absf(u),absf(w)),(absf(u+w) + 0.034) * 0.794)
				if r > 1.07:
					continue
				var k := (int(p.y) & LAST) * N + (int(p.x) & LAST)
				var light := clampf(1.0 + u * slope, 0.67, 1.13)
				var core := 1.0 - smoothstep(0.37,1.07,r)
				var h := (peak * light + rng.randf_range(-0.09,0.09)) * core
				if h > height[k]:
					height[k] = h
					tone[k] = lerpf(tone[k], value * light, core)
					mask[k] = maxf(mask[k],core)


## A much longer tile of settled joints and crumbling edges, also sampled
## on the cast concrete. Save the fracture depths for the asphalt patch.
func _spall() -> void:
	var grain := _noise(0.079, 3)
	var wear := _noise(0.009, 6)
	for y in N:
		for x in N:
			var k := y * N + x
			var sand := grain.get_pixel(x,y).r
			var slab := wear.get_pixel(x,y).r
			var erosion := smoothstep(0.596,0.854,slab + 0.29 * (sand - 0.5))
			height[k] = 0.43 * sand + slab * 1.4 + 0.18 * rng.randf() - erosion * 1.67
			tone[k] = 0.273 + sand * 0.16 + slab * 0.176 - 0.24 * erosion
	for i in 7:
		var p := Vector2(rng.randf() * N, rng.randf() * N)
		var axis := Vector2.from_angle(rng.randf() * TAU)
		_fracture(p, axis, rng.randf_range(141, 727), rng.randf_range(0.916, 1.97), 1)
	for k in tone.size():
		var d := mask[k]
		tone[k] = lerpf(tone[k], 0.18, smoothstep(0.028, 0.26, d))
		height[k] -= 0.893 * d


# A tile of 63 overlapping bony shields. Draw the rolled lip separately
# from the recessed wet seam. Vary each row's bend and branching wax lines.
func _scutes() -> void:
	var tide := _noise(0.008,4)
	var coral := _noise(0.023,4)
	var scratch := _noise(0.133,3)
	var staggering := [0.03,0.53,0.94,0.26,0.81,0.47,0.74]
	for y in N:
		for x in N:
			var k := y * N+x
			var a := tide.get_pixel(x,y).r-0.5
			var b := coral.get_pixel(x,y).r-0.5
			var c := scratch.get_pixel(x,y).r-0.5
			var s := (x+0.5)*7.0/N + a*0.126 + b*0.038 + 0.068*sin(TAU*y*2.0/N)
			var phase: float = staggering[posmod(floori(s),7)]
			var u := (s-floorf(s))*2.0-1.0
			var rib := sqrt(u*u+0.01)
			var t := (y+0.5)*9.0/N + phase + a*0.136 + b*0.047 + c*0.013
			t += 0.484*pow(rib,1.12) + 0.024*sin(8.0*u+phase*TAU)
			var v := t-floorf(t)
			var edge := (1.0-absf(u))*0.668
			var gap := minf(edge,minf(v,1.0-v))
			var cover := smoothstep(0.005,0.064,gap)
			var lip := smoothstep(0.836,0.975,v)
			var crest := (1.0-smoothstep(0.011,0.306,absf(u+0.136*a))) * smoothstep(0.04,0.56,v)
			var wing := v + (0.471-v*0.257)*rib - 0.084*u*u + 0.068*b
			var flutes := cos(TAU*(wing*6.9 + phase))
			var grain := cos(TAU*(wing*18.0 + 0.172*sin(11.0*u) + 0.416*b))
			var scale := sin(floorf(t)*TAU*4.0/9.0 + phase*TAU)
			var body := (3.68 + v*4.86 + lip*1.41 + 4.655*crest - 2.14*u*u) * cover
			height[k] = body + (flutes*0.546 + grain*0.126)*cover*(1.0-crest) + a*2.27 + 1.022*b + 0.415*c
			tone[k] = 0.119 + cover*(0.181 + 0.198*lip + 0.218*crest + 0.046*scale + 0.041*flutes)
			tone[k] += v*0.073 + 0.245*a + 0.15*b + 0.104*c
			mask[k] = 1.0 - smoothstep(0.002,0.043,gap)


# Fine pearlescent ribbons and pore mouths run with the grain. Their
# alignment follows the limb on a pod and the ship's length on the deck.
func _cuticle() -> void:
	var sweep := _noise(0.006,4)
	var rough := _noise(0.039,4)
	var pits := _noise(0.093,3)
	for y in N:
		for x in N:
			var k := y * N+x
			var a := sweep.get_pixel(x,y).r-0.5
			var b := rough.get_pixel(x,y).r-0.5
			var c := pits.get_pixel(x,y).r-0.5
			var f := x*1.0/N + a*0.046 + 0.006*b
			var rib := sin(TAU*(f*36.0 + 0.406*sin(TAU*y*3.0/N)))
			var grain := sin(TAU*(f*133.0 + a*1.568 + 0.489*b))
			var hollow := smoothstep(0.254,0.389,c+0.287*b)
			var welt := smoothstep(0.131,0.226,c+0.287*b)*(1.0-hollow)
			var noise := rng.randf()-0.5
			height[k] = a*1.573 + b*0.892 + rib*0.324 + grain*0.141 + noise*0.09 - hollow*1.221 + welt*0.175
			tone[k] = 0.406 + a*0.37 + b*0.314 + rib*0.061 + grain*0.033 + noise*0.072 - hollow*0.23
			mask[k] = clampf(0.359 + grain*0.244 + b*0.46 + welt*0.351 - hollow,0.0,1.0)


# Lenses in the viscous liquid near the heart. The smallest ones grow in
# strings along the surface currents that bring the larger bubbles together.
func _froth() -> void:
	var flow := _noise(0.008)
	var rill := _noise(0.032)
	var foam := _noise(0.103,3)
	for y in N:
		for x in N:
			var k := y*N+x
			var a := flow.get_pixel(x,y).r-0.5
			var b := rill.get_pixel(x,y).r-0.5
			var c := foam.get_pixel(x,y).r-0.5
			var r := 1.0-smoothstep(0.009,0.061,absf(a+0.051*b))
			height[k] = a*6.53 + b*2.38 + c*0.44 + r*0.866
			tone[k] = 0.365 + a*0.539 + b*0.284 + r*0.118 + c*0.083
			mask[k] = r*smoothstep(-0.042,0.35,b+0.518*c)*0.58
	for i in 234:
		var p := Vector2(rng.randf(), rng.randf()) * N
		var heading := rng.randf()*TAU
		var r := rng.randf_range(3,10)
		if i < 67:
			r *= 2.207
		for j in rng.randi_range(4,23):
			for y in range(-ceili(r),ceili(r)+1):
				for x in range(-ceili(r),ceili(r)+1):
					var q := p.floor()+Vector2(x,y)
					var d := (q-p).length()/r
					if d > 1.0:
						continue
					var k := (int(q.y) & LAST) * N + (int(q.x) & LAST)
					var lip := smoothstep(0.49,0.81,d)*(1.0-smoothstep(0.81,1.0,d))
					height[k] += minf(4.0,r*0.371)*(1.0-d*d)-0.251*lip
					mask[k] = maxf(mask[k],0.871*lip+0.281*(1.0-d*d))
					tone[k] += lip*0.312-0.151*(1.0-d*d)
			heading += rng.randf_range(-0.431,0.536)
			var next := maxf(1.67, r*rng.randf_range(0.468,1.103))
			p += Vector2.from_angle(heading)*(r+next)*1.078
			r = next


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


## A single hanging conifer spray. Each year's leader pushes through
## pairs of new shoots. Sparse needle tips survive against the solid bough.
func _fir() -> void:
	var img := Image.create(N, N, false, Image.FORMAT_RGBA8)
	img.fill(Color("2c503e00"))
	var root := Vector2(N * 0.5, 0)
	var tip := Vector2(N * 0.51, 880.0)
	_twig(img, root, tip, 10.0)
	for k in 15:
		var base := root.lerp(tip, 0.093 + k * 0.052)
		var sign_x := -1.0 if k % 2 == 0 else 1.0
		var reach := (1.0 - k * 0.042) * rng.randf_range(261, 348)
		var end := base + Vector2(sign_x * reach, rng.randf_range(89, 133))
		if k == 14:
			end = tip
		_twig(img, base, end, 4.6)
		for j in 8:
			var start := base.lerp(end, 0.175 + j * 0.112)
			var angle := rng.randf_range(0.29, 1.19) * (-1.0 if j % 2 == 0 else 1.0)
			var axis := base.direction_to(end).rotated(angle)
			var l := rng.randf_range(41.0, 112.0)
			var hue := Color("143831").lerp(Color("6d9474"),rng.randf() * 0.796)
			for i in 45:
				var t := i / 45.0
				var mid := start + axis * t * l
				var a := (1.28 - t * 0.74) * (-1.0 if i % 2 else 1.0)
				var blade := axis.rotated(a + rng.randf_range(-0.4, 0.4))
				var reach_px := rng.randf_range(19.0, 37.0)
				var shade := rng.randf_range(0.71, 1.04)
				for m in ceili(reach_px):
					var w := m / reach_px
					var p := mid + blade * m
					var radius := 2 if w < 0.70 else 1
					for x in range(-radius, radius + 1):
						var q := Vector2i(p + blade.orthogonal() * x)
						if q.x >= 0 and q.x < N and q.y >= 0 and q.y < N:
							var light := shade * (0.66 + w * 0.39 + t * 0.31 + x * 0.102)
							img.set_pixelv(q, Color(hue * light, 1.0))
	img.fix_alpha_edges()
	_save(img.save_png(DIR + "fir.png"))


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
