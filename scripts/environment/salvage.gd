extends "res://scripts/environment/weathered_kit.gd"
## The expedition hauler and the two downed transports. Their panels fit
## the original tilted bodies, including the sections that broke loose.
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


func wreck(parent: Node, hull: Node3D, cockpit: Node3D, port: Node3D, stump: Node3D, engines: Array[Transform3D], hulk: bool) -> void:
	var body := hull.transform
	var wing := port.transform
	var paint := Color("657259") if hulk else Color("b37545")
	var stripe := SAFETY if hulk else OXIDE
	var span := 11.0 if hulk else 10.0
	for piece: Node3D in [hull, cockpit, port, stump]:
		piece.get_child(1).visible = false
	frame = body
	_plate(Vector3(0,0,-6), Vector3(5,3.4,12), paint, 0.324,0.0,true)
	_cockpit(cockpit.transform, paint)
	_wing(wing, span, 3.0, 0.35, paint, stripe)
	_wing(stump.transform, 3.0, 2.4, 0.3, STEEL, stripe)
	for side: float in [-1,1]:
		frame = body * Transform3D(Basis(Vector3.UP, side * PI / 2), Vector3(2.5 * side,0,0))
		for bay in 5:
			var x := (bay - 2) * 2.29 * side
			if bay == 1 and side < 0:
				continue
			_plate(Vector3(x,0.35,0), Vector3(2.25,2.36,0.055), DARK, 0.28)
			_plate(Vector3(x,0.35,0.055), Vector3(2.13,2.25,0.065), stripe if bay == 3 else STEEL, 0.245)
			if bay == 3:
				_stencil(parent, Vector3(x,0.57,0.131), "41" if hulk else "27", 0.96)
			else:
				_plate(Vector3(x,0.75,0.12), Vector3(1.69,0.85,0.046), SEAL, 0.122)
				for j in 5:
					_plate(Vector3(x,0.43 + j * 0.16,0.166), Vector3(1.5,0.067,0.077), STEEL)
			_plate(Vector3(x,-0.33,0.12), Vector3(2.11,0.11,0.013), DARK if bay == 0 else WHITE)
	frame = body * Transform3D(Basis(Vector3.UP, PI), Vector3(0,0,-6.0))
	_plate(Vector3(0,-0.16,0),Vector3(2.49,2.81,0.08),DARK,0.27)
	_plate(Vector3(0,-0.2,0.08),Vector3(2.25,2.51,0.097),STEEL,0.22)
	_plate(Vector3(0,0.29,0.177),Vector3(1.84,1.13,0.032),SEAL,0.125)
	for k in 6:
		_plate(Vector3(0,-0.146 + k * 0.169,0.209),Vector3(1.61,0.091,0.075),STEEL,0.025,0.042 if k > 3 else 0.0)
	for i in 6:
		_plate(Vector3((i-2.5)*0.289,-0.49,0.177),Vector3(0.153,0.22,0.023),SAFETY,0.0,-0.48)
	for engine in engines:
		_nacelle(engine,paint,stripe)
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
			_plate(Vector3(s * 1.88,i*2.8-4.2,0.09), Vector3(0.34,2.55,0.022), stripe)
	_mount(parent, "WreckFairings")


func _mount(parent: Node, label_name: String) -> void:
	var trim := MeshInstance3D.new()
	trim.mesh = _finish()
	trim.name = label_name
	parent.add_child(trim)


