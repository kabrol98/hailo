extends RefCounted
## Growths inside the Thorn wreck. The egg and its clasp are one opaque
## surface. R = cavity light, G = exposed tissue, B = light, A = worn lip.
## Build once in local space, including the corrugated inside of each sepal.

var st := SurfaceTool.new()


static func skin() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://scripts/environment/brood.gdshader")
	mat.set_shader_parameter("cuticle", load("res://assets/environment/cuticle.png"))
	mat.set_shader_parameter("lenses", load("res://assets/environment/froth.png"))
	return mat


# A row is a complete cross section, duplicated at the UV seam. Differentiate
# along the two actual curves to keep light moving smoothly over a hooked tip.
# Both index buffers share the same vertices. Retain the end sections and
# seam at every distance, especially on open-ended tubes and small claws.
var section_start := 0
var faces := PackedInt32Array()
var distant := PackedInt32Array()


func _sweep(rows: Array, closed := false, keep_profile := false) -> void:
	var n: int = rows[0].size() - 1
	var last := rows.size() - 1
	for j in rows.size():
		var below: Array = rows[-2 if closed and j == 0 else maxi(j - 1, 0)]
		var above: Array = rows[1 if closed and j == last else mini(j + 1, last)]
		var r: Array = rows[j]
		for i in n + 1:
			var du: Vector3 = r[(i + 1) % n][0] - r[posmod(i - 1, n)][0]
			var dv: Vector3 = above[i][0] - below[i][0]
			st.set_uv(r[i][1])
			st.set_color(r[i][2])
			st.set_normal(dv.cross(du).normalized())
			st.set_tangent(Plane(du.normalized(), -1.0))
			st.add_vertex(r[i][0])
	_indices(faces, n, last, 1, 1)
	# Keep the emissive groove on the aperture. Along its circumference
	# we can halve the count, just as along the longer spines.
	_indices(distant, n, last, 1 if closed or keep_profile else 2, 2 if last > 14 else 1)
	section_start += (n+1) * (last+1)


func _indices(out: PackedInt32Array, n: int, last: int, across: int, along: int) -> void:
	var stride := n + 1
	for j in range(0, last, along):
		var delta := mini(along, last - j) * stride
		for i in range(0, n, across):
			var a := section_start + j * stride + i
			var b := a + mini(across, n - i)
			out.append(a)
			out.append(b)
			out.append(a + delta)
			out.append(a + delta)
			out.append(b)
			out.append(b + delta)


func _finish(kind: String) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	mesh.resource_name = kind
	var arrays := st.commit_to_arrays()
	arrays[Mesh.ARRAY_INDEX] = faces
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {0.061: distant})
	section_start = 0
	faces = PackedInt32Array()
	distant = PackedInt32Array()
	return mesh


# Broad at the base of the sac. The rim parts to reveal the glowing lobes,
# then turns back in as narrow, uneven hooks above the crown.
func pod(juvenile := false, mature := false) -> ArrayMesh:
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count := 4 if juvenile else (6 if mature else 5)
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
		if not juvenile:
			_bract(l, count, false, 1.219 if mature else 0.0)
			if mature:
				_bract(l, count, true, 1.076)
	return _finish("BroodPod")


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
			var depth := (z*0.617 + 0.627*keel + 0.134*lip + 0.043*cos(13.0*x)*outer)*v.w
			var radius := v.y + depth + 0.064*sin(3.0*start+0.708)*lift
			var p := Vector3(cos(a)*radius, y, sin(a)*radius)
			var ao := (0.48 + 0.31*outer + 0.16*keel)*lerpf(0.45, 1.0, smoothstep(-0.91, -0.26, v.x))
			var light := lip*(0.215+0.371*lift)
			row.append([p, Vector2(u, (v.x+1.4)*0.687), Color(ao, 0, light, keel*0.692 + lip*0.374)])
		rows.append(row)
	# The young leaves already have the minimum profile for a hooked edge.
	_sweep(rows, false, juvenile)


# Paired lips and leg-like flanges disappear into the deck. Their outside
# sweep is kept inside the foot's existing radius above ankle height.
func _bract(l: int, count: int, crown: bool, variation: float) -> void:
	var a := TAU*l/count
	var bend := sin(a+variation)
	var rows := []
	for j in 10:
		var t := j/9.0
		var hook := smoothstep(0.586,1.0,t)
		var y := -1.262 + (1.127+0.145*bend)*t
		var r := 0.701 + 0.38*pow(1.0-t, 2.0) + 0.183*sin(PI*t)
		var angle := a + 0.53 + t*0.498 + 0.226*bend
		var thick := 0.211 - 0.043*t
		if crown:
			y = 0.419+t*(0.883+bend*0.194)
			r = 0.431+0.334*smoothstep(0.0,0.471,t)+sin(PI*t)*0.131+hook*(0.093-0.103*bend)
			angle = a + 0.311 + t*0.393
			thick = 0.172-0.091*t
		var dir := Vector3(cos(angle),0,sin(angle))
		var scale_v := thick * (1.0-hook*0.996)
		var row := []
		for i in 13:
			var u := i/12.0
			var x := sin(TAU*u)
			var z := cos(TAU*u)
			var spur := pow(maxf(0.0,z), 5)
			var offset := dir*(0.713*z+0.314*spur)+Vector3(-dir.z,0,dir.x)*x*1.256
			var pos := Vector3.UP*y + dir*r + offset*scale_v
			var wear := 0.56*spur + 0.26*hook
			var value := 0.46 + 0.286*z + 0.106*spur
			var light := maxf(0.0, x-0.6)*0.47 * (1.0-hook)
			row.append([pos, Vector2(u,t*0.628), Color(value,0,light,wear)])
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
	return _finish("ReactorClaw" if reactor else "NestSpine")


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
	return _finish("Pylon")


