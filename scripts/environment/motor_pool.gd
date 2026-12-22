extends "res://scripts/field_kit.gd"
## Meridian's four-door utility saloon. All variants share a wheelbase,
## with local +Z pointing out of the radiator. Body origin is 70 cm up.
const ENAMEL := Color(-1,0,0)
const GLASS := Color("263f48")
const GASKET := Color("101618")
const ALLOY := Color("a4aba8")
const INK := Color("123561")
const RUBBER := Color("242326")
const SOOT := Color("41352c")
const LENS := Color("ffe5af")
const STOP := Color("e23723")
const BLUE := Color("367dff")

var scorched := false


static func coating() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://scripts/environment/coachwork.gdshader")
	mat.set_shader_parameter("grit", load("res://assets/environment/silt.png"))
	return mat


func _coat(col: Color, roughness := 0.32) -> void:
	if scorched:
		col = GASKET if col == GLASS or roughness < 0.0 or col == RUBBER else (SOOT if col == ENAMEL else SEAL)
		roughness = 0.83
	st.set_uv(Vector2(col.r, col.g))
	st.set_uv2(Vector2(col.b,roughness))
	st.set_color(Color.WHITE)


func _trim(p: Vector3, size: Vector3, col: Color, clip := 0.0, roughness := 0.32, angle := 0.0) -> void:
	_coat(col, roughness)
	_plate(p, size, Color.WHITE, clip, angle, true)


func _panel(a: Vector3, b: Vector3, c: Vector3, d: Vector3, outside: Vector3) -> void:
	var n := (c - a).cross(d - b).normalized()
	var flip := n.dot(outside) > 0.0
	st.set_normal(n if flip else -n)
	for p in ([a,d,c,a,c,b] if flip else [a,b,c,a,c,d]):
		st.add_vertex(p)


func _mesh() -> ArrayMesh:
	st.index()
	return st.commit()


# A continuous sill, arch, scuff strip, shoulder, rolled bonnet and
# inset centre rib. Follow the tyre around both openings.
func _section(z: float, side: float) -> PackedVector3Array:
	var end := smoothstep(1.79,2.22,absf(z))
	var flare := absf(absf(z) - 1.35)
	var arch := maxf(-0.326, -0.303 + sqrt(maxf(0.0,0.20976 - flare * flare)))
	var edge := 0.906 - 0.109 * end + 0.045 * (1.0 - smoothstep(0.34,0.58,flare))
	var waist := 0.293 - 0.078 * end - smoothstep(0.95,2.12,z) * 0.039
	return PackedVector3Array([
		Vector3(side * 0.647, -0.314, z),
		Vector3(side * 0.647, arch, z),
		Vector3(side * (edge - 0.012), arch, z),
		Vector3(side * edge, arch + 0.037, z),
		Vector3(side * (edge + 0.004), waist, z),
		Vector3(side * (edge - 0.08), waist + 0.072, z),
		Vector3(side * (edge - 0.196), waist + 0.077, z),
		Vector3(side * (edge - 0.247), waist + 0.058, z),
		Vector3(0, waist + 0.089, z)])


func _shell() -> void:
	var stations := PackedFloat32Array([-2.206,-2.14,-1.95])
	for axle: float in [-1.35,1.35]:
		for i in 13:
			stations.append(axle - cos(i * PI / 12.0) * 0.458)
		if axle < 0.0:
			stations.append_array(PackedFloat32Array([-0.74,0.74]))
	stations.append_array(PackedFloat32Array([1.95,2.14,2.206]))
	for side: float in [-1,1]:
		var along := Vector3.RIGHT * side
		var prev := _section(stations[0],side)
		for i in range(1,stations.size()):
			var next := _section(stations[i],side)
			for j in prev.size() - 1:
				_coat(GASKET if j < 2 else (RUBBER if j == 2 else ENAMEL))
				var outside := along if j < 4 else Vector3.UP
				if j == 1:
					outside = Vector3.DOWN
				_panel(prev[j],prev[j+1],next[j+1],next[j],outside)
			prev = next
		# Closing caps at the grille and boot.
		var center := Vector3.BACK * side * 2.206
		_coat(ENAMEL)
		st.set_normal(Vector3.BACK * side)
		for edge: float in [-1,1]:
			var cap := _section(center.z,edge)
			cap[1] = Vector3(0,cap[2].y,center.z)
			for j in range(1,8):
				st.add_vertex(center)
				st.add_vertex(cap[j] if side*edge < 0 else cap[j+1])
				st.add_vertex(cap[j+1] if side*edge < 0 else cap[j])
	_coat(GASKET)
	_panel(Vector3(-0.65,-0.315,-2.2),Vector3(0.65,-0.315,-2.2),
		Vector3(0.65,-0.315,2.2),Vector3(-0.65,-0.315,2.2),Vector3.DOWN)


