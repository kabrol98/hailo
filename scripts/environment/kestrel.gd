extends "res://scripts/environment/salvage.gd"
## Kestrel cargo lifter. The crew capsule, bay, high wing and detached
## turbine each inherit the tilt of their own section of the wreck.

const HIDE := Color("506e68")
const IVORY := Color("c8c5a5")
const RESCUE := Color("d16830")
const GLASS := Color("244452")


## Without its roller door, for a cutscene that goes in at the back
## (scripts/cutscene/dropship.gd fits the inside).
var open := false


func cargo(parent: Node, hull: Node3D, cabin: Node3D, wing: Node3D, engine: Node3D) -> void:
	for part: Node3D in [hull, cabin, wing]:
		part.get_child(1).visible = false
	var body := hull.transform
	frame = body
	if open:
		frame = body * Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)
	_plate(Vector3(0, 0, -6.5), Vector3(5.5, 4, 13), HIDE, 0.559, 0, not open)
	_cab(parent, cabin.transform)
	_wing(wing.transform, 9, 3.2, 0.35, HIDE, RESCUE)
	_engine(engine.transform)
	if not open:
		_roll_door(parent, body)
	for s: float in [-1, 1]:
		frame = body * Transform3D(Basis(Vector3.UP, s*PI/2), Vector3(2.75*s, 0, 0))
		_bays(parent, s)
	frame = body * Transform3D(Basis(Vector3.RIGHT, -PI/2), Vector3(0, 2.0, 0))
	for k in 6:
		var y := (k-2.5)*2.14
		_plate(Vector3(0, y, 0), Vector3(4.12, 2.1, 0.041), SEAL, 0.106)
		_plate(Vector3(0, y, 0.041), Vector3(4, 2, 0.044), HIDE if k < 5 else STEEL, 0.099)
		for s: float in [-1, 1]:
			_plate(Vector3(s*1.66, y, 0.085), Vector3(0.246, 1.86, 0.051), IVORY)
			_plate(Vector3(s*1.66, y, 0.136), Vector3(0.177, 1.78, 0.02), RESCUE)


# A low, stepped glacis below the two pilot windows. The glass tilts
# back under a raised brow. Keep the bow within the nose collider.
func _cab(parent: Node, pose: Transform3D) -> void:
	frame = pose * Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)
	_plate(Vector3(0, 0, -2.25), Vector3(4.5, 3, 3.79), STEEL, 0.524, 0, true)
	_plate(Vector3(0, -0.578, 1.523), Vector3(4.42, 1.811, 0.704), HIDE, 0.415, 0, true)
	_plate(Vector3(0, -0.434, 2.227), Vector3(3.993, 0.676, 0.075), DARK, 0.138)
	_plate(Vector3(0, -0.455, 2.302), Vector3(2.45, 0.473, 0.089), RESCUE, 0.121)
	_stencil(parent, Vector3(0, -0.436, 2.398), "KESTREL", 0.249)
	for s: float in [-1, 1]:
		_plate(Vector3(s*1.589, -0.411, 2.302), Vector3(0.446, 0.237, 0.069), EDGE, 0.061)
		for i in 3:
			_plate(Vector3(s*(1.461 + i*0.132), -0.405, 2.371), Vector3(0.075, 0.138, 0.017), WARM if s > 0 else SEAL)
	frame = pose * Transform3D(Basis(Vector3.UP, PI) * Basis(Vector3.RIGHT, -0.544), Vector3(0, 0.803, -1.788))
	_plate(Vector3(0, 0, -0.24), Vector3(4.15, 1.678, 0.403), SEAL, 0.363, 0, true)
	for s: float in [-1, 1]:
		var x := 0.941*s
		_plate(Vector3(x, 0, 0.163), Vector3(1.849, 1.383, 0.054), EDGE, 0.274)
		_plate(Vector3(x, 0, 0.217), Vector3(1.736, 1.281, 0.043), DARK, 0.252)
		_plate(Vector3(x, 0, 0.26), Vector3(1.673, 1.204, 0.022), GLASS, 0.237)
		_plate(Vector3(x, 0.427, 0.282), Vector3(1.341, 0.169, 0.011), SEAL, 0.068)
		_plate(Vector3(x + 0.25, -0.197, 0.282), Vector3(0.057, 0.74, 0.02), SEAL, 0.0, -0.625)
	_plate(Vector3(0, 0.748, 0.159), Vector3(3.608, 0.162, 0.329), HIDE, 0.078, 0, true)
	_plate(Vector3(0, 0.748, 0.488), Vector3(3.358, 0.066, 0.031), IVORY)
	for s: float in [-1, 1]:
		frame = pose * Transform3D(Basis(Vector3.UP, s*PI/2), Vector3(s*2.25, 0, 0))
		_plate(Vector3(s*0.316, 0.389, -0.047), Vector3(3.427, 1.189, 0.143), HIDE, 0.219, 0, true)
		_plate(Vector3(s*0.616, 0.377, 0.096), Vector3(2.633, 0.884, 0.041), DARK, 0.155)
		_plate(Vector3(s*0.616, 0.377, 0.137), Vector3(2.48, 0.712, 0.031), GLASS, 0.115)
		_plate(Vector3(s*0.987, 0.377, 0.168), Vector3(0.093, 0.79, 0.042), STEEL, 0, s*0.38)
		_plate(Vector3(0.22*s, -0.394, 0), Vector3(3.336, 0.112, 0.043), RESCUE)
		for i in 4:
			_plate(Vector3(-1.445*s, 0.17+i*0.156, 0), Vector3(0.342, 0.078, 0.121), SEAL)