# Linked vertebrae for overhead ribs and the side frames. Flared shoulders
# at one end overlap the next segment. Close the conspicuous broken ends.
func rib() -> ArrayMesh:
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var profile := [Vector2(-0.527,0.002), Vector2(-0.531,0.362), Vector2(-0.452,0.411),
		Vector2(-0.11,0.405), Vector2(0.261,0.492), Vector2(0.329,0.508),
		Vector2(0.381,0.422), Vector2(0.528,0.386), Vector2(0.539,0.002)]
	var rows := []
	for j in profile.size():
		var v: Vector2 = profile[j]
		var row := []
		for i in 17:
			var u := i/16.0
			var x := cos(u*TAU)
			var z := sin(u*TAU)
			var flute := pow(absf(x),6)
			var keel := pow(absf(z),9)
			var lobe := 0.5+0.5*cos(6.0*u*TAU)
			var collar := 1.0 if j==5 else 0.0
			var shaft := 1.0 if j>1 and j<6 else 0.0
			var y := v.x + shaft*(flute*0.123 - keel*0.127)*(0.24 if j==2 else 1.0)
			var extent := v.y*(0.914+0.134*lobe+0.183*keel)
			var light := (0.053+0.221*flute)*shaft + 0.207*collar*keel
			var wear := collar*0.61+0.11*keel+0.179*lobe
			var pos := Vector3(x*extent,y,z*extent)
			row.append([pos,Vector2(u*2,v.x+0.543),Color(0.364+shaft*0.411+0.18*lobe,0,light,wear)])
		rows.append(row)
	_sweep(rows)
	return _finish("Rib")


# A split lip where the spawn tunnels rupture the hull. The lit ridge
# continues all the way round. The slower waves control how far each
# flange reaches toward the surrounding steel. Hide the UV seam below
# the floor. Local Y points down the passage, Z is vertical.
func aperture() -> ArrayMesh:
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steps := 144
	var sides := 16
	var rows := []
	for j in steps + 1:
		var t := float(j) / steps
		var angle := t * TAU - PI / 2
		var axis := Vector3(cos(angle), 0, sin(angle))
		var ripple := 0.099*sin(5*angle+0.37) + 0.054*cos(8*angle)
		var beat := 18*angle + 1.848*sin(angle*3) + 0.57*cos(angle*5)
		var wave := 0.5 + 0.5*cos(beat)
		var flange := wave * wave * (0.679 + 0.321*sin(angle*7-0.51))
		var row := []
		for i in sides + 1:
			var u := float(i) / sides
			var a := TAU * u
			var x := cos(a)
			var y := sin(a)
			var tip := smoothstep(-0.38, 0.88, x)
			var lip := smoothstep(0.084, 0.813, -x)
			var size := 5.067 + ripple + 0.591*x + tip*(0.211+flange*0.529)
			var depth := 0.174*sin(4*angle) - (0.412+0.248*flange)*y + 0.18*tip
			var seam := 1.0 - smoothstep(0.16, 0.43, absf(x+0.342))
			var p := axis * size + Vector3.UP*depth
			var glow := (0.239*lip + 0.831*seam) * (1.0-0.43*wave)
			var col := Color(0.496+wave*0.479, 0.622*lip+0.34*seam, glow, tip*flange)
			row.append([p, Vector2(u*3.0, t*18.0), col])
		rows.append(row)
	_sweep(rows, true)
	# Successive armoured folds overlap the remains of the lintel.
	# Their peaks face the room. Keep the luminous inside uninterrupted.
	for j in 21:
		_collar(j)
	return _finish("Aperture")


