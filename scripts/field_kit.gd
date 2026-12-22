extends RefCounted
## Expedition construction kit. Work in metres in the local plane of each
## wall (+Z out). Bake the trim into one opaque draw per building, including
## the light strips. No new collision, RNG draws or moving parts.

const Shaders = preload("res://scripts/shaders.gd")
const STEEL := Color("455359")
const EDGE := Color("7e8a89")
const SEAL := Color("182328")
const WHITE := Color("d7d9cb")
const SAFETY := Color("eda336")
const LIGHT := Color(0.65, 0.94, 1.0, 0.0)
const WARM := Color(1.0, 0.78, 0.44, 0.0)
const PAINT := {
	"jungle": [Color("526961"), "01", "VERDANT   /   COMMAND"],
	"desert": [Color("b86436"), "02", "KARST   /   RELAY"],
	"arctic": [Color("ad3630"), "03", "POLAR   /   ARRAY"],
	"city": [Color("275473"), "14", "MERIDIAN PRECINCT 14"],
	"ship": [Color("aca78e"), "05", "BREACH   /   F.O.B."],
}
const FINISH := """
shader_type spatial;
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
varying vec3 wp;
varying vec3 axis;
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	axis = abs(MODEL_NORMAL_MATRIX * NORMAL);
}
void fragment() {
	vec2 p = axis.y > 0.7 ? wp.xz : vec2(axis.x > axis.z ? wp.z : wp.x, wp.y);
	float fleck = texture(grain, p * 1.7).r;
	float stain = texture(grain, p * vec2(0.41, 0.065)).r;
	float chips = smoothstep(0.69, 0.82, fleck + (stain - 0.5) * 0.5);
	vec3 base = pow(COLOR.rgb, vec3(2.2));
	ALBEDO = mix(base * (0.56 + stain * 0.63 + fleck * 0.25), vec3(0.19, 0.18, 0.15), chips);
	METALLIC = 0.36 + chips * 0.48;
	ROUGHNESS = 0.28 + stain * 0.39;
	EMISSION = base * (1.0 - COLOR.a) * 3.6;
}
"""

var st := SurfaceTool.new()
var frame := Transform3D.IDENTITY


func _init() -> void:
	st.begin(Mesh.PRIMITIVE_TRIANGLES)


func _finish() -> ArrayMesh:
	var mesh := st.commit()
	var mat := ShaderMaterial.new()
	mat.shader = Shaders._shader("field_finish", FINISH)
	mat.set_shader_parameter("grain", Shaders.noise_tex(Color.BLACK, Color.WHITE, 0.08))
	mesh.surface_set_material(0, mat)
	return mesh


# Extrude a clipped rectangle. Close the back only on free-standing parts.
func _plate(p: Vector3, size: Vector3, col: Color, clip := 0.0, tilt := 0.0, closed := false) -> void:
	var x := size.x * 0.5
	var y := size.y * 0.5
	var c := minf(clip, minf(x, y) * 0.92)
	var rim := PackedVector2Array([Vector2(-x, y), Vector2(x, y), Vector2(x, -y), Vector2(-x, -y)])
	if c > 0.0:
		rim = PackedVector2Array([Vector2(-x + c, y), Vector2(x - c, y), Vector2(x, y - c), Vector2(x, -y + c),
			Vector2(x - c, -y), Vector2(-x + c, -y), Vector2(-x, -y + c), Vector2(-x, y - c)])
	var xf := frame * Transform3D(Basis(Vector3.BACK, tilt), p)
	st.set_color(col)
	st.set_normal(xf.basis.z)
	var front := PackedVector3Array()
	for v in rim:
		front.append(xf * Vector3(v.x, v.y, size.z))
	for i in range(1, rim.size() - 1):
		st.add_vertex(front[0])
		st.add_vertex(front[i])
		st.add_vertex(front[i + 1])
	var dz := xf.basis.z * size.z
	if closed:
		st.set_normal(-xf.basis.z)
		for i in range(1,rim.size()-1):
			st.add_vertex(front[0]-dz)
			st.add_vertex(front[i+1]-dz)
			st.add_vertex(front[i]-dz)
	for i in rim.size():
		var a := front[i - 1]
		var b := front[i]
		st.set_normal(xf.basis.z.cross(b - a).normalized())
		for v in [a, a - dz, b - dz, a, b - dz, b]:
			st.add_vertex(v)


