extends "res://scripts/field_kit.gd"
## Dented enamel with exposed metal and build-up on the lower panels.


# Enamel, tracked-in soil and the roughness of its damp edge.
const TRANSFER := {
	"jungle": [Color("798077"), Color("714a30"), 0.24],
	"desert": [Color("897c6d"), Color("c89261"), 0.83],
	"arctic": [Color("657684"), Color("e4f3f4"), 0.33],
	"city": [Color("777e86"), Color("41382f"), 0.43],
	"ship": [Color("747671"), Color("713548"), 0.20],
}


static func duty_floor(level: String) -> ShaderMaterial:
	var mat := Shaders.deck_material()
	var finish: Array = TRANSFER[level]
	mat.set_shader_parameter("field_worn", true)
	mat.set_shader_parameter("tracks", load("res://assets/environment/tracks.png"))
	mat.set_shader_parameter("enamel", finish[0])
	mat.set_shader_parameter("residue", finish[1])
	mat.set_shader_parameter("slurry", finish[2])
	mat.set_shader_parameter("west_door", level != "city")
	return mat


func station(parent: Node, b: Dictionary, level: String) -> void:
	var paint: Color = PAINT[level][0]
	_issue_bays(parent, b.z - b.hz + b.t * 0.5, paint.lerp(SEAL, 0.29))
	var center := Vector3(0, b.h + b.get("y0", 0.0), b.z)
	if level == "city":
		_dome_light(center + Vector3(-2, 0, 0))
		_dome_light(center + Vector3(5, 0, 2))
	else:
		_dome_light(center)
		if level in ["desert", "arctic"]:
			_dome_light(center + Vector3(-5.6, 0, 3.2))
	if b.has("filters"):
		_locker(b.filters, PI/2, paint, Vector3(2.6,0.855,0.9))
	if b.has("radio"):
		var desk: Vector3 = b.radio
		_locker(desk, 0, paint, Vector3(3.2, 0.855, 0.9))
		_scope_mounts(desk, 1.0, 0.8, 1.15, paint)
	super(parent, b, level)


static func fuel_shell() -> Material:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://scripts/environment/fuel.gdshader")
	mat.set_shader_parameter("grit", load("res://assets/environment/silt.png"))
	return mat


func _finish() -> ArrayMesh:
	var mesh := st.commit()
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://scripts/environment/coating.gdshader")
	mat.set_shader_parameter("grit", load("res://assets/environment/silt.png"))
	mesh.surface_set_material(0, mat)
	return mesh


func _receiver(center: Vector3, paint: Color, size := 1.0, segments := 20) -> void:
	var dish := Basis.from_euler(Vector3(-0.85, 0.6, 0)).scaled(Vector3.ONE * size)
	for i in segments:
		var turn := dish * Basis(Vector3.UP, (i + 0.5) * TAU / segments)
		frame = Transform3D(turn, center)
		_plate(Vector3(0, 0.257, 1.639), Vector3(0.543 * 20.0 / segments, 0.088, 0.087), STEEL)
		# Rear stiffeners follow the conical receiver. Four on the
		# listening side converge at the feed horn.
		frame = Transform3D(turn * Basis(Vector3.RIGHT, -0.368), center + turn * Vector3(0, -0.306, 0.243))
		_plate(Vector3(0, -0.016, 0), Vector3(0.052, 0.092, 1.558), EDGE)
		if (4 * i) % segments == 0:
			frame = Transform3D(turn * Basis(Vector3.RIGHT, 0.59), center + turn * Vector3(0, 1.4, 0))
			_plate(Vector3(0, 0, 0), Vector3(0.042, 0.041, 2.012), STEEL)
	frame = Transform3D(dish, center)
	_plate(Vector3(0, 1.409, -0.14), Vector3(0.29, 0.38, 0.28), STEEL, 0.071)
	_plate(Vector3(0, 1.25, -0.17), Vector3(0.34, 0.056, 0.34), paint)