func _collar(index: int) -> void:
	var pitch := (PI + 1.64) / 21.0
	var center := -0.82 + (index + 0.5)*pitch + 0.025*sin(index*1.51)
	var crest := 0.85 + 0.176*cos(index*2.24) + 0.147*sin(index*1.42)
	var turn := 1.0 if index < 10 else -1.0
	# The cross section broadens into two thin flanges. A narrow,
	# bleached ridge extends to the hook at the end of each plate.
	var profile := [Vector3(0,0.116,0.08), Vector3(0.118,0.789,0.46),
		Vector3(0.22,1.019,0.689), Vector3(0.358,1.122,0.724),
		Vector3(0.52,1.121,0.657), Vector3(0.63,1.213,0.597),
		Vector3(0.753,0.804,0.51), Vector3(0.874,0.436,0.321),
		Vector3(0.972,0.178,0.107), Vector3(1,0.025,0.023)]
	var rows := []
	for v: Vector3 in profile:
		var t := v.x
		var row := []
		var r := 5.144 + t*(1.64+2.036*crest)
		var deflect := 0.21*t*turn*(0.64+0.46*crest)
		if index == 10:
			deflect *= 0.134
		for i in 17:
			var u := i / 16.0
			var a := TAU*u
			var x := cos(a)
			var y := sin(a)
			var face := maxf(0,-y)
			var lip := smoothstep(0.81, 0.99, absf(x))
			var ridge := pow(face,10.0)
			var angle := center+deflect + x*v.y*0.154
			var axis := Vector3(cos(angle),0,sin(angle))
			var depth := -0.34 - sin(2.421*t)*0.613 + v.z*(y-0.574*ridge+0.229*lip)
			var p := axis*r + Vector3.UP*depth
			var wear := (0.24*face + 0.556*ridge + 0.412*lip + 0.52*t*t) * smoothstep(0.1,0.82,t)
			var col := Color(0.539+0.36*face+0.091*t, 0.494*lip, 0.174*lip+0.038*ridge, wear)
			row.append([p, Vector2(u*2, t*1.83), col])
		rows.append(row)
	_sweep(rows)


# Growths on the floor. Overlapping knuckles of old armour enclose a
# recessed pore. Small blisters have less crust and a higher light level.
func nodule(young: bool) -> ArrayMesh:
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sides := 10 if young else 20
	var profile := [
		Vector3(-1, 0.01, 0), Vector3(-0.37, 0.86, 0), Vector3(0, 0.96, 0.1),
		Vector3(0.41, 0.964, 0.213), Vector3(0.69, 0.791, 0.365),
		Vector3(0.92, 0.44, 0.217), Vector3(0.848, 0.057, 0.84), Vector3(0.8, 0.002, 1)
	]
	if not young:
		profile[0] = Vector3(-1.19, 0.074, 0)
		profile[1] = Vector3(-0.62, 0.88, 0.013)
		profile[3] = Vector3(0.235, 1.011, 0.53)
		profile.insert(4, Vector3(0.289, 0.827, 0))
		profile.insert(5, Vector3(0.372, 0.883, 0.068))
		profile.insert(8, Vector3(0.971, 0.319, 0.81))
		profile.insert(9, Vector3(0.928, 0.216, 0.15))
	var rows := []
	for j in profile.size():
		var level: Vector3 = profile[j]
		var row := []
		for i in sides + 1:
			var u := float(i) / sides
			var a := TAU*u + level.x*0.313
			var flute := 0.5 + 0.5*cos(5*TAU*u)
			var r := level.y*(0.908 + 0.117*flute + 0.044*sin(a*3.0))
			var h := level.x + (0.071*sin(a*3.0)+flute*0.114)*level.y
			if not young:
				h += level.y*(0.118*sin(a*2.0+0.37)+0.092*cos(5*a))
				r *= 0.938 + 0.118*flute + 0.055*sin(3*a)
			var p := Vector3(cos(a)*r + 0.131*level.x, h, sin(a)*r)
			var tender := smoothstep(0.59, 0.96, level.z)
			var light := level.z*(0.082+flute*0.13) if not young else level.z*0.66
			var col := Color(0.514+flute*0.231+level.z*0.263, 0.7 if young else tender, light, 0.0 if young else level.z*1.34)
			row.append([p, Vector2(u*(1.0 if young else 3.0), j*0.167), col])
		rows.append(row)
	_sweep(rows)
	return _finish("Blister" if young else "Nodule")


# Narrow translucent barbs. Keep the old cones' unit lengths and hinge
# at ground level, but arch the spine out of the base toward the light.
func quill() -> ArrayMesh:
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows := []
	for j in 11:
		var t := j * 0.1
		var row := []
		for i in 13:
			var u := i / 12.0
			var a := TAU*u + t*1.152
			var ridge := 0.5+0.5*cos(TAU*u*3)
			var r := pow(maxf(0.001, 1.0-t), 0.81)*(0.831+ridge*0.223)
			var p := Vector3(cos(a)*r + t*t*0.662, t-0.5, sin(a)*r*0.79)
			var col := Color(0.611+ridge*0.37, 0.343+t*0.542, (0.07+ridge*0.724)*t, t*t*0.41)
			row.append([p, Vector2(u, t*1.71), col])
		rows.append(row)
	_sweep(rows)
	return _finish("Quill")
