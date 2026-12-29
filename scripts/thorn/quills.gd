extends Node3D
## The Quillcaster's barbs, standing in whatever they hit. Each stays LAST
## seconds; the FULLth in one body sets them all off at once. One of these
## hangs on each body that has any, and goes when the last one drops out.
##
## Also the shapes of what is thrown hard rather than burnt: the barb, and the
## Splinter Maw's shard of bone.

const Effects = preload("res://scripts/effects.gd")
const Sfx = preload("res://scripts/sfx.gd")
const Shot = preload("res://scripts/thorn/shot.gd")

const FULL := 7
const LAST := 3.2
const NAME := "Quills"

static var _shapes := {}
static var _mats := {}

var barbs: Array = []       # [seconds left, its node]


## Counts a barb into `body` at `at`, flying along `dir`. Returns how many stand
## in it now; at FULL they are gone and the caller deals the burst.
static func stick(body: Node3D, at: Vector3, dir: Vector3, color: Color) -> int:
	var mine: Node3D = body.get_node_or_null(NAME)
	if mine == null:
		mine = new()
		mine.name = NAME
		body.add_child(mine)
	return mine._take(at, dir, color)


func _take(at: Vector3, dir: Vector3, color: Color) -> int:
	var barb := shape("barb", color)
	add_child(barb)
	barb.global_position = at - dir * 0.10
	Effects.safe_look_at(barb, at + dir)
	# one in the player would stand right in front of their eyes: they hear it
	barb.visible = not get_parent().is_in_group("player")
	barbs.append([LAST, barb])
	if barbs.size() < FULL:
		# each rings higher than the last: that is the warning
		Sfx.play_at(self, "quill_stick", at, -4.0, 0.8 + 0.07 * barbs.size())
		return barbs.size()
	name = "Spent"      # the next barb starts a new count
	Shot.splash(self, at, -dir, color, 16, 8.0, 0.45, 0.07)
	Effects.flash(self, at, color, 6.0, 6.0, 0.25)
	Sfx.play_at(self, "quill_burst", at, 3.0)
	queue_free()
	return FULL


func _physics_process(delta: float) -> void:
	for barb: Array in barbs:
		barb[0] -= delta
		(barb[1] as Node3D).scale = Vector3.ONE * clampf(barb[0] / 0.25, 0.01, 1.0)
	while not barbs.is_empty() and barbs[0][0] <= 0.0:
		(barbs[0][1] as Node3D).queue_free()
		barbs.pop_front()
	var body := get_parent()
	if barbs.is_empty() or (body.has_method("is_alive") and not body.is_alive()):
		queue_free()


## A thrown thing pointing down -Z: "barb" (lit from inside) or "shard".
static func shape(kind: String, color: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = _shape(kind)
	mi.material_override = _mat(kind, color)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


static func _mat(kind: String, color: Color) -> StandardMaterial3D:
	var key := kind + color.to_html()
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.roughness = 0.38
		m.emission_enabled = true
		m.emission = color
		m.albedo_color = color.lerp(Color.WHITE, 0.35)
		m.emission_energy_multiplier = 1.5 if kind == "barb" else 0.35
		_mats[key] = m
	return _mats[key]


## Long, bent a little and five-sided: rings of (z, radius, bend, shade).
static func _shape(kind: String) -> ArrayMesh:
	if _shapes.has(kind):
		return _shapes[kind]
	var rows: Array = [[-0.21, 0.0, 0.0, 1.0], [-0.12, 0.0062, 0.002, 1.0], [-0.02, 0.0095, 0.006, 0.8], [0.07, 0.0060, 0.004, 0.45], [0.075, 0.0125, 0.004, 0.4], [0.19, 0.0, -0.004, 0.25]] if kind == "barb" \
		else [[-0.11, 0.0, 0.004, 1.0], [-0.05, 0.0105, 0.0, 0.95], [0.01, 0.0165, -0.005, 0.8], [0.06, 0.0110, -0.002, 0.6], [0.085, 0.0, 0.006, 0.4]]
	const SIDES := 5
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var point := func(i: int, k: int) -> Vector3:
		var r: Array = rows[i]
		var a := TAU * k / SIDES + 0.35 * i
		var wide := 1.0 if kind == "barb" else (1.35 if k % 2 == 0 else 0.7)
		return Vector3(cos(a) * r[1] * wide, sin(a) * r[1] + r[2], r[0])
	for i in rows.size() - 1:
		for k in SIDES:
			for c: Array in [[i, k], [i, k + 1], [i + 1, k], [i, k + 1], [i + 1, k + 1], [i + 1, k]]:
				st.set_smooth_group(-1)   # chipped, not turned
				var shade: float = rows[c[0]][3]
				st.set_color(Color(shade, shade, shade))
				st.add_vertex(point.call(c[0], c[1] % SIDES))
	st.generate_normals()
	_shapes[kind] = st.commit()
	return _shapes[kind]