# All three layers follow the same rake, including the pillar between
# the two windows. A different slope lets the metal cut into the glazing.
func _side(s: float, depth: float, y: float, z: float) -> Vector3:
	var width := lerpf(0.836,0.675,inverse_lerp(0.344,0.952,y))
	return Vector3(s*(width + depth),y,z)


func _cabin() -> void:
	# Taper the roof both ways, kick the rear quarter windows up and
	# inset the glass between a black weather seal and painted posts.
	for s: float in [-1,1]:
		var lateral := Vector3.RIGHT * s
		var v0 := _side(s,0.0,0.344,-1.57)
		var v1 := _side(s,0.0,0.952,-1.052)
		var v2 := _side(s,0.0,0.952,0.347)
		var v3 := _side(s,0.0,0.344,1.011)
		_coat(ENAMEL)
		_panel(v0,v1,v2,v3,lateral)
		_panel(v1,v2,Vector3(s*0.61,1.019,0.329),Vector3(s*0.61,1.019,-1.03),Vector3.UP)
		_panel(Vector3(s*0.61,1.019,-1.03),Vector3(s*0.61,1.019,0.329),
			Vector3(0,1.041,0.329),Vector3(0,1.041,-1.03),Vector3.UP)
		for inset: float in [0,0.029]:
			var gap := 0.013 if inset > 0.0 else 0.006
			_coat(GLASS if inset > 0 else GASKET,0.108 if inset > 0 else 0.63)
			_panel(_side(s,gap,0.459+inset,-1.263+inset),_side(s,gap,0.905-inset,-0.946+inset),
				_side(s,gap,0.905-inset,0.316-inset),_side(s,gap,0.387+inset,0.891-inset),lateral)
		_coat(GASKET)
		_panel(_side(s,0.022,0.406,-0.439),_side(s,0.022,0.906,-0.339),
			_side(s,0.022,0.906,-0.231),_side(s,0.022,0.406,-0.324),lateral)
		var front := s > 0.0
		var bottom := 1.011 if front else -1.57
		var top := 0.347 if front else -1.052
		var out := Vector3.BACK * s
		_coat(ENAMEL)
		_panel(Vector3(-0.836,0.344,bottom),Vector3(-0.675,0.952,top),
			Vector3(0.675,0.952,top),Vector3(0.836,0.344,bottom),out)
		_panel(Vector3(-0.675,0.952,top),Vector3(-0.603,1.041,top-s*0.022),
			Vector3(0.603,1.041,top-s*0.022),Vector3(0.675,0.952,top),out)
		for lip: float in [0,0.033]:
			var wind0 := lerpf(bottom,top,0.083+lip) + (0.009 if lip == 0.0 else 0.017)*s
			var wind1 := lerpf(bottom,top,0.963-lip) + (0.009 if lip == 0.0 else 0.017)*s
			var a := Vector3(0.775-lip,lerpf(0.344,0.952,0.083+lip),wind0)
			var b := Vector3(0.647-lip,lerpf(0.344,0.952,0.963-lip),wind1)
			_coat(GLASS if lip > 0 else GASKET, 0.11 if lip > 0 else 0.74)
			_panel(a,b,Vector3(-b.x,b.y,b.z),Vector3(-a.x,a.y,a.z),out)


