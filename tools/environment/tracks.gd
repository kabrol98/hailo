extends RefCounted
## Four metres of a field-station threshold. Layer returning footprints at a
## roughly 70 cm stride. Keep toe, heel and direction changes at boot scale.
## The red mask takes pigment. Green keeps the damp outline after the sole lifts.
const N := 1024
const PX := 256.0

var image := Image.create(N, N, false, Image.FORMAT_RGB8)
var rng := RandomNumberGenerator.new()
var scuff := FastNoiseLite.new()


func build() -> Image:
	rng.seed = 74816
	scuff.seed = 54147
	scuff.frequency = 0.105
	scuff.fractal_octaves = 3
	for trail: Vector4 in [Vector4(-0.69, 0.092, 0.71, 0.64), Vector4(0.38, -0.117, 0.75, 1.0),
			Vector4(0.04, -0.21, 0.63, 0.33), Vector4(0.66, -0.043, 0.69, 0.48)]:
		var heading := trail.y
		var p := Vector2(2.0 + trail.x, rng.randf_range(-0.17, 0.46))
		var retreat := trail.w < 0.6
		var side := -1.0
		while p.y < 3.92:
			var weight := trail.w * (1.0 - smoothstep(1.32, 3.91, p.y)) * rng.randf_range(0.58, 1.0)
			var offset := Vector2(side * rng.randf_range(0.076, 0.128), 0)
			var yaw := heading - side * 0.119 + rng.randf_range(-0.098, 0.098)
			_boot(p + offset, yaw + (PI if retreat else 0.0), side, weight)
			heading += rng.randf_range(-0.098, 0.098)
			p += Vector2.DOWN.rotated(heading) * trail.z * rng.randf_range(0.89, 1.08)
			side = -side
	return image


func _boot(p: Vector2, yaw: float, side: float, weight: float) -> void:
	var tilt := rng.randf_range(-0.62, 0.82)
	var toe_bias := rng.randf_range(-0.5, 0.53)
	for y in range(maxi(0, int(p.y * PX) - 54), mini(N, int(p.y * PX) + 54)):
		for x in range(maxi(0, int(p.x * PX) - 54), mini(N, int(p.x * PX) + 54)):
			var v := (Vector2(x, y) / PX - p).rotated(-yaw)
			v.x += v.y * side * 0.077
			var toe := Vector2(v.x * 0.93, (v.y - 0.069) * 0.653).length() - 0.062
			var heel := Vector2(v.x, v.y + 0.097).abs() - Vector2(0.032, 0.036)
			var wear := scuff.get_noise_2d(x, y)
			var edge := minf(toe, heel.max(Vector2.ZERO).length() - 0.021) + 0.012*wear
			var wet := 1.0 - smoothstep(-0.015, 0.031, edge)
			if wet <= 0.0:
				continue
			var lug := fposmod(v.y + absf(v.x) * 0.59, 0.029)
			var pressure := 0.98 if lug > 0.011 or edge > -0.007 else 0.047
			if absf(v.x) < 0.004 or absf(absf(v.x) - 0.037) < 0.003:
				pressure *= 0.26
			var pigment := pressure * (1.0 - smoothstep(-0.003, 0.007, edge))
			var old := image.get_pixel(x,y)
			var grip := 0.57 + 1.18*wear + tilt*v.x*11.4 + toe_bias*v.y*5.8
			var rubbed := weight * clampf(grip, 0.0, 1.0) * rng.randf_range(0.44, 1.0)
			image.set_pixel(x, y, Color(maxf(old.r,pigment*rubbed), maxf(old.g,wet*rubbed), 0))
