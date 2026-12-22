extends "res://scripts/environment/weathered_kit.gd"
## Insulated trims and service panels fitted to the Frost Array.
const RUST := Color("a82b20")
const ORANGE := Color("d86223")
const SNOW := Color("e4eff3")
const FLASH := Color("fcd67a")


static func dome() -> ArrayMesh:
	var panels := SurfaceTool.new()
	panels.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Icosahedron, poles vertical with two staggered rings of five.
	var ring := PackedVector3Array()
	for i in 10:
		var a := i * PI / 5
		ring.append(Vector3(cos(a), 0.5 if i % 2 == 0 else -0.5, sin(a)).normalized())
	for i in 10:
		var a := ring[i - 2]
		var b := ring[i - 1]
		var c := ring[i]
		_panel(panels, a, b, c, 2)
		_panel(panels, a, c, Vector3.UP if i % 2 == 0 else Vector3.DOWN, 2)
	return panels.commit()


static func _panel(panels: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, depth: int) -> void:
	if depth > 0:
		var ab := (a + b).normalized()
		var ac := (a + c).normalized()
		var bc := (b + c).normalized()
		_panel(panels, a, ab, ac, depth - 1)
		_panel(panels, b, bc, ab, depth - 1)
		_panel(panels, c, ac, bc, depth - 1)
		_panel(panels, ab, bc, ac, depth - 1)
		return
	var out := (b - a).cross(c - a).normalized()
	var clockwise := out.dot(a) < 0.0
	if clockwise:
		out = -out
	var points := [a, b, c] if clockwise else [a, c, b]
	var tint := 0.958 + 0.041 * sin(out.dot(Vector3(82, 37, 119)))
	panels.set_color(Color(tint, tint, tint))
	for i in 3:
		var v: Vector3 = points[i]
		panels.set_uv([Vector2.ZERO, Vector2.RIGHT, Vector2.DOWN][i])
		panels.set_normal(v.lerp(out, 0.36).normalized())
		panels.add_vertex(v)


func station(parent: Node, b: Dictionary, level: String) -> void:
	var top: float = b.h + 0.4
	var front: float = b.z + b.hz
	_receiver(Vector3(1.8, top + 1.9 * 1.1, b.z + 2.8), RUST, 1.1, 24)
	_drum(Vector3(-4.2, top, b.z - 0.5))
	for turn in 4:
		var long_wall := turn % 2 == 0
		var depth: float = b.hz if long_wall else b.hx
		var rot := Basis(Vector3.UP, turn * PI / 2)
		frame = Transform3D(rot, Vector3(0, 0, b.z) + rot.z * (depth + b.t * 0.5))
		for side: float in [-1, 1]:
			_glazing(side * (3.0 if long_wall else 3.4))
			if long_wall:
				_glazing(side * 5.5)
				_heater(side)
	_porch(parent, front)
	_doors(Vector3(7,0,b.z-3.6), -PI/2, 3, 0.66, Color("314556"), ORANGE)
	super(parent, b, level)


func _drum(origin: Vector3) -> void:
	for i in 12:
		# Align each service panel with a facet of the 12-sided drum.
		var turn := Basis(Vector3.UP, TAU * (i + 0.5) / 12.0)
		frame = Transform3D(turn, origin)
		_plate(Vector3(0, 0.835, 1.924), Vector3(0.996, 1.398, 0.048), EDGE, 0.073)
		_plate(Vector3(0, 0.832, 1.972), Vector3(0.927, 1.318, 0.043), WHITE, 0.05)
		_plate(Vector3(0, 0.41, 2.015), Vector3(0.925, 0.155, 0.013), RUST)
		for y: float in [0.098, 1.507]:
			_plate(Vector3(0, y, 1.924), Vector3(1.093, 0.154, 0.132), STEEL)
			_plate(Vector3(0, y + 0.061, 2.056), Vector3(1.095, 0.037, 0.024), EDGE)
		if i % 3 == 1:
			_plate(Vector3(0, 0.93, 2.015), Vector3(0.64, 0.58, 0.044), SEAL, 0.06)
			for j in 5:
				_plate(Vector3(0, 0.735 + j * 0.095, 2.059), Vector3(0.58, 0.058, 0.062), EDGE)
		else:
			for side: float in [-1, 1]:
				_plate(Vector3(0.377 * side, 1.217, 2.015), Vector3(0.064, 0.141, 0.064), STEEL, 0.02)


