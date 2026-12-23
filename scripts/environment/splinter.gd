extends "res://scripts/environment/brood.gd"
## A broken piece of the giant ribs. Keep the solid plate inside the same
## box as the old cover, with its thickened edge on local +X. One bent
## cross section includes both faces, the rim, and the supporting flange.

const SIZE := Vector3(3.35,5.5,0.5)
const SECTION := [
	Vector2(0.564,0), Vector2(0.551,0.726), Vector2(0.514,0.914),
	Vector2(0.488,1.024), Vector2(0.456,0.973), Vector2(0.423,0.711),
	Vector2(0.402,0.487), Vector2(0.377,0.454), Vector2(0.343,0.517),
	Vector2(0.272,0.588), Vector2(0.183,0.559), Vector2(0.092,0.512),
	Vector2(-0.013,0.466), Vector2(-0.156,0.491), Vector2(-0.302,0.538),
	Vector2(-0.369,0.481), Vector2(-0.395,0.44), Vector2(-0.444,0.524),
	Vector2(-0.474,0.508), Vector2(-0.496,0.372), Vector2(-0.503,0)
]


func shard(kind: int) -> ArrayMesh:
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows := []
	var bands := 4 + kind
	var steps := bands*6
	for j in range(-1,steps+2):
		var row := []
		var t := clampf(j / float(steps), 0.0, 1.0)
		var lip := 1.0 if j%6 == 4 else 0.0
		var gap := 1.0 if j%6 == 0 else 0.0
		var shoulder := 1.0 if j%6 == 3 else 0.0
		var cap := j < 0 or j > steps
		for i in 41:
			var k := mini(i,40-i)
			var v: Vector2 = SECTION[k]
			var back := -1.0 if i>20 else 1.0
			var rib_edge := smoothstep(0.396,0.473,v.x)
			var split := 1.0 if k == 7 or k == 16 else 0.0
			var torn := 0.015*sin(k*5.17+kind) + 0.024*cos(k*1.726-kind) + 0.056*(rib_edge-0.34)
			torn = lerpf(0.037, torn, smoothstep(1.0,4.0,k))
			var axis := v.x - (0.08*cos(kind*1.734) + 0.19*t)
			var keel := pow(1.0-smoothstep(0.0,0.36,absf(axis)),2)
			var curl := 0.122*sin(3.81*v.x+4.93*t+kind) + 0.186*keel - 0.18*absf(axis)
			var x := v.x + (0.006*sin(t*22+kind) + 0.013*sin(7.8*t)) * v.x
			var y := -0.598+1.092*t + curl*t*(1.0-t)
			y += torn*smoothstep(0.73,1.0,t)
			if cap:
				y += -0.008 if j < 0 else 0.008
			var depth := 1.0 + (1.0-rib_edge)*(0.201*lip+0.131*shoulder-0.051*gap+0.192*keel)
			var z := v.y * back * depth * (0.001 if cap else 1.0)
			var pos := Vector3(x,y,z)*SIZE
			var hole := pow(0.5+0.5*cos(16.4*v.x+kind+5.39*t),5)
			var vein := (0.092*split+0.107*gap*hole)*(1.0-rib_edge)
			var wax := 0.196+0.226*rib_edge+0.343*lip+0.236*keel+0.35*smoothstep(0.98,1.0,t)
			var light := (0.767+v.y*0.164+lip*0.124)*(1.0-0.44*gap-0.457*split)
			var col := Color(light,0,vein,wax)
			row.append([pos,Vector2(i*0.125,t*3.5),col])
		rows.append(row)
	_sweep(rows)
	return _finish("Splinter")