func _bays(parent: Node, s: float) -> void:
	for k in 6:
		var x := (2.5-k)*2.134*s
		var paint := STEEL if k == 0 else HIDE
		_plate(Vector3(x, 0, -0.04), Vector3(2.111, 3.189, 0.111), SEAL, 0.231, 0, true)
		_plate(Vector3(x, 0, 0.071), Vector3(2.013, 3.032, 0.055), paint, 0.218)
		_plate(Vector3(x, 0.867, 0.126), Vector3(1.776, 1.061, 0.029), EDGE, 0.167)
		_plate(Vector3(x, 0.867, 0.155), Vector3(1.655, 0.941, 0.036), SEAL, 0.137)
		_plate(Vector3(x, 0.872, 0.191), Vector3(1.513, 0.805, 0.044), GLASS if k > 0 else DARK, 0.113)
		_plate(Vector3(x, 0.573, 0.235), Vector3(0.773, 0.042, 0.012), WARM if k > 0 else STEEL)
		_plate(Vector3(x, 0.235, 0.126), Vector3(1.98, 0.079, 0.021), IVORY)
		_plate(Vector3(x, -0.044, 0.126), Vector3(1.972, 0.429, 0.038), RESCUE)
		for y: float in [-0.927, 1.126]:
			_plate(Vector3(x - 1.067*s, y, -0.01), Vector3(0.171, 0.665, 0.13), STEEL, 0.043, 0, true)
			for p: float in [-1, 1]:
				_plate(Vector3(x - 1.067*s, y + 0.23*p, 0.12), Vector3(0.081, 0.081, 0.018), EDGE, 0.032)
		if k == 0:
			for j in 4:
				_plate(Vector3(x, 0.706+j*0.141, 0.235), Vector3(1.396, 0.076, 0.053), STEEL)
		if k == 1:
			_stencil(parent, Vector3(x, -0.036, 0.173), "KESTREL", 0.233)


func _roll_door(parent: Node, pose: Transform3D) -> void:
	frame = pose.translated_local(Vector3(0, 0, 6.5))
	_plate(Vector3(0, -0.101, 0), Vector3(4.670, 3.218, 0.083), SEAL, 0.319)
	for k in 8:
		var y := 1.056-k*0.336
		_plate(Vector3(0, y, 0.083), Vector3(3.736, 0.315, 0.074), HIDE, 0.026)
		_plate(Vector3(0, y+0.071, 0.157), Vector3(3.64, 0.061, 0.038), EDGE)
	for s: float in [-1, 1]:
		_plate(Vector3(s*2.062, -0.189, 0.083), Vector3(0.307, 2.831, 0.18), STEEL, 0.055)
		_plate(Vector3(s*2.062, 0.509, 0.263), Vector3(0.195, 0.918, 0.051), SEAL, 0.026)
		_plate(Vector3(s*2.062, 0.509, 0.314), Vector3(0.053, 0.791, 0.019), WARM)
	_plate(Vector3(0, 1.483, 0), Vector3(3.914, 0.508, 0.254), RESCUE, 0.126)
	_stencil(parent, Vector3(0, 1.51, 0.26), "KESTREL    /    CARGO", 0.23)


func _engine(pose: Transform3D) -> void:
	_nacelle(pose.scaled_local(Vector3(1.227, 1.317, 1.227)), HIDE, RESCUE)
	for s: float in [-1, 1]:
		frame = pose * Transform3D(Basis(Vector3.RIGHT, -s*PI/2), Vector3(0, s*1.804, 0))
		_plate(Vector3.ZERO, Vector3(1.989, 1.989, 0.036), DARK, 0.561)
		for i in 18:
			var a := i*TAU/18
			var spoke := Vector3(cos(a), sin(a), 0)
			_plate(spoke, Vector3(0.179, 0.376, 0.132), EDGE, 0.029, a)
			_plate(0.642*spoke + Vector3.BACK*0.036, Vector3(0.613, 0.148, 0.068), STEEL, 0.046, a+0.341)
		_plate(Vector3(0, 0, 0.036), Vector3(0.836, 0.836, 0.113), STEEL, 0.26)
		_plate(Vector3(0, 0, 0.149), Vector3(0.637, 0.637, 0.064), SEAL, 0.214)
		_plate(Vector3(0, 0, 0.213), Vector3(0.364, 0.364, 0.078), RESCUE, 0.119)


# Loose panels share one draw with the wreck. Their individual colliders
# remain part of the cover and navigation geometry.
func shard(chunk: Node3D, size: Vector3, index: int) -> void:
	chunk.get_child(1).visible = false
	frame = chunk.transform
	_plate(Vector3(0, 0, -size.z/2), size, STEEL, 0.134, 0, true)
	for s: float in [-1, 1]:
		frame = chunk.transform * Transform3D(Basis(Vector3.RIGHT, -PI/2*s), Vector3.UP*(size.y*0.5*s))
		var w := size.x-0.124
		_plate(Vector3(0, 0, -0.015), Vector3(w, size.z-0.153, 0.059), SEAL, 0.061, 0, true)
		_plate(Vector3(0, 0, 0.044), Vector3(w-0.038, size.z-0.217, 0.032), HIDE if index%2 else EDGE, 0.056)
		_plate(Vector3(-w*0.32, 0, 0.076), Vector3(0.111, size.z-0.266, 0.009), RESCUE)
		frame = chunk.transform * Transform3D(Basis(Vector3.UP, s*PI/2), Vector3.RIGHT*(size.x*0.5*s))
		for j in 3:
			_plate(Vector3((j-1)*size.z*0.231, 0, 0), Vector3(size.z*0.166, size.y*0.48, 0.013), SEAL, 0.03)


func mount(parent: Node) -> void:
	_mount(parent, "Kestrel")
