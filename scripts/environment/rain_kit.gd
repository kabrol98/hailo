extends "res://scripts/field_kit.gd"
## Jungle station. Collect the rain off the slab, shield the doorway and
## put a pair of replaceable track plates across the muddy threshold.
const MOSS := Color("385349")
const BRONZE := Color("95653d")
const RUBBER := Color("242e30")


func _finish() -> ArrayMesh:
	var mesh := st.commit()
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://scripts/environment/coating.gdshader")
	mat.set_shader_parameter("grit", load("res://assets/environment/silt.png"))
	mesh.surface_set_material(0, mat)
	return mesh


func station(parent: Node, b: Dictionary, level: String) -> void:
	# All service work faces the loading court, with nothing across the
	# clearance of the opening. The two side doors keep their plain headers.
	frame = Transform3D(Basis.IDENTITY, Vector3(0, 0, b.z + b.hz + b.t * 0.5))
	_hood()
	_facade()
	_apron()
	_rear(parent)
	super(parent, b, level)


func _hood() -> void:
	_plate(Vector3(0, 4.16, 0), Vector3(5.68, 0.24, 1.7), SEAL, 0.08)
	_plate(Vector3(0, 4.22, 1.69), Vector3(5.74, 0.21, 0.1), MOSS, 0.048)
	_plate(Vector3(0, 4.31, 1.79), Vector3(5.78, 0.045, 0.033), EDGE)
	_plate(Vector3(0, 4.075, 1.69), Vector3(5.48, 0.044, 0.08), BRONZE)
	for side: float in [-1, 1]:
		var x := side * 2.48
		_plate(Vector3(x, 3.68, 0), Vector3(0.28, 0.88, 0.21), STEEL, 0.049)
		_plate(Vector3(x, 3.99, 0.12), Vector3(0.185, 0.19, 1.5), STEEL)
		_plate(Vector3(x, 4.21, 1.79), Vector3(0.32, 0.067, 0.016), SAFETY)
		_plate(Vector3(x, 3.44, 0.209), Vector3(0.15, 0.15, 0.041), RUBBER, 0.036)
		_plate(Vector3(x, 3.44, 0.25), Vector3(0.09, 0.09, 0.02), EDGE, 0.038)
	# Down-facing lamp wells on the underside of the rain hood.
	frame = frame * Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(0, 4.04, 1.18))
	for side: float in [-1, 1]:
		_plate(Vector3(side * 1.2, 0, 0), Vector3(1.93, 0.35, 0.048), STEEL, 0.062)
		_plate(Vector3(side * 1.2, 0, 0.048), Vector3(1.61, 0.108, 0.015), WARM, 0.029)


func _facade() -> void:
	frame = Transform3D(Basis.IDENTITY, Vector3(0, 0, 4.3))
	_plate(Vector3(0, 4.87, 0), Vector3(16.65, 0.116, 0.094), STEEL)
	_plate(Vector3(0, 4.93, 0), Vector3(16.7, 0.036, 0.107), EDGE)
	for side: float in [-1, 1]:
		# Drain stacks and collars in the reveal between vent and post.
		var x := side * 7.28
		_plate(Vector3(x, 2.01, 0.05), Vector3(0.21, 3.91, 0.16), SEAL)
		_plate(Vector3(x, 2.01, 0.2), Vector3(0.153, 3.91, 0.13), BRONZE, 0.041)
		for y: float in [0.27, 0.61, 1.55, 2.82, 3.47, 3.92]:
			_plate(Vector3(x, y, 0.176), Vector3(0.23, 0.106, 0.19), STEEL, 0.031)
			_plate(Vector3(x, y, 0.365), Vector3(0.167, 0.038, 0.01), EDGE)
		# Recess the louvre into a dark service bay. Expose just the heads
		# of the retaining bolts and the two removable vertical straps.
		for edge: float in [-1, 1]:
			var px := side * 4.69 + edge * 2.38
			for y: float in [1.21, 1.94, 2.69]:
				_plate(Vector3(px, y, 0.13), Vector3(0.12, 0.12, 0.021), SEAL, 0.041)
				_plate(Vector3(px, y, 0.15), Vector3(0.078, 0.078, 0.02), EDGE, 0.032)
			if side > 0:
				_plate(Vector3(4.69 + edge * 0.95, 2.1, 0.18), Vector3(0.087, 1.19, 0.105), RUBBER)
		_plate(Vector3(4.71 * side, 3.11, 0), Vector3(4.42, 0.086, 0.31), STEEL)
		for k in 4:
			var cx := side * (2.63 + 1.24 * k)
			_plate(Vector3(cx, 0.28, 0.087), Vector3(1.19, 0.41, 0.04), RUBBER, 0.043)
			_plate(Vector3(cx, 0.32, 0.127), Vector3(1.09, 0.22, 0.027), STEEL, 0.022)
			_plate(Vector3(cx, 0.37, 0.154), Vector3(0.46, 0.033, 0.009), EDGE)
		for k in 3:
			var cx := side * (3.62 + 1.83 * k)
			_plate(Vector3(cx, 4.43, 0.002), Vector3(0.143, 0.81, 0.12), STEEL, 0.025)
			_plate(Vector3(cx, 4.54, 0.122), Vector3(0.093, 0.22, 0.007), SAFETY)