func _stencil(parent: Node, p: Vector3, text: String, scale_m: float) -> void:
	if text.is_empty():
		return
	var label := Label3D.new()
	label.text = text
	label.font_size = 96
	label.pixel_size = scale_m / 96.0
	label.outline_size = 0
	label.modulate = WHITE
	label.shaded = true
	label.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	label.transform = frame.translated_local(p)
	label.visibility_range_end = 80
	parent.add_child(label)


func station(parent: Node, b: Dictionary, level: String) -> void:
	var origin := Vector3(b.get("x", 0.0), b.get("y0", 0.0), b.z)
	var h: float = b.get("h", 3.4)
	var half_t: float = b.get("t", 0.5) * 0.5
	var identity: Array = PAINT.get(level, PAINT.jungle)
	var paint: Color = identity[0]
	for side in range(4):
		var right := side == 1 or side == 3
		var width: float = b.hz if right else b.hx
		var depth: float = b.hx if right else b.hz
		var turn := Basis(Vector3.UP, side * PI * 0.5)
		frame = Transform3D(turn, origin + turn.z * (depth + half_t))
		var door := 0.0
		if side == 0:
			door = b.get("door", 4.0)
		elif right:
			door = b.get("east_door" if side == 1 else "west_door", b.get("side_door", 4.0))
		# Fascia, drip edge and a continuous dark shadow joint under the slab.
		var over: float = b.get("roof_overhang", 0.2)
		_plate(Vector3(0, h + 0.19, over - 0.02), Vector3(2 * width + 2 * half_t, 0.4, 0.15), STEEL)
		_plate(Vector3(0, h + 0.34, over + 0.12), Vector3(2 * width + 2 * half_t, 0.07, 0.06), EDGE)
		for s in [-1.0, 1.0]:
			var span := width - door * 0.5
			var mid: float = s * (width - span * 0.5)
			_plate(Vector3(mid, 0.33, -0.02), Vector3(span, 0.66, 0.11), STEEL)
			_plate(Vector3(mid, 0.65, 0.08), Vector3(span, 0.065, 0.055), EDGE)
			_plate(Vector3(mid, h - 0.21, -0.01), Vector3(span, 0.31, 0.08), paint)
			# Laminated buttresses with sacrificial boots and tie-down points.
			var post: float = s * (width - 0.32)
			_plate(Vector3(post, h / 2, 0.01), Vector3(0.6, h, 0.19), SEAL, 0.08)
			_plate(Vector3(post, h / 2, 0.18), Vector3(0.44, h - 0.12, 0.095), paint, 0.08)
			_plate(Vector3(post, 0.49, 0.24), Vector3(0.53, 0.97, 0.09), STEEL, 0.1)
			for k in 3:
				_plate(Vector3(post, 0.35 + k * 0.18, 0.33), Vector3(0.28, 0.065, 0.02), EDGE)
			if door <= 0:
				continue
			var jamb: float = s * (door * 0.5 + 0.26)
			_plate(Vector3(jamb, 1.55, -0.01), Vector3(0.51, 3.1, 0.23), SEAL, 0.06)
			_plate(Vector3(jamb, 1.54, 0.21), Vector3(0.36, 3.04, 0.085), EDGE, 0.08)
			_plate(Vector3(jamb, 1.91, 0.29), Vector3(0.2, 1.92, 0.035), STEEL, 0.045)
			_plate(Vector3(jamb, 2.24, 0.33), Vector3(0.048, 0.94, 0.015), LIGHT)
			for k in 4:
				_plate(Vector3(jamb, 0.24 + k * 0.16, 0.3), Vector3(0.31, 0.083, 0.02), SAFETY, 0, -s * 0.32)
			if level in ["city", "arctic"] or span < 3.2:
				continue # retain the glazed and barred windows
			var px: float = mid - s * 0.06
			_plate(Vector3(px, 1.94, 0), Vector3(span - 1.48, 2.13, 0.07), SEAL, 0.24)
			_plate(Vector3(px, 1.94, 0.07), Vector3(span - 1.6, 2.01, 0.06), paint, 0.2)
			if s < 0 and side == 0:
				_stencil(parent, Vector3(px, 2.03, 0.146), b.get("number", identity[1]), 1.44)
				_plate(Vector3(px, 1.25, 0.13), Vector3(1.56, 0.08, 0.02), WHITE)
			else:
				var w := span - 2.13
				_plate(Vector3(px, 2.1, 0.13), Vector3(w, 1.16, 0.05), SEAL, 0.08)
				for k in 7:
					_plate(Vector3(px, 1.64 + k * 0.15, 0.18), Vector3(w - 0.12, 0.069, 0.085), STEEL)
				_plate(Vector3(px, 1.23, 0.13), Vector3(w, 0.06, 0.02), SAFETY)
		if door > 0:
			var y := h + 0.08
			_plate(Vector3(0, y, over + 0.12), Vector3(door + 1.48, 0.68, 0.24), SEAL, 0.16)
			_plate(Vector3(0, y - 0.27, over + 0.36), Vector3(door - 0.4, 0.052, 0.035), WARM)
			if side == 0:
				_stencil(parent, Vector3(0, y + 0.04, over + 0.377), b.get("sign", identity[2]), 0.263)
			else:
				_plate(Vector3(0, y + 0.04, over + 0.36), Vector3(door, 0.13, 0.035), paint)
		# Turn inward. Keep sill guards flush with the inside face and stop
		# them at the jambs, below the station's windows and equipment.
		frame = Transform3D(turn.rotated(Vector3.UP, PI), origin + turn.z * (depth - half_t))
		_interior(width - half_t, door, h, paint)
	# Ceiling service rails with recessed strip lights, clear of every header.
	frame = Transform3D(Basis(Vector3.RIGHT, PI / 2), origin + Vector3.UP * h)
	for i in [-1, 0, 1]:
		_plate(Vector3(0, i * 2.7, 0), Vector3(2 * b.hx - 2 * half_t, 0.43, 0.115), STEEL)
		for x in [-3.0, 3.0]:
			_plate(Vector3(x, i * 2.7, 0.114), Vector3(2.3, 0.13, 0.02), LIGHT)
	var node := MeshInstance3D.new()
	node.mesh = _finish()
	node.name = "StationTrim"
	parent.add_child(node)


