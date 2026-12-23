extends "res://scripts/environment/weathered_kit.gd"
## Breach 05. Orange maintenance marks on off-white mobile equipment.
## The awning and the equipment shells mount in the original body frames.

const PALE := Color("afa88d")
const RUST := Color("b75125")
const GAUGE := Color(0.42, 0.93, 0.62, 0.0)


static func revetment() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://scripts/environment/revetment.gdshader")
	mat.set_shader_parameter("fill", load("res://assets/environment/silt.png"))
	return mat


func station(parent: Node, b: Dictionary, level: String) -> void:
	var front: float = b.z + b.hz
	frame = Transform3D(Basis.IDENTITY, Vector3(0,0,front+2.469))
	# Bring the station number out to the front of the awning, clear of
	# the 3.1 m header. Wrap the existing uprights in telescoping sleeves.
	_plate(Vector3(0,3.357,-0.104),Vector3(5.444,0.452,0.221),SEAL,0.06,0,true)
	_plate(Vector3(0,3.566,0.117),Vector3(5.468,0.069,0.042),PALE)
	_plate(Vector3(0,3.179,0.117),Vector3(3.441,0.037,0.008),LIGHT)
	_stencil(parent,Vector3(0,3.376,0.121),PAINT[level][2],0.243)
	for side: float in [-1,1]:
		var x := 2.4*side
		_plate(Vector3(x,1.591,-0.161),Vector3(0.181,3.182,0.183),STEEL,0.021,0,true)
		_plate(Vector3(x,0.316,-0.203),Vector3(0.248,0.62,0.283),SEAL,0.041,0,true)
		for y: float in [0.591,0.803,2.876]:
			_plate(Vector3(x,y,-0.188),Vector3(0.219,0.126,0.237),RUST,0.023,0,true)
			_plate(Vector3(x,y+0.042,0.049),Vector3(0.207,0.023,0.009),WHITE)
		for i in 4:
			_plate(Vector3(side*(1.865+i*0.17),3.337,0.117),Vector3(0.095,0.274,0.028),SAFETY,0,-side*0.389)
		_plate(Vector3(x,1.54,0.021),Vector3(0.102,0.52,0.013),SEAL)
		_plate(Vector3(x,1.61,0.034),Vector3(0.054,0.238,0.012),GAUGE)
	# Ribbed tie-downs over the canvas. Their centres follow the pitch of
	# the existing awning, for an unbroken shadow over the approach.
	frame = Transform3D(Basis(Vector3.RIGHT,asin((3.36-3.17)/2.6)),Vector3(0,3.265,front+1.25))
	for k in 7:
		_plate(Vector3((k-3)*0.863,0.0,-1.28),Vector3(0.074,0.082,2.58),STEEL,0.0,0,true)
	frame = Transform3D(Basis.IDENTITY,Vector3(0,0,b.z-b.hz+0.25))
	_plate(Vector3(0,2.255,0),Vector3(8.38,0.146,0.328),STEEL,0.058)
	_plate(Vector3(0,0.721,0.263),Vector3(8.03,0.08,0.037),RUST)
	for slot in 5:
		var x := (slot-2)*1.55
		_plate(Vector3(x,2.171,0.266),Vector3(1.017,0.032,0.047),LIGHT,0.012)
		_plate(Vector3(x,0.823,0.122),Vector3(0.492,0.116,0.032),SEAL,0.024)
		for i in 4:
			_plate(Vector3(x+(i-1.5)*0.091,0.825,0.154),Vector3(0.053,0.043,0.014),GAUGE if i<=slot else EDGE)
	# The exit side faces the approach from the chamber.
	frame = Transform3D(Basis(Vector3.UP,PI),Vector3(0,0,b.z-b.hz-0.25))
	# The exterior ribs project 60 mm beyond the wall. Seat the back
	# plate against a rib, with two short rails for the outer edges.
	for y: float in [1.382, 2.611]:
		_plate(Vector3(1.9, y, 0), Vector3(2.13, 0.13, 0.063), STEEL)
	_plate(Vector3(1.9, 2, 0.062), Vector3(2.44, 1.714, 0.048), SEAL, 0.168, 0, true)
	_plate(Vector3(1.9, 2, 0.11), Vector3(2.297, 1.58, 0.073), PALE, 0.113)
	_stencil(parent, Vector3(1.9, 2.114, 0.192), "05", 1.25)
	_plate(Vector3(1.9, 1.519, 0.183), Vector3(1.682, 0.049, 0.026), RUST)
	super(parent, b.merged({"sign": ""}, true), level)


