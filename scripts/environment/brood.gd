extends RefCounted
## Growths inside the Thorn wreck. The egg and its clasp are one opaque
## surface. R = cavity light, G = exposed tissue, B = light, A = worn lip.
## Build once in local space, including the corrugated inside of each sepal.

var st := SurfaceTool.new()


static func skin() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://scripts/environment/brood.gdshader")
	mat.set_shader_parameter("cuticle", load("res://assets/environment/cuticle.png"))
	return mat


# A row is a complete cross section, duplicated at the UV seam. Differentiate
# along the two actual curves to keep light moving smoothly over a hooked tip.
func _sweep(rows: Array) -> void:
	var n: int = rows[0].size() - 1
	for j in rows.size():
		var below: Array = rows[maxi(j - 1, 0)]
		var above: Array = rows[mini(j + 1, rows.size() - 1)]
		var r: Array = rows[j]
		for i in n + 1:
			var du: Vector3 = r[(i + 1) % n][0] - r[posmod(i - 1, n)][0]
			var dv: Vector3 = above[i][0] - below[i][0]
			var normal := dv.cross(du).normalized()
			r[i].append(normal)
			r[i].append(Plane(du.normalized(), -1.0))
			if j > 0 and i > 0:
				for pt in [below[i-1], below[i], r[i-1], r[i-1], below[i], r[i]]:
					st.set_uv(pt[1])
					st.set_color(pt[2])
					st.set_normal(pt[3])
					st.set_tangent(pt[4])
					st.add_vertex(pt[0])


func _finish() -> ArrayMesh:
	st.index()
	return st.commit()


# Broad at the base of the sac. The rim parts to reveal the glowing lobes,
# then turns back in as narrow, uneven hooks above the crown.
func pod(juvenile := false) -> ArrayMesh:
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count := 4 if juvenile else 5
	var sides := count * (4 if juvenile else 8)
	var steps := 10 if juvenile else 18
	var rows := []
	for j in steps + 1:
		var t := float(j) / steps
		var lat := (t - 0.5) * PI
		var y := 0.13 + 1.17*sin(lat)
		var size := 0.774*maxf(0.001, cos(lat))*(1.0 + 0.107*sin(lat))
		var row := []
		for i in sides + 1:
			var u := float(i) / sides
			var a := u*TAU + t*0.38
			var lobe := 0.5 - 0.5*cos(count*u*TAU)
			var rad := size*(0.944 + lobe*0.079)
			var light := (0.166+lobe*0.667)*smoothstep(-0.91, 0.34, y)
			var p := Vector3(cos(a)*rad, y, sin(a)*rad)
			row.append([p, Vector2(u*3.0, t*1.34), Color(0.68+lobe*0.26, 1, light, 0)])
		rows.append(row)
	_sweep(rows)
	for l in count:
		_sepal(l, count, juvenile)
	return _finish()


func _sepal(l: int, count: int, juvenile: bool) -> void:
	# Height, radial distance, angular half-width and depth at the keel.
	var profile := [
		Vector4(-1.42, 0.74, 0.83, 0.16), Vector4(-0.87, 0.783, 0.91, 0.242),
		Vector4(-0.623, 0.676, 1.02, 0.241), Vector4(-0.43, 0.693, 0.982, 0.21),
		Vector4(-0.18, 0.768, 0.832, 0.174), Vector4(0.18, 0.795, 0.621, 0.162),
		Vector4(0.434, 0.795, 0.565, 0.141), Vector4(0.712, 0.754, 0.74, 0.131),
		Vector4(0.866, 0.696, 0.862, 0.144), Vector4(1.012, 0.596, 0.82, 0.156),
		Vector4(1.194, 0.433, 0.71, 0.14), Vector4(1.307, 0.287, 0.64, 0.095),
		Vector4(1.415, 0.166, 0.436, 0.054), Vector4(1.455, 0.096, 0.016, 0.001)]
	var steps := 10 if juvenile else 18
	var start := l*TAU/count
	var rows := []
	for j in profile.size():
		if juvenile and j in [2, 4, 7, 10]:
			continue
		var v: Vector4 = profile[j]
		var lift := smoothstep(0.34, 1.27, v.x)
		var phase := (v.x+1.14)*0.16 + 0.102*sin(v.x*3.2+start) + 0.183*lift
		var row := []
		for i in steps + 1:
			var u := float(i)/steps
			var x := sin(TAU*u)
			var z := cos(TAU*u)
			var outer := maxf(z, 0.0)
			var keel := pow(outer, 9.0)
			var lip := 1.0-smoothstep(0.06, 0.465, absf(z))
			var a := start + phase + x*v.z*PI/count*(1.0+0.077*sin(2.08*start+v.x))
			var y := v.x + 0.044*sin(start*2.0)*lift - 0.041*lip*sin(v.x*3.6)*(1.0-lift)
			var depth := (z*0.617 + 0.43*keel + 0.134*lip + 0.043*cos(13.0*x)*outer)*v.w
			var radius := v.y + depth + 0.064*sin(3.0*start+0.708)*lift
			var p := Vector3(cos(a)*radius, y, sin(a)*radius)
			var ao := (0.48 + 0.31*outer + 0.16*keel)*lerpf(0.45, 1.0, smoothstep(-0.91, -0.26, v.x))
			var light := lip*(0.135+0.249*lift)
			row.append([p, Vector2(u, (v.x+1.4)*0.687), Color(ao, 0, light, keel*0.692 + lip*0.374)])
		rows.append(row)
	_sweep(rows)