func _ramp_trim(base: Vector3, access: Vector3, tread: Color) -> void:
	var rise := Vector3.UP * 5.175 - access * 11.0
	var edge := Vector3.UP.cross(access)
	var up := edge.cross(rise).normalized()
	frame = Transform3D(Basis(edge, rise.normalized(), up), base + access * 13.6)
	var length_m := rise.length()
	for side: float in [-1, 1]:
		var x := side * 1.142
		_plate(Vector3(x, length_m / 2, 0), Vector3(0.14, length_m, 0.044), STEEL)
		for k in 6:
			_plate(Vector3(x, 0.43 + k * 2.01, 0.044), Vector3(0.083, 0.48, 0.009), SAFETY)
			_plate(Vector3(x, 1.11 + k * 2.01, 0.044), Vector3(0.086, 0.09, 0.013), EDGE, 0.035)
	for i in 18:
		var t := (i + 0.5) / 18
		_plate(Vector3(0, length_m * t, 0), Vector3(2.13, 0.071, 0.023), tread, 0.022)


# Hang the brackets and signs on the original 8 m backboard, behind the
# pickups. The armory and its lamp are world-height fixtures in arena.gd.
func _issue_bays(parent: Node, back: float, paint: Color) -> void:
	const Weapons = preload("res://scripts/weapons.gd")
	frame = Transform3D(Basis.IDENTITY, Vector3(0, 0, back))
	_plate(Vector3(0, 2.221, 0), Vector3(8.19, 0.116, 0.216), STEEL, 0.035)
	_plate(Vector3(0, 2.254, 0.216), Vector3(7.92, 0.026, 0.014), EDGE)
	# Bridge the lamp over the middle two stanchions. The lens faces down.
	for s: float in [-1, 1]:
		_plate(Vector3(0.77*s, 2.58, 0), Vector3(0.114, 0.622, 0.142), SEAL)
		_plate(Vector3(0.77*s, 2.83, 0.14), Vector3(0.111, 0.113, 0.74), STEEL)
		_plate(Vector3(0.77*s, 2.82, 0.88), Vector3(0.072, 0.067, 0.007), SAFETY)
		_plate(Vector3(2.16*s, 2.09, 0.091), Vector3(3.62, 0.129, 0.047), paint)
		_plate(Vector3(3.97*s, 1.459, 0.048), Vector3(0.136, 1.468, 0.149), STEEL, 0.014)
	_plate(Vector3(0, 2.811, 0.64), Vector3(1.42, 0.15, 0.304), SEAL, 0.042, 0, true)
	_plate(Vector3(0, 2.722, 0.718), Vector3(0.212, 0.043, 0.164), EDGE, 0.018, 0, true)
	_plate(Vector3(0, 2.762, 0.94), Vector3(1.18, 0.018, 0.012), WARM)
	_plate(Vector3(0, 0.638, 0.077), Vector3(8.074, 0.166, 0.121), STEEL, 0.068)
	for i in Weapons.RACK.size():
		# Two padded magnets support each receiver. Both remain on the
		# board when the player picks up the weapon or waits for a refill.
		var at := Weapons.rack_at(i)
		var mount := at.x - 0.124
		_plate(Vector3(mount, at.y - 0.048, 0.113), Vector3(0.188, 0.116, 0.023), STEEL, 0.031)
		for offset: float in [-0.046, 0.046]:
			_plate(Vector3(mount + offset, at.y - 0.039, 0.136), Vector3(0.07, 0.077, 0.052), EDGE, 0.024)
			_plate(Vector3(mount + offset, at.y - 0.039, 0.188), Vector3(0.066, 0.074, 0.022), SEAL, 0.021)
	for i in Weapons.BAYS:
		var x := Weapons.rack_at(i).x
		_plate(Vector3(x, 1.357, 0.092), Vector3(1.527, 1.296, 0.009), SEAL, 0.103)
		_plate(Vector3(x, 1.469, 0.101), Vector3(1.438, 0.948, 0.012), Color("788687"), 0.107)
		_plate(Vector3(x, 1.937, 0.106), Vector3(1.34, 0.084, 0.084), STEEL, 0.033)
		_plate(Vector3(x, 1.918, 0.19), Vector3(1.025, 0.016, 0.01), LIGHT)
		for s: float in [-1, 1]:
			_plate(Vector3(x + s*0.565, 1.446, 0.113), Vector3(0.047, 0.778, 0.012), STEEL, 0.019)
			for k in 5:
				_plate(Vector3(x + s*0.565, 1.178 + k*0.148, 0.125), Vector3(0.018, 0.076, 0.006), SEAL)
		_plate(Vector3(x, 0.874, 0.102), Vector3(1.208, 0.184, 0.043), paint, 0.025)
		_plate(Vector3(x - 0.548, 0.873, 0.145), Vector3(0.034, 0.081, 0.006), SAFETY)
		var upper: String = Weapons.DEFS[Weapons.RACK[i]].name
		if i + Weapons.BAYS < Weapons.RACK.size():
			# one line for each gun, in the order they hang
			_stencil(parent, Vector3(x, 0.912, 0.15), upper, 0.066)
			_stencil(parent, Vector3(x, 0.835, 0.15), Weapons.DEFS[Weapons.RACK[i + Weapons.BAYS]].name, 0.066)
		else:
			_stencil(parent, Vector3(x, 0.873, 0.15), upper, 0.092)


