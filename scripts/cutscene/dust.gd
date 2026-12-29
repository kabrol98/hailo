extends Node3D
## Dust, blast rings and clods of earth for a cutscene: lit, soft against the
## ground, and drawn from particles that never touch the game's random numbers.

const LIFE := 2.8

static var _tex: Texture2D
var _seed := 100


## A ragged puff, so no two overlapping ones line up as discs.
static func texture() -> Texture2D:
	if _tex != null:
		return _tex
	var n := 128
	var noise := FastNoiseLite.new()
	noise.seed = 12
	noise.frequency = 0.022
	noise.fractal_octaves = 5
	var img := Image.create(n, n, true, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var p := Vector2(x - n * 0.5 + 0.5, y - n * 0.5 + 0.5) / (n * 0.5)
			var v := noise.get_noise_2d(x, y) * 0.5 + 0.5
			var edge := 1.0 - smoothstep(0.25, 0.98, p.length() + (0.5 - v) * 0.75)
			var lit := 0.72 + 0.28 * clampf(0.5 - p.y * 0.6 + (v - 0.5) * 1.2, 0.0, 1.0)
			img.set_pixel(x, y, Color(lit, lit, lit, edge * clampf(v * 1.5 - 0.12, 0.0, 1.0)))
	img.generate_mipmaps()
	_tex = ImageTexture.create_from_image(img)
	return _tex


func _emit(at: Vector3, count: int, life: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	_seed += 1
	p.use_fixed_seed = true
	p.seed = _seed
	p.one_shot = true
	p.explosiveness = 0.92
	p.amount = count
	p.lifetime = life
	p.position = at
	p.local_coords = false
	add_child(p)
	return p


func _cloud(p: CPUParticles3D, size: float, tint: Color) -> void:
	var q := QuadMesh.new()
	q.size = Vector2.ONE * size
	p.mesh = q
	var m := StandardMaterial3D.new()
	m.albedo_texture = texture()
	m.albedo_color = tint
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.billboard_keep_scale = true
	m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	m.proximity_fade_enabled = true
	m.proximity_fade_distance = 0.9
	m.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	m.distance_fade_min_distance = 0.4
	m.distance_fade_max_distance = 2.2
	p.material_override = m
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.angle_min = -180.0
	p.angle_max = 180.0
	p.angular_velocity_min = -22.0
	p.angular_velocity_max = 22.0
	var grow := Curve.new()
	grow.add_point(Vector2(0, 0.3))
	grow.add_point(Vector2(0.25, 0.75))
	grow.add_point(Vector2(1, 1.35))
	p.scale_amount_curve = grow
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.2
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.08, 0.35, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 0.75), Color(1, 1, 1, 0.42), Color(1, 1, 1, 0)])
	p.color_ramp = fade
	p.damping_min = 2.2
	p.damping_max = 3.4
	p.gravity = Vector3(0, 0.12, 0)


func puff(at: Vector3, size: float, count: int, tint := Color(0.55, 0.46, 0.34)) -> void:
	var p := _emit(at, count, LIFE)
	_cloud(p, size, tint)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = size * 0.28
	p.direction = Vector3.UP
	p.spread = 78.0
	p.initial_velocity_min = size * 0.4
	p.initial_velocity_max = size * 1.5


## A ring of dust driven outward along the ground.
func wave(at: Vector3, speed: float, count: int, tint := Color(0.58, 0.5, 0.38, 0.75)) -> void:
	var p := _emit(at, count, LIFE * 0.8)
	_cloud(p, 1.9, tint)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	p.emission_ring_axis = Vector3.UP
	p.emission_ring_radius = 1.6
	p.emission_ring_inner_radius = 1.0
	p.emission_ring_height = 0.1
	p.direction = Vector3.RIGHT
	p.spread = 180.0
	p.flatness = 0.96
	p.initial_velocity_min = speed * 0.55
	p.initial_velocity_max = speed


