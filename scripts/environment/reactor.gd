extends "res://scripts/environment/brood.gd"
## One mesh for the heart. The finale replaces its material and shrinks
## the whole organ. The two containment rings stay suspended around it.


static func light(tint: Color, energy: float, pylon_bulb := false) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://scripts/environment/organ.gdshader")
	mat.set_shader_parameter("glow", tint)
	mat.set_shader_parameter("energy", energy)
	mat.set_shader_parameter("pylon", pylon_bulb)
	# One pulse per organ, including each pylon's former living skin.
	mat.set_shader_parameter("pulse_speed", randf_range(1.98, 2.42))
	mat.set_shader_parameter("cuticle", load("res://assets/environment/cuticle.png"))
	mat.set_shader_parameter("lenses", load("res://assets/environment/froth.png"))
	return mat


func heart() -> ArrayMesh:
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows := []
	for j in 49:
		var v := j/48.0
		var lat := (v-0.5)*PI
		var y := sin(lat)
		var radius := maxf(0.0004,cos(lat))
		var row := []
		for i in 113:
			var u := i/112.0
			var a := u*TAU
			var phase := a*7.0+0.46*sin(a*4.0+v*3.816)
			var twist := 0.56*sin(lat*2.35)+0.137*y
			var seam := 0.5+0.5*cos(phase)
			var gate := 0.736-0.619*pow(absf(y),2.8)+0.129*sin(3.0*a+y*5.1)
			var exposed := 1.0-smoothstep(gate-0.102,gate+0.079,seam)
			var vein := 1.0-smoothstep(0.016,0.169,absf(seam-gate))
			# Close the channels at the poles before the meridians converge.
			var cap := smoothstep(0.093,0.376,radius)
			exposed *= cap
			vein *= cap
			var size := 0.926+0.067*(1.0-exposed)+seam*cap*0.047+0.029*vein
			var p := Vector3(radius*cos(a+twist),y,radius*sin(a+twist))
			row.append([p*size, Vector2(u,v), Color(1,exposed,vein)])
		rows.append(row)
	_sweep(rows)
	return _finish("ReactorHeart")


# A seam of lights down the rings' sides, with a flange at each coupling.
# Contain the fittings inside 3.5 m so a bulwark clears the lowest point.
func ring() -> ArrayMesh:
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows := []
	for j in 193:
		var v := j/192.0
		var a := v*TAU
		var radial := Vector3(cos(a),0,sin(a))
		var collar := smoothstep(0.56,0.976,cos(24.0*a))
		var row := []
		for i in 17:
			var u := i/16.0
			var face := cos(u*TAU)
			var side := sin(u*TAU)
			var groove := pow(absf(side),8)
			var w := 0.171+0.027*collar-0.038*groove
			var p := radial*(3.299+w*face) - Vector3.UP*w*side
			var led := groove*(0.818-0.755*collar)
			row.append([p,Vector2(u, v*10.0), Color(0.681+0.253*collar,0,led,0.623*collar+0.17*absf(face))])
		rows.append(row)
	_sweep(rows,true)
	return _finish("ReactorBraid")
