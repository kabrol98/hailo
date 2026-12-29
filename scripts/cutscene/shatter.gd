extends Node3D
## A model broken into pieces that can fall: its own triangles, sorted into
## lumps, each with a dark inside. Everything is worked out from the time, so a
## scene can be run at any speed.

const INSIDE := """
shader_type spatial;
render_mode cull_disabled;
varying vec3 at;
float hash(vec3 p) { return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453); }
float rough(vec3 p) {
	vec3 i = floor(p); vec3 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	float a = mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y);
	float b = mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y);
	return mix(a, b, f.z);
}
void vertex() { at = VERTEX; }
void fragment() {
	float n = rough(at * 5.0) * 0.6 + rough(at * 17.0) * 0.4;
	ALBEDO = mix(vec3(0.035, 0.012, 0.012), vec3(0.20, 0.07, 0.05), n);
	ROUGHNESS = 0.55;
	EMISSION = vec3(0.7, 0.10, 0.03) * smoothstep(0.72, 0.9, n) * 0.35;
}
"""
const G := 8.5

## {node, at, rest, go, land, axis, turn, r}
var pieces: Array = []
var tall := 0.0
## When the last piece comes down.
var over := 0.0


## `cells` lumps out of `source`, standing where it stands, on `floor` (y in the
## world). They let go from the top down over `falls` seconds.
static func build(parent: Node, source: MeshInstance3D, cells: int, floor_y: float, falls: float, rng: RandomNumberGenerator) -> Node3D:
	var s: Node3D = load("res://scripts/cutscene/shatter.gd").new()
	parent.add_child(s)
	s._cut(source, cells, floor_y, falls, rng)
	return s