func _glazing(x: float) -> void:
	# Existing window meshes and night bulbs stay behind the seals.
	for s: float in [-1, 1]:
		_plate(Vector3(x + 0.842 * s, 2.1, 0), Vector3(0.115, 1.049, 0.12), SEAL, 0.023)
		_plate(Vector3(x, 2.1 + 0.43 * s, 0), Vector3(1.804, 0.101, 0.12), SEAL)
		_plate(Vector3(x, 2.1 + 0.52 * s, 0), Vector3(1.927, 0.101, 0.197), STEEL, 0.029)
		_plate(Vector3(x + 0.84 * s, 2.1, 0.119), Vector3(0.085, 0.901, 0.044), EDGE)
		_plate(Vector3(x + 0.84 * s, 2.49, 0.163), Vector3(0.099, 0.102, 0.043), WHITE, 0.02)
	_plate(Vector3(x, 2.648, -0.031), Vector3(1.96, 0.079, 0.367), SNOW, 0.036)
	_plate(Vector3(x + 0.017, 1.649, 0.102), Vector3(1.704, 0.041, 0.136), SNOW)
	_plate(Vector3(x, 2.1, 0.036), Vector3(0.042, 0.818, 0.046), EDGE)


func _heater(side: float) -> void:
	var x := side * 5.494
	_plate(Vector3(x, 1.09, 0.011), Vector3(1.746, 0.723, 0.175), STEEL, 0.083)
	_plate(Vector3(x - 0.129 * side, 1.09, 0.185), Vector3(1.39, 0.578, 0.067), SEAL, 0.053)
	for k in 6:
		_plate(Vector3(x - 0.129 * side, 0.874 + k * 0.087, 0.252), Vector3(1.306, 0.043, 0.068), EDGE)
	_plate(Vector3(x + 0.686 * side, 1.09, 0.186), Vector3(0.218, 0.578, 0.159), RUST, 0.045)
	_plate(Vector3(x + 0.686 * side, 1.211, 0.345), Vector3(0.096, 0.046, 0.012), FLASH)
	var trunk := 6.94 * side
	_plate(Vector3(trunk, 2.012, -0.024), Vector3(0.287, 2.91, 0.208), STEEL)
	for i in 5:
		_plate(Vector3(trunk, 0.746 + i * 0.59, 0.184), Vector3(0.326, 0.098, 0.068), EDGE)


func _porch(parent: Node, front: float) -> void:
	# Fascia sits above the original clearance. Keep the post cladding
	# inside the existing line of supports and outside the header.
	frame = Transform3D(Basis.IDENTITY, Vector3(0, 0, front))
	_plate(Vector3(0, 3.306, 2.6), Vector3(5.332, 0.278, 0.177), STEEL, 0.046)
	_plate(Vector3(0, 3.459, 2.57), Vector3(5.374, 0.071, 0.24), SNOW, 0.032)
	_plate(Vector3(0, 3.446, 2.77), Vector3(2.64, 0.524, 0.123), SEAL, 0.111)
	_stencil(parent, Vector3(0, 3.449, 2.906), "POLAR   /   03", 0.314)
	for s: float in [-1, 1]:
		var x := s * 2.3
		_plate(Vector3(x, 1.575, 2.203), Vector3(0.209, 3.15, 0.207), STEEL)
		_plate(Vector3(x, 0.27, 2.129), Vector3(0.301, 0.538, 0.343), SEAL, 0.038)
		_plate(Vector3(x, 2.871, 2.181), Vector3(0.276, 0.52, 0.261), EDGE)
		_plate(Vector3(x, 1.59, 2.41), Vector3(0.13, 1.95, 0.025), RUST)
		for i in 3:
			_plate(Vector3(x, 0.81 + i * 0.271, 2.435), Vector3(0.13, 0.099, 0.023), FLASH, 0.0, -s * 0.32)
		_plate(Vector3(x * 0.851, 3.308, 2.777), Vector3(0.982, 0.162, 0.041), RUST)
		_plate(Vector3(x * 0.851, 3.308, 2.818), Vector3(0.814, 0.043, 0.014), WARM)