func _interior(width: float, door: float, h: float, paint: Color) -> void:
	var span := width - door * 0.5
	var count := maxi(1, roundi(span / 1.65))
	var pitch := span / count
	for sign_x in [-1.0, 1.0]:
		var mid: float = sign_x * (door + span) * 0.5
		_plate(Vector3(mid, 0.43, -0.003), Vector3(span, 0.84, 0.024), SEAL)
		_plate(Vector3(mid, 0.86, 0), Vector3(span, 0.046, 0.046), EDGE)
		_plate(Vector3(mid, 0.97, 0), Vector3(span, 0.13, 0.012), paint)
		_plate(Vector3(mid, h - 0.14, 0), Vector3(span, 0.28, 0.085), STEEL)
		for k in count:
			var x: float = sign_x * (door * 0.5 + (k + 0.5) * pitch)
			_plate(Vector3(x, 0.51, 0.02), Vector3(pitch - 0.038, 0.59, 0.022), paint, 0.065)
			_plate(Vector3(x, 0.32, 0.042), Vector3(pitch - 0.22, 0.043, 0.008), STEEL)
			_plate(Vector3(x, 0.71, 0.042), Vector3(0.21, 0.06, 0.01), SEAL, 0.014)
			if k % 2 == 0:
				_plate(Vector3(x, h - 0.17, 0.085), Vector3(pitch * 0.68, 0.044, 0.014), WARM)
		if door > 0:
			var post: float = sign_x * (door * 0.5 + 0.13)
			_plate(Vector3(post, h * 0.5, 0.053), Vector3(0.26, h, 0.055), STEEL, 0.04)
			_plate(Vector3(post, 1.85, 0.108), Vector3(0.09, 1.89, 0.018), SEAL)
			_plate(Vector3(post, 2.22, 0.126), Vector3(0.034, 0.94, 0.01), LIGHT)
			for k in 3:
				_plate(Vector3(post, 0.36 + k * 0.14, 0.108), Vector3(0.19, 0.067, 0.014), SAFETY, 0, -sign_x * 0.33)


