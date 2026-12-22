extends "res://scripts/environment/weathered_kit.gd"
## Karst relay 02. A field-replaceable shade sail, sand traps and
## the feed assembly on the receiver, all in the existing trim batch.
const CLAY := Color("aa4c28")
const TAPE := Color("f3cd86")


func station(parent: Node, b: Dictionary, level: String) -> void:
	var front: float = b.z + b.hz
	var top: float = b.h + 0.4
	_panels(front + b.t * 0.5)
	_awning(front)
	_receiver(Vector3(-1.5, top + 1.9, b.z + 2.6))
	super(parent, b, level)


func _panels(z: float) -> void:
	frame = Transform3D(Basis.IDENTITY, Vector3(0, 0, z))
	_plate(Vector3(0, 4.69, -0.27), Vector3(16.58, 0.079, 0.39), STEEL)
	for side: float in [-1, 1]:
		var x := side * 7.39
		_plate(Vector3(x, 2.01, 0.035), Vector3(0.33, 3.24, 0.24), SEAL, 0.075)
		_plate(Vector3(x, 2.06, 0.274), Vector3(0.24, 2.73, 0.08), STEEL, 0.042)
		for y: float in [0.64,1.58,2.95,3.49]:
			_plate(Vector3(x, y, 0.243), Vector3(0.33, 0.12, 0.141), EDGE, 0.024)
		_plate(Vector3(x, 2.49, 0.354), Vector3(0.107, 0.29, 0.02), WARM, 0.025)
		# Clips along the steel parapet. The small asymmetrical paint bars
		# repeat the identification on the sheltered wall below.
		for k in 4:
			var cx := side * (1.16 + k * 2.13)
			_plate(Vector3(cx, 4.22, -0.29), Vector3(0.17, 0.91, 0.35), STEEL, 0.04)
			_plate(Vector3(cx, 4.51, 0.06), Vector3(0.092, 0.149, 0.015), TAPE)
		_plate(Vector3(side * 4.81, 3.07, 0.015), Vector3(4.68, 0.093, 0.49), SEAL)
		for edge: float in [-1,1]:
			for y: float in [1.26, 2.62]:
				var px := side * 4.76 + edge * 2.26
				_plate(Vector3(px, y, 0.13), Vector3(0.127,0.127,0.046), STEEL, 0.03)
				_plate(Vector3(px, y, 0.176), Vector3(0.067,0.067,0.018), TAPE, 0.03)
		# Removable catchment trays. Leave the floor under the player clear.
		for k in 4:
			var cx := side * (2.71 + 1.33 * k)
			_plate(Vector3(cx,0.26,0.093), Vector3(1.296,0.38,0.053), SEAL, 0.036)
			_plate(Vector3(cx,0.26,0.146), Vector3(1.23,0.28,0.03), STEEL, 0.029)
			for slot in 8:
				_plate(Vector3(cx + (slot - 3.5) * 0.119,0.25,0.176), Vector3(0.051,0.164,0.014), SEAL, 0.014, 0.4)
	_plate(Vector3(-4.75, 4.13, -0.13), Vector3(3.83, 0.17, 0.2), CLAY)
	for x: float in [3.56, 5.92]:
		_plate(Vector3(x, 2.06, 0.264), Vector3(0.091, 1.17, 0.041), SEAL)


func _awning(z: float) -> void:
	frame = Transform3D(Basis.IDENTITY, Vector3(0, 0, z + 2.4))
	_plate(Vector3(0, 3.221, 0.032), Vector3(5.56, 0.225, 0.198), SEAL, 0.043)
	_plate(Vector3(0, 3.247, 0.23), Vector3(5.41, 0.12, 0.022), CLAY)
	for side: float in [-1, 1]:
		var x := 2.4 * side
		_plate(Vector3(x, 1.56, -0.08), Vector3(0.186, 3.15, 0.165), STEEL, 0.032)
		for y: float in [0.23, 1.12, 2.97]:
			_plate(Vector3(x, y, -0.12), Vector3(0.252, 0.25, 0.24), SEAL, 0.044)
			_plate(Vector3(x, y, 0.12), Vector3(0.17, 0.091, 0.019), SAFETY)
		_plate(Vector3(side * 1.71, 3.19, 0.254), Vector3(0.91, 0.056, 0.028), WARM)
		_plate(Vector3(side * 2.51, 3.27, 0.251), Vector3(0.19, 0.056, 0.028), WHITE)
	# Dust grate, with paired access hatches for emptying the sand box.
	frame = Transform3D(Basis(Vector3.RIGHT, -PI / 2), Vector3(0, 0, z + 1.67))
	for side: float in [-1, 1]:
		_plate(Vector3(side * 0.75, 0, -0.033), Vector3(1.48, 2.38, 0.061), SEAL, 0.087)
		for i in 3:
			var x := side * (0.25 + i * 0.48)
			for k in 17:
				_plate(Vector3(x, (k - 8) * 0.134, 0.028), Vector3(0.433, 0.064, 0.024), STEEL)
			_plate(Vector3(x + side * 0.229, 0, 0.028), Vector3(0.032, 2.32, 0.027), EDGE)
		for k in 3:
			_plate(Vector3(side * 1.42, -0.8 + k * 0.81, 0.052), Vector3(0.032, 0.45, 0.009), SAFETY)


func _receiver(center: Vector3) -> void:
	var dish := Basis.from_euler(Vector3(-0.85, 0.6, 0))
	for i in 20:
		var turn := dish * Basis(Vector3.UP, (i + 0.5) * TAU / 20.0)
		frame = Transform3D(turn, center)
		_plate(Vector3(0, 0.257, 1.639), Vector3(0.543, 0.088, 0.087), STEEL)
		# Rear stiffeners follow the conical receiver. Four on the
		# listening side converge at the feed horn.
		frame = Transform3D(turn * Basis(Vector3.RIGHT, -0.368), center + turn * Vector3(0, -0.306, 0.243))
		_plate(Vector3(0, -0.016, 0), Vector3(0.052, 0.092, 1.558), EDGE)
		if i % 5 == 0:
			frame = Transform3D(turn * Basis(Vector3.RIGHT, 0.59), center + turn * Vector3(0, 1.4, 0))
			_plate(Vector3(0, 0, 0), Vector3(0.042, 0.041, 2.012), STEEL)
	frame = Transform3D(dish, center)
	_plate(Vector3(0, 1.409, -0.14), Vector3(0.29, 0.38, 0.28), STEEL, 0.071)
	_plate(Vector3(0, 1.25, -0.17), Vector3(0.34, 0.056, 0.34), CLAY)