func _apron() -> void:
	frame = Transform3D(Basis(Vector3.RIGHT, -PI / 2), Vector3(0, 0, 4.04))
	for side: float in [-1, 1]:
		# Segmented tread plates. The concrete floor inside is 12 cm
		# above the yard. Keep the steel flush with the mud at the far end.
		for k in 3:
			var y := -0.53 - 1.06 * k
			var x := side * 0.806
			var h := 0.068 - k * 0.021
			_plate(Vector3(x, y, -0.03), Vector3(1.59, 1.05, h + 0.03), SEAL, 0.078)
			_plate(Vector3(x, y, h), Vector3(1.53, 0.98, 0.018), STEEL, 0.046)
			_plate(Vector3(x, y, h + 0.018), Vector3(0.89, 0.93, 0.009), RUBBER, 0.044)
			for j in 7:
				_plate(Vector3(x, y - 0.38 + j * 0.125, h + 0.027), Vector3(0.78, 0.053, 0.008), STEEL, 0.014)
			_plate(Vector3(side * 1.36, y, h + 0.018), Vector3(0.056, 0.95, 0.005), SAFETY)
			for p: float in [-0.39, 0.39]:
				_plate(Vector3(side * 0.195, y + p, h + 0.018), Vector3(0.079, 0.079, 0.008), EDGE, 0.03)
		# Slot drain across the wall, including a sump under each pipe.
		for k in 4:
			var x := side * (2.46 + k * 1.55)
			_plate(Vector3(x, -0.96, -0.012), Vector3(1.53, 0.57, 0.035), SEAL, 0.034)
			for j in 13:
				_plate(Vector3(x + (j - 6) * 0.115, -0.96, 0.023), Vector3(0.066, 0.51, 0.015), STEEL)
			for y: float in [-1.22, -0.7]:
				_plate(Vector3(x, y, 0.023), Vector3(1.53, 0.048, 0.021), EDGE)


func tower(parent: Node, base: Vector3, access: Vector3, level: String) -> void:
	for k in 4:
		var turn := Basis(Vector3.UP, k * PI / 2)
		frame = Transform3D(turn, base + turn.z * 2.6)
		_plate(Vector3(0, 8.71, 0.355), Vector3(6.11, 0.21, 0.159), SEAL, 0.038)
		_plate(Vector3(0, 8.77, 0.512), Vector3(6.11, 0.065, 0.026), EDGE)
		for side: float in [-1, 1]:
			var x := side * 2.3
			_plate(Vector3(x, 0.36, -0.13), Vector3(0.52, 0.71, 0.106), STEEL, 0.072)
			_plate(Vector3(x, 0.56, -0.024), Vector3(0.49, 0.12, 0.017), SAFETY)
			_plate(Vector3(x, 8.14, -0.137), Vector3(0.49, 0.53, 0.18), STEEL, 0.076)
			_plate(Vector3(x * 0.76, 7.96, -0.23), Vector3(1.52, 0.105, 0.165), STEEL, 0.02, -side * 0.72)
		if turn.z.dot(access) < -0.99:
			_plate(Vector3(2.3, 1.54, -0.21), Vector3(0.36, 0.79, 0.22), SEAL, 0.048)
			_plate(Vector3(2.3, 1.54, 0.01), Vector3(0.22, 0.51, 0.046), WARM, 0.052)
			for i in 3:
				_plate(Vector3(2.3, 1.38 + i * 0.16, 0.054), Vector3(0.27, 0.039, 0.033), STEEL)
			_marker(parent, frame * Vector3(2.3, 1.47, 0.44))
		if turn.z.dot(access) < 0.99:
			for i in 4:
				var x := i - 1.5
				_plate(Vector3(x, 5.65, 0.063), Vector3(0.89, 0.65, 0.053), RUBBER, 0.081)
				_plate(Vector3(x, 5.71, 0.116), Vector3(0.83, 0.45, 0.023), MOSS, 0.065)
				_plate(Vector3(x, 5.42, 0.116), Vector3(0.72, 0.059, 0.013), SAFETY if i == 0 else EDGE)
	_ramp_trim(base, access)
	super(parent, base, access, level)


# From the ridge the landing party first sees the rear wall, beside the
# ramp up to the roof. Continue the station ID around the blind side.
func _rear(parent: Node) -> void:
	frame = Transform3D(Basis(Vector3.UP, PI), Vector3(0, 0, -8.3))
	_plate(Vector3(3, 1.97, 0), Vector3(8.16, 2.31, 0.074), SEAL, 0.23)
	_plate(Vector3(3, 1.97, 0.074), Vector3(7.98, 2.15, 0.048), MOSS, 0.19)
	_plate(Vector3(1.31, 1.92, 0.12), Vector3(3.85, 1.48, 0.078), RUBBER, 0.08)
	for k in 7:
		_plate(Vector3(1.31, 1.36 + k * 0.19, 0.198), Vector3(3.63, 0.111, 0.09), STEEL)
	_stencil(parent, Vector3(5, 2.02, 0.133), "01", 1.58)
	_plate(Vector3(5, 1.17, 0.12), Vector3(1.84, 0.087, 0.018), SAFETY)
	_plate(Vector3(3.02, 3.14, 0.01), Vector3(8.01, 0.1, 0.33), STEEL)
	for x: float in [0.0, 5.97]:
		_plate(Vector3(x, 3.08, 0.166), Vector3(1.33, 0.093, 0.11), WARM)


func _ramp_trim(base: Vector3, access: Vector3) -> void:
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
		_plate(Vector3(0, length_m * t, 0), Vector3(2.13, 0.071, 0.023), RUBBER, 0.022)


func _marker(parent: Node, pos: Vector3) -> void:
	var light := OmniLight3D.new()
	light.position = pos
	light.omni_range = 6.4
	light.omni_attenuation = 1.42
	light.light_color = Color(1.0, 0.76, 0.47)
	light.light_energy = 0.69
	light.set_meta("base_energy", light.light_energy)
	light.add_to_group("lamp")
	parent.add_child(light)
