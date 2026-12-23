extends "res://scripts/environment/civic_kit.gd"
## The surviving municipal fittings in Meridian Square. Coordinates are
## relative to the memorial at paving level. None adds a collider.
const TIMBER := Color("8f5b35")
const END_GRAIN := Color("573c31")
const STONE := Color("a39884")


func build(parent: Node, origin: Vector3) -> void:
	_memorial()
	for x: float in [-10,10]:
		for z: float in [-6.5,6.5]:
			_planter(Vector3(x,0,z))
	_kiosk(parent,origin)
	_shelter(parent,origin)
	_metro()
	var node := MeshInstance3D.new()
	node.name = "MeridianSquare"
	node.mesh = _finish()
	node.position = origin
	parent.add_child(node)


func _memorial() -> void:
	for i in 12:
		var turn := Basis(Vector3.UP,(i+0.5)*TAU/12)
		frame = Transform3D(turn,turn.z * (5.0*cos(PI/12)))
		_plate(Vector3(0,0.411,-0.009),Vector3(2.552,0.421,0.036),STEEL,0.051)
		_plate(Vector3(0,0.417,0.026),Vector3(2.445,0.316,0.035),JADE,0.038)
		_plate(Vector3(0,0.417,0.061),Vector3(2.276,0.046,0.018),BRONZE)
		_plate(Vector3(0,0.409,0.078),Vector3(0.237,0.237,0.044),BRONZE,0.026,PI/4)
		_plate(Vector3(0,0.409,0.121),Vector3(0.147,0.147,0.018),SEAL,0.011,PI/4)
		_plate(Vector3(0,0.118,-0.021),Vector3(2.604,0.117,0.086),SEAL)
		_plate(Vector3(0,0.708,-0.29),Vector3(2.605,0.211,0.393),STONE,0.027)
		_plate(Vector3(0,0.721,0.102),Vector3(2.534,0.035,0.013),BRONZE)
	for i in 4:
		frame = Transform3D(Basis(Vector3.UP,i*PI/2),Vector3.ZERO)
		# Keep the two dated inscriptions on the stone. The side plates
		# turn the city's crest towards the two flanking approaches.
		for x: float in [-1.061,1.061]:
			_plate(Vector3(x,1.51,1.198),Vector3(0.123,1.286,0.093),BRONZE,0.016)
		for y: float in [0.898,2.009]:
			_plate(Vector3(0,y,1.184),Vector3(2.442,0.123,0.099),SEAL)
			_plate(Vector3(0,y,1.282),Vector3(2.426,0.051,0.017),BRASS)
		if i%2:
			_crest(0,1.454,1.204,0.882)
		_plate(Vector3(0,2.194,0.329),Vector3(2.533,0.16,0.974),STONE,0.033)
		_plate(Vector3(0,2.319,0.23),Vector3(1.873,0.109,0.711),SEAL)
		_plate(Vector3(0,2.487,0.186),Vector3(1.487,0.271,0.568),JADE)
		_plate(Vector3(0,2.671,0.204),Vector3(1.327,0.133,0.465),BRONZE)
		# Follow the obelisk taper with rising brass flutes.
		frame = frame * Transform3D(Basis(Vector3.RIGHT,-0.02333),Vector3(0,2.2,0.53))
		for k in range(-2,3):
			var h := 8.6 - 2.33*absf(k)
			_plate(Vector3(k*0.139,h*0.5+0.48,-0.014),Vector3(0.063,h,0.047),BRONZE)
		for y: float in [8.938,9.61,9.879]:
			_plate(Vector3(0,y,-0.021),Vector3(0.806,0.083,0.102),BRONZE)
		_plate(Vector3(0,9.281,-0.018),Vector3(0.617,0.485,0.057),SEAL)
		_plate(Vector3(0,9.281,0.038),Vector3(0.12,0.376,0.043),MICA,0.044)


func _planter(center: Vector3) -> void:
	frame = Transform3D(Basis(Vector3.RIGHT,-PI/2),center)
	_plate(Vector3(0,0,0.897),Vector3(2.857,2.857,0.049), Color("342920"),0.061)
	for side in 4:
		frame = Transform3D(Basis(Vector3.UP,side*PI/2),center)
		_plate(Vector3(0,0.903,1.381),Vector3(3.217,0.148,0.247),STONE,0.021)
		_plate(Vector3(0,0.783,1.595),Vector3(3.21,0.085,0.039),BRONZE)
		_plate(Vector3(0,0.128,1.588),Vector3(3.223,0.181,0.046),SEAL)
		_plate(Vector3(0,0.455,1.599),Vector3(1.346,0.306,0.046),STEEL,0.063)
		for j in 11:
			_plate(Vector3((j-5)*0.105,0.455,1.644),Vector3(0.057,0.201,0.012),CHAR,0.02)
		frame = frame * Transform3D(Basis(Vector3.RIGHT,-PI/2),Vector3(0,0.928,0))
		for j in 9:
			_plate(Vector3((j-4)*0.287,-1.053,0),Vector3(0.151,0.497,0.041),SEAL,0.039)
		_plate(Vector3(0,-0.88,0.039),Vector3(2.463,0.056,0.016),BRONZE)