func _doors(police: bool, taxi: bool) -> void:
	for side: float in [-1,1]:
		frame = Transform3D(Basis(Vector3.UP,side * PI / 2), Vector3.ZERO)
		_trim(Vector3(0,-0.238,0.898),Vector3(1.89,0.102,0.036),SEAL,0.024,0.68)
		_trim(Vector3(0,-0.214,0.934),Vector3(1.83,0.015,0.008),ALLOY)
		for z: float in [0.657*side,0.154*side]:
			_trim(Vector3(z,0.215,0.893),Vector3(0.193,0.046,0.03),GASKET,0.02)
			_trim(Vector3(z,0.229,0.924),Vector3(0.158,0.021,0.018),ALLOY,0.008,0.206)
		_trim(Vector3(0,0.046,0.903),Vector3(1.81,0.213 if police or taxi else 0.064,0.017),INK if police else GASKET,0.01)
		if police:
			for k in 3:
				_trim(Vector3(0.49 - k * 0.162,0.046,0.921),Vector3(0.087,0.182,0.005),WHITE,0.0,0.32,-0.48)
			_trim(Vector3(-0.438,0.046,0.921),Vector3(0.165,0.165,0.007),SAFETY,0.046,0.26,PI/4)
			_trim(Vector3(-0.438,0.046,0.929),Vector3(0.089,0.089,0.004),INK,0.012,0.32,PI/4)
		elif taxi:
			for i in 14:
				_trim(Vector3(-0.813+0.125*i,0.024+0.055*(i%2),0.922),Vector3(0.117,0.118,0.005),SAFETY)
		else:
			_trim(Vector3(0,0.04,0.921),Vector3(1.75,0.019,0.007),STEEL)
		for z: float in [-0.813,-0.347,0.815]:
			_trim(Vector3(-z*side,0.048,0.907),Vector3(0.012,0.477,0.027),SEAL)
		_trim(Vector3(-0.69*side,0.454,0.807),Vector3(0.072,0.092,0.18),GASKET,0.02)
		_trim(Vector3(-0.701*side,0.51,0.905),Vector3(0.142,0.135,0.181),ENAMEL,0.047)
		frame = Transform3D(Basis(Vector3.UP,PI),Vector3.ZERO)
		_trim(Vector3(0.994*side,0.51,-0.634),Vector3(0.155,0.095,0.015),GLASS,0.026,0.107)


func build(kind: String) -> ArrayMesh:
	scorched = kind == "burnt"
	_shell()
	_cabin()
	_doors(kind == "police",kind == "taxi")
	for sign_z: float in [-1,1]:
		var front := sign_z > 0.0
		frame = Transform3D(Basis(Vector3.UP,0.0 if front else PI), Vector3.ZERO)
		_trim(Vector3(0,-0.191,2.083),Vector3(1.723,0.223,0.166),RUBBER,0.071,0.72)
		_trim(Vector3(0,-0.154,2.246),Vector3(1.482,0.024,0.007),ALLOY)
		_trim(Vector3(0,-0.185,2.251),Vector3(0.367,0.128,0.017),SAFETY,0.006)
		_trim(Vector3(0,0.076,2.19),Vector3(1.574,0.244,0.034),GASKET,0.043)
		for s: float in [-1,1]:
			_trim(Vector3(0.611*s,0.089,2.224),Vector3(0.301,0.142,0.014),ALLOY,0.034,0.196)
			_trim(Vector3(0.599*s,0.092,2.238),Vector3(0.244,0.104,0.008),LENS if front else STOP,0.018,-1.55 if front else -0.94)
			_trim(Vector3(0.733*s,0.091,2.238),Vector3(0.024,0.094,0.011),SAFETY,0.004,-1.13)
			_trim(Vector3(0.61*s,0.089,2.247),Vector3(0.015,0.114,0.003),STEEL)
		for i in (5 if front else 1):
			_trim(Vector3(0,0.011+i*0.037,2.221),Vector3(0.794,0.013,0.019),STEEL)
		_trim(Vector3(0,0.094,2.241),Vector3(0.113,0.069,0.009),ALLOY,0.026,0.21)
		for i in 6:
			_trim(Vector3(-0.127+0.051*i,-0.186,2.268),Vector3(0.022,0.058,0.003),SEAL)
	# Wiper blades and two linked arms follow the windscreen's rake.
	frame = Transform3D(Basis(Vector3.RIGHT,-0.826), Vector3(0,0.344,1.011))
	for s: float in [-1,1]:
		_trim(Vector3(s*0.354,0.156,0.016),Vector3(0.581,0.021,0.014),GASKET,0.0,0.61,0.047)
		_trim(Vector3(s*0.354-0.065,0.093,0.029),Vector3(0.221,0.021,0.012),SEAL,0.0,0.49,0.53)
	frame = Transform3D.IDENTITY
	if kind == "police" or kind == "taxi":
		_trim(Vector3(0,1.058,-0.479),Vector3(1.076,0.059,0.327),GASKET,0.027)
		if kind == "police":
			for s: float in [-1,1]:
				_trim(Vector3(s*0.286,1.144,-0.444), Vector3(0.55,0.114,0.263), STOP if s < 0 else BLUE,0.035,-4.26)
				for i in 3:
					_trim(Vector3(s*(0.171+0.141*i),1.144,-0.184),Vector3(0.019,0.125,0.011),SEAL)
		else:
			_trim(Vector3(0,1.168,-0.452),Vector3(0.713,0.184,0.261),SAFETY,0.052,-1.6)
	return _mesh()


