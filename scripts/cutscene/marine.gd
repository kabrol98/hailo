extends Node3D
## Sergeant Okafor (docs/art/okafor) acting in a cutscene. The scene cues his
## clips and says where he stands and what he looks at; this plays them on the
## scene's own clock, and fires his gun. Others wear the same armour, tinted.

const BODY := "res://assets/characters/okafor.scn"
const ROUND := 0.095

var anim: AnimationPlayer
var rig: Skeleton3D
var _weapon := -1
## [when, clip, seconds into it, blend]
var _cues: Array = []
## Where he is, if the scene doesn't place him itself: [seconds, feet, what he faces].
var way: Array = []
## What he looks at: [seconds, a place or a Callable that returns one, how much 0..1].
var gaze: Array = []
var _turn := Vector2.ZERO
var _heed := 0.0
var _next := 0
var _flash := OmniLight3D.new()
var _spark := MeshInstance3D.new()
var _muzzle := Vector3(0, 0.018, -0.52)
var _shot := -1.0
## [node, from, to, when]
var _rounds: Array = []


static func build(parent: Node, tint := Color.WHITE) -> Node3D:
	var m: Node3D = load("res://scripts/cutscene/marine.gd").new()
	m.name = "Okafor"
	parent.add_child(m)
	m._make()
	if tint != Color.WHITE:
		m._dye(tint)
	return m


func _dye(tint: Color) -> void:
	var suit: MeshInstance3D = rig.get_node("Body")
	for i in suit.mesh.get_surface_count():
		var worn := suit.mesh.surface_get_material(i)
		if i == 0 and worn is BaseMaterial3D:
			var own: BaseMaterial3D = worn.duplicate()
			own.albedo_color = own.albedo_color * tint
			suit.set_surface_override_material(i, own)


func _make() -> void:
	var body: Node3D = (load(BODY) as PackedScene).instantiate()
	add_child(body)
	rig = body.get_node("Skeleton3D")
	anim = body.get_node("AnimationPlayer")
	anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_weapon = rig.find_bone("Weapon")
	_flash.light_color = Color(1.0, 0.72, 0.38)
	_flash.omni_range = 9.0
	_flash.light_energy = 0.0
	_flash.shadow_enabled = false
	add_child(_flash)
	var q := QuadMesh.new()
	q.size = Vector2.ONE * 0.42
	_spark.mesh = q
	_spark.material_override = _glow(Color(1.0, 0.7, 0.32), 5.0)
	_spark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_spark.visible = false
	add_child(_spark)


## A soft burning star, brightest in the middle.
func _glow(c: Color, energy: float) -> StandardMaterial3D:
	var n := 64
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var p := Vector2(x + 0.5, y + 0.5) / (n * 0.5) - Vector2.ONE
			var arms := 0.45 + 0.4 * absf(cos(p.angle() * 2.5)) + 0.15 * cos(p.angle() * 7.0)
			var a := clampf(1.0 - p.length() / maxf(arms, 0.05), 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, a * a))
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.albedo_color = c * energy
	return m


func cue(when: float, clip: String, start := 0.0, blend := 0.25) -> void:
	_cues.append([when, clip, start, blend])


## Move on to scene time `t`.
func act(t: float, dt: float) -> void:
	while _next < _cues.size() and t >= float(_cues[_next][0]):
		var c: Array = _cues[_next]
		anim.play(c[1], c[3] if _next > 0 else 0.0)
		anim.seek(float(c[2]) + t - float(c[0]) - dt)
		_next += 1
	anim.advance(dt)
	if not way.is_empty():
		_stand(t)
	if not gaze.is_empty():
		_look(t, dt)
	var lit := t - _shot
	var on := _shot >= 0.0 and lit < 0.05
	_spark.visible = on
	_flash.light_energy = 7.0 * exp(-lit * 45.0) if _shot >= 0.0 else 0.0
	for r in _rounds:
		var u: float = (t - float(r[3])) / 0.05
		r[0].visible = u >= 0.0 and u < 1.0
		if r[0].visible:
			r[0].global_position = (r[1] as Vector3).lerp(r[2], clampf(u, 0.1, 0.9))


## Along `way` at an even pace, turning as he goes.
func _stand(t: float) -> void:
	var i := 0
	while i < way.size() - 1 and t >= float(way[i + 1][0]):
		i += 1
	var a: Array = way[i]
	var c: Array = way[mini(i + 1, way.size() - 1)]
	var u := clampf((t - float(a[0])) / maxf(float(c[0]) - float(a[0]), 0.001), 0.0, 1.0)
	var at := (a[1] as Vector3).lerp(c[1], u)
	var from: Vector3 = a[2] - a[1]
	var to: Vector3 = c[2] - c[1]
	global_position = at
	rotation.y = lerp_angle(atan2(-from.x, -from.z), atan2(-to.x, -to.z), smoothstep(0.0, 1.0, u))


## His helmet turns to what he looks at instead of where the clip has it, as
## far as a neck goes, and the neck takes a third of it.
func _look(t: float, dt: float) -> void:
	var i := 0
	while i < gaze.size() - 1 and t >= float(gaze[i + 1][0]):
		i += 1
	var share: float = gaze[i][2]
	var soon := 1.0 if dt <= 0.0 else 1.0 - exp(-dt * 5.5)
	_heed = lerpf(_heed, share, soon)
	if share > 0.0:
		var what: Vector3 = gaze[i][1].call() if gaze[i][1] is Callable else gaze[i][1]
		var d := rig.global_basis.inverse() * (what - bone("Head"))
		var want := Vector2(clampf(atan2(-d.x, -d.z), -1.2, 1.2), clampf(atan2(d.y, Vector2(d.x, d.z).length()), -0.75, 0.6))
		_turn = want if _heed == share and dt <= 0.0 else _turn.lerp(want, soon)
	for part: Array in [["Neck", 0.35], ["Head", 1.0]]:
		var b := rig.find_bone(part[0])
		var pose := rig.get_bone_global_pose(b)
		var ahead := -pose.basis.z.normalized()
		var now := Vector2(atan2(-ahead.x, -ahead.z), asin(clampf(ahead.y, -1.0, 1.0)))
		var by: Vector2 = (_turn - now) * _heed * float(part[1])
		pose.basis = Basis(Vector3.UP, by.x) * Basis(pose.basis.x.normalized(), by.y) * pose.basis
		rig.set_bone_global_pose(b, pose)


func bone(b: String) -> Vector3:
	return rig.global_transform * rig.get_bone_global_pose(rig.find_bone(b)).origin


## One round, at `what`.
func fire(t: float, what: Vector3, turn: float) -> void:
	_shot = t
	var gun := rig.global_transform * rig.get_bone_global_pose(_weapon)
	var bore: Vector3 = gun * _muzzle
	_flash.global_position = bore
	_spark.global_position = bore
	_spark.scale = Vector3.ONE * (0.8 + 0.4 * fposmod(turn * 7.3, 1.0))
	var m := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = Vector3(0.025, 0.025, 1.4)
	m.mesh = b
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.78, 0.42) * 4.0
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.visible = false
	get_parent().add_child(m)
	m.look_at_from_position(bore, what)
	_rounds.append([m, bore, what, t])


## Leave him playing `clip` by himself, for after the scene.
func stay(clip: String) -> void:
	_spark.visible = false
	_flash.light_energy = 0.0
	for r in _rounds:
		r[0].queue_free()
	_rounds.clear()
	anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_IDLE
	anim.play(clip, 0.0)