func _kiosk(parent: Node, origin: Vector3) -> void:
	# Shutter facing the station. The side carries the paper's masthead
	# and map cases framed in rolled green enamel.
	var pos := Vector3(12,0,-1)
	for i in 4:
		var rot := Basis(Vector3.UP,i*PI/2)
		var d := 1.0 if i%2==0 else 1.2
		var w := 2.0 if i%2 else 2.4
		frame = Transform3D(rot,pos + rot.z*d)
		for s: float in [-1,1]:
			_plate(Vector3(s*(w/2-0.074),1.34,-0.015),Vector3(0.143,2.642,0.142),JADE,0.034)
			_plate(Vector3(s*(w/2-0.074),1.35,0.126),Vector3(0.042,2.497,0.021),BRONZE)
		_plate(Vector3(0,0.278,0),Vector3(w-0.145,0.416,0.061),JADE)
		_plate(Vector3(0,0.493,0),Vector3(w-0.145,0.066,0.129),BRONZE)
		_plate(Vector3(0,2.368,0),Vector3(w-0.153,0.357,0.115),CHAR,0.028)
		_plate(Vector3(0,2.539,0.114),Vector3(w-0.253,0.025,0.024),MICA)
		if i != 2:
			_plate(Vector3(0,1.354,0),Vector3(w-0.35,1.424,0.059),SEAL,0.039)
			for j in 3:
				var x := (j-1)*(w-0.34)/3.0
				_plate(Vector3(x,1.358,0.057),Vector3((w-0.424)/3,1.32,0.02),STEEL)
				for row in 6:
					_plate(Vector3(x,1.819-row*0.181,0.077),Vector3((w-0.777)/3,0.068,0.014),BRONZE if row==0 else EDGE)
		frame.origin += origin
		_stencil(parent,Vector3(0,2.364,0.129),"GAZETTE",0.196)


func _shelter(parent: Node, origin: Vector3) -> void:
	frame = Transform3D(Basis.IDENTITY,Vector3(-8,0,11.1))
	_plate(Vector3(0,2.438,0.594),Vector3(3.9,0.249,0.103),JADE,0.058)
	_plate(Vector3(0,2.363,0.696),Vector3(3.726,0.028,0.017),MICA)
	for s: float in [-1,1]:
		_plate(Vector3(s*1.691,1.212,-0.539),Vector3(0.094,2.406,0.093),BRONZE)
		_plate(Vector3(s*1.394,1.496,-0.529),Vector3(0.435,1.003,0.072),STONE,0.026)
		for j in 7:
			_plate(Vector3(s*1.394,1.754-j*0.104,-0.456),Vector3(0.314,0.046,0.018),SEAL)
	frame.origin += origin
	_stencil(parent,Vector3(0,2.477,0.711),"42    /    MERIDIAN SQUARE",0.155)
	frame = Transform3D(Basis(Vector3.UP,PI),Vector3(-8,0,10.53))
	_plate(Vector3(0,1.294,0),Vector3(3.551,1.75,0.036),JADE,0.063)
	_plate(Vector3(0,1.345,0.034),Vector3(3.324,1.399,0.025),NAVY,0.048)
	_plate(Vector3(0,1.317,0.058),Vector3(2.877,0.049,0.012),BRASS)
	for i in 7:
		_plate(Vector3(-1.389+i*0.462,1.317,0.069),Vector3(0.135,0.135,0.014),MICA if i==3 else WHITE,0.04)
	frame.origin += origin
	_stencil(parent,Vector3(0,1.709,0.078),"42   /   MERIDIAN",0.279)
	_stencil(parent,Vector3(0,0.927,0.078),"PARK      /      SQUARE      /      DEPOT",0.113)


func _metro() -> void:
	frame = Transform3D(Basis.IDENTITY,Vector3(-11.5,0,-9))
	for s: float in [-1,1]:
		_plate(Vector3(s*2.35,1.49,1.486),Vector3(0.29,2.935,0.14),JADE)
		_plate(Vector3(s*2.35,1.94,1.62),Vector3(0.097,1.644,0.07),MICA,0.041)
		_plate(Vector3(s*1.519,3.207,1.48),Vector3(1.857,0.278,0.133),JADE)
		for k in 3:
			_plate(Vector3(s*1.519,3.139+k*0.067,1.611),Vector3(1.796-0.378*k,0.039,0.031),BRONZE)
		_plate(Vector3(s*0.586,3.644,1.461),Vector3(0.09,0.964,0.136),BRONZE)


func _slat(p: Vector3, size: Vector3, color: Color, clip := 0.0) -> void:
	_plate(p,size,color,clip,0.0,true)


func seat() -> ArrayMesh:
	for x: float in [-0.678,0.678]:
		_slat(Vector3(x,0.198,-0.19),Vector3(0.127,0.449,0.38),STEEL,0.033)
		_slat(Vector3(x,0.069,-0.245),Vector3(0.211,0.087,0.49),SEAL,0.031)
		_slat(Vector3(x,0.428,-0.282),Vector3(0.101,0.878,0.072),STEEL,0.014)
	for i in 4:
		_slat(Vector3(0,0.524+i*0.109,-0.276),Vector3(1.784,0.087,0.075),TIMBER if i!=1 else END_GRAIN,0.021)
		_slat(Vector3(0,0.445,-0.164+i*0.129),Vector3(1.794,0.059,0.115),TIMBER,0.019)
	for x: float in [-0.848,0.848]:
		_slat(Vector3(x,0.519,-0.224),Vector3(0.065,0.197,0.087),STEEL)
		_slat(Vector3(x,0.519,0.143),Vector3(0.065,0.197,0.081),STEEL)
		_slat(Vector3(x,0.631,-0.239),Vector3(0.091,0.063,0.498),BRONZE,0.017)
	return _finish()