## Breath out in the cold: a jet along `way` for `secs`, slowing into a cloud.
func breath(at: Vector3, way: Vector3, size: float, count: int, secs: float, speed: float, tint := Color(0.42, 0.5, 0.6, 0.55)) -> void:
	var p := _emit(at, count, secs + 2.6)
	_cloud(p, size, tint)
	(p.material_override as StandardMaterial3D).shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	p.explosiveness = 1.0 - secs / (secs + 2.6)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = size * 0.15
	p.direction = way.normalized()
	p.spread = 13.0
	p.initial_velocity_min = speed * 0.6
	p.initial_velocity_max = speed
	p.damping_min = speed * 0.34
	p.damping_max = speed * 0.5
	p.gravity = Vector3(0, 0.35, 0)


func clods(at: Vector3, count: int) -> void:
	var p := _emit(at, count, 1.7)
	var b := SphereMesh.new()
	b.radius = 0.05
	b.height = 0.085
	b.radial_segments = 6
	b.rings = 3
	p.mesh = b
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.13, 0.085, 0.05)
	m.roughness = 1.0
	p.material_override = m
	p.direction = Vector3.UP
	p.spread = 62.0
	p.initial_velocity_min = 3.0
	p.initial_velocity_max = 9.5
	p.gravity = Vector3(0, -11.0, 0)
	p.scale_amount_min = 0.35
	p.scale_amount_max = 1.9


## Low mist that hangs and drifts, already there when the scene begins.
func mist(at: Vector3, reach: float, count: int) -> void:
	var p := _emit(at, count, 14.0)
	_cloud(p, 5.0, Color(0.62, 0.68, 0.62, 0.2))
	p.one_shot = false
	p.explosiveness = 0.0
	p.preprocess = 14.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(reach, 0.12, reach)
	p.direction = Vector3(1, 0, 0.3)
	p.spread = 25.0
	p.initial_velocity_min = 0.1
	p.initial_velocity_max = 0.35
	p.damping_min = 0.0
	p.damping_max = 0.0
	p.gravity = Vector3.ZERO


## A column of smoke that keeps rising, lit from below if `hot`.
func smoke(at: Vector3, size: float, count: int, tint := Color(0.09, 0.08, 0.08, 0.8), rise := 7.0) -> CPUParticles3D:
	var p := _emit(at, count, 7.0)
	_cloud(p, size, tint)
	p.one_shot = false
	p.explosiveness = 0.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = size * 0.35
	p.direction = Vector3(0.25, 1, 0)
	p.spread = 14.0
	p.initial_velocity_min = rise * 0.7
	p.initial_velocity_max = rise
	p.damping_min = 0.3
	p.damping_max = 0.6
	p.gravity = Vector3(0.6, 0.5, 0)
	return p


## Flames: hot at the foot, going out as they rise. One go, or burning on.
func fire(at: Vector3, size: float, count: int, life: float, speed: float, on := false) -> CPUParticles3D:
	var p := _emit(at, count, life)
	_cloud(p, size, Color(1, 1, 1, 1))
	var m: StandardMaterial3D = p.material_override
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_color = Color(1, 1, 1, 1)
	m.disable_fog = true
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.1, 0.3, 0.6, 1.0])
	g.colors = PackedColorArray([Color(5.0, 3.4, 1.7, 0.0), Color(5.0, 2.7, 0.9, 1.0), Color(2.6, 0.9, 0.18, 0.9), Color(0.7, 0.13, 0.02, 0.6), Color(0.05, 0.01, 0.0, 0.0)])
	p.color_ramp = g
	p.one_shot = not on
	p.explosiveness = 0.0 if on else 0.94
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = size * 0.4
	p.direction = Vector3.UP
	p.spread = 24.0 if on else 80.0
	p.initial_velocity_min = speed * 0.35
	p.initial_velocity_max = speed
	p.damping_min = speed * 0.3
	p.damping_max = speed * 0.6
	p.gravity = Vector3(0, 2.5, 0)
	return p
