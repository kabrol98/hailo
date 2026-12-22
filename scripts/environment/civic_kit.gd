extends "res://scripts/environment/weathered_kit.gd"
## Meridian had a public works department before the evacuation. The same
## stepped sunburst is cast into the bronze on the arcade and the precinct.
const NAVY := Color("1f3b58")
const BRONZE := Color("b8824f")
const BRASS := Color("ebc68a")
const JADE := Color("275555")
const ASH := Color("272120")
const CHAR := Color("161616")
const GLAZE := Color("1a303b")
const MICA := Color(1.0,0.61,0.27,0.41)


func _crest(x: float, y: float, z: float, size: float) -> void:
	_plate(Vector3(x,y,z),Vector3(0.81,0.81,0.043) * size,BRONZE,0.13 * size,PI/4)
	_plate(Vector3(x,y,z + 0.041 * size),Vector3(0.71,0.71,0.024) * size,NAVY,0.11 * size,PI/4)
	var front := z + 0.064 * size
	for k in range(-2,3):
		var angle := -k * 0.362
		var p := Vector3(-0.224*sin(angle),0.224*cos(angle)-0.061,0)
		_plate(Vector3(x,y,front) + p * size, Vector3(0.038,0.209,0.026) * size, BRASS,0,angle)
	_plate(Vector3(x,y,front),Vector3(0.55,0.064,0.03) * size,BRASS)
	for i in 3:
		_plate(Vector3(x,y - (i+1)*0.082*size,front),Vector3(0.39-i*0.104,0.046,0.022) * size,BRONZE)


func station(parent: Node, b: Dictionary, level: String) -> void:
	var front: float = b.z + b.hz + b.t * 0.5
	for wall in 2:
		var rot := Basis(Vector3.UP,PI/2 * wall)
		var face := Vector3(0,b.y0,front) if wall == 0 else Vector3(b.hx+b.t*0.5,b.y0,b.z)
		frame = Transform3D(rot,face)
		for s: float in [-1,1]:
			var x := s * (5.14 if wall == 0 else 2.455)
			if wall == 0:
				_grille(6.6*s)
				_grille(3.6*s)
				_plate(Vector3(x,2,0),Vector3(1.047,2.57,0.056),NAVY,0.109)
				_plate(Vector3(x,2.078,0.054),Vector3(0.946,2.171,0.033),SEAL,0.071)
				_crest(x,2.269,0.088,0.855)
				_stencil(parent,Vector3(x,1.575,0.098),"14",0.419)
				for k in 3:
					_plate(Vector3(x,1.25-k*0.113,0.088),Vector3(0.672,0.043,0.021),BRONZE)
			else:
				_grille(3.8*s)
			# Continuous datum and short runs of bronze rail on either
			# side of the opening. No projection into the doorway.
			var p := Vector3(5.34*s if wall == 0 else 3.92*s,0.851,0)
			var half := 3.23 if wall == 0 else 2.049
			_plate(p,Vector3(half*2,0.284,0.07),NAVY)
			_plate(p+Vector3(0,0.128,0.068),Vector3(half*2,0.038,0.033),BRONZE)
			for edge: float in [-1,1]:
				_plate(p+Vector3(edge*(half-0.171),-0.029,0.068),Vector3(0.083,0.164,0.195),STEEL)
			_plate(p+Vector3(0,-0.029,0.261),Vector3(half*2-0.162,0.073,0.055),BRONZE)
			_plate(Vector3(p.x,3.449,0),Vector3(half*2,0.114,0.14),STEEL)
			_plate(Vector3(p.x,3.485,0.139),Vector3(half*2,0.051,0.029),BRONZE)
	frame = Transform3D(Basis.IDENTITY,Vector3(0,b.y0,front))
	for s: float in [-1,1]:
		for i in 3:
			_plate(Vector3(s*(2.409+0.114*i),4.094,0.336),Vector3(0.066,0.676-i*0.154,0.138),BRASS)
		_plate(Vector3(s*5.565,4.087,0.339),Vector3(5.587,0.04,0.015),BRONZE)
		_plate(Vector3(s*5.565,4.102,0.353),Vector3(5.101,0.022,0.015),LIGHT)
	# Fastened fascia cap. The name and jambs come from the station kit.
	_plate(Vector3(0,4.51,0),Vector3(5.406,0.132,0.643),NAVY,0.063)
	_plate(Vector3(0,4.561,0.637),Vector3(5.284,0.035,0.022),BRASS)
	_booking(parent,b)
	super(parent,b,level)


