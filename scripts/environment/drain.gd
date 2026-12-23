extends "res://scripts/environment/weathered_kit.gd"
## Cast intake laid flush with the tarmac. Inlet lies against local +Z.
const VOID := Color("090d11")
const IRON := Color("343840")
const SAND := Color("af905e")


func build() -> ArrayMesh:
	frame = Transform3D(Basis(Vector3.RIGHT,-PI/2), Vector3.ZERO)
	_plate(Vector3(0,0,-0.014), Vector3(1.053,0.46,0.025), IRON, 0.013)
	_plate(Vector3(0,0,0.011), Vector3(0.954,0.378,0.002), VOID)
	for side: float in [-1,1]:
		_plate(Vector3(0,0.201 * side,0.011), Vector3(1.036,0.025,0.013), STEEL)
		for sign_x: float in [-1,1]:
			_plate(Vector3(0.49 * sign_x,0.151 * side,0.011), Vector3(0.041,0.041,0.009), EDGE, 0.014)
	for i in 12:
		_plate(Vector3((i-5.5)*0.079,0,0.012), Vector3(0.037,0.39,0.014), STEEL)
	_plate(Vector3(0,0,0.013), Vector3(0.968,0.038,0.014), IRON)
	frame = Transform3D(Basis(Vector3.UP,PI), Vector3(0,0,0.24))
	_plate(Vector3(0,0.092,0), Vector3(1.06,0.18,0.031), STEEL, 0.021)
	_plate(Vector3(0,0.094,0.031), Vector3(0.933,0.112,0.002), VOID, 0.018)
	for i in 5:
		_plate(Vector3(0.182*(i-2),0.089,0.033), Vector3(0.04,0.113,0.019), IRON)
	for s: float in [-1, 1]:
		_plate(Vector3(0.495*s,0.095,0.031), Vector3(0.04,0.064,0.012), SAND)
	return _finish()
