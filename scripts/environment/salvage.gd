extends "res://scripts/environment/weathered_kit.gd"
## Expedition markings on the last two vehicles in the basin. These are
## rigid overlays on the existing tilted collision bodies, in their frames.
const DARK := Color("242423")
const OCHRE := Color("b27636")
const OXIDE := Color("964123")


func truck(parent: Node, pose: Transform3D) -> void:
	frame = pose.translated_local(Vector3(0, 0, 3.6))
	_plate(Vector3(0, 0.73, 0), Vector3(2.48, 0.24, 0.19), STEEL, 0.078)
	_plate(Vector3(0, 1.98, 0.057), Vector3(0.065, 0.64, 0.047), SEAL)
	_plate(Vector3(0, 2.39, 0), Vector3(2.35, 0.14, 0.21), OCHRE, 0.049)
	for s: float in [-1,1]:
		_plate(Vector3(0.9 * s, 0.76, 0.19), Vector3(0.39,0.047,0.013), SAFETY)
		_plate(Vector3(0.89 * s, 1.48, 0.014), Vector3(0.36,0.081,0.06), SEAL)
		# Local X runs towards the rear on the passenger side.
		frame = pose * Transform3D(Basis(Vector3.UP,s * PI / 2), Vector3(s * 1.15, 0, 2.6))
		_plate(Vector3(0, 1.37, 0.0), Vector3(1.86, 0.52, 0.051), SEAL, 0.068)
		_plate(Vector3(0, 1.37, 0.051), Vector3(1.79, 0.457, 0.037), OCHRE, 0.061)
		_plate(Vector3(s * 0.57, 1.52, 0.088), Vector3(0.24,0.056,0.049), SEAL)
		_plate(Vector3(s * 0.71, 0.815, 0.0), Vector3(0.43,0.11,0.22), STEEL)
		_plate(Vector3(-s * 0.83, 1.97, 0.01), Vector3(0.11,0.38,0.29), STEEL, 0.041)
		_plate(Vector3(-s * 0.81, 2.02, 0.296), Vector3(0.17,0.289,0.06), DARK, 0.034)
		_plate(Vector3(s * 0.48, 2.0, 0.02), Vector3(0.056,0.611,0.04), SEAL)
		_plate(Vector3(s * 3.5, 1.11, 0.119), Vector3(4.56,0.28,0.067), STEEL)
		for k in 5:
			var x := s * (1.5 + k)
			_plate(Vector3(x, 1.91, 0.116), Vector3(0.072, 1.68, 0.046), SEAL)
			_plate(Vector3(x, 1.38, 0.162), Vector3(0.141, 0.22, 0.035), EDGE, 0.027)
			_plate(Vector3(x, 1.13, 0.186), Vector3(0.59, 0.05, 0.017), WHITE if k % 2 else SAFETY)
		for axle: float in [0.2,3.0,4.8]:
			_plate(Vector3(s * axle, 0.5, 0.154), Vector3(0.33, 0.33, 0.067), DARK, 0.126)
			for i in 6:
				var a := i * TAU / 6
				_plate(Vector3(s * axle + cos(a) * 0.228,0.5 + sin(a) * 0.228,0.179), Vector3(0.046,0.046,0.023), EDGE, 0.02)
		frame = pose.translated_local(Vector3(0, 0, 3.6))
	_mount(parent, "Hauler")


func wreck(parent: Node, body: Transform3D, wing: Transform3D, engines: Array[Transform3D]) -> void:
	for side: float in [-1,1]:
		frame = body * Transform3D(Basis(Vector3.UP, side * PI / 2), Vector3(2.5 * side,0,0))
		for bay in 5:
			var x := (bay - 2) * 2.29 * side
			if bay == 1 and side < 0:
				continue
			_plate(Vector3(x,0.35,0), Vector3(2.25,2.36,0.055), DARK, 0.28)
			_plate(Vector3(x,0.35,0.055), Vector3(2.13,2.25,0.065), OXIDE if bay == 3 else STEEL, 0.245)
			if bay == 3:
				_stencil(parent, Vector3(x,0.57,0.131), "27", 0.96)
			else:
				_plate(Vector3(x,0.75,0.12), Vector3(1.69,0.85,0.046), SEAL, 0.122)
				for j in 5:
					_plate(Vector3(x,0.43 + j * 0.16,0.166), Vector3(1.5,0.067,0.077), STEEL)
			_plate(Vector3(x,-0.33,0.12), Vector3(2.11,0.11,0.013), DARK if bay == 0 else WHITE)
	# Interrupted wing paint helps the broken silhouette read across the wash.
	frame = wing * Transform3D(Basis(Vector3.RIGHT,-PI / 2), Vector3(0,0.175,0))
	for i in 3:
		_plate(Vector3(-4.73 + i * 0.58, 0, 0), Vector3(0.37,2.97,0.019), WHITE if i == 2 else OXIDE)
	frame = body * Transform3D(Basis(Vector3.UP, PI), Vector3(0,0,-6.0))
	_plate(Vector3(0,-0.16,0),Vector3(2.49,2.81,0.08),DARK,0.27)
	_plate(Vector3(0,-0.2,0.08),Vector3(2.25,2.51,0.097),STEEL,0.22)
	_plate(Vector3(0,0.29,0.177),Vector3(1.84,1.13,0.032),SEAL,0.125)
	for k in 6:
		_plate(Vector3(0,-0.146 + k * 0.169,0.209),Vector3(1.61,0.091,0.075),STEEL,0.025,0.042 if k > 3 else 0.0)
	for i in 6:
		_plate(Vector3((i-2.5)*0.289,-0.49,0.177),Vector3(0.153,0.22,0.023),SAFETY,0.0,-0.48)
	for engine in engines:
		frame = engine * Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(0,-1.404,0))
		_plate(Vector3(0,0,0), Vector3(1.642,1.642,0.015), DARK, 0.49)
		for i in 16:
			var a := TAU * i / 16
			var spoke := Vector3(cos(a),sin(a),0)
			_plate(spoke * 0.789, Vector3(0.164,0.317,0.091), STEEL,0.018,a)
			_plate(spoke * 0.425 + Vector3.BACK * 0.016, Vector3(0.45,0.132,0.033), SEAL,0.005,a+0.32)
		_plate(Vector3(0,0,0.048), Vector3(0.542,0.542,0.153), STEEL,0.163)
		_plate(Vector3(0,0,0.201), Vector3(0.379,0.379,0.021), DARK,0.115)
	frame = body * Transform3D(Basis(Vector3.RIGHT,-PI / 2),Vector3(0,1.7,0))
	for i in 4:
		_plate(Vector3(0,i*2.8-4.2,0), Vector3(4.76,2.68,0.061), DARK,0.19)
		_plate(Vector3(0,i*2.8-4.2,0.061), Vector3(4.59,2.58,0.029), STEEL,0.159)
		for s: float in [-1,1]:
			_plate(Vector3(s * 1.88,i*2.8-4.2,0.09), Vector3(0.34,2.55,0.022), OXIDE)
	_mount(parent, "WreckFairings")


func _mount(parent: Node, label_name: String) -> void:
	var trim := MeshInstance3D.new()
	trim.mesh = _finish()
	trim.name = label_name
	parent.add_child(trim)