func _grille(x: float) -> void:
	for s: float in [-1,1]:
		_plate(Vector3(x+s*0.741,2.1,0),Vector3(0.11,1.521,0.171),STEEL,0.021)
		_plate(Vector3(x+s*0.726,2.1,0.17),Vector3(0.045,1.402,0.029),EDGE)
		_plate(Vector3(x,2.1+s*0.629,0.039),Vector3(1.419,0.072,0.104),EDGE)
		_plate(Vector3(x,2.1+s*0.437,0.106),Vector3(1.392,0.045,0.038),STEEL)
	_plate(Vector3(x,2.89,0),Vector3(1.88,0.118,0.38),NAVY,0.033)
	_plate(Vector3(x,2.923,0.377),Vector3(1.819,0.039,0.018),BRONZE)
	for u in 6:
		_plate(Vector3(x-0.6+u*0.24,2.1,0.099),Vector3(0.027,1.244,0.009),EDGE)


func arcade(parent: Node, center: Vector3, clearance: float, wrecks: Array) -> void:
	for site: Array in wrecks:
		var rubble: Vector3 = site[0] + Vector3(1.8,0.25,0.5)
		var rot := Basis.from_euler(Vector3(0,0.6,0.1))
		frame = Transform3D(rot * Basis(Vector3.RIGHT,-PI/2),rubble)
		for i in 7:
			_plate(Vector3((i-3)*0.31,0,0.249),Vector3(0.22,1.663,0.13),ASH if i%3 else CHAR,0.02)
		for s: float in [-1,1]:
			_plate(Vector3(0,s*0.534,0.365),Vector3(2.436,0.071,0.112),STEEL,0,0.16*s)
			frame = Transform3D(rot * Basis(Vector3.UP,PI/2-s*PI/2),rubble)
			_plate(Vector3(0,0,0.782),Vector3(2.194,0.453,0.052),CHAR)
			for j in 9:
				_plate(Vector3((j-4)*0.233,0,0.833),Vector3(0.17,0.403,0.043),ASH)
			frame = Transform3D(rot * Basis(Vector3.RIGHT,-PI/2),rubble)
	for s: float in [-1,1]:
		var front := center + Vector3.BACK * s * 14.0
		frame = Transform3D(Basis(Vector3.UP,0.0 if s > 0 else PI),front)
		_marquee(parent,clearance)
		frame = Transform3D(Basis(Vector3.UP,-PI/2*s),center + Vector3.RIGHT * s * 6.0)
		_gallery()
	# Barrel ribs have stepped ends to continue the vertical shop piers.
	frame = Transform3D(Basis(Vector3.RIGHT,PI/2),center+Vector3.UP*4.404)
	for i in range(-2,3):
		var z := 5.5*i
		_plate(Vector3(0,z,0),Vector3(11.98,0.219,0.168),ASH)
		_plate(Vector3(0,z,0.167),Vector3(11.79,0.093,0.025),BRONZE)
		for s: float in [-1,1]:
			_plate(Vector3(3.8*s,z,0.19),Vector3(1.664,0.357,0.117),CHAR,0.052)
			_plate(Vector3(3.8*s,z,0.306),Vector3(1.447,0.211,0.007), MICA if (i+s) != 0 else ASH)
	for s: float in [-1,1]:
		_plate(Vector3(1.789*s,0,0),Vector3(0.195,27.58,0.082),SEAL)
		_plate(Vector3(1.789*s,0,0.081),Vector3(0.045,27.58,0.017),BRONZE)
	var node := MeshInstance3D.new()
	node.name = "Halvorsen"
	node.mesh = _finish()
	parent.add_child(node)