## Brace the horizontal utility tanks alongside the jungle bunker. The
## two overlapping 4 m shells present a single 7.2 m run to the courtyard.
func reservoir(parent: Node3D, center: Vector3) -> void:
	# Radial straps follow the twelve flat faces of the cylinder.
	var face := 1.2 * cos(PI / 12.0)
	for k in 12:
		var normal := Vector3.RIGHT.rotated(Vector3.BACK, (k + 0.5) * PI / 6.0)
		frame = Transform3D(Basis(Vector3.BACK, normal.cross(Vector3.BACK), normal), normal * face)
		for z in [-3.47, -2.0, 0.0, 2.0, 3.47]:
			_plate(Vector3(z, 0, -0.003), Vector3(0.21, 0.64, 0.04), SEAL)
			_plate(Vector3(z, 0, 0.037), Vector3(0.126, 0.655, 0.029), EDGE)
			_plate(Vector3(z, 0, 0.066), Vector3(0.072, 0.655, 0.01), STEEL)
		for z in [-3.13, 3.13]:
			_plate(Vector3(z, 0, -0.003), Vector3(0.24, 0.625, 0.012), SAFETY)
			_plate(Vector3(z * 0.93, 0, -0.003), Vector3(0.051, 0.625, 0.012), WHITE)
	for side in [-1.0, 1.0]:
		frame = Transform3D(Basis(Vector3.UP, side * PI * 0.5), Vector3.ZERO)
		for z in [-2.0, 2.0]:
			_plate(Vector3(z, -0.99, 0), Vector3(0.52, 0.62, 1.01), STEEL, 0.11)
			_plate(Vector3(z, -1.21, 0.98), Vector3(0.72, 0.18, 0.11), SEAL, 0.045)
			_plate(Vector3(z, 0, 1.19), Vector3(0.32, 0.25, 0.094), STEEL, 0.042)
			for x in [-0.086, 0.086]:
				_plate(Vector3(z + x, 0, 1.284), Vector3(0.046, 0.046, 0.011), EDGE, 0.014)
		# Flush inspection hatch and a recessed status light.
		_plate(Vector3(0.97, 0.02, 1.13), Vector3(1.05, 0.63, 0.094), SEAL, 0.1)
		_plate(Vector3(0.97, 0.02, 1.224), Vector3(0.95, 0.53, 0.04), STEEL, 0.079)
		for j in 5:
			_plate(Vector3(0.8, -0.13 + j * 0.072, 1.264), Vector3(0.4, 0.035, 0.014), SEAL)
		_plate(Vector3(1.22, 0.12, 1.264), Vector3(0.18, 0.041, 0.018), WARM)
		frame = Transform3D(Basis(Vector3.UP, PI if side < 0 else 0.0), Vector3.BACK * side * 3.6)
		_plate(Vector3.ZERO, Vector3(1.67, 1.67, 0.037), STEEL, 0.49)
		_plate(Vector3(0, 0, 0.037), Vector3(1.49, 1.49, 0.032), SEAL, 0.44)
		_plate(Vector3(0, 0, 0.069), Vector3(1.34, 1.34, 0.035), EDGE, 0.39)
	var node := MeshInstance3D.new()
	node.mesh = _finish()
	node.position = center
	node.name = "ReservoirTrim"
	parent.add_child(node)


func cargo_mesh() -> ArrayMesh:
	for side in 4:
		var turn := Basis(Vector3.UP, side * PI / 2)
		frame = Transform3D(turn, turn.z * 0.499)
		for s in [-1, 1]:
			_plate(Vector3(s * 0.39, 0, 0), Vector3(0.09, 1, 0.022), STEEL)
			_plate(Vector3(0, s * 0.432, 0.021), Vector3(0.98, 0.104, 0.025), EDGE, 0.022)
			_plate(Vector3(s * 0.39, 0.27, 0.021), Vector3(0.092, 0.12, 0.024), SAFETY)
		_plate(Vector3(0, 0.12, 0), Vector3(0.49, 0.18, 0.016), SEAL, 0.025)
		_plate(Vector3(0, 0.12, 0.016), Vector3(0.31, 0.046, 0.008), EDGE)
	return _finish()