# Revolve the tyre sidewalls, bead seat and rim about the vehicle's X axis.
# Local +X is outwards. One wheel mesh serves all four kinds of car.
func wheel() -> ArrayMesh:
	const RINGS := [Vector2(-0.113,0.0),Vector2(-0.113,0.364),Vector2(-0.096,0.399),
		Vector2(0.096,0.399),Vector2(0.121,0.368),Vector2(0.127,0.294),Vector2(0.117,0.247),
		Vector2(0.131,0.244),Vector2(0.131,0.218),Vector2(0.071,0.211),Vector2(0.071,0.0)]
	for i in 20:
		var a := Vector3(0,cos(i*TAU/20),sin(i*TAU/20))
		var b := Vector3(0,cos((i+1)*TAU/20),sin((i+1)*TAU/20))
		for j in RINGS.size()-1:
			var u: Vector2 = RINGS[j]
			var v: Vector2 = RINGS[j+1]
			var normal := Vector3.RIGHT * (u.y - v.y) + (a+b) * 0.5 * (v.x - u.x)
			if j >= 6:
				_coat(GASKET if j == 9 else ALLOY,0.224)
			else:
				_coat(RUBBER,0.83)
			var p := Vector3.RIGHT * u.x
			var q := Vector3.RIGHT * v.x
			_panel(q + a * v.y,p + a * u.y,p + b * u.y,q + b * v.y,normal)
	frame = Transform3D(Basis(Vector3.UP,PI/2),Vector3.ZERO)
	for i in 5:
		var a := i * TAU / 5.0
		_trim(Vector3(-0.124*sin(a),0.124*cos(a),0.068),Vector3(0.069,0.201,0.056),STEEL,0.013,0.29,a)
		_trim(Vector3(-0.124*sin(a),0.124*cos(a),0.124),Vector3(0.039,0.194,0.006),ALLOY,0.0,0.21,a)
	_trim(Vector3(0,0,0.098),Vector3(0.161,0.161,0.04),SEAL,0.045)
	_trim(Vector3(0,0,0.138),Vector3(0.086,0.086,0.009),ALLOY,0.029,0.22)
	return _mesh()