func _marquee(parent: Node, low: float) -> void:
	var width := 13.311
	_plate(Vector3(0,3.847,0.249),Vector3(13.218,1.229,0.504),JADE,0.106)
	for i in 3:
		var reach := 0.937 - 0.129*i
		_plate(Vector3(0,low+0.109+0.086*i,0.201),Vector3(width-i*0.139,0.083,reach),BRONZE,0.032)
		_plate(Vector3(0,low+0.113+0.086*i,0.2+reach),Vector3(width-0.22-i*0.139,0.024,0.016),MICA if i == 0 else BRASS)
	_plate(Vector3(0,4.487,-0.02),Vector3(13.631,0.171,1.261),CHAR,0.058)
	_plate(Vector3(0,4.535,1.239),Vector3(13.487,0.042,0.033),BRASS)
	_plate(Vector3(0,3.873,0.75),Vector3(7.72,0.884,0.234),BRONZE,0.218)
	_plate(Vector3(0,3.872,0.982),Vector3(7.619,0.774,0.081),CHAR,0.182)
	_stencil(parent,Vector3(0,3.885,1.073),"H A L V O R S E N    A R C A D E",0.401)
	_crest(0,5.001,0.127,0.771)
	for s: float in [-1,1]:
		for i in 5:
			var x := (4.106+i*0.385)*s
			var height := 0.763-0.101*i
			_plate(Vector3(x,3.896,0.75),Vector3(0.197,height,0.241),BRONZE,0.083)
			_plate(Vector3(x,3.896,0.991),Vector3(0.07,height*0.783,0.025),MICA,0.03)
		var post := 6.262*s
		_plate(Vector3(post,1.651,0),Vector3(0.55,3.188,0.437),JADE,0.07)
		for x: float in [-0.182,0.0,0.182]:
			_plate(Vector3(post+x,1.941,0.431),Vector3(0.081,2.375,0.11),BRONZE)
		_plate(Vector3(post,1.951,0.539),Vector3(0.068,1.938,0.024),MICA)
		_plate(Vector3(post,0.445,0.409),Vector3(0.59,0.828,0.199),CHAR,0.044)
		_plate(Vector3(post,0.847,0.599),Vector3(0.589,0.093,0.047),BRONZE)
	# Tall oxidised piers break the brickwork into three shop bays.
	for x: float in [-5.829,-2,2,5.829]:
		_plate(Vector3(x,10.84,0),Vector3(0.451,12.169,0.189),JADE)
		for i in 3:
			_plate(Vector3(x-0.142+i*0.142,10.63,0.189),Vector3(0.059,11.583,0.081),BRONZE)
	for row in 3:
		var height := 6.6+row*3.4
		for x: float in [-4,0,4]:
			_plate(Vector3(x,height-1.038,0),Vector3(1.986,0.156,0.321),STEEL)
			_plate(Vector3(x,height+1.033,0),Vector3(1.982,0.185,0.219),BRONZE)
			for edge: float in [-1,1]:
				_plate(Vector3(x+0.854*edge,height,0),Vector3(0.136,1.946,0.098),ASH)
			if row > 0:
				for i in 2:
					_plate(Vector3(x-0.484+0.71*i,height,0.04),Vector3(0.06,1.915,0.11),SEAL,0,0.11 if i == 0 else 0.0)


func _gallery() -> void:
	for i in range(-2,3):
		var x := 5.5*i
		var closed := i==0 or i==2
		_plate(Vector3(x,1.643,0),Vector3(4.706,2.772,0.099),ASH)
		_plate(Vector3(x,1.67,0.098),Vector3(4.49,2.52,0.033),CHAR)
		if closed:
			for j in 16:
				_plate(Vector3(x,0.462+j*0.16,0.13),Vector3(4.469,0.106,0.04),ASH if j%3 else STEEL)
		else:
			for j in 4:
				_plate(Vector3(x-1.632+1.086*j,1.665,0.13),Vector3(1.027,2.391,0.025),GLAZE if i<0 else CHAR)
				_plate(Vector3(x-2.169+1.086*j,1.668,0.149),Vector3(0.071,2.419,0.066),STEEL)
			_plate(Vector3(x,2.38,0.158),Vector3(4.461,0.084,0.066),BRONZE)
			for j in 3:
				_plate(Vector3(x+0.14*j,0.85+j*0.502,0.225),Vector3(4.087,0.184,0.094),
					ASH if j%2 else STEEL,0.02,0.19 if j==0 else -0.146)
		_plate(Vector3(x,3.363,0),Vector3(5.304,0.583,0.326),JADE)
		_plate(Vector3(x,3.086,0.324),Vector3(5.301,0.075,0.025),BRONZE)
		_plate(Vector3(x,0.214,0.064),Vector3(4.85,0.299,0.303),SEAL)
	for j in 6:
		var x := -13.75+j*5.5
		_plate(Vector3(x,2.12,0),Vector3(0.48,4.258,0.386),JADE)
		_plate(Vector3(x,2.26,0.384),Vector3(0.247,2.847,0.071),BRONZE)
		_plate(Vector3(x,2.26,0.454),Vector3(0.098,1.54,0.041),MICA if j in [1,3,5] else CHAR)
		_plate(Vector3(x,0.474,0.376),Vector3(0.49,0.977,0.113),SEAL)
		for i in 3:
			_plate(Vector3(x,3.824+i*0.181,0.376),Vector3(0.545+i*0.379,0.172,0.094+i*0.123),BRONZE)