func landing(parent: Node, center: Vector3) -> void:
	frame = Transform3D(Basis(Vector3.RIGHT, -PI / 2), center + Vector3.UP * 0.202)
	for side in 4:
		frame.basis = frame.basis * Basis(Vector3.BACK, PI / 2)
		_plate(Vector3(0, 7.4, 0), Vector3(14, 0.52, 0.015), STEEL, 0.13)
		for k in range(-5, 6):
			_plate(Vector3(k * 1.16, 7.4, 0.015), Vector3(0.65, 0.065, 0.01), WARM)
		for k in range(-8, 9):
			_plate(Vector3(k * 0.68, 6.78, 0), Vector3(0.32, 0.46, 0.01), SAFETY, 0, -0.51)
		_plate(Vector3(0, 5, 0), Vector3(4.13, 0.19, 0.01), WHITE)
		_plate(Vector3(3.53, 3.53, 0), Vector3(4.13, 0.19, 0.01), WHITE, 0, -PI / 4)
	for s in [-1, 1]:
		_plate(Vector3(s * 1.38, 0, 0), Vector3(0.65, 4.7, 0.01), WHITE)
	_plate(Vector3.ZERO, Vector3(2.11, 0.65, 0.01), WHITE)
	var node := MeshInstance3D.new()
	node.mesh = _finish()
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)


func tower(parent: Node, base: Vector3, access: Vector3, level: String) -> void:
	for side in 4:
		var turn := Basis(Vector3.UP, side * PI / 2)
		frame = Transform3D(turn, base + turn.z * 2.6)
		_plate(Vector3(0, 4.97, -0.06), Vector3(5.26, 0.31, 0.19), STEEL)
		_plate(Vector3(0, 8.49, 0.39), Vector3(6, 0.28, 0.075), STEEL)
		for s in [-1, 1]:
			_plate(Vector3(s * 2.23, 8.49, 0.47), Vector3(0.72, 0.072, 0.03), WARM)
			_plate(Vector3(s * 1.85, 4.32, -0.26), Vector3(1.32, 0.16, 0.16), EDGE, 0.03, -s * 0.78)
			_plate(Vector3(s * 2.31, 4.8, -0.1), Vector3(0.44, 0.72, 0.26), STEEL, 0.065)
		if turn.z.dot(access) > 0.99:
			continue
		_plate(Vector3(0, 5.67, 0), Vector3(4.97, 0.91, 0.064), PAINT.get(level, PAINT.jungle)[0], 0.12)
		for x in [-2.0, -1.0, 0.0, 1.0, 2.0]:
			_plate(Vector3(x, 5.67, 0.06), Vector3(0.075, 0.98, 0.045), EDGE)
		_plate(Vector3(0, 6.15, 0), Vector3(5.21, 0.09, 0.15), STEEL)
	var trim := MeshInstance3D.new()
	trim.mesh = _finish()
	parent.add_child(trim)


## Rounded and slightly slumped courses that fill the original box collider.
static func bags() -> ArrayMesh:
	var sphere := SphereMesh.new()
	sphere.radial_segments = 12
	sphere.rings = 6
	sphere.radius = 1
	sphere.height = 2
	var a := sphere.get_mesh_arrays()
	var vertices: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var st_bags := SurfaceTool.new()
	st_bags.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row in 4:
		var widths := [0.5, 0.5] if row % 2 else [0.25, 0.5, 0.25]
		var left := -0.5
		for width in widths:
			var offset := Vector3(left + width * 0.5, row * 0.25 - 0.375, sin(row * 4.7 + left) * 0.018)
			for i in a[Mesh.ARRAY_INDEX]:
				var v := vertices[i]
				var q := Vector3(signf(v.x) * pow(absf(v.x), 0.48),
					signf(v.y) * pow(absf(v.y), 0.6), signf(v.z) * pow(absf(v.z), 0.48))
				q.y -= 0.1 * q.x * q.x
				st_bags.add_vertex(offset + q * Vector3(width * 0.496, 0.137, 0.5 - 0.013 * row))
			left += width
	st_bags.generate_normals()
	st_bags.index()
	return st_bags.commit()