func bus() -> ArrayMesh:
	# Transit siding behind the wheels. Pull the bottom rail inboard so
	# the tyres can be seen through the arches from street height.
	_trim(Vector3(0,-0.971,-5.624),Vector3(1.946,0.756,11.25),SEAL,0.067)
	_trim(Vector3(0,0.332,-5.746),Vector3(2.543,2.03,11.492),ENAMEL,0.129)
	for s: float in [-1,1]:
		frame = Transform3D(Basis(Vector3.UP,s*PI/2),Vector3.ZERO)
		_trim(Vector3(0,0.414,1.248),Vector3(11.285,1.322,0.043),GASKET,0.091)
		_trim(Vector3(0,1.202,1.241),Vector3(11.424,0.085,0.067),WHITE)
		for j in 8:
			var u: float = (j-3.5)*1.406
			if s > 0 and (j == 0 or j == 4):
				_trim(Vector3(u,-0.148,1.291),Vector3(1.386,2.367,0.044),GASKET,0.03)
				for door: float in [-1,1]:
					_trim(Vector3(u + door*0.325,-0.119,1.335),Vector3(0.614,2.202,0.021),STEEL,0.027)
					_trim(Vector3(u + door*0.325,0.057,1.356),Vector3(0.504,1.713,0.012),GLASS,0.065,0.11)
				_trim(Vector3(u,-1.209,1.356),Vector3(1.327,0.065,0.011),SAFETY)
			else:
				_trim(Vector3(u,0.408,1.289),Vector3(1.319,1.143,0.022),GLASS,0.046,0.106)
				_trim(Vector3(u,0.68,1.307),Vector3(1.316,0.037,0.013),SEAL)
		_trim(Vector3(0,-0.35,1.267),Vector3(11.377,0.098,0.017),WHITE)
		for row: Vector2 in [Vector2(-4.987,1.391),Vector2(0.104,6.166),Vector2(5.067,1.217)]:
			var x := -s*row.x
			_trim(Vector3(x,-0.946,0.952),Vector3(row.y,0.674,0.322),ENAMEL,0.072)
			_trim(Vector3(x,-1.246,1.255),Vector3(row.y,0.154,0.054),SEAL,0.031)
			_trim(Vector3(x,-1.23,1.309),Vector3(row.y-0.12,0.034,0.007),ALLOY)
		for j in 6:
			_trim(Vector3(4.982*s,-0.498-0.101*j,1.273),Vector3(1.208,0.051,0.028),SEAL)
		# Windshield and rear repeater.
		frame = Transform3D(Basis(Vector3.UP,PI/2-s*PI/2),Vector3.ZERO)
		_trim(Vector3(0,-0.725,5.483),Vector3(2.54,1.052,0.262),ENAMEL,0.055)
		_trim(Vector3(0,-1.149,5.713),Vector3(2.581,0.294,0.147),RUBBER,0.061,0.78)
		_trim(Vector3(0,0.504,5.72),Vector3(2.427,1.591,0.069),GASKET,0.067)
		_trim(Vector3(0,-0.364,5.742),Vector3(2.45,0.064,0.034),WHITE)
		if s > 0:
			_trim(Vector3(0,0.331,5.788),Vector3(2.276,1.097,0.016),GLASS,0.071,0.11)
			_trim(Vector3(0,0.331,5.803),Vector3(0.059,1.132,0.02),SEAL)
			for x: float in [-0.57, 0.57]:
				_trim(Vector3(x,0.031,5.808),Vector3(0.866,0.047,0.031),GASKET,0.0,0.76,0.173)
				_trim(Vector3(x-0.141,-0.1,5.84),Vector3(0.423,0.042,0.028),STEEL,0.0,0.61,0.67)
		else:
			_trim(Vector3(0,0.559,5.789),Vector3(2.208,0.612,0.016),GLASS,0.052,0.12)
			for k in 4:
				_trim(Vector3(0,0.154-0.093*k,5.789),Vector3(2.155,0.049,0.034),STEEL)
			_trim(Vector3(0,-0.976,5.852),Vector3(0.413,0.135,0.023),SAFETY,0.011)
		_trim(Vector3(0,-0.704,5.742),Vector3(1.331,0.468,0.054),SEAL,0.028)
		for k in 5:
			_trim(Vector3(0,-0.898+k*0.091,5.795),Vector3(1.289,0.036,0.027),ALLOY)
		for edge: float in [-1,1]:
			_trim(Vector3(edge*0.956,-0.756,5.729),Vector3(0.389,0.439,0.066),GASKET,0.065)
			for i in 2:
				_trim(Vector3(edge*0.958,-0.825+i*0.154,5.795),Vector3(0.306,0.112,0.014),
					(LENS if s > 0 else STOP) if i == 0 else SAFETY,0.016,-1.37)
			_trim(Vector3(edge*1.078,1.096,5.789),Vector3(0.143,0.074,0.007),SAFETY,0.023,-1.43)
	# Twin roof intakes.
	frame = Transform3D(Basis(Vector3.RIGHT,-PI/2), Vector3.ZERO)
	for z: float in [-3.24,1.38]:
		_trim(Vector3(0,z,1.32),Vector3(1.735,2.421,0.283),STEEL,0.137)
		for i in 8:
			_trim(Vector3(0,z-0.89+i*0.253,1.603),Vector3(1.446,0.112,0.021),SEAL)
	return _mesh()