# Wrap the track shoes around the two end wheels. Keep the contact patch
# level and use the 4.4 cleats per metre stamped along the convoy road.
func _track(side: float) -> void:
	frame = Transform3D(Basis(Vector3.UP, side*PI/2), Vector3.RIGHT*side*0.771)
	var tread := Color("202428")
	_plate(Vector3(0, 0.452, 0), Vector3(5.386, 0.779, 0.75), tread, 0.273, 0, true)
	for sign_x: float in [-1, 1]:
		var y := 0.453+sign_x*0.397
		for i in 20:
			var x := (i-9.5)/4.4
			_plate(Vector3(x, y, -0.004), Vector3(0.194, 0.111, 0.778), tread, 0, 0, true)
			_plate(Vector3(x, y + 0.055*sign_x, -0.007), Vector3(0.07, 0.041, 0.784), STEEL, 0, 0, true)
		for i in 6:
			var a := (i-2.5)*PI/6
			var p := Vector3(sign_x*(2.277+0.411*cos(a)), 0.452 + sin(a)*0.411, -0.004)
			var angle := sign_x*a
			_plate(p, Vector3(0.159, 0.219, 0.778), tread, 0.019, angle, true)
			var outward := Vector3(sign_x*cos(a), sin(a), 0)
			_plate(p + outward*0.089, Vector3(0.041, 0.076, 0.782), STEEL, 0, angle, true)


func _equipment_door(wrecked: bool) -> void:
	frame = Transform3D(Basis(Vector3.UP, PI), Vector3.FORWARD*2.4)
	_plate(Vector3(0, 2.382, 0), Vector3(2.254, 1.324, 0.071), STEEL, 0.137)
	_plate(Vector3(0, 2.382, 0.071), Vector3(2.102, 1.19, 0.04), SEAL, 0.122)
	for s: float in [-1, 1]:
		var x := s*0.499
		_plate(Vector3(x, 2.382, 0.111), Vector3(0.966, 1.034, 0.029), STEEL if wrecked else SNOW, 0.088)
		_plate(Vector3(x, 2.493, 0.14), Vector3(0.771, 0.602, 0.021), SEAL, 0.037)
		for i in 4:
			_plate(Vector3(x, 2.312+i*0.117, 0.161), Vector3(0.706, 0.066, 0.04), EDGE)
		_plate(Vector3(x*0.64, 2.039, 0.14), Vector3(0.294, 0.111, 0.039), SEAL, 0.026)
		_plate(Vector3(s*0.914, 1.421, 0.104), Vector3(0.416, 0.184, 0.053), STEEL, 0.023)
		_plate(Vector3(s*0.914, 1.421, 0.157), Vector3(0.309, 0.094, 0.026), RUST if wrecked else WARM, 0.023)
	_plate(Vector3(0, 0.981, 0.086), Vector3(2.517, 0.229, 0.168), STEEL, 0.064, 0, true)
	for k in 5:
		_plate(Vector3((k-2)*0.32, 0.981, 0.254), Vector3(0.119, 0.176, 0.014), FLASH, 0, -0.43)


