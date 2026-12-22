extends "res://scripts/field_kit.gd"
## Dented enamel with exposed metal and build-up on the lower panels.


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
