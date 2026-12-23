extends "res://scripts/environment/grove.gd"
## Street elms pruned at a single crook above traffic. Use the expedition
## bark and sprays at 45% scale, with a different branching plan from the
## spreading forest figs. Each leader divides above the walkable clearance.
const SCALE := 0.45
var rows := {}


func add(place: Vector3, yaw: float, size: float, form: int) -> void:
	if not rows.has(form):
		rows[form] = []
	var xf := Transform3D(Basis(Vector3.UP,yaw).scaled(Vector3.ONE * (size * SCALE)),place)
	rows[form].append(xf)


func flush(arena: Node) -> void:
	for form: int in rows:
		arena._multimesh(_elm(form),null,rows[form])
	rows.clear()


func _elm(form: int) -> ArrayMesh:
	timber.begin(Mesh.PRIMITIVE_TRIANGLES)
	crown.begin(Mesh.PRIMITIVE_TRIANGLES)
	rng.seed = 7281+form*337
	var bend := Vector3(0.346,6.58+form*0.29,-0.11)
	_limb([Vector4(0,-0.23,0,0.881),Vector4(0,0.0,0,0.779),Vector4(0,0.84,0,0.672),
		Vector4(-0.121,2.4,0.082,0.613),Vector4(0.145,4.78,-0.121,0.55),
		_ring(bend,0.623), _ring(bend+Vector3(0.16,0.63,0),0.357)],21,2.0,true)
	for k in 6:
		var a := k * TAU/6 + rng.randf_range(-0.272,0.272)
		var d := Vector3(sin(a),0,cos(a))
		var side := d.cross(Vector3.UP)
		_limb([_ring(d*0.279+Vector3.UP*1.16,0.326),_ring(d*0.72+Vector3.UP*0.155,0.338),
			_ring(d*1.44+side*0.304-Vector3.UP*0.092,0.181), _ring(d*2.05-Vector3.UP*0.224,0.029)],7)
	var count := 8 + form
	for i in count:
		var a := i*2.39996 + form
		var d := Vector3(sin(a),0,cos(a))
		var side := d.cross(Vector3.UP)
		var spread := rng.randf_range(2.22,3.15) * (0.842 if form==1 else 1.0)
		var foot := bend - Vector3.UP * rng.randf_range(0,0.73)
		var elbow := foot + d * 1.234 + Vector3.UP * rng.randf_range(1.468,2.232)
		var wrist := elbow + d*(spread-1.296) + Vector3.UP * rng.randf_range(1.71,3.287) + side*0.48
		var tip := wrist + d*0.321 + Vector3.UP*rng.randf_range(1.05,2.461)
		var split := wrist + side*rng.randf_range(-1.62,-1.24) + Vector3.UP*0.22
		if i == 0:
			wrist = bend + Vector3.UP*5.212
			tip = wrist+Vector3.UP*2.625+d*0.891
		_limb([_ring(foot,0.354),_ring(elbow,0.263),_ring(wrist,0.121),_ring(tip,0.057)],9)
		_limb([_ring(elbow.lerp(wrist,0.436),0.149),_ring(split,0.042)],6)
		_parasol(tip, form, 0.82)
		_parasol(split, form, 0.82)
	var mesh := _commit(timber,wood)
	_commit(crown,leaves,mesh)
	mesh.resource_name = "Pollard"
	return mesh