## Parked vehicles face +Z. The moving heater convoy has its own cargo.
func snowcat(parent: Node3D, wrecked: bool) -> void:
	var enamel := STEEL if wrecked else ORANGE
	_equipment_door(wrecked)
	for side in [-1, 1]:
		_track(side)
		_running_gear(side)
		frame.origin.x = side * 1.153
		_plate(Vector3(-1.2 * side, 1.946, -0.01), Vector3(1.83, 0.346, 0.076), enamel, 0.059)
		_plate(Vector3(-1.2 * side, 2.451, 0.03), Vector3(0.079, 0.64, 0.046), STEEL)
		_plate(Vector3(-1.85 * side, 2.027, 0.066), Vector3(0.292, 0.063, 0.054), SEAL)
		_plate(Vector3(-0.277 * side, 2.318, 0.016), Vector3(0.104, 1.09, 0.094), SEAL)
		_plate(Vector3(-1.175 * side, 2.854, -0.027), Vector3(2.221, 0.118, 0.15), STEEL, 0.027)
		for k in 3:
			var x: float = side * (0.133 + k * 1.07)
			_plate(Vector3(x, 2.39, 0.015), Vector3(0.089, 1.474, 0.087), SEAL)
			_plate(Vector3(x, 1.919, 0.102), Vector3(0.147, 0.2, 0.056), EDGE, 0.021)
		_plate(Vector3(1.2 * side, 2.54, 0.021), Vector3(0.688, 0.098, 0.022), RUST)
		_plate(Vector3(1.2 * side, 3.132, -0.014), Vector3(2.483, 0.098, 0.116), STEEL)
		for k in 5:
			_plate(Vector3(-2.21 + 1.1 * k, 1.042, 0.39), Vector3(0.483, 0.043, 0.014), FLASH)
	frame = Transform3D(Basis(Vector3.RIGHT, -0.15), Vector3(0, 2.5, 2.21))
	_plate(Vector3(0, 0, 0.024), Vector3(0.108, 0.659, 0.061), SEAL)
	for side: float in [-1,1]:
		_plate(Vector3(0.491 * side, -0.081, 0.078), Vector3(0.661,0.032,0.012), STEEL, 0.0, -0.231 * side)
	frame = Transform3D(Basis.IDENTITY, Vector3(0, 0, 2.5))
	_plate(Vector3(0, 1.367, -0.005), Vector3(1.371, 0.591, 0.089), SEAL, 0.135)
	for i in 5:
		_plate(Vector3(0, 1.162 + i * 0.1, 0.084), Vector3(1.163, 0.038, 0.056), EDGE)
	for side: float in [-1, 1]:
		_plate(Vector3(0.93 * side, 1.42, -0.01), Vector3(0.382, 0.293, 0.093), STEEL, 0.05)
		_plate(Vector3(0.93 * side, 1.42, 0.083), Vector3(0.296, 0.127, 0.059), SEAL if wrecked else FLASH, 0.043)
		_plate(Vector3(0.98 * side, 2.48, -0.38), Vector3(0.073, 0.78, 0.207), STEEL)
	_plate(Vector3(0, 2.904, -0.591), Vector3(2.375, 0.148, 0.486), enamel, 0.035)
	frame = Transform3D(Basis(Vector3.RIGHT, -0.35), Vector3(0, 0.6, 3.2))
	for side: float in [-1, 1]:
		_plate(Vector3(1.473 * side, 0, 0.068), Vector3(0.198, 0.84, 0.028), STEEL)
		for i in 3:
			_plate(Vector3(1.473 * side, i * 0.243 - 0.21, 0.096), Vector3(0.197, 0.106, 0.019), FLASH, 0.0, side * 0.391)
	_plate(Vector3(0, -0.417, 0.069), Vector3(3.209, 0.114, 0.043), EDGE)
	var trim := MeshInstance3D.new()
	trim.mesh = _finish()
	parent.add_child(trim)


# Service ribs follow the six exposed facets of the Quonset roof. Recessed
# handles, fuel manifolds and cap plates share a single mesh for the depot.
func depot(parent: Node, hut: Vector3, tanks: Array[Vector3], silo: Vector3) -> void:
	for k in 6:
		var turn := Basis(Vector3.BACK, (k-2.5)*PI/6)
		frame = Transform3D(turn, hut + turn.y*(4.4*cos(PI/12)))
		for j in 5:
			_plate(Vector3(0, 0.012, (j-2)*2.966-0.113), Vector3(2.35, 0.17, 0.226), STEEL, 0, 0, true)
			_plate(Vector3(0, 0.094, (j-2)*2.966-0.077), Vector3(2.33, 0.041, 0.154), SNOW if k in [2,3] else EDGE)
		for s: float in [-1,1]:
			_plate(Vector3(0, -0.068, 6*s-0.137), Vector3(2.32, 0.295, 0.274), RUST, 0, 0, true)
	for s: float in [-1, 1]:
		var face := Basis(Vector3.UP, PI if s < 0 else 0.0)
		frame = Transform3D(face, hut + face.z*6.05)
		for side: float in [-1, 1]:
			_plate(Vector3(side*1.439, 1.433, 0), Vector3(0.281, 2.877, 0.185), STEEL, 0.071)
			_plate(Vector3(side*1.432, 0.493, 0.185), Vector3(0.207, 0.877, 0.036), ORANGE)
			_plate(Vector3(side*2.434, 1.412, 0), Vector3(1.008, 1.233, 0.096), STEEL, 0.095)
			_plate(Vector3(side*2.434, 1.412, 0.096), Vector3(0.913, 1.132, 0.023), SEAL, 0.056)
			for slat in 6:
				_plate(Vector3(side*2.434, 1.019+slat*0.156, 0.119), Vector3(0.881, 0.078, 0.112), EDGE)
		_plate(Vector3(0, 3.084, 0), Vector3(3.716, 0.644, 0.2), STEEL, 0.109)
		_plate(Vector3(0, 3.084, 0.2), Vector3(3.59, 0.547, 0.049), RUST, 0.083)
		_stencil(parent, Vector3(0, 3.107, 0.257), "POLAR   /   FUEL", 0.291)
		_plate(Vector3(0, 2.792, 0.21), Vector3(2.662, 0.039, 0.058), WARM if s > 0 else EDGE)
		_plate(Vector3(0, 1.367, 0.082), Vector3(2.588, 2.745, 0.047), SEAL)
		for k in 9:
			_plate(Vector3(0, 0.148+k*0.296, 0.129), Vector3(2.491, 0.263, 0.039), STEEL, 0.019)
			_plate(Vector3(0, 0.197+k*0.296, 0.168), Vector3(2.441, 0.04, 0.021), EDGE)
	for i in tanks.size():
		_pressure_tank(parent, tanks[i], i)
	_storage(parent, silo)
	var trim := MeshInstance3D.new()
	trim.name = "FuelDepot"
	trim.mesh = _finish()
	parent.add_child(trim)