func tower(parent: Node, base: Vector3, access: Vector3, level: String) -> void:
	var idx := "E" if base.x>0 else "W"
	for k in 4:
		var rot := Basis(Vector3.UP,k*PI/2)
		frame = Transform3D(rot,base+rot.z*2.6)
		# Do not brace across the ramp or an opening beneath the platform.
		if rot.z.dot(access)<0.99:
			for j in 3:
				var x := (j-1)*1.356
				_plate(Vector3(x,5.686,0.087),Vector3(1.315,0.819,0.06),SEAL,0.091)
				_plate(Vector3(x,5.699,0.147),Vector3(1.216,0.716,0.028),RUST if j==1 else PALE,0.061)
				if j != 1:
					for i in 3:
						_plate(Vector3(x,5.814-i*0.139,0.175),Vector3(0.944,0.075,0.046),STEEL)
			_stencil(parent,Vector3(0,5.73,0.183),idx+" 05",0.337)
		_plate(Vector3(0,8.49,0.4), Vector3(6.084,0.299,0.088),STEEL)
		_plate(Vector3(0,8.553,0.488),Vector3(5.994,0.092,0.018),PALE)
		for s: float in [-1,1]:
			var x := s*2.3
			# The standard diagonal terminates here, against the slab.
			_plate(Vector3(s*1.383, 4.806, -0.319), Vector3(0.336, 0.14, 0.294), STEEL, 0.025, 0, true)
			_plate(Vector3(x*0.752,7.836,-0.248),Vector3(1.732,0.12,0.179),STEEL,0.021,-s*0.717,true)
			for y: float in [0.24,0.716,4.692,7.812]:
				_plate(Vector3(x,y,-0.19),Vector3(0.436,0.283,0.12),STEEL,0.049,0,true)
				_plate(Vector3(x,y,-0.07),Vector3(0.402,0.097,0.023),SAFETY if y<1 else EDGE)
			_plate(Vector3(s*1.898,8.428,0.488),Vector3(1.068,0.04,0.014),WARM)
	_ramp_trim(base,access,SEAL)
	super(parent,base,access,level)


# Match the two 12-sided tank shells. The central walk to the armory
# stays empty. Merge the stationary generator trim with the nearby tanks.
func utilities(parent: Node) -> void:
	for i in 2:
		var pos := Vector3(-16.2+2.3*i,1.0,2.0)
		for j in 12:
			var n := Vector3.RIGHT.rotated(Vector3.BACK,(j+0.5)*TAU/12.0)
			frame = Transform3D(Basis(Vector3.BACK,n.cross(Vector3.BACK),n),pos+n*cos(PI/12.0))
			for strap: float in [-1.77,-0.62,0.62,1.77]:
				_plate(Vector3(strap,0,-0.007),Vector3(0.196,0.551,0.053),SEAL)
				_plate(Vector3(strap,0,0.046),Vector3(0.123,0.562,0.021),EDGE)
				_plate(Vector3(strap,0,0.067),Vector3(0.065,0.568,0.012),STEEL)
			_plate(Vector3(1.561,0,-0.004),Vector3(0.141,0.529,0.021),RUST)
			_plate(Vector3(-1.551,0,-0.004),Vector3(0.131,0.529,0.021),PALE)
		for side: float in [-1,1]:
			frame = Transform3D(Basis(Vector3.UP,PI if side < 0 else 0.0),pos+Vector3.BACK*side*2.0)
			_plate(Vector3.ZERO,Vector3(1.748,1.748,0.061),STEEL,0.516)
			_plate(Vector3(0,0,0.061),Vector3(1.601,1.601,0.063),SEAL,0.481)
			_plate(Vector3(0,0,0.124),Vector3(1.442,1.442,0.044),PALE,0.448)
			_plate(Vector3(0,-0.089,0.168),Vector3(0.632,0.632,0.086),STEEL,0.177)
			_plate(Vector3(0,-0.089,0.254),Vector3(0.493,0.493,0.069),SEAL,0.149)
			_plate(Vector3(0,-0.089,0.323),Vector3(0.441,0.11,0.051),RUST,0.037,0.401)
			for j in 8:
				var a := (j+0.5)*TAU/8.0
				_plate(Vector3(0.618*cos(a),0.618*sin(a),0.168),Vector3(0.068,0.068,0.036),EDGE,0.019,a)
			_stencil(parent,Vector3(0,0.365,0.174),"F "+str(i+1),0.214)
	_generator()
	_mount(parent,"BreachUtilities")