func terminal(parent: Node, width: float, height: float) -> void:
	for side in 4:
		var turn := Basis(Vector3.UP, side * PI / 2)
		frame = Transform3D(turn, turn.z * width * 0.5)
		_plate(Vector3(0, height * 0.14, 0), Vector3(width * 1.06, height * 0.28, 0.045), STEEL, 0.03)
		_plate(Vector3(0, height * 0.72, 0), Vector3(width * 0.85, height * 0.41, 0.04), SEAL, 0.052)
		_plate(Vector3(0, height * 0.75, 0.04), Vector3(width * 0.69, height * 0.21, 0.012), Color("234c54"), 0.018)
		for k in 3:
			_plate(Vector3(-width * k * 0.05, height * (0.8 - k * 0.053), 0.052), Vector3(width * (0.5 - k * 0.1), 0.012, 0.008), LIGHT)
		_plate(Vector3(0, height * 0.44, 0), Vector3(width, 0.05, 0.028), SAFETY)
	var trim := MeshInstance3D.new()
	trim.mesh = _finish()
	trim.visibility_range_end = 65.0
	parent.add_child(trim)


## Shared road wheels and tread guards on both kinds of snowcat.
func _running_gear(side: int) -> void:
	frame = Transform3D(Basis(Vector3.UP, side * PI / 2), Vector3.RIGHT * side * 1.52)
	for i in 6:
		var x := (i - 2.5) * 0.9
		_plate(Vector3(x, 0.46, 0), Vector3(0.75, 0.75, 0.045), STEEL, 0.23)
		_plate(Vector3(x, 0.46, 0.045), Vector3(0.46, 0.46, 0.036), SEAL, 0.14)
		_plate(Vector3(x, 0.46, 0.081), Vector3(0.22, 0.22, 0.025), EDGE, 0.065)
	for i in 19:
		_plate(Vector3((i - 9) * 0.29, 0.84, 0), Vector3(0.18, 0.1, 0.044), SEAL, 0.02)

	frame.origin.x = side * 1.19
	_plate(Vector3(0, 1.01, 0), Vector3(5.3, 0.17, 0.35), STEEL, 0.07)


## A single moving mesh for both track carriages, cab trim and cargo frame.
func convoy(parent: Node3D) -> void:
	for side in [-1, 1]:
		_running_gear(side)
		_plate(Vector3(1.2 * side, 1.91, -0.05), Vector3(1.86, 0.45, 0.025), WHITE, 0.08)
		_plate(Vector3(1.2 * side, 2.43, -0.05), Vector3(0.08, 0.73, 0.064), STEEL)
		for z in [0.17, 1.3, 2.43]:
			_plate(Vector3(-z * side, 2.2, -0.03), Vector3(0.12, 1.08, 0.09), STEEL)
	frame = Transform3D(Basis(Vector3.UP, PI), Vector3.FORWARD * 2.5)
	_plate(Vector3(0, 1.31, 0), Vector3(1.35, 0.57, 0.085), SEAL, 0.13)
	for i in 4:
		_plate(Vector3(0, 1.13 + i * 0.12, 0.085), Vector3(1.1, 0.036, 0.032), EDGE)
	for side in [-1, 1]:
		_plate(Vector3(0.93 * side, 1.47, 0), Vector3(0.32, 0.25, 0.09), LIGHT, 0.05)
		_plate(Vector3(0.45 * side, 3.05, -0.82), Vector3(0.35, 0.11, 0.03), WARM)
		_plate(Vector3(1.36 * side, 0.62, 0.92), Vector3(0.14, 0.69, 0.03), SAFETY, 0.03, 0.28)
	var trim := MeshInstance3D.new()
	trim.mesh = _finish()
	parent.add_child(trim)