func _dome_light(p: Vector3) -> void:
	frame = Transform3D(Basis(Vector3.RIGHT, PI/2), p)
	_plate(Vector3.ZERO, Vector3(0.78, 0.46, 0.148), STEEL, 0.122)
	_plate(Vector3(0, 0, 0.148), Vector3(0.601, 0.353, 0.022), SEAL, 0.117)
	_plate(Vector3(0, 0, 0.17), Vector3(0.377, 0.204, 0.008), WARM, 0.098)
	for s: float in [-1, 1]:
		_plate(Vector3(s * 0.247, 0, 0.17), Vector3(0.026, 0.171, 0.013), EDGE)


# Size the panels to the existing cover box. Their top lip is 35 mm high.
func _locker(center: Vector3, yaw: float, paint: Color, size := Vector3(2.5,1.1,1.0)) -> void:
	var stretch := size/Vector3(2.5,1.1,1.0)
	var basis := Basis(Vector3.UP, yaw)
	for i in 4:
		var face := basis.rotated(Vector3.UP, i * PI/2)
		var width := 2.5 if i % 2 == 0 else 1.0
		var scale_v := stretch if i%2 == 0 else Vector3(stretch.z,stretch.y,stretch.x)
		frame = Transform3D(face.scaled_local(scale_v), center + face.z * (3.5-width)*0.5*scale_v.z)
		_plate(Vector3(0, 0.991, 0), Vector3(width + 0.04, 0.215, 0.022), STEEL, 0.022)
		_plate(Vector3(0, 1.072, 0.022), Vector3(width - 0.06, 0.027, 0.016), EDGE)
		_plate(Vector3(0, 0.20, 0.001), Vector3(width + 0.028, 0.17, 0.022), SEAL, 0.034)
		for side: float in [-1, 1]:
			_plate(Vector3(side*(width*0.5-0.049), 0.611, 0.015), Vector3(0.12,0.974,0.036), STEEL, 0.029)
			_plate(Vector3(side*(width*0.5-0.049), 0.866, 0.051), Vector3(0.056,0.151,0.006), Color("95653d"))
		if width < 1.5:
			_plate(Vector3(0, 0.58, 0.006), Vector3(0.75, 0.545, 0.028), Color("242e30"), 0.043)
			for row in 5:
				_plate(Vector3(0, 0.42 + row * 0.079, 0.034), Vector3(0.57,0.048,0.023), STEEL, 0.012)
		else:
			for j in 3:
				var x := (j-1)*0.751
				_plate(Vector3(x, 0.579, 0.006), Vector3(0.73,0.561,0.019), paint, 0.044)
				_plate(Vector3(x, 0.748, 0.025), Vector3(0.242,0.094,0.018), SEAL, 0.023)
				_plate(Vector3(x, 0.774, 0.043), Vector3(0.219,0.028,0.025), EDGE, 0.012)
				_plate(Vector3(x-0.19, 0.392, 0.025), Vector3(0.192,0.044,0.008), STEEL, 0.012)
	frame = Transform3D(basis.scaled_local(stretch) * Basis(Vector3.RIGHT,-PI/2), center + Vector3.UP*size.y)
	_plate(Vector3.ZERO, Vector3(2.52,1.01,0.021), Color("242e30"), 0.061)
	_plate(Vector3(0,0,0.021), Vector3(2.459,0.943,0.014), paint, 0.037)
	for s: float in [-1,1]:
		_plate(Vector3(s*1.104,0,0.035), Vector3(0.213,0.864,0.009), SEAL, 0.036)
		for i in 9:
			_plate(Vector3(s*1.104,i*0.082-0.33,0.044),Vector3(0.13,0.032,0.009),EDGE)