func _generator() -> void:
	var pos := Vector3(8,0,14)
	for j in 4:
		var turn := Basis(Vector3.UP, j*PI/2)
		var end := j%2 != 0
		var width := 1.3 if end else 2.0
		frame = Transform3D(turn,pos+turn.z*(1.0 if end else 0.65))
		_plate(Vector3(0,0.782,0),Vector3(width-0.017,1.44,0.042),SEAL,0.028)
		_plate(Vector3(0,0.782,0.042),Vector3(width-0.096,1.32,0.051),PALE,0.089)
		_plate(Vector3(0,0.255,0.093),Vector3(width-0.121,0.117,0.024),RUST)
		for s: float in [-1,1]:
			_plate(Vector3(s*(width/2-0.137),0.8,0.093),Vector3(0.128,1.221,0.054),STEEL)
		var center := 0.0 if end else -0.336
		_plate(Vector3(center,0.838,0.093),Vector3(0.824,0.841,0.061),SEAL,0.053)
		for k in 8:
			_plate(Vector3(center,0.511+k*0.092,0.154),Vector3(0.73,0.05,0.046),STEEL,0.011)
		if not end:
			_plate(Vector3(0.444,0.978,0.093),Vector3(0.524,0.526,0.061),STEEL,0.043)
			_plate(Vector3(0.444,1.025,0.154),Vector3(0.438,0.297,0.031),SEAL)
			for k in 5:
				var h := 0.147+0.069*sin(k*2.0+0.414)
				_plate(Vector3(0.313+0.066*k,0.922+0.5*h,0.185),Vector3(0.047,h,0.011),GAUGE)
			_plate(Vector3(0.442,0.608,0.093),Vector3(0.383,0.128,0.074),STEEL,0.034)
	frame = Transform3D(Basis(Vector3.RIGHT,-PI/2), pos+Vector3.UP*1.8)
	_plate(Vector3.ZERO,Vector3(1.641,1.07,0.042),STEEL,0.061)
	for x: float in [-0.377,0.377]:
		_plate(Vector3(x,0,0.042),Vector3(0.709,0.709,0.035),SEAL,0.218)
		for k in 8:
			var a := k*TAU/8
			_plate(Vector3(x+cos(a)*0.176,sin(a)*0.176,0.077),Vector3(0.282,0.078,0.021),EDGE,0.039,a+0.34)


func module(parent: Node, id: String) -> void:
	frame = Transform3D(Basis.IDENTITY,Vector3(0,0,1.3))
	_plate(Vector3(0,-0.25,0.031),Vector3(1.124,2.172,0.059),SEAL,0.087)
	_plate(Vector3(0,-0.25,0.09),Vector3(0.945,2.067,0.049),RUST,0.067)
	_plate(Vector3(0,-0.25,0.139),Vector3(0.798,1.939,0.033),STEEL,0.061)
	_plate(Vector3(0,0.323,0.172),Vector3(0.578,0.492,0.034),SEAL,0.104)
	_plate(Vector3(0,0.323,0.206),Vector3(0.497,0.407,0.019),Color("2e4649"),0.081)
	_plate(Vector3(0.245,-0.302,0.172),Vector3(0.223,0.078,0.096),EDGE,0.019)
	_plate(Vector3(0,1.013,0.017),Vector3(1.25,0.354,0.089),SEAL,0.058)
	_stencil(parent,Vector3(0,1.033,0.118),id,0.196)
	_plate(Vector3(0,0.899,0.106),Vector3(0.982,0.024,0.009),WARM)
	for s: float in [-1,1]:
		_plate(Vector3(1.72*s,-0.49,0.024),Vector3(1.944,1.23,0.066),PALE,0.087)
		_plate(Vector3(1.72*s,-0.8,0.09),Vector3(1.651,0.125,0.027),RUST)
		_plate(Vector3(1.7*s,0.45,0.0),Vector3(1.635,0.758,0.056),SEAL,0.046)
		for j in 5:
			_plate(Vector3(1.7*s,0.183+j*0.142,0.089),Vector3(1.498,0.053,0.074),STEEL)
		_plate(Vector3(2.814*s,0,0.044),Vector3(0.265,2.733,0.09),STEEL,0.044)
		for y: float in [-1.116,1.1]:
			_plate(Vector3(2.814*s,y,0.134),Vector3(0.211,0.164,0.023),SAFETY)
	frame = Transform3D(Basis.IDENTITY,Vector3(1.6,1.6,0.4))
	_plate(Vector3.ZERO,Vector3(1.041,0.52,0.023),SEAL,0.059)
	for i in 5:
		_plate(Vector3(0,0.179-i*0.086,0.023),Vector3(0.932,0.043,0.039),EDGE)
	_mount(parent,"BreachCabin")


func _mount(parent: Node, title: String) -> void:
	var trim := MeshInstance3D.new()
	trim.mesh = _finish()
	trim.name = title
	parent.add_child(trim)