## The corrugated box is 6.1 x 2.6 x 2.45 m. Keep the rails below the top
## so stacked containers still sit on the same plane.
func freight_mesh() -> ArrayMesh:
	for side in 4:
		var turn := Basis(Vector3.UP, side * PI / 2)
		var end := side % 2 == 1
		var half := 1.225 if end else 3.05
		frame = Transform3D(turn, turn.z * (3.05 if end else 1.225))
		for sign_x in [-1, 1]:
			_plate(Vector3(sign_x * (half - 0.064), 0, 0), Vector3(0.13, 2.59, 0.078), SEAL)
			_plate(Vector3(0, sign_x * 1.222, 0), Vector3(half * 2, 0.15, 0.082), STEEL)
			for row in [-1, 1]:
				var p := Vector3(sign_x * (half - 0.095), row * 1.18, 0.083)
				_plate(p, Vector3(0.21, 0.21, 0.04), EDGE, 0.036)
				_plate(p + Vector3.BACK * 0.04, Vector3(0.12, 0.064, 0.01), SEAL, 0.028)
		if end:
			_plate(Vector3.ZERO, Vector3(0.046, 2.38, 0.03), SEAL)
			for i in 4:
				var x := i * 0.6 - 0.9
				_plate(Vector3(x, 0, 0), Vector3(0.047, 2.31, 0.07), EDGE)
				_plate(Vector3(x, -0.4, 0.07), Vector3(0.19, 0.072, 0.04), STEEL, 0.018)
		else:
			_plate(Vector3(-2.36, 0.68, 0.049), Vector3(0.74, 0.54, 0.03), WHITE, 0.035)
			for i in 3:
				_plate(Vector3(-2.38, 0.8 - i * 0.13, 0.079), Vector3(0.53, 0.055, 0.01), SEAL)
			for i in 4:
				_plate(Vector3(2.05 + i * 0.19, 1.22, 0.082), Vector3(0.1, 0.15, 0.01), SAFETY, 0.0, -0.45)
	return _finish()


func lamp_mesh() -> ArrayMesh:
	for side in 4:
		var turn := Basis(Vector3.UP, side * PI / 2)
		frame = Transform3D(turn, turn.z * 0.08)
		_plate(Vector3(0, 0.36, 0), Vector3(0.24, 0.72, 0.042), STEEL, 0.02)
		_plate(Vector3(0, 0.62, 0.042), Vector3(0.24, 0.074, 0.013), SAFETY)
		_plate(Vector3(0, 3.88, 0), Vector3(0.24, 0.31, 0.05), STEEL, 0.033)
		_plate(Vector3(0, 4.27, 0), Vector3(0.41, 0.086, 0.14), SEAL, 0.02)
		_plate(Vector3(0, 4.13, 0), Vector3(0.18, 0.2, 0.012), WARM)
	return _finish()


## Recessed panels, locking rails and painted lid on the resupply case.
## The live charge strip remains on the cache so it can dim when empty.
func supply_case() -> ArrayMesh:
	for side in 4:
		frame = Transform3D(Basis(Vector3.UP, side * PI * 0.5), Vector3.ZERO)
		var half := 0.8 if side % 2 == 0 else 0.5
		var z := 0.5 if side % 2 == 0 else 0.8
		_plate(Vector3(0, 0.39, z), Vector3(half * 2 - 0.1, 0.59, 0.022), SEAL, 0.06)
		_plate(Vector3(0, 0.39, z + 0.022), Vector3(half * 2 - 0.21, 0.51, 0.02), STEEL, 0.05)
		for s in [-1, 1]:
			var x: float = s * (half - 0.17)
			_plate(Vector3(x, 0.36, z + 0.04), Vector3(0.11, 0.69, 0.035), EDGE, 0.025)
			_plate(Vector3(x, 0.6, z + 0.075), Vector3(0.15, 0.16, 0.025), SEAL, 0.02)
			_plate(Vector3(x, 0.61, z + 0.1), Vector3(0.09, 0.065, 0.015), SAFETY)
		for i in 3:
			_plate(Vector3(0, 0.28 + i * 0.085, z + 0.043), Vector3(0.32, 0.038, 0.01), SEAL, 0.012)
	frame = Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(0, 0.9, 0))
	_plate(Vector3.ZERO, Vector3(1.58, 0.98, 0.035), SEAL, 0.06)
	_plate(Vector3(0, 0, 0.035), Vector3(1.48, 0.88, 0.028), STEEL, 0.07)
	for i in 3:
		_plate(Vector3((i - 1) * 0.13, 0, 0.064), Vector3(0.07, 0.29, 0.005), WHITE, 0.01, -0.28)
	return _finish()