static func signal_face(tint: Color) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://scripts/environment/signal.gdshader")
	mat.set_shader_parameter("phosphor", tint)
	return mat


func _scope_mounts(at: Vector3, pitch: float, width: float, h: float, paint: Color) -> void:
	var face := Basis(Vector3.RIGHT, -0.2) * Basis(Vector3.UP, PI)
	for k in [-1,0,1]:
		var center := at + Vector3(k*pitch, h, 0.3)
		frame = Transform3D(face, center)
		_plate(Vector3(0,0,-0.094),Vector3(width+0.075,0.574,0.064),STEEL,0.058,0,true)
		for side: float in [-1,1]:
			_plate(Vector3(0,side*0.25,-0.035),Vector3(width+0.03,0.055,0.085),SEAL,0.022)
			_plate(Vector3(side*(0.5*width-0.014),0,-0.035),Vector3(0.054,0.48,0.082),paint,0.014)
		_plate(Vector3(-width*0.35,-0.25,0.05),Vector3(0.071,0.016,0.007),WARM)
		frame = Transform3D(Basis.IDENTITY,center)
		_plate(Vector3(0,-0.235,0.018),Vector3(0.169,0.155,0.076),SEAL,0.031,0,true)
		frame = Transform3D(Basis(Vector3.RIGHT,-PI/2),at+Vector3(k*pitch,h-0.258,-0.084))
		_plate(Vector3.ZERO,Vector3(width,0.349,0.023),SEAL,0.044)
		for row in 4:
			var y := (row-1.5)*0.071
			for key in 9:
				var x := 0.064 + (key - 4) * width * 0.077
				_plate(Vector3(x,y,0.023), Vector3(width*0.061,0.048,0.015), STEEL if key else EDGE, 0.006)
			_plate(Vector3(-width*0.36,y,0.023),Vector3(0.084,0.056,0.02),EDGE if row else SAFETY,0.014)

# Door skins on the row of existing upright locker bodies.
func _doors(front: Vector3, angle: float, count: int, pitch: float, paint: Color, trim: Color) -> void:
	frame = Transform3D(Basis(Vector3.UP, angle), front)
	for i in count:
		var x := (i - (count - 1)*0.5)*pitch
		_plate(Vector3(x,1.032,0.001), Vector3(pitch-0.031,1.904,0.012), SEAL)
		_plate(Vector3(x,1.037,0.013), Vector3(pitch-0.072,1.788,0.017), paint, 0.033)
		_plate(Vector3(x,1.784,0.03), Vector3(pitch-0.072,0.077,0.008), trim)
		for j in 4:
			_plate(Vector3(x,1.453+j*0.066,0.03), Vector3(pitch*0.54,0.037,0.009), SEAL,0.012)
		_plate(Vector3(x-0.124,0.945,0.03), Vector3(0.072,0.26,0.023), STEEL,0.025)
		_plate(Vector3(x-0.124,0.933,0.053), Vector3(0.031,0.162,0.021), EDGE,0.012)
		_plate(Vector3(x+0.071,1.268,0.03), Vector3(0.143,0.072,0.013), EDGE)