func _cut(source: MeshInstance3D, cells: int, floor_y: float, falls: float, rng: RandomNumberGenerator) -> void:
	var xf := source.global_transform
	var box := xf * source.mesh.get_aabb()
	var foot := Vector3(xf.origin.x, floor_y, xf.origin.z)
	global_position = foot
	tall = box.end.y - floor_y
	var seeds := PackedVector3Array()
	for i in cells:
		var h := pow((i + 0.5) / cells, 0.85) * tall
		var a := i * 2.4 + rng.randf_range(-0.4, 0.4)
		var out := lerpf(2.6, 0.9, h / tall)
		seeds.append(Vector3(cos(a) * out, h, sin(a) * out))
	var skin := ShaderMaterial.new()
	skin.shader = Shader.new()
	skin.shader.code = INSIDE
	var lumps: Array = []
	for i in cells:
		lumps.append({"surfaces": [], "inside": PackedVector3Array(), "normals": PackedVector3Array(), "sum": Vector3.ZERO, "n": 0})
	var to := Transform3D(xf.basis, xf.origin - foot)
	for s in source.mesh.get_surface_count():
		var arr: Array = source.mesh.surface_get_arrays(s)
		var v: PackedVector3Array = to * (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array)
		var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var uv: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV] if arr[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
		var tan: PackedFloat32Array = arr[Mesh.ARRAY_TANGENT] if arr[Mesh.ARRAY_TANGENT] != null else PackedFloat32Array()
		var col: PackedColorArray = arr[Mesh.ARRAY_COLOR] if arr[Mesh.ARRAY_COLOR] != null else PackedColorArray()
		var ix: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		# which lump each corner belongs to; a triangle goes with its first
		var own := PackedInt32Array()
		own.resize(v.size())
		for i in v.size():
			var p := v[i]
			var best := 1e9
			for c in cells:
				var d := seeds[c] - p
				if absf(d.y) > 4.0:
					continue
				var q := d.x * d.x + d.y * d.y * 1.7 + d.z * d.z
				if q < best:
					best = q
					own[i] = c
		var tris: Array = []
		for c in cells:
			tris.append(PackedInt32Array())
		for i in range(0, ix.size(), 3):
			var c := own[ix[i]]
			tris[c].append_array([ix[i], ix[i + 1], ix[i + 2]])
		var mat := source.get_active_material(s)
		for c in cells:
			var t: PackedInt32Array = tris[c]
			if t.is_empty():
				continue
			var lump: Dictionary = lumps[c]
			var seen := {}
			var vv := PackedVector3Array()
			var nn := PackedVector3Array()
			var uu := PackedVector2Array()
			var tt := PackedFloat32Array()
			var cc := PackedColorArray()
			var ii := PackedInt32Array()
			for k: int in t:
				if not seen.has(k):
					seen[k] = vv.size()
					vv.append(v[k])
					nn.append((xf.basis * n[k]).normalized())
					if not uv.is_empty():
						uu.append(uv[k])
					if not tan.is_empty():
						var w := (xf.basis * Vector3(tan[k * 4], tan[k * 4 + 1], tan[k * 4 + 2])).normalized()
						tt.append_array([w.x, w.y, w.z, tan[k * 4 + 3]])
					if not col.is_empty():
						cc.append(col[k])
					lump.sum += v[k]
					lump.n += 1
				ii.append(seen[k])
			lump.surfaces.append([vv, nn, uu, tt, cc, ii, mat])
	var last := -1.0
	for c in cells:
		var lump: Dictionary = lumps[c]
		if int(lump.n) < 12:
			continue
		var mid: Vector3 = lump.sum / float(lump.n)
		var core := Vector3(mid.x * 0.35, mid.y, mid.z * 0.35)
		var mesh := ArrayMesh.new()
		var r := 0.0
		var inside := []
		inside.resize(Mesh.ARRAY_MAX)
		var iv := PackedVector3Array()
		var inn := PackedVector3Array()
		var iix := PackedInt32Array()
		for s: Array in lump.surfaces:
			var a := []
			a.resize(Mesh.ARRAY_MAX)
			var from := iv.size()
			var vv: PackedVector3Array = s[0]
			for i in vv.size():
				iv.append(vv[i].lerp(core, 0.30) - mid)
				inn.append(-(s[1] as PackedVector3Array)[i])
				vv[i] -= mid
				r = maxf(r, vv[i].length())
			for i in range(0, (s[5] as PackedInt32Array).size(), 3):
				iix.append_array([from + s[5][i], from + s[5][i + 2], from + s[5][i + 1]])
			a[Mesh.ARRAY_VERTEX] = vv
			a[Mesh.ARRAY_NORMAL] = s[1]
			if not (s[2] as PackedVector2Array).is_empty():
				a[Mesh.ARRAY_TEX_UV] = s[2]
			if not (s[3] as PackedFloat32Array).is_empty():
				a[Mesh.ARRAY_TANGENT] = s[3]
			if not (s[4] as PackedColorArray).is_empty():
				a[Mesh.ARRAY_COLOR] = s[4]
			a[Mesh.ARRAY_INDEX] = s[5]
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
			mesh.surface_set_material(mesh.get_surface_count() - 1, s[6])
		inside[Mesh.ARRAY_VERTEX] = iv
		inside[Mesh.ARRAY_NORMAL] = inn
		inside[Mesh.ARRAY_INDEX] = iix
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, inside)
		mesh.surface_set_material(mesh.get_surface_count() - 1, skin)
		var node := MeshInstance3D.new()
		node.mesh = mesh
		node.position = mid
		add_child(node)
		var up := mid.y / tall
		var stump := mid.y < 2.1
		var go := falls * pow(1.0 - up, 0.8) + rng.randf_range(-0.12, 0.12)
		var way := rng.randf() * TAU
		var far := lerpf(1.4, 7.5, pow(rng.randf(), 1.6))
		var rest := Vector3(cos(way) * far, minf(r * 0.34, 0.75) + rng.randf_range(0.0, 1.2) * maxf(0.0, 1.0 - far / 4.0), sin(way) * far)
		var land := go + sqrt(2.0 * maxf(mid.y - rest.y, 0.1) / G)
		pieces.append({"node": node, "at": mid, "rest": rest, "go": 1e6 if stump else maxf(go, 0.0), "land": land, "axis": Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.4, 0.4), rng.randf_range(-1, 1)).normalized(), "turn": rng.randf_range(1.2, 4.4), "r": r, "stump": stump})
		if not stump:
			last = maxf(last, land)
	over = last


## Where everything is `u` seconds after it lets go. Before that it shudders.
func pose(u: float) -> void:
	for p: Dictionary in pieces:
		var node: MeshInstance3D = p.node
		if u < float(p.go):
			var k := clampf(1.0 + u * 0.5, 0.0, 1.0) if not p.stump else 0.0
			var at: Vector3 = p.at
			node.position = at + Vector3(sin(u * 61.0 + at.y * 3.0), 0, cos(u * 53.0 + at.y * 5.0)) * 0.02 * k
			node.basis = Basis.IDENTITY
			continue
		var from: Vector3 = p.at
		var rest: Vector3 = p.rest
		var span: float = float(p.land) - float(p.go)
		var w := minf(u - float(p.go), span)
		var h := w / span
		# in towards the middle first, and out along the heap at the end
		var flat := Vector2(from.x, from.z).lerp(Vector2(rest.x, rest.z), h * h)
		node.position = Vector3(flat.x, maxf(from.y - 0.5 * G * w * w, rest.y), flat.y)
		node.basis = Basis(p.axis, float(p.turn) * h)