# Clad only the solid posts. The barricaded openings stay at their full
# height, both above and below the player's line of fire.
func watch_room(top: float, z1: float) -> void:
	for side in 2:
		var outside := Basis(Vector3.UP,PI/2*side)
		var mid := Vector3(5.1,top,z1) if side==0 else Vector3(9.0,top,z1-6.0)
		var span := 8.2 if side==0 else 12.0
		var pitch := 2.4 if side==0 else 3.8
		for sign_z: float in [-1,1]:
			var normal := outside.z*sign_z
			frame = Transform3D(Basis(Vector3.UP.cross(normal),Vector3.UP,normal),mid+normal*0.2)
			for k in 4:
				var x := (k-1.5)*pitch
				_plate(Vector3(x,1.64,-0.01),Vector3(0.464,2.552,0.082),NAVY,0.031)
				_plate(Vector3(x,1.676,0.071),Vector3(0.226,2.204,0.047),STEEL,0.067)
				for y: float in [0.746,2.582]:
					_plate(Vector3(x,y,0.117),Vector3(0.126,0.118,0.024),EDGE,0.033)
			for y: float in [0.924,2.447]:
				_plate(Vector3(0,y,0.001),Vector3(span,0.114,0.13),SEAL)
				_plate(Vector3(0,y,0.129),Vector3(span-0.078,0.033,0.036),BRONZE)
			if sign_z > 0:
				_plate(Vector3(0,3.34,0.248),Vector3(span+0.482,0.232,0.113),NAVY)
				_plate(Vector3(0,3.271,0.358),Vector3(span+0.381,0.042,0.024),BRASS)
				for i in range(-1,2):
					_plate(Vector3(i*pitch,2.953,0),Vector3(pitch-0.433,0.179,0.285),STEEL)
					_plate(Vector3(i*pitch,2.908,0.282),Vector3(pitch-0.628,0.032,0.023),MICA if i else SEAL)

func _booking(parent: Node, b: Dictionary) -> void:
	_locker(b.dispatch, 0, NAVY, Vector3(3.0,0.8,1.0))
	_scope_mounts(b.dispatch, 0.9, 0.7, 1.1, BRONZE)
	_locker(b.counter, PI/2, NAVY, Vector3(2.6,0.8,1.0))
	_doors(Vector3(-6.2,b.y0,b.z+b.hz-0.8), PI, 5, 0.6, JADE, BRONZE)
	# Frame the nine original bars, which run along the cell's east wall.
	var at := Vector3(-5.6,b.y0,b.z-b.hz+1.9)
	frame = Transform3D(Basis(Vector3.UP,PI/2), at)
	for y: float in [0.26, 1.029, 2.39]:
		_plate(Vector3(0,y,-0.046),Vector3(3.351,0.096,0.098),STEEL,0.016,0,true)
	for i in 9:
		var x := (i-4)*0.4
		_plate(Vector3(x,1.3,-0.025),Vector3(0.066,2.592,0.054),STEEL,0.01,0,true)
		_plate(Vector3(x,1.029,0.052),Vector3(0.099,0.127,0.022),EDGE,0.037)
	_plate(Vector3(0,2.57,-0.08),Vector3(3.357,0.206,0.162),SEAL,0.046,0,true)
	_plate(Vector3(0,2.561,0.082),Vector3(1.012,0.21,0.037),BRONZE,0.036)
	_stencil(parent,Vector3(0,2.554,0.123),"HOLDING",0.127)
	_plate(Vector3(-0.976,1.08,-0.058),Vector3(0.508,0.357,0.122),NAVY,0.048,0,true)
	_plate(Vector3(-0.981,1.11,0.064),Vector3(0.24,0.052,0.045),BRONZE,0.017)
