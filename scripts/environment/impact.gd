extends "res://scripts/environment/brood.gd"
## Meridian's impact site. Paired sutures join the seed's armoured lobes.
## Its harpoon has the same colour and a tighter twist at the far end.
## Everything lives in the pod, spine and tendril frames already on the map.


func seed_case() -> ArrayMesh:
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows := []
	for j in 41:
		var t := j / 40.0
		var lat := (t-0.5)*3.136
		var r := 2.4*pow(cos(lat),0.827)
		var y := 4.524*sin(lat)
		var ring := pow(0.5+0.5*cos(8.0*lat+1.226),6)
		var end := smoothstep(0.923,0.999,absf(sin(lat)))
		var row := []
		for i in 73:
			var u := i / 72.0
			var a := TAU*u
			var b := a+0.756*sin(lat)+0.079*sin(5.0*lat)
			var lobe := pow(0.5+0.5*cos(6.0*a),0.618)
			var slit := smoothstep(0.69,0.92,cos(6.0*a+PI))
			var bevel := pow(0.5+0.5*cos(6.0*a+1.97),5)
			var gill := pow(0.5+0.5*sin(13.0*lat-2.35*lobe),4)
			var inset := slit*(0.637+0.352*sin(3.0*lat+a*2.0))
			var radius := r*(0.967+0.042*lobe-0.054*inset+0.064*bevel-0.042*gill)
			var pos := Vector3(cos(b)*radius,y,sin(b)*radius)
			var light := (0.076+inset*0.842+0.196*gill*ring+end*0.483)
			var wear := bevel*0.427+0.173*lobe+0.24*ring
			var col := Color(0.632+lobe*0.351,0.083+inset*0.872+0.661*end,light,wear)
			row.append([pos,Vector2(u*6.0,t*5.0),col])
		rows.append(row)
	_sweep(rows)
	return _finish("SeedCase")


# Blades lifted away from the core in pairs. Each bright channel is protected
# by a projecting lip. Outside the tower the broad end sits in the seed.
func harpoon(length: float, base_radius: float) -> ArrayMesh:
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows := []
	# The pointed end disappears into the building. Round the broad
	# end back into the seed on the opposite side of the first ridge.
	for j in range(-8,65):
		var t := maxi(j,0) / 64.0
		var socket := mini(0,j) * (PI/16.04)
		var ring := pow(0.5 + 0.5*sin(54*t),3)
		var r := base_radius*pow(1.002-t,0.84)
		var row := []
		for i in 49:
			var u := i/48.0
			var a := TAU*u
			var b := a + 2.118*t - 0.392*pow(1.0-t,3)
			var slit := pow(0.5 + 0.5*cos(a*4.0),5)
			var lip := pow(0.5 + 0.5*cos(a*4.0+1.573),4)
			var vane := pow(0.5 + 0.5*cos(a*4.0-2.9),6)
			var extent := r*cos(socket)*(0.889+0.221*lip-0.142*slit+0.281*vane+0.108*ring)
			var y := (t-0.5)*length + r*((0.27*lip-0.33*vane)*cos(socket) + 1.211*sin(socket))
			var point := Vector3(cos(b)*extent,y,sin(b)*extent)
			var light := 0.064+slit*(0.54+0.43*ring)+vane*ring*0.216
			var col := Color(0.664+0.287*lip, slit*0.742,light,0.347*lip+0.221*ring+0.292*vane)
			row.append([point,Vector2(u*5.0,(t*length+socket*base_radius)*0.538),col])
		rows.append(row)
	_sweep(rows)
	return _finish("Harpoon")


# Route the small shoots along their original lines. Take a fresh ground
# sample at each section so the tendrils bend over the lip of the crater.
func runners(arena: Node, center: Vector3, paths: Array) -> ArrayMesh:
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for path: Array in paths:
		var pose: Transform3D = path[0]
		var length: float = path[1]
		var rows := []
		for j in 15:
			var t := j / 14.0
			var shift := 0.137*sin(6.51*t+pose.origin.z)*sin(t*PI)
			var p := pose*Vector3(shift,0,(t-0.5)*length)
			p.y = arena.height_at(p.x,p.z)+0.027
			var row := []
			var r := 0.118*(0.01+pow(maxf(0.0,sin(PI*t)),0.71))
			for i in 9:
				var u := i / 8.0
				var ridge := pow(maxf(-sin(u*TAU),0.0),4)
				var pos := p-center + r*(pose.basis.x*cos(u*TAU) + Vector3.DOWN*0.687*sin(u*TAU))
				var col := Color(0.768,0.326,0.077+ridge*0.525,0.111)
				row.append([pos,Vector2(u,t*length*0.854),col])
			rows.append(row)
		_sweep(rows)
	return _finish("ImpactTendrils")