# Local +X points away from the nest. Both sizes follow the same centrelines
# as their cover. Only the upper, unreachable end carries recurved barbs.
static func spine_point(f: float, reactor: bool) -> Vector3:
	if reactor:
		return Vector3(6.2 - 3.4*f*f, f*8.6, 0)
	return Vector3(7.5 - 6.0*f, sin(f*PI*0.62)*7.5, 0)


func spine(reactor: bool) -> ArrayMesh:
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows := []
	var steps := 48
	var sides := 24
	var bands := 8 if reactor else 7
	for j in steps + 1:
		var f := j / float(steps)
		var p := spine_point(f, reactor)
		var axis := spine_point(f-0.01, reactor).direction_to(spine_point(f+0.01, reactor))
		var out := axis.cross(Vector3.BACK)
		var w := lerpf(0.621, 0.278, f) if reactor else lerpf(0.449, 0.137, f)
		var ring := 1.0 - smoothstep(0.036, 0.26, absf(f*bands - roundf(f*bands)))
		var tip := smoothstep(0.846, 1.0, f)
		var row := []
		for i in sides+1:
			var u := i / float(sides)
			var a := u*TAU
			var side := sin(a)
			var face := cos(a)
			var groove := (1.0 - smoothstep(0.0, 0.251, absf(absf(face)-0.5)))
			var wing := pow(absf(side), 6)
			var keel := pow(maxf(0.0, face), 6)
			var r := w*(1.0 + 0.21*ring + keel*0.291 - 0.125*groove)
			var offset := axis*(0.091-0.186*wing) + (out*face + Vector3.BACK*side)*r
			var spur := (axis*1.28 + out*0.294) if reactor else (axis*0.174 - out*0.296)
			var pos := p + (1.0-0.997*tip)*offset + spur*tip
			var light := (0.335+0.55*ring)*groove*lerpf(0.653, 1.0, f)
			var color := Color((0.665+keel*0.35+wing*0.18)*(1.0-0.44*groove), 0, light, 0.358*ring + keel*0.462 + tip*0.71)
			row.append([pos, Vector2(u*2.0, f*5.5), color])
		rows.append(row)
	_sweep(rows)
	for j in 5:
		var f := 0.37+j*0.104
		var p := spine_point(f, reactor)
		var axis := spine_point(f-0.01, reactor).direction_to(spine_point(f+0.01, reactor))
		var out := axis.cross(Vector3.BACK)
		var w := lerpf(0.636, 0.39, f) if reactor else lerpf(0.477, 0.21, f)
		_barb(p, axis, out, w)
	return _finish()


func _barb(p: Vector3, axis: Vector3, out: Vector3, w: float) -> void:
	var rows := []
	for j in 7:
		var f := j / 6.0
		var forward := p + w*(out*(0.635+1.156*f) + axis*(f+0.932*f*f))
		var row := []
		for i in 11:
			var u := i*0.1
			var x := cos(TAU*u)
			var pos := forward + w*(out*x*0.538 + Vector3.BACK*sin(TAU*u)*0.396 - axis*x*0.42)*(1.0-0.999*f)
			var color := Color(0.52+0.423*f, 0, 0.288*maxf(-x,0.0), 0.93*f)
			row.append([pos, Vector2(u, f*0.63), color])
		rows.append(row)
	_sweep(rows)


# A pylon's glowing damage target remains a separate mesh. Three ribs
# twist away from its stalk to cup the target without masking the flash.
func pylon() -> ArrayMesh:
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows := []
	for j in 21:
		var t := j/20.0
		var y := t*2.88 - 0.28
		var w := 0.317 + 0.427*pow(1.0-t, 1.38) + 0.144*smoothstep(0.649, 0.825, t)
		var row := []
		for i in 25:
			var u := i/24.0
			var a := u*TAU + t*1.284
			var keel := 0.5+0.5*cos(u*TAU*6)
			var band := 0.5+0.5*cos(7.0*t*TAU+3.0*keel)
			var r := w*(0.849+keel*0.231+band*0.131)
			var pos := Vector3(cos(a)*r,y,sin(a)*r)
			row.append([pos, Vector2(2*u,t*1.4),Color(0.484+keel*0.34,0,(1.0-keel)*0.495,band*keel*0.722)])
		rows.append(row)
	_sweep(rows)
	for k in 3:
		rows = []
		for j in 19:
			var t := j/18.0
			var y := 1.49+2.236*t
			var a := k*TAU/3.0 + 0.72+0.896*t
			var dir := Vector3(cos(a),0,sin(a))
			var center := dir*(0.266 + 0.391*smoothstep(0.06,0.519,t) - 0.228*smoothstep(0.724,1.0,t))
			var w := (0.207+0.06*cos(t*TAU*1.9))*(1.0-0.998*smoothstep(0.317,1.0,t))
			var row := []
			for i in 15:
				var u := i/14.0
				var x := cos(TAU*u)
				var offset := w*(dir*x*0.714 + Vector3(-dir.z,0,dir.x)*sin(TAU*u))
				var pos := center + offset + Vector3.UP*y
				row.append([pos,Vector2(u,t*1.64),Color(0.615+x*0.268,0,0.213*absf(x),0.17+t*0.678)])
			rows.append(row)
		_sweep(rows)
	return _finish()