func _pressure_tank(parent: Node, base: Vector3, index: int) -> void:
	var center := base + Vector3.UP*1.65
	for s: float in [-1, 1]:
		for j in 12:
			var angle := (j+0.5)*PI/6
			var face := Basis(Vector3.RIGHT, angle)
			frame = Transform3D(face, center + face.z*(1.2*cos(PI/12)))
			_plate(Vector3(s*2.037, 0, -0.01), Vector3(0.181, 0.659, 0.079), STEEL, 0, 0, true)
			_plate(Vector3(s*2.037, 0, 0.069), Vector3(0.052, 0.673, 0.021), EDGE)
			_plate(Vector3(s*3.151, 0, -0.026), Vector3(0.224, 0.661, 0.123), RUST, 0, 0, true)
		var turn := Basis(Vector3.UP, s*PI/2)
		frame = Transform3D(turn, center + turn.z*3.25)
		_plate(Vector3.ZERO, Vector3(1.974, 1.974, 0.06), STEEL, 0.559)
		_plate(Vector3(0, 0, 0.06), Vector3(1.794, 1.794, 0.054), SNOW, 0.526)
		_plate(Vector3(0, -0.131, 0.114), Vector3(1.032, 1.032, 0.066), SEAL, 0.31)
		_plate(Vector3(0, -0.131, 0.18), Vector3(0.71, 0.71, 0.094), EDGE, 0.208)
		_plate(Vector3(0, -0.131, 0.274), Vector3(0.6, 0.6, 0.029), RUST, 0.188)
		_plate(Vector3(0, -0.131, 0.303), Vector3(0.426, 0.1, 0.058), STEEL, 0.04, index*1.293)
		for j in 8:
			var a := j*PI/4
			_plate(Vector3(0.431*cos(a), -0.131+0.431*sin(a), 0.18), Vector3(0.074, 0.074, 0.035), EDGE, 0.021)
		_plate(Vector3(0, 0.614, 0.114), Vector3(0.963, 0.323, 0.037), RUST, 0.04)
		_stencil(parent, Vector3(0, 0.629, 0.157), "P " + str(index+1), 0.211)


func _storage(parent: Node, center: Vector3) -> void:
	for j in 12:
		var turn := Basis(Vector3.UP, (j+0.5)*PI/6)
		frame = Transform3D(turn, center + turn.z*2.8*cos(PI/12))
		for y: float in [0.159, 1.977, 4.816]:
			_plate(Vector3(0, y, -0.019), Vector3(1.506, 0.135, 0.119), STEEL, 0, 0, true)
			_plate(Vector3(0, y+0.041, 0.1), Vector3(1.522, 0.059, 0.034), EDGE)
		_plate(Vector3(0, 2.476, 0), Vector3(0.064, 4.603, 0.041), EDGE)
		if j % 3 == 0:
			_plate(Vector3(0, 2.742, 0.039), Vector3(1.243, 0.973, 0.043), RUST, 0.084)
			_stencil(parent, Vector3(0, 2.752, 0.088), "03", 0.642)
			for k in 4:
				_plate(Vector3(0, 0.716+k*0.174, 0.04), Vector3(0.681, 0.081, 0.04), STEEL)