# The nose drove below the surface on both impacts. The sloping top and
# narrow side lights stay legible from the sand and from the raised deck.
func _cockpit(nose: Transform3D, paint: Color) -> void:
	frame = nose
	_plate(Vector3(0,0,-1.75),Vector3(4.0,2.6,3.5),STEEL,0.453,0.0,true)
	frame = nose * Transform3D(Basis(Vector3.RIGHT,-PI/2),Vector3(0,1.3,-0.134))
	_plate(Vector3(0,0,0), Vector3(3.18,3.11,0.105),SEAL,0.405)
	_plate(Vector3(0,0.937,0.105), Vector3(3.048,0.998,0.101),paint,0.19)
	_plate(Vector3(0,0.783,0.206), Vector3(2.6,0.073,0.033),WHITE)
	for side: float in [-1,1]:
		var x := side*0.742
		_plate(Vector3(x,-0.457,0.094),Vector3(1.426,1.78,0.101),EDGE,0.167)
		_plate(Vector3(x,-0.457,0.195),Vector3(1.361,1.669,0.027),SEAL,0.139)
		_plate(Vector3(x,-0.457,0.222),Vector3(1.245,1.54,0.016),Color("305064"),0.136)
		_plate(Vector3(x,0.214,0.238),Vector3(1.191,0.166,0.019),DARK,0.053)
		_plate(Vector3(x+side*0.316,-0.718,0.238),Vector3(0.037,0.933,0.021),DARK,0.0,side*0.332)
		_plate(Vector3(x,-1.389,0.105),Vector3(0.72,0.068,0.048),SAFETY)
		frame = nose*Transform3D(Basis(Vector3.UP,side*PI/2),Vector3(2*side,0,0))
		_plate(Vector3(0,0.411,0),Vector3(2.86,0.804,0.056),SEAL,0.141)
		_plate(Vector3(side*0.071,0.411,0.056),Vector3(2.441,0.62,0.031),Color("2e434a"),0.151)
		_plate(Vector3(side*0.439,0.416,0.087),Vector3(0.077,0.65,0.031),DARK,0.0,-side*0.287)
		frame = nose * Transform3D(Basis(Vector3.RIGHT,-PI/2),Vector3(0,1.3,-0.134))
	frame = nose.translated_local(Vector3(0,0,1.75))
	_plate(Vector3(0,0.49,0), Vector3(3.53,1.17,0.056),SEAL,0.209)
	for side: float in [-1,1]:
		_plate(Vector3(side*0.844,0.566,0.056),Vector3(1.597,0.78,0.018),Color("293d44"),0.116)
		_plate(Vector3(side*1.18,0.014,0.056),Vector3(0.713,0.144,0.085),EDGE,0.056)
		_plate(Vector3(side*1.18,0.014,0.141),Vector3(0.622,0.092,0.015),WARM if side<0 else DARK,0.03)


# Broken leading edge, duplex spars, service bays and exposed ribs on
# the underside. The detached section inherits its own pitch and roll.
func _wing(pose: Transform3D, span: float, depth: float, h: float, paint: Color, stripe: Color) -> void:
	frame = pose * Transform3D(Basis(Vector3.UP,-PI/2),Vector3(span*0.5,0,0))
	_plate(Vector3.ZERO,Vector3(depth,h,span),paint,0.144,0.0,true)
	for face: float in [-1,1]:
		frame = pose * Transform3D(Basis(Vector3.RIGHT,-face*PI/2),Vector3(0,h*0.5*face,0))
		var bays := ceili(span/1.47)
		var spacing := span/bays
		for j in bays:
			var x := -span*0.5+(j+0.5)*spacing
			_plate(Vector3(x,0,0), Vector3(spacing-0.042,depth-0.468,0.02),STEEL,0.08)
			_plate(Vector3(x,0,0.02), Vector3(spacing-0.129,depth-0.563,0.032),paint,0.091)
			for edge: float in [-1,1]:
				_plate(Vector3(x,edge*(depth*0.5-0.39),0.052), Vector3(spacing-0.272,0.055,0.02),SEAL)
			if face < 0.0 and j % 2 == 0:
				_plate(Vector3(x,0.045,0.052), Vector3(spacing-0.47,0.494,0.041),SEAL,0.115)
				for k in 4:
					_plate(Vector3(x,0.19-k*0.096,0.093),Vector3(spacing-0.61,0.043,0.027),EDGE)
		for s: float in [-1,1]:
			_plate(Vector3(0,s*(depth*0.5-0.152),-0.04),Vector3(span-0.02,0.118,0.095),EDGE,0.02)
		for i in (3 if span>4.0 else 1):
			_plate(Vector3(-span*0.5+0.303+i*0.512,0,0.052), Vector3(0.288,depth-0.48,0.028), WHITE if i==2 else stripe)
	frame = pose * Transform3D(Basis(Vector3.UP,-PI/2),Vector3(-span*0.5,0,0))
	_plate(Vector3.ZERO,Vector3(depth-0.294,h*0.93,0.054),SEAL,0.128)
	for i in 9:
		_plate(Vector3((i-4.0)*(depth-0.567)/9.0,0,0.054),Vector3(0.039,h*0.83,0.053),EDGE,0.0,0.39 if i%2 else -0.39)


func _nacelle(engine: Transform3D, paint: Color, stripe: Color) -> void:
	for i in 18:
		var a := i*TAU/18
		var radial := Basis(Vector3.UP,a)
		frame = engine*Transform3D(radial,radial.z*0.879)
		_plate(Vector3(0,0,0),Vector3(0.306,2.689,0.047),STEEL,0.039)
		_plate(Vector3(0,0.308,0.047),Vector3(0.277,1.181,0.027),paint,0.038)
		for band: float in [-1.203, -0.479, 1.03]:
			_plate(Vector3(0,band,0.047),Vector3(0.339,0.186,0.041),stripe if band==-0.479 else EDGE)
		for j in 3:
			_plate(Vector3(0,-0.706-0.108*j,0.047),Vector3(0.222,0.051,0.033),DARK)
